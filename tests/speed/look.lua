-- Times the screens KOReader and Folyux draw in the same way: a user patch, run by look.sh for any two builds.
local Menu = require("ui/widget/menu")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local out = io.open(os.getenv("LOOK_OUT"), "a")
local function top() return UIManager:getTopmostVisibleWidget() end
local function timed(name, f, after)
    for i = 1, 12 do
        collectgarbage() collectgarbage()
        local t = time.now()
        f(i)
        UIManager:forceRePaint()
        local ms = time.to_ms(time.now() - t)
        if i > 1 then out:write(string.format("%s %.2f\n", name, ms)) end -- the first one fills the font cache
        if after then after() UIManager:forceRePaint() end
    end
end
local function fm() return require("apps/filemanager/filemanager").instance end
local function entries()
    local t = {}
    for i = 1, 1000 do t[i] = { text = "Chapter " .. i .. ": a name of the usual length", mandatory = tostring(i * 7) } end
    return t
end
local function list() return Menu:new{ title = "A long list", item_table = entries(), is_borderless = true, is_popout = false, covers_fullscreen = true } end
local steps = {
    function() while top() ~= fm() and top() do UIManager:close(top()) end end,
    function() timed("open-long-list", function() UIManager:show(list()) end, function() UIManager:close(top()) end) end,
    function() local m = list() UIManager:show(m) UIManager:forceRePaint() timed("turn-list-page", function() m:onNextPage() end) UIManager:close(m) end,
    function() timed("open-full-menu", function() fm().menu:onShowMenu() end, function() fm().menu:onCloseFileManagerMenu() end) end,
    function() timed("open-question", function() UIManager:show(require("ui/widget/confirmbox"):new{ text = "Do you want to do this now?" }) end, function() UIManager:close(top()) end) end,
    function()
        G_reader_settings:saveSetting("virtual_keyboard_enabled", true)
        local d
        timed("open-keyboard", function()
            d = require("ui/widget/inputdialog"):new{ title = "Search", buttons = { { { text = "Close", id = "close", callback = function() end } } } }
            UIManager:show(d) d:onShowKeyboard()
        end, function() d:onCloseKeyboard() UIManager:close(d) end)
        d = require("ui/widget/inputdialog"):new{ title = "Search", buttons = { { { text = "Close", id = "close", callback = function() end } } } }
        UIManager:show(d) d:onShowKeyboard() UIManager:forceRePaint()
        timed("type-a-letter", function() d._input_widget.keyboard:addChar("e") end)
        d:onCloseKeyboard() UIManager:close(d)
    end,
    function()
        collectgarbage() collectgarbage()
        local f = io.open("/proc/self/status")
        out:write("memory-mb ", string.format("%.1f", f:read("*a"):match("VmRSS:%s*(%d+)") / 1024), "\n") f:close()
        out:write("done 1\n") out:close() UIManager:quit(0)
    end,
}
for i, step in ipairs(steps) do UIManager:scheduleIn(3 + i, function() local ok, e = pcall(step) if not ok then out:write("problem ", (tostring(e):gsub("%s+", " ")), "\n") end end) end
UIManager:scheduleIn(45, function() UIManager:quit(0) end)
