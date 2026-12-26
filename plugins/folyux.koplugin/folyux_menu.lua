-- Settings: short pages, a search over all of them and over KOReader's own options, which are under All options.
local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local util = require("util")
local Actions = require("folyux_actions")
local Light = require("folyux_light")
local Page = require("folyux_page")
local Pairing = require("folyux_pairing")
local Prefs = require("folyux_prefs")
local Remember = require("folyux_remember")
local UI = require("folyux_ui")

local Menu = Page:extend{ name = "folyux_menu", ui = nil, section = "root", from_home = false }

local function onOff(value) return value and true or false end

local SECTIONS = {}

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

function SECTIONS.book(self, add)
    local ui = self.ui
    local function open(event) return function() self:closeAll() ui:handleEvent(Event:new(event)) end end
    add{ id = "contents", text = "Contents", callback = open("ShowToc") }
    add{ id = "notes", text = "Highlights and notes", callback = function() self:closeAll() require("folyux_highlights").open(ui) end }
    add{ id = "text", text = ui.rolling and "Text size, font and spacing" or "Page settings", callback = open("ShowConfigMenu") }
end

function SECTIONS.screen(self, add)
    local ui = self.ui
    if Device:hasFrontlight() then
        add{ id = "light", text = "Brightness and warmth", value = tostring(Device:getPowerDevice():frontlightIntensity()), callback = function()
            self:closeAll()
            require("folyux_controls").open(ui, self.from_home)
        end }
    end
    add{ id = "night", text = "Night mode", on = G_reader_settings:isTrue("night_mode"), callback = function()
        UIManager:broadcastEvent(Event:new("ToggleNightMode"))
        self:refresh()
    end }
    local rate = UIManager:getRefreshRate()
    add{ id = "flash", text = "Full-screen flash", note = "More often removes faint shadows",
        value = rate == 0 and "Never" or rate == 1 and "Every page" or ("Every " .. rate .. " pages"), callback = function()
            UI.choose("Flash the whole screen.\nMore often removes faint shadows.",
                { { 1, "Every page" }, { 3, "Every 3 pages" }, { 6, "Every 6 pages" }, { 10, "Every 10 pages" }, { 20, "Every 20 pages" }, { 0, "Never" } },
                rate, function(value)
                    UIManager:setRefreshRate(value, value)
                    self:refresh()
                end)
        end }
    if ui.document then
        local footer = ui.view.footer
        add{ id = "status", text = "Status bar while reading", on = onOff(ui.view.footer_visible), callback = function()
            -- KOReader's own switch may step through several kinds of bar.
            footer.mode = ui.view.footer_visible and footer.mode_list.off or footer.mode_list.page_progress
            footer:applyFooterMode()
            G_reader_settings:saveSetting("reader_footer_mode", footer.mode)
            footer:onUpdateFooter(true)
            self:refresh()
        end }
    end
    add{ id = "prepare", text = "Prepare the next pages", note = "Faster page turns in two-page view", on = onOff(Prefs.get("prepare_pages")), callback = function()
        Prefs.toggle("prepare_pages")
        self:refresh()
    end }
end

function SECTIONS.buttons(self, add)
    for _, item in ipairs{
        { "home", "Start on the home screen" },
        { "short_menu", "Tap the top: light and settings", "Off brings back KOReader's own menu" },
        { "quick_buttons", "Tap the bottom: reading bar", "Off brings back KOReader's own menu" },
        { "simple_highlight", "Short menu for selected text", "Off brings back KOReader's own menu" },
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
        add{ id = "phone", text = "Send books from your phone", callback = function() require("folyux_receive").open(ui).parent = self end }
        add{ id = "notes", text = "Highlights and notes of all books", callback = function() require("folyux_highlights").open(ui).parent = self end }
        add{ id = "stats", text = "Reading statistics", callback = function() require("folyux_statspage").open(ui).parent = self end }
    end
    local goal = Prefs.get("goal")
    add{ id = "goal", text = "Books to finish this year", value = goal and tostring(goal) or "No goal", callback = function()
        require("folyux_stats").askGoal(function() self:refresh() end)
    end }
    if not ui.document then
        add{ id = "folders", text = "Browse files and folders", callback = function()
            self:closeAll()
            local Home = require("folyux_home")
            if Home.instance then Home.instance:folders() end
        end }
    end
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
    add{ id = "about", text = "About Folyux", callback = function() Page.show(require("folyux_about"), { parent = self }) end }
    add{ id = "timing", text = "Write down start and page-turn times", note = "In folyux-timing.txt, to find what is slow", on = onOff(Prefs.get("timing")), callback = function()
        Prefs.toggle("timing")
        self:refresh()
    end }
end

-- KOReader's own options. path: open it at this one.
local function allOptions(self, path)
    local ui, from_home = self.ui, self.from_home
    self:closeAll()
    require("folyux_later").all()
    ui.menu:onShowMenu(nil, path and true)
    local menu = ui.menu.menu_container[1]
    menu.back_to = function() Menu.open(ui, from_home, "root") end
    if path then menu:openMenu(path) end
end

local TITLES = {
    root = "Settings", manga = "Manga", book = "This book", screen = "Screen and light", buttons = "Taps and start",
    shelf = "Library and notes", features = "Features", about = "About",
}
local ORDER = { "book", "manga", "screen", "buttons", "shelf", "features", "all", "about" }
local NOTES = {
    book = "Contents, notes and text", manga = "Style, direction, two pages, panels, downloads", screen = "Light, night mode, flashing",
    buttons = "What a tap opens, where Folyux starts", shelf = "From phone, notes, statistics, goal, files", features = "Switch off what you don't use",
    about = "Version, credits, timing",
}

local function available(self, section)
    if not SECTIONS[section] then return false end
    if section == "book" then return self.ui.document and not (self.ui.folyux and self.ui.folyux.pairing) end
    return true
end

-- What the search finds among KOReader's own options.
function Menu:others()
    if self.found_for == self.search then return self.found end
    require("folyux_later").all()
    local menu = self.ui.menu
    if not menu.tab_item_table then menu:setUpdateItemTable() end
    self.found_for, self.found = self.search, {}
    local AllMenu = require("folyux_allmenu")
    for i, hit in ipairs(AllMenu.search({ tab_item_table = menu.tab_item_table }, require("ffi/utf8proc").lowercase(self.search))) do
        -- hit: text, icon, path, and the names on the way to it, one on each line
        local way = {}
        for line in hit[4]:gmatch("[^\n]+") do way[#way + 1] = util.trim((line:gsub("^.-\u{2192}\u{200A}", ""))) end
        way[#way] = nil
        self.found[i] = {
            id = "option_" .. i, text = hit[1], note = #way > 0 and "All options › " .. table.concat(way, " › ") or "All options",
            callback = function() allOptions(self, hit[3]) end,
        }
    end
    return self.found
end

function Menu:rows()
    local list = {}
    local function add(row) list[#list + 1] = row end
    if self.search then
        for _, section in ipairs(ORDER) do
            if available(self, section) then
                SECTIONS[section](self, function(row)
                    local text = (row.text .. " " .. (row.note or "") .. " " .. TITLES[section]):lower()
                    if text:find(self.search:lower(), 1, true) then add(row) end
                end)
            end
        end
        for _, row in ipairs(self:others()) do add(row) end
    elseif self.section == "root" then
        for _, section in ipairs(ORDER) do
            if section == "all" then
                add{ id = "all", text = "All options", note = "Everything else KOReader can do", callback = function() allOptions(self) end }
            elseif available(self, section) then
                add{ id = "section_" .. section, text = TITLES[section], note = NOTES[section], callback = function()
                    self.section, self.page = section, 1
                    self:refresh()
                end }
            end
        end
    else
        SECTIONS[self.section](self, add)
    end
    return list
end

function Menu:tools()
    return { { "find", "search", function() self:ask() end } }
end

function Menu:build(width, height)
    local rows = self:rows()
    if #rows == 0 then return UI.center(width, height * 0.8, UI.text("Nothing found.", "serif", 18)) end
    return self:list(width, height, #rows, UI.px(62), function(i)
        local cell = UI.row(rows[i], width, UI.px(62))
        self.cells[rows[i].id] = cell
        return cell
    end)
end

function Menu:init()
    self.title = self.search and ("“" .. self.search .. "”") or TITLES[self.section]
    Page.init(self)
end

function Menu:ask()
    local dialog
    dialog = require("ui/widget/inputdialog"):new{
        title = "Find a setting", input_hint = "For example: crop, light, goal",
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Find", is_enter_default = true, callback = function()
                local text = util.trim(dialog:getInputText())
                UIManager:close(dialog)
                if text ~= "" then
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
    if not self.changed then return end
    self.changed = nil
    UIManager:nextTick(function() UIManager:askForRestart("Folyux has to restart to switch features on or off.") end)
end

function Menu:goBack()
    if self.search then self.search, self.section = nil, "root"
    elseif self.section ~= "root" then self.section = "root"
    else return self:close() end
    self.page = 1
    leaving(self)
    self:refresh()
end

function Menu:onCloseWidget()
    leaving(self)
    Page.onCloseWidget(self)
end

function Menu.open(ui, from_home, section)
    if not section and ui.document then section = ui.folyux and ui.folyux.pairing and "manga" or "book" end
    return Page.show(Menu, { ui = ui, from_home = from_home, section = section or "root" })
end

return Menu
