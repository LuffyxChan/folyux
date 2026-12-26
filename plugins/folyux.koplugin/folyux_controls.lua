-- The panel at the top: light, night mode, Wi-Fi and the way to everything else.
local Blitbuffer = require("ffi/blitbuffer")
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
local datetime = require("datetime")
local Actions = require("folyux_actions")
local UI = require("folyux_ui")
local Screen = Device.screen

local Controls = InputContainer:extend{ name = "folyux_controls", ui = nil, from_home = false, fixed = false }

-- A name, a slider and its value.
function Controls:light(id, icon, text, width, value, min, max, set, shown)
    local px = UI.px
    local label_w, value_w = px(118), px(48)
    local function number(v) return UI.text(shown and shown(v) or tostring(v), "sans", 15, value_w) end
    local box = UI.center(value_w, px(44), number(value))
    local slider = UI.Slider:new{
        width = width - label_w - value_w - px(12), value = value, min = min, max = max, parent = self,
        callback = function(v)
            set(v)
            box[1]:free()
            box[1] = number(v)
            UIManager:setDirty(self, function() return "ui", box.dimen end)
        end,
    }
    self.cells[id] = slider
    return HorizontalGroup:new{
        align = "center",
        require("ui/widget/container/leftcontainer"):new{
            dimen = Geom:new{ w = label_w, h = px(44) }, HorizontalGroup:new{ UI.icon(icon, 22), UI.space(10), UI.text(text, "sans", 15) },
        },
        slider, UI.space(12), box,
    }
end

function Controls:tiles(width)
    local ui, list = self.ui, {}
    local function add(id, icon, text, action, on)
        list[#list + 1] = { id, icon, text, action, on }
    end
    local function leave(action) return function()
        self:close()
        action()
    end end
    if not self.from_home then add("home", "home", "Home", leave(function() Actions.home(ui) end)) end
    -- fixed: the window below keeps its shape
    if not self.fixed then add("rotate", "rotate", "Rotate", leave(function() Actions.rotate(ui) end)) end
    add("night", "night", "Night", function()
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        self:refresh()
    end, G_reader_settings:isTrue("night_mode"))
    if Device:hasWifiToggle() then
        add("wifi", "wifi", "Wi-Fi", leave(function() UIManager:broadcastEvent(Event:new("ToggleWifi")) end),
            require("ui/network/manager"):isWifiOn())
    end
    local first = #list + 1 -- from here on, things that open something
    if self.from_home then
        add("phone", "phone", "From phone", leave(function() require("folyux_receive").open(ui) end))
    end
    add("settings", "settings", "Settings", leave(function() require("folyux_menu").open(ui, self.from_home) end))
    add("exit", "exit", "Exit", leave(function() UIManager:broadcastEvent(Event:new("Exit")) end))
    local row, cell_w = HorizontalGroup:new{ align = "center" }, math.floor((width - UI.px(20)) / #list)
    for i, t in ipairs(list) do
        if i == first then table.insert(row, UI.center(UI.px(20), UI.px(76), UI.rule(1, UI.px(40)))) end
        self.cells[t[1]] = UI.iconCell(t[1], t[2], t[3], cell_w, UI.px(76), t[4], t[5])
        table.insert(row, self.cells[t[1]])
    end
    return row
end

function Controls:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    if Device:hasKeys() then self.key_events = { Close = { { Device.input.group.Back } } } end
    self.ges_events = {
        TapOutside = { GestureRange:new{ ges = "tap", range = self.dimen } },
        SwipeAway = { GestureRange:new{ ges = "swipe", range = self.dimen } },
    }
    self.cells = {}
    local px = UI.px
    local margin = px(26)
    local width = self.dimen.w - 2 * margin
    local props = self.ui.document and self.ui.doc_props
    local title = props and props.display_title or "Folyux"
    local right = datetime.secondsToHour(os.time(), G_reader_settings:isTrue("twelve_hour_clock"))
    if Device:hasBattery() then right = right .. "   " .. Device:getPowerDevice():getCapacity() .. "%" end
    local clock = UI.text(right, "sans", 14)
    local rows = VerticalGroup:new{
        align = "left", UI.gap(14),
        UI.between(width, UI.text(title, "bold", 18, width - clock:getSize().w - px(20)), clock), UI.gap(8),
    }
    if Device:hasFrontlight() then
        local power = Device:getPowerDevice()
        table.insert(rows, self:light("light", "light", "Brightness", width, power:frontlightIntensity(), power.fl_min, power.fl_max,
            function(v)
                if v > power.fl_min and power:isFrontlightOff() then power:turnOnFrontlight() end
                power:setIntensity(v)
            end))
        if Device:hasNaturalLight() then
            local most = power:toNativeWarmth(100)
            table.insert(rows, self:light("warmth", "warmth", "Warmth", width, power:toNativeWarmth(power:frontlightWarmth()), 0, most,
                function(v) power:setWarmth(power:fromNativeWarmth(v)) end))
        end
        table.insert(rows, UI.gap(6))
        table.insert(rows, UI.rule(width))
    end
    table.insert(rows, self:tiles(width))
    self.frame = FrameContainer:new{
        width = self.dimen.w, bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left", HorizontalGroup:new{ HorizontalSpan:new{ width = margin }, rows },
            UI.gap(4), UI.rule(self.dimen.w, px(2), Blitbuffer.COLOR_BLACK),
        },
    }
    self[1] = self.frame
end

function Controls:refresh()
    if self.closed then return end
    self:free()
    self:init()
    UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
end

function Controls:onTapOutside(_, ges)
    if not ges.pos:intersectWith(self.frame.dimen) then self:close() end
    return true
end
function Controls:onSwipeAway(_, ges)
    if ges.direction == "north" or not ges.pos:intersectWith(self.frame.dimen) then self:close() end
    return true
end
function Controls:onClose()
    self:close()
    return true
end

function Controls:onShow()
    UIManager:setDirty(self, function() return "ui", self.frame.dimen end)
    return true
end
function Controls:onCloseWidget()
    self.closed = true
    UIManager:setDirty(nil, function() return "ui", self.frame.dimen end)
end
function Controls:onScreenResize() self:close() end
function Controls:close() if not self.closed then UIManager:close(self) end end

function Controls.open(ui, from_home, fixed)
    local panel = Controls:new{ ui = ui, from_home = from_home, fixed = fixed }
    UIManager:show(panel)
    return panel
end

return Controls
