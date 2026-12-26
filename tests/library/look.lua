-- User patch: opens the screens of the made-up library and saves pictures of them. Env: LOOK_OUT
local UIManager = require("ui/uimanager")
local Screen = require("device").screen
local n, out = 0, os.getenv("LOOK_OUT")
local function home() return require("folyux_home").instance end
local function shot(name) return function() n = n + 1 Screen:shot(string.format("%s/%02d-%s.png", out, n, name)) end end
local function tap(id) return function() home().cells[id].callback() end end
local steps = {
    function() for _ = 1, 5 do local t = UIManager:getTopmostVisibleWidget() if t ~= home() then UIManager:close(t) end end end,
    false, false, false, false, shot("home"), tap("tab_library"), false, false, shot("library"), tap("view"), false, false, shot("list"),
    function() require("folyux_prefs").set("library_order", "author") home():refresh() end, shot("authors"), tap("group1"), false, shot("author"),
    tap("back"), function() require("folyux_prefs").set("library_order", "title") tap("view")() end,
    function() UIManager:broadcastEvent(require("ui/event"):new("SetRotationMode", 1)) end, false, false, shot("library-sideways"), tap("tab_home"), false, false, shot("home-sideways"),
    function() UIManager:broadcastEvent(require("ui/event"):new("SetRotationMode", 0)) UIManager:ToggleNightMode() end, false, shot("home-night"),
    function() io.open(out .. "/finished", "w"):close() UIManager:quit(0) end,
}
local i = 0
local function nxt()
    i = i + 1
    if steps[i] then steps[i]() end
    if steps[i + 1] ~= nil then UIManager:scheduleIn(0.6, nxt) end
end
UIManager:scheduleIn(2, nxt)
