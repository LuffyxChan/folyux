--[[--
Where each of KOReader's options is found in Settings.

KOReader sorts its options by the part of the app they come from. This sorts the same options by what
somebody wants to do. Every option has a fixed name, and Topics.PLACES says where that name belongs:
moving an option means moving one word. The options themselves are KOReader's own and are not touched.
Those without a place here, such as the ones of a plugin added later, are listed under Extras.
]]
local Utf8Proc = require("ffi/utf8proc")

local Topics = {}

Topics.TITLES = {
    book = "This book", text = "Text and page", manga = "Manga", screen = "Screen and light", taps = "Taps and gestures",
    shelf = "Library and files", notes = "Notes and dictionary", wifi = "Wi-Fi and sending", device = "Sleep, time and language",
    extras = "Extras", about = "About and updates",
}
Topics.NOTES = {
    book = "Contents, bookmarks, go to a page, find text", text = "Font, size, spacing, margins, status bar",
    manga = "Style, direction, two pages, panels, downloads", screen = "Brightness, night mode, turning, flashing",
    taps = "What a tap opens, gestures, start screen", shelf = "Statistics, yearly goal, files, sorting, catalogues",
    notes = "Highlights, dictionaries, Wikipedia, translation", wifi = "Wi-Fi, from phone, cloud, progress sync",
    device = "Time before sleep, clock, language, battery", extras = "Features on or off, news, timer, plugins",
    about = "New versions, help, restart, exit",
}
-- Below "More options" on each page.
Topics.MORE = {
    book = "Bookmarks, map of the book, information, turning by itself", text = "Style fixes, hyphenation, contents, status bar",
    manga = "Zoom, panels and two pages in detail, Rakuyomi", screen = "Sleep screen, dimming, warmth, size of menus",
    taps = "Gestures, page-turn areas, buttons, links", shelf = "History, favourites, sorting, Calibre, catalogues",
    notes = "Look of highlights, export, Wikipedia, translation", wifi = "Network, cloud storage, progress sync",
    device = "Keyboard, switching off, units, battery", extras = "Timer, news, text editor, profiles, plugins",
    about = "Guide, restart, sleep, switch off, exit",
}

-- A line is drawn below the option before "-".
Topics.PLACES = {
    { "book",
        "table_of_contents", "bookmarks", "bookmark_search", "toggle_bookmark", "bookmark_browsing_mode", "-",
        "go_to", "skim_to", "book_map", "page_browser", "go_to_previous_location", "go_to_next_location", "autoturn", "-",
        "fulltext_search", "fulltext_search_findall_results", "fulltext_search_settings", "-",
        "book_info", "book_status", "open_previous_document" },
    { "text",
        "change_font", "style_tweaks", "set_render_style", "typography", "status_bar", "document_settings", "-",
        "page_overlap", "page_map", "speed_reading_module_perception_expander", "hide_nonlinear_flows", "partial_rerendering", "djvu_render_mode", "-",
        "toc_items_per_page", "toc_items_font_size", "toc_items_show_chapter_length", "toc_items_with_dots",
        "toc_ticks_level_ignore", "toc_alt_toc", "handmade_toc", "handmade_hidden_flows", "handmade_settings" },
    { "manga", "rakuyomi", "go_back_to_rakuyomi", "leadingmangazoom", "dual_page_options", "panel_zoom_options", "switch_zoom_mode" },
    { "screen",
        "frontlight", "night_mode", "autowarmth", "autodim", "auto_frontlight", "-",
        "screen_rotation", "screensaver", "coverimage", "-",
        "screen_eink_opt", "color_rendering", "screen_dpi", "fullscreen", "screen_notification", "screen_timeout" },
    { "taps",
        "gesture_manager", "gesture_overview", "gesture_intervals", "menu_activate", "-",
        "page_turns", "scrolling", "follow_links", "screen_disable_double_tap", "ignore_hold_corners", "-",
        "back_in_reader", "back_in_filemanager", "back_to_exit", "backspace_as_back", "physical_buttons_setup", "pageturn_power",
        "hotkeys", "button_press_does_hotkeys", "a_type_to_search", "android_volume_keys", "android_haptic_feedback", "android_back_button", "-",
        "opening_page_location_stack", "skim_dialog_position", "start_content_selection" },
    { "shelf",
        "history", "favorites", "collections", "open_last_document", "statistics", "-",
        "file_search", "file_search_results", "calibre", "find_book_in_calibre_catalog", "opds", "move_to_archive", "book_shortcuts", "-",
        "filemanager_display_mode", "sort_by", "reverse_sorting", "sort_mixed", "show_filter", "filebrowser_settings", "start_with", "file_ext_assoc", "-",
        "document_end_action", "document_auto_save", "document_metadata_location", "document_metadata_location_move", "document_metadata_arc",
        "doc_setting_tweak", "mass_storage_settings", "mass_storage_actions" },
    { "notes",
        "bookmark_browser", "highlight_options", "long_press", "selection_text", "exporter", "bookmarks_settings", "-",
        "dictionary_lookup", "dictionary_lookup_history", "dictionary_settings", "vocabbuilder", "language_support", "-",
        "wikipedia_lookup", "wikipedia_history", "wikipedia_settings", "translate_current_page", "translation_settings" },
    { "wifi",
        "network_wifi", "network_info", "network_restore", "network_before_wifi_action", "network_after_wifi_action",
        "network_dismiss_scan", "network_powersave", "network_proxy", "-",
        "cloud_storage", "cloudstorage", "progress_sync", "wallabag", "ssh", "qrclipboard" },
    { "device",
        "language", "keyboard_layout", "external_keyboard", "font_ui_fallbacks", "-",
        "autosuspend", "autoshutdown", "autostandby", "keep_alive", "ignore_sleepcover", "ignore_open_sleepcover", "cover_events", "-",
        "time", "synchronize_time", "units", "-",
        "battery_statistics", "device_status_alarm", "charging_led", "ignore_battery_optimizations", "screenshot" },
    { "extras",
        "read_timer", "news_downloader", "text_editor", "profiles", "terminal", "-",
        "plugin_management", "patch_management", "advanced_settings", "developer_options", "httpremote" },
    { "about",
        "quickstart_guide", "search_menu", "version", "about", "system_statistics", "report_bug", "ota_update", "plugins_disable_external", "-",
        "restart_koreader", "sleep", "poweroff", "reboot", "start_bq", "exit" },
}

-- Groups of KOReader that are taken apart. What they hold is placed option by option.
local GROUPS = {
    navi_settings = true, search_settings = true, more_tools = true, help = true, exit_menu = true, device = true,
    document = true, navigation = true, screen = true, network = true, taps_and_gestures = true,
}
local LEFT_OUT = { folyux = true } -- "Folyux settings", which leads here

-- Plainer names. KOReader's own is shown below, with its value, so that guides for KOReader still help.
Topics.NAMES = {
    skim_to = "Skim through the book", autoturn = "Turn pages by themselves", bookmark_browsing_mode = "Step from bookmark to bookmark",
    fulltext_search = "Find text in the book", fulltext_search_findall_results = "What was found last", fulltext_search_settings = "How text is found",
    book_map = "Map of the book", page_browser = "Small pictures of the pages", bookmark_search = "Find a bookmark",
    style_tweaks = "Book style fixes", set_render_style = "Basic style", typography = "Hyphenation and text language",
    document_settings = "Reset, or save as default", speed_reading_module_perception_expander = "Speed reading lines",
    page_map = "Page numbers of the printed book", partial_rerendering = "Redraw chapter by chapter",
    toc_items_per_page = "Contents: lines on a page", toc_items_font_size = "Contents: text size",
    toc_items_show_chapter_length = "Contents: length of chapters", toc_items_with_dots = "Contents: dots to the page number",
    toc_ticks_level_ignore = "Chapter marks on progress bars", toc_alt_toc = "Contents made from the headings",
    handmade_toc = "Contents of your own", handmade_hidden_flows = "Parts you have hidden", handmade_settings = "Make your own contents, hide parts",
    leadingmangazoom = "Zoom", dual_page_options = "Two pages", panel_zoom_options = "Panels",
    frontlight = "Brightness and warmth", autowarmth = "Warmth by the time of day", autodim = "Dim the light when idle",
    screen_rotation = "Turn the screen", coverimage = "Save the cover as a picture", screen_eink_opt = "Flashing and e-ink",
    screen_dpi = "Size of buttons and menus", screen_notification = "Short messages",
    gesture_manager = "What each gesture does", gesture_overview = "All gestures in a list", gesture_intervals = "How quick gestures are",
    menu_activate = "Tap or swipe for the menus", page_turns = "Turning pages", follow_links = "Links in the text",
    screen_disable_double_tap = "No double taps", ignore_hold_corners = "No long press in the corners",
    opening_page_location_stack = "Back can return to the first page", skim_dialog_position = "Place of the skim window",
    file_search = "Find a file", file_search_results = "Files found last", find_book_in_calibre_catalog = "Find a book of Calibre",
    opds = "Online catalogues", move_to_archive = "Put finished books away", statistics = "Statistics in detail",
    filemanager_display_mode = "Covers or list", filebrowser_settings = "More about the file list", show_filter = "Which books are listed",
    sort_by = "Order of the files", reverse_sorting = "Order backwards", sort_mixed = "Folders between the files", start_with = "What KOReader starts with",
    document_end_action = "At the end of a book", document_auto_save = "How often the position is saved",
    document_metadata_location = "Where notes and positions are kept", document_metadata_location_move = "Move notes and positions there",
    document_metadata_arc = "Notes and positions of removed books", doc_setting_tweak = "Settings for a folder",
    bookmark_browser = "Notes of several books", highlight_options = "How highlights look", long_press = "Long press on text",
    selection_text = "Selecting text", exporter = "Export notes and highlights", bookmarks_settings = "How bookmarks are listed",
    dictionary_lookup = "Look up a word", dictionary_lookup_history = "Words looked up", dictionary_settings = "Dictionaries",
    vocabbuilder = "Practise words", language_support = "Help with other languages",
    wikipedia_lookup = "Look up in Wikipedia", wikipedia_history = "Looked up in Wikipedia", wikipedia_settings = "Wikipedia",
    translate_current_page = "Translate this page", translation_settings = "Translation",
    network_wifi = "Wi-Fi", network_info = "Address and network", network_restore = "Wi-Fi back on after sleep",
    network_before_wifi_action = "When something needs Wi-Fi", network_after_wifi_action = "When Wi-Fi is no longer needed",
    network_dismiss_scan = "Close the list once connected", network_powersave = "Let Wi-Fi save power", network_proxy = "Proxy",
    cloud_storage = "Cloud storage", cloudstorage = "Cloud storage, newer version", qrclipboard = "Copied text as a QR code", wallabag = "Saved articles",
    font_ui_fallbacks = "More fonts for menus", autosuspend = "Time before sleep", autoshutdown = "Time before switching off",
    autostandby = "Short naps between pages", keep_alive = "Never sleep", units = "Inches or millimetres",
    device_status_alarm = "Battery and memory warnings", battery_statistics = "Battery use", screenshot = "Where screenshots go",
    news_downloader = "News", profiles = "Several settings at once", terminal = "Command line", read_timer = "Reading timer",
    plugin_management = "Plugins", patch_management = "Patches", httpremote = "HTTP inspector",
    quickstart_guide = "Guide to KOReader", search_menu = "Find a setting", version = "Copy the version", about = "About KOReader",
    system_statistics = "Memory and running time", plugins_disable_external = "Start without added plugins", restart_koreader = "Restart",
}

-- Other words somebody may search for.
Topics.WORDS = {
    change_font = "typeface letters", style_tweaks = "css justify align left footnotes paragraph indent", typography = "hyphens language",
    screen_dpi = "bigger smaller interface dpi", screensaver = "lock screen wallpaper cover picture", screen_eink_opt = "refresh ghosting shadows flash",
    page_turns = "tap zones left right", gesture_manager = "swipe corner tap", dictionary_settings = "stardict download install",
    autosuspend = "timeout screen off", language = "english translation", time = "clock 12 24 hour", exporter = "save share markdown",
    status_bar = "footer progress bar page number battery clock", opds = "download books library gutenberg", keyboard_layout = "typing keys",
    plugin_management = "addons extensions", exit = "quit close", poweroff = "shut down turn off", reboot = "restart kindle",
    screen_rotation = "landscape portrait sideways orientation", night_mode = "dark invert black", frontlight = "light brightness",
    network_wifi = "internet connection", calibre = "computer wireless", progress_sync = "kosync several devices",
}

local place_of
local function placeOf(id)
    if not place_of then
        place_of = {}
        for _, topic in ipairs(Topics.PLACES) do
            for i = 2, #topic do place_of[topic[i]] = topic[1] end
        end
    end
    return place_of[id]
end

local function subOf(item)
    if item.sub_item_table_func then return item.sub_item_table_func() end
    return item.sub_item_table
end

function Topics.koreaderName(item) return item.text_func and item.text_func() or item.text or "" end

-- Its name, and the line below it.
function Topics.name(item)
    local own = Topics.koreaderName(item)
    local plain = item.id and Topics.NAMES[item.id]
    if not plain or plain == own then return own end
    return plain, own
end

--[[--
KOReader's options by topic, from the menu as KOReader sorted it. For each topic a list of options, in
the shape of one of KOReader's own tabs; lines says below which options a line is drawn.
]]
function Topics.sort(tabs)
    local found, unknown, files = {}, {}, nil
    local function collect(items)
        for _, item in ipairs(items) do
            local id = item.id
            if id and GROUPS[id] and item.sub_item_table then collect(item.sub_item_table)
            elseif id and LEFT_OUT[id] then -- nothing
            elseif id and placeOf(id) and not found[id] then found[id] = item
            else unknown[#unknown + 1] = item end
        end
    end
    for _, tab in ipairs(tabs) do
        collect(tab)
        if tab.callback and #tab == 0 then files = tab end -- a tab that does something instead of listing options
    end
    local topics = {}
    for i, places in ipairs(Topics.PLACES) do
        local topic = { topic = places[1], remember = false, lines = {} }
        for j = 2, #places do
            local item = found[places[j]]
            if item then topic[#topic + 1] = item
            elseif places[j] == "-" and #topic > 0 then topic.lines[topic[#topic]] = true end
        end
        if topic.topic == "extras" then
            if #unknown > 0 and #topic > 0 then topic.lines[topic[#topic]] = true end
            for _, item in ipairs(unknown) do topic[#topic + 1] = item end
        elseif topic.topic == "shelf" and files then
            table.insert(topic, 1, {
                id = "show_files", callback = files.callback, keep_menu_open = true, -- it closes the menu itself
                text = files.icon == "plus" and "Select files, new folder, shortcuts" or "Close the book and show the files",
            })
        end
        topics[i] = topic
    end
    return topics
end

-- For a page of settings that already has the menu of this screen.
function Topics.of(ui)
    require("folyux_later").all()
    if not ui.menu.tab_item_table then ui.menu:setUpdateItemTable() end
    return Topics.sort(ui.menu.tab_item_table)
end

-- The words of a search, small letters.
function Topics.words(text)
    local words = {}
    for word in Utf8Proc.lowercase(text):gmatch("%S+") do words[#words + 1] = word end
    return words
end

-- Whether all words are in one of the texts, and at least one of them in the first.
function Topics.matches(words, own, around)
    own = Utf8Proc.lowercase(own)
    local all, any = nil, false
    for _, word in ipairs(words) do
        if own:find(word, 1, true) then any = true
        else
            all = all or Utf8Proc.lowercase(around or "")
            if not all:find(word, 1, true) then return false end
        end
    end
    return any
end

--[[--
All options that match, those closest to the top first: { item, path, way }. path is what
openMenu takes, way the names that lead there, without its own.
]]
function Topics.search(topics, text, titles)
    local words, hits = Topics.words(text), {}
    if #words == 0 then return hits end
    local function look(items, path, way, around, depth)
        if depth > 9 or items.ignored_by_menu_search then return end
        for i, item in ipairs(items) do
            if type(item) == "table" and not item.ignored_by_menu_search then
                local name, koreader = Topics.name(item)
                local own = name .. " " .. (koreader or "") .. " " .. (item.id and Topics.WORDS[item.id] or "")
                local here = path .. "." .. i
                if Topics.matches(words, own, around) then
                    hits[#hits + 1] = { item = item, name = name, path = here, way = way, depth = depth, n = #hits }
                end
                local sub = subOf(item)
                if type(sub) == "table" and #sub > 0 then
                    look(sub, here, way .. " › " .. name:gsub(": .*", ""), around .. " " .. own, depth + 1)
                end
            end
        end
    end
    for i, topic in ipairs(topics) do look(topic, tostring(i), titles[topic.topic], titles[topic.topic], 1) end
    table.sort(hits, function(a, b)
        if a.depth ~= b.depth then return a.depth < b.depth end
        return a.n < b.n
    end)
    return hits
end

return Topics
