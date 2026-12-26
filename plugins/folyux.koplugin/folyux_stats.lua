-- Short answers from KOReader's reading statistics. Only reads them.
local DataStorage = require("datastorage")
local lfs = require("libs/libkoreader-lfs")
local Prefs = require("folyux_prefs")

local Stats = {}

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

function Stats.short()
    local out = ask(function(conn)
        local function seconds(from, to)
            return tonumber(conn:rowexec(string.format(
                "SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d", from, to)) or 0) or 0
        end
        local today = seconds(midnight(0), midnight(-1))
        -- Not having read yet today does not end a streak.
        local streak, day = today > 0 and 1 or 0, 1
        while day < 1000 and seconds(midnight(day), midnight(day - 1)) > 0 do streak, day = streak + 1, day + 1 end
        return { today = today, streak = streak }
    end) or { today = 0, streak = 0 }
    local year = os.date("*t").year
    out.year, out.finished, out.goal = year, require("folyux_index").finishedIn(year), Prefs.get("goal")
    return out
end

-- Seconds left in a book, once enough of it has been read to tell.
function Stats.left(md5, pages, percent)
    if not md5 or not pages or not percent then return end
    return ask(function(conn)
        local stmt = conn:prepare("SELECT total_read_time, total_read_pages FROM book WHERE md5 = ? ORDER BY last_open DESC LIMIT 1")
        local row = stmt:bind(md5):step()
        local spent, read = row and tonumber(row[1]) or 0, row and tonumber(row[2]) or 0
        stmt:close()
        if read < 5 or spent <= 0 then return end
        return (1 - percent) * pages * spent / read
    end)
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

-- By day of the month.
function Stats.month(year, month)
    local out = {}
    for date, seconds in pairs(Stats.between(os.time{ year = year, month = month, day = 1, hour = 0 }, os.time{ year = year, month = month + 1, day = 1, hour = 0 })) do
        out[tonumber(date:sub(9))] = seconds
    end
    return out
end

function Stats.year(year)
    return ask(function(conn)
        return tonumber(conn:rowexec(string.format("SELECT sum(duration) FROM page_stat_data WHERE start_time >= %d AND start_time < %d",
            os.time{ year = year, month = 1, day = 1, hour = 0 }, os.time{ year = year + 1, month = 1, day = 1, hour = 0 })) or 0)
    end) or 0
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

function Stats.duration(seconds)
    local minutes = math.floor(seconds / 60 + 0.5)
    if minutes < 60 then return minutes .. " min" end
    return string.format("%d h %d min", math.floor(minutes / 60), minutes % 60)
end

return Stats
