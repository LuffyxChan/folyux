-- Times Home and the statistics page with years of reading behind them: a user patch, run by home.sh for any builds.
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local out = io.open(os.getenv("LOOK_OUT"), "a")
local function timed(name, f, after)
    for i = 1, 14 do
        collectgarbage() collectgarbage()
        local t = time.now()
        f(i)
        local ms = time.to_ms(time.now() - t)
        if i > 2 then out:write(string.format("%s %.2f\n", name, ms)) end -- the first ones fill caches
        if after then after() UIManager:forceRePaint() end
    end
end
local function step()
    local home, Stats = require("folyux_home").instance, require("folyux_stats")
    local n = 0
    for name in pairs(package.loaded) do if tostring(name):find("^folyux_") then n = n + 1 end end
    out:write("folyux-files-loaded ", n, "\n")
    local f = io.open("/proc/self/status")
    out:write("memory-mb ", string.format("%.1f", f:read("*a"):match("VmRSS:%s*(%d+)") / 1024), "\n") f:close()
    out:write("streak ", Stats.short().streak, "\n")
    timed("home-numbers", function() Stats.short() end)
    timed("home-redraw", function() home:refresh() UIManager:forceRePaint() end)
    local page
    timed("open-statistics", function() page = require("folyux_statspage").open(home.ui) UIManager:forceRePaint() end, function() UIManager:close(page) end)
    home:open("library") UIManager:forceRePaint()
    timed("books-redraw", function() home:refresh() UIManager:forceRePaint() end)
    out:write("done 1\n")
end
UIManager:scheduleIn(8, function()
    local ok, e = pcall(step)
    if not ok then out:write("problem ", (tostring(e):gsub("%s+", " ")), "\n") end
    out:close() UIManager:quit(0)
end)
UIManager:scheduleIn(40, function() UIManager:quit(0) end)
