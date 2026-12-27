-- Short answers from KOReader's reading statistics. Only reads them.
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local Prefs = require("folyux_prefs")

local Stats = {}

Stats.MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
function Stats.date(at)
    local d = os.date("*t", at)
    return Stats.MONTHS[d.month] .. " " .. d.day
end

local function ask(run)
    local path = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
    if lfs.attributes(path, "mode") ~= "file" then return end
    local ok, conn = pcall(function() return require("lua-ljsqlite3/init").open(path, "ro") end)
    if not ok then return end
    local good, result = pcall(run, conn)
    conn:close()
    return good and result or nil
end

-- Midnight, some days ago. os.time takes care of months and of clock changes.
local function midnight(ago)
    local d = os.date("*t")
    return os.time{ year = d.year, month = d.month, day = d.day - ago, hour = 0 }
end

-- A streak brought along from elsewhere: so many days in a row up to a date. It counts on from there for
-- as long as each day since then has been read on; after a gap only the real days count again.
local function withEarlier(streak, today)
    local set = Prefs.get("streak")
    local y, m, d = tostring(set and set.date):match("^(%d+)-(%d+)-(%d+)$")
    if not y then return streak end
    local ago = math.floor((midnight(0) - os.time{ year = y, month = m, day = d, hour = 0 }) / 86400 + 0.5)
    if ago < 0 then return streak end -- the clock was put back
    local since = ago == 0 and 0 or ago - 1 + (today > 0 and 1 or 0)
    return streak >= since and math.max(streak, since + set.days) or streak
end

-- Changes whenever something was read, and at midnight. Until then nothing has to be asked again.
-- Second answer: whether to rely on it. File times are in whole seconds, so another change could follow in the same one.
local function stamp()
    local parts, newest = { os.date("%Y-%m-%d") }, 0
    for _, name in ipairs{ "/statistics.sqlite3", "/statistics.sqlite3-wal" } do
        local attr = lfs.attributes(DataStorage:getSettingsDir() .. name) or {}
        parts[#parts + 1] = tostring(attr.modification) .. "/" .. tostring(attr.size)
        newest = math.max(newest, attr.modification or 0)
    end
    return table.concat(parts, " "), math.abs(os.time() - newest) > 1
end

local function dayKey(ago) return os.date("%Y-%m-%d", midnight(ago) + 43200) end

-- Days in a row up to today. Not having read yet today does not end a streak.
local function countStreak()
    local far, streak, today = 45, 0, 0
    while true do -- looks further back only when the streak reaches that far
        local days = Stats.days(far)
        today = days[dayKey(0)] or 0
        streak = today > 0 and 1 or 0
        local ago = 1
        while ago <= far and (days[dayKey(ago)] or 0) > 0 do streak, ago = streak + 1, ago + 1 end
        if ago <= far or far > 9999 then return streak, today end
        far = far * 6
    end
end

local kept, kept_stamp
function Stats.short()
    local now, settled = stamp()
    if kept_stamp ~= now then
        local streak, today = countStreak()
        kept, kept_stamp = { today = today, counted = streak }, settled and now or nil
    end
    local year = os.date("*t").year
    return {
        today = kept.today, counted = kept.counted, streak = withEarlier(kept.counted, kept.today),
        year = year, finished = require("folyux_index").finishedIn(year), goal = Prefs.get("goal"),
    }
end

local function leftIn(conn, md5, pages, percent)
    if not md5 or not pages or not percent then return end
    local stmt = conn:prepare("SELECT total_read_time, total_read_pages FROM book WHERE md5 = ? ORDER BY last_open DESC LIMIT 1")
    local row = stmt:bind(md5):step()
    local spent, read = row and tonumber(row[1]) or 0, row and tonumber(row[2]) or 0
    stmt:close()
    if read < 5 or spent <= 0 then return end
    return (1 - percent) * pages * spent / read
end

-- Seconds left in a book, once enough of it has been read to tell.
function Stats.left(md5, pages, percent)
    if not md5 or not pages or not percent then return end
    return ask(function(conn) return leftIn(conn, md5, pages, percent) end)
end

-- Seconds read on each day, by date, for today and some days before it.
function Stats.days(ago)
    return Stats.between(midnight(ago), midnight(-1))
end

function Stats.between(from, to)
    return ask(function(conn)
        local days = {}
        local rows = conn:exec(string.format([[SELECT strftime('%%Y-%%m-%%d', start_time, 'unixepoch', 'localtime') AS day, sum(duration)
            FROM page_stat_data WHERE start_time >= %d AND start_time < %d GROUP BY day]], from, to))
        for i, day in ipairs(rows and rows[1] or {}) do days[day] = tonumber(rows[2][i]) end
        return days
    end) or {}
end

-- Seconds by day of the month, and how many different pages were read in it.
function Stats.month(year, month)
    local from, to = os.time{ year = year, month = month, day = 1, hour = 0 }, os.time{ year = year, month = month + 1, day = 1, hour = 0 }
    local out, pages = {}, 0
    ask(function(conn)
        local rows = conn:exec(string.format([[SELECT strftime('%%d', start_time, 'unixepoch', 'localtime') AS day, sum(duration)
            FROM page_stat_data WHERE start_time >= %d AND start_time < %d GROUP BY day]], from, to))
        for i, day in ipairs(rows and rows[1] or {}) do out[tonumber(day)] = tonumber(rows[2][i]) end
        pages = tonumber(conn:rowexec(string.format(
            "SELECT count(*) FROM (SELECT DISTINCT id_book, page FROM page_stat_data WHERE start_time >= %d AND start_time < %d)", from, to)))
    end)
    return out, pages
end

-- What was read on one day, the longest first: { title, seconds }.
function Stats.day(year, month, day)
    return ask(function(conn)
        local rows = conn:exec(string.format([[SELECT book.title, sum(duration) AS spent FROM page_stat_data JOIN book ON book.id = id_book
            WHERE start_time >= %d AND start_time < %d GROUP BY id_book ORDER BY spent DESC LIMIT 8]],
            os.time{ year = year, month = month, day = day, hour = 0 }, os.time{ year = year, month = month, day = day + 1, hour = 0 }))
        local out = {}
        for i, title in ipairs(rows and rows[1] or {}) do out[i] = { title = title, seconds = tonumber(rows[2][i]) } end
        return out
    end) or {}
end

-- A day as a number; days that follow each other have numbers that do.
local DAY = "CAST(julianday(%s, 'unixepoch', 'localtime', 'start of day') AS integer)"

-- Everything the statistics page shows about now, asked in one go. book: { md5, pages, percent } being read, or nil.
function Stats.dashboard(book)
    local now = os.date("*t")
    local by_day, read, left, today, year_seconds = {}, {}, nil, 0, 0
    ask(function(conn)
        today = tonumber(conn:rowexec("SELECT " .. DAY:format(midnight(0) + 43200)))
        -- Which days had any reading. From one to the next through the index, not over every page ever read.
        local rows = conn:exec([[WITH RECURSIVE d(t) AS (SELECT min(start_time) FROM page_stat_data WHERE duration > 0
            UNION ALL SELECT (SELECT min(start_time) FROM page_stat_data WHERE duration > 0 AND start_time >=
                max(d.t + 1, CAST(strftime('%s', d.t, 'unixepoch', 'localtime', 'start of day', '+1 day', 'utc') AS integer)))
            FROM d WHERE d.t IS NOT NULL) SELECT ]] .. DAY:format("t") .. " FROM d WHERE t IS NOT NULL")
        for i, day in ipairs(rows and rows[1] or {}) do read[i] = tonumber(day) end
        rows = conn:exec(string.format("SELECT " .. DAY:format("start_time")
            .. " AS day, sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d GROUP BY day", midnight(13), midnight(-1)))
        for i, day in ipairs(rows and rows[1] or {}) do by_day[tonumber(day)] = tonumber(rows[2][i]) end
        year_seconds = tonumber(conn:rowexec(string.format("SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d",
            os.time{ year = now.year, month = 1, day = 1, hour = 0 }, os.time{ year = now.year + 1, month = 1, day = 1, hour = 0 })) or 0)
        if book then left = leftIn(conn, book.md5, book.pages, book.percent) end
    end)
    local days, best, run = {}, 0, 0
    for i, day in ipairs(read) do
        run = day == (read[i - 1] or 0) + 1 and run + 1 or 1
        best, days[day] = math.max(best, run), true
    end
    local counted, day = 0, days[today] and today or today - 1
    while days[day] do counted, day = counted + 1, day - 1 end
    local values, week, before, active = {}, 0, 0, 0
    for ago = 13, 0, -1 do
        local seconds = by_day[today - ago] or 0
        if seconds > 0 then active = active + 1 end
        if ago < 7 then
            values[#values + 1], week = seconds, week + seconds
        else
            before = before + seconds
        end
    end
    local spent_today = by_day[today] or 0
    local streak = withEarlier(counted, spent_today)
    return {
        today = spent_today, yesterday = by_day[today - 1] or 0, streak = streak, best = math.max(best, streak),
        values = values, week = week, before = before, left = left,
        pace = active >= 3 and (week + before) / 14 or nil, -- too little to tell otherwise
        year = now.year, year_seconds = year_seconds, finished = require("folyux_index").finishedIn(now.year),
        goal = Prefs.get("goal"), daily_goal = Prefs.get("daily_goal"),
    }
end

-- When a book will be finished, reading as much each day as lately.
function Stats.doneBy(left, pace)
    if not left or not pace or pace <= 0 then return end
    local days = math.floor(left / pace)
    if days > 365 then return end
    local d = os.date("*t")
    local when = days == 0 and "today" or days == 1 and "tomorrow"
        or "around " .. Stats.date(os.time{ year = d.year, month = d.month, day = d.day + days, hour = 12 })
    return "At your pace, done " .. when .. "."
end

-- One encouraging line, the first that fits, or nothing. n: what Stats.dashboard gives.
function Stats.cheer(n)
    local function more(count, what) return count .. " more " .. what .. (count == 1 and "" or "s") end
    local goal = n.daily_goal and n.daily_goal * 60
    local short = n.best - n.streak
    if n.streak >= 3 and n.streak == n.best and n.today > 0 then return "Your longest streak yet: " .. n.streak .. " days." end
    if goal and n.today >= goal then return "Daily goal reached." end
    if goal and n.today > 0 then return more(math.ceil((goal - n.today) / 60), "minute") .. " and today's goal is done." end
    if n.today > 0 and short >= 1 and short <= 3 and n.best >= 5 then return more(short, "day") .. " and you match your longest streak." end
    if n.today == 0 and n.streak >= 2 then return "Read a little today to keep your " .. n.streak .. " days." end
    if n.week - n.before >= 600 and n.before > 0 then return Stats.duration(n.week - n.before) .. " more than the week before." end
    if n.today > n.yesterday and n.yesterday > 0 then return "More than yesterday already." end
end

function Stats.askGoal(done)
    local dialog = require("ui/widget/spinwidget"):new{
        title_text = "Books to finish this year", value = Prefs.get("goal") or 12, value_min = 1, value_max = 365, value_hold_step = 10,
        ok_text = "Set goal", keep_shown_on_apply = false,
        extra_text = Prefs.get("goal") and "No goal" or nil,
        extra_callback = function()
            Prefs.set("goal", nil)
            done()
        end,
        callback = function(spin)
            Prefs.set("goal", spin.value)
            done()
        end,
    }
    require("ui/uimanager"):show(dialog)
    return dialog
end

function Stats.askDailyGoal(done)
    local dialog = require("ui/widget/spinwidget"):new{
        title_text = "Minutes to read each day", value = Prefs.get("daily_goal") or 20, value_min = 5, value_max = 600, value_step = 5, value_hold_step = 30,
        ok_text = "Set goal", keep_shown_on_apply = false, ok_always_enabled = true,
        extra_text = Prefs.get("daily_goal") and "No goal" or nil,
        extra_callback = function()
            Prefs.set("daily_goal", nil)
            done()
        end,
        callback = function(spin)
            Prefs.set("daily_goal", spin.value)
            done()
        end,
    }
    require("ui/uimanager"):show(dialog)
    return dialog
end

function Stats.askStreak(ui, done)
    -- What was read in the open book just now counts for today.
    if ui and ui.document and ui.statistics and ui.statistics.insertDB then pcall(ui.statistics.insertDB, ui.statistics) end
    local stats = Stats.short()
    local least = math.max(1, stats.counted)
    local dialog = require("ui/widget/spinwidget"):new{
        title_text = "Days in a row",
        info_text = "Coming from another app? Enter your streak from there, with days covered by a freeze. Folyux counts on from it. Tap the number to type it.",
        value = math.max(least, stats.streak), value_min = least, value_max = 9999, value_hold_step = 10,
        ok_text = "Set streak", keep_shown_on_apply = false, ok_always_enabled = true,
        extra_text = Prefs.get("streak") and "Only days read here" or nil,
        extra_callback = function()
            Prefs.set("streak", nil)
            done()
        end,
        callback = function(spin)
            Prefs.set("streak", { days = spin.value, date = os.date("%Y-%m-%d", midnight(stats.today > 0 and 0 or 1) + 43200) })
            done()
        end,
    }
    require("ui/uimanager"):show(dialog)
    return dialog
end

function Stats.duration(seconds)
    local minutes = math.floor(seconds / 60 + 0.5)
    if minutes < 60 then return minutes .. " min" end
    return string.format("%d h %d min", math.floor(minutes / 60), minutes % 60)
end

return Stats
