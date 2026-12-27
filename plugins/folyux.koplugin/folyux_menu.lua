-- Settings: one page for each topic, with the everyday settings. KOReader's other options of the same
-- topic are under More options. The search on the first page goes through all of them.
local Device = require("device")
local Event = require("ui/event")
local FrameContainer = require("ui/widget/container/framecontainer")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local UIManager = require("ui/uimanager")
local util = require("util")
local Actions = require("folyux_actions")
local Build = require("folyux_build")
local Light = require("folyux_light")
local Page = require("folyux_page")
local Pairing = require("folyux_pairing")
local Prefs = require("folyux_prefs")
local Remember = require("folyux_remember")
local TextScope = require("folyux_textscope")
local Topics = require("folyux_topics")
local UI = require("folyux_ui")

local Menu = Page:extend{ name = "folyux_menu", ui = nil, section = "root", from_home = false }

local function onOff(value) return value and true or false end

local allOptions
local SECTIONS = {}

function SECTIONS.book(self, add)
    local ui = self.ui
    local function open(event) return function() self:closeAll() ui:handleEvent(Event:new(event)) end end
    add{ id = "contents", text = "Contents", words = "chapters table", callback = open("ShowToc") }
    add{ id = "notes", text = "Highlights, notes and bookmarks", callback = function() self:closeAll() require("folyux_highlights").open(ui) end }
    add{ id = "goto", text = "Go to a page", words = "jump number", callback = open("ShowGotoDialog") }
    if ui.rolling or not ui.folyux.pairing then
        add{ id = "find_text", text = "Find text in the book", words = "search word", callback = open("ShowFulltextSearchInput") }
    end
end

-- ── text ──
function Menu:text(name)
    if self.pending[name] ~= nil then return self.pending[name] end
    return TextScope.get(self.ui, name)
end

-- Put to use when the page is left: laying out a long book takes a moment, and only the last value counts.
function Menu:change(values)
    for name, value in pairs(values) do self.pending[name] = value end
    self:refresh()
end

function Menu:commit(closing)
    local values = self.pending
    if not next(values) or self.reading and not self.ui.document then return end
    self.pending = {}
    TextScope.set(self.ui, values, closing)
end

local function clamp(value, low, high) return math.max(low, math.min(high, value)) end
local function short(value) return (string.format("%.1f", value):gsub("%.0$", "")) end

local ALIGN = { { "", "As in the book" }, { "text_align_most_justify", "Justified" }, { "text_align_most_left", "Left" } }

function SECTIONS.text(self, add)
    local ui = self.ui
    if ui.rolling then
        local only = TextScope.onlyThisBook(ui)
        add{ id = "only", text = "Only this book", note = only and "Changes stay in this book" or "Changes count for all books", on = only, callback = function()
            self:commit()
            TextScope.setOnly(ui, not only)
            self:refresh()
        end }
    end
    if ui.rolling or not ui.document then
        add{ id = "font", text = "Font", words = "typeface letters", value = self:text("font_face"), callback = function() self:go("fonts") end }
        local size, spacing = self:text("font_size"), self:text("line_spacing")
        add{ id = "size", text = "Text size", words = "bigger smaller larger font letters", value = short(size), step = function(way)
            self:change{ font_size = clamp(size + way, 12, 255) }
        end }
        add{ id = "spacing", text = "Line spacing", words = "between lines", value = short(spacing) .. " %", step = function(way)
            self:change{ line_spacing = clamp(spacing + 5 * way, 50, 200) }
        end }
        local sides, top, bottom = self:text("h_page_margins"), self:text("t_page_margin"), self:text("b_page_margin")
        add{ id = "sides", text = "Margins, left and right", words = "side border white space", value = sides[1] == sides[2] and short(sides[1]) or short(sides[1]) .. " / " .. short(sides[2]), step = function(way)
            self:change{ h_page_margins = { clamp(sides[1] + 2 * way, 0, 140), clamp(sides[2] + 2 * way, 0, 140) } }
        end }
        add{ id = "ends", text = "Margins, top and bottom", words = "border white space", value = top == bottom and short(top) or short(top) .. " / " .. short(bottom), step = function(way)
            self:change{ t_page_margin = clamp(top + 2 * way, 0, 140), b_page_margin = clamp(bottom + 2 * way, 0, 140) }
        end }
        local align = self:text("align")
        add{ id = "align", text = "Alignment", words = "justify left block", value = align == "" and ALIGN[1][2] or align:find("justify") and ALIGN[2][2] or ALIGN[3][2], callback = function()
            UI.choose("Alignment", ALIGN, align, function(value) self:change{ align = value } end)
        end }
    end
    if ui.document then
        local footer = ui.view.footer
        add{ id = "status", text = "Status bar while reading", words = "footer page number progress", on = onOff(ui.view.footer_visible), callback = function()
            -- KOReader's own switch may step through several kinds of bar.
            footer.mode = ui.view.footer_visible and footer.mode_list.off or footer.mode_list.page_progress
            footer:applyFooterMode()
            G_reader_settings:saveSetting("reader_footer_mode", footer.mode)
            footer:onUpdateFooter(true)
            self:refresh()
        end }
        add{ id = "text", text = ui.rolling and "Change it over the page" or "Page settings", note = ui.rolling and "Weight, word spacing and more, with the text in view" or nil,
            words = "bold weight contrast", callback = function()
                self:closeAll()
                ui:handleEvent(Event:new("ShowConfigMenu"))
            end }
    end
end

function SECTIONS.fonts(self, add)
    local Font, FontList = require("ui/font"), require("fontlist")
    local cre = require("document/credocument"):engineInit()
    local current = self:text("font_face")
    local faces = cre.getFontFaces()
    table.sort(faces, function(a, b) return a:lower() < b:lower() end)
    for i, name in ipairs(faces) do
        local file, index = cre.getFontFaceFilenameAndFaceIndex(name)
        if not file then file, index = cre.getFontFaceFilenameAndFaceIndex(name, nil, true) end
        add{ id = "font_" .. i, text = file and FontList:getLocalizedFontName(file, index) or name, face = file and Font:getFace(file, 18, index) or nil,
            value = name == current and "●" or " ", callback = function()
                self.section, self.page = "text", 1
                self:change{ font_face = name }
            end }
    end
end

function SECTIONS.manga(self, add)
    local ui = self.ui
    local pairing = ui.folyux and ui.folyux.pairing
    if pairing then
        local chapter, viewer = Pairing.chapter(ui)
        local kopt = ui.document.configurable
        local styles = { single = "Single page", odd = "Double page, 1+2", even = "Double page, 2+3", strip = "Long strip" }
        add{ id = "style", text = "Reading style", value = styles[Actions.style(ui)], callback = function()
            Actions.chooseStyle(ui, function() self:closeAll() end)
        end }
        local direction
        if chapter and viewer and viewer ~= MangaViewer.DefaultViewer then
            direction = require("Backend").MangaViewerName[viewer]
        elseif ui.view.page_scroll then
            direction = "Vertical"
        else
            direction = ui.view.inverse_reading_order and "Rtl" or "Ltr"
        end
        local names = { Rtl = "Right to left", Ltr = "Left to right", Vertical = "Scroll, with gaps", Scroll = "Scroll, no gaps" }
        add{ id = "direction", text = "Reading direction", value = names[direction], callback = function()
            local choices = { { "Rtl", names.Rtl }, { "Ltr", names.Ltr }, { "Vertical", names.Vertical } }
            if chapter then choices[4] = { "Scroll", names.Scroll } end
            UI.choose("Reading direction", choices, direction, function(value)
                Actions.setDirection(ui, value)
                self:refresh()
            end)
        end }
        local fits = { [4] = "Whole page", [3] = "Without borders" }
        add{ id = "fit", text = "Page fit", value = kopt.zoom_mode_type == 1 and "Page width" or fits[kopt.zoom_mode_genus] or "Custom",
            callback = function()
                UI.choose("Page fit", { { "page", "Whole page" }, { "content", "Without borders" }, { "contentwidth", "Page width" } },
                    ui.zooming.zoom_mode, function(mode)
                        ui:handleEvent(Event:new("SetZoomMode", mode))
                        self:refresh()
                    end)
            end }
        add{ id = "crop", text = "Crop white borders", on = kopt.trim_page ~= 3, callback = function()
            local crop = kopt.trim_page == 3
            ui:handleEvent(Event:new("ConfigChange", "trim_page", crop and 1 or 3))
            ui:handleEvent(Event:new("PageCrop", crop and "auto" or "none"))
            self:refresh()
        end }
    end
    add{ id = "two_pages", text = "Two pages when sideways", on = onOff(Prefs.get("auto_two_page")), callback = function()
        Prefs.toggle("auto_two_page")
        if pairing then
            pairing.single, pairing.double = not Prefs.get("auto_two_page"), false
            if Actions.sideways() and not ui.view.page_scroll then
                ui:handleEvent(Event:new("SetPageMode", Prefs.get("auto_two_page") and 2 or 1))
            end
        end
        self:refresh()
    end }
    add{ id = "panels", text = "Panel by panel", note = "Hold a panel to start, tap for the next one", on = onOff(Prefs.get("panels")), callback = function()
        Prefs.toggle("panels")
        self:refresh()
    end }
    local zoom = ui.leadingmangazoom
    if zoom and zoom.doubleTapZoom then
        add{ id = "double_tap", text = "Double-tap to zoom", note = "Makes single taps a little slower", on = onOff(zoom:doubleTapZoom()), callback = function()
            zoom:doubleTapZoom(true)
            self:refresh()
        end }
    end
    if Actions.rakuyomiSetting("preload_chapters") or (pairing and Pairing.chapter(ui)) then
        local count = Actions.rakuyomiSetting("preload_chapters") or 0
        add{ id = "preload", text = "Chapters to download ahead", value = tostring(count), callback = function()
            local choices = {}
            for i = 0, 5 do choices[#choices + 1] = { i, i == 0 and "None" or tostring(i) } end
            UI.choose("Chapters to download ahead\nwhile you read", choices, count, function(value)
                require("folyux_later").manga(ui)
                Actions.setRakuyomiSetting("preload_chapters", value)
                self:refresh()
            end)
        end }
    end
    add{ id = "remember", text = "Use these settings for all manga", on = onOff(Prefs.get("remember")), callback = function()
        Prefs.toggle("remember")
        if not Prefs.get("remember") then Remember.forget() end
        self:refresh()
    end }
end

function SECTIONS.screen(self, add)
    local ui = self.ui
    if Device:hasFrontlight() then
        add{ id = "light", text = Device:hasNaturalLight() and "Brightness and warmth" or "Brightness", words = "light frontlight yellow", value = tostring(Device:getPowerDevice():frontlightIntensity()), callback = function()
            self:closeAll()
            require("folyux_controls").open(ui, self.from_home)
        end }
    end
    add{ id = "night", text = "Night mode", words = "dark black invert", on = G_reader_settings:isTrue("night_mode"), callback = function()
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        self:refresh()
    end }
    if not self.fixed then
        add{ id = "turn", text = "Turn the screen", words = "rotate landscape portrait orientation", value = Actions.sideways() and "Sideways" or "Upright", callback = function() Actions.rotate(ui) end }
    end
    local rate = UIManager:getRefreshRate()
    add{ id = "flash", words = "refresh ghosting shadows", text = "Full-screen flash", note = "More often removes faint shadows",
        value = rate == 0 and "Never" or rate == 1 and "Every page" or ("Every " .. rate .. " pages"), callback = function()
            UI.choose("Flash the whole screen.\nMore often removes faint shadows.",
                { { 1, "Every page" }, { 3, "Every 3 pages" }, { 6, "Every 6 pages" }, { 10, "Every 10 pages" }, { 20, "Every 20 pages" }, { 0, "Never" } },
                rate, function(value)
                    UIManager:setRefreshRate(value, value)
                    self:refresh()
                end)
        end }
    add{ id = "prepare", text = "Prepare the next pages", note = "Faster page turns in two-page view", on = onOff(Prefs.get("prepare_pages")), callback = function()
        Prefs.toggle("prepare_pages")
        self:refresh()
    end }
end

function SECTIONS.taps(self, add)
    for _, item in ipairs{
        { "home", "Start on the home screen" },
        { "short_menu", "Tap the top: light and settings", "Off brings back KOReader's own menu and order" },
        { "quick_buttons", "Tap the bottom: reading bar", "Off brings back KOReader's own menu" },
    } do
        add{ id = item[1] == "home" and "start_home" or item[1], text = item[2], note = item[3], on = onOff(Prefs.get(item[1])), callback = function()
            Prefs.toggle(item[1])
            self:refresh()
        end }
    end
end

function SECTIONS.shelf(self, add)
    local ui = self.ui
    if not ui.document then
        add{ id = "stats", text = "Reading statistics", words = "time read streak", callback = function() require("folyux_statspage").open(ui).parent = self end }
    end
    local goal = Prefs.get("goal")
    add{ id = "goal", text = "Books to finish this year", words = "yearly goal", value = goal and tostring(goal) or "No goal", callback = function()
        require("folyux_stats").askGoal(function() self:refresh() end)
    end }
    local minutes = Prefs.get("daily_goal")
    add{ id = "daily_goal", text = "Minutes to read each day", words = "daily goal", value = minutes and minutes .. " min" or "No goal", callback = function()
        require("folyux_stats").askDailyGoal(function() self:refresh() end)
    end }
    local streak = require("folyux_stats").short().streak
    add{ id = "streak", text = "Days in a row", note = "Bring your streak along from another app", words = "streak freeze simpleui",
        value = streak == 1 and "1 day" or streak .. " days", callback = function()
            require("folyux_stats").askStreak(ui, function() self:refresh() end)
        end }
    if not ui.document then
        add{ id = "folders", text = "Browse files and folders", callback = function()
            self:closeAll()
            local Home = require("folyux_home")
            if Home.instance then Home.instance:folders() end
        end }
    end
end

function SECTIONS.notes(self, add)
    local ui = self.ui
    if not ui.document then
        add{ id = "notes", text = "Highlights and notes of all books", callback = function() require("folyux_highlights").open(ui).parent = self end }
    end
    add{ id = "simple_highlight", text = "Short menu for selected text", note = "Off brings back KOReader's own menu", on = onOff(Prefs.get("simple_highlight")), callback = function()
        Prefs.toggle("simple_highlight")
        self:refresh()
    end }
    add{ id = "highlight_labels", text = "Highlight labels", note = "Sort highlights with your own words", words = "tag category group", on = onOff(Prefs.get("highlight_labels")), callback = function()
        Prefs.toggle("highlight_labels")
        self:refresh()
    end }
    if Prefs.get("highlight_labels") then
        local count = #require("folyux_labels").list()
        add{ id = "labels", text = "Your labels", note = count == 0 and "None yet" or count == 1 and "1 label" or count .. " labels",
            words = "highlight tag rename delete", callback = function()
                self.search = nil
                self:go("labels")
            end }
    end
    if Build.patched then -- the card is one of our patches
        add{ id = "lookup_card", text = "Small dictionary card", note = "Off brings back KOReader's own window", words = "meaning lookup popup", on = onOff(Prefs.get("lookup_card")), callback = function()
            Prefs.toggle("lookup_card")
            self:refresh()
        end }
    end
    add{ id = "lookup", text = "Look up a word", words = "dictionary meaning", callback = function()
        self:closeAll()
        ui:handleEvent(Event:new("ShowDictionaryLookup"))
    end }
    add{ id = "dictionaries", text = "Dictionaries", note = "Choose, order and download them", words = "dictionary language install", callback = function()
        allOptions(self, { topic = "notes", id = "dictionary_settings" })
    end }
end

function SECTIONS.labels(self, add)
    local Labels = require("folyux_labels")
    local function refresh() self:refresh() end
    local function rename(label)
        self.dialog = Labels.ask("Rename the label", label.name, function(name)
            if Labels.rename(label.id, name) then return label.id end
            if util.trim(name) ~= "" then UI.message("There is already a label with this name.") end
        end, refresh)
    end
    local function delete(label)
        UIManager:show(require("ui/widget/confirmbox"):new{
            text = "Delete the label “" .. label.name .. "”?\nThe highlights stay.", ok_text = "Delete",
            ok_callback = function()
                Labels.remove(label.id)
                self:refresh()
            end,
        })
    end
    for _, label in ipairs(Labels.list()) do
        add{ id = "label_" .. label.id, text = label.name, callback = function()
            UI.choose(label.name, { { rename, "Rename" }, { delete, "Delete" } }, nil, function(action) action(label) end)
        end }
    end
    add{ id = "label_new", text = "New label", callback = function()
        self.dialog = Labels.ask("New label", nil, Labels.add, refresh)
    end }
end

function SECTIONS.wifi(self, add)
    if Device:hasWifiToggle() then
        add{ id = "wifi", text = "Wi-Fi", words = "wifi wlan internet network connect", on = onOff(require("ui/network/manager"):isWifiOn()), callback = function()
            UIManager:broadcastEvent(Event:new("ToggleWifi"))
        end }
    end
    if not self.ui.document then
        add{ id = "phone", text = "Send books from your phone", words = "qr upload transfer", callback = function() require("folyux_receive").open(self.ui).parent = self end }
    end
end

function SECTIONS.device(self, add)
    local plugin = self.ui.autosuspend
    if plugin then
        local seconds = plugin.auto_suspend_timeout_seconds or 0
        local choices = {}
        for _, minutes in ipairs{ 5, 10, 15, 30, 60 } do choices[#choices + 1] = { minutes * 60, minutes == 60 and "1 hour" or minutes .. " minutes" } end
        choices[#choices + 1] = { -1, "Never" }
        local value = seconds <= 0 and "Never" or short(seconds / 60) .. " minutes"
        for _, choice in ipairs(choices) do if choice[1] == seconds then value = choice[2] end end
        add{ id = "sleep", text = "Time before sleep", words = "suspend timeout screen off", value = value, callback = function()
            UI.choose("Go to sleep when nothing was tapped for", choices, seconds <= 0 and -1 or seconds, function(chosen)
                plugin.auto_suspend_timeout_seconds = chosen
                G_reader_settings:saveSetting("auto_suspend_timeout_seconds", chosen)
                plugin:_unschedule()
                plugin:_start()
                self:refresh()
            end)
        end }
    end
    add{ id = "pin", text = "PIN lock", note = "Asked for at the start and after sleep", words = "password passcode code security private", on = onOff(Prefs.get("pin") ~= nil), callback = function()
        require("folyux_lock").settings(function() self:refresh() end)
    end }
    add{ id = "clock", text = "12-hour clock", words = "time 24 hour am pm", on = G_reader_settings:isTrue("twelve_hour_clock"), callback = function()
        G_reader_settings:flipNilOrFalse("twelve_hour_clock")
        UIManager:broadcastEvent(Event:new("TimeFormatChanged"))
        self:refresh()
    end }
    add{ id = "language", text = "Language", words = "translation", value = require("ui/language"):getLanguageName(G_reader_settings:readSetting("language") or "C"), callback = function()
        allOptions(self, { topic = "device", id = "language" })
    end }
end

function SECTIONS.extras(self, add)
    add{ id = "features", text = "Switch features on or off", note = "Off means not loaded: a quicker start and less memory", value = Light.count() .. " of " .. #Light.FEATURES .. " on",
        callback = function() self:go("features") end }
    add{ id = "timing", text = "Write down start and page-turn times", note = "In folyux-timing.txt, to find what is slow", on = onOff(Prefs.get("timing")), callback = function()
        Prefs.toggle("timing")
        self:refresh()
    end }
end

function SECTIONS.features(self, add)
    add{ id = "lighter", text = Light.isOn() and "Switch on what was on before" or "Switch all of these off",
        note = "Off means not loaded: a quicker start and less memory", callback = function()
            if Light.isOn() then Light.off() else Light.on() end
            self.changed = true
            self:refresh()
        end }
    for _, f in ipairs(Light.FEATURES) do
        add{ id = "feature_" .. f[1], text = f[2], note = f[3], on = Light.has(f[1]), callback = function()
            Light.set(f[1], not Light.has(f[1]))
            self.changed = true
            self:refresh()
        end }
    end
end

function SECTIONS.about(self, add)
    local Update = require("folyux_update")
    if Update.base then
        local found = Update.found()
        add{ id = "updates", text = "Check for updates", words = "new version upgrade download github",
            note = found and "Version " .. found.version .. (Update.ready() and " is ready to install" or " is available") or "You have " .. Build.info.version,
            callback = function() require("folyux_updatepage").open(self) end }
        add{ id = "update_check", text = "Look for updates once a day", note = "Only when Wi-Fi is on. Home then says so.", words = "automatic new version github",
            on = onOff(Prefs.get("update_check")), callback = function()
                Prefs.toggle("update_check")
                self:refresh()
            end }
        add{ id = "test_versions", text = "Test versions", note = "Offers new versions early. They can have mistakes.", words = "beta pre-release early try github",
            on = onOff(Prefs.get("test_versions")), callback = function()
                Update.setTests(not Prefs.get("test_versions"))
                self:refresh()
            end }
    end
    add{ id = "about", text = "About Folyux", note = "Version and credits", callback = function() Page.show(require("folyux_about"), { parent = self }) end }
end

local TITLES = setmetatable({ root = "Settings", fonts = "Font", features = "Features", labels = "Your labels" }, { __index = Topics.TITLES })
local PARENTS = { fonts = "text", features = "extras", labels = "notes" }
local ORDER = {}
for _, topic in ipairs(Topics.PLACES) do ORDER[#ORDER + 1] = topic[1] end

local function available(self, section) return section ~= "book" or self.ui.document end

-- Puts KOReader's menu together without showing it, drawn as ours. Our patches see to that; without them,
-- ours stands in for KOReader's only while KOReader makes the menu.
local function makeMenu(ui)
    if Build.patched then return ui.menu:onShowMenu(nil, true) end
    local ours = require("folyux_allmenu") -- first, as it is built on KOReader's
    local own = package.loaded["ui/widget/touchmenu"]
    package.loaded["ui/widget/touchmenu"] = ours
    local ok, err = pcall(ui.menu.onShowMenu, ui.menu, nil, true)
    package.loaded["ui/widget/touchmenu"] = own
    if not ok then error(err, 0) end
end

-- KOReader's options. where: { topic, id } or { path }. Going back leads here again.
function allOptions(self, where)
    local ui, from_home, section, search, page = self.ui, self.from_home, self.section, self.search, self.page
    self:closeAll()
    require("folyux_later").all()
    makeMenu(ui)
    local menu = ui.menu.menu_container[1]
    menu.from_home = from_home
    menu.back_to = function() Menu.open(ui, from_home, section, { search = search, page = page }) end
    if where.path then menu:openMenu(where.path)
    elseif not menu:openTopic(where.topic, where.id) then
        menu:closeMenu()
        menu.back_to()
        UI.message("There is nothing more here at the moment.")
    end
end

-- What the search finds among KOReader's options.
function Menu:others()
    if self.found_for == self.search then return self.found end
    self.found_for, self.found = self.search, {}
    for i, hit in ipairs(Topics.search(Topics.of(self.ui), self.search, Topics.TITLES)) do
        self.found[i] = { id = "option_" .. i, text = hit.name, note = hit.way, callback = function() allOptions(self, { path = hit.path }) end }
    end
    return self.found
end

function Menu:rows()
    local list = {}
    local function add(row) list[#list + 1] = row end
    if self.search then
        local words = Topics.words(self.search)
        for _, section in ipairs(ORDER) do
            for _, part in ipairs{ section, section == "extras" and "features" or nil } do
                if available(self, part) then
                    SECTIONS[part](self, function(row)
                        local title = part == section and TITLES[section] or TITLES[section] .. " › " .. TITLES[part]
                        if Topics.matches(words, row.text .. " " .. (row.words or "") .. " " .. (row.note or ""), title) then
                            row.note = title
                            add(row)
                        end
                    end)
                end
            end
        end
        for _, row in ipairs(self:others()) do add(row) end
    elseif self.section == "root" then
        add{ id = "find", field = "Find a setting" }
        for _, section in ipairs(ORDER) do
            if available(self, section) then
                add{ id = "section_" .. section, text = TITLES[section], note = Topics.NOTES[section], callback = function() self:go(section) end }
            end
        end
    else
        SECTIONS[self.section](self, add)
        -- Without a book, KOReader has nothing more to offer about text.
        if Topics.MORE[self.section] and (self.section ~= "text" or self.ui.document) then
            add{ id = "more", text = "More options", note = Topics.MORE[self.section], callback = function() allOptions(self, { topic = self.section }) end }
        end
    end
    return list
end

function Menu:go(section)
    self.section, self.page = section, 1
    self:refresh()
end

function Menu:tools()
    if self.section == "root" and not self.search then return {} end
    return { { "find", "search", function() self:ask() end } }
end

-- Looks like a field to type in. The keyboard opens with it.
function Menu:field(row, width, height)
    local px = UI.px
    return UI.Tap:new{
        id = row.id, callback = function() self:ask() end,
        UI.center(width, height, FrameContainer:new{
            bordersize = px(1), color = UI.GRAY, radius = px(6), padding = 0, margin = 0, background = require("ffi/blitbuffer").COLOR_WHITE,
            UI.between(width - 2 * px(1), HorizontalGroup:new{ UI.space(12), UI.icon("search", 20), UI.space(10), UI.text(row.field, "sans", 15, nil, UI.GRAY) }, UI.gap(42)),
        }),
    }
end

function Menu:build(width, height)
    local rows = self:rows()
    if #rows == 0 then
        return UI.center(width, height * 0.8, UI.column("center", UI.text("Nothing found.", "serif", 18), UI.gap(6), UI.text("Try another or a shorter word.", "sans", 14, nil, UI.GRAY)))
    end
    local row_h = UI.px(62)
    -- All topics on one page, if that needs only a little less room for each.
    if self.section == "root" and not self.search and height / #rows >= UI.px(54) then row_h = math.min(row_h, math.floor(height / #rows)) end
    return self:list(width, height, #rows, row_h, function(i)
        local row = rows[i]
        local cell = row.field and self:field(row, width, row_h) or UI.row(row, width, row_h, self.cells)
        self.cells[row.id] = cell
        return cell
    end)
end

function Menu:init()
    self.pending = self.pending or {}
    self.title = self.search and ("“" .. self.search .. "”") or TITLES[self.section]
    Page.init(self)
end

function Menu:ask()
    local dialog
    dialog = require("ui/widget/inputdialog"):new{
        title = "Find a setting", input_hint = "For example: bigger text, light, Wi-Fi",
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Find", is_enter_default = true, callback = function()
                local text = util.trim(dialog:getInputText())
                UIManager:close(dialog)
                if text ~= "" then
                    self:commit()
                    self.search, self.page = text, 1
                    self:refresh()
                end
            end },
        } },
    }
    self.dialog = dialog
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

local function leaving(self)
    self:commit()
    if not self.changed then return end
    self.changed = nil
    UIManager:nextTick(function() UIManager:askForRestart("Folyux has to restart to switch features on or off.") end)
end

function Menu:goBack()
    if self.search then self.search, self.section = nil, "root"
    elseif self.section ~= "root" then self.section = PARENTS[self.section] or "root"
    else return self:close() end
    self.page = 1
    if self.section == "root" then leaving(self) end
    self:refresh()
end

function Menu:onCloseWidget()
    leaving(self)
    if Menu.current == self then Menu.current = nil end
    Page.onCloseWidget(self)
end

-- The switch follows once Wi-Fi is really on or off.
function Menu:onNetworkConnected() self:refresh() end
Menu.onNetworkDisconnected = Menu.onNetworkConnected

function Menu.open(ui, from_home, section, fields)
    if not section and ui.document then section = ui.folyux and ui.folyux.pairing and "manga" or "book" end
    fields = fields or {}
    fields.ui, fields.from_home, fields.section, fields.reading = ui, from_home, section or "root", ui.document ~= nil
    Menu.current = Page.show(Menu, fields)
    return Menu.current
end

-- Straight to the search.
function Menu.find(ui, from_home)
    Menu.open(ui, from_home, "root"):ask()
end

return Menu
