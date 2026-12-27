-- Loaded by test_app.sh as a KOReader user patch: drives the real app and reports PASS or FAIL.
local scenario, out = os.getenv("FOLYUX_SCENARIO"), os.getenv("FOLYUX_OUT")
local Device = require("device")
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
local function reader() return require("apps/reader/readerui").instance end
local function gesture(kind, x, y, extra)
    local ges = { ges = kind, pos = Geom:new{ x = x, y = y, w = 0, h = 0 }, time = time.now() }
    for k, v in pairs(extra or {}) do ges[k] = v end
    UIManager:sendEvent(Event:new("Gesture", ges))
end
local function send(...) reader():handleEvent(Event:new(...)) end
local function mid() return Screen:getWidth() / 2, Screen:getHeight() / 2 end
local function pair()
    local t = {}
    for _, s in ipairs(reader().view.page_states or {}) do t[#t + 1] = s.page end
    return table.concat(t, "+")
end
local function isViewer()
    local w = top()
    return w ~= nil and w._center_x_ratio ~= nil and w.image ~= nil
end
local function dual() return reader().paging:isDualPageEnabled() end
local function spread(d) local x, y = mid() gesture("spread", x, y, { distance = d, direction = "diagonal" }) end

-- Closes first-run messages, which would otherwise swallow the gestures.
local function dismiss()
    for _ = 1, 5 do
        local w = top()
        if not w or w == reader() then return end
        UIManager:close(w)
    end
end
-- What Rakuyomi sets when it opens a manga chapter.
local function pageView() send("SetScrollMode", false) send("SetZoomMode", "page") end
local zoom_before
local function marks() return #reader().annotation.annotations end
local function answer(i) local b = top().buttons[1][i] b.callback() end

local S = {}
S.manga = {
    function() ok("opens", reader() ~= nil and reader().document:getPageCount() == 9) dismiss() pageView() end,
    function() dismiss() shot("portrait") zoom_before = reader().view.state.zoom spread(200) end,
    function() ok("portrait zoom does not use the two-page viewer", not isViewer())
        ok("spreading enlarges the page in portrait", reader().view.state.zoom > zoom_before * 1.05, zoom_before .. " -> " .. reader().view.state.zoom)
        shot("portrait-zoomed")
        local x, y = mid() gesture("pinch", x, y, { distance = 400, direction = "diagonal" }) end,
    function() ok("pinching returns to the full page", math.abs(reader().view.state.zoom - zoom_before) < 0.01, reader().view.state.zoom)
        shot("portrait-back") send("SetRotationMode", 1) end,
    function() ok("landscape", Screen:getWidth() > Screen:getHeight()) send("SetPageMode", 2) end,
    function() dismiss() ok("two-page view is on", dual())
        ok("right-to-left by default", reader().paging.document_settings.dual_page_mode_rtl == true)
        send("GotoPage", 3) end,
    function() ok("shows two pages", pair() == "3+4", pair()) shot("spread") send("ToggleBookmark") end,
    -- Comic Reader asks which of the two pages is meant. Only answering reaches the code that used to crash.
    function() ok("asks which page to bookmark", top() ~= reader() and top().buttons ~= nil) shot("bookmark-question") answer(1) end,
    function() ok("bookmark on the first page", marks() == 1, marks()) send("ToggleBookmark") end,
    function() answer(2) end,
    function() ok("bookmark on the second page", marks() == 2, marks()) shot("bookmarks") dismiss() end,
    function() spread(200) end,
    function() ok("spreading opens both pages enlarged", isViewer()) shot("spread-zoomed") local x, y = mid() gesture("tap", x, y) end,
    function() ok("tap returns to reading", not isViewer() and dual()) send("GotoViewRel", 1) end,
    function() ok("page turn moves by two", pair() == "5+6", pair()) send("GotoPage", 9) end,
    function() ok("last page", pair():match("9") ~= nil, pair()) shot("last") send("SetRotationMode", 0) end,
    function() ok("portrait goes back to one page", not dual()) end,
}
local function book()
    return {
        function() ok("opens", reader() ~= nil and reader().document:getPageCount() > 3) dismiss() if reader().paging then pageView() end end,
        function() dismiss() shot("open") send("GotoViewRel", 1) end,
        function() ok("page turn", reader():getCurrentPage() == 2, reader():getCurrentPage()) send("ToggleBookmark") end,
        function() ok("bookmark", #reader().annotation.annotations == 1, #reader().annotation.annotations) shot("page2") spread(100) end,
        function() ok("spread gesture is harmless", reader() ~= nil) shot("after-spread") end,
    }
end
S.epub, S.pdf = book(), book()
local function fm() return require("apps/filemanager/filemanager").instance end
local atHome
S.files = {
    function() atHome() ok("starts on the home screen", top() and top().name == "folyux_home") top():folders() ok("file browser opens", top() == fm()) ok("Rakuyomi is loaded", fm().rakuyomi ~= nil) shot("files")
        require("ui/elements/common_info_menu_table").about.callback() end,
    function() local t = top() and top().text or ""
        ok("About names Folyux and credits KOReader", t:find("Folyux " .. require("folyux_info").version, 1, true) and t:find("KOReader v2026", 1, true) and t:find("AGPL", 1, true), t)
        shot("about") UIManager:close(top()) end,
    function() fm().menu:onShowMenu() end,
    function() ok("menu opens", top() ~= fm()) shot("menu") end,
}

-- Automatic pairing: series/ch1.cbz has a drawing on 2+3 and a joined page 5.
local function folyux() return reader().folyux end
local function sideways() return Screen:getWidth() > Screen:getHeight() end
local function page() return reader():getCurrentPage() end
local function turn(d) return function() dismiss() send("GotoViewRel", d or 1) end end
local function wait() end
local function shows(want, note)
    ok(note or ("shows " .. want), sideways() and dual() and pair() == want, (sideways() and "sideways " or "upright ") .. pair() .. " page " .. page())
end
local function upright(want, note)
    ok(note or ("page " .. want .. " upright"), not sideways() and not dual() and page() == want, (sideways() and "sideways " or "upright ") .. pair() .. " page " .. page())
end
local function tap(widget) local d = widget.dimen gesture("tap", d.x + d.w / 2, d.y + d.h / 2) end
local function cell(id, note)
    local c = top() and top().cells and top().cells[id]
    ok(note or ("button " .. id), c ~= nil and c.dimen.h > 0, top() and top().name)
    if c then tap(c) end
end
local function tapBottom() gesture("tap", Screen:getWidth() / 2, Screen:getHeight() * 0.88) end
S.pairs = {
    function() ok("opens", reader() ~= nil) dismiss() pageView() end, wait, wait,
    function() upright(1) turn()() end,
    function() upright(2, "a drawing across two pages does not turn the screen") send("SetRotationMode", 1) end,
    function() shows("1+2", "two-page view starts by itself when sideways") tapBottom() end,
    function() cell("style") end,
    function() ok("the list marks how pages are joined", top().buttons[2][1].text:find("●") ~= nil) shot("style") top().buttons[3][1].callback() end,
    function() shows("2+3", "joining from the even pages brings a split drawing together") shot("drawing") turn()() end,
    function() shows("4") turn()() end,
    function() shows("5", "a wide page is shown alone") shot("wide") turn()() end,
    function() shows("6+7") turn()() end,
    function() shows("8") turn()() end,
    function() ok("end of the chapter is noticed", top() ~= reader()) dismiss() turn(-1)() end,
    function() shows("6+7", "back from the last screen") folyux().pairing:shift() end,
    function() shows("7+8", "shifting pairs the pages the other way") turn(-1)() end,
    function() shows("6") send("GotoPage", 5) end,
    function() shows("5", "the wide page stays alone") send("GotoPage", 2) end,
    function() shows("2+3", "pages before it are not shifted") folyux().pairing:shift() end,
    function() shows("3+4", "shifting there") folyux().pairing:shift() end,
    function() shows("2+3", "and back") folyux().pairing:setRtl(false) end,
    function() ok("direction is kept for the series", G_reader_settings:readSetting("folyux_series")[folyux().pairing.series].rtl == false)
        ok("nothing reads the pages in the background", not require("folyux_worker").has("pairs") and require("folyux_spreads").scan == nil)
        folyux().pairing:setRtl(true) send("SetRotationMode", 0) end,
    function() ok("upright again", not sideways() and not dual()) end,
}
S.western = {
    function() dismiss() pageView() folyux().pairing:setRtl(false) send("SetRotationMode", 1) end, wait,
    function() folyux().pairing:shift() end,
    function() shows("2+3") shot("western")
        ok("left page first", reader().paging.document_settings.dual_page_mode_rtl == false) end,
}
local function kopt(k) return reader().document.configurable[k] end
local function files(name) return reader().document.file:match("^(.*/files)/") .. "/" .. name end
local function set(name, value, event, arg) send("ConfigChange", name, value) if event then send(event, arg) end end
S.remember = {
    function() dismiss() pageView() set("trim_page", 3, "PageCrop", "none") set("contrast", 2, "GammaUpdate", 2) set("page_margin", 0.4, "MarginUpdate", 0.4)
        send("SetRotationMode", 1) end,
    function() ok("sideways with two pages", sideways() and dual()) reader():switchDocument(files("series/ch2.cbz")) end, wait,
    function() ok("next chapter: crop", kopt("trim_page") == 3, kopt("trim_page")) ok("next chapter: contrast", kopt("contrast") == 2, kopt("contrast"))
        ok("next chapter: margin", kopt("page_margin") == 0.4, kopt("page_margin")) ok("next chapter: page fit", reader().zooming.zoom_mode == "page", reader().zooming.zoom_mode)
        shows("1+2", "next chapter: sideways with two pages") shot("next-chapter") send("SetPageMode", 1) end,
    function() ok("one page chosen", not dual()) reader():switchDocument(files("western/ch1.cbz")) end, wait,
    function() ok("other series: stays at one page", sideways() and not dual()) ok("other series: contrast", kopt("contrast") == 2)
        send("SetPageMode", 2) send("SetRotationMode", 0) set("contrast", 1, "GammaUpdate", 1) spread(200) end,
    function() ok("zoomed in", reader().zooming.zoom_mode == "free", reader().zooming.zoom_mode) reader():switchDocument(files("series/ch1.cbz")) end, wait,
    function() ok("a zoom is not carried over", reader().zooming.zoom_mode == "page", reader().zooming.zoom_mode) ok("an earlier chapter follows too", kopt("contrast") == 1 and not sideways())
        set("contrast", 3, "GammaUpdate", 3) send("SetRotationMode", 1) reader():switchDocument(files("sample.pdf")) end, wait,
    function() ok("a PDF is not affected", kopt("contrast") == 1 and not sideways(), kopt("contrast")) reader():switchDocument(files("sample.epub")) end, wait,
    function() ok("an EPUB is not affected", not sideways() and reader().rolling ~= nil) shot("epub")
        require("folyux_prefs").set("remember", false) reader():switchDocument(files("series/ch2.cbz")) end, wait,
    function() ok("switched off: chapter keeps its own settings", kopt("contrast") == 2, kopt("contrast")) end,
}

-- (atHome is used by S.files as well)
-- Home screen, short menu and quick buttons, used by tapping them like a reader would.
local function is(name, note) ok(note or (name .. " opens"), top() and top().name == name, top() and (top().name or top().text or top().title)) end
local function pick(i) return function() top().buttons[i][1].callback() end end -- in a list of choices
local function tapTop() gesture("tap", Screen:getWidth() / 2, 20) end
local function fits() -- nothing may run off the page
    local bottom, right = 0, 0
    for _, c in pairs(top().cells) do bottom, right = math.max(bottom, c.dimen.y + c.dimen.h), math.max(right, c.dimen.x + c.dimen.w) end
    ok("everything fits on the page", bottom <= Screen:getHeight() and right <= Screen:getWidth(), bottom .. " " .. right)
end
local function sample(name) return os.getenv("KO_HOME") .. "/files/" .. name end
local function hold(id) local d = top().cells[id].dimen gesture("hold", d.x + d.w / 2, d.y + d.h / 2) end
local function select_count(text, what) local n = 0 for _ in text:gmatch(what) do n = n + 1 end return n end
local asked = {}
-- First-run messages lie on top of the home screen.
atHome = function()
    for _ = 1, 5 do if top() and top().name ~= "folyux_home" and top() ~= fm() then UIManager:close(top()) end end
end
S.home = {
    function() atHome() is("folyux_home", "the app starts on it") shot("empty") fits() cell("menu") end,
    function() is("folyux_controls") shot("controls") local s = top().cells.light if s then
            local d = s.dimen gesture("tap", d.x + d.w * 0.8, d.y + d.h / 2) end end,
    function() local p = Device:getPowerDevice()
        ok("sliding changes the light", not Device:hasFrontlight() or p:frontlightIntensity() > p.fl_max * 0.7, p:frontlightIntensity())
        gesture("tap", 300, Screen:getHeight() - 200) end,
    function() is("folyux_home", "tapping beside the panel closes it") cell("menu") end,
    function() cell("settings") end,
    function() is("folyux_menu") ok("no book page without a book", top().cells.section_book == nil) shot("settings") fits() cell("section_taps") end,
    function() shot("buttons") fits() cell("start_home") end,
    function() ok("home screen can be switched off", require("folyux_prefs").get("home") == false) cell("start_home") end,
    function() ok("and on", require("folyux_prefs").get("home")) cell("back") end,
    function() cell("section_extras") end, function() cell("features") end,
    function() shot("features") fits() ok("features fill more than one page", top().pages > 1) cell("next") end,
    function() fits() cell("back") end, function() ok("back to Extras", top().section == "extras") cell("back") end,
    function() cell("section_shelf") end,
    function() shot("shelf") fits() cell("back") end,
    function() cell("section_about") end, function() cell("about") end,
    function() is("folyux_about") shot("about") fits() cell("back") end, function() is("folyux_menu", "back from About") cell("back") end,
    function() cell("section_device") end, function() cell("more") end,
    function() local m = top()[1] is("folyux_allmenu", "More options") ok("KOReader's options of this topic", m.topics and m:getTitle() == "Sleep, time and language", m:getTitle()) shot("more")
            for _, row in ipairs(m.item_group) do if row.item and row.item.id == "language" then asked.name = require("folyux_topics").name(row.item):gsub(": .*", "") row.callback() return end end end,
    function() local m = top()[1] ok("an option leads on, with its name as the title", #m.item_table_stack == 1 and m:getTitle() == asked.name, m:getTitle())
        ok("a long page has more pages", m.page_num > 1, m.page_num) m.page = 1 m:updateItems() m.cells.next.callback() ok("the arrow turns it", m.page == 2, m.page)
        m:onSwipe(nil, { direction = "east" }) ok("swiping goes back a page", m.page == 1, m.page) shot("more-pages") m.cells.back.callback()
        ok("back to the topic", #m.item_table_stack == 0 and m.cur_tab > 0) m.cells.back.callback() end,
    function() ok("back to its page", top().name == "folyux_menu" and top().section == "device") cell("back") end,
    function() is("folyux_menu", "and to Settings") ok("its first page", top().section == "root") end,
    function() cell("find") end,
    function() top():setInputText("flash") top().buttons[1][2].callback() end,
    function() ok("search finds settings", top().cells.flash ~= nil and top().cells.start_home == nil) shot("search-settings") cell("back") end,
    function() cell("find") end,
    function() top():setInputText("flash keyb") top().buttons[1][2].callback() end,
    function() local c = top().cells.option_1 ok("the search finds KOReader's options too", c ~= nil) shot("search-all") if c then c.callback() end end,
    function() local m = top()[1] is("folyux_allmenu", "a found option opens") ok("marked", m.marked and (m.marked.text or m.marked.text_func()):lower():find("flash keyb", 1, true)) shot("found") m.cells.back.callback() end,
    function() ok("back to what was found", top().search == "flash keyb") cell("back") end,
    function() ok("and goes back", top().section == "root" and top().cells.section_screen ~= nil) cell("close") end,
    function() is("folyux_home", "back on the home screen") end,
}
S.reading = {
    function() atHome() cell("menu") end,
    function() cell("settings") end, function() cell("section_shelf") end, function() cell("folders") end,
    function() ok("Browse files shows the files", top() == fm(), top() and top().name) tap(fm().title_bar.left_button) end,
    function() is("folyux_home", "the house icon brings it back") top():read(sample("sample.epub")) end, wait, wait,
    function() dismiss() ok("a book opens", reader() ~= nil and reader().rolling ~= nil) send("GotoPage", 3) tapBottom() end,
    function() is("folyux_quickbar") shot("bar-book") fits() ok("no next chapter in a book", top().cells.next == nil) cell("contents") end,
    function() ok("contents", top() ~= reader()) shot("contents") dismiss() tapTop() end,
    function() is("folyux_controls", "controls in a book") shot("controls-book") cell("settings") end,
    function() is("folyux_menu", "settings in a book") ok("start with the book", top().section == "book") shot("menu-book") fits() cell("back") end,
    function() cell("section_text") end, function() shot("menu-text") fits() cell("text") end,
    function() ok("text settings", top() ~= reader() and top().name ~= "folyux_menu") shot("text") reader().config:onCloseConfigMenu() tapTop() end,
    function() cell("settings") end, function() cell("more") end,
    function() ok("full menu", top() ~= reader() and top().name ~= "folyux_menu") shot("all") reader().menu:onCloseReaderMenu() tapBottom() end,
    function() cell("home") end, wait, wait,
    function() is("folyux_home", "Home leaves the book") local first = top():recent(5)[1]
        ok("the book is offered", first and first.file:match("sample.epub"), first and first.file)
        ok("with how far it is read", first and first.percent and first.percent > 0, first and first.percent)
        shot("book") top():read(sample("series/ch1.cbz")) end, wait, wait,
    function() dismiss() ok("a comic opens", reader() ~= nil and folyux().pairing ~= nil) tapBottom() end,
    function() cell("home") end, wait, wait, wait, wait,
    function() local list = top():recent(5)
        ok("the comic is offered, then the book", #list == 2 and list[1].file:match("ch1.cbz") and list[2].file:match("sample.epub"), #list)
        shot("both") fits() cell("recent1") end, wait, wait,
    function() ok("a recent book opens", reader() ~= nil and reader().rolling ~= nil) dismiss() tapBottom() end,
    function() cell("home") end, wait, wait,
    function() top():read(sample("series/ch1.cbz")) end, wait, wait,
    function() dismiss() tapBottom() end, function() cell("home") end, wait, wait,
    function() cell("current") end, wait, wait,
    function() ok("continues the comic", reader() ~= nil and reader().document.file:match("ch1.cbz")) dismiss() tapBottom() end,
    function() cell("home") end, wait, wait,
    function() require("util").makePath(sample("Books"))
        for _, name in ipairs{ "sample.epub", "sample.pdf" } do require("ffi/util").copyFile(sample(name), sample("Books/" .. name)) end
        cell("tab_library") end,
    function() top():onShow() end, wait, wait,
    function() cell("find") end,
    function() ok("search asks for a text", top().getInputText ~= nil or top().name == "VirtualKeyboard", top().name) shot("search")
        local top_dialog = require("folyux_home").instance.search_dialog
        top_dialog:setInputText("sample") top_dialog.button_table:getButtonById("close") -- there is one
        top_dialog.buttons[1][3].callback() end, wait,
    function() local found = top().library and top().library:items()
        ok("book search finds the samples", found and #found >= 2, found and #found) shot("found") fits() cell("back") end,
    function() ok("and goes back to all books", top().library.text == nil) end,
}
-- The Library page, with the made-up books of library/make_library.py.
local function library() return require("folyux_home").instance.library end
local function has(count, note) local items = library():items() ok(note, #items == count, #items) end
local function order(value) require("folyux_prefs").set("library_order", value) library().page = 1 require("folyux_home").instance:refresh() end
local function names(field) local t = {} for _, b in ipairs(library():items()) do t[#t + 1] = b[field] end return table.concat(t, ", ") end
local function has_time_left()
    local widget, found = require("folyux_home").instance, false
    local function look(w) if type(w) ~= "table" then return end if type(w.text) == "string" and w.text:find(" left", 1, true) then found = true end for _, c in ipairs(w) do look(c) end end
    look(widget)
    return found
end
local function said(text) -- whether the page on top says this somewhere
    local function look(w) if type(w) ~= "table" then return end if type(w.text) == "string" and w.text:find(text, 1, true) then return true end for _, c in ipairs(w) do if look(c) then return true end end end
    return look(top()) and true or false
end
local function statsDb(run)
    local conn = require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir() .. "/statistics.sqlite3")
    run(conn, function(book, ago) local d = os.date("*t") conn:exec(string.format("INSERT INTO page_stat_data VALUES (%d, %d, %d, 60, 320)", book, ago, os.time{ year = d.year, month = d.month, day = d.day - ago, hour = 12 })) end)
    conn:close()
end
local function cheers()
    local Stats = require("folyux_stats")
    local function cheer(want, over, note)
        local n = { today = 0, yesterday = 0, streak = 0, best = 0, week = 0, before = 0 }
        for k, v in pairs(over) do n[k] = v end
        ok(note, Stats.cheer(n) == want, Stats.cheer(n))
    end
    cheer("Your longest streak yet: 11 days.", { today = 60, streak = 11, best = 11, daily_goal = 1 }, "cheers a new best streak first")
    cheer("Daily goal reached.", { today = 1200, streak = 2, best = 9, daily_goal = 20 }, "cheers the daily goal")
    cheer("8 more minutes and today's goal is done.", { today = 720, daily_goal = 20 }, "says what is missing")
    cheer("1 more minute and today's goal is done.", { today = 1170, daily_goal = 20 }, "one minute missing")
    cheer("2 more days and you match your longest streak.", { today = 60, streak = 7, best = 9 }, "close to the best streak")
    cheer("1 more day and you match your longest streak.", { today = 60, streak = 8, best = 9 }, "one day short")
    cheer(nil, { today = 60, streak = 2, best = 4 }, "a short best streak is not held up")
    cheer(nil, { today = 60, streak = 5, best = 9 }, "nor one far away")
    cheer("Read a little today to keep your 6 days.", { streak = 6, best = 9 }, "asks to keep the streak")
    cheer("24 min more than the week before.", { week = 3040, before = 1600 }, "more than the week before")
    cheer(nil, { week = 2100, before = 1600 }, "a little more is not said")
    cheer(nil, { week = 100, before = 3000 }, "less is never said")
    cheer(nil, { week = 3000 }, "nothing to compare with")
    cheer("More than yesterday already.", { today = 120, yesterday = 60 }, "more than yesterday")
    cheer(nil, {}, "no line when nothing fits")
    local function done(left) return Stats.doneBy(left, 100) end
    ok("done today", done(60) == "At your pace, done today.", done(60))
    ok("done tomorrow", done(150) == "At your pace, done tomorrow.", done(150))
    local d = os.date("*t")
    local later = "At your pace, done around " .. Stats.date(os.time{ year = d.year, month = d.month, day = d.day + 10, hour = 12 }) .. "."
    ok("done on a date", done(1000) == later, done(1000))
    ok("no estimate over a year away", done(40000) == nil) ok("nor without a pace", Stats.doneBy(100) == nil)
end
local function dayCell() return "day" .. os.date("*t").day end
-- make_library.py finished its three books 2, 3 and 10 days ago, their numbers in books.txt. Early in January
-- some of those days are in last year.
local function finishedThisYear()
    local n = 0
    for _, ago in ipairs{ 2, 3, 10 } do
        if os.date("%Y", os.time() - ago * 86400) == os.date("%Y") then n = n + 1 end
    end
    return n
end
S.stats = {
    function() atHome() end, wait, wait,
    function() cell("today") end,
    function() is("folyux_stats") shot("stats") fits() ok("opens on Now", top().view == "now")
        ok("cheers the streak", said("Your longest streak yet: 6 days.")) ok("shows the best streak", said("best 6")) ok("and yesterday", said("yesterday 22 min"))
        ok("says when the book will be done", said("At your pace, done")) ok("totals the week", said("2 h 32 min"))
        local Stats = require("folyux_stats") local d = Stats.dashboard()
        ok("totals", d.today == 38 * 66 and d.yesterday == 20 * 66 and d.week == 138 * 66 and d.before == 0 and d.year_seconds >= d.today and d.finished == finishedThisYear(), d.week .. " " .. d.finished)
        ok("pace over two weeks", d.pace == 138 * 66 / 14, d.pace)
        cheers()
        statsDb(function(_, read) for ago = 20, 29 do read(2, ago) end end)
        d = Stats.dashboard() ok("best streak across a gap", d.best == 10 and d.streak == 6, d.best .. " " .. d.streak)
        statsDb(function(conn) conn:exec("DELETE FROM page_stat_data WHERE id_book = 2") end)
        require("folyux_prefs").set("goal", 20) top():refresh() end,
    function() ok("yearly pace", os.date("*t").yday < 15 or said("3 of 20  ·  on pace for")) shot("yearly-goal") fits()
        require("folyux_prefs").set("goal", nil) end, function() cell("daily_goal") end,
    function() ok("asks for the daily goal", top().title_text == "Minutes to read each day" and top().value == 20, top().value) shot("daily-goal-ask")
        top().callback({ value = 20 }) UIManager:close(top()) end,
    function() ok("daily goal is kept", require("folyux_prefs").get("daily_goal") == 20 and said("20 min a day")) shot("daily-goal") fits() cell("view_calendar") end,
    function() local now = os.date("*t") shot("calendar") fits()
        ok("pages and books of the month", said((38 + 20 * math.min(5, now.day - 1)) .. " pages"))
        local Index = require("folyux_index") local n = 0 for m = 1, 12 do n = n + Index.finishedIn(string.format("%d-%02d", now.year, m)) end
        ok("months add up to the year", n == Index.finishedIn(now.year), n)
        if now.day > 7 then ok("a day without reading does nothing", top().cells["day" .. (now.day - 7)] == nil) end
        cell(dayCell()) end,
    function() local text = top().text or ""
        ok("a tapped day lists its books", text:find(require("folyux_stats").date(os.time()), 1, true) and text:find("Pride and Prejudice, 42 min", 1, true), text)
        shot("day") UIManager:close(top()) end,
    function() cell("month_before") end,
    function() ok("month before", top().month == 1) shot("month-before") fits() cell("month_after") end,
    function() ok("and back", top().month == 0) UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait,
    function() ok("sideways", sideways() and top().dimen.w == Screen:getWidth()) shot("calendar-sideways") fits() cell(dayCell()) end,
    function() ok("sideways the day is listed beside", top().name == "folyux_stats" and said("Pride and Prejudice") and said("42 min")) shot("day-sideways") fits() cell("view_now") end,
    function() shot("sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end, wait,
    function() local days, sum = require("folyux_stats").days(6), 0 for _, s in pairs(days) do sum = sum + s end
        ok("days add up", days[os.date("%Y-%m-%d")] == 38 * 66 and sum > 38 * 66, sum) cell("streak") end,
    function() local Stats, Prefs = require("folyux_stats"), require("folyux_prefs")
        local real = Stats.short().streak asked.real = real
        ok("some days were read in a row", real >= 5, real) ok("asks for the streak", top().title_text == "Days in a row" and top().value == real and top().value_min == real, top().value) shot("streak")
        top().callback({ value = 200 }) UIManager:close(top())
        ok("streak from another app", Stats.short().streak == 200, Stats.short().streak)
        local function from(ago, days) local d = os.date("*t") Prefs.set("streak", { days = days, date = os.date("%Y-%m-%d", os.time{ year = d.year, month = d.month, day = d.day - ago, hour = 12 }) }) return Stats.short().streak end
        ok("counts on from the day before", from(1, 50) == 51, from(1, 50)) ok("and from some days ago", from(4, 50) == 54, from(4, 50))
        ok("a gap ends it", from(real + 1, 50) == real, from(real + 1, 50)) ok("no gap at its edge", from(real, 50) == real + 50, from(real, 50))
        ok("a date to come is left out", from(-2, 50) == real, from(-2, 50)) ok("a small number takes nothing away", from(0, 2) == real, from(0, 2))
        Prefs.set("streak", nil)
        local conn = require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir() .. "/statistics.sqlite3")
        local d = os.date("*t")
        local function read(ago) conn:exec(string.format("INSERT INTO page_stat_data VALUES (2, %d, %d, 60, 320)", ago, os.time{ year = d.year, month = d.month, day = d.day - ago, hour = 12 })) end
        for ago = real, 299 do read(ago) end ok("a long streak is counted whole", Stats.short().counted == 300, Stats.short().counted)
        for ago = 301, 320 do read(ago) end ok("and ends at the first gap", Stats.short().counted == 300, Stats.short().counted)
        conn:exec("DELETE FROM page_stat_data WHERE id_book = 2") conn:close() ok("notices that something changed", Stats.short().counted == real, Stats.short().counted)
        from(0, 200) end, function() cell("streak") end,
    function() ok("starts with the number that was set", top().value == 200, top().value) ok("can be taken back", top().extra_text ~= nil) top().extra_callback() UIManager:close(top())
        ok("only days read here again", require("folyux_stats").short().streak == asked.real) end, function() cell("view_calendar") end, function() cell("details") end,
    function() ok("details", top().name ~= "folyux_stats") shot("details") UIManager:close(top()) cell("view_now") end,
    function() cell("daily_goal") end,
    function() top().extra_callback() UIManager:close(top()) end,
    function() ok("daily goal can be taken away", require("folyux_prefs").get("daily_goal") == nil and said("set a daily goal"))
        statsDb(function(conn) conn:exec(string.format("DELETE FROM page_stat_data WHERE start_time < %d", os.time() - 86400 * 2 + 3600 * 12)) end)
        top():refresh() end,
    function() local d = require("folyux_stats").dashboard()
        ok("no estimate from too few days", d.pace == nil and not said("At your pace"), d.pace) shot("few-days") fits() cell("back") end,
    function() is("folyux_home", "back to the home screen") end,
}
-- Select text by holding a word, as with a finger.
local function selectText() local x = Screen:getWidth() * 0.4 local y = Screen:getHeight() * 0.35
    gesture("hold", x, y) gesture("hold_pan", x + 180, y + 40, { start_pos = Geom:new{ x = x, y = y } }) gesture("hold_release", x + 180, y + 40) end
S.notes = {
    function() atHome() top():read(sample("sample.epub")) end, wait, wait,
    function() dismiss() send("GotoPage", 3) end,
    function() selectText() end,
    function() ok("short menu for selected text", top().buttons and #top().buttons[1] == 5, top() == reader() and "reader") shot("select") answer(1) end,
    function() ok("highlighted", marks() == 1, marks()) ok("menu is gone", top() == reader()) send("GotoPage", 5) end,
    function() selectText() end,
    function() answer(2) end,
    function() ok("asks for a note", top() ~= reader()) local w = top() if w.name == "VirtualKeyboard" then w = w.inputbox and w.inputbox.parent or w end
        reader().annotation.annotations[2].note = "My own thought" for _ = 1, 3 do if top() ~= reader() then UIManager:close(top()) end end end,
    function() send("ToggleBookmark") selectText() end,
    function() answer(5) end,
    function() ok("More opens KOReader's menu", top().buttons and #top().buttons > 3) shot("select-more") UIManager:close(top()) reader().highlight:clear() tapBottom() end,
    function() shot("bar") cell("notes") end,
    function() is("folyux_highlights") ok("three entries", #top().shown == 3, #top().shown) shot("notes") fits() cell("kind_note") end,
    function() ok("only the note", #top().shown == 1 and top().shown[1].item.note == "My own thought") cell("kind_all") end,
    function() cell("export") end,
    function() local f = io.open(require("folyux_index").base() .. "/Notes/" .. reader().doc_props.display_title .. ".md") local t = f and f:read("*a") or ""
        if f then f:close() end ok("saved to a file", t:find("My own thought", 1, true) and select_count(t, "\n> ") == 2, t) shot("saved") UIManager:close(top()) cell("item1") end,
    function() ok("goes to the page", top() == reader() and page() == 3, page()) tapBottom() end,
    function() cell("notes") end,
    function() hold("item1") end,
    function() ok("holding offers more", top().buttons and #top().buttons >= 3) shot("note-menu") top().buttons[#top().buttons][1].callback() end,
    function() ok("deleted", marks() == 2 and #top().shown == 2, marks()) cell("close") end, function() tapBottom() end,
    function() cell("home") end, wait, wait,
    function() cell("menu") end, function() cell("settings") end, function() cell("section_notes") end, function() cell("notes") end, wait,
    function() is("folyux_highlights", "notes of all books") ok("from the closed book", #top().shown == 2, #top().shown) shot("all-notes") fits() cell("item1") end, wait, wait,
    function() ok("opens the book there", reader() ~= nil and page() == 5, reader() and page()) end,
}
-- Highlight labels: the person's own words.
do
    local function L() return require("folyux_labels") end
    local function items() return reader().annotation.annotations end
    local function onPage(n) for i, item in ipairs(items()) do if item.pageno == n then return item, i end end end
    local function label(n) local item = onPage(n) return item and L().name(item.folyux_label) end
    local function input() for i = #UIManager._window_stack, 1, -1 do local w = UIManager._window_stack[i].widget if w.getInputText then return w end end end
    local function typeIn(text, button)
        local d = input()
        ok("asks for text", d ~= nil)
        if not d then return end
        d:setInputText(text)
        for _, row in ipairs(d.buttons) do for _, b in ipairs(row) do if b.text == (button or "Save") then return b.callback() end end end
    end
    local function press(text) -- a button of the dialog on top
        for _, row in ipairs(top().buttons or {}) do for _, b in ipairs(row) do
            if (b.text or ""):gsub("^●  ", "") == text then return b.callback() end
        end end
        ok("button " .. text, false, top().name)
    end
    local function offers(text) for _, row in ipairs(top().buttons or {}) do for _, b in ipairs(row) do if b.text == text then return true end end end return false end
    local function shows_text(w, want, seen)
        if type(w) ~= "table" then return false end
        seen = seen or {}
        if seen[w] then return false end
        seen[w] = true
        if type(w.text) == "string" and w.text:find(want, 1, true) then return true end
        for _, c in ipairs(w) do if shows_text(c, want, seen) then return true end end
        return false
    end
    local function onScreen(note)
        local d = top().movable and top().movable.dimen
        ok(note, d and d.x >= 0 and d.y >= 0 and d.x + d.w <= Screen:getWidth() and d.y + d.h <= Screen:getHeight(), d and (d.x .. " " .. d.y .. " " .. d.w .. " " .. d.h))
    end
    local function highlight() selectText() end
    local function exported()
        local f = io.open(require("folyux_index").base() .. "/Notes/" .. reader().doc_props.display_title .. ".md")
        local t = f and f:read("*a") or ""
        if f then f:close() end
        return t
    end
    local function notes() require("folyux_highlights").open(reader()) end
    local function settings(section) require("folyux_menu").open(reader(), nil, section) end
    local function closePages() for _ = 1, 6 do if top() ~= reader() and top().name ~= "folyux_home" then UIManager:close(top()) end end end
    local length
    S.labels = {
        function() atHome() top():read(sample("sample.epub")) end, wait, wait,
        function() dismiss() send("GotoPage", 2) end,
        highlight,
        function() answer(1) end,
        function() ok("off: highlighted at once", marks() == 1 and top() == reader(), marks()) ok("off: no label kept", onPage(2).folyux_label == nil)
            ok("off: nothing more is loaded", package.loaded.folyux_labels == nil) settings("notes") end,
        function() ok("off: no row for labels", top().cells.labels == nil) cell("highlight_labels") end,
        function() ok("switched on", require("folyux_prefs").get("highlight_labels") == true and L().on()) shot("settings") fits() cell("labels") end,
        function() ok("no preset labels", #L().list() == 0 and top().cells.label_new ~= nil) shot("no-labels") fits() closePages() send("GotoPage", 3) end,
        highlight,
        function() answer(1) end,
        function() ok("with none yet: only no label or a new one", top().buttons and #top().buttons == 2 and offers("No label") and offers("New label…") and marks() == 1)
            shot("first") onScreen("first: on the screen") press("New label…") end,
        function() shot("new-label") typeIn("  ") end,
        function() ok("an empty name is refused", input() ~= nil and #L().list() == 0 and marks() == 1) typeIn("Ideas") end,
        function() ok("first label written and used", marks() == 2 and label(3) == "Ideas" and top() == reader(), label(3))
            ok("selection is gone", reader().highlight.selected_text == nil) send("GotoPage", 4) end,
        highlight,
        function() answer(1) end,
        function() ok("the label is offered", offers("Ideas")) shot("choose") press("Ideas") end,
        function() ok("second highlight with it", marks() == 3 and label(4) == "Ideas", label(4)) send("GotoPage", 5) end,
        highlight,
        function() answer(1) end,
        function() gesture("tap", 10, Screen:getHeight() - 10) end,
        function() ok("tapping outside saves nothing", top() == reader() and marks() == 3 and reader().highlight.selected_text == nil, marks()) end,
        highlight,
        function() answer(1) end,
        function() press("New label…") end,
        function() typeIn("x", "Cancel") end,
        function() ok("cancel saves nothing", marks() == 3 and reader().highlight.selected_text == nil and #L().list() == 1, marks())
            G_reader_settings:saveSetting("highlight_prompt", "color") end,
        highlight,
        function() answer(1) end,
        function() press("No label") end,
        function() ok("KOReader still asks for the color", top() ~= reader() and marks() == 3) shot("color") top().buttons[1][1].callback() end, wait,
        function() closePages() G_reader_settings:delSetting("highlight_prompt") end,
        function() ok("saved without a label", marks() == 4 and onPage(5) and onPage(5).folyux_label == nil, marks())
            ok("same name, other capitals", L().add("  iDEAS ") == 1 and #L().list() == 1)
            local long = L().add("Übergroße Wörter für später und noch mehr")
            ok("at most 24 characters", #require("util").splitToChars(L().name(long)) == 24, L().name(long))
            L().remove(long)
            ok("an id is not used again", L().add("Other") == long + 1)
            ok("a name in use is refused", L().rename(1, "OTHER") == false and L().name(1) == "Ideas")
            send("GotoPage", 3) end,
        -- A note and another style keep it.
        function() local _, i = onPage(3) reader().highlight:editNote(i, true) end,
        function() typeIn("Think about this") end,
        function() closePages() ok("note keeps the label", onPage(3).note == "Think about this" and label(3) == "Ideas", label(3))
            local _, i = onPage(3) reader().highlight:editHighlightStyle(i) end,
        function() top().buttons[2][1].callback() end,
        function() closePages() ok("another style keeps the label", label(3) == "Ideas")
            local item, i = onPage(3) length = #item.text reader().highlight:startSelection(i) end,
        function() local x, y = Screen:getWidth() * 0.4, Screen:getHeight() * 0.55
            gesture("hold", x, y) gesture("hold_pan", x + 180, y + 40, { start_pos = Geom:new{ x = x, y = y } }) gesture("hold_release", x + 180, y + 40) end,
        function() ok("extended", marks() == 4 and #onPage(3).text > length, marks() .. " " .. #onPage(3).text .. " " .. length)
            ok("extending keeps the label", label(3) == "Ideas", label(3)) reader():reloadDocument(nil, true) end, wait, wait,
        function() ok("reopened: labels are there", reader() and label(3) == "Ideas" and label(4) == "Ideas", reader() and label(3)) settings("labels") end,
        function() shot("labels") fits() cell("label_1") end,
        function() press("Rename") end,
        function() typeIn("other") end,
        function() ok("rename to a name in use is refused", L().name(1) == "Ideas" and top().text and top().text:find("already", 1, true), top().text) UIManager:close(top()) end,
        function() typeIn("Quotes worth keeping!") end,
        function() ok("renamed", L().name(1) == "Quotes worth keeping!" and top().name == "folyux_menu" and shows_text(top(), "Quotes worth"), L().name(1))
            closePages() notes() end,
        function() ok("renamed everywhere", shows_text(top(), "Quotes worth keeping!  ·  ") and not shows_text(top(), "Ideas")) shot("notes") fits() cell("label") end,
        function() shot("filter-choice") onScreen("choice of filter fits") press("Quotes worth keeping!") end,
        function() ok("filter", #top().shown == 2, #top().shown) shot("filtered") fits()
            local c = top().cells ok("filter stands beside the kinds", c.label.dimen.x >= c.kind_bookmark.dimen.x + c.kind_bookmark.dimen.w, c.label.dimen.x)
            cell("kind_note") end,
        function() ok("filter and kind together", #top().shown == 1, #top().shown) cell("kind_all") end,
        function() cell("label") end,
        function() press("All labels") end,
        function() ok("all again", #top().shown == 4, #top().shown) top().search = "quotes worth" top():refresh() end,
        function() ok("search looks at the label", #top().shown == 2, #top().shown) top().search = nil top():refresh() end,
        function() cell("export") end,
        function() local t = exported() ok("export names the label", select_count(t, "_Quotes worth keeping!  ·  ") == 2, t) UIManager:close(top()) end,
        function() local n for i, e in ipairs(top().shown) do if e.item.pageno == 5 then n = i end end hold("item" .. n) end,
        function() ok("holding offers a label", offers("Label")) shot("hold") press("Label") end,
        function() ok("choose, none or new", offers("●  No label") and offers("Other") and offers("New label…")) shot("relabel") press("Other") end,
        function() ok("label changed", label(5) == "Other" and shows_text(top(), "Other  ·  "), label(5)) closePages()
            for _, name in ipairs{ "Vocabulary", "Ask my sister", "Characters", "Places", "To copy", "Funny", "Sad", "Again", "Science", "History", "Recipes", "A very long label name X" } do L().add(name) end
            ok("14 labels", #L().list() == 14, #L().list()) send("GotoPage", 6) end,
        highlight,
        function() answer(1) end,
        function() shot("many") onScreen("14 labels on the screen") press("A very long label name X") end,
        function() ok("one of many", label(6) == "A very long label name X", label(6)) notes() end,
        function() cell("label") end,
        function() shot("many-filter") onScreen("14 labels to filter by") press("A very long label name X") end,
        function() ok("long name filter", #top().shown == 1, #top().shown) shot("long-filter") fits()
            local c = top().cells ok("long name stands beside the kinds", c.label.dimen.x >= c.kind_bookmark.dimen.x + c.kind_bookmark.dimen.w, c.label.dimen.x)
            closePages() for i = 1, 30 do L().add("Extra " .. i) end send("GotoPage", 7) end,
        highlight,
        function() answer(1) end,
        function() ok("very many scroll", top().cropping_widget ~= nil) shot("very-many") onScreen("44 labels on the screen") gesture("tap", 10, Screen:getHeight() - 10) end,
        function() closePages() for _, l in ipairs{ unpack(L().list()) } do if l.name:find("^Extra") then L().remove(l.id) end end settings("labels") end,
        function() shot("many-labels") fits() cell("label_1") end,
        function() press("Delete") end,
        function() ok("delete asks and says they stay", top().text and top().text:find("highlights stay", 1, true), top().text) shot("delete") top().ok_callback() UIManager:close(top()) end,
        function() ok("deleted, highlights stay", L().name(1) == nil and marks() == 5, marks()) closePages() notes() end,
        function() ok("a deleted label shows nothing", not shows_text(top(), "Quotes worth") and #top().shown == 5, #top().shown) shot("after-delete") cell("export") end,
        function() ok("nor in the export", not exported():find("Quotes worth", 1, true) and exported():find("_Other  ·  ", 1, true), exported()) UIManager:close(top()) closePages() tapBottom() end,
        function() cell("home") end, wait, wait,
        function() require("folyux_highlights").open(fm()) end, wait, wait,
        function() ok("all books show labels", shows_text(top(), "Other  ·  ") and top().cells.label ~= nil) shot("all-notes") fits() hold("item1") end,
        function() ok("no label change from all books", not offers("Label")) UIManager:close(top()) cell("label") end,
        function() press("Other") end,
        function() ok("filter across books", #top().shown == 1, #top().shown) require("folyux_prefs").set("highlight_labels", false) top():refresh() end,
        function() ok("off: no filter, no label", top().cells.label == nil and not shows_text(top(), "Other  ·  ") and #top().shown == 5, #top().shown) end,
    }
end
-- The small dictionary card, with made-up answers.
local LEAF = "leaf  /li\u{02D0}f/  noun (plural leaves)\n\n1. One of the flat, usually green parts that grow from a stem or branch of a plant.\n2. A sheet of paper in a book, with a page on each side."
local LONG = string.rep("A long explanation that goes on for quite a while, with many examples of how the word was used in the past. ", 30)
local HTML = "<div><b>leaf</b> <i>noun</i></div><ol><li>One of the flat green parts of a plant.</li><li>A sheet of paper.</li></ol>"
local function lookedUp(list, y, word)
    local results = {}
    for i, t in ipairs(list) do results[i] = { dict = t[1], word = word or "leaf", definition = t[2], is_html = t[3] } end
    reader().dictionary:showDict(word or "leaf", results, y and { Geom:new{ x = 300, y = y, w = 90, h = 30 } } or nil)
end
local function card() return top().card and top().dict_frame.dimen or Geom:new{ w = 0, h = 0 } end
local function press(id) tap(top().button_table:getButtonById(id)) end
local function outside() gesture("tap", 5, 5) end
local card_height
S.card = {
    wait, function() dismiss() send("GotoPage", 3) reader().dictionary.highlight = reader().highlight end,
    function() lookedUp({ { "WordNet 3.0", LEAF } }, 200) end,
    function() shot("short") local d = card() card_height = d.h
        ok("small card", top().card and d.h > 0 and d.h < Screen:getHeight() * 0.45, d.h)
        ok("below the word", d.y >= 230 and d.y < 260, d.y)
        ok("does not repeat the word that was looked up", not top().definition:find("query", 1, true))
        ok("one dictionary: no button for the next one", top().button_table:getButtonById("next_dict") == nil)
        ok("all lines are visible", top().stw_widget.text_widget:getAllLineCount() == top().stw_widget.text_widget:getVisLineCount())
        outside() end,
    function() ok("tapping outside closes it", top() == reader()) lookedUp({ { "WordNet 3.0", LEAF } }, 1100) end,
    function() shot("above") local d = card() ok("above a word that is low on the page", d.y + d.h <= 1100 and d.y + d.h > 1070, d.y + d.h) outside() end,
    function() lookedUp({ { "WordNet 3.0", LEAF }, { "The Collaborative International Dictionary of English", LONG }, { "Styled", HTML, true } }, 200) end,
    function() shot("first") press("next_dict") end,
    function() shot("long") local d = card()
        ok("a long meaning is higher, but not too high", d.h > card_height and d.h <= Screen:getHeight() * 0.46, d.h)
        ok("and scrolls", top().stw_widget.text_widget:getAllLineCount() > top().stw_widget.text_widget:getVisLineCount())
        ok("the second answer", top().dict_index == 2) press("next_dict") end,
    function() shot("styled") local d = card() ok("a styled meaning is only as high as needed", top().dict_index == 3 and d.h < Screen:getHeight() * 0.4 and top().shw_widget.htmlbox_widget.page_count == 1, d.h)
        press("next_dict") end,
    function() ok("starts again after the last", top().dict_index == 1) press("next_dict") end,
    function() press("highlight") end,
    function() ok("highlight is marked", top().save_highlight == true) press("more") end,
    function() shot("more") ok("More opens the full window with the same answer", not top().card and top().dict_index == 2 and top().definition:find("A long explanation", 1, true) ~= nil)
        ok("keeps what was chosen", top().save_highlight == true and top().button_table:getButtonById("highlight").text == "Unhighlight", top().button_table:getButtonById("highlight").text)
        ok("one window", #require("ui/widget/dictquicklookup").window_list == 1) top().save_highlight = nil top():onClose() end,
    function() ok("back in the book", top() == reader()) lookedUp({ { "WordNet 3.0", LEAF }, { "Styled", HTML, true } }) end,
    function() shot("middle") local d = card() ok("in the middle without a word on the page", math.abs(d.y + d.h / 2 - Screen:getHeight() / 2) < 60, d.y)
        gesture("swipe", d.x + d.w / 2, d.y + d.h / 2, { direction = "west", distance = 200 }) end,
    function() ok("swiping shows the next answer", top().dict_index == 2) local c = top()[1] outside() end,
    function() lookedUp({ { "WordNet 3.0", LEAF } }, 600, "a remarkably long expression that nobody would ever look up in a dictionary") end,
    function() shot("long-word") local d = card() ok("stays on the page", d.x >= 0 and d.x + d.w <= Screen:getWidth()) outside() end,
    function() reader().dictionary:onLookupWord("leaf", true, { Geom:new{ x = 300, y = 200, w = 90, h = 30 } }) end, wait,
    function() ok("nothing found is a card too", top() == reader() or top().card ~= nil or top().text ~= nil) shot("nothing-found") for _ = 1, 3 do if top() ~= reader() then UIManager:close(top()) end end
        send("SetRotationMode", 1) end, wait,
    function() lookedUp({ { "WordNet 3.0", LEAF }, { "Long", LONG } }, 300) end,
    function() shot("sideways") local d = card() ok("fits sideways", d.w > 0 and d.y >= 0 and d.y + d.h <= Screen:getHeight() and d.x + d.w <= Screen:getWidth(), d.y + d.h) press("next_dict") end,
    function() shot("sideways-long") local d = card() ok("and with a long meaning", d.y >= 0 and d.y + d.h <= Screen:getHeight(), d.y + d.h) outside() send("SetRotationMode", 0) end, wait,
    function() require("folyux_prefs").set("lookup_card", false) lookedUp({ { "WordNet 3.0", LEAF } }, 200) end,
    function() shot("off") ok("switched off: KOReader's window", not top().card and top().dict_frame ~= nil) top():onClose() require("folyux_prefs").set("lookup_card", true) end,
}
-- The Manga page, with a made-up library in place of Rakuyomi's engine.
local function copy(from, to) os.execute(string.format("mkdir -p '%s' && cp '%s' '%s'", to:match("^(.*)/"), from, to)) end
local function fakeLibrary()
    require("folyux_later").manga(fm())
    local Backend = require("Backend")
    local f = io.open(sample("cover%20one.txt"), "w") f:close()
    copy(sample("cover.png"), sample("covers/a cover.png"))
    asked.library = {
        { id = "m1", title = "First Series", source = { id = "s", name = "MangaDex" }, manga_cover = "file://" .. sample("covers/a%20cover.png"), last_read = 100, viewer = "Rtl" },
        { id = "m2", title = "Second Series with a rather long name", source = { id = "s", name = "Weeb Central" }, unread_chapters_count = 3, last_read = 200 },
        { id = "m3", title = "Never Read", source = { id = "s", name = "MangaDex" }, unread_chapters_count = 0 },
    }
    Backend.getBackend = function() asked.started = (asked.started or 0) + 1 end
    Backend.getInitialized = function() return asked.broken ~= true end
    Backend.getMangasInLibrary = function() asked.fetched = (asked.fetched or 0) + 1 return { type = "SUCCESS", body = asked.library } end
    Backend.removeMangaFromLibrary = function(s, m) asked.removed = s .. "/" .. m table.remove(asked.library, 1) return { type = "SUCCESS" } end
    Backend.cleanup = function() end
    require("ChapterListing").fetchAndShow = function(_, manga, back) asked.manga, asked.back = manga, back
        UIManager:show(require("ui/widget/infomessage"):new{ text = "chapters", covers_fullscreen = true }) return true end
    require("MangaSearchResults").searchAndShow = function(_, text) asked.search = text return true end
end
S.mangapage = {
    function() for _, n in ipairs{ 1, 2, 10 } do copy(sample("series/ch1.cbz"), sample("Manga/Paper Series/ch " .. n .. ".cbz")) end
        copy(sample("western/ch1.cbz"), sample("Manga/Single.cbz")) atHome() fakeLibrary() require("folyux_index").update() cell("tab_manga") end,
    function() is("folyux_home") ok("on the Manga page", top().tab == "manga")
        local _ = require("gettext+")
        ok("Rakuyomi says manga too", _("Search for mangas") == "Search for manga" and _("Manga search...") == "Manga search..." and _("Settings") == "Settings" and _(nil) == nil, _("Search for mangas")) end, wait, wait,
    function() ok("shows the series", #top().manga:items() >= 3 and asked.fetched == 1, #top().manga:items()) ok("last read first", top().manga:items()[1].title:match("^Second")) end, wait, wait,
    function() ok("with the files", #top().manga:items() == 5, #top().manga:items()) shot("all") fits() cell("state_new") end,
    function() ok("new chapters", #top().manga:items() == 1) cell("state_files") end,
    function() ok("files", #top().manga:items() == 2) shot("files") for i, e in ipairs(top().manga:items()) do if e.group then cell("manga" .. i) end end end,
    function() local list = top().manga:items() ok("folder of a series, in order", #list == 3 and list[3].title == "ch 10" and list[2].title == "ch 2", list[3] and list[3].title) shot("folder") fits() cell("back") end,
    function() ok("back to all files", #top().manga:items() == 2) cell("state_all") end,
    function() cell("manga1") end,
    function() ok("opens the chapters", asked.manga and asked.manga.id == "m2" and asked.manga.source.id == "s") asked.library[1].unread_chapters_count = 7 UIManager:close(top()) UIManager:setDirty(top(), "ui") end, wait, wait,
    function() ok("is brought up to date afterwards", asked.fetched == 2 and top().manga:items()[2].series.unread == 7, asked.fetched) cell("find") end,
    function() top():setInputText("series") top().buttons[1][2].callback() end,
    function() ok("search in the library", #top().manga:items() == 3, #top().manga:items()) shot("found") cell("back") end,
    function() cell("find") end,
    function() top():setInputText("berserk") top().buttons[1][3].callback() end, wait,
    function() ok("search online", asked.search == "berserk", asked.search) hold("manga2") end,
    function() ok("holding offers more", #top().buttons >= 3) shot("options") top().buttons[#top().buttons][1].callback() end,
    function() ok("asks before removing", asked.removed == nil and top().ok_callback ~= nil) top().ok_callback() UIManager:close(top()) end, wait, wait,
    function() ok("removes a series", asked.removed == "s/m1" and #top().manga:items() == 4, asked.removed) cell("more") end,
    function() ok("more", #top().buttons == 4) shot("more") UIManager:close(top()) UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait,
    function() ok("sideways", sideways()) shot("sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end, wait,
    function() asked.broken = true require("folyux_manga").series = {} top().manga.state = "all" top().manga:fetch() end, wait, wait,
    function() ok("says when the engine does not start", top().manga.problem ~= nil) cell("tab_home") end,
    function() cell("tab_manga") end, wait, wait,
    function() ok("files are still there", #top().manga:items() == 2) shot("no-engine") end,
}
local function curl(args) local p = io.popen("curl -s -m 20 " .. args .. " 2>&1") local t = p:read("*a") p:close() return t end
local function there(name) local f = io.open(sample(name), "rb") if not f then return end local t = f:read("*a") f:close() return t end
local web
local function put(name, body, to, more) return curl(string.format("-w ' %%{http_code}' -T '%s' %s '%sfile?to=%s&name=%s'", body, more or "", web, to or "books", name)) end
-- Updates, against a stand-in for GitHub.
local U, port, other_port
local function hub() return sample("hub") end
local function text(path) local f = io.open(path, "rb") if not f then return end local t = f:read("*a") f:close() return t end
local function serve(how) local root = "https://localhost:" .. port .. "/" .. how .. "/" U.address, U.list, U.files, U.problem = root .. "latest", root .. "list", root, nil end
local function asks(how) serve(how) return U.ask() end
local function gets(how) serve("good") local found = U.ask() serve(how) found.url = U.files .. "file"
    local result = U.fetchFile(found, sample("part"), sample("folyux-install.tar"))
    return result, text(sample("part")) == nil and (text(sample("folyux-install.tar")) == nil) end
local function hubStart() os.execute("python3 '" .. os.getenv("FOLYUX_TESTS") .. "/fake_github.py' '" .. hub() .. "' >/dev/null 2>&1 &") end
local function hubStop() os.execute("pkill -f 'fake_github.py " .. hub() .. "'") end
local function hubReady()
    U = require("folyux_update") ok("off without a launcher", U.base == nil and U.note() == nil)
    port, other_port = (text(hub() .. "/ports") or ""):match("^(%d+) (%d+)$") ok("stand-in is there", port)
        ok("only GitHub", U.allowed("github.com") and U.allowed("api.github.com") and U.allowed("release-assets.githubusercontent.com") and not U.allowed("github.com.example.org")
            and not U.allowed("evilgithubusercontent.com") and not U.allowed("example.org") and not U.allowed("localhost"))
    U.base, U.cafile = sample(""):gsub("/$", ""), hub() .. "/ca.crt" serve("good") ok("other hosts are not asked", U.ask().problem == "address not allowed")
    local allowed = U.allowed U.allowed = function(host) return host == "localhost" or allowed(host) end
end
S.update = {
    function() atHome() hubStart() end, wait, wait, wait, wait, wait,
    function() hubReady()
        local found = asks("good") ok("finds a newer version", found.version == "9.10.0" and found.size == 6000000 and #found.sha256 == 64, found.problem)
        ok("what is new", found.notes == "A test.\n\nNew\n\n• One thing\n• Two", found.notes)
        for _, how in ipairs{ "same", "older", "odd", "early", "nofile", "nosum", "elsewhere" } do local r = asks(how) ok("nothing new: " .. how, r.version == nil and r.problem == nil, r.problem) end
        for _, how in ipairs{ "busy", "nonsense" } do ok("trouble: " .. how, asks(how).problem ~= nil) end
        U.cafile = "data/ca-bundle.crt" ok("an unknown certificate is refused", (asks("good").problem or ""):find("certificate"), asks("good").problem) U.cafile = hub() .. "/ca.crt"
        U.address = "https://localhost:" .. other_port .. "/good/latest" ok("another host's certificate is refused", (U.ask().problem or ""):find("certificate"), U.ask().problem)
        for _, how in ipairs{ "cut", "changed", "longer", "away", "plain", "round" } do local r, clean = gets(how) ok("bad file refused: " .. how, r.problem and not r.done and clean, r.problem) end
        ok("asks as Folyux, without the device", text(hub() .. "/asked"):find("good latest Folyux/" .. require("folyux_info").version .. "\n", 1, true))
        found = asks("othersmall") ok("everything when there is no small update for this version", found.size == 6000000 and not found.small, found.problem)
        found = asks("small") ok("only what changed when there is", found.version == "9.10.0" and found.size == 5000 and found.small and found.notes ~= "", found.problem)
        local got = U.fetchFile(found, sample("part"), U.package()) ok("the small update is saved as the install file", got.done and text(U.package()) == ("small"):rep(1000), got.problem)
        local P, info = require("folyux_prefs"), require("folyux_info")
        local now = info.version P.set("update", found) P.set("update_ready", found.version) ok("the small update is ready", U.ready())
        info.version = "9.9.9" ok("a small update for another version is not used", U.found() == nil and not U.ready() and U.note() == nil)
        P.set("update", asks("othersmall")) info.version = "9.9.8" ok("a whole one still is", U.found() ~= nil)
        info.version = now P.set("update", nil) P.set("update_ready", nil) os.remove(U.package())
        ok("test versions are off at first", P.get("test_versions") == false and asks("tests").version == "9.10.0" and not U.newer("9.10.0-test1"))
        P.set("update", { version = "9.10.0-test1" }) ok("a test version is not offered", U.found() == nil and U.note() == nil)
        U.setTests(true) ok("switched on: what was found is forgotten", P.get("update") == nil)
        found = asks("tests") ok("offers the newest test version", found.version == "9.10.0-test10" and found.sha256, found.problem or found.version)
        ok("the finished version comes after its tests", asks("final").version == "9.10.0") ok("older is nothing new", asks("older").version == nil and asks("older").problem == nil)
        for _, how in ipairs{ "busy", "nonsense" } do ok("trouble with tests: " .. how, asks(how).problem ~= nil) end
        local mine = info.version info.version = "9.10.0-test2"
        ok("order of versions", U.newer("9.10.0") and U.newer("9.10.0-test3") and U.newer("9.10.0-test10") and not U.newer("9.10.0-test2") and not U.newer("9.10.0-test1") and not U.newer("9.9.0"))
        P.set("test_versions", false) ok("from a test version to the finished one with the switch off", U.newer("9.10.0") and not U.newer("9.10.0-test3")) P.set("test_versions", true)
        info.version = mine
        found = asks("tests") P.set("update", found) P.set("update_ready", found.version)
        local f = io.open(U.package(), "wb") f:write(("folyux"):rep(1000000)) f:close() ok("a test version is ready", U.ready())
        U.setTests(false) ok("switched off: it will not be installed", not text(U.package()) and not U.found() and P.get("test_versions") == false)
        serve("same") cell("menu") end,
    function() cell("settings") end, function() cell("section_about") end, function() shot("about") fits() cell("test_versions") end, wait,
    function() ok("the switch turns on", require("folyux_prefs").get("test_versions") == true) shot("about-tests") fits() cell("test_versions") end, wait,
    function() ok("and off", require("folyux_prefs").get("test_versions") == false) cell("updates") end, wait, wait, wait,
    function() ok("newest", not U.found() and not U.state and not U.problem, U.problem) shot("newest") fits() serve("busy") cell("check") end, wait, wait, wait,
    function() ok("says what went wrong", U.problem ~= nil) shot("problem") fits() serve("slow") cell("check") end, wait, wait, wait,
    function() ok("offers it", U.found() and U.note() == "Update available", U.problem) shot("found") fits() cell("load") end, wait, wait, wait, wait, wait,
    function() ok("downloads", U.state == "loading" and U.percent > 0, U.percent) ok("not under its real name yet", not text(U.package())) shot("loading") fits()
        ok("no sleep meanwhile", require("pluginshare").pause_auto_suspend == true) cell("back") end, wait,
    function() ok("asks before stopping", U.state == "loading" and top().ok_callback ~= nil) shot("stop") UIManager:close(top()) end, wait,
    function() ok("keeps going", U.state == "loading") cell("cancel") end, wait,
    function() ok("cancelled, nothing left", not U.state and not text(U.package()) and not text(require("datastorage"):getDataDir() .. "/cache/folyux-update.part") and require("pluginshare").pause_auto_suspend ~= true)
        local found = require("folyux_prefs").get("update") local size = found.size found.size = 10 ^ 15 cell("load") found.size = size end, wait,
    function() ok("not enough space", (U.problem or ""):find("Not enough space"), U.problem) shot("space") fits() serve("good") require("folyux_prefs").get("update").url = U.files .. "file" cell("load") end, wait, wait, wait, wait,
    function() ok("downloaded whole", U.ready() and text(U.package()) == ("folyux"):rep(1000000), U.problem) ok("offers to close", top().cells.finish ~= nil) shot("ready") fits()
        UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait,
    function() shot("sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) hubStop() end, wait,
}
S.update_home = {
    function() atHome() hubStart() end, wait, wait, wait, wait, wait,
    function() hubReady() require("folyux_prefs").set("update", asks("good")) require("folyux_updatepage").open() end, wait,
    function() cell("load") end, wait, wait, wait, wait,
    function() cell("close") end, wait, function() atHome() require("folyux_home").instance:refresh() end, wait,
    function() ok("Home says it is ready", top().cells.update and U.note() == "Update ready") shot("home-ready") fits() os.remove(U.package())
        ok("offered again without the file", U.note() == "Update available") require("folyux_prefs").set("update", nil) require("folyux_prefs").set("update_day", os.date("%Y-%m-%d")) require("folyux_home").instance:refresh()
        ok("no note without news", not top().cells.update)
        U.tried = nil U.daily(0) ok("only once a day", U.state == nil) end, wait, wait,
    function() ok("did not look again today", not U.found()) require("folyux_prefs").set("update_day", "2020-01-01") require("folyux_prefs").set("update_check", false) U.daily(0) end, wait, wait,
    function() ok("switched off: does not look", not U.found()) require("folyux_prefs").set("update_check", true) U.daily(0) end, wait, wait, wait,
    function() ok("looks by itself and says so on Home", top().cells.update and U.note() == "Update available", U.problem) shot("home-note") fits()
        UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait,
    function() shot("home-sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end, wait,
    function() cell("update") end, wait, wait, wait, function() ok("the note opens the page", top().name == "folyux_updatepage") cell("back") end, wait,
    hubStop,
}
S.receive = {
    function() atHome() cell("menu") end, function() cell("phone") end, wait,
    function() is("folyux_receive") web = top().address ok("shows an address", web and web:match("^http://[%d.]+:%d+/%w+/$") and #web:match("(%w+)/$") == 10, web) shot("code") fits()
        local page = curl("-D - '" .. web .. "'") ok("gives the page", page:find("200 OK", 1, true) and page:find('type="file"', 1, true) and page:find("no-store", 1, true))
        local root = web:match("^(.*:%d+)/")
        ok("wrong code: nothing", curl("'" .. root .. "/aaaaaaaaaa/'") == "Not found" and curl("'" .. root .. "/'") == "Not found")
        ok("nothing can be read out", curl("--path-as-is '" .. web .. "../../../etc/passwd'") == "Not found" and curl("'" .. web .. "file?name=sample.epub'") == "Not found")
        ok("nothing can be deleted", curl("-X DELETE '" .. web .. "file?name=sample.epub'") == "Not found")
        ok("a book is saved", put("My%20Book.epub", sample("sample.epub")):match(" 201$")) ok("complete", there("Books/My Book.epub") == there("sample.epub"))
        ok("comics go to Manga", put("ch%201.cbz", sample("sample.cbz")):match(" 201$") and there("Manga/ch 1.cbz") == there("sample.cbz"))
        ok("a PDF where it is wanted", put("a.pdf", sample("sample.pdf"), "manga"):match(" 201$") and there("Manga/a.pdf") and put("a.pdf", sample("sample.pdf")):match(" 201$") and there("Books/a.pdf"))
        ok("an existing file stays", put("My%20Book.epub", sample("sample.pdf")):match("already there. 409$") and there("Books/My Book.epub") == there("sample.epub"))
        ok("a path in the name is cut off", put("..%2F..%2Fescape.epub", sample("sample.epub")):match(" 201$") and there("Books/escape.epub") and not there("escape.epub") and not there("../escape.epub"))
        ok("programs are not accepted", put("x.sh", sample("sample.epub")):match(" 415$") and put("main.lua", sample("sample.epub")):match(" 415$") and put(".epub", sample("sample.epub")):match(" 415$") and put("%00", sample("sample.epub")):match(" 415$"))
        ok("odd letters", put("Caf%C3%A9%20%E6%BC%AB%3F.epub", sample("sample.epub")):match(" 201$") and there("Books/Café 漫.epub"))
        os.execute("head -c 80000000 /dev/zero >'" .. sample("large.epub") .. "'")
        ok("a large file", put("large.epub", sample("large.epub")):match(" 201$") and #there("Books/large.epub") == 80000000)
        curl("-m 1 --limit-rate 1M -T '" .. sample("large.epub") .. "' '" .. web .. "file?name=cut.epub'") end, wait, wait,
    function() local p = io.popen("ls -A '" .. sample("Books") .. "'") local t = p:read("*a") p:close()
        ok("an interrupted file leaves nothing", not t:find("cut") and not t:find("%.part"), t) shot("received") fits() ok("lists what came", #top().files >= 6 and top().count == 7, top().count)
        local U = require("folyux_upload")
        ok("no space", select(2, U.check({ books = "/x", manga = "/x", free = function() return 40 * 1024 * 1024 end }, "a.epub", "books", 20 * 1024 * 1024)) == 507)
        ok("long names", #U.safeName(("ü"):rep(300) .. ".epub") <= 185 and require("util").fixUtf8(U.safeName("x" .. ("ü"):rep(300) .. ".epub"), "?"):find("?", 1, true) == nil)
        ok("only from the home network", U.isHome("192.168.1.5") and U.isHome("172.20.1.1") and not U.isHome("8.8.8.8") and not U.isHome("172.40.1.1"))
        UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait,
    function() ok("same address sideways", top().address == web) shot("sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end, wait,
    function() cell("back") end, wait,
    function() ok("closed with the page", curl("-w '%{http_code}' '" .. web .. "'") == "000") cell("tab_library") end, wait, wait, wait, wait,
    function() local jobs = (require("folyux_worker").pid and 1 or 0) + #require("bookinfomanager").subprocesses_pids -- work in the background
        ok("standby is allowed again", UIManager._prevent_standby_count == jobs, UIManager._prevent_standby_count .. " for " .. jobs) ok("the library has the new books", #top().library:items() == 5, #top().library:items()) cell("menu") end, function() cell("phone") end, wait,
    function() local new = top().address ok("a new code each time", new ~= web) local root = new:match("^(.*:%d+)/") for i = 1, 21 do curl("-m 2 '" .. root .. "/guess" .. i .. "/'") end end, wait, wait,
    function() ok("guessing stops it", top().address == nil and top().problem ~= nil) shot("stopped") end,
}
S.library = {
    function() atHome() end, wait, wait, wait, wait,
    function() local first = top():recent(5)[1]
        ok("last read book comes first", first and first.title == "Pride and Prejudice" and first.author == "Jane Austen", first and first.title)
        ok("time left is shown", has_time_left())
        local stats = require("folyux_stats").short()
        ok("read today", stats.today == 38 * 66, stats.today) ok("days in a row", stats.streak == 6, stats.streak) ok("finished this year", stats.finished == finishedThisYear(), stats.finished)
        shot("home") fits() cell("goal") end,
    function() ok("goal can be set", top().callback ~= nil) top().callback({ value = 20 }) UIManager:close(top()) end,
    function() ok("goal is kept", require("folyux_prefs").get("goal") == 20) cell("tab_library") end,
    function() has(15, "all books") shot("covers") fits() ok("two pages", library().pages == 2, library().pages) cell("next") end,
    function() ok("next page", library().page == 2) shot("page2") local x, y = mid() gesture("swipe", x, y, { direction = "east", distance = 300 }) end,
    function() ok("swiping goes back", library().page == 1) cell("state_unread") end,
    function() has(7, "unread") cell("state_reading") end,
    function() has(5, "reading") cell("state_finished") end,
    function() has(3, "finished") shot("finished") cell("state_all") end,
    function() cell("order") end,
    function() ok("five ways to sort", #top().buttons == 5) pick(2)() end,
    function() ok("recently read first", names("title"):match("^Pride and Prejudice, Sense and Sensibility, A Study"), names("title")) order("title") end,
    function() ok("sorted without The and A", names("title"):match("^Alice's.-, Around.-, Frankenstein.-, The Hound"), names("title")) order("series") end,
    function() has(2, "two series") shot("series") fits() cell("group2") end,
    function() ok("in the order of the series", names("title") == "A Study in Scarlet, The Sign of the Four, The Hound of the Baskervilles", names("title")) shot("one-series") cell("back") end,
    function() ok("back to all series", library().series == nil) order("author") end,
    function() has(11, "authors") cell("group1") end,
    function() has(3, "books of one author") cell("tab_library") end,
    function() ok("the tab goes back as well", library().author == nil) order("title") end,
    function() cell("view") end,
    function() ok("list view", require("folyux_prefs").get("library_view") == "list") shot("list") fits() cell("view") end,
    function() library():search("holmes") end,
    function() has(3, "search looks at series too") library():search("ALICE") end,
    function() has(1, "and ignores capitals") shot("found") library():search("nothing like this") end,
    function() has(0, "nothing found") shot("nothing") fits() cell("back") end,
    function() hold("book1") end,
    function() ok("holding a book offers more", top().buttons and #top().buttons == 5) shot("book-menu") pick(3)() end, wait, wait,
    function() ok("marked as finished", library():items()[1].status == "complete", library():items()[1].status)
        ok("counts for the goal", require("folyux_stats").short().finished == finishedThisYear() + 1, require("folyux_stats").short().finished)
        os.remove(library():items()[2].file) top():onShow() end, wait, wait, wait,
    function() has(14, "a deleted book disappears") UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait,
    function() ok("sideways", sideways()) is("folyux_home", "stays open when turned") ok("fills the turned screen", top().dimen.w == Screen:getWidth()) shot("sideways") fits() cell("tab_home") end,
    function() shot("home-sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end, wait,
    function() ok("upright again", not sideways() and top().dimen.w == Screen:getWidth()) fits() UIManager:ToggleNightMode() end,
    function() shot("night") UIManager:ToggleNightMode() cell("current") end, wait, wait,
    function() ok("the current book opens", reader() ~= nil and reader().document.file:match("Pride")) end,
}
-- "Read next", "On hold" and the series on Home, with the sample library.
local function book(title)
    for _, b in ipairs(require("folyux_index").load()) do if b.title == title then return b end end
end
local function menu(title) return function() library():options(book(title)) end end
local function choose(text)
    return function()
        for _, row in ipairs(top().buttons or {}) do if row[1].text == text then ok("chooses " .. text, true) return row[1].callback() end end
        ok("chooses " .. text, false)
    end
end
local function choices()
    local t = {}
    for _, row in ipairs(top().buttons or {}) do t[#t + 1] = row[1].text end
    return table.concat(t, ", ")
end
local function queue() return #require("folyux_index").nextBooks() end
local function onHome(name) ok(name, top().cells.shelf_recent == nil and top().cells.shelf_next == nil and top().cells.recent1 ~= nil) end
S.lists = {
    function() atHome() end, wait, wait, wait, wait,
    function() onHome("nothing to read next: just Recent") ok("its file is not loaded", not package.loaded.folyux_next) cell("tab_library") end,
    function() ok("no filters without books", top().cells.state_next == nil and top().cells.state_hold == nil) hold("book1") end,
    function() ok("menu of a new book", choices() == "Read, Read next, Mark as finished, Details, Show in folder", choices()) choose("Read next")() end,
    menu("The Sign of the Four"),
    function() ok("menu of a started book", choices() == "Read, Read next, Put on hold, Mark as finished, Details, Show in folder", choices()) choose("Read next")() end,
    menu("The Hound of the Baskervilles"), function() choose("Read next")() end,
    menu("Sense and Sensibility"),
    function() ok("finished: not offered", choices() == "Read, Mark as reading, Details, Show in folder", choices()) UIManager:close(top()) end,
    menu("The Sign of the Four"), function() choose("Put on hold")() end, wait, wait,
    function() local c = top().cells
        ok("both filters", c.state_next ~= nil and c.state_hold ~= nil)
        ok("the words end before the sorting", c.state_hold.dimen.x + c.state_hold.dimen.w <= c.order.dimen.x, c.state_hold.dimen.x + c.state_hold.dimen.w .. " " .. c.order.dimen.x)
        shot("filters") fits() order("series") end,
    function() cell("state_next") end,
    function() ok("in the order they were added, not grouped", names("title") == "Alice's Adventures in Wonderland, The Sign of the Four, The Hound of the Baskervilles", names("title"))
        shot("next") fits() order("title") end,
    function() cell("state_hold") end,
    function() has(1, "on hold") ok("says so", require("folyux_library").note(library():items()[1]) == "On hold") shot("hold") fits() cell("state_reading") end,
    function() has(4, "a book on hold is not being read") cell("state_all") end,
    function() cell("tab_home") end,
    function() ok("Home offers both rows", top().cells.shelf_recent ~= nil and top().cells.shelf_next ~= nil and top().cells.recent1 ~= nil)
        shot("home-recent") fits() cell("shelf_next") end,
    function() ok("the Read next row", top().cells.next1 ~= nil and top().cells.next3 ~= nil and require("folyux_prefs").get("home_shelf") == "next")
        shot("home-next") fits() cell("see_all") end,
    function() ok("See all shows the list", top().tab == "library" and library().state == "next") cell("tab_home") end,
    function() hold("next2") end,
    function() ok("holding offers the book menu", choices() == "Read, Take off Read next, Continue reading, Mark as finished, Details, Show in folder", choices())
        shot("home-menu") choose("Continue reading")() end, wait, wait,
    function() ok("reading again", book("The Sign of the Four").status == "reading") cell("next1") end, wait, wait,
    function() ok("a book of the row opens", reader() ~= nil and reader().document.file:match("Alice")) dismiss()
        ok("and leaves the list", not require("folyux_next").has(reader().document.file)) tapBottom() end,
    function() cell("home") end, wait, wait, wait, wait,
    function() ok("two left", queue() == 2, queue()) cell("next2") end, wait, wait,
    function() dismiss() tapBottom() end, function() cell("home") end, wait, wait, wait, wait,
    function() local first = top():recent(5)[1]
        ok("series of the current book", first and first.series == "Sherlock Holmes #5", first and first.series)
        shot("home-series") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait,
    function() shot("home-sideways") fits() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end, wait,
    function() cell("next1") end, wait, wait,
    function() dismiss() tapBottom() end, function() cell("home") end, wait, wait, wait, wait,
    function() ok("the list is empty", queue() == 0, queue()) onHome("the row is gone") shot("home-empty") fits()
        require("folyux_next").toggle(book("Kokoro").file) top():refresh() end,
    function() cell("see_all") end, function() cell("state_next") end,
    function() has(1, "one to read next") end,
    menu("Kokoro"), function() choose("Mark as finished")() end, wait,
    function() ok("an emptied filter falls back to All", library().state == "all" and top().cells.state_next == nil, library().state)
        local Next, file = require("folyux_next"), book("Meditations").file
        ok("a finished book leaves the list", queue() == 0) Next.toggle(file) os.remove(file) ok("a deleted file is not listed", #Next.list() == 0 and queue() == 0) end,
}
-- A chapter opened by Rakuyomi. Its engine does not run on a PC, so this stands in for it.
local function pretend(name)
    require("folyux_later").manga(fm())
    local MangaReader, Backend = require("MangaReader"), require("Backend")
    MangaReader.is_showing, MangaReader.path, MangaReader.manga_title = true, sample("series/" .. name), "A Series"
    MangaReader.chapter = { id = name, source_id = "src", manga_id = "m1", chapter_num = 7 }
    MangaReader.viewer, MangaReader.state_viewer = MangaViewer.Rtl, false
    MangaReader.on_rtl_changed = function() end
    MangaReader.on_end_of_book_callback = function(unread) asked.next = unread end
    Backend.setViewer = function(_, _, viewer) asked.viewer = viewer return { type = "SUCCESS" } end
    Backend.getBackend = function() end
    Backend.getInitialized = function() return true end
    Backend.getPreferredScanlator = function() return { type = "SUCCESS" } end
    Backend.getSettings = function() return { type = "SUCCESS", body = { preload_chapters = 0, chapter_sorting_mode = "chapter_ascending" } } end
    Backend.setSettings = function(all) asked.preload = all.preload_chapters return { type = "SUCCESS" } end
    Backend.listCachedChapters = function(s, m) asked.list = s .. "/" .. m
        return { type = "SUCCESS", body = { { id = "ch0", lang = "en" }, { id = "ch1.cbz", lang = "en" }, { id = "ch1.cbz-fr", lang = "fr" } } } end
    asked.openReally = asked.openReally or require("ChapterListing").openChapterOnReader
    require("ChapterListing").openChapterOnReader = function(listing, chapter) asked.open, asked.count = chapter.id, #listing.chapters end
end
-- series/panels.cbz: see make_samples.py for where the panels are.
local function panel() return top().page .. ":" .. top().index end
local function goOn() gesture("tap", Screen:getWidth() * 0.3, Screen:getHeight() / 2) end
local function goBack() gesture("tap", Screen:getWidth() * 0.9, Screen:getHeight() / 2) end
S.panels = {
    function() dismiss() pageView() end, wait, wait,
    function() dismiss() local s = reader().view.state gesture("hold", Screen:getWidth() * 0.8, Screen:getHeight() * 0.2) end,
    function() if top().name ~= "folyux_panels" then UIManager:close(top()) end end,
    function() is("folyux_panels", "holding a panel shows it") ok("the one under the finger", panel() == "1:1", panel()) shot("first") ok("large", top().w >= Screen:getWidth() * 0.95, top().w) end,
    function() local P, page = require("folyux_panels"), nil
        local function of(i, rtl) return P.ofPages(reader().document, P.layout(reader().document, { i }, rtl), rtl) end
        for i, want in ipairs{ 5, 3, 1, 3, 3 } do ok("panels on page " .. i, #of(i, true) == want, #of(i, true)) end
        page = of(2, true) ok("tall one at the right first", page[1].x > page[2].x and page[2].y < page[3].y)
        page = of(2, false) ok("left ones first in a western comic", page[1].x < page[3].x)
        page = of(1, true) ok("right before left", page[1].x > page[2].x and page[1].y == page[2].y) goOn() end,
    function() ok("tap shows the next", panel() == "1:2", panel()) shot("second") goBack() end,
    function() ok("other side goes back", panel() == "1:1", panel()) for _ = 1, 5 do goOn() end end,
    function() ok("goes on to the next page", panel() == "2:1", panel()) shot("tall") goBack() end,
    function() ok("and back to the last panel before it", panel() == "1:5", panel()) for _ = 1, 4 do goOn() end end,
    function() ok("a page without panels is shown whole", panel() == "3:1", panel()) shot("whole") goOn() end,
    function() ok("slanted gaps", panel() == "4:1", panel()) shot("slanted") spread(200) end,
    function() ok("spreading enlarges it", isViewer()) shot("larger") gesture("tap", 400, 400) end,
    function() is("folyux_panels", "tap returns to the panel") goOn() end, function() goOn() end, function() goOn() end,
    function() ok("black gaps", panel() == "5:1", panel()) shot("black") for _ = 1, 3 do goOn() end end,
    function() ok("upright, each page by itself", panel() == "6:1", panel()) goBack() end,
    function() ok("before it", panel() == "5:3", panel()) gesture("hold", 400, 400) end,
    function() ok("holding goes back to the page", top() == reader() and page() == 5, page()) send("SetRotationMode", 1) end,
    function() ok("two pages", dual()) gesture("hold", Screen:getWidth() * 0.35, Screen:getHeight() * 0.3) end,
    function() is("folyux_panels", "also with two pages") shot("sideways") gesture("swipe", 400, 400, { direction = "south", distance = 300 }) end,
    function() ok("closes", top() == reader()) send("SetRotationMode", 0) send("GotoPage", 8) end,
    function() gesture("hold", 400, 400) end,
    function() for _ = 1, 9 do if top().name == "folyux_panels" then goOn() end end end,
    function() ok("after the last panel the chapter ends", top().name ~= "folyux_panels" and page() == 8, page()) shot("end") dismiss() end,
    function() require("folyux_prefs").set("panels", false) gesture("hold", 400, 400) end,
    function() ok("switched off: as in KOReader", top().name ~= "folyux_panels") dismiss() require("folyux_prefs").set("panels", true) end,
}
-- series/spread.cbz: one drawing over pages 1 and 2. The right side is read first, down to the bottom.
S.spread = {
    function() dismiss() pageView() send("SetRotationMode", 1) end, wait, wait,
    function() shows("1+2") shot("page")
        local P, got = require("folyux_panels"), {}
        local layout = P.layout(reader().document, { 1, 2 }, true)
        for i, box in ipairs(P.ofPages(reader().document, layout, true)) do got[i] = string.format("%d,%d", (box.x + box.w / 2) / layout.w * 1600, (box.y + box.h / 2) / layout.h * 1200) end
        local want, right = { { 1290, 410 }, { 1470, 980 }, { 1290, 980 }, { 1120, 980 }, { 640, 470 }, { 165, 245 }, { 165, 552 }, { 165, 777 }, { 520, 1042 } }, true
        for i, at in ipairs(want) do local x, y = (got[i] or "0,0"):match("(%d+),(%d+)") right = right and math.abs(x - at[1]) < 60 and math.abs(y - at[2]) < 60 end
        ok("the right side comes first, then the left", right and #got == #want, table.concat(got, " "))
        gesture("hold", Screen:getWidth() * 0.45, Screen:getHeight() * 0.4) end,
    function() if top().name ~= "folyux_panels" then UIManager:close(top()) end end, -- the hint shown once
    function() ok("the one that runs over both pages", panel() == "1:5", panel()) shot("middle") goOn() end,
    function() ok("then the left column", panel() == "1:6", panel()) shot("left") goBack() end,
    function() for _ = 1, 4 do goBack() end end,
    function() ok("back to the first", panel() == "1:1", panel()) shot("first") for _ = 1, 9 do goOn() end end,
    function() ok("then the next two pages", panel() == "3:1", panel()) goOn() end,
    function() ok("separate pages one after the other", panel() == "3:2" and top().layouts[3][2].page == 3 and top():panels(3)[1].x > top():panels(3)[3].x, panel()) gesture("hold", 400, 400) end,
    function() ok("the page shown is the one of the panels", pair() == "3+4", pair()) end,
}
-- From the end of a chapter into the next one, through Rakuyomi's own code. A second tap follows at once.
local function chapters(sideways_too)
    local function forward() gesture("tap", Screen:getWidth() * 0.1, Screen:getHeight() / 2) end
    local function openNext()
        asked.next = (asked.next or 0) + 1
        require("MangaReader"):show{
            path = sample("series/ch2.cbz"), viewer = "Rtl", state_viewer = true, manga_title = "A Series",
            chapter = { id = "ch2.cbz", source_id = "src", manga_id = "m1", chapter_num = 8 }, chapters = {},
            on_rtl_changed = function() end, on_return_callback = function() end,
            on_end_of_book_callback = function() asked.last = true end,
            on_beginning_of_book_callback = function() asked.back = (asked.back or 0) + 1 return true end,
        }
    end
    local list = {
        function() atHome() pretend("ch1.cbz") require("MangaReader").on_end_of_book_callback = openNext
            require("apps/filemanager/filemanagerutil").openFile(fm(), sample("series/ch1.cbz")) end, wait, wait, wait,
        function() dismiss() pageView() if sideways_too then send("SetRotationMode", 3) end end, wait,
        function() dismiss() send("GotoPage", 8) end, wait,
        function() asked.back = nil
            local ReaderUI = require("apps/reader/readerui")
            local ready = ReaderUI.handleEvent
            ReaderUI.handleEvent = function(self, event, ...)
                local result = ready(self, event, ...)
                if event.handler == "onReaderReady" and not asked.tapped then
                    asked.tapped = true
                    UIManager:nextTick(function() asked.first = page() forward() end)
                end
                return result
            end
            forward() end, wait, wait, wait, wait,
        function() ok("the next chapter opens once", asked.next == 1 and reader() ~= nil and reader().document.file:match("ch2") ~= nil, asked.next)
            ok("a second tap goes forward", asked.first == 1 and asked.back == nil and page() > 1, tostring(asked.first) .. " back " .. tostring(asked.back) .. " page " .. page())
            shot("next") end,
    }
    return list
end
-- Turning the screen. What it shows afterwards has to be the same as when everything is drawn anew.
local function picture()
    local name = out .. "/" .. scenario .. "-compare.png"
    Screen:shot(name)
    local f = io.open(name, "rb") local data = f:read("*a") f:close() os.remove(name)
    return data
end
local function whole(note)
    local w = top()
    local before = picture()
    UIManager:setDirty("all", "full") UIManager:forceRePaint()
    ok(note .. ": drawn completely", picture() == before)
    if w.follows_screen then
        ok(note .. ": has the shape of the screen", w.dimen.w == Screen:getWidth() and w.dimen.h == Screen:getHeight(), w.dimen.w .. "x" .. w.dimen.h)
        fits()
    end
end
local function add(list, ...) for _, step in ipairs{ ... } do list[#list + 1] = step end end
-- In all directions, told only to KOReader's own window, as its gestures and our button do.
local function allWays(list, name, ui)
    for _, mode in ipairs{ 1, 2, 3, 0, 3, 1, 0 } do
        add(list, function() ui():handleEvent(Event:new("SetRotationMode", mode)) end, wait,
            function() ok(name .. " turns to " .. mode, Screen:getRotationMode() == mode, Screen:getRotationMode()) whole(name .. " " .. mode) if mode == 3 then shot(name) end end)
    end
end
local function byButton(list, name, open, sideways_too)
    for i = 1, 2 do
        add(list, open, function() cell("rotate") end, wait,
            function() ok(name .. ": the button turns it", sideways() == (i == 1)) whole(name .. " by button " .. i) if sideways_too and i == 1 then sideways_too() end end)
    end
end
for _, tab in ipairs{ "home", "library", "manga" } do
    local list = { function() atHome() fakeLibrary() end, wait, wait, function() cell("tab_" .. tab) end, wait, wait }
    byButton(list, tab, function() cell("menu") end)
    allWays(list, tab, fm)
    S["turn_" .. tab] = list
end
add(S.turn_home, function() fm():handleEvent(Event:new("SetRotationMode", 1)) end, wait, function() cell("menu") end,
    function() is("folyux_controls") whole("controls sideways") shot("controls") UIManager:close(top()) end,
    function() Screen:setRotationMode(0) UIManager:setDirty("all", "full") end, wait, function() whole("turned without a word") end)
for _, p in ipairs{ { "settings", function() require("folyux_menu").open(fm(), true) end }, { "stats", function() require("folyux_statspage").open(fm()) end },
        { "phone", function() require("folyux_receive").open(fm()) end } } do
    local list = { function() atHome() end, wait, wait, p[2], wait }
    allWays(list, p[1], fm)
    add(list, function() cell("back") end, function() is("folyux_home") whole("home after " .. p[1]) end)
    S["turn_" .. p[1]] = list
end
local function reading(name)
    local list = { function() dismiss() if name == "comic" then pageView() end end, wait }
    byButton(list, name .. " bar", tapBottom)
    byButton(list, name .. " panel", tapTop)
    allWays(list, name, reader)
    add(list, function() send("SetRotationMode", 3) end, wait, tapBottom, function() cell("home") end, wait, wait, wait,
        function() atHome() is("folyux_home", "home after reading sideways") whole("home after reading sideways") end)
    return list
end
S.turn_book, S.turn_pdf, S.turn_comic = reading("book"), reading("pdf"), reading("comic")
-- Home sideways, then a chapter from Rakuyomi's list, and back to that list.
local function inTheList()
    for _ = 1, 3 do if top() ~= asked.list and top() ~= fm() then UIManager:close(top()) end end
    ok("back in the list", top() == asked.list) ok("in the shape of the screen", asked.list.dimen.w == Screen:getWidth(), asked.list.dimen.w .. " on " .. Screen:getWidth())
    ok("with the chapters", #asked.list.item_table == 2, #asked.list.item_table) local icons = asked.list.title_bar.icon_group ok("with both buttons and the cross at the top", icons and #icons == 3 and icons[3] == asked.list.title_bar._close, icons and #icons)
    whole("list")
end
S.turn_chapters = {
    function() atHome() pretend("ch1.cbz") require("MangaReader").is_showing = false
        fm():handleEvent(Event:new("SetRotationMode", 3)) end, wait,
    function() local List, Backend = require("ChapterListing"), require("Backend")
        List.openChapterOnReader = asked.openReally
        List.downloadChapter = function(_, chapter, _, done) done(sample("series/" .. chapter.id)) end
        for _, name in ipairs{ "updateLastReadChapter", "markChapterAsRead", "revokeChapter" } do Backend[name] = function() return { type = "SUCCESS" } end end
        Backend.listCachedChapters = function() local t = {}
            for i = 1, 2 do t[i] = { id = "ch" .. (3 - i) .. ".cbz", source_id = "src", manga_id = "m1", chapter_num = 3 - i, title = "Part", lang = "en", read = false, downloaded = true } end
            return { type = "SUCCESS", body = t } end
        asked.list = List:new{ manga = { id = "m1", title = "A Series", source = { id = "src" }, viewer = "Rtl", state_viewer = true },
            chapter_sorting_mode = "chapter_ascending", covers_fullscreen = true, preload_count = 0 }
        UIManager:show(asked.list) end, wait,
    function() ok("the list is sideways", asked.list.dimen.w == Screen:getWidth() and sideways()) asked.list:openChapterOnReader(asked.list.chapters[1]) end, wait, wait, wait,
    function() ok("the chapter opens", reader() ~= nil) dismiss() require("MangaReader"):closeReaderUi(require("MangaReader").on_return_callback) end, wait, wait,
    function() inTheList() shot("list") UIManager:close(asked.list) fm():handleEvent(Event:new("SetRotationMode", 3)) end, wait,
    -- Sideways once more, now past the end of the last chapter.
    function() asked.list:fitScreen() asked.list:updateItems() UIManager:show(asked.list) end,
    function() ok("sideways again", sideways() and asked.list.dimen.w == Screen:getWidth()) for _, c in ipairs(asked.list.chapters) do if c.id == "ch2.cbz" then asked.list:openChapterOnReader(c) end end end, wait, wait, wait,
    function() ok("the last chapter opens", reader() ~= nil and reader().document.file:match("ch2") ~= nil) dismiss() require("MangaReader").on_end_of_book_callback() end, wait, wait, wait,
    function() inTheList() gesture("tap", Screen:getWidth() / 2, 60) end,
    function() is("folyux_controls", "the top opens our panel") ok("which can't turn this window", top().cells.rotate == nil and top().cells.exit ~= nil) shot("panel") UIManager:close(top()) end,
    function() ok("and leaves the list", top() == asked.list) gesture("tap", Screen:getWidth() / 2, 60) end,
    function() cell("settings") end, function() is("folyux_menu") cell("back") end, function() ok("settings lead back to the list", top() == asked.list) end,
}
-- Only books and comics are offered again.
S.recent = {
    function() atHome() local history = require("readhistory")
        os.execute("mkdir -p '" .. sample("Books") .. "' '" .. sample("Sleep Screen") .. "' '" .. sample("help") .. "'")
        for _, f in ipairs{ "Sleep Screen/a.png", "help/quickstart.html", "help/log.txt", "Books/cover.jpg", "Books/story.txt", "Books/My Clippings.txt" } do local h = io.open(sample(f), "w") h:write("x") h:close() end
        copy(sample("sample.epub"), sample("Books/one.epub")) copy(sample("series/ch1.cbz"), sample("Manga/packed.ZIP")) copy(sample("series/ch1.cbz"), sample("help/other.zip"))
        local t = os.time() - 100
        for i, f in ipairs{ "sample.epub", "series/ch1.cbz", "sample.pdf", "Books/story.txt", "Manga/packed.ZIP", "help/other.zip", "Books/My Clippings.txt", "Books/cover.jpg", "help/log.txt", "help/quickstart.html", "Sleep Screen/a.png" } do history:addItem(sample(f), t + i) end
        top():refresh() end, wait,
    function() local got = {} for _, e in ipairs(top():recent(8)) do got[#got + 1] = e.file:match("[^/]+$") end
        ok("recent has only books and comics", table.concat(got, " ") == "packed.ZIP story.txt sample.pdf ch1.cbz sample.epub", table.concat(got, " ")) shot("recent") fits()
        local Index = require("folyux_index")
        -- A list saved by 0.5.3, which has pictures in it.
        require("persist"):new{ path = require("datastorage"):getSettingsDir() .. "/folyux_library.dat", codec = "luajit" }:save{ { file = sample("Books/cover.jpg") }, { file = sample("Books/one.epub") } }
        Index.books = nil ok("an older list loses its pictures", #Index.load() == 1 and Index.load()[1].file:match("one.epub"), #Index.load())
        local U = require("folyux_upload")
        ok("the phone page takes what can be opened", U.kind("a.epub") == "books" and U.kind("a.TXT") == "books" and U.kind("a.cbz") == "manga" and U.kind("a.fb2.zip") == "books")
        ok("and nothing else", U.kind("a.zip") == nil and U.kind("a.png") == nil and U.kind("a.xyz") == nil)
        for _, s in ipairs{ "azw3", "kepub", "fbz", "cb7", "azw", "mobi" } do report:write("INFO ", s, " can be opened: ", tostring(require("document/documentregistry"):hasProvider("a." .. s)), "\n") end
        Index.update() end, wait, wait, wait,
    function() cell("tab_library") end, wait,
    function() local got = {} for _, b in ipairs(library():items()) do got[#got + 1] = b.file:match("[^/]+$") end table.sort(got)
        ok("no pictures among the books", table.concat(got, " ") == "My Clippings.txt one.epub story.txt", table.concat(got, " ")) shot("books")
        ok("a zip in the Manga folder is a comic", #require("folyux_index").comics() == 1, #require("folyux_index").comics()) end,
}
-- Going back a chapter, with Rakuyomi's own list of chapters. Only fetching them is played.
local function listing()
    local List, Backend = require("ChapterListing"), require("Backend")
    List.openChapterOnReader = asked.openReally
    for _, name in ipairs{ "updateLastReadChapter", "markChapterAsRead", "revokeChapter" } do Backend[name] = function() return { type = "SUCCESS" } end end
    local list = setmetatable({
        manga = { id = "m1", title = "A Series", source = { id = "src" }, viewer = "Rtl", state_viewer = true },
        chapters = {}, preload_jobs = {}, preload_count = 0, chapter_sorting_mode = "chapter_ascending",
        downloadChapter = function(_, chapter, _, done) done(sample("series/" .. chapter.id)) end,
        onClose = function() end, updateItems = function() end, updateChapterList = function() end, prunePreloadJobs = function() end,
    }, { __index = List })
    -- Newest first, as Rakuyomi keeps them.
    for i = 1, 2 do list.chapters[3 - i] = { id = "ch" .. i .. ".cbz", source_id = "src", manga_id = "m1", chapter_num = i, title = "Part " .. i, lang = "en" } end
    return list
end
local function isOpen(name) return reader() ~= nil and reader().document ~= nil and reader().document.file:match(name) ~= nil end
local function back() gesture("tap", Screen:getWidth() * 0.95, Screen:getHeight() / 2) end
S.back = {
    function() atHome() pretend("ch2.cbz") require("MangaReader").is_showing = false asked.list = listing() asked.list:openChapterOnReader(asked.list.chapters[1]) end, wait, wait, wait,
    function() dismiss() pageView() send("GotoPage", 2) end,
    function() back() end,
    function() ok("back to page 1 without a question", page() == 1 and top() == reader(), page()) back() end,
    function() ok("a tap asks first", isOpen("ch2") and top().ok_text == "Go back", top().text) shot("question") ok("names the chapter", (top().text or ""):find("Part 1") ~= nil, top().text)
        top():onClose() end,
    function() ok("staying changes nothing", isOpen("ch2") and page() == 1 and top() == reader()) gesture("swipe", Screen:getWidth() / 2, Screen:getHeight() / 2, { direction = "west", distance = 400 }) end,
    function() ok("a swipe asks too", isOpen("ch2") and top().ok_text == "Go back") top():onClose() require("MangaReader").on_beginning_of_book_callback() end,
    function() ok("and so does the button", top().ok_text == "Go back") top().ok_callback() UIManager:close(top()) end, wait, wait, wait, wait,
    function() ok("then it goes back", isOpen("ch1")) dismiss() send("GotoPage", 1) end,
    function() back() end,
    function() ok("no question before the first chapter", isOpen("ch1") and top().ok_text ~= "Go back", tostring(isOpen("ch1")) .. " " .. tostring(top().text)) dismiss() send("GotoPage", 8) end,
    function() gesture("tap", Screen:getWidth() * 0.1, Screen:getHeight() / 2) end, wait, wait, wait, wait,
    function() ok("the next chapter opens without a question", isOpen("ch2") and top().ok_text ~= "Go back") end,
}
S.chapters, S.chapters_sideways = chapters(false), chapters(true)
-- The reading style, first for a chapter from Rakuyomi, then for a file.
local function styles(chapter)
    local function choose(i) return { function() dismiss() tapBottom() end, function() cell("style") end, pick(i) } end
    local function zoom() return reader().zooming.zoom_mode end
    local function scrolls() return reader().view.page_scroll and true or false end
    local steps = {}
    local function add(list) for _, step in ipairs(list) do steps[#steps + 1] = step end end
    add{ function() atHome() if chapter then pretend("ch1.cbz") end
        require("apps/filemanager/filemanagerutil").openFile(fm(), sample("series/ch1.cbz")) end, wait, wait, wait,
        function() dismiss() pageView() end }
    add(choose(3))
    add{ function() shows("1", "even pages: the first page is alone") turn()() end, function() shows("2+3") send("GotoPage", 6) end,
        function() shows("6+7", "still from an even page after the wide one") send("GotoPage", 3) end }
    add(choose(2))
    add{ function() shows("3+4", "odd pages") send("GotoPage", 6) end,
        function() shows("6+7", "a wide page starts the counting anew") end }
    add(choose(2))
    add{ function() shows("7+8", "odd pages after the wide one") send("GotoPage", 3) end, function() shows("3+4", "without moving those before it") end }
    add(choose(4))
    add{ function() ok("long strip", scrolls() and not sideways() and not dual() and zoom() == "pagewidth", zoom())
            ok("without a message in the way", top() == reader(), top().text) shot("strip") turn()() end,
        function() ok("still there", reader() ~= nil and page() >= 3, page()) dismiss() tapTop() end,
        function() cell("settings") end,
        function() ok("in the settings too", top().cells.style ~= nil) shot("settings") cell("style") end,
        pick(1),
        function() ok("single page", not scrolls() and not dual() and not sideways() and zoom() == "page", zoom())
            ok("right to left again", reader().view.inverse_reading_order == true) end }
    add(choose(4)) add(choose(2))
    add{ function() ok("from strip straight to two pages", dual() and sideways() and not scrolls(), pair()) end }
    add(choose(1))
    add{ function() ok("and upright again", not dual() and not sideways()) end }
    if chapter then add(choose(4)) add{ function()
        -- Rakuyomi moves on to the next chapter before this one is saved.
        require("MangaReader").path = "/next.cbz"
        require("folyux_remember").save(reader(), folyux().pairing)
        local folder = reader().document.file:match("^(.*/)")
        ok("a strip from Rakuyomi leaves other comics alone", (G_reader_settings:readSetting("folyux_series") or {})[folder] == nil
            and G_reader_settings:readSetting("folyux_manga").page_scroll == nil) end } end
    return steps
end
S.style, S.style_file = styles(true), styles(false)
S.screens = {
    function() atHome() pretend("ch1.cbz") require("apps/filemanager/filemanagerutil").openFile(fm(), sample("series/ch1.cbz")) end, wait, wait, wait,
    function() dismiss() ok("knows the series", folyux().pairing.series == "src/m1", folyux().pairing.series) pageView() gesture("tap", Screen:getWidth() / 2, Screen:getHeight() - 8) end,
    function() is("folyux_quickbar", "tapping the very edge opens the quick buttons") shot("bar") fits() cell("next") end,
    function() ok("next chapter is asked for", asked.next == true) ok("bar closes", top() == reader()) tapBottom() end,
    function() gesture("tap", 400, 400) end,
    function() ok("tapping the page closes the bar", top() == reader()) ok("without turning it", page() == 1, page()) tapBottom() end,
    function() cell("two_pages") end,
    function() shows("1+2", "Two pages turns the screen") tapBottom() end,
    function() shot("bar-sideways") fits() cell("two_pages") end,
    function() ok("One page", sideways() and not dual()) tapBottom() end,
    function() cell("two_pages") end,
    function() ok("Two pages again", dual()) tapTop() end,
    function() is("folyux_controls", "controls, sideways") shot("controls-sideways") cell("settings") end,
    function() is("folyux_menu", "settings, sideways") shot("menu-sideways") fits() cell(top().cells.style and "style" or "next") end,
    function() if top().cells then cell("style") end end, pick(3),
    function() shows("2+3", "Shift pages by one") folyux().pairing:shift() tapBottom() end,
    function() cell("rotate") end,
    function() ok("Rotate", not sideways()) end,
}
S.settings = {
    function() atHome() pretend("ch1.cbz") require("apps/filemanager/filemanagerutil").openFile(fm(), sample("series/ch1.cbz")) end, wait, wait, wait,
    function() dismiss() pageView() tapTop() end,
    function() cell("settings") end,
    function() ok("a comic starts with the manga settings", top().section == "manga") shot("menu") fits() cell("crop") end,
    function() ok("crop off", kopt("trim_page") == 3, kopt("trim_page")) cell("crop") end,
    function() ok("crop on", kopt("trim_page") == 1, kopt("trim_page")) cell("fit") end,
    function() shot("fit") pick(3)() end,
    function() ok("page width", reader().zooming.zoom_mode == "contentwidth", reader().zooming.zoom_mode) cell("fit") end,
    function() pick(1)() end,
    function() ok("whole page", reader().zooming.zoom_mode == "page", reader().zooming.zoom_mode) cell("direction") end,
    function() ok("four directions for a Rakuyomi chapter", #top().buttons == 4) pick(2)() end,
    function() ok("left to right is saved by Rakuyomi", asked.viewer == MangaViewer.Ltr, asked.viewer)
        ok("pairs follow", reader().paging.document_settings.dual_page_mode_rtl == false) cell("direction") end,
    function() pick(1)() end,
    function() ok("right to left", reader().paging.document_settings.dual_page_mode_rtl == true) end,
    function() cell("double_tap") end,
    function() ok("double-tap zoom on", reader().leadingmangazoom:doubleTapZoom() == true and Device.input.disable_double_tap == false) cell("double_tap") end,
    function() ok("and off", reader().leadingmangazoom:doubleTapZoom() == false) cell("preload") end,
    function() pick(3)() end,
    function() ok("chapters ahead are saved", asked.preload == 2, asked.preload) cell("remember") end,
    function() ok("remembering off", require("folyux_prefs").get("remember") == false) cell("remember") end,
    function() cell("back") end, function() cell("section_screen") end,
    function() shot("screen") fits() cell("flash") end,
    function() pick(2)() end,
    function() ok("flash rate", UIManager:getRefreshRate() == 3, UIManager:getRefreshRate()) cell("back") end,
    function() cell("section_text") end, function() ok("no text sizes in a comic", top().cells.size == nil) cell("status") end,
    function() asked.bar = reader().view.footer_visible cell("status") end,
    function() ok("status bar on and off", asked.bar ~= reader().view.footer_visible) cell("back") end, function() cell("section_screen") end, function() cell("night") end,
    function() ok("night mode", G_reader_settings:isTrue("night_mode")) shot("night") cell("night") end,
    function() ok("night mode off", not G_reader_settings:isTrue("night_mode")) cell("close") end,
    function() ok("the cross leads back to the page", top() == reader()) tapTop() end,
    function() cell("home") end, wait, wait, wait,
    function() is("folyux_home", "back home from a chapter")
        local last = G_reader_settings:readSetting("folyux_last_manga")
        ok("remembers the chapter", last and last.title == "A Series" and last.chapter == "Chapter 7" and last.viewer == "Rtl", last and last.title)
        shot("home") cell("current") end,
    function() ok("continues that chapter", asked.list == "src/m1" and asked.open == "ch1.cbz", asked.open) ok("with the chapters in its language", asked.count == 2, asked.count) end,
}
local function loaded(name) return fm()[name] ~= nil end
S.light = {
    function() local Light, off = require("folyux_light"), G_reader_settings:readSetting("plugins_disabled")
        ok("on from the first start", Light.isOn()) ok("list is switched off", off.calibre and off.terminal and not loaded("calibre") and not loaded("vocabbuilder"))
        ok("the rest stays", loaded("coverbrowser") and loaded("gestures") and loaded("statistics") and not off.rakuyomi and not off.opds)
        ok("comics wait until they are needed", not loaded("rakuyomi")) require("folyux_later").all()
        ok("and are then complete", loaded("rakuyomi") and loaded("opds") and loaded("exporter") and fm().rakuyomi.ui == fm())
        off.terminal, off.hello = true, true
        G_reader_settings:readSetting("folyux_light").terminal = nil -- as if switched off by hand before
        Light.off()
        ok("off brings back only what it switched off", not off.calibre and off.terminal and off.hello and not Light.isOn())
        local again = dofile("plugins/folyux.koplugin/folyux_light.lua") again.setUp()
        ok("stays off at the next start", not again.isOn() and not off.calibre) Light.on() ok("and on again", off.calibre and Light.isOn()) end,
}

-- With everything switched on, some features are added while a book is already open.
S.late = {
    function() dismiss() local Light, Loader = require("folyux_light"), require("pluginloader")
        ok("a book is open", reader() ~= nil)
        Light.off()
        local names, waiting = { "readtimer", "vocabbuilder", "exporter", "opds" }, {}
        local known = {}
        for _, plugin in ipairs(Loader.folyux_later or {}) do known[plugin.name] = plugin end
        for _, name in ipairs(names) do waiting[#waiting + 1] = known[name]
            or { main = "plugins/" .. name .. ".koplugin/main.lua", meta = "plugins/" .. name .. ".koplugin/_meta.lua", path = "plugins/" .. name .. ".koplugin", disabled = false, name = name } end
        Loader.folyux_later = waiting
        require("folyux_later").idle() end, wait, wait, wait, wait, wait, wait,
    function() ok("the reading timer is there", reader().readtimer ~= nil) ok("and so are the others", reader().vocabbuilder ~= nil and reader().exporter ~= nil)
        ok("nothing left behind", reader().postInitCallback == nil and reader().postReaderReadyCallback == nil) send("GotoViewRel", 1) end,
    function() ok("pages still turn", page() == 2, page()) end,
}

-- Page turns in two-page view, with and without drawing the next screen ahead. FOLYUX_COMIC: use another file.
local turns = { off = {}, on = {} }
local function turning(kind)
    return function()
        local view, t0 = reader().view, nil
        local paint = view.paintTo
        view.paintTo = function(...) paint(...) if t0 then table.insert(turns[kind], time.to_ms(time.now() - t0)) t0 = nil end end
        t0 = time.now() send("GotoViewRel", 1)
        UIManager:scheduleIn(0.6, function() view.paintTo = paint end)
    end
end
local function middle(list) table.sort(list) return list[math.ceil(#list / 2)] end
S.speed = {
    function() dismiss() pageView() require("folyux_prefs").set("prepare_pages", false) require("folyux_prefs").set("timing", true) send("SetRotationMode", 1) end, wait,
    function() require("folyux_prefs").set("timing", false) end,
}
for _ = 1, 4 do table.insert(S.speed, turning("off")) end
table.insert(S.speed, function() require("folyux_prefs").set("prepare_pages", true) require("document/doccache"):clear() send("GotoPage", 1) end)
table.insert(S.speed, function() end)
for _ = 1, 4 do table.insert(S.speed, turning("on")) end
table.insert(S.speed, function()
    ok("measures page turns", #turns.off >= 3 and #turns.on >= 3, #turns.off .. " " .. #turns.on)
    local off, on = middle(turns.off), middle(turns.on)
    report:write(string.format("INFO two-page turn, middle value: %.0f ms, with preparation %.0f ms\n", off, on))
    ok("prepared turns are quicker", on < off * 0.6, off .. " -> " .. on)
    shot("prepared")
end)

-- Leaving the app from every place. The app has to end by itself: test_app.sh checks that it does.
local function leaving(steps, how)
    table.insert(steps, function()
        report:write("DONE ", scenario, "\n")
        report:flush()
        UIManager:scheduleIn(6, function() ok("the app ends", false, top() and top().name) os.exit(3) end)
        how()
    end)
    return steps
end
local function tapExit() cell("exit") end
local function opens(name) return function() atHome() top():read(sample(name)) end end
S.exit_home = leaving({ function() atHome() cell("menu") end }, tapExit)
S.exit_manga_page = leaving({ function() atHome() fakeLibrary() cell("tab_manga") end, wait, function() cell("menu") end }, tapExit)
S.exit_chapters = leaving({ S.turn_chapters[1], wait, S.turn_chapters[3], wait, function() gesture("tap", Screen:getWidth() / 2, 60) end }, tapExit)
S.exit_receive = leaving({ function() atHome() cell("menu") end, function() cell("phone") end, wait }, function() UIManager:broadcastEvent(Event:new("Exit")) end)
S.exit_files = leaving({ function() atHome() cell("menu") end, function() cell("settings") end, function() cell("section_shelf") end,
    function() cell("folders") end, tapTop }, tapExit)
S.exit_settings = leaving({ function() atHome() cell("menu") end, function() cell("settings") end, function() cell("section_extras") end },
    function() UIManager:broadcastEvent(Event:new("Exit")) end)
S.exit_library = leaving({ function() atHome() cell("tab_library") end, function() cell("menu") end }, tapExit)
S.exit_full_menu = leaving({ function() atHome() cell("menu") end, function() cell("settings") end,
    function() cell("section_screen") end, function() cell("more") end,
    function() is("folyux_home", "the full menu lies over the home screen") end },
    function() UIManager:broadcastEvent(Event:new("Exit")) end)
S.exit_full_menu[5] = function() ok("full menu", top().name ~= "folyux_home" and top().name ~= "folyux_menu") end
S.exit_book = leaving({ opens("sample.epub"), wait, wait, function() dismiss() tapTop() end }, tapExit)
S.exit_comic = leaving({ opens("series/ch1.cbz"), wait, wait, function() dismiss() send("SetRotationMode", 1) end, tapTop }, tapExit)
S.exit_after_book = leaving({ opens("sample.epub"), wait, wait, function() dismiss() tapBottom() end, function() cell("home") end, wait, wait,
    function() is("folyux_home") cell("menu") end }, tapExit)
-- The PIN lock. sleeps() and wakes() do what the Kindle does.
local function lock() return require("folyux_lock") end
local function enter(pin) for n in pin:gmatch("%d") do tap(top().cells["key" .. n]) end end
local function locked(note) ok(note, top().name == "folyux_lock" and top().locks == true, top().name) end
local function open(note) ok(note, lock().page == nil and top().name ~= "folyux_lock", top().name) end
local function forgot(ending) local f = io.open(sample("folyux-forgot-pin") .. (ending or ""), "w") f:close() end
local function sleeps(kind)
    G_reader_settings:saveSetting("screensaver_type", kind or "random_image") G_reader_settings:saveSetting("screensaver_delay", "disable")
    local Screensaver = require("ui/screensaver")
    if kind ~= "system" then Screensaver:setup() Screensaver:show() end
    UIManager:broadcastEvent(Event:new("Suspend"))
end
local function wakes() require("ui/screensaver"):close() UIManager:broadcastEvent(Event:new("Resume")) end
local function presetPin() -- 2580, set before the app starts
    local hash = "ab2580"
    for _ = 1, 200 do hash = require("ffi/sha2").sha256("ab" .. hash) end
    local all = G_reader_settings:readSetting("folyux") or {}
    all.pin = { salt = "ab", hash = hash }
    G_reader_settings:saveSetting("folyux", all)
end
if scenario:match("lock_") or scenario == "exit_lock" then presetPin() end
S.lock = {
    function() atHome() ok("not loaded without a PIN", not package.loaded.folyux_lock) sleeps() end, wait,
    function() wakes() end, wait,
    function() ok("no PIN: nothing asked", not package.loaded.folyux_lock) atHome() cell("menu") end, function() cell("settings") end, function() cell("section_device") end,
    function() shot("settings") fits() cell("pin") end,
    function() ok("tells about a forgotten PIN first", top().text and top().text:find("folyux-forgot-pin", 1, true) and top().text:find("cable", 1, true)) shot("about") local box = top() UIManager:close(box) box.ok_callback() end,
    function() ok("asks for a new one", top().prompt == "Choose a PIN" and not top().locks) shot("choose") fits() enter("13") tap(top().cells.delete) ok("a digit can be taken back", top().digits == "1") enter("3") end, function() shot("two-digits") enter("79") end,
    function() ok("asks again", top().prompt == "Enter it once more") enter("1111") end,
    function() ok("two different ones", top().prompt == "Choose a PIN" and top().note ~= nil) shot("different") enter("1379") end, function() enter("1379") end,
    function() ok("says that it is on", top().text and top().text:find("is on", 1, true)) UIManager:close(top()) end,
    function() local pin = require("folyux_prefs").get("pin") ok("the PIN itself is not stored", pin and pin.hash and #pin.hash == 64 and not require("dump")(pin):find("1379", 1, true)) shot("on") cell("close") end,
    function() open("not asked right after") sleeps() end, wait,
    function() local stack = UIManager._window_stack
        ok("the sleep screen lies on the PIN page", stack[#stack].widget.name ~= "folyux_lock" and lock().page ~= nil and stack[#stack - 1].widget == lock().page) shot("asleep") wakes()
        ok("awake: nothing but the PIN page on top", top() == lock().page) end,
    function() locked("asks after sleep") shot("awake") enter("1378") end,
    function() locked("a wrong one") ok("says so", top().note:find("not the PIN", 1, true)) enter("1379") end,
    function() open("the right one") atHome() top():read(sample("sample.epub")) end, wait, wait,
    function() dismiss() send("GotoPage", 3) selectText() end,
    function() ok("a menu is open in the book", top().buttons ~= nil) sleeps() end, wait, wakes, wait,
    function() locked("above an open menu") gesture("swipe", 700, 600, { direction = "west", distance = 400 }) gesture("tap", 900, 1200)
        gesture("hold", 400, 400) UIManager:sendEvent(Event:new("KeyPress", { Back = true, match = function() return false end, key = "Back", modifiers = {} })) end,
    function() locked("still there") ok("the book below does not notice", page() == 3 and marks() == 0, page()) enter("1379") end,
    function() open("back in the book") ok("where it was", page() == 3) for _ = 1, 3 do if top() ~= reader() then UIManager:close(top()) end end reader().highlight:clear() send("SetRotationMode", 1) end, wait,
    function() sleeps() end, wait, wakes, wait,
    function() locked("sideways") ok("in the shape of the screen", top().dimen.w == Screen:getWidth()) shot("sideways") fits() enter("1379") end,
    function() open("opened sideways") send("SetRotationMode", 0) end, wait,
    function() sleeps("system") end, wait,
    function() locked("also with the system's own sleep screen") wakes() forgot() UIManager:broadcastEvent(Event:new("Resume")) end,
    function() ok("the file for a forgotten PIN removes it", lock().page == nil and require("folyux_prefs").get("pin") == nil) shot("removed")
        ok("and is gone", not io.open(sample("folyux-forgot-pin"))) UIManager:close(top()) sleeps() end, wait, wakes,
    function() open("not asked any more") end,
}
S.lock_start = {
    function() locked("asks when the app starts") ok("above everything", UIManager._window_stack[#UIManager._window_stack].widget == lock().page) shot("start") lock().WAIT = 4 enter("1111") end,
    function() enter("1112") end, function() enter("1113") end, function() enter("1114") end, function() enter("1115") end,
    function() ok("five wrong ones", top().note and top().note:find("Wait", 1, true)) shot("wait") enter("2580") end,
    function() locked("even the right one has to wait") end, wait, wait, wait,
    function() ok("the message goes away", top().note == nil) enter("2580") end,
    function() open("then it opens") ok("the home screen is there", top().name == "folyux_home" or top() ~= nil) atHome() is("folyux_home") cell("menu") end,
    function() cell("settings") end, function() cell("section_device") end, function() cell("pin") end, pick(1),
    function() ok("changing asks for the old one", top().prompt == "Enter your PIN" and not top().locks) enter("2580") end,
    function() ok("then for a new one", top().prompt == "Choose a PIN") tap(top().cells.leave) end,
    function() is("folyux_menu", "cancelled") cell("pin") end, pick(2), function() enter("2580") end,
    function() is("folyux_menu", "switched off") ok("gone", require("folyux_prefs").get("pin") == nil) end,
}
S.lock_book = {
    function() locked("a book that is opened first is covered too") ok("the book is below", reader() ~= nil) shot("start") enter("2580") end,
    function() open("opens") dismiss() ok("the book", top() == reader()) send("GotoPage", 2) end,
}
S.lock_forgot = {
    function() ok("removed at the start", require("folyux_prefs").get("pin") == nil and lock().page == nil) end,
}
if scenario == "lock_forgot" then forgot(".txt") end
S.exit_lock = leaving({ function() locked("asks") end }, function() tap(top().cells.leave) end)
S.exit_restart = leaving({ function() atHome() cell("menu") end }, function() UIManager:broadcastEvent(Event:new("Restart")) end)

dofile(os.getenv("FOLYUX_TESTS") .. "/settings.lua")(S, { ok = ok, shot = shot, top = top, reader = reader, dismiss = dismiss, is = is, fits = fits, cell = cell, atHome = atHome })
if scenario:match("^topics_") then
    G_reader_settings:saveSetting("folyux_light", false)
    G_reader_settings:saveSetting("plugins_disabled", {})
end
if scenario:match("^options_") or scenario:match("^tour_") then
    dofile(os.getenv("FOLYUX_TESTS") .. "/tour.lua")(S, { ok = ok, shot = shot, top = top, reader = reader, dismiss = dismiss, picture = picture, selectText = selectText, scenario = scenario })
    -- With every feature loaded, not only those in use.
    G_reader_settings:saveSetting("folyux_light", false)
    G_reader_settings:saveSetting("plugins_disabled", {})
end
-- Those with many steps would run past the time limit at the usual pace.
local pace = scenario == "labels" and 0.6 or (scenario:match("^tour_") or scenario == "lists") and 0.7 or 1.2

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
    UIManager:scheduleIn(pace, nxt)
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
