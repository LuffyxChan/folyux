-- Loaded by test_addon.sh as a KOReader user patch: drives untouched KOReader with the add-on, on a pretended Kobo.
local scenario, out = os.getenv("FOLYUX_SCENARIO"), os.getenv("FOLYUX_OUT")
local Device = require("device")
-- The emulator has no switch for this. Nothing of the add-on is loaded yet.
Device.isKobo = function() return true end
-- What KOReader asks of a Kobo only, and the emulator does not have.
Device.isSunxi, Device.isMTK = function() return false end, function() return false end
-- Or the add-on in normal KOReader on a Kindle, where nothing can start it again.
if scenario:match("^update_kindle") then Device.isKindle, Device.isKobo, Device.canRestart = Device.isKobo, Device.isKindle, Device.isSunxi end
local github = os.getenv("FOLYUX_GITHUB") == "1"
local Event = require("ui/event")
local Geom = require("ui/geometry")
local UIManager = require("ui/uimanager")
local time = require("ui/time")
local Screen = Device.screen
local report = io.open(out .. "/" .. scenario .. ".txt", "w")
local shots = 0

local function ok(name, cond, extra)
    report:write(cond and "PASS " or "FAIL ", scenario, ": ", name, (not cond and extra ~= nil) and (" (" .. tostring(extra) .. ")") or "", "\n")
    report:flush()
end
local function shot(name)
    shots = shots + 1
    Screen:shot(string.format("%s/%s-%02d-%s.png", out, scenario, shots, name))
end
local function top() return UIManager:getTopmostVisibleWidget() end
local function reader() local R = package.loaded["apps/reader/readerui"] return R and R.instance end
local function fm() return require("apps/filemanager/filemanager").instance end
local function send(...) reader():handleEvent(Event:new(...)) end
local function wait() end
local asked_page, asked_zoom
local function gesture(kind, x, y)
    UIManager:sendEvent(Event:new("Gesture", { ges = kind, pos = Geom:new{ x = x, y = y, w = 0, h = 0 }, time = time.now() }))
end
local function tap(widget) local d = widget.dimen gesture("tap", d.x + d.w / 2, d.y + d.h / 2) end
local function tapTop() gesture("tap", Screen:getWidth() / 2, 20) end
local function sample(name) return os.getenv("KO_HOME") .. "/files/" .. name end
-- Taps a button, and draws what follows so that the next one can be tapped right away.
local function press(id)
    UIManager:forceRePaint()
    local c = top() and top().cells and top().cells[id]
    if not (c and c.dimen.h > 0) then ok("button " .. id, false, top() and (top().name or top().text)) return false end
    tap(c)
    UIManager:forceRePaint()
    return true
end
local function is(name, note) ok(note or (name .. " opens"), top() and top().name == name, top() and (top().name or top().text or top().title)) end
local function fits() -- nothing may run off the page
    local bottom, right = 0, 0
    for _, c in pairs(top().cells) do
        if c.dimen then bottom, right = math.max(bottom, c.dimen.y + c.dimen.h), math.max(right, c.dimen.x + c.dimen.w) end
    end
    ok("everything fits on the page " .. (top().section or top().name), bottom <= Screen:getHeight() and right <= Screen:getWidth(), bottom .. " " .. right)
end
-- Everything written in a widget.
local function words(widget, found, seen)
    found, seen = found or {}, seen or {}
    if type(widget) ~= "table" or seen[widget] then return found end
    seen[widget] = true
    if type(widget.text) == "string" then found[#found + 1] = widget.text end
    for _, child in ipairs(widget) do words(child, found, seen) end
    return found
end
local function written() return table.concat(words(top()), "\n") end
-- First-run messages lie on top of the home screen.
local function atHome()
    for _ = 1, 5 do if top() and top().name ~= "folyux_home" and top() ~= fm() then UIManager:close(top()) end end
end
local function dismiss()
    for _ = 1, 5 do
        local w = top()
        if not w or w == reader() then return end
        UIManager:close(w)
    end
end
local function read(path) local f = io.open(path, "rb") if not f then return end local t = f:read("*a") f:close() return t end
local function settings() atHome() return press("menu") and press("settings") end
local function inBook() dismiss() tapTop() UIManager:forceRePaint() return press("settings") end
-- KOReader's own menu class is back in its place after Folyux has borrowed it.
local function restored(note)
    local own = package.loaded["ui/widget/touchmenu"]
    ok(note or "KOReader's menu is its own again", own ~= nil and own ~= package.loaded.folyux_allmenu and own.name ~= "folyux_allmenu")
end

-- One page at a time, as for comics; a PDF would otherwise scroll within its page.
local function pageView() if reader().paging then send("SetScrollMode", false) send("SetZoomMode", "page") end end

local S = {}

-- The sections of the settings, each one opened and left.
local function sections(want_more)
    local Topics = require("folyux_topics")
    UIManager:forceRePaint()
    local root = top()
    is("folyux_menu", "settings")
    if root.section ~= "root" then press("back") end
    for _, topic in ipairs(Topics.PLACES) do
        local id = topic[1]
        if top().cells["section_" .. id] then
            press("section_" .. id)
            is("folyux_menu")
            fits() shot(id)
            if id == "notes" then ok("no switch for the small dictionary card", not top().cells.lookup_card) end
            if id == "about" then
                local rows = top().cells
                if github then ok("no update rows", not (rows.updates or rows.update_check or rows.test_versions))
                else ok("update rows", rows.updates and rows.update_check and rows.test_versions) end
            end
            if want_more and top().cells.more then
                press("more")
                local shown = top()
                if shown.name == "folyux_allmenu" then
                    ok("More options of " .. id, true)
                    shot("more-" .. id)
                    restored()
                    for _ = 1, 4 do
                        if top().name ~= "folyux_allmenu" then break end
                        top()[1].cells.back.callback()
                        UIManager:forceRePaint()
                    end
                else
                    ok("More options of " .. id .. " says there is nothing", tostring(shown.text):find("nothing more here", 1, true), shown.name or shown.text)
                    UIManager:close(shown)
                    UIManager:forceRePaint()
                end
                is("folyux_menu", "back from More options of " .. id)
            end
            if id == "extras" then press("features") is("folyux_menu", "features") fits() press("back") end
            if id == "text" and top().cells.font then press("font") fits() shot("fonts") press("back") end
            press("back")
        end
    end
    ok("back at the start of the settings", top().name == "folyux_menu" and top().section == "root", top().name)
end

-- ---- File manager --------------------------------------------------------------------------------
S.home = {
    function() atHome() is("folyux_home", "the app starts on the home screen") shot("home") fits()
        local base = require("folyux_update").base
        if github then ok("the updater is off", base == nil) else ok("the updater is on", base == os.getenv("KO_HOME"), base) end
        ok("no note without news", not top().cells.update) press("tab_library") end,
    function() is("folyux_home", "Books") shot("library") press("tab_manga") end, wait, wait,
    function() shot("manga") ok("the owner's own comics are listed", #top().manga:items() > 0) top().manga:run(function() end) end,
    function() ok("online manga says Rakuyomi is not installed", tostring(top().text):find("Rakuyomi is not installed", 1, true), top().name or top().text)
        UIManager:close(top()) press("tab_home") end,
    function() local Actions = require("folyux_actions")
        Actions.searchBooks("sample") end, wait, wait,
    function() local match = fm().filesearcher.isFileMatch
        ok("book search leaves out KOReader's own folders", not match(fm().filesearcher, "x.epub", "/mnt/onboard/.adds/koreader/x.epub", true)
            and not match(fm().filesearcher, "x.epub", "/mnt/onboard/.kobo/x.epub", true))
        for _ = 1, 5 do if top() and top() ~= fm() and top().name ~= "folyux_home" then UIManager:close(top()) end end
        require("folyux_home").show(fm()) end, wait,
    function() top():read(sample("sample.pdf")) end, wait, wait,
    function() ok("a PDF opens from the home screen", reader() ~= nil and reader().document.file:match("pdf$")) dismiss() pageView() end,
    function() send("GotoViewRel", 1) end,
    function() ok("and turns", reader():getCurrentPage() == 2, reader():getCurrentPage()) dismiss() tapTop() UIManager:forceRePaint() press("home") end, wait, wait,
    function() is("folyux_home", "back home") top():read(sample("sample.cbz")) end, wait, wait,
    function() ok("a CBZ opens from the home screen", reader() ~= nil and reader().document.file:match("cbz$")) end,
}
S.settings = {
    function() settings() sections() end,
}
S.more = {
    function() settings() sections(true) end,
    function() settings() press("section_device") press("language") end,
    function() is("folyux_allmenu", "the language list") shot("language") restored()
        top()[1].cells.back.callback() end,
    function() for _ = 1, 3 do if top().name == "folyux_allmenu" then top()[1].cells.back.callback() UIManager:forceRePaint() end end
        is("folyux_menu", "going back leads to the settings again") press("back") press("section_notes") press("dictionaries") end,
    function() is("folyux_allmenu", "dictionaries") restored()
        top()[1]:closeMenu() end,
    function() atHome() fm().menu:onShowMenu() end,
    function() local TouchMenu = require("ui/widget/touchmenu")
        ok("KOReader's own menu is still KOReader's", getmetatable(fm().menu.menu_container[1]) == TouchMenu) fm().menu:onCloseFileManagerMenu() end,
    function() -- A menu that fails to open must not leave ours in KOReader's place.
        local AllMenu = require("folyux_allmenu")
        local init = AllMenu.init
        AllMenu.init = function() error("made to fail") end
        settings() press("section_screen")
        local good, err = pcall(press, "more")
        AllMenu.init = init
        ok("the failure is not hidden", not good and tostring(err):find("made to fail", 1, true), err)
        restored("KOReader's menu is put back after a failure")
    end,
}
local function search()
    return {
        function() if reader() then inBook() else settings() end
            if top().section ~= "root" then press("back") end
            press("find") end,
        function() local menu = require("folyux_menu").current
            menu.dialog:setInputText("language") menu.dialog.buttons[1][2].callback() end,
        function() local menu = top()
            is("folyux_menu", "search results") shot("search")
            ok("finds options of KOReader", menu.found and #menu.found > 0, menu.found and #menu.found)
            menu.found[1].callback() end, wait, wait,
        function() is("folyux_allmenu", "a result leads to the option") shot("found") restored() end,
    }
end
S.search, S.search_book = search(), search()
S.about = {
    function() settings() press("section_about") press("about") end,
    function() is("folyux_about") shot("about") fits()
        local t = written()
        ok("About says it is an add-on", t:find("add-on for KOReader", 1, true), t)
        ok("credits only what is in it", t:find("Folyux", 1, true) and t:find("AGPL", 1, true) and not t:find("rakuyomi", 1, true) and not t:find("KOReader v", 1, true), t)
        local info = github and {} or require("folyux_info")
        ok("the version is the package's own", info.version == nil and not t:find("Version", 1, true) or info.version and t:find("Version " .. info.version, 1, true), t)
        press("back") end,
    function() is("folyux_menu", "back from About")
        -- An add-on in KOReader on a Kindle must not look for the Kindle app's updates.
        local was, update, build = Device.isKindle, package.loaded.folyux_update, package.loaded.folyux_build
        Device.isKindle, package.loaded.folyux_update, package.loaded.folyux_build = Device.isKobo, nil, nil
        local way = require("folyux_build").way
        if github then ok("no updater on a Kindle either", way == nil and require("folyux_update").base == nil, way)
        else ok("on a Kindle it is still the add-on", way == "addon" and require("folyux_update").base == os.getenv("KO_HOME"), way) end
        Device.isKindle, package.loaded.folyux_update, package.loaded.folyux_build = was, update, build end,
}

-- ---- The PIN -------------------------------------------------------------------------------------
local function lock() return require("folyux_lock") end
local function enter(pin) for n in pin:gmatch("%d") do tap(top().cells["key" .. n]) end end
local function sleeps()
    G_reader_settings:saveSetting("screensaver_type", "random_image") G_reader_settings:saveSetting("screensaver_delay", "disable")
    local Screensaver = require("ui/screensaver")
    Screensaver:setup() Screensaver:show()
    UIManager:broadcastEvent(Event:new("Suspend"))
end
local function wakes() require("ui/screensaver"):close() UIManager:broadcastEvent(Event:new("Resume")) end
S.lock = {
    function() ok("asks when KOReader starts", top().name == "folyux_lock", top().name) shot("start") enter("2580") end,
    function() ok("opens", lock().page == nil, top().name) sleeps() end, wait, wakes, wait,
    function() ok("asks after sleep", top().name == "folyux_lock", top().name) enter("2580") end,
    function() atHome() settings() press("section_device") press("pin") end,
    function() top().buttons[2][1].callback() end,
    function() enter("2580") end,
    function() press("pin") end,
    function() local t = top().text or ""
        ok("says where the file for a forgotten PIN goes on a Kobo", t:find("top folder of the Kobo", 1, true) and not t:find("documents", 1, true), t)
        shot("pin") UIManager:close(top()) end,
    function() local f = io.open(sample("folyux-forgot-pin"), "w") f:close()
        require("folyux_prefs").set("pin", { salt = "ab", hash = "x" })
        ok("the file removes the PIN", lock().forgotten() and require("folyux_prefs").get("pin") == nil) end,
}

-- ---- Statistics and the phone --------------------------------------------------------------------
S.stats = {
    function() atHome() ok("the library is filled", #require("folyux_index").load() > 5, #require("folyux_index").load()) shot("home") settings() press("section_shelf") press("stats") end, wait,
    function() is("folyux_stats", "statistics") shot("now") fits()
        local d, t = require("folyux_stats").dashboard(), written()
        ok("counts what was read", d.today == 38 * 66 and d.yesterday == 20 * 66 and d.week == 138 * 66 and d.streak == 6, d.today .. " " .. d.week .. " " .. d.streak)
        ok("and shows it", t:find("best 6", 1, true) and t:find("yesterday 22 min", 1, true) and t:find("2 h 32 min", 1, true), t) press("view_calendar") end, wait,
    function() shot("calendar") fits() local day = top().cells["day" .. os.date("*t").day]
        ok("the calendar has today in it", day ~= nil) if day then day.callback() end end,
    function() ok("with its book", tostring(top().text):find("Pride and Prejudice, 42 min", 1, true), top().text or top().name) UIManager:close(top()) end,
}
local function curl(args) local p = io.popen("curl -s -m 20 " .. args) local t = p:read("*a") p:close() return t end
local web
S.phone = {
    function() atHome() press("menu") press("phone") end, wait,
    function() is("folyux_receive") web = top().address ok("shows an address", web, top().problem) shot("code") fits()
        local page = curl("'" .. tostring(web) .. "'")
        ok("the page names the device", page:find("connection to the Kobo", 1, true) and not page:find("Kindle", 1, true))
        ok("a book arrives", curl("-w ' %{http_code}' -T '" .. sample("sample.epub") .. "' '" .. tostring(web) .. "file?to=books&name=phone.epub'"):match(" 201$")) end, wait, wait,
    function() shot("received") UIManager:close(top()) end,
}

-- ---- What Rakuyomi left behind, without Rakuyomi -------------------------------------------------
local series = { id = "m1", title = "A Series", source = { id = "src", name = "Source" }, unread = 2 }
if scenario == "leftover" then
    local last = { source_id = "src", manga_id = "m1", chapter_id = "c1", title = "A Series", chapter = "Chapter 7", percent = 0.5, time = os.time(), viewer = "Rtl" }
    G_reader_settings:saveSetting("folyux_last_manga", last)
    G_reader_settings:saveSetting("folyux_recent_manga", { last })
    local data = require("datastorage")
    require("persist"):new{ path = data:getSettingsDir() .. "/folyux_manga.dat", codec = "luajit" }:save({ series })
    require("libs/libkoreader-lfs").mkdir(data:getDataDir() .. "/rakuyomi")
    local f = io.open(data:getDataDir() .. "/rakuyomi/settings.json", "w") f:write('{"preload_chapters": 2}') f:close()
end
local function message(note) ok(note, tostring(top().text):find("Rakuyomi is not installed", 1, true), top().name or top().text) end
local function close() UIManager:close(top()) end
S.leftover = {
    function() atHome() shot("home") press("current") end, wait, wait,
    function() message("Continue says Rakuyomi is not installed") close() end,
    function() is("folyux_home") ok("on the Manga page", top().tab == "manga", top().tab) shot("manga") top().manga:chapters(series) end,
    function() message("a series says so too") close() end,
    function() top().manga:options({ series = series, title = series.title }) end,
    function() top().buttons[1][1].callback() end, wait,
    function() message("Continue from the list") close() end,
    function() top().manga:more() end,
    function() top().buttons[4][1].callback() end,
    function() message("Rakuyomi's own library") close() end,
    function() local Loader = require("pluginloader")
        table.insert(Loader.disabled_plugins, { name = "rakuyomi" })
        require("folyux_actions").library() end,
    function() ok("installed and switched off is called that", top().text == "Rakuyomi is switched off.", top().text)
        table.remove(require("pluginloader").disabled_plugins) close() end,
    function() settings() press("section_manga") press("preload") end,
    function() top().buttons[4][1].callback() end, wait,
    function() message("chapters to download ahead") close() end,
}

-- ---- Updates, against a stand-in for GitHub ------------------------------------------------------
local home, plugin = os.getenv("KO_HOME"), os.getenv("FOLYUX_PLUGIN")
local kept = plugin .. ".before-update" -- the version from before, while the new one is on trial
local cache = home .. "/cache/folyux-update"
local lfs = require("libs/libkoreader-lfs")
local U, port
local function there(path) return lfs.attributes(path, "mode") ~= nil end
local function versionIn(folder) return (read(folder .. "/folyux_info.lua") or ""):match('version = "([^"]+)"') end
local function clean() return not there(cache) and not there(cache .. ".zip") and not there(cache .. ".part") end
local function pref(...) return require("folyux_prefs").set(...) end
local function serve(how) local root = "https://localhost:" .. port .. "/" .. how .. "/" U.address, U.list, U.files, U.problem = root .. "latest", root .. "list", root, nil end
local function asks(how) serve(how) return U.ask() end
local function gets(found, how) -- what the button does, without the button
    if how then serve(how) found.url = U.files .. found.url:match("[^/]+$") end
    local got = U.fetchFile(found, home .. "/cache/folyux-update.part", U.package())
    return got.done and require("folyux_swap").unpack(U.package(), found.version) or got
end
local function hubStart() os.execute("python3 '" .. os.getenv("FOLYUX_TESTS") .. "/fake_github.py' '" .. sample("hub") .. "' '" .. plugin .. "' >/dev/null 2>&1 &") end
local function hubStop() os.execute("pkill -f 'fake_github.py " .. sample("hub") .. "'") end
local function hubReady()
    U = require("folyux_update")
    port = (read(sample("hub") .. "/ports") or ""):match("^(%d+) ") ok("stand-in is there", port)
    serve("good") ok("other hosts are not asked", U.ask().problem == "address not allowed")
    local allowed = U.allowed U.allowed = function(host) return host == "localhost" or allowed(host) end
    if there("data/ca-bundle.crt") then ok("an unknown certificate is refused", (U.ask().problem or ""):find("certificate"), U.ask().problem) end -- not in every KOReader for a PC
    U.cafile = sample("hub") .. "/ca.crt"
end
local function updates() settings() press("section_about") press("updates") end
local function untouched(note) ok("the running add-on is not touched" .. (note and " by " .. note or ""), versionIn(plugin) == require("folyux_info").version and not there(plugin .. "/folyux_new.lua") and not there(kept)) end

S.update = {
    function() atHome() hubStart() pref("library_view", "list") pref("daily_goal", 25) end, wait, wait, wait, wait,
    function() hubReady()
        local found = asks("good")
        ok("finds the add-on's own file", found.version == "9.10.0" and found.addon and found.url:find("/zip-9.10.0", 1, true) and found.size < 1000000 and found.notes ~= "", found.problem or found.url)
        found = asks("small") ok("no small updates for it", found.url:find("/zip-", 1, true) and not found.small, found.url)
        ok("a release with only the Kindle's file is nothing new", asks("nofile").version == nil and not U.problem)
        for _, how in ipairs{ "same", "older", "odd", "early", "nosum", "elsewhere" } do local r = asks(how) ok("nothing new: " .. how, r.version == nil and r.problem == nil, r.problem) end
        for _, how in ipairs{ "cut", "changed", "longer", "away", "plain", "round" } do
            local r = gets(asks("good"), how) ok("bad download refused: " .. how, r.problem and not r.done and not r.problem:find("package") and clean(), r.problem) end
        ok("wrong checksum refused", gets(asks("wrongsum")).problem == "wrong checksum" and clean())
        for _, how in ipairs{ "outside", "up", "absolute", "backslash", "link", "file", "big", "nomain", "nometa", "noinfo", "version", "noaddon", "broken", "code", "text", "half" } do
            local r = gets(asks("zip" .. how)) ok("bad package refused: " .. how, (r.problem or ""):find("^bad package") and not r.done and clean(), r.problem)
        end
        ok("nothing written outside", not there(home .. "/evil.lua") and not there(home .. "/cache/evil.lua") and not there("/tmp/folyux-evil.lua") and not there("folyux-evil"))
        untouched("bad packages") end,
    function() local P, Swap = require("folyux_prefs"), require("folyux_swap")
        U.setTests(true) local found = asks("tests") ok("offers the newest test version", found.version == "9.10.0-test10" and found.url:find("/zip-9.10.0-test10", 1, true), found.problem or found.version)
        P.set("update", found) ok("not ready before it is unpacked", not U.ready() and U.note() == "Update available")
        ok("unpacked", gets(found).done and Swap.waiting() == "9.10.0-test10" and U.ready() and U.note() == "Update ready", U.problem)
        ok("the zip is gone", not there(cache .. ".zip"))
        U.setTests(false) ok("test versions switched off: it will not be installed", clean() and not U.ready() and not U.found())
        P.set("update", asks("good")) ok("again with a finished version", gets(U.found()).done and U.ready())
        os.remove(cache .. "/ready") ok("without the marker it is not ready", not U.ready())
        local f = io.open(cache .. "/ready", "w") f:write("9.10") f:close() ok("nor with half of one", Swap.waiting() == nil and not U.ready())
        found = U.found() found.addon = nil ok("what the Kindle app found is not used", U.found() == nil and U.note() == nil)
        Swap.forget() P.set("update", nil) ok("nothing left", clean()) serve("same") updates() end, wait, wait,
    function() is("folyux_updatepage") ok("newest", not U.found() and not U.state and not U.problem, U.problem) fits() serve("zipbroken") press("check") end, wait, wait,
    function() ok("offers it", U.found() and top().cells.load, U.problem) shot("found") fits() press("load") end, wait, wait, wait,
    function() ok("a package that can't be used is called that", not U.state and tostring(U.problem):find("can't be used", 1, true) and clean() and not U.ready(), U.problem) shot("bad") fits()
        ok("and offered again", top().cells.load) serve("slow") U.check(function() top():refresh() end) end, wait, wait,
    function() press("load") end, wait, wait, wait,
    function() ok("downloads", U.state == "loading" and U.percent > 0, U.percent) shot("loading") fits() press("cancel") end,
    function() ok("cancelled, nothing left", not U.state and clean() and require("pluginshare").pause_auto_suspend ~= true)
        local util = require("util") local usage = util.diskUsage
        util.diskUsage = function() return { available = 5 * 1024 * 1024 } end press("load") util.diskUsage = usage end, wait,
    function() ok("not enough space", not U.state and (U.problem or ""):find("Please free about 1 MB on the Kobo", 1, true), U.problem) shot("space") fits()
        serve("good") U.check(function() top():refresh() end) end, wait, wait,
    function() local Swap = require("folyux_swap") local unpack = Swap.unpack
        Swap.unpack = function(...) local got = unpack(...) os.execute("sleep 9") return got end press("load") Swap.unpack = unpack end, wait, wait, wait,
    function() ok("unpacked, and not finished yet", U.state == "loading" and require("folyux_swap").waiting() == "9.10.0", U.problem) press("cancel")
        ok("cancelled then, it does not wait for the next start", not U.state and clean() and not U.ready()) end,
    function() press("load") end, wait, wait, wait,
    function() ok("downloaded and unpacked", U.ready() and versionIn(cache .. "/folyux.koplugin") == "9.10.0" and there(cache .. "/folyux.koplugin/folyux_new.lua"), U.problem) untouched("the download")
        local t = written() ok("says how it goes on", t:find("Restart KOReader to install it. Your books and settings stay.", 1, true), t) ok("and the button too", select(2, t:gsub("Restart KOReader", "")) == 2, t) shot("ready") fits()
        UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end,
    function() shot("sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end,
    function() top():closeAll() atHome() require("folyux_home").instance:refresh() end, wait,
    function() is("folyux_home") ok("Home says it is ready", top().cells.update and U.note() == "Update ready") shot("home-ready") fits() hubStop() press("update") end, wait,
    function() is("folyux_updatepage", "the note opens the page") end,
}
-- The same on a pretended Kindle: the Kindle app's file is there too and must not be taken.
S.update_kindle = {
    function() atHome() hubStart() end, wait, wait, wait, wait,
    function() hubReady()
        ok("a Kindle with normal KOReader", Device:isKindle() and not Device:isKobo() and require("folyux_build").device == "Kindle" and require("folyux_build").way == "addon")
        ok("its files are KOReader's, not the launcher's", U.base == home and U.package():sub(1, #home) == home, U.package())
        for _, how in ipairs{ "good", "small", "othersmall" } do local found = asks(how) ok("takes the add-on's file: " .. how, found.addon and not found.small and found.url:find("/zip-", 1, true), found.url) end
        ok("never the Kindle app's", asks("nofile").version == nil)
        serve("good") updates() end, wait, wait,
    function() press("load") end, wait, wait, wait,
    function() ok("ready", U.ready(), U.problem) ok("nothing for the launcher", not there("/mnt/us/folyux-install.tar"))
        ok("offers to close where a restart is not possible", written():find("Close KOReader", 1, true), written()) shot("ready") hubStop() end,
}

-- What runs after a start, and that nothing of the change is left.
local drawn, first_removed -- the last screen that was drawn, and the one that was there when the old version went
local function runs(version, note)
    local info = require("folyux_info")
    ok(note, info.version == version and versionIn(plugin) == version and require("folyux_build").info == info, info.version)
    ok("its own files, all of them", there(plugin .. "/folyux_new.lua") == (version == "9.10.0") and there(plugin .. "/main.lua") and there(plugin .. "/folyux_ui.lua"))
end
-- After a stop, what was unpacked can stay in the cache until the next download. Without the marker it is not used.
local function tidy()
    if scenario:match("^stop") then ok("nothing left beside it, and nothing waits", not there(kept) and not there(cache .. "/ready"))
    else ok("nothing left of the change", clean() and not there(kept)) end
end
local function noNote() ok("nothing to say about it", U.note() == nil and U.failed() == nil and not (top().cells and top().cells.update), U.note()) end
local before, after = os.getenv("FOLYUX_VERSION"), "9.10.0"
S.update_after = {
    function() U = require("folyux_update") atHome() is("folyux_home", "the new version starts on the home screen") runs(after, "the new version runs") shot("home") noNote()
        ok("settings are kept", require("folyux_prefs").get("library_view") == "list" and require("folyux_prefs").get("daily_goal") == 25)
        ok("no longer newer", not U.found() and not U.ready()) end, wait,
    function() tidy() ok("the old version went after the first screen", first_removed == "folyux_home", first_removed) settings() press("section_about") press("about") end,
    function() ok("About says so", written():find("Version " .. after, 1, true), written()) shot("about") end,
}
local function swapped(note) -- a new version that was put in place at this start
    return { function() U = require("folyux_update") atHome() is("folyux_home") runs(after, note) noNote() end, wait, wait, function() tidy() settings() is("folyux_menu", "the settings open") end }
end
S.update_kindle_after, S.update_extra = swapped("the new version runs"), swapped("a folder in extra_plugin_paths is changed where it is")
S.update_book = {
    function() U = require("folyux_update") ok("a book opens with the new version", reader() ~= nil) runs(after, "the new version runs in the book") dismiss() end, wait, wait,
    function() tidy() send("GotoViewRel", 1) end, function() ok("page turn", reader():getCurrentPage() == 2) end,
}
-- The new version does not load, or can't be moved: the old one goes on, and says so once.
local function stays(words)
    return {
        function() U = require("folyux_update") pref("update", { version = after, size = 1000000, addon = true, notes = "", url = "" })
            atHome() require("folyux_home").instance:refresh() is("folyux_home") runs(before, "the version from before runs") tidy() untouched()
            ok("nothing of the new version is loaded", not package.loaded.folyux_new and not U.ready())
            ok("Home says it did not work", top().cells.update and U.note() == "Update failed", U.note()) shot("home") fits() press("update") end, wait,
        function() is("folyux_updatepage") local t = written() ok("and the page says why", t:find(words, 1, true), t) ok("it can be tried again", top().cells.load) shot("why") fits() press("back") end,
        function() is("folyux_home") UIManager:forceRePaint() ok("said once", U.note() == "Update available" and written():find("Update available", 1, true) and not written():find("Update failed", 1, true), written()) press("update") end, wait,
        function() ok("and not on the page again", not written():find(words, 1, true)) press("back") end,
        function() settings() is("folyux_menu", "the settings open") press("back") atHome() press("tab_library") end,
        function() is("folyux_home", "Books") top():read(sample("sample.pdf")) end, wait, wait,
        function() ok("a book opens", reader() ~= nil) end,
    }
end
S.update_fails, S.update_nothing = stays("did not start, so " .. before .. " was put back"), stays("did not start, so " .. before .. " was put back")
local fails_later = { "crash", "init", "paint", "soon", "pin", "opens" }
for _, how in ipairs(fails_later) do S["update_" .. how .. "_after"] = stays("did not start, so " .. before .. " was put back") end
S.update_drives = stays("so nothing was changed. KOReader's cache and this plugin are on different drives")
-- The start after that one, and other starts of the old version.
local function still(note)
    return { function() U = require("folyux_update") atHome() is("folyux_home") runs(before, note) tidy() ok("no second try", not U.ready()) ok("and nothing said", U.failed() == nil, U.failed()) shot("home") end }
end
S.update_fails_after, S.update_older = still("the version from before still runs"), still("a version that is not newer is not put in place")
S.update_github = { function() atHome() is("folyux_home")
    ok("a folder copied from the source is left alone", require("folyux_build").way == nil and there(plugin .. "/main.lua") and not there(plugin .. "/folyux_new.lua"))
    ok("so is what lies beside it", there(kept .. "/mine.txt") and read(cache .. "/ready") == after .. "\n") end, wait, wait, wait,
    function() ok("later too", there(kept .. "/mine.txt")) end }
-- All but one of them end KOReader before this can be said.
local function ended() ok("KOReader ended", false, top() and top().name) end
S.update_crash, S.update_paint, S.update_soon, S.update_opens = { ended }, { ended }, { wait, wait, ended }, { wait, wait, ended }
S.update_init = { function() ok("KOReader starts without Folyux", fm().folyux == nil and versionIn(plugin) == after and there(kept .. "/main.lua")) end }
-- Under the PIN page nothing of the home screen is drawn, so the trial goes on for as long as that takes.
S.update_pin = { wait, wait, wait, function() ok("still on trial while the PIN is asked for", top().name == "folyux_lock" and there(kept .. "/folyux_trial")) enter("2580") end, wait, ended }
-- KOReader is left right after the first screen was drawn: see where the drawing is watched.
S.update_quick, S.update_quick_book, S.update_quick_pin = { ended }, { ended }, { ended }
local LEAVE = { update_quick = { "folyux_home", "Exit" }, update_quick_book = { "book", "Restart" }, update_quick_pin = { "folyux_lock", "Exit" } }
for name in pairs(LEAVE) do S[name .. "_after"] = swapped("the new version stays") end
-- After KOReader was killed in the middle of the change.
S.stop_old = still("the version from before runs")
S.stop_back = { function() U = require("folyux_update") atHome() runs(before, "stopped before its first screen, the new version is put back") tidy()
    ok("and that is said", U.note() == "Update failed", U.note()) end }
S.stop_new = swapped("the new version runs")
S.stop_none = { function() ok("KOReader starts without Folyux", fm() ~= nil and fm().folyux == nil and not package.loaded.folyux_home, top() and top().name) shot("koreader")
    ok("and its folder is not there", not there(plugin)) end }

-- An update that was downloaded before this start.
if os.getenv("FOLYUX_ZIP") then
    local path = package.path
    package.path = plugin .. "/?.lua;" .. path
    local got = require("folyux_swap").unpack(os.getenv("FOLYUX_ZIP"), os.getenv("FOLYUX_ZIP_VERSION"))
    package.loaded.folyux_swap, package.path = nil, path
    ok("an update waits", got.done and read(cache .. "/ready"), got.problem)
end
-- Counts what is renamed and removed for the change. FOLYUX_STOP=rename1 kills KOReader right after the first rename.
if plugin and scenario:match("^update") or os.getenv("FOLYUX_STOP") then
    local ffi, count = require("ffi"), { rename = 0, remove = 0 }
    local repaint = UIManager._repaint
    function UIManager:_repaint(...)
        repaint(self, ...)
        for _, window in ipairs(self._window_stack) do
            local widget = window.widget
            if widget.name == "folyux_home" or widget.name == "folyux_lock" then drawn = widget.name elseif widget == reader() then drawn = "book" end
        end
        local leave = LEAVE[scenario]
        if leave and drawn == leave[1] then
            LEAVE[scenario] = nil
            UIManager:nextTick(function()
                ok("on trial when the first screen was drawn", versionIn(plugin) == after and there(kept .. "/folyux_trial"))
                report:write("DONE ", scenario, "\n") report:flush()
                -- KOReader's own messages of a first start would keep it open.
                for i = #self._window_stack, 1, -1 do
                    local widget = self._window_stack[i].widget
                    if widget ~= fm() and widget ~= reader() and not tostring(widget.name):find("^folyux") then self:close(widget) end
                end
                UIManager:broadcastEvent(Event:new(leave[2]))
            end)
        end
    end
    for name in pairs(count) do
        local original = os[name]
        os[name] = function(path, ...)
            local ours = path:sub(1, #cache) == cache or path:sub(1, #plugin) == plugin
            if name == "remove" and not first_removed and path:sub(1, #kept + 1) == kept .. "/" then
                first_removed = drawn or "nothing"
            end
            local good, err, code = original(path, ...)
            if ours then
                count[name] = count[name] + 1
                if os.getenv("FOLYUX_STOP") == name .. count[name] then
                    ok("stopped after " .. name .. " " .. count[name] .. ": " .. path:gsub("^.*/(cache/)", "%1"), true)
                    ffi.C.kill(ffi.C.getpid(), 9)
                end
            end
            return good, err, code
        end
    end
end
-- Home would ask the real GitHub by itself.
do
    local all = G_reader_settings:readSetting("folyux") or {}
    all.update_day = os.date("%Y-%m-%d")
    G_reader_settings:saveSetting("folyux", all)
end

-- ---- Leaving from every place --------------------------------------------------------------------
local function leaving(steps, how)
    table.insert(steps, function()
        report:write("DONE ", scenario, "\n")
        report:flush()
        UIManager:scheduleIn(6, function() ok("the app ends", false, top() and top().name) os.exit(3) end)
        how()
    end)
    return steps
end
local function exit() UIManager:broadcastEvent(Event:new("Exit")) end
S.exit_home = leaving({ function() atHome() press("menu") end }, function() press("exit") end)
S.exit_settings = leaving({ function() settings() press("section_extras") end }, exit)
S.exit_more = leaving({ function() settings() press("section_screen") press("more") end, function() is("folyux_allmenu") end }, exit)
-- The button on the update page restarts KOReader, or closes it.
S.update, S.update_kindle = leaving(S.update, function() press("finish") end), leaving(S.update_kindle, function() press("finish") end)
S.exit_book = leaving({ function() atHome() top():read(sample("sample.epub")) end, wait, wait, function() dismiss() tapTop() end }, function() press("exit") end)

-- ---- Books ---------------------------------------------------------------------------------------
local function book(kind)
    return {
        function() ok("opens", reader() ~= nil and reader().document.file:match(kind .. "$"), top() and (top().name or top().text)) dismiss() pageView() end,
        function() dismiss() send("GotoViewRel", 1) end,
        function() ok("page turn", reader():getCurrentPage() == 2, reader():getCurrentPage()) shot("page2") inBook() end,
        function() sections(true) end,
        function() ok("the book is still there", reader() ~= nil) end,
    }
end
S.epub, S.pdf, S.cbz = book("epub"), book("pdf"), book("cbz")

-- ---- Beside the original Rakuyomi, Comic Reader and LeadingMangaZoom ------------------------------
-- "beside_": all three as they come. "alone_": only Rakuyomi. Nothing is asked of a manga source.
local alone = scenario:match("^alone_") ~= nil
local function mid() return Screen:getWidth() / 2, Screen:getHeight() / 2 end
local function pinch(kind, distance)
    local x, y = mid()
    UIManager:sendEvent(Event:new("Gesture", { ges = kind, pos = Geom:new{ x = x, y = y, w = 0, h = 0 }, distance = distance, direction = "diagonal", time = time.now() }))
end
local function tapBottom() gesture("tap", Screen:getWidth() / 2, Screen:getHeight() * 0.88) end
local function sideways() return Screen:getWidth() > Screen:getHeight() end
local function home(note) is("folyux_home", note) end
local function engine(note)
    local Backend = require("Backend")
    ok(note, Backend.getInitialized(), Backend.getInitialized() or Backend.getLogs and Backend.getLogs())
    return Backend
end
-- A window of Rakuyomi's, known by its class.
local function window(module, note) ok(note, getmetatable(top()) == require(module), top() and (top().name or top().text or top().title)) end
local function started()
    ok("Rakuyomi is loaded", fm().rakuyomi ~= nil)
    local loaded = {}
    for _, plugin in ipairs(require("pluginloader").enabled_plugins) do loaded[plugin.name] = true end
    -- Older KOReader goes by the name in a plugin's own file, where Comic Reader has a typo.
    ok("the other plugins are " .. (alone and "not there" or "loaded"), (loaded.comicreader or loaded.comcireader or false) == not alone
        and (loaded.leadingmangazoom == true) == not alone)
end
local function mangaPage(list)
    table.insert(list, 1, function() atHome() press("tab_manga") end)
    table.insert(list, 2, wait)
    table.insert(list, 3, wait)
    return list
end
S.beside_home = leaving({
    function() atHome() home("the app starts on the home screen") started() shot("home") fits() press("tab_manga") end, wait, wait,
    function() local Backend = engine("Rakuyomi's engine runs")
        local response = Backend.getMangasInLibrary()
        ok("and answers with an empty library", response.type == "SUCCESS" and #response.body == 0, response.message)
        home("no error page") shot("manga") fits()
        local items = top().manga:items()
        ok("no problem and no series, only the owner's comic", top().manga.known and not top().manga.problem and #items == 1 and items[1].book ~= nil, top().manga.problem or #items)
        press("tab_home") end,
    function() home("back on Home") press("menu") end,
}, function() press("exit") end)
local function openAndClose(row, module, note, how)
    return function() press("more") top().buttons[row][1].callback() end, wait, wait,
        function() window(module, note .. " opens") shot(module) how(top()) end, wait, wait,
        function() home("and back from it") ok("on the Manga page", top().tab == "manga", top().tab) end
end
do
    local list = {}
    for _, f in ipairs{ { openAndClose(4, "LibraryView", "Rakuyomi's own library", function(w) w:onClose() end) },
            { openAndClose(3, "Settings", "Rakuyomi's settings", function(w) w:onReturn() end) },
            { openAndClose(2, "InstalledSourcesListing", "the list of sources", function(w) w:onReturn() end) } } do
        for _, step in ipairs(f) do list[#list + 1] = step end
    end
    S.beside_library = leaving(mangaPage(list), exit)
end
do
    local list = mangaPage(search())
    for _, step in ipairs{
        function() for _ = 1, 3 do if top().name == "folyux_allmenu" then top()[1].cells.back.callback() UIManager:forceRePaint() end end
            settings() if top().section ~= "root" then press("back") end sections(true) end,
        function() settings() if top().section ~= "root" then press("back") end press("section_manga") shot("settings-manga") press("more") end,
        function() is("folyux_allmenu", "More options of Manga") shot("more-manga")
            ok("Rakuyomi is among them", written():find("Rakuyomi", 1, true), written())
            top()[1].cells.back.callback() end,
        -- The row is there once the number has been set.
        function() is("folyux_menu", "and back") require("folyux_actions").setRakuyomiSetting("preload_chapters", 1) press("back") press("section_manga") end,
        function() press("preload") end,
        function() ok("asks how many chapters to download ahead", top().buttons and #top().buttons >= 4, top().name or top().text) top().buttons[3][1].callback() end, wait,
        function() local response = engine("the engine runs").getSettings()
            local shown = require("folyux_actions").rakuyomiSetting("preload_chapters")
            ok("the engine keeps the choice", response.type == "SUCCESS" and shown ~= nil and response.body.preload_chapters == shown, response.message or shown) end,
    } do list[#list + 1] = step end
    S.beside_menus = leaving(list, exit)
end
local function comic()
    local pairing = function() return reader().folyux.pairing end
    return {
        function() atHome() started() top():read(sample("series/panels.cbz")) end, wait, wait,
        function() ok("a CBZ opens from the home screen", reader() ~= nil and reader().document.file:match("cbz$"), top() and (top().name or top().text))
            ok("two-page view is " .. (alone and "not offered" or "there"), (pairing() ~= nil) == not alone)
            dismiss() pageView() end,
        function() dismiss() shot("open") send("GotoViewRel", 1) end,
        function() ok("turns", reader():getCurrentPage() == 2, reader():getCurrentPage()) send("GotoViewRel", -1) end,
        function() ok("and back", reader():getCurrentPage() == 1) tapBottom() end,
        function() is("folyux_quickbar", "the bottom bar") shot("bar") fits()
            if alone then press("rotate") else press("two_pages") end end, wait, wait,
        function() ok("sideways", sideways()) if not alone then ok("with two pages", reader().paging:isDualPageEnabled()) end
            dismiss() send("GotoPage", 3) end,
        function() shot("sideways") asked_page = reader():getCurrentPage() send("GotoViewRel", 1) end,
        function() ok("turns sideways", reader():getCurrentPage() > asked_page, reader():getCurrentPage()) pinch("spread", 200) end, wait,
        -- LeadingMangaZoom as it comes zooms its own way here, and pinching leaves that.
        function() shot("sideways-zoomed") ok("spreading two pages or a wide screen does no harm", reader() ~= nil)
            if top() ~= reader() then gesture("tap", mid()) else pinch("pinch", 400) end end, wait,
        function() dismiss() tapBottom() end,
        function() if alone then press("rotate") else press("two_pages") end end, wait,
        function() dismiss() if not alone then ok("one page again", not reader().paging:isDualPageEnabled()) tapBottom() end end,
        function() if not alone then press("rotate") end end, wait,
        function() ok("upright", not sideways()) dismiss() pageView() send("GotoPage", 1) end,
        function() gesture("hold", Screen:getWidth() * 0.8, Screen:getHeight() * 0.2) end,
        function() if top().name ~= "folyux_panels" then UIManager:close(top()) end end,
        -- Without Comic Reader, Folyux adds nothing for comics, so this is KOReader's own panel zoom or nothing.
        function() if alone then ok("holding does no harm", reader() ~= nil) return end
            is("folyux_panels", "holding a panel shows it") shot("panel") gesture("tap", Screen:getWidth() * 0.15, Screen:getHeight() / 2) end,
        function() if alone then dismiss() return end is("folyux_panels", "and the next one") gesture("hold", mid()) end,
        function() ok("back on the page", top() == reader()) asked_zoom = reader().view.state.zoom pinch("spread", 200) end, wait,
        function() shot("zoomed")
            -- Zooming is LeadingMangaZoom's part, which is not there alone.
            if alone then ok("spreading does no harm", reader() ~= nil) else
                ok("spreading enlarges the page", reader().view.state.zoom > asked_zoom * 1.05 or top() ~= reader(), asked_zoom .. " " .. reader().view.state.zoom) end
            if top() ~= reader() then gesture("tap", mid()) else pinch("pinch", 400) end end, wait,
        function() dismiss() send("GotoPage", 3) end,
        function() tapBottom() end,
        function() press("home") end, wait, wait,
        function() home("closing it leads home") shot("home-after") press("current") end, wait, wait,
        function() ok("Continue opens it again", reader() ~= nil and reader().document.file:match("panels.cbz$"), top() and (top().name or top().text))
            ok("where it was left", reader():getCurrentPage() == 3, reader():getCurrentPage()) dismiss() end,
    }
end
S.beside_cbz, S.alone_cbz = leaving(comic(), exit), leaving(comic(), exit)
-- LeadingMangaZoom as it comes turns a sideways screen back for upright pages (in our app that is off). Said here,
-- not judged: it is that plugin's own setting. The other scenarios have it off, so that two pages can be tried.
if scenario == "beside_cbz" then
    local file = require("luasettings"):open(require("datastorage"):getSettingsDir() .. "/leadingmangazoom.lua")
    file:saveSetting("autorotate_enabled", false)
    file:flush()
end
S.beside_rotate = leaving({
    function() atHome() top():read(sample("series/panels.cbz")) end, wait, wait,
    function() dismiss() tapBottom() end,
    function() press("two_pages") end, wait, wait,
    function() report:write("INFO ", scenario, ": with LeadingMangaZoom as it comes, \"2 pages\" leaves the screen ",
        sideways() and "sideways" or "upright", ", two pages ", reader().paging:isDualPageEnabled() and "on" or "off", "\n")
        shot("two-pages") ok("and the book stays open", reader() ~= nil) dismiss() end,
}, exit)

-- A saved series, as fakeLibrary in app_driver.lua does it: only what would ask a source is replaced.
local function fakeSeries()
    local Backend = require("Backend")
    local chapters = {}
    for i = 1, 2 do
        chapters[i] = { id = "c" .. i, source_id = "src", manga_id = "m1", chapter_num = i, title = "Chapter " .. i, lang = "en",
            read = false, downloaded = true, locked = false, file = sample("series/ch" .. i .. ".cbz") }
    end
    Backend.getMangasInLibrary = function() return { type = "SUCCESS", body = { { id = "m1", title = "A Series", source = { id = "src", name = "Source" }, unread_chapters_count = 2, last_read = 1 } } } end
    Backend.listCachedChapters = function() return { type = "SUCCESS", body = chapters } end
    Backend.refreshChapters = function() return { type = "SUCCESS", body = {} } end
    Backend.updateLastReadChapter = function() return { type = "SUCCESS" } end
    Backend.markChapterAsRead = function() return { type = "SUCCESS" } end
end
local function chapterOpen(n, note)
    ok(note, reader() ~= nil and reader().document.file:match("series/ch" .. n .. ".cbz$"), top() and (top().name or top().text))
    local last = G_reader_settings:readSetting("folyux_last_manga") or {}
    ok("kept for Home with the series' name", last.chapter_id == "c" .. n and last.title == "A Series", tostring(last.chapter_id) .. " " .. tostring(last.title))
end
S.beside_series = leaving({
    function() atHome() fakeSeries() press("tab_manga") end, wait, wait,
    function() home("Manga") ok("the saved series is listed", top().manga:items()[1].title == "A Series" and written():find("A Series", 1, true), written()) shot("manga") press("manga1") end, wait, wait,
    function() window("ChapterListing", "its chapter list opens") shot("chapters") ok("with both chapters", #top().chapters == 2, #top().chapters)
        top():onReturn() end, wait, wait,
    function() home("and leads back") press("manga1") end, wait, wait,
    function() local list = top() list:onMenuSelect(list.item_table[#list.item_table]) end, wait, wait, wait,
    function() chapterOpen(1, "a chapter opens from the list") dismiss() tapBottom() end,
    function() press("next") end, wait, wait, wait,
    function() chapterOpen(2, "Next opens the following one") dismiss() tapBottom() end,
    function() press("home") end, wait, wait, wait,
    function() home("Home from a chapter") ok("shows the series", written():find("A Series", 1, true), written()) shot("home") end,
}, exit)
S.beside_continue = leaving({
    function() atHome() fakeSeries()
        local last = { source_id = "src", manga_id = "m1", chapter_id = "c1", title = "A Series", chapter = "Chapter 1", percent = 0.5, time = os.time(), viewer = "Rtl" }
        G_reader_settings:saveSetting("folyux_last_manga", last)
        G_reader_settings:saveSetting("folyux_recent_manga", { last })
        require("folyux_home").instance:refresh() end, wait,
    function() press("current") end, wait, wait, wait,
    function() chapterOpen(1, "Continue opens the chapter from Home") shot("chapter") dismiss() send("GotoViewRel", 1) end,
    function() tapBottom() end,
    function() press("home") end, wait, wait, wait,
    function() home("Home from a chapter") shot("home") press("current") end, wait, wait, wait,
    function() chapterOpen(1, "and again") dismiss() end,
}, exit)
S.alone_home = S.beside_home

-- ---- The folder as it is on GitHub, without the file that the package adds ------------------------
if scenario:match("^github") then
    S.github, S.github_book = { S.home[1], S.home[2], wait, wait, S.home[5], S.home[6] }, S.pdf
    S.github_about, S.github_settings = S.about, S.settings
end

if scenario == "lock" or scenario == "update_pin" or scenario == "update_quick_pin" then -- 2580, set before the app starts
    local hash = "ab2580"
    for _ = 1, 200 do hash = require("ffi/sha2").sha256("ab" .. hash) end
    local all = G_reader_settings:readSetting("folyux") or {}
    all.pin = { salt = "ab", hash = hash }
    G_reader_settings:saveSetting("folyux", all)
end

local steps, n = S[scenario], 0
local function nxt()
    n = n + 1
    if not steps[n] then
        report:write("DONE ", scenario, "\n")
        report:close()
        -- Close the book properly, as when leaving the app, so that its position is saved.
        if reader() then reader():onClose() end
        UIManager:quit(0)
        return
    end
    local good, err = xpcall(steps[n], debug.traceback)
    if not good then ok("step " .. n, false, err) end
    UIManager:scheduleIn(1.2, nxt)
end
-- Counted from when a book or the file manager is open: on a busy computer that alone can take longer than these 4 s,
-- and an overdue first step would come before what the app still does right after opening.
local tries = 0
local function begin()
    tries = tries + 1
    local Reader, Files = package.loaded["apps/reader/readerui"], package.loaded["apps/filemanager/filemanager"]
    if tries < 300 and not (Reader and Reader.instance or Files and Files.instance) then return UIManager:scheduleIn(0.1, begin) end
    UIManager:scheduleIn(4, nxt)
end
UIManager:nextTick(begin)
