-- What the buttons of the home screen, short menu and quick buttons do.
local DataStorage = require("datastorage")
local Event = require("ui/event")
local InfoMessage = require("ui/widget/infomessage")
local Screen = require("device").screen
local UIManager = require("ui/uimanager")
local logger = require("logger")
local util = require("util")
local Build = require("folyux_build")
local Pairing = require("folyux_pairing")
local Prefs = require("folyux_prefs")

local Actions = {}

local function message(text) UIManager:show(InfoMessage:new{ text = text }) end

function Actions.sideways() return Screen:getScreenMode() == "landscape" end

function Actions.fileManager() return require("apps/filemanager/filemanager").instance end

-- Leaves the book and shows the home screen.
function Actions.home(ui)
    local Home = require("folyux_home")
    if not ui.document then return Home.show(ui) end
    if Pairing.chapter(ui) then
        require("MangaReader"):closeReaderUi(function() Home.show(Actions.fileManager()) end)
    else
        ui:onHome()
        UIManager:nextTick(function() Home.show(Actions.fileManager()) end)
    end
end

function Actions.rotate(ui)
    ui:handleEvent(Event:new("SetRotationMode", Actions.sideways() and Screen.DEVICE_ROTATED_UPRIGHT or Prefs.get("sideways_mode")))
end

-- Two pages need a sideways screen, so this turns it when necessary.
function Actions.twoPages(ui)
    if ui.view.page_scroll then
        return message("Two pages can't be shown in scroll view. Choose Single page or Double page under Style first.")
    end
    local pairing = ui.folyux and ui.folyux.pairing
    if not Actions.sideways() then
        if pairing then pairing.single, pairing.double = false, true end
        ui:handleEvent(Event:new("SetRotationMode", Prefs.get("sideways_mode")))
        if not ui.paging:isDualPageEnabled() then ui:handleEvent(Event:new("SetPageMode", 2)) end
    else
        ui:handleEvent(Event:new("SetPageMode", ui.paging:isDualPageEnabled() and 1 or 2))
    end
end

local function change(ui, name, value, event, arg)
    ui:handleEvent(Event:new("ConfigChange", name, value))
    ui:handleEvent(Event:new(event, arg))
end

local function scroll_to(value) return value == "Vertical" or value == "Scroll" end

-- "Rtl", "Ltr", "Vertical" (scrolling with gaps) or "Scroll" (without, only in Rakuyomi's chapters).
function Actions.setDirection(ui, value)
    local pairing, scrolled = ui.folyux.pairing, ui.view.page_scroll
    local fit = ui.zooming.zoom_mode
    if scroll_to(value) and not scrolled then pairing:fillWidth() end -- first, or KOReader explains that it should be so
    local scroll = scroll_to(value)
    if Pairing.chapter(ui) then
        change(ui, "rakuyomi_view_mode", MangaViewer[value], "SetRakuViewMode")
    else
        change(ui, "page_scroll", scroll and 1 or 0, "SetScrollMode", scroll)
        if not scroll then
            ui.view:onToggleReadingOrder(value == "Rtl")
            pairing:setRtl(value == "Rtl")
        end
    end
    if scroll and not scrolled then
        pairing:fillWidth() -- Rakuyomi may have put its own fit in place
        pairing.fit = fit ~= "pagewidth" and fit or pairing.fit
    elseif scrolled and not scroll then
        ui:handleEvent(Event:new("SetZoomMode", pairing.fit or "page"))
    end
end

-- How the pages are laid out: "single", "odd" (1+2, 3+4), "even" (2+3, 4+5) or "strip".
function Actions.style(ui)
    if ui.view.page_scroll then return "strip" end
    if not ui.paging:isDualPageEnabled() then return "single" end
    return ui.folyux.pairing:startsOdd() and "odd" or "even"
end

Actions.STYLES = {
    { "single", "Single page" },
    { "odd", "Double page:  1+2,  3+4,  5+6 …" },
    { "even", "Double page:  1,  2+3,  4+5 …" },
    { "strip", "Long strip" },
}

function Actions.setStyle(ui, style)
    local pairing = ui.folyux.pairing
    if style == Actions.style(ui) then return end
    if style == "strip" then
        if ui.paging:isDualPageEnabled() then ui:handleEvent(Event:new("SetPageMode", 1)) end
        if Actions.sideways() then Actions.rotate(ui) end
        return Actions.setDirection(ui, Pairing.chapter(ui) and "Scroll" or "Vertical")
    end
    if ui.view.page_scroll then Actions.setDirection(ui, pairing.paging.document_settings.dual_page_mode_rtl and "Rtl" or "Ltr") end
    local dual = ui.paging:isDualPageEnabled()
    if style == "single" then
        if dual then ui:handleEvent(Event:new("SetPageMode", 1)) end
        if Actions.sideways() then Actions.rotate(ui) end
        return
    end
    pairing:joinFrom(style == "odd")
    if not dual then Actions.twoPages(ui) end
end

function Actions.chooseStyle(ui, after)
    require("folyux_ui").choose("Reading style", Actions.STYLES, Actions.style(ui), function(style)
        Actions.setStyle(ui, style)
        if after then after() end
    end)
end

function Actions.nextChapter()
    local MangaReader = require("MangaReader")
    if MangaReader.on_end_of_book_callback then MangaReader.on_end_of_book_callback(true) end
end

-- Rakuyomi keeps its own settings in a file. Reading it does not need its engine.
function Actions.rakuyomiSetting(key)
    local f = io.open(DataStorage:getDataDir() .. "/rakuyomi/settings.json")
    if not f then return end
    local ok, all = pcall(require("rapidjson").decode, f:read("*a"))
    f:close()
    return ok and all and all[key] or nil
end

function Actions.setRakuyomiSetting(key, value)
    -- Its settings file can be there without Rakuyomi itself.
    local found, Backend = pcall(require, "Backend")
    if not found then return message(Build.noRakuyomi()) end
    Backend.getBackend()
    if not Backend.getInitialized() then return message("The manga engine did not start. Try again from Manga.") end
    local response = Backend.getSettings()
    if response.type ~= "ERROR" then
        response.body[key] = value
        response = Backend.setSettings(response.body)
    end
    if response.type == "ERROR" then message("Could not change this setting:\n" .. tostring(response.message)) end
end

-- The Manga page of the main window.
function Actions.mangaPage()
    local Home = require("folyux_home")
    local fm = Actions.fileManager()
    if Home.instance and not Home.instance.closed and Home.instance.ui == fm then return Home.instance:open("manga") end
    Home.show(fm, "manga")
end

-- Opens Rakuyomi's own library; "after" gets the library's window.
function Actions.library(after)
    local fm = Actions.fileManager()
    if fm then require("folyux_later").manga(fm) end
    if not fm or not fm.rakuyomi then return message(Build.noRakuyomi()) end
    fm.rakuyomi:openLibraryView()
    if not after then return end
    for i = #UIManager._window_stack, 1, -1 do
        local widget = UIManager._window_stack[i].widget
        if widget.searchMangas and widget.mangas then return after(widget) end
    end
end

-- Opens the chapter that was read last, connected to Rakuyomi, so that the next chapter follows.
function Actions.continueManga(last)
    require("folyux_later").manga(Actions.fileManager())
    local found, Backend = pcall(require, "Backend")
    if not found then
        Actions.mangaPage()
        return message(Build.noRakuyomi())
    end
    local ChapterListing = require("ChapterListing")
    local Trapper = require("ui/trapper")
    Backend.getBackend()
    if not Backend.getInitialized() then return Actions.library() end
    Trapper:wrap(function()
        local listed, settings = Backend.listCachedChapters(last.source_id, last.manga_id), Backend.getSettings()
        local chapters = listed.type ~= "ERROR" and settings.type ~= "ERROR" and listed.body or {}
        for _, chapter in ipairs(chapters) do
            if chapter.id == last.chapter_id then
                local back = Actions.mangaPage
                local listing = ChapterListing:new{
                    manga = {
                        id = last.manga_id, title = last.title or "", source = { id = last.source_id },
                        viewer = last.viewer, state_viewer = last.state_viewer,
                    },
                    chapter_sorting_mode = settings.body.chapter_sorting_mode,
                    on_return_callback = back,
                    covers_fullscreen = true,
                    preload_count = settings.body.preload_chapters,
                }
                listing.on_return_callback = back
                listing.chapters = chapters
                -- Only chapters in the languages chosen for this series follow each other.
                if chapter.lang then
                    listing.chapters = {}
                    for _, other in ipairs(chapters) do
                        if other.lang == chapter.lang then table.insert(listing.chapters, other) end
                    end
                end
                return listing:openChapterOnReader(chapter)
            end
        end
        logger.info("Folyux: last chapter not found, opening the library")
        Actions.library()
    end)
end

function Actions.searchBooks(text)
    local fm = Actions.fileManager()
    local searcher = fm.filesearcher
    local Class = require("apps/filemanager/filemanagerfilesearcher")
    Class.search_string = text
    Class.search_path = G_reader_settings:readSetting("home_dir") or require("device").home_dir or fm.file_chooser.path
    searcher.include_subfolders = true
    searcher.include_metadata = fm.coverbrowser ~= nil
    -- The apps' own files and downloaded chapters are not books.
    local plain = Class.isFileMatch
    local here = require("libs/libkoreader-lfs").currentdir()
    searcher.isFileMatch = function(self, filename, fullpath, ...)
        if util.stringStartsWith(fullpath, here .. "/") or fullpath:find("^/mnt/us/koreader/") or fullpath:find("^/mnt/us/folyux/")
            or fullpath:find("^/mnt/onboard/%.adds/") or fullpath:find("^/mnt/onboard/%.kobo/") then
            return false
        end
        return plain(self, filename, fullpath, ...)
    end
    require("ui/trapper"):wrap(function() searcher:doSearch() end)
end

return Actions
