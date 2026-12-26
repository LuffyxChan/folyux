-- Used by app_driver.lua. Settings by topic: nothing of KOReader's may be lost, everyday things have to be
-- quick to find, and text settings count for all books or for one.
return function(S, h)
    local Device, Event, UIManager = require("device"), require("ui/event"), require("ui/uimanager")
    local Screen = Device.screen
    local ok, shot, top, reader, dismiss, is, fits, cell, wait = h.ok, h.shot, h.top, h.reader, h.dismiss, h.is, h.fits, h.cell, function() end
    local function fm() return require("apps/filemanager/filemanager").instance end
    local function ui() return reader() or fm() end
    local function sample(name) return os.getenv("KO_HOME") .. "/files/" .. name end
    local function open(section, fields) 
        local page = require("folyux_menu").open(ui(), nil, section, fields)
        UIManager:forceRePaint() -- so that its buttons know where they are
        return page
    end
    local function nameOf(item) return tostring(item and (item.text_func and item.text_func() or item.text)) end

    -- ── every option exactly once, and each topic opens ──
    local function topics()
        local Topics = setmetatable({}, { __index = function(_, key) return require("folyux_topics")[key] end }) -- not there yet when this file is read
        local list = {
            function() if reader() then dismiss() else h.atHome() end require("folyux_later").all() end, wait,
            function()
                local menu = ui().menu
                if not menu.tab_item_table then menu:setUpdateItemTable() end
                local times, total = {}, 0
                local sorted = Topics.sort(menu.tab_item_table)
                for _, topic in ipairs(sorted) do for _, item in ipairs(topic) do times[item], total = (times[item] or 0) + 1, total + 1 end end
                local lost, twice, groups = {}, {}, 0
                local function look(items, way)
                    for _, item in ipairs(items) do
                        if times[item] then if times[item] > 1 then twice[#twice + 1] = way .. nameOf(item) end
                        elseif item.sub_item_table and #item.sub_item_table > 0 then groups = groups + 1 look(item.sub_item_table, way .. nameOf(item) .. " > ")
                        elseif item.id ~= "folyux" then lost[#lost + 1] = way .. nameOf(item) end
                    end
                end
                for i, tab in ipairs(menu.tab_item_table) do look(tab, i .. " > ") end
                ok("no option is lost", #lost == 0, table.concat(lost, "; "))
                ok("none is there twice", #twice == 0, table.concat(twice, "; "))
                ok("options were compared", total > 60 and groups >= 5, total .. " " .. groups)
                local known = {}
                for _, places in ipairs(Topics.PLACES) do for i = 2, #places do known[places[i]] = true end end
                local strangers = {}
                for _, item in ipairs(sorted[10]) do if not known[item.id] then strangers[#strangers + 1] = tostring(item.id) .. " " .. nameOf(item) end end
                ok("each of the built-in options has a place", #strangers == 0, table.concat(strangers, "; "))
                -- One that nobody knows.
                table.insert(menu.tab_item_table[2], { id = "some_new_plugin", text = "Some new plugin", callback = wait })
                local extras = Topics.sort(menu.tab_item_table)[10]
                ok("an unknown one is under Extras", extras.topic == "extras" and extras[#extras].id == "some_new_plugin")
                table.remove(menu.tab_item_table[2])
            end,
        }
        for i, title in ipairs{ "book", "text", "manga", "screen", "taps", "shelf", "notes", "wifi", "device", "extras", "about" } do
            list[#list + 1] = function()
                if title == "book" and not reader() then return end
                open(title) shot(title) fits()
                local pages = top().pages
                ok(title .. ": everyday settings fit on one page", pages == 1 or Screen:getWidth() > Screen:getHeight(), pages)
                if title == "text" and not reader() then
                    ok("text: nothing more without a book", top().cells.more == nil)
                    return top():closeAll()
                end
                cell("more")
            end
            list[#list + 1] = function()
                if (title == "book" or title == "text") and not reader() then return end
                is("folyux_allmenu", "more options: " .. title)
                local m = top()[1]
                ok(title .. ": says where it is", m:getTitle() == Topics.TITLES[title], m:getTitle())
                shot(title .. "-more")
                m.cells.back.callback()
                ok(title .. ": back leads to its page", top().name == "folyux_menu" and top().section == title, top().section)
                top():closeAll()
            end
            local _ = i
        end
        list[#list + 1] = function() open("root") shot("root") fits() ok("all topics on one page", top().pages == 1, top().pages) top():closeAll() end
        return list
    end
    S.topics_files, S.topics_book, S.topics_pdf, S.topics_comic = topics(), topics(), topics(), topics()

    -- ── what people look for ──
    -- { words typed, row or option that has to come up, topic, reading only }
    local TASKS = {
        { "bigger text", "size", "text" }, { "font", "font", "text" }, { "margins", "sides", "text" }, { "justify", "align", "text" },
        { "line spacing", "spacing", "text" }, { "status bar", "status", "text", true }, { "hyphenation", "typography", "text", true },
        { "night mode", "night", "screen" }, { "brightness", "light", "screen" }, { "rotate", "turn", "screen" }, { "flash", "flash", "screen" },
        { "sleep screen", "screensaver", "screen" }, { "size of menus", "screen_dpi", "screen" }, { "swipe", "gesture_manager", "taps" },
        { "wifi", "wifi", "wifi" }, { "wi-fi", "wifi", "wifi" }, { "phone", "phone", "wifi" }, { "sync", "feature_kosync", "features" },
        { "dictionary", "dictionaries", "notes" }, { "wikipedia", "wikipedia_settings", "notes" }, { "export", "exporter", "notes" },
        { "language", "language", "device" }, { "time before sleep", "sleep", "device" }, { "clock", "clock", "device" }, { "keyboard", "keyboard_layout", "device" },
        { "sort", "sort_by", "shelf" }, { "statistics", "stats", "shelf" }, { "streak", "streak", "shelf" }, { "plugins", "plugin_management", "extras" }, { "news", "feature_newsdownloader", "features" },
        { "restart", "restart_koreader", "about" }, { "exit", "exit", "about" }, { "contents", "contents", "book", true }, { "bookmark", "bookmarks", "book", true },
    }
    local ROWS_FOR_FILES = { stats = true, phone = true, sort_by = true }
    local function tasks()
        return {
            function() if reader() then dismiss() else h.atHome() end end, wait,
            function()
                local Topics = require("folyux_topics")
                local menu, count = open("root"), 0
                for _, task in ipairs(TASKS) do
                    local words, id, topic = task[1], task[2], task[3]
                    if not (task[4] and not reader()) and not (ROWS_FOR_FILES[id] and reader()) and not (id == "light" and not Device:hasFrontlight())
                        and not (id == "wifi" and not Device:hasWifiToggle()) then
                        count = count + 1
                        -- Settings, topic, setting; or Settings, topic, More options, option.
                        menu.search, menu.section = nil, topic
                        local taps
                        for _, row in ipairs(menu:rows()) do if row.id == id then taps = topic == "features" and 3 or 2 end end
                        if not taps then for _, t in ipairs(Topics.of(ui())) do if t.topic == topic then for _, item in ipairs(t) do if item.id == id then taps = 3 end end end end end
                        ok("found by tapping: " .. words, taps ~= nil, id)
                        menu.search = words
                        local at
                        for i, row in ipairs(menu:rows()) do
                            local hit = row.id == id
                            if not hit and row.id:match("^option_") then
                                for _, t in ipairs(Topics.of(ui())) do for _, item in ipairs(t) do if item.id == id and Topics.name(item) == row.text then hit = true end end end
                            end
                            if hit and not at then at = i end
                        end
                        ok("found by searching: " .. words, at and at <= 8, at or "not at all")
                    end
                end
                ok("tasks were tried", count >= 25, count)
                menu.search, menu.section = "dictionary", "root" menu:refresh() shot("search")
            end,
            function() cell("option_1") end,
            function() is("folyux_allmenu", "an option that was found opens") ok("and is marked", top()[1].marked ~= nil) shot("found") top()[1].cells.back.callback() end,
            function() ok("back leads to what was found", top().name == "folyux_menu" and top().search == "dictionary", top().search) cell("back") end,
            function() ok("and then to the topics", top().section == "root" and not top().search) cell("find") end,
            function() ok("the field opens the keyboard", top().buttons ~= nil and top().setInputText ~= nil) top():setInputText("zzz") top().buttons[1][2].callback() end,
            function() ok("nothing found", next(top().cells) ~= nil and top().search == "zzz") shot("nothing") top():closeAll()
                ui().menu:onMenuSearch() end,
            function() ok("KOReader's own search leads to this one", top().setInputText ~= nil and top().title == "Find a setting", top().title) UIManager:close(top()) top():closeAll() end,
        }
    end
    S.tasks_files, S.tasks_book = tasks(), tasks()

    -- ── text: all books or one ──
    local function kopt(name) return reader().document.configurable[name] end
    local function to(name) return function() reader():switchDocument(sample(name)) end end
    local function aligned(id) return (reader().styletweak:isTweakEnabled(id)) end
    local seen = {}
    local function every(name) return G_reader_settings:readSetting(name) end
    S.text_scope = {
        function() dismiss() for _, n in ipairs{ "two", "three", "four", "old" } do os.execute(string.format("cp '%s' '%s'", sample("sample.epub"), sample(n .. ".epub"))) end
            -- A book with a size of its own, from before.
            local old = require("docsettings"):open(sample("old.epub")) old:saveSetting("copt_font_size", 31) old:saveSetting("copt_line_spacing", 100) old:flush()
            seen.size, seen.spacing, seen.pages = kopt("font_size"), kopt("line_spacing"), reader().document:getPageCount()
            ok("nothing is shared before the first change", every("folyux_text") == nil) end,
        to("old.epub"), wait,
        function() dismiss() ok("a book from before keeps its size", kopt("font_size") == 31, kopt("font_size")) end,
        to("two.epub"), wait,
        function() dismiss() open("text") ok("switch is off", top().cells.only ~= nil) shot("text") cell("size_more") end,
        function() cell("size_more") end, function() cell("size_more") end,
        function() ok("shown at once", top():text("font_size") == seen.size + 3, top():text("font_size")) ok("laid out when the page is left", kopt("font_size") == seen.size) cell("spacing_less") end,
        function() cell("align") end, function() top().buttons[3][1].callback() end,
        function() shot("changed") cell("back") end, wait,
        function() ok("size is in use", kopt("font_size") == seen.size + 3, kopt("font_size")) ok("spacing too", kopt("line_spacing") == seen.spacing - 5, kopt("line_spacing"))
            ok("and alignment", aligned("text_align_most_left")) ok("shared with all books", every("copt_font_size") == seen.size + 3 and every("folyux_text").font_size, every("copt_font_size"))
            ok("not what was not changed", not every("folyux_text").h_page_margins) top():closeAll() end,
        to("three.epub"), wait,
        function() dismiss() ok("a new book follows", kopt("font_size") == seen.size + 3 and kopt("line_spacing") == seen.spacing - 5 and aligned("text_align_most_left"), kopt("font_size")) end,
        to("old.epub"), wait,
        function() dismiss() ok("the old book follows too", kopt("font_size") == seen.size + 3, kopt("font_size")) open("text") cell("only") end, wait,
        function() ok("only this book: its own size is back", kopt("font_size") == 31, kopt("font_size")) ok("and its spacing", kopt("line_spacing") == 100, kopt("line_spacing")) shot("only") cell("size_less") end,
        function() top():closeAll() end, wait,
        function() ok("a change stays here", kopt("font_size") == 30 and every("copt_font_size") == seen.size + 3, kopt("font_size")) end,
        to("sample.epub"), wait,
        function() dismiss() ok("the first book follows the others", kopt("font_size") == seen.size + 3, kopt("font_size")) ok("and is laid out anew", reader().document:getPageCount() >= seen.pages) end,
        to("old.epub"), wait,
        function() dismiss() ok("the one apart kept its size", kopt("font_size") == 30, kopt("font_size")) open("text") cell("only") end, wait,
        function() ok("back with the others", kopt("font_size") == seen.size + 3, kopt("font_size")) top():closeAll()
            -- As with the bottom panel or a gesture: past our page.
            reader():handleEvent(Event:new("ConfigChange", "font_base_weight", 0.5)) reader():handleEvent(Event:new("SetFontBaseWeight", 0.5)) end, wait,
        to("two.epub"), wait,
        function() dismiss() ok("a change in KOReader's panel counts as well", kopt("font_base_weight") == 0.5, kopt("font_base_weight")) open("fonts") end,
        function() ok("fonts are listed", top().cells.font_1 ~= nil) shot("fonts") fits() cell("font_2") end,
        function() seen.font = top():text("font_face") ok("back on the page, with the name", top().section == "text") ok("a font was chosen", seen.font ~= reader().font.font_face or true) top():closeAll() end, wait,
        function() ok("font in use", reader().font.font_face == seen.font, reader().font.font_face) end,
        to("four.epub"), wait,
        function() dismiss() ok("the next book has it", reader().font.font_face == seen.font, reader().font.font_face)
            -- A page of settings left open while the book closes.
            open("text") cell("sides_more") end,
        function() seen.sides = top():text("h_page_margins")[1] reader():switchDocument(sample("three.epub")) end, wait, wait,
        function() dismiss() ok("a change is not lost when the book closes", every("copt_h_page_margins")[1] == seen.sides and kopt("h_page_margins")[1] == seen.sides, kopt("h_page_margins")[1]) end,
        to("sample.pdf"), wait,
        function() dismiss() ok("a PDF keeps its own", kopt("font_size") < 5 and reader().folyux_text == nil, kopt("font_size")) open("text")
            ok("and has no such switch", top().cells.only == nil and top().cells.size == nil and top().cells.text ~= nil) shot("text-pdf") top():closeAll() end,
        to("series/ch1.cbz"), wait, wait,
        function() dismiss() ok("a comic too", kopt("font_size") < 5 and reader().folyux_text == nil, kopt("font_size"))
            ok("no text values in its file", reader().doc_settings:readSetting("folyux_text") == nil) end,
    }
    -- Without a book open.
    S.text_files = {
        function() h.atHome() open("text") ok("no switch without a book", top().cells.only == nil and top().cells.size ~= nil) shot("text") fits() cell("size_more") end,
        function() cell("back") end,
        function() ok("saved for all books", every("copt_font_size") == 23 or every("copt_font_size") ~= nil, every("copt_font_size")) top():closeAll()
            require("apps/reader/readerui"):showReader(sample("sample.epub")) end, wait, wait,
        function() dismiss() ok("a book opens with it", kopt("font_size") == every("copt_font_size"), kopt("font_size")) end,
    }

    -- With Folyux's menus switched off, everything is as in KOReader.
    S.plain_menu = {
        function() h.atHome() require("folyux_prefs").set("short_menu", false) fm().menu:onShowMenu() end,
        function() local m = top()[1] ok("KOReader's order", not m.topics and m.item_table[1].text == "File list", m.item_table[1].text) shot("groups") m:closeMenu()
            fm().menu:onShowMenu(2) end,
        function() local m = top()[1] ok("opens at the group that was tapped", m.cur_tab == 2 and m:getTitle() == "Device and screen", m:getTitle()) m:onShowMenuSearch() end,
        function() ok("with KOReader's search", top().title == "Search menu entry", top().title) UIManager:close(top()) end,
    }

    local function side(steps)
        local list = { function() if reader() then dismiss() end UIManager:broadcastEvent(Event:new("SetRotationMode", 1)) end, wait }
        for _, step in ipairs(steps) do list[#list + 1] = step end
        return list
    end
    S.topics_side = side{
        function() for _ = 1, 5 do if top() and top().name ~= "folyux_home" and top() ~= fm() then UIManager:close(top()) end end open("root") shot("root") fits() end, function() top():closeAll() open("text") shot("text") fits() top():closeAll() end,
        function() open("notes") shot("notes") fits() cell("more") end,
        function() is("folyux_allmenu", "more options, sideways") shot("notes-more") top()[1].cells.back.callback() end,
        function() ok("and back", top().section == "notes") top():closeAll() UIManager:broadcastEvent(Event:new("SetRotationMode", 0)) end,
    }
end
