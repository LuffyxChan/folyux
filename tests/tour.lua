-- Used by app_driver.lua. Two things that compare one version of Folyux with another:
-- options_*: writes down every entry of KOReader's full menu and of the reader's bottom panels.
-- tour_*: opens each screen that is not Folyux's own, checks that it is drawn whole, and takes a picture.
return function(S, h)
    local Device, Event, UIManager = require("device"), require("ui/event"), require("ui/uimanager")
    local util = require("util")
    local Screen = Device.screen
    local ok, shot, top, reader, wait = h.ok, h.shot, h.top, h.reader, function() end
    local function fm() return require("apps/filemanager/filemanager").instance end
    local function ui() return reader() or fm() end
    local function files(name) return os.getenv("KO_HOME") .. "/files/" .. name end
    local out = os.getenv("FOLYUX_OUT")

    -- ── every option ──
    local function word(item) -- without what changes from one minute to the next
        local good, text = pcall(function() return item.text_func and item.text_func() or item.text end)
        text = tostring(good and text or "?"):gsub("%d+", "#"):gsub("%s+", " ")
        return text
    end
    local function flags(item)
        local t = {}
        for _, k in ipairs{ "callback", "hold_callback", "checked_func", "radio", "help_text", "separator", "keep_menu_open", "tap_input", "hold_input" } do
            if item[k] or item[k .. "_func"] then t[#t + 1] = k end
        end
        return #t > 0 and "  {" .. table.concat(t, ",") .. "}" or ""
    end
    local function options(what)
        return {
            function() if reader() then h.dismiss() end require("folyux_later").all() end, wait,
            function()
                local menu = ui().menu
                if not menu.tab_item_table then menu:setUpdateItemTable() end
                local f, n = io.open(out .. "/options-" .. what .. ".list", "w"), 0
                local seen = {} -- the long list of actions is the same for each gesture and key: once is enough
                local function walk(items, path, depth)
                    if path:match("Gesture manager > .+ > ") or path:match("Keyboard shortcuts > .+ > ") then
                        local kind = path:match("Gesture manager") or "keys"
                        local one = path:match("Gesture manager > [^>]+ > [^>]+") or path:match("Keyboard shortcuts > [^>]+ > [^>]+")
                        if one then
                            if seen[kind] and seen[kind] ~= one then return end
                            seen[kind] = one
                        end
                    end
                    if depth > 9 then return end
                    for _, item in ipairs(items) do
                        if type(item) == "table" then
                            local here = path .. " > " .. word(item)
                            n = n + 1
                            f:write(here, flags(item), "\n")
                            local good, sub = pcall(function() return item.sub_item_table_func and item.sub_item_table_func() or item.sub_item_table end)
                            if good and type(sub) == "table" then walk(sub, here, depth + 1) end
                        end
                    end
                end
                for i, tab in ipairs(menu.tab_item_table) do f:write("TAB ", i, " ", tab.icon or "?", "\n") walk(tab, tostring(i), 1) end
                local config = reader() and reader().config
                for i, panel in ipairs(config and config.options or {}) do
                    f:write("PANEL ", i, " ", panel.icon, "\n")
                    for _, o in ipairs(panel.options) do
                        n = n + 1
                        f:write(panel.icon, " > ", o.name or "?", " ", tostring(o.name_text), " ", #(o.values or {}), " ", table.concat(o.toggle or {}, "|"), " ", o.event or "", "\n")
                    end
                end
                f:close()
                ok("options written down", n > 100, n)
            end,
        }
    end
    S.options_files, S.options_book, S.options_pdf, S.options_comic = options("files"), options("book"), options("pdf"), options("comic")

    -- ── a tour of the screens ──
    local side = h.scenario:match("_side$") ~= nil
    local function whole(name)
        local first, w = h.picture(), Screen:getWidth()
        UIManager:setDirty("all", "ui") UIManager:forceRePaint()
        ok(name .. " is drawn completely", h.picture() == first, w)
    end
    local base
    local function clear()
        for _ = 1, 12 do
            local w = top()
            if not w or w == base or w == reader() or w == fm() then return end
            UIManager:close(w)
        end
    end
    -- steps: { name, open } each. keep: the screen stays open for the next one.
    local function tour(steps, before)
        local list = { function() if reader() then h.dismiss() end if side then ui():handleEvent(Event:new("SetRotationMode", 3)) end end, wait }
        for _, f in ipairs(before or {}) do list[#list + 1] = f end
        for _, step in ipairs(steps) do
            list[#list + 1] = function()
                if not step.keep then clear() end
                step.was = top()
                step[2]()
            end
            if step.slow then list[#list + 1] = wait end
            list[#list + 1] = function()
                ok(step[1] .. " opens", step.same or top() ~= step.was, top() and (top().name or top().title))
                shot(step[1]) if h.picture then whole(step[1]) end
            end
        end
        list[#list + 1] = clear
        return list
    end
    local function W(name) return require("ui/widget/" .. name) end
    local function show(w) UIManager:show(w) return w end
    local function rows(n, more)
        local t = {}
        for i = 1, n do t[i] = { text = "Entry number " .. i .. (i % 4 == 0 and " with a much longer text that does not fit on one line of the page, whatever its size" or ""), mandatory = tostring(i * 7), callback = function() end } end
        for k, v in pairs(more or {}) do t[k] = v end
        return t
    end
    local long = "The text of this message is a little longer, so that it needs more than a single line.\n\nIt has a second paragraph."
    local function go(event, ...) ui():handleEvent(Event:new(event, ...)) end

    local dialogs = {
        { "message", function() show(W("infomessage"):new{ text = long }) end },
        { "question", function() show(W("confirmbox"):new{ text = "Do you want to do this?\n\nIt can't be undone.", ok_text = "Delete" }) end },
        { "question-more", function() show(W("confirmbox"):new{ text = long, other_buttons = { { { text = "Third" }, { text = "Fourth choice" } } } }) end },
        { "two-choices", function() show(W("multiconfirmbox"):new{ text = long, choice1_text = "First", choice2_text = "Second" }) end },
        { "buttons", function() show(W("buttondialog"):new{ title = "A title", title_align = "center", buttons = { { { text = "One" }, { text = "Two", enabled = false } }, { { text = "Three", checked_func = function() return true end } }, {}, { { text = "Left", align = "left" } } } }) end },
        { "note", function() show(W("notification"):new{ text = "Something was switched on", timeout = 20 }) end },
        { "number", function() show(W("spinwidget"):new{ title_text = "Line spacing", info_text = "Some words about it.", value = 12, value_min = 1, value_max = 30, value_step = 1, value_hold_step = 5, unit = "pt", default_value = 10, extra_text = "More", ok_text = "Set" }) end },
        { "two-numbers", function() show(W("doublespinwidget"):new{ title_text = "Margins", info_text = "Left and right.", left_text = "Left", left_value = 3, left_min = 0, left_max = 20, right_text = "Right", right_value = 5, right_min = 0, right_max = 20, left_default = 1, right_default = 1 }) end },
        { "date", function() show(W("datetimewidget"):new{ year = 2026, month = 12, day = 26, title_text = "Date", ok_text = "Set" }) end },
        { "one-of", function() show(W("radiobuttonwidget"):new{ title_text = "One of these", info_text = "About it.", radio_buttons = { { { text = "First", checked = true, provider = 1 } }, { { text = "Second", provider = 2 } }, { { text = "Third", provider = 3 } } }, callback = function() end }) end },
        { "text-page", function() show(W("textviewer"):new{ title = "A page of text", text = (long .. "\n\n"):rep(8) }) end },
        { "facts", function() local kv = {} for i = 1, 24 do kv[i] = i % 9 == 0 and "----" or { "Fact " .. i, i % 5 == 0 and long or "value " .. i, callback = i % 2 == 0 and function() end or nil } end
            show(W("keyvaluepage"):new{ title = "Some facts", kv_pairs = kv, title_bar_left_icon = "appbar.menu" }) end },
        { "sort", function() show(W("sortwidget"):new{ title = "Put in order", item_table = rows(18), callback = function() end }) end },
        { "folder", function() show(W("pathchooser"):new{ path = os.getenv("KO_HOME") .. "/files", onConfirm = function() end }) end },
        { "progress", function() local p = W("progressbardialog"):new{ title = "Downloading", subtitle = "chapter 3", progress_max = 10 } p:show() p:reportProgress(4) end },
        { "qr", function() show(W("qrmessage"):new{ text = "http://example.org", width = Screen:getWidth(), height = Screen:getHeight() }) end },
        { "book-map-picture", function() show(W("imageviewer"):new{ image = require("ui/renderimage"):renderImageFile(files("cover.png")), title_text = "A picture", fullscreen = false, with_title_bar = true }) end },
    }
    G_reader_settings:makeTrue("virtual_keyboard_enabled") -- although this computer has a keyboard
    local typing = {
        { "entry", function() local d = show(W("inputdialog"):new{ title = "Rename", description = "A few words about what to type here.", input = "some text", input_hint = "hint", buttons = { { { text = "Cancel", id = "close" }, { text = "Rename", is_enter_default = true } } } }) d:onShowKeyboard() end },
        { "entry-two", function() local d = show(W("multiinputdialog"):new{ title = "Account", fields = { { description = "Name", text = "me" }, { description = "Password", text = "secret", text_type = "password" } }, buttons = { { { text = "Cancel", id = "close" }, { text = "OK" } } } }) d:onShowKeyboard() end },
        { "editor", function() local d = show(W("inputdialog"):new{ title = "notes.txt", input = (long .. "\n"):rep(4), fullscreen = true, condensed = true, allow_newline = true, cursor_at_end = false, add_nav_bar = true, save_callback = function() end }) d:onShowKeyboard() end },
        { "number-entry", function() local d = show(W("inputdialog"):new{ title = "Go to page", input_type = "number", input = "12", buttons = { { { text = "Cancel", id = "close" }, { text = "Go" } } } }) d:onShowKeyboard() end },
        { "layouts", function() local d = show(W("inputdialog"):new{ title = "Keyboard", input = "", buttons = { { { text = "Cancel", id = "close" } } } }) d:onShowKeyboard()
            local K = require("ui/widget/keyboardlayoutdialog") show(K:new{ parent = d._input_widget, keyboard_state = { force_current_layout = false, keyboard = d._input_widget.keyboard, layer = 1 } }) end },
    }
    local lists = {
        { "list", function() show(W("menu"):new{ title = "A list of things", item_table = rows(40), covers_fullscreen = true, is_borderless = true, is_popout = false, title_bar_left_icon = "appbar.menu" }) end },
        { "list-short", function() show(W("menu"):new{ title = "A short list", subtitle = "with a second line", item_table = rows(3, { current = 2 }), covers_fullscreen = true, is_borderless = true, is_popout = false, onReturn = function() end }) top().paths = { 1 } top():updateItems() end },
        { "list-popup", function() show(W("menu"):new{ title = "In a window", item_table = rows(12), width = Screen:getWidth() * 0.8, height = Screen:getHeight() * 0.7 }) end },
        { "list-empty", function() show(W("menu"):new{ title = "Nothing here", item_table = {}, covers_fullscreen = true, is_borderless = true, is_popout = false }) end },
        { "files", function() base = fm() fm().file_chooser:changeToPath(os.getenv("KO_HOME") .. "/files") end, same = true },
        { "file", function() for _, item in ipairs(fm().file_chooser.item_table) do if item.text:match("sample.epub") then return fm().file_chooser:showFileDialog(item) end end end },
        { "plus", function() fm():onShowPlusMenu() end },
        { "folder-menu", function() fm():onShowFolderMenu() end },
        { "find-files", function() fm().filesearcher:onShowFileSearch() end },
        { "history", function() fm().history:onShowHist() end },
        { "collections", function() fm().collections:onShowCollList() end },
        { "favorites", function() fm().collections:onShowColl() end },
        { "book-info", function() fm().bookinfo:show(files("sample.epub")) end },
        { "shortcuts", function() fm().folder_shortcuts:onShowFolderShortcutsDialog() end },
        { "light", function() Device:showLightDialog() end },
    }
    local full = {}
    for i = 2, 11 do full[#full + 1] = { "all-" .. i, function() fm().menu:onShowMenu() fm().menu.menu_container[1]:switchMenuTab(i) end } end
    full[#full + 1] = { "all-sub", function() fm().menu:onShowMenu() local m = fm().menu.menu_container[1] m:switchMenuTab(4)
        for _, item in ipairs(m.item_table) do if (item.sub_item_table or item.sub_item_table_func) and #(item.sub_item_table or item.sub_item_table_func()) > 6 then m:onMenuSelect(item) return end end end }
    full[#full + 1] = { "all-search", function() fm().menu:onMenuSearch() end }
    local function plugin(name, method, ...) local args = { ... } return function() fm()[name][method](fm()[name], unpack(args)) end end
    local plugins = {
        { "calendar", plugin("statistics", "onShowCalendarView") },
        { "calendar-day", plugin("statistics", "onShowCalendarDayView") },
        { "times", plugin("statistics", "onShowTimeRange") },
        { "progress-week", plugin("statistics", "onShowReaderProgress") },
        { "words", function() go("ShowVocabBuilder") end },
        { "catalogues", function() go("ShowOPDSCatalog") end },
        { "cloud", function() go("ShowCloudStorage") end },
        { "gestures", function() fm().gestures:onShowGestureOverview() end },
        { "terminal", function() go("TerminalStart") end, same = true, slow = true },
        { "battery", function() go("ShowBatteryStatistics") end, same = true },
        { "system", function() go("ShowSysStatistics") end, same = true },
    }
    local result = { { dict = "A dictionary", word = "leaf", definition = "leaf, noun\n\n1. One of the flat green parts of a plant.\n2. A sheet of paper in a book." }, { dict = "Another one", word = "leaf", definition = "to turn pages" } }
    local book = {
        { "contents", function() go("ShowToc") end },
        { "bookmarks", function() go("ToggleBookmark") go("ShowBookmark") end },
        { "book-map", function() go("ShowBookMap") end, slow = true },
        { "page-browser", function() go("ShowPageBrowser") end, slow = true },
        { "skim", function() go("ShowSkimtoDialog") end },
        { "go-to", function() go("ShowGotoDialog") end },
        { "dictionary", function() reader().dictionary:showDict("leaf", util.tableDeepCopy(result)) end },
        { "look-up", function() reader().dictionary:onShowDictionaryLookup() end },
        { "search", function() reader().search:onShowFulltextSearchInput("fox") end },
        { "search-bar", function() reader().search:onShowSearchDialog("fox", 0, { flags = 0x00FF, regex = false }, true) end },
        { "footnote", function() show(W("footnotewidget"):new{ html = "<p>A note at the foot of the page.</p>", doc_font_size = 24, doc_margins = { left = 20, right = 20, top = 10, bottom = 10 }, dialog = reader() }) end },
        { "book-status", function() go("ShowBookStatus") end },
        { "book-statistics", function() reader().statistics:onShowBookStats() end },
        { "about-book", function() reader().bookinfo:onShowBookInfo() end },
        { "highlight", function() h.selectText() end, slow = true },
    }
    local function panels(n)
        local t = {}
        for i = 1, n do t[i] = { "panel-" .. i, function() if i == 1 then go("ShowConfigMenu") end reader().config.config_dialog:onShowConfigPanel(i) end, keep = i > 1, same = true } end
        return t
    end
    local function mangaData()
        require("folyux_later").manga(fm())
        local Backend = require("Backend")
        local mangas = {}
        for i = 1, 7 do mangas[i] = { id = "m" .. i, title = i == 2 and "A Series with quite a long name that goes on" or "Series " .. i, source = { id = "src", name = i % 2 == 0 and "Weeb Central" or "MangaDex" }, unread_chapters_count = i, in_library = i < 4, author = "Someone", description = long, status = "ongoing", tags = { "Action", "Drama" }, last_read = 1790000000 + i, last_updated = "2026-12-0" .. i .. "T10:00:00Z" } end
        local chapters = {}
        for i = 1, 30 do chapters[i] = { id = "c" .. i, source_id = "src", manga_id = "m1", chapter_num = 31 - i, volume_num = 2, title = "Part " .. i, lang = i % 2 == 0 and "en" or "fr", scanlator = "Group", read = i > 20, downloaded = i % 3 == 0, last_updated = 1790000000 } end
        local source = function(i) return { id = "s" .. i, name = "Source " .. i, version = i, lang = "en", source_of_source = "https://github.com/some/list/index.json", languages = { "en" }, nsfw = false } end
        local settings = { rakuyomi_items_per_page = 10, rakuyomi_grid_columns = 3, rakuyomi_grid_rows = 3, storage_size_limit_mb = 2000, ram_storage_size_mb = 0, library_view_mode = "base", chapter_sorting_mode = "chapter_ascending", preload_chapters = 1, chapter_download_concurrency = 2, concurrent_requests_pages = 4, storage_size_limit = "2 GB", source_lists = { { url = "https://example.org/index.json", type = "aidoku" }, { url = "https://github.com/some/list/index.json", type = "aidoku" } }, languages = { "en", "fr" }, storage_path = "/x", source_skip_cookie = {}, tracking = {}, api_sync = nil }
        local details = util.tableDeepCopy(mangas[2])
        details.last_read = "2026-12-12T10:00:00Z"
        local answers = {
            getSettings = settings, getMangasInLibrary = mangas, listCachedChapters = chapters, refreshChapters = chapters, searchMangas = { mangas, {} },
            listInstalledSources = { source(1), source(2) }, listAvailableSources = { source(1), source(2), source(3), source(4) }, getPlaylists = {}, getNotifications = {},
            getCountNotification = 0, getStorageStats = { total_size = 100, file_count = 3 }, getSourceUsages = {}, cachedMangaDetails = { details, 0.4 }, refreshMangaDetails = {},
            getSourceSettingDefinitions = {}, getSourceStoredSettings = {}, getTrackingBindings = {}, getCookieSyncStatus = { paired = false }, getPreferredScanlator = nil,
        }
        for name, f in pairs(Backend) do
            if type(f) == "function" and name:match("^[a-z]") then
                Backend[name] = function() return { type = "SUCCESS", body = answers[name] } end
            end
        end
        Backend.getInitialized = function() return true end
        Backend.getCountNotification = function() return { type = "SUCCESS", body = 0 } end
        Backend.createCancelId = function() return 1 end
        h.answers = answers
        h.manga = mangas[2]
    end
    local function raku(f) return function() require("ui/trapper"):wrap(f) end end
    local function page(name, ...) local args = { ... } return raku(function() local m = require(name) m:fetchAndShow(unpack(args)) end) end
    local nothing = function() end
    local manga = {
        { "manga-library", page("LibraryView"), slow = true },
        { "manga-library-menu", function() top():openMenu() end, keep = true },
        { "manga-chapters", raku(function() require("ChapterListing"):fetchAndShow(h.manga, nothing, true) end), slow = true },
        { "manga-chapters-menu", function() top():openMenu() end, keep = true },
        { "manga-info", raku(function() require("MangaInfoWidget"):fetchAndShow(h.manga, nothing) end), slow = true },
        { "manga-search", raku(function() require("MangaSearchResults"):searchAndShow("series", {}, nothing) end), slow = true },
        { "manga-sources", page("InstalledSourcesListing", nothing), slow = true },
        { "manga-more-sources", page("AvailableSourcesListing", nothing), slow = true },
    }
    local manga2 = {
        { "manga-settings", page("Settings", nothing), slow = true },
        { "manga-source-lists", page("SourceListsListing", nothing), slow = true },
        { "manga-languages", page("LanguagesListing", nothing), slow = true },
        { "manga-tracking", page("TrackingSettings", nothing), slow = true },
        { "manga-tasks", page("TaskManagerView", nothing), slow = true },
        { "manga-news", page("NotificationView", nothing), slow = true },
        { "manga-cookies", page("CookieSyncView"), slow = true },
        { "manga-library-covers", raku(function() h.answers.getSettings.library_view_mode = "cover" require("LibraryView"):fetchAndShow() end), slow = true },
        { "manga-library-grid", raku(function() h.answers.getSettings.library_view_mode = "grid" require("LibraryView"):fetchAndShow() end), slow = true },
        { "manga-popup", function() local P = require("ChapterListPopup") show(P:create{ chapters = h.answers.listCachedChapters, chapter = h.answers.listCachedChapters[3], on_chapter_selected = nothing }) end },
    }
    local all = { function() require("folyux_later").all() end, wait }
    local function atFiles() base = fm() local home = require("folyux_home").instance if home then home:close() end end
    local function add(name, steps, before) S["tour_" .. name] = tour(steps, before) S["tour_" .. name .. "_side"] = S["tour_" .. name] end
    add("dialogs", dialogs, { atFiles }) add("typing", typing, { atFiles }) add("lists", lists, { atFiles, unpack(all) })
    add("full", full, { atFiles, unpack(all) }) add("plugins", plugins, { atFiles, unpack(all) })
    add("book", book, all) add("panels_book", panels(5)) add("panels_pdf", panels(7)) add("panels_comic", panels(7))
    add("manga", manga, { atFiles, mangaData }) add("manga2", manga2, { atFiles, mangaData })
end
