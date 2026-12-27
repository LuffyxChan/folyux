--[[--
The PIN lock: asked for when Folyux starts and after sleep. Loaded only when a PIN is set, or to set one.

It keeps out curious people, not someone with a cable. An empty file (or folder) named folyux-forgot-pin
beside the documents folder removes the PIN, so nobody can lock themselves out.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Event = require("ui/event")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local Widget = require("ui/widget/widget")
local lfs = require("libs/libkoreader-lfs")
local Prefs = require("folyux_prefs")
local UI = require("folyux_ui")
local Screen = Device.screen

local Lock = { FORGOT = "folyux-forgot-pin", TRIES = 5, WAIT = 30 }
local LENGTH = 4
local wrong, wait_until = 0, 0

-- The digits entered so far.
local Dots = Widget:extend{ count = 0 }
function Dots:getSize() return Geom:new{ w = UI.px(20 + 36 * (LENGTH - 1)), h = UI.px(20) } end
function Dots:paintTo(bb, x, y)
    local size, r = self:getSize(), UI.px(8)
    self.dimen = Geom:new{ x = x, y = y, w = size.w, h = size.h }
    bb:paintRect(x, y, size.w, size.h, Blitbuffer.COLOR_WHITE)
    for i = 1, LENGTH do
        bb:paintCircle(x + UI.px(10 + 36 * (i - 1)), y + UI.px(10), r, Blitbuffer.COLOR_BLACK, i <= self.count and r or UI.px(2))
    end
end

--[[--
A page with number keys. entered(page, digits) is called with four digits.
leave: { text, action } for the key at the bottom left.
]]
local Pad = InputContainer:extend{ name = "folyux_lock", covers_fullscreen = true, modal = true, prompt = "", note = nil }

function Pad:init()
    local px = UI.px
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.cells, self.digits = {}, ""
    self.dots = Dots:new{}
    local key_w, key_h = px(110), math.min(px(84), math.floor((self.dimen.h - px(190)) / 4))
    local function key(id, widget, action)
        self.cells[id] = UI.tapArea(id, widget, key_w, key_h, action)
        return self.cells[id]
    end
    local function digit(n) return key("key" .. n, UI.text(tostring(n), "serif", 30), function() self:add(n) end) end
    local keys = VerticalGroup:new{ align = "center" }
    for row = 0, 2 do keys[#keys + 1] = HorizontalGroup:new{ digit(row * 3 + 1), digit(row * 3 + 2), digit(row * 3 + 3) } end
    keys[#keys + 1] = HorizontalGroup:new{
        key("leave", UI.text(self.leave[1], "sans", 16), self.leave[2]), digit(0),
        key("delete", UI.text("Delete", "sans", 16), function() self:add() end),
    }
    self[1] = FrameContainer:new{
        width = self.dimen.w, height = self.dimen.h, bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
        UI.center(self.dimen.w, self.dimen.h, UI.column("center",
            UI.text(self.prompt, "bold", 22, self.dimen.w - px(40)), UI.gap(22), self.dots, UI.gap(12),
            UI.text(self.note or " ", "sans", 14, self.dimen.w - px(40), UI.GRAY), UI.gap(14), keys)),
    }
end

function Pad:add(n)
    if self.busy then return end
    self.digits = n and self.digits .. n or self.digits:sub(1, -2)
    self.dots.count = #self.digits
    UIManager:setDirty(self, function() return "ui", self.dots.dimen end)
    if #self.digits < LENGTH then return end
    -- The last dot is shown first.
    self.busy = true
    UIManager:tickAfterNext(function()
        self.busy = nil
        if not self.closed then self.entered(self, self.digits) end
    end)
end

function Pad:say(prompt, note)
    self.prompt, self.note = prompt or self.prompt, note
    self:refresh()
end

function Pad:refresh(mode)
    if self.closed then return end
    self:free()
    self:init()
    UIManager:setDirty(self, mode or "ui")
end

function Pad:close()
    if not self.closed then UIManager:close(self, "full") end
end

function Pad:onCloseWidget()
    self.closed = true
    if Lock.page == self then Lock.page = nil end
end

-- The app ends: this page must not keep it running.
function Pad:onExit() self:close() end
Pad.onRestart = Pad.onExit

-- What is tapped or pressed here goes no further: not to the book below either.
local INPUT = { onGesture = true, onKeyPress = true, onKeyRepeat = true, onKeyRelease = true, onTextInput = true }
function Pad:handleEvent(event)
    return InputContainer.handleEvent(self, event) or INPUT[event.handler] or false
end

UI.followScreen(Pad)

local function digest(pin, salt)
    local sha256 = require("ffi/sha2").sha256
    local hash = salt .. pin
    for _ = 1, 200 do hash = sha256(salt .. hash) end
    return hash
end

local function newSalt()
    local f = io.open("/dev/urandom", "rb")
    local bytes = f and f:read(8) or tostring(os.time())
    if f then f:close() end
    return (bytes:gsub(".", function(c) return string.format("%02x", c:byte()) end))
end

local function save(pin)
    local salt = pin and newSalt()
    Prefs.set("pin", pin and { salt = salt, hash = digest(pin, salt) } or nil)
    G_reader_settings:flush()
end

function Lock.matches(pin)
    local saved = Prefs.get("pin")
    return saved ~= nil and digest(pin, saved.salt) == saved.hash
end

-- The file for a forgotten PIN is there: removes both. A computer may have added an ending to its name.
function Lock.forgotten()
    local found
    for _, name in ipairs{ Lock.FORGOT, Lock.FORGOT .. ".txt" } do
        local path = (Device.home_dir or ".") .. "/" .. name
        if lfs.attributes(path, "mode") then
            os.remove(path)
            found = true
        end
    end
    if found and Prefs.get("pin") then
        save(nil)
        if Lock.page then Lock.page:close() end
        UI.message("The PIN was removed.")
    end
    return found
end

-- Asks for the PIN that is set, and calls right() when it was entered.
local function check(right)
    local function waiting()
        local left = wait_until - os.time()
        return left > 0 and left <= Lock.WAIT -- more: the clock was changed
    end
    local function pause(page)
        page:say(nil, "Too many wrong tries. Wait " .. Lock.WAIT .. " seconds.")
        UIManager:scheduleIn(wait_until - os.time(), function() if not page.closed then page:say() end end)
    end
    return function(page, digits)
        if waiting() then return pause(page) end
        if Lock.matches(digits) then
            wrong = 0
            return right(page)
        end
        if Lock.forgotten() then return page:close() end
        wrong = wrong + 1
        if wrong < Lock.TRIES then return page:say(nil, "That is not the PIN. Try again.") end
        wrong, wait_until = 0, os.time() + Lock.WAIT
        pause(page)
    end
end

-- Covers everything until the PIN is entered.
function Lock.show()
    if Lock.page or not Prefs.get("pin") or Lock.forgotten() then return end
    Lock.page = Pad:new{
        prompt = "Enter your PIN", locks = true,
        leave = { "Exit", function() UIManager:broadcastEvent(Event:new("Exit")) end },
        entered = check(function(page) page:close() end),
    }
    UIManager:show(Lock.page, "full")
end

--[[--
Puts the page in place while the Kindle goes to sleep, just before the sleep screen, which then lies on top.
Waking up shows this page and never what is below it.
]]
function Lock.guard()
    if Lock.guarded then return end
    Lock.guarded = true
    local Screensaver = require("ui/screensaver")
    local show = Screensaver.show
    Screensaver.show = function(...)
        Lock.show()
        return show(...)
    end
end

function Lock.start()
    Lock.guard()
    Lock.show()
end

-- Two times the same four digits.
local function choose(done)
    local first
    UIManager:show(Pad:new{
        prompt = "Choose a PIN",
        leave = { "Cancel", function() UIManager:getTopmostVisibleWidget():close() end },
        entered = function(page, digits)
            if not first then
                first = digits
                return page:say("Enter it once more")
            end
            if digits ~= first then
                first = nil
                return page:say("Choose a PIN", "That was not the same. Try again.")
            end
            save(digits)
            Lock.guard()
            page:close()
            done()
            UI.message("The PIN lock is on. Folyux asks for it when it starts and after sleep.")
        end,
    }, "full")
end

-- From the settings. done() is called after a change.
function Lock.settings(done)
    if not Prefs.get("pin") then
        local device = require("folyux_build").device
        local where = device == "Kindle" and "next to the documents folder" or device == "Kobo" and "in the top folder of the Kobo" or "in your home folder"
        return UIManager:show(require("ui/widget/confirmbox"):new{
            text = "The PIN keeps curious people out of Folyux. Someone who connects a cable can still see your files.\n\n"
                .. "If you forget it: connect to a computer and make an empty file " .. where .. ", with this name:\n" .. Lock.FORGOT
                .. "\nThe PIN is then removed the next time Folyux starts or wakes up.",
            ok_text = "Choose a PIN", ok_callback = function() choose(done) end,
        })
    end
    UI.choose("PIN lock", { { "change", "Change the PIN" }, { "off", "Turn off" } }, nil, function(action)
        UIManager:show(Pad:new{
            prompt = "Enter your PIN",
            leave = { "Cancel", function() UIManager:getTopmostVisibleWidget():close() end },
            entered = check(function(page)
                page:close()
                if action == "change" then return choose(done) end
                save(nil)
                done()
            end),
        }, "full")
    end)
end

return Lock
