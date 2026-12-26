-- User patch: takes the pictures for the README. Env: PICTURES_OUT, COMIC
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local Device = require("device")
local Screen = Device.screen
Device.hasKeyboard = function() return false end -- a Kindle has none, so lists show no letters
G_reader_settings:saveSetting("color_rendering", false)
local out, comic = os.getenv("PICTURES_OUT"), os.getenv("COMIC")
local files = os.getenv("KO_HOME") .. "/files/"
local function fm() return require("apps/filemanager/filemanager").instance end
local function reader() return require("apps/reader/readerui").instance end
local function top() return UIManager:getTopmostVisibleWidget() end
local function home() return require("folyux_home").instance end
local function touch(kind, x, y) UIManager:sendEvent(Event:new("Gesture", { ges = kind, pos = Geom:new{ x = x, y = y, w = 0, h = 0 }, time = time.now() })) end
local function shot(name) return function() UIManager:forceRePaint() Screen:shot(out .. "/" .. name .. ".png") end end
local function cell(id) return function() top().cells[id].callback() end end
local function clear(keep) return function() for _ = 1, 8 do local w = top() if w and w ~= keep() then UIManager:close(w) end end end end
local function send(...) reader():handleEvent(Event:new(...)) end
local function bottom() touch("tap", Screen:getWidth() / 2, Screen:getHeight() * 0.88) end
local function gesture(kind, x, y, extra)
    local ges = { ges = kind, pos = Geom:new{ x = Screen:getWidth() * x, y = Screen:getHeight() * y, w = 0, h = 0 }, time = time.now() }
    for k, v in pairs(extra or {}) do ges[k] = v end
    UIManager:sendEvent(Event:new("Gesture", ges))
end
local function open(file) return function() require("apps/reader/readerui"):showReader(files .. file) end end
local function manga()
    require("folyux_later").manga(fm())
    local Backend = require("Backend")
    local list = {}
    for i, t in ipairs{ { "The Night Walk", 2 }, { "Paper Lanterns", 0 }, { "Nine Winters", 5 }, { "The Far Harbour", 1 } } do
        list[i] = { id = "m" .. i, title = t[1], source = { id = "s", name = "Example source" }, manga_cover = "file://" .. comic .. "/cover" .. i .. ".png", unread_chapters_count = t[2], last_read = 500 - i, viewer = "Rtl" }
    end
    Backend.getBackend = function() end
    Backend.getInitialized = function() return true end
    Backend.getMangasInLibrary = function() return { type = "SUCCESS", body = list } end
    Backend.cleanup = function() end
end
local steps = {
    clear(home), function() manga() require("folyux_index").update() end, false, false, false, shot("home"),
    function() home().cells.tab_library.callback() end, false, false, false, shot("books"),
    function() home().cells.tab_manga.callback() end, false, false, false, shot("manga"),
    function() home().cells.tab_home.callback() end, false, function() touch("tap", Screen:getWidth() / 2, 20) if top() == home() then home().cells.menu.callback() end end, shot("controls"), clear(home),
    function() home().cells.menu.callback() end, function() top().cells.phone.callback() end, false, false,
    function() top().address = "http://192.168.1.20:8080/k7m2x9q4tb/" top():refresh() end, false, shot("phone"), clear(home),
    function() require("folyux_statspage").open(fm()) end, false, shot("statistics"), clear(home),
    function() require("folyux_menu").open(fm()) end, false, shot("settings"), cell("section_text"), false, shot("settings-text"), clear(home),
    open("Books/Pride and Prejudice - Jane Austen.epub"), false, false, false, clear(reader), function() send("GotoPage", 1) end, false, bottom, false, shot("reading-bar"), clear(reader),
    open("Manga/The Night Walk 01.cbz"), false, false, false, clear(reader), function() send("SetScrollMode", false) send("SetZoomMode", "page") send("GotoPage", 1) end, false, shot("comic"),
    bottom, false, shot("manga-bar"), cell("style"), false, shot("style"), clear(reader),
    function() send("GotoPage", 4) end, false, false, shot("panel-page"), function() gesture("hold", 0.28, 0.28) end, false, false,
    function() if top().name ~= "folyux_panels" then UIManager:close(top()) end end, false, shot("panel"), clear(reader), function() send("GotoPage", 1) end,
    function() send("SetRotationMode", 1) end, false, false, clear(reader),
    function() if not reader().paging:isDualPageEnabled() then send("SetPageMode", 2) end reader().folyux.pairing:joinFrom(false) send("GotoPage", 2) end, false, false, shot("two-pages"),
    function() gesture("spread", 0.42, 0.75, { distance = 260, direction = "diagonal" }) end, false, false, shot("two-pages-zoomed"),
    function() io.open(out .. "/finished", "w"):close() UIManager:quit(0) end,
}
UIManager:scheduleIn(60, function() UIManager:quit(0) end)
local i = 0
local function nxt()
    i = i + 1
    if steps[i] then local ok, e = pcall(steps[i]) if not ok then print("STEP " .. i .. ": " .. tostring(e)) end end
    if steps[i + 1] ~= nil then UIManager:scheduleIn(0.5, nxt) end
end
UIManager:scheduleIn(2, nxt)
