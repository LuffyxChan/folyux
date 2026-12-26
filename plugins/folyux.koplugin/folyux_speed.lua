-- Quicker page turns, and measuring them.
local DataStorage = require("datastorage")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local Prefs = require("folyux_prefs")

local Speed = {}

--[[--
KOReader draws the next page ahead of time while the current one is read. In two-page view it picks
the wrong page at the wrong size, so that work is wasted and every turn starts from nothing.
This draws the next screen exactly as it will be shown.
]]
function Speed.prepare(ui, pairing)
    local hinting, view, paging = ui.hinting, ui.view, ui.paging
    local original = hinting.onHintPage
    hinting.onHintPage = function(self)
        if not Prefs.get("prepare_pages") or not pairing:isDual() then return original(self) end
        if not view.hinting then return true end
        local shown = paging.current_pair_base
        local after = pairing.screens[pairing:indexOf(shown) + 1]
        if not after then return true end
        local screen = pairing:screenOf(after[1])
        local zooms = paging:calculateZoomFactorForPagePair(screen)
        local function draw(i)
            -- One page at a time, so that a tap in between is not kept waiting.
            if pairing.closed or not view.hinting or not pairing:isDual() or paging.current_pair_base ~= shown then return end
            ui.document:hintPage(screen[i], zooms[i], view.state.rotation, view.state.gamma, view.state.saturation)
            if screen[i + 1] then UIManager:nextTick(function() draw(i + 1) end) end
        end
        draw(1)
        return true
    end
end

-- Milliseconds, in a small text file next to the settings.
local lines = {}
function Speed.note(...)
    if not Prefs.get("timing") or #lines > 2000 then return end
    lines[#lines + 1] = table.concat({ os.date("%H:%M:%S"), ... }, " ")
end

function Speed.flush()
    if #lines == 0 then return end
    local f = io.open(DataStorage:getDataDir() .. "/folyux-timing.txt", "a")
    if f then
        f:write(table.concat(lines, "\n"), "\n")
        f:close()
    end
    lines = {}
end

-- Time since the program was started, from the system's own records.
function Speed.sinceStart()
    local stat, uptime = io.open("/proc/self/stat"), io.open("/proc/uptime")
    if not stat or not uptime then return end
    local fields, i = {}, 2
    for field in stat:read("*a"):gsub("^.*%) ", ""):gmatch("%S+") do
        i = i + 1
        fields[i] = field
    end
    local now = tonumber(uptime:read("*a"):match("^[%d.]+"))
    stat:close()
    uptime:close()
    return fields[22] and now and math.floor((now - tonumber(fields[22]) / 100) * 1000)
end

function Speed.memory()
    local f = io.open("/proc/self/status")
    if not f then return "?" end
    local kb = f:read("*a"):match("VmRSS:%s*(%d+)")
    f:close()
    return kb and math.floor(kb / 1024) or "?"
end

function Speed.started()
    if Speed.start_noted then return end
    Speed.start_noted = true
    UIManager:tickAfterNext(function()
        Speed.note("start", "light=" .. tostring(require("folyux_light").isOn()), (Speed.sinceStart() or "?") .. "ms", "memory=" .. Speed.memory() .. "MB")
        Speed.flush()
    end)
end

-- From the tap until the page is drawn. Sending it to the screen comes on top and is always the same.
function Speed.measure(ui, pairing)
    if not Prefs.get("timing") then return end
    local view, begun = ui.view, nil
    local module = ui.paging or ui.rolling
    local turn, paint = module.onGotoViewRel, view.paintTo
    module.onGotoViewRel = function(...)
        begun = time.now()
        return turn(...)
    end
    view.paintTo = function(...)
        paint(...)
        if begun then
            local kind = not pairing and "book" or pairing:isDual() and "two-pages" or "one-page"
            Speed.note("turn", kind, string.format("%.0fms", time.to_ms(time.now() - begun)))
            begun = nil
        end
    end
end

return Speed
