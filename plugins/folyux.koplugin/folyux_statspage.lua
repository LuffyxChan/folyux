-- Reading statistics. "Now": today, the streak, the book being read, the last week and the yearly goal. "Calendar": a month.
local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local VerticalGroup = require("ui/widget/verticalgroup")
local Widget = require("ui/widget/widget")
local Page = require("folyux_page")
local Stats = require("folyux_stats")
local Index = require("folyux_index")
local UI = require("folyux_ui")

local StatsPage = Page:extend{ name = "folyux_stats", ui = nil, title = "Your reading", view = "now", month = 0, chosen = nil }

local MONTHS = Stats.MONTHS
local DAYS = { "S", "M", "T", "W", "T", "F", "S" }

local function first() return G_reader_settings:readSetting("calendar_start_day_of_week") or 2 end -- 1 is Sunday

-- One bar for each day, and a thin line at the daily goal.
local Bars = Widget:extend{ width = 0, height = 0, values = nil, goal = nil }
function Bars:getSize() return Geom:new{ w = self.width, h = self.height } end
function Bars:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    local most, cell = math.max(1800, self.goal or 0), self.width / #self.values
    for _, v in ipairs(self.values) do most = math.max(most, v) end
    if self.goal then bb:paintRect(x, y + self.height - math.floor(self.height * self.goal / most), self.width, math.max(1, UI.px(1)), UI.LINE) end
    local w = math.floor(cell * 0.46)
    for i, v in ipairs(self.values) do
        local h = v > 0 and math.max(UI.px(3), math.floor(self.height * v / most)) or 0
        local left = x + math.floor((i - 1) * cell + (cell - w) / 2)
        if h > 0 then bb:paintRect(left, y + self.height - h, w, h, i == #self.values and Blitbuffer.COLOR_BLACK or UI.GRAY) end
        bb:paintRect(left, y + self.height - 1, w, 1, UI.LINE)
    end
end

-- The book read last, unless that one is finished. Manga is left out.
local function reading()
    for _, entry in ipairs(require("folyux_home"):recent(3)) do
        if not entry.manga and not Index.isManga(entry) then
            if entry.finished or not entry.percent then return end
            local settings = require("docsettings"):open(entry.file)
            entry.md5 = settings:readSetting("partial_md5_checksum")
            return entry
        end
    end
end

function StatsPage:book(width, book, stats)
    local line = string.format("%d%%", math.floor(book.percent * 100 + 0.5))
    if stats.left and stats.left >= 60 then line = line .. "  ·  " .. Stats.duration(stats.left) .. " left" end
    local done = Stats.doneBy(stats.left, stats.pace)
    return UI.column("left",
        UI.text(book.title, "bold", 18, width), UI.gap(10), UI.Progress:new{ width = width, part = book.percent },
        UI.gap(8), UI.text(line, "sans", 14, width), done and UI.gap(2), done and UI.text(done, "sans", 14, width, UI.GRAY))
end

function StatsPage:week(width, stats)
    local px = UI.px
    local names, minutes = HorizontalGroup:new{}, HorizontalGroup:new{}
    local cell = math.floor(width / 7)
    for i, seconds in ipairs(stats.values) do
        local ago = 7 - i
        local date = os.date("*t", os.time{ year = os.date("%Y"), month = os.date("%m"), day = os.date("%d") - ago, hour = 12 })
        table.insert(minutes, UI.center(cell, px(20), UI.text(seconds > 0 and tostring(math.floor(seconds / 60 + 0.5)) or " ", "sans", 11, cell, UI.GRAY)))
        table.insert(names, UI.center(cell, px(22), UI.text(DAYS[date.wday], ago == 0 and "strong" or "sans", 13)))
    end
    local total = Stats.duration(stats.week)
    -- Only said when it is more, and once.
    if not (stats.cheer or ""):find("week before", 1, true) and stats.before > 0 and stats.week - stats.before >= 60 then total = total .. "  ·  " .. Stats.duration(stats.week - stats.before) .. " more than the week before" end
    self.cells.daily_goal = UI.tapArea("daily_goal", UI.text(stats.daily_goal and stats.daily_goal .. " min a day ›" or "set a daily goal ›", "sans", 14),
        math.floor(width / 2), px(32), function() self.dialog = Stats.askDailyGoal(function() self:refresh() end) end, true)
    return VerticalGroup:new{
        align = "left",
        UI.between(width, UI.text("Last 7 days", "bold", 18), self.cells.daily_goal),
        UI.text(total, "sans", 14, width, UI.GRAY),
        UI.gap(10), minutes, Bars:new{ width = cell * 7, height = px(70), values = stats.values, goal = stats.daily_goal and stats.daily_goal * 60 }, names,
    }
end

function StatsPage:goal(width, stats)
    local text = stats.finished .. " finished  ·  set a goal ›"
    if stats.goal then
        text = stats.finished .. " of " .. stats.goal
        local day, days = os.date("*t").yday, os.date("*t", os.time{ year = stats.year, month = 12, day = 31, hour = 12 }).yday
        -- Too early in the year, a pace says nothing.
        if day >= 15 and stats.finished > 0 then text = text .. "  ·  on pace for " .. math.floor(stats.finished * days / day + 0.5) end
    end
    self.cells.goal = UI.Tap:new{
        callback = function() self.dialog = Stats.askGoal(function() self:refresh() end) end,
        UI.column("left",
            UI.between(width, UI.text("Books in " .. stats.year, "bold", 18), UI.text(text, "sans", 14)),
            UI.gap(8), stats.goal and UI.Progress:new{ width = width, part = stats.finished / stats.goal }, UI.gap(6)),
    }
    return self.cells.goal
end

function StatsPage:now(width, height)
    local px = UI.px
    local book = reading()
    local stats = Stats.dashboard(book)
    local wide = width > height
    local column_w = wide and math.floor((width - px(40)) / 2) or width
    local third = math.floor(column_w / 3)
    local function number(value, label, below)
        return UI.center(third, px(80), VerticalGroup:new{
            UI.text(value, "serif", 21, third), UI.text(label, "sans", 12, third), UI.gap(2), UI.text(below, "sans", 12, third, UI.GRAY),
        })
    end
    self.cells.streak = UI.Tap:new{
        callback = function() self.dialog = Stats.askStreak(self.ui, function() self:refresh() end) end,
        number(stats.streak == 1 and "1 day" or stats.streak .. " days", "in a row ›", stats.best > 0 and "best " .. stats.best or " "),
    }
    local top = HorizontalGroup:new{
        number(Stats.duration(stats.today), "today", stats.yesterday > 0 and "yesterday " .. Stats.duration(stats.yesterday) or " "), self.cells.streak,
        number(Stats.duration(stats.year_seconds), "in " .. stats.year,
            stats.finished > 0 and stats.finished .. (stats.finished == 1 and " book" or " books") .. " finished" or " "),
    }
    local cheer = Stats.cheer(stats)
    stats.cheer = cheer
    local function part()
        return UI.column("left", UI.gap(14), UI.rule(column_w), UI.gap(14))
    end
    local left = UI.column("left", top,
        cheer and UI.gap(8), cheer and UI.lines(cheer, "italic", 16, column_w, 2, "center"),
        book and part(), book and self:book(column_w, book, stats))
    local right = UI.column("left", self:week(column_w, stats), part(), self:goal(column_w, stats))
    if wide then return HorizontalGroup:new{ align = "top", left, UI.space(40), right } end
    return UI.column("left", left, part(), right)
end

-- The month shown, a number of months before this one.
function StatsPage:shown()
    local now = os.date("*t")
    return os.date("*t", os.time{ year = now.year, month = now.month - self.month, day = 1, hour = 12 })
end

function StatsPage:calendar(width, height, wide)
    local px = UI.px
    local now = os.date("*t")
    local start = self:shown()
    local count = os.date("*t", os.time{ year = start.year, month = start.month + 1, day = 0, hour = 12 }).day
    local read, pages = Stats.month(start.year, start.month)
    local head = HorizontalGroup:new{}
    for _, step in ipairs{ 1, -1 } do
        local possible = step == 1 and self.month < 120 or step == -1 and self.month > 0
        local id = step == 1 and "month_before" or "month_after"
        self.cells[id] = UI.tapArea(id, UI.text(step == 1 and "‹" or "›", "sans", 26, nil, not possible and Blitbuffer.COLOR_LIGHT_GRAY or nil), px(50), px(44), function()
            if not possible then return end
            self.month, self.chosen = self.month + step, nil
            self:refresh()
        end)
        table.insert(head, self.cells[id])
    end
    local column = VerticalGroup:new{ align = "left", UI.between(width, UI.text(MONTHS[start.month] .. " " .. start.year, "bold", 18), head) }
    local cell = math.floor(width / 7)
    local names = HorizontalGroup:new{}
    for i = 0, 6 do table.insert(names, UI.center(cell, px(24), UI.text(DAYS[(first() - 1 + i) % 7 + 1], "sans", 12, nil, UI.GRAY))) end
    table.insert(column, names)
    local before = (start.wday - first()) % 7
    local rows = math.ceil((before + count) / 7)
    local row_h = math.min(px(50), math.floor((height - column:getSize().h) / rows))
    column:resetLayout() -- its size was asked for before it was complete
    local total = 0
    for r = 0, rows - 1 do
        local row = HorizontalGroup:new{}
        for c = 0, 6 do
            local day = r * 7 + c - before + 1
            local inside
            local seconds = day >= 1 and day <= count and read[day] or 0
            if day >= 1 and day <= count then
                total = total + seconds
                -- The longer the day's reading, the darker; the text stays readable on each.
                local shade = seconds >= 3600 and Blitbuffer.COLOR_BLACK or seconds >= 1200 and Blitbuffer.Color8(0x70)
                    or seconds > 0 and Blitbuffer.Color8(0xC8) or Blitbuffer.COLOR_WHITE
                local today = self.month == 0 and day == now.day
                local size = math.min(cell, row_h) - px(8)
                inside = require("ui/widget/container/framecontainer"):new{
                    bordersize = today and px(2) or 0, padding = 0, margin = 0, radius = px(4), background = shade,
                    UI.center(size, size, require("ui/widget/textwidget"):new{
                        text = tostring(day), face = UI.face(today and "strong" or "sans", 13),
                        fgcolor = seconds >= 1200 and Blitbuffer.COLOR_WHITE or Blitbuffer.COLOR_BLACK,
                    }),
                }
            end
            local box = UI.center(cell, row_h, inside or UI.gap(0))
            if seconds > 0 then
                box = UI.Tap:new{ id = "day" .. day, callback = function() self:pick(start, day, wide) end, box }
                self.cells["day" .. day] = box
            end
            table.insert(row, box)
        end
        table.insert(column, row)
    end
    return column, total, pages, read
end

-- A day was tapped: sideways there is room beside the calendar, upright a box says it.
function StatsPage:pick(start, day, wide)
    if wide then
        self.chosen = day
        return self:refresh()
    end
    local lines = { MONTHS[start.month] .. " " .. day, "" }
    for _, book in ipairs(Stats.day(start.year, start.month, day)) do lines[#lines + 1] = book.title .. ", " .. Stats.duration(book.seconds) end
    UI.message(table.concat(lines, "\n"))
end

-- What was read on the chosen day, or else today.
function StatsPage:chosenDay(width, read)
    local now, start = os.date("*t"), self:shown()
    local day = self.chosen or self.month == 0 and read[now.day] and now.day
    if not day then return next(read) and UI.text("Tap a day to see what was read.", "sans", 14, width, UI.GRAY) end
    local column = VerticalGroup:new{ align = "left", UI.text(MONTHS[start.month] .. " " .. day, "bold", 18), UI.gap(8) }
    for _, book in ipairs(Stats.day(start.year, start.month, day)) do
        local spent = UI.text(Stats.duration(book.seconds), "sans", 14, nil, UI.GRAY)
        table.insert(column, UI.between(width, UI.text(book.title, "serif", 15, width - spent:getSize().w - UI.px(14)), spent))
        table.insert(column, UI.gap(4))
    end
    return column
end

function StatsPage:monthView(width, height)
    local px = UI.px
    local wide = width > height
    local column_w = wide and math.floor((width - px(40)) / 2) or width
    local calendar, total, pages, read = self:calendar(column_w, wide and height or height - px(60), wide)
    local start = self:shown()
    local books = Index.finishedIn(string.format("%04d-%02d", start.year, start.month))
    local parts = {}
    if books > 0 then parts[#parts + 1] = books .. (books == 1 and " book" or " books") .. " finished" end
    if total > 0 then parts[#parts + 1] = Stats.duration(total) end
    if pages > 0 then parts[#parts + 1] = pages .. (pages == 1 and " page" or " pages") end
    self.cells.details = UI.Tap:new{ callback = function() self:details() end, UI.text("Details ›", "sans", 14) }
    local said = #parts > 0 and table.concat(parts, "  ·  ") or "Nothing read"
    if not wide then
        local room = column_w - self.cells.details:getSize().w - px(12)
        return UI.column("left", calendar, UI.gap(10), UI.between(column_w, UI.text(said, "sans", 14, room, UI.GRAY), self.cells.details))
    end
    -- Half the width is too narrow for both on one line.
    local day = self:chosenDay(column_w, read)
    return HorizontalGroup:new{ align = "top", calendar, UI.space(40),
        UI.column("left", UI.gap(10), UI.text(said, "sans", 14, column_w, UI.GRAY), UI.gap(10), self.cells.details,
            day and UI.gap(14), day and UI.rule(column_w), day and UI.gap(14), day) }
end

function StatsPage:build(width, height)
    local words = UI.words({ { "now", "Now" }, { "calendar", "Calendar" } }, self.view, function(view)
        self.view, self.chosen = view, nil
        self:refresh()
    end, self.cells, "view_")
    local rest = height - words:getSize().h - UI.px(10)
    return UI.column("left", words, UI.gap(10), self.view == "now" and self:now(width, rest) or self:monthView(width, rest))
end

-- KOReader's own statistics go down to each book and hour.
function StatsPage:details()
    if self.ui.statistics then return self.ui.statistics:onShowCalendarView() end
    UI.message("The statistics plugin is switched off.")
end

function StatsPage.open(ui) return Page.show(StatsPage, { ui = ui }) end

return StatsPage
