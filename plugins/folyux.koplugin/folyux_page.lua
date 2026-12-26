--[[--
A full-screen page in Folyux's style: a serif title, what the page builds, and a way back.

A page extends this and gives build(width, height), which returns a widget. Things to tap are kept
in self.cells by name. Several pages can lie on top of each other.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local TopContainer = require("ui/widget/container/topcontainer")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local UI = require("folyux_ui")
local Screen = Device.screen

local Page = InputContainer:extend{
    name = "folyux_page",
    covers_fullscreen = true,
    title = "",
    page = 1,  -- for pages with more than fits
    pages = 1,
}

-- Small icons at the right of the title: { id, icon, callback }
function Page:tools() return {} end

function Page:header(width)
    local px = UI.px
    local tools = HorizontalGroup:new{}
    for _, tool in ipairs(self:tools()) do
        local area = UI.tapArea(tool[1], UI.icon(tool[2], 24), px(52), px(52), tool[3], true)
        self.cells[tool[1]] = area
        table.insert(tools, area)
    end
    self.cells.close = UI.tapArea("close", UI.icon("close", 22), px(52), px(52), function() self:closeAll() end, true)
    table.insert(tools, self.cells.close)
    local room = width - tools:getSize().w - px(36)
    self.cells.back = UI.Tap:new{
        id = "back", callback = function() self:goBack() end,
        HorizontalGroup:new{ UI.icon("back", 24), UI.space(8), UI.text(self.title, "bold", 24, room) },
    }
    return UI.between(width, self.cells.back, tools)
end

function Page:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.ges_events = { Swipe = { GestureRange:new{ ges = "swipe", range = function() return self.dimen end } } }
    self.cells, self.wanted = {}, {}
    local margin = UI.px(26)
    local width = self.dimen.w - 2 * margin
    local header = self:header(width)
    local top = UI.px(10)
    local height = self.dimen.h - header:getSize().h - 2 * top
    self[1] = FrameContainer:new{
        width = self.dimen.w, height = self.dimen.h, bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left", UI.gap(10),
            HorizontalGroup:new{ HorizontalSpan:new{ width = margin }, header },
            HorizontalGroup:new{
                HorizontalSpan:new{ width = margin },
                TopContainer:new{ dimen = Geom:new{ w = width, h = height }, self:build(width, height) },
            },
        },
    }
    if #self.wanted > 0 then require("folyux_covers").request(self.wanted, function() self:refresh() end) end
end

--[[--
As many rows as fit, and the page numbers below when there are more.
make(i) returns the widget of row i, which is row_h high.
]]
function Page:list(width, height, count, row_h, make)
    local pager_h = UI.px(44)
    local fit = math.max(1, math.floor(height / row_h))
    if count > fit then fit = math.max(1, math.floor((height - pager_h) / row_h)) end
    self.pages = math.max(1, math.ceil(count / fit))
    self.page = math.max(1, math.min(self.page, self.pages))
    local column = VerticalGroup:new{ align = "left" }
    for i = (self.page - 1) * fit + 1, math.min(count, self.page * fit) do table.insert(column, make(i)) end
    if self.pages == 1 then return column end
    local rest = height - pager_h - column:getSize().h
    return UI.column("left", column, UI.center(width, rest, UI.gap(0)),
        UI.pager(width, self.page, self.pages, function(step) self:turn(step) end, self.cells))
end

function Page:turn(step)
    local page = math.max(1, math.min(self.pages, self.page + step))
    if page == self.page then return end
    self.page = page
    self:refresh()
end

function Page:onSwipe(_, ges)
    if ges.direction == "west" then self:turn(1)
    elseif ges.direction == "east" and self.page > 1 then self:turn(-1)
    elseif ges.direction == "east" then self:goBack() end
    return true
end

function Page:refresh(mode)
    if self.closed then return end
    self:free()
    self:init()
    UIManager:setDirty(self, mode or "ui")
end

function Page:onScreenResize() self:refresh() end

function Page:close()
    if self.closed then return end
    UIManager:close(self, "ui")
end

-- One step back; a page with parts of its own goes back in those first.
function Page:goBack() self:close() end

-- The cross: this page and those below it, down to the home screen or the book.
function Page:closeAll()
    local below = self.parent
    self:close()
    if below then below:closeAll() end
end

function Page:onClose()
    self:goBack()
    return true
end

function Page:onCloseWidget() self.closed = true end

function Page:onShowingReader() self:close() end
Page.onSetupShowReader = Page.onShowingReader

-- Page.show(Class, fields)
function Page.show(class, fields)
    local page = class:new(fields)
    UIManager:show(page, "ui")
    if page.opened then page:opened() end
    return page
end

UI.followScreen(Page)

return Page
