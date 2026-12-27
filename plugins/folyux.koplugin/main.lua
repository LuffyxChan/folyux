--[[--
Folyux's own part of the app: everything here sits on top of KOReader, Rakuyomi, Comic Reader and
LeadingMangaZoom, and can be switched off in the short menu.
]]

-- The add-on in KOReader changes itself to a downloaded update here, before anything else of it is loaded.
local Swap
if not require("pluginloader").loadLater then
    Swap = require("folyux_swap")
    local new = Swap.start(debug.getinfo(1, "S").source)
    if new then return new end
end

local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Home = require("folyux_home")
local Later = require("folyux_later")
local Pairing = require("folyux_pairing")
local Prefs = require("folyux_prefs")
local Remember = require("folyux_remember")
local Speed = require("folyux_speed")
local TextScope = require("folyux_textscope")

local started = false

local Folyux = WidgetContainer:extend{
    name = "folyux",
}

function Folyux:init()
    local ui = self.ui
    ui.menu:registerToMainMenu(self)
    self:replaceTaps()
    if ui.document then
        -- Not in onDocSettingsLoad: another plugin can end that event before it gets here.
        Remember.load(ui, ui.doc_settings)
        TextScope.load(ui, ui.doc_settings)
    else
        -- The house icon of the file browser. Holding it still offers KOReader's folder menu.
        local go_home = ui.onHome
        ui.onHome = function(...)
            if not Prefs.get("home") then return go_home(...) end
            Home.show(ui)
            return true
        end
        if not started and Prefs.get("home") and (G_reader_settings:readSetting("start_with") or "filemanager") == "filemanager" then
            UIManager:nextTick(function()
                Home.show(ui)
                Speed.started()
            end)
        end
    end
    if not started and G_reader_settings:hasNot("folyux_flash_set") then
        -- KOReader's own value is 6. Only once, so that a later choice stays.
        if G_reader_settings:hasNot("full_refresh_count") then UIManager:setRefreshRate(10, 10) end
        G_reader_settings:makeTrue("folyux_flash_set")
    end
    if not started then
        if Prefs.get("pin") then require("folyux_lock").start() end
        Later.idle()
        if Swap then Swap.finish() end
    end
    started = true
end

function Folyux:replaceTaps()
    local ui = self.ui
    local show_menu = ui.menu.onTapShowMenu
    ui.menu.onTapShowMenu = function(menu, ges)
        if not Prefs.get("short_menu") then return show_menu(menu, ges) end
        require("folyux_controls").open(ui)
        return true
    end
    if not ui.config then return end
    -- KOReader switches the status bar on and off when the very edge is tapped. That is in the short menu instead.
    ui:registerTouchZones({ {
        id = "folyux_bottom_edge",
        ges = "tap",
        screen_zone = { ratio_x = 0, ratio_y = 12 / 13, ratio_w = 1, ratio_h = 1 / 13 },
        overrides = { "readerfooter_tap" },
        handler = function()
            -- While skimming, the bar jumps through the book.
            if not Prefs.get("quick_buttons") or ui.view.flipping_visible then return end
            return ui.config:onTapShowConfigMenu()
        end,
    } })
    local show_config = ui.config.onTapShowConfigMenu
    ui.config.onTapShowConfigMenu = function(config, ges)
        if not Prefs.get("quick_buttons") then return show_config(config, ges) end
        require("folyux_quickbar").open(ui)
        return true
    end
end

-- The top of one of Rakuyomi's windows was tapped.
function Folyux:overRakuyomi()
    if not Prefs.get("short_menu") then return self.ui.menu:onShowMenu() end
    require("folyux_controls").open(self.ui, true, true)
    return true
end

function Folyux:addToMainMenu(menu_items)
    menu_items.folyux = {
        text = "Folyux settings",
        sorting_hint = "main",
        callback = function() require("folyux_menu").open(self.ui) end,
    }
end

function Folyux:onReaderReady()
    require("folyux_highlights").attach(self.ui)
    -- A book leaves "Read next" when it is opened.
    local queued = G_reader_settings:readSetting("folyux_next")
    if queued and queued[1] then require("folyux_next").remove(self.ui.document.file) end
    TextScope.start(self.ui)
    if not Pairing.isComic(self.ui) then return Speed.measure(self.ui) end
    if self.ui.paging._comic_patched then return self:attach() end
    -- The app was started with this book: Comic Reader finishes its own setup a moment later.
    UIManager:tickAfterNext(function()
        if self.ui.document and self.ui.paging._comic_patched then self:attach() end
    end)
end

function Folyux:attach()
    self.pairing = Pairing.attach(self.ui)
    require("folyux_panels").attach(self.ui)
    self:noteManga()
    Speed.prepare(self.ui, self.pairing)
    Speed.measure(self.ui, self.pairing)
end

-- What the home screen needs to continue this manga.
function Folyux:noteManga()
    local chapter, viewer = Pairing.chapter(self.ui)
    if chapter then
        self.manga = {
            source_id = chapter.source_id, manga_id = chapter.manga_id, chapter_id = chapter.id,
            title = package.loaded["MangaReader"].manga_title or require("folyux_manga").title(chapter.source_id, chapter.manga_id), file = self.ui.document.file,
            chapter = chapter.chapter_num and ("Chapter " .. tostring(chapter.chapter_num)) or chapter.title,
            viewer = viewer and require("Backend").MangaViewerName[viewer], state_viewer = package.loaded["MangaReader"].state_viewer,
        }
    end
    self:saveManga()
end

function Folyux:saveManga()
    if not self.manga then return end
    self.manga.percent = self.ui:getCurrentPage() / math.max(1, self.ui.document:getPageCount())
    self.manga.time = os.time()
    G_reader_settings:saveSetting("folyux_last_manga", self.manga)
    -- The last few series, newest first, for the home screen.
    local recent = { self.manga }
    for _, other in ipairs(G_reader_settings:readSetting("folyux_recent_manga") or {}) do
        if #recent < 6 and not (other.source_id == self.manga.source_id and other.manga_id == self.manga.manga_id) then
            recent[#recent + 1] = other
        end
    end
    G_reader_settings:saveSetting("folyux_recent_manga", recent)
end

-- Where the system shows its own sleep screen, KOReader's is not used and the PIN page is put in place here.
function Folyux:onSuspend()
    if Prefs.get("pin") then require("folyux_lock").show() end
end

function Folyux:onResume()
    if Prefs.get("pin") then require("folyux_lock").forgotten() end
end

-- KOReader mostly tells only its own window that the screen turns, so this passes it on to our pages.
function Folyux:onSetRotationMode(mode)
    for _, window in ipairs(UIManager._window_stack) do
        if window.widget.follows_screen then window.widget:onSetRotationMode() end
    end
    if self.pairing then self.pairing:onRotated(mode) end
end

function Folyux:onDualPageModeEnabled(enabled)
    if self.pairing then self.pairing:onDualChanged(enabled) end
end

-- The file manager under the home screen closes: on exit, for one. Left open, the home screen would
-- keep the app running with nothing behind it.
function Folyux:onCloseWidget()
    if Swap then Swap.over() end
    require("folyux_worker").stop()
    require("folyux_update").stop()
    if not self.ui.document and Home.instance and Home.instance.ui == self.ui then Home.instance:close() end
end

function Folyux:onNetworkConnected()
    if not self.ui.document then require("folyux_update").daily(5) end
end

-- Rakuyomi's reading direction was changed in the bottom menu.
function Folyux:onSetRakuViewMode()
    local rtl = self.pairing and Pairing.rtlFromRakuyomi(self.ui.document.configurable.rakuyomi_view_mode)
    if rtl ~= nil then self.pairing:setRtl(rtl) end
end

function Folyux:onSaveSettings()
    if not self.ui.document then return end
    Remember.save(self.ui, self.pairing)
    TextScope.save(self.ui)
end

-- The chapter's name and how far the book is read, for the home screen and the library.
function Folyux:noteBook()
    local ui, chapter = self.ui, nil
    if self.manga then return end
    if ui.toc then chapter = ui.toc:getTocTitleByPage(ui:getCurrentPage()) end
    local summary = ui.doc_settings:readSetting("summary")
    local percent = ui.doc_settings:readSetting("percent_finished")
        or ui:getCurrentPage() / math.max(1, ui.document:getPageCount())
    G_reader_settings:saveSetting("folyux_last_book", { file = ui.document.file, chapter = chapter ~= "" and chapter or nil })
    require("folyux_index").note(ui.document.file, percent, summary and summary.status)
end

function Folyux:onCloseDocument()
    -- KOReader saves the settings after this, when the book is gone already.
    local Menu = package.loaded["folyux_menu"]
    if Menu and Menu.current then Menu.current:commit(true) end -- changes made on a page that is still open
    TextScope.save(self.ui)
    self:saveManga()
    self:noteBook()
    Remember.save(self.ui, self.pairing)
    Speed.flush()
    if self.pairing then
        self.pairing:close()
        self.pairing = nil
    end
end

return Folyux
