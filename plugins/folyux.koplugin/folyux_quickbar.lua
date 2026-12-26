-- The reading bar at the bottom of the page: where you are in the book, and what you need while reading.
local Blitbuffer = require("ffi/blitbuffer")
local BottomContainer = require("ui/widget/container/bottomcontainer")
local Device = require("device")
local Event = require("ui/event")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local Actions = require("folyux_actions")
local Pairing = require("folyux_pairing")
local UI = require("folyux_ui")
local Screen = Device.screen

local QuickBar = InputContainer:extend{ name = "folyux_quickbar", ui = nil }

function QuickBar:buttons()
    local ui, list = self.ui, {}
    local function add(id, icon, text, action)
        list[#list + 1] = { id, icon, text, function()
            self:close()
            action()
        end }
    end
    local function send(event) return function() ui:handleEvent(Event:new(event)) end end
    add("home", "home", "Home", function() Actions.home(ui) end)
    if ui.folyux.pairing then
        local dual = ui.paging:isDualPageEnabled()
        add("style", "style", "Style", function() Actions.chooseStyle(ui) end)
        add("two_pages", dual and "one_page" or "two_pages", dual and "1 page" or "2 pages", function() Actions.twoPages(ui) end)
        add("rotate", "rotate", "Rotate", function() Actions.rotate(ui) end)
        if Pairing.chapter(ui) then add("next", "next", "Next", Actions.nextChapter) end
    else
        add("contents", "contents", "Contents", send("ShowToc"))
        add("find", "search", "Find", send("ShowFulltextSearchInput"))
        add("notes", "highlight", "Notes", function() require("folyux_highlights").open(ui) end)
        add("rotate", "rotate", "Rotate", function() Actions.rotate(ui) end)
    end
    add("text", "text", ui.rolling and "Text" or "Page", function() ui.config:onShowConfigMenu() end)
    add("menu", "settings", "Settings", function() require("folyux_menu").open(ui) end)
    return list
end

-- The chapter, the page, and a slider through the book.
function QuickBar:progress(width)
    local ui, px = self.ui, UI.px
    local pages, page = ui.document:getPageCount(), ui:getCurrentPage()
    local function caption(p)
        local chapter
        if ui.folyux.manga then chapter = ui.folyux.manga.chapter
        elseif ui.toc then chapter = ui.toc:getTocTitleByPage(p) end
        if not chapter or chapter == "" then chapter = ui.doc_props and ui.doc_props.display_title or "" end
        local where = UI.text(string.format("%d of %d", p, pages), "sans", 14)
        return UI.between(width, UI.text(chapter, "italic", 16, width - where:getSize().w - px(20)), where)
    end
    local box = UI.center(width, px(30), caption(page))
    self.cells.progress = UI.Slider:new{
        width = width, value = page, min = 1, max = math.max(2, pages), parent = self,
        inverse = ui.folyux.pairing and ui.view.inverse_reading_order or false, -- manga runs from right to left
        callback = function(p)
            box[1]:free()
            box[1] = caption(p)
            UIManager:setDirty(self, function() return "ui", box.dimen end)
        end,
        done = function(p)
            if p == ui:getCurrentPage() then return end
            if ui.link and not self.moved then ui.link:addCurrentLocationToStack() end -- so that Back returns here
            self.moved = true
            ui:handleEvent(Event:new("GotoPage", p))
        end,
    }
    return VerticalGroup:new{ align = "left", UI.gap(8), box, self.cells.progress }
end

function QuickBar:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.ges_events = {
        TapOutside = { GestureRange:new{ ges = "tap", range = self.dimen } },
        SwipeOutside = { GestureRange:new{ ges = "swipe", range = self.dimen } },
    }
    self.cells = {}
    local margin = UI.px(26)
    local progress = self:progress(self.dimen.w - 2 * margin)
    local buttons = self:buttons()
    local width = math.floor(self.dimen.w / #buttons)
    local row = HorizontalGroup:new{}
    for i, b in ipairs(buttons) do
        row[i] = UI.iconCell(b[1], b[2], b[3], width, UI.px(72), b[4])
        self.cells[b[1]] = row[i]
    end
    self.frame = FrameContainer:new{
        width = self.dimen.w, bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left", UI.rule(self.dimen.w, UI.px(2), Blitbuffer.COLOR_BLACK),
            HorizontalGroup:new{ HorizontalSpan:new{ width = margin }, progress }, row,
        },
    }
    self[1] = BottomContainer:new{ dimen = self.dimen, self.frame }
end

function QuickBar:onTapOutside(_, ges)
    if not ges or not ges.pos or not ges.pos:intersectWith(self.frame.dimen) then self:close() end
    return true
end
QuickBar.onSwipeOutside = QuickBar.onTapOutside
function QuickBar:onClose()
    self:close()
    return true
end

function QuickBar:onShow()
    UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
    return true
end

function QuickBar:onCloseWidget()
    UIManager:setDirty(nil, function() return "ui", self.frame.dimen end)
end

function QuickBar:onScreenResize() self:close() end

function QuickBar:close() UIManager:close(self) end

function QuickBar.open(ui)
    local bar = QuickBar:new{ ui = ui }
    UIManager:show(bar)
    return bar
end

return QuickBar
