-- Reading statistics: today, the streak, the yearly goal, the last week and a calendar.
local Blitbuffer = require("ffi/blitbuffer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local VerticalGroup = require("ui/widget/verticalgroup")
local Widget = require("ui/widget/widget")
local Page = require("folyux_page")
local Stats = require("folyux_stats")
local UI = require("folyux_ui")

local StatsPage = Page:extend{ name = "folyux_stats", ui = nil, title = "Your reading", month = 0 }

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local DAYS = { "S", "M", "T", "W", "T", "F", "S" }

local function first() return G_reader_settings:readSetting("calendar_start_day_of_week") or 2 end -- 1 is Sunday

-- One bar for each day.
local Bars = Widget:extend{ width = 0, height = 0, values = nil }
function Bars:getSize() return Geom:new{ w = self.width, h = self.height } end
function Bars:paintTo(bb, x, y)
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = self.height }
    local most, cell = 1800, self.width / #self.values
    for _, v in ipairs(self.values) do most = math.max(most, v) end
    local w = math.floor(cell * 0.46)
    for i, v in ipairs(self.values) do
        local h = v > 0 and math.max(UI.px(3), math.floor(self.height * v / most)) or 0
        local left = x + math.floor((i - 1) * cell + (cell - w) / 2)
        if h > 0 then bb:paintRect(left, y + self.height - h, w, h, i == #self.values and Blitbuffer.COLOR_BLACK or UI.GRAY) end
        bb:paintRect(left, y + self.height - 1, w, 1, UI.LINE)
    end
end

function StatsPage:week(width)
    local px, days = UI.px, Stats.days(6)
    local values, names, minutes = {}, HorizontalGroup:new{}, HorizontalGroup:new{}
    local cell, total = math.floor(width / 7), 0
    for ago = 6, 0, -1 do
        local date = os.date("*t", os.time{ year = os.date("%Y"), month = os.date("%m"), day = os.date("%d") - ago, hour = 12 })
        local seconds = days[string.format("%04d-%02d-%02d", date.year, date.month, date.day)] or 0
        total = total + seconds
        values[#values + 1] = seconds
        table.insert(minutes, UI.center(cell, px(20), UI.text(seconds > 0 and tostring(math.floor(seconds / 60 + 0.5)) or " ", "sans", 11, cell, UI.GRAY)))
        table.insert(names, UI.center(cell, px(22), UI.text(DAYS[date.wday], ago == 0 and "strong" or "sans", 13)))
    end
    return VerticalGroup:new{
        align = "left",
        UI.between(width, UI.text("Last 7 days", "bold", 18), UI.text(Stats.duration(total), "sans", 14, nil, UI.GRAY)),
        UI.gap(6), minutes, Bars:new{ width = cell * 7, height = px(70), values = values }, names,
    }
end

function StatsPage:calendar(width, height)
    local px = UI.px
    local now = os.date("*t")
    local start = os.date("*t", os.time{ year = now.year, month = now.month - self.month, day = 1, hour = 12 })
    local count = os.date("*t", os.time{ year = start.year, month = start.month + 1, day = 0, hour = 12 }).day
    local read = Stats.month(start.year, start.month)
    local head = HorizontalGroup:new{}
    for _, step in ipairs{ 1, -1 } do
        local possible = step == 1 and self.month < 120 or step == -1 and self.month > 0
        local id = step == 1 and "month_before" or "month_after"
        self.cells[id] = UI.tapArea(id, UI.text(step == 1 and "‹" or "›", "sans", 26, nil, not possible and Blitbuffer.COLOR_LIGHT_GRAY or nil), px(50), px(44), function()
            if not possible then return end
            self.month = self.month + step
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
    local total, days = 0, 0
    for r = 0, rows - 1 do
        local row = HorizontalGroup:new{}
        for c = 0, 6 do
            local day = r * 7 + c - before + 1
            local inside
            if day >= 1 and day <= count then
                local seconds = read[day] or 0
                if seconds > 0 then total, days = total + seconds, days + 1 end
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
            table.insert(row, UI.center(cell, row_h, inside or UI.gap(0)))
        end
        table.insert(column, row)
    end
    return column, total, days
end

function StatsPage:build(width, height)
    local px, stats = UI.px, Stats.short()
    local wide = width > height
    local column_w = wide and math.floor((width - px(40)) / 2) or width
    local third = math.floor(column_w / 3)
    local function number(value, label)
        return UI.center(third, px(62), VerticalGroup:new{ UI.text(value, "serif", 21, third), UI.text(label, "sans", 12, third, UI.GRAY) })
    end
    self.cells.streak = UI.Tap:new{
        callback = function() self.dialog = Stats.askStreak(self.ui, function() self:refresh() end) end,
        number(stats.streak == 1 and "1 day" or stats.streak .. " days", "in a row ›"),
    }
    local top = HorizontalGroup:new{
        number(Stats.duration(stats.today), "today"), self.cells.streak,
        number(Stats.duration(Stats.year(stats.year)), "in " .. stats.year),
    }
    self.cells.goal = UI.Tap:new{
        callback = function() self.dialog = Stats.askGoal(function() self:refresh() end) end,
        UI.column("left",
            UI.between(column_w, UI.text("Books in " .. stats.year, "bold", 18),
                UI.text(stats.goal and stats.finished .. " of " .. stats.goal or stats.finished .. " finished  ·  set a goal ›", "sans", 14)),
            UI.gap(8), stats.goal and UI.Progress:new{ width = column_w, part = stats.finished / stats.goal }, UI.gap(6)),
    }
    local left = UI.column("left", top, UI.rule(column_w), UI.gap(14), self.cells.goal, UI.gap(14), self:week(column_w))
    local rest = wide and height or height - left:getSize().h - px(18)
    local calendar, total, days = self:calendar(column_w, rest - px(40))
    self.cells.details = UI.Tap:new{ callback = function() self:details() end, UI.text("Details ›", "sans", 14) }
    local right = UI.column("left", calendar, UI.gap(8),
        UI.between(column_w, UI.text(days == 0 and "Nothing read" or string.format("%s on %s", Stats.duration(total), days == 1 and "1 day" or days .. " days"), "sans", 14, nil, UI.GRAY), self.cells.details))
    if wide then return HorizontalGroup:new{ align = "top", left, UI.space(40), right } end
    return UI.column("left", left, UI.gap(18), right)
end

-- KOReader's own statistics go down to each book and hour.
function StatsPage:details()
    if self.ui.statistics then return self.ui.statistics:onShowCalendarView() end
    UI.message("The statistics plugin is switched off.")
end

function StatsPage.open(ui) return Page.show(StatsPage, { ui = ui }) end

return StatsPage
