-- Speed test, loaded as a user patch by KOReader and Folyux alike: the same actions, timed the same way.
-- SPEED_FILES: folder with book.epub and comic.cbz. SPEED_OUT: file to add results to. SPEED_NAME: label.
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local files, out, name = os.getenv("SPEED_FILES"), os.getenv("SPEED_OUT"), os.getenv("SPEED_NAME")

local function write(...)
    local f = io.open(out, "a")
    f:write(name, " ", table.concat({ ... }, " "), "\n")
    f:close()
end
local function sinceStart()
    local s, u = io.open("/proc/self/stat"), io.open("/proc/uptime")
    local i, start = 2, nil
    for v in s:read("*a"):gsub("^.*%) ", ""):gmatch("%S+") do i = i + 1 if i == 22 then start = tonumber(v) end end
    local now = tonumber(u:read("*a"):match("^[%d.]+"))
    s:close() u:close()
    return (now - start / 100) * 1000
end
local function memory()
    local f = io.open("/proc/self/status")
    local kb = f:read("*a"):match("VmRSS:%s*(%d+)")
    f:close()
    return math.floor(kb / 1024)
end

-- A moment ends when the screen update that drew it has been handed to the display.
local begun, label, drawn, opening, painted
local first_paint, last_paint, paints, starting_done
local Screen, repaint = require("device").screen, UIManager._repaint
local after = Screen.afterPaint
Screen.afterPaint = function(...) painted = true return after(...) end
UIManager._repaint = function(...)
    painted = false
    repaint(...)
    local dirty = painted
    local ui = package.loaded["apps/reader/readerui"] and package.loaded["apps/reader/readerui"].instance
    if dirty and opening and ui and ui.document and ui.document.file == opening then drawn, opening = true, nil end
    if dirty and not starting_done then last_paint = sinceStart() paints = (paints or 0) + 1 first_paint = first_paint or last_paint end
    if begun and drawn then
        write(label, string.format("%.1f", time.to_ms(time.now() - begun)))
        begun, drawn = nil, nil
    end
end
-- The same conditions for both apps. This changes the test's own copy of the settings only.
local light = os.getenv("SPEED_LIGHT")
if light == "on" then G_reader_settings:delSetting("folyux_light") end -- the start-up then turns it on
if light == "off" then G_reader_settings:saveSetting("folyux_light", false) end
G_reader_settings:saveSetting("plugins_disabled", {})
-- Drawing the status bar takes time with every page, so both show the default one.
G_reader_settings:delSetting("footer")
-- The copied settings would expect a statistics file that is not in the test folder.
G_reader_settings:delSetting("statistics")
G_reader_settings:saveSetting("reader_footer_mode", 1)
G_reader_settings:saveSetting("full_refresh_count", 6)
G_reader_settings:delSetting("folyux_manga")
G_reader_settings:saveSetting("start_with", "filemanager")
G_reader_settings:saveSetting("quickstart_shown_version", 999999999999)

-- Where the start-up time goes.
write("begin", string.format("%.0f", sinceStart()))
local PluginLoader = require("pluginloader")
local spent = {}
local function timed(object, method, key)
    local original = object[method]
    object[method] = function(self, a, ...)
        local t = time.now()
        local r = { original(self, a, ...) }
        local k = type(key) == "function" and key(a) or key
        spent[k] = (spent[k] or 0) + time.to_ms(time.now() - t)
        return unpack(r)
    end
end
timed(PluginLoader, "loadPlugins", "load-plugins")
timed(PluginLoader, "createPluginInstance", function(plugin) return "make-" .. tostring(plugin.name) end)
local dofile_ = dofile
dofile = function(path)
    local name = type(path) == "string" and path:match("([%w_]+)%.koplugin/main%.lua$")
    if not name then return dofile_(path) end
    local t = time.now()
    local r = dofile_(path)
    spent["read-" .. name] = time.to_ms(time.now() - t)
    return r
end
timed(require("apps/filemanager/filemanager"), "init", "file-browser")
local function writeSpent()
    local list, all = {}, 0
    for k, v in pairs(spent) do
        if k:match("^make%-") then all = all + v if v >= 15 then list[#list + 1] = k end elseif not k:match("^read%-") or v >= 8 then list[#list + 1] = k end
    end
    write("make-all-plugins", string.format("%.0f", all))
    for _, k in ipairs(list) do write(k, string.format("%.0f", spent[k])) end
end

local function reader() return require("apps/reader/readerui").instance end
local function watch()
    local view = require("apps/reader/readerui").instance and reader().view
    if not view or view.speed_watched then return end
    view.speed_watched = true
    local paint = view.paintTo
    view.paintTo = function(...) paint(...) drawn = true end
end
local function send(...) reader():handleEvent(Event:new(...)) end
local function open(what, file)
    label, drawn, begun = "open-" .. what, nil, time.now()
    opening = files .. "/" .. file
    require("apps/reader/readerui"):showReader(opening)
end
local function turn(kind) watch() label, drawn, begun = kind, nil, time.now() send("GotoViewRel", 1) end
local function clear() -- messages of a first start
    for _ = 1, 5 do
        local w = UIManager:getTopmostVisibleWidget()
        if w and w ~= reader() and reader() then UIManager:close(w) end
    end
end

local steps = {}
local function step(wait, f) steps[#steps + 1] = { wait, f } end
step(3.5, function() starting_done = true writeSpent() write("start", string.format("%.0f", first_paint or -1)) write("start-last-paint", string.format("%.0f", last_paint or -1)) write("start-paints", paints or 0) end)
step(0.5, function() write("memory-start", memory()) open("book", "book.epub") end)
step(4, function() clear() begun = nil end)
for _ = 1, 15 do step(0.5, function() turn("turn-book") end) end
step(1, function() write("memory-book", memory()) open("comic", "comic.cbz") end)
step(4, function() clear() begun = nil send("SetScrollMode", false) send("SetZoomMode", "page") send("GotoPage", 1) end)
step(1.5, function() clear() end)
for _ = 1, 10 do step(1, function() if require("device").screen:getScreenMode() == "landscape" then send("SetRotationMode", 0) end turn("turn-page") end) end
step(1, function() send("SetRotationMode", 1) end)
step(1.5, function() clear() if not reader().paging:isDualPageEnabled() then send("SetPageMode", 2) end send("GotoPage", 1) end)
step(1.5, function() end)
for _ = 1, 6 do step(1.2, function() write("two-pages-shown", reader().paging:isDualPageEnabled() and 1 or 0) turn("turn-two-pages") end) end
step(1.2, function() write("memory-comic", memory()) send("SetRotationMode", 0) end)
step(1, function() write("done", "1") UIManager:quit(0) end)

-- Never leaves the reader stuck in the test.
UIManager:scheduleIn(120, function() write("problem", "took too long") UIManager:quit(0) end)

local i = 0
local function nxt()
    i = i + 1
    if not steps[i] then return end
    UIManager:scheduleIn(steps[i][1], function()
        local ok, err = pcall(steps[i][2])
        if not ok then write("problem", i, (tostring(err):gsub("%s+", " "))) end
        nxt()
    end)
end
nxt()
