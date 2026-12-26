--[[--
KOReader's full menu as pages in Folyux's style, sorted by topic (see folyux_topics.lua). With
Folyux's menus switched off, in KOReader's own order.

It is KOReader's TouchMenu with other drawing, because hundreds of options call their menu back
(updateItems, closeMenu, item_table and so on). Those keep working unchanged.
]]
local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Event = require("ui/event")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local RadioMark = require("ui/widget/radiomark")
local RightContainer = require("ui/widget/container/rightcontainer")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local TopContainer = require("ui/widget/container/topcontainer")
local TouchMenu = require("ui/widget/touchmenu")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local datetime = require("datetime")
local Prefs = require("folyux_prefs")
local Topics = require("folyux_topics")
local UI = require("folyux_ui")
local Screen = Device.screen

-- KOReader knows its groups only by their icons.
local GROUPS = {
    ["appbar.navigation"] = { "Navigation", "Contents, bookmarks, moving through the book" },
    ["appbar.typeset"] = { "Typesetting", "Fonts, styles, margins, highlights" },
    ["appbar.settings"] = { "Device and screen", "Light, Wi-Fi, gestures, language" },
    ["appbar.tools"] = { "Tools", "Statistics, plugins and extras" },
    ["appbar.search"] = { "Search", "Dictionary, Wikipedia, find text or files" },
    ["appbar.menu"] = { "Main", "History, favourites, help, exit" },
    ["plus"] = { "Files here", "Select, new folder, shortcuts" },
}
local function group(tab, reading)
    if tab.icon == "appbar.filebrowser" then
        if reading then return "File browser", "Close the book and show the files" end
        return "File list", "Cover view, sorting, what is shown"
    end
    local found = GROUPS[tab.icon]
    if found then return found[1], found[2] end
    return tab.text or "More"
end

local AllMenu = TouchMenu:extend{ name = "folyux_allmenu", covers_fullscreen = true }

function AllMenu:init()
    self.show_parent = self.show_parent or self
    self.show_parent.covers_fullscreen, self.show_parent.name = true, self.name
    self.close_callback = self.close_callback or function() UIManager:close(self.show_parent) end
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.screen_size = self.dimen
    self.ges_events = {
        Swipe = { GestureRange:new{ ges = "swipe", range = function() return self.dimen end } },
        Pan = { GestureRange:new{ ges = "pan", range = function() return self.dimen end } },
    }
    if Device:hasKeys() then
        self.key_events.Back = { { Device.input.group.Back } }
        self.key_events.NextPage = { { Device.input.group.PgFwd } }
        self.key_events.PrevPage = { { Device.input.group.PgBack } }
    end
    self.names, self.cells = {}, {}
    self.item_table_stack, self.page = {}, 1
    self.topics = Prefs.get("short_menu")
    if self.topics then self.tab_item_table = Topics.sort(self.tab_item_table) end
    if self.start_tab and not self.topics then self:switchMenuTab(math.min(self.start_tab, #self.tab_item_table)) else self:showGroups() end
end

function AllMenu:showGroups()
    self.cur_tab, self.item_table_stack, self.parent_id, self.base = 0, {}, nil, nil
    self.item_table = {}
    for i, tab in ipairs(self.tab_item_table) do
        local name, note
        if self.topics then name, note = Topics.TITLES[tab.topic], Topics.NOTES[tab.topic]
        else name, note = group(tab, require("apps/reader/readerui").instance) end
        if not self.topics or #tab > 0 then table.insert(self.item_table, { text = name, note = note, tab = i }) end
    end
    self:updateItems(1)
end

function AllMenu:getTitle()
    if self.cur_tab == 0 then return "All options" end
    local depth = #self.item_table_stack
    if depth == 0 and self.topics then return Topics.TITLES[self.tab_item_table[self.cur_tab].topic] end
    if depth == 0 then return (group(self.tab_item_table[self.cur_tab], require("apps/reader/readerui").instance)) end
    return self.names[depth] or "Options"
end

local function textOf(item) return item.text_func and item.text_func() or item.text or "" end

local function isEnabled(item)
    if item.enabled_func then return item.enabled_func() ~= false end
    return item.enabled ~= false
end

-- Its name, and what stands below it.
function AllMenu:nameOf(item)
    if item.tab or not self.topics then return textOf(item), item.note end
    return Topics.name(item)
end

function AllMenu:row(item, width, height)
    local px = UI.px
    local enabled = isEnabled(item)
    local color = enabled and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_DARK_GRAY
    local right = HorizontalGroup:new{ align = "center" }
    if item.checked_func then
        local on = item.checked_func()
        local mark = item.radio and RadioMark:new{ checked = on, enabled = enabled } or UI.Switch:new{ on = on, off_limits = not enabled }
        if item.checkmark_callback and enabled then
            mark = UI.Tap:new{ callback = function() self:onMenuSelect(item, true) end, UI.center(mark:getSize().w + px(16), height - 1, mark) }
        end
        table.insert(right, mark)
    end
    if item.sub_item_table or item.sub_item_table_func or item.tab then
        table.insert(right, UI.space(8))
        table.insert(right, UI.text("›", "sans", 18, nil, color))
    end
    local room = width - right:getSize().w - px(14)
    local text, note = self:nameOf(item)
    -- A font's name is shown in that font.
    local face = item.font_func and item.font_func(17) or UI.face("serif", 17)
    local left = TextWidget:new{ text = BD.auto(text), face = face, max_width = room, fgcolor = color }
    local shortened = left:isTruncated()
    if shortened and not item.font_func then
        left:free()
        left = TextBoxWidget:new{
            text = text, face = UI.face("serif", 14), width = room, fgcolor = color,
            height = height - px(8), height_adjust = true, height_overflow_show_ellipsis = true,
        }
    end
    if note then left = UI.column("left", left, UI.text(note, "sans", 12, room, UI.GRAY)) end
    local lines = self.item_table.lines
    local line_below = item.separator
    if lines then line_below = lines[item] end
    local line = FrameContainer:new{
        bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE, invert = self.marked == item,
        UI.center(width, height - 1, UI.between(width, left, right)),
    }
    return UI.Tap:new{
        item = item,
        callback = function() if enabled then self:onMenuSelect(item) end end,
        hold_callback = function()
            if enabled then return self:onMenuHold(item, shortened) end
            local help = item.help_text_func and item.help_text_func(self) or item.help_text
            if help then UI.message(help) end
        end,
        UI.column("left", line, UI.rule(width, 1, line_below and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_LIGHT_GRAY)),
    }
end

-- The time and battery, as in the footer of KOReader's menu: a tap shows the date, holding the battery's statistics.
function AllMenu:clock()
    local text = datetime.secondsToHour(os.time(), G_reader_settings:isTrue("twelve_hour_clock"))
    if Device:hasBattery() then text = text .. "   " .. Device:getPowerDevice():getCapacity() .. "%" end
    return UI.Tap:new{
        callback = function() UI.message(datetime.secondsToDateTime(nil, nil, true)) end,
        hold_callback = function() UIManager:broadcastEvent(Event:new("ShowBatteryStatistics")) end,
        RightContainer:new{ dimen = Geom:new{ w = UI.px(110), h = UI.px(44) }, UI.text(text, "sans", 13, nil, UI.GRAY) },
    }
end

function AllMenu:updateItems(target_page, target_item_id)
    local count = #self.item_table
    if count == 0 or self.closed then return end
    local px = UI.px
    local margin = px(26)
    self.dimen.w, self.dimen.h = Screen:getWidth(), Screen:getHeight()
    self.width, self.height = self.dimen.w, self.dimen.h
    local width, row_h, bar_h = self.dimen.w - 2 * margin, px(62), px(44)
    local height = self.dimen.h - px(72) - bar_h
    self.perpage = math.max(1, math.min(math.floor(height / row_h), self.item_table.max_per_page or math.huge))
    self.page_num = math.ceil(count / self.perpage)
    if target_item_id ~= nil then
        for i, item in ipairs(self.item_table) do
            if item.menu_item_id == target_item_id then
                target_page = math.ceil(i / self.perpage)
                break
            end
        end
    end
    self.page = math.max(1, math.min(target_page or self.page, self.page_num))

    if self[1] then self[1]:free() end
    self.cells = {}
    local function tool(id, icon, size, callback)
        self.cells[id] = UI.tapArea(id, UI.icon(icon, size), px(52), px(52), callback, true)
        return self.cells[id]
    end
    local tools = HorizontalGroup:new{
        tool("find", "search", 24, function() self:onShowMenuSearch() end), tool("close", "close", 22, function() self:closeMenu() end),
    }
    self.cells.back = UI.Tap:new{
        id = "back", callback = function() self:backToUpperMenu() end,
        hold_callback = function() if self.cur_tab ~= 0 then self:showGroups() end end,
        HorizontalGroup:new{ UI.icon("back", 24), UI.space(8), UI.text(self:getTitle(), "bold", 24, width - tools:getSize().w - px(36)) },
    }
    local rows = VerticalGroup:new{ align = "left" }
    self.item_group = rows
    for i = (self.page - 1) * self.perpage + 1, math.min(count, self.page * self.perpage) do
        local item = self.item_table[i]
        item.idx = i
        table.insert(rows, self:row(item, width, row_h))
        self.cells[#rows] = rows[#rows]
    end
    local clock = self:clock()
    self.cells.clock = clock
    local side = clock:getSize().w
    local pager = self.page_num > 1
        and UI.pager(width - 2 * side, self.page, self.page_num, function(step) self:onGotoPage(self.page + step) end, self.cells)
        or UI.center(width - 2 * side, bar_h, UI.gap(0))
    self[1] = FrameContainer:new{
        width = self.dimen.w, height = self.dimen.h, bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left", UI.gap(10),
            HorizontalGroup:new{ UI.space(26), UI.between(width, self.cells.back, tools) },
            TopContainer:new{
                dimen = Geom:new{ w = self.dimen.w, h = self.dimen.h - px(62) - bar_h - px(6) },
                HorizontalGroup:new{ align = "top", UI.space(26), rows },
            },
            HorizontalGroup:new{ UI.space(26), UI.center(side, bar_h, UI.gap(0)), pager, clock },
        },
    }
    if not self.quiet then UIManager:setDirty(self.show_parent, "ui") end
end

function AllMenu:paintTo(bb, x, y)
    if self.dimen.w ~= Screen:getWidth() or self.dimen.h ~= Screen:getHeight() then self:updateItems() end
    self.dimen.x, self.dimen.y = x, y
    self[1]:paintTo(bb, x, y)
end

function AllMenu:switchMenuTab(i)
    self.names = {}
    TouchMenu.switchMenuTab(self, i)
end

function AllMenu:onMenuSelect(item, on_mark)
    self.marked = nil
    if item.tab then return self:switchMenuTab(item.tab) end
    self.names[#self.item_table_stack + 1] = self:nameOf(item):gsub(": .*", "")
    return TouchMenu.onMenuSelect(self, item, on_mark)
end

function AllMenu:onMenuHold(item, shortened)
    if item.tab then return true end
    return TouchMenu.onMenuHold(self, item, shortened)
end

function AllMenu:backToUpperMenu(no_close)
    self.marked = nil
    -- Back to where this option was opened from, not up through KOReader's pages.
    if self.base and self.back_to and not no_close and #self.item_table_stack <= self.base then
        self:closeMenu()
        return self.back_to()
    end
    if #self.item_table_stack > 0 then return TouchMenu.backToUpperMenu(self, no_close) end
    if self.cur_tab ~= 0 then return self:showGroups() end
    if no_close then return end
    self:closeMenu()
    if self.back_to then self.back_to() end
end

-- path: "2.3.1", the numbers of the group, the option in it, and so on. slowly: one step a second, to show the way.
function AllMenu:openMenu(path, slowly)
    if self.not_shown then
        self.not_shown = nil
        UIManager:show(self.show_parent)
    end
    local steps = {}
    for number in path:gmatch("%d+") do steps[#steps + 1] = tonumber(number) end
    local function mark(i)
        self.marked = self.item_table[i]
        self:updateItems(math.ceil(i / self.perpage))
    end
    if not slowly then
        self:switchMenuTab(steps[1])
        for i = 2, #steps - 1 do self:onMenuSelect(self.item_table[steps[i]]) end
        if steps[2] then mark(steps[#steps]) end
        self.base = #self.item_table_stack
        return
    end
    local at, entered = 1, true
    self:showGroups()
    local function walk()
        if self.closed or not steps[at] or not self.item_table[steps[at]] then return end
        if entered then
            mark(steps[at])
            entered = false
            if at == #steps then return end
        else
            self:onMenuSelect(self.item_table[steps[at]])
            at, entered = at + 1, true
        end
        UIManager:scheduleIn(entered and 0.3 or 1, walk)
    end
    walk()
end

-- One topic, or one of its options. False if there is nothing in it.
function AllMenu:openTopic(topic, id)
    for i, tab in ipairs(self.tab_item_table) do
        if tab.topic == topic and #tab > 0 then
            if self.not_shown then
                self.not_shown = nil
                UIManager:show(self.show_parent)
            end
            self:switchMenuTab(i)
            for _, item in ipairs(tab) do
                if id and item.id == id then
                    self:onMenuSelect(item)
                    break
                end
            end
            self.base = #self.item_table_stack
            return true
        end
    end
    return false
end

-- One search for everything.
function AllMenu:onShowMenuSearch()
    if not self.topics then return TouchMenu.onShowMenuSearch(self) end
    local ui = require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
    self:closeMenu()
    require("folyux_menu").find(ui, self.from_home)
    return true
end

function AllMenu:onCloseWidget()
    self.closed = true
    UIManager:setDirty(nil, "ui")
end

return AllMenu
