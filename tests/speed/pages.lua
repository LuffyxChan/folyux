-- Times opening each page of the main window: a user patch, run by pages.sh with a made-up library.
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local out = io.open(os.getenv("PAGES_OUT"), "a")
local function home() for i = #UIManager._window_stack, 1, -1 do local w = UIManager._window_stack[i].widget if w.name == "folyux_home" then return w end end end
local function timed(name, f)
    local times = {}
    for i = 1, 5 do
        local t = time.now()
        f(i)
        UIManager:forceRePaint()
        times[i] = time.to_ms(time.now() - t)
        out:write(string.format("%s-%s %.1f\n", name, i == 1 and "first" or "again", times[i]))
    end
end
local steps = {
    function() if require("folyux_index").update then require("folyux_index").update() end end,
    function() end, function() end, function() end,
    function() timed("home", function() home().tab = "" home():open("home") end) end, function() end,
    function() timed("library", function() home().tab = "" home():open("library") end) end, function() end, function() end,
    function() timed("library-with-covers", function() home().tab = "" home():open("library") end) end,
    function() timed("library-next", function() home():onSwipe(nil, { direction = "west" }) end) end, function() end, function() end,
    function() timed("manga", function() home().tab = "" home():open("manga") end) end, function() end,
    function() local c timed("controls", function() if c then UIManager:close(c) end c = require("folyux_controls").open(home().ui, true) end) end,
    function() out:write("done 1\n") out:close() UIManager:quit(0) end,
}
for i, step in ipairs(steps) do UIManager:scheduleIn(3 + i * 1.5, function() local ok, e = pcall(step) if not ok then out:write("problem ", tostring(e), "\n") end end) end
