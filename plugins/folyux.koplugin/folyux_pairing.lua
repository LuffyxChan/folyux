--[[--
Two-page view for comics, on top of Comic Reader.

- shows two pages when the screen is sideways, and shifts the pairing by one page when asked to
- shows pages that already hold two alone. Only pages that are about to be shown are looked at
]]

local Device = require("device")
local Event = require("ui/event")
local util = require("util")
local Prefs = require("folyux_prefs")
local Spreads = require("folyux_spreads")
local Screen = Device.screen

local COMICS = { cbz = true, cbr = true, cb7 = true, cbt = true }

local WIDE = 1.2 -- wider than high by this much: two pages in one

local Pairing = {}
Pairing.__index = Pairing

local function landscape() return Screen:getScreenMode() == "landscape" end

function Pairing.isComicFile(file)
    return file ~= nil and COMICS[(util.getFileNameSuffix(file) or ""):lower()] == true
end

function Pairing.isComic(ui)
    return ui.paging ~= nil and ui.paging.getDualPageBaseFromPage ~= nil
        and Pairing.isComicFile(ui.document and ui.document.file)
end

-- The Rakuyomi chapter on screen, if the book is one, and how Rakuyomi shows it.
function Pairing.chapter(ui)
    local MangaReader = package.loaded["MangaReader"]
    if MangaReader and MangaReader.is_showing and MangaReader.chapter and MangaReader.path == ui.document.file then
        return MangaReader.chapter, MangaReader.viewer
    end
end

-- The name a comic's series is remembered by. Outside Rakuyomi, a folder is a series.
function Pairing.seriesOf(ui)
    local chapter = Pairing.chapter(ui)
    if chapter then return chapter.source_id .. "/" .. chapter.manga_id end
    return (util.splitFilePathName(ui.document.file))
end

function Pairing.seriesSettings(name)
    return (G_reader_settings:readSetting("folyux_series") or {})[name]
end

function Pairing.saveSeries(name, values)
    local all = G_reader_settings:readSetting("folyux_series") or {}
    all[name] = all[name] or {}
    for key, value in pairs(values) do all[name][key] = value end
    G_reader_settings:saveSetting("folyux_series", all)
end

-- Rakuyomi's own reading direction for a series, when it has one.
function Pairing.rtlFromRakuyomi(viewer)
    local MangaViewer = rawget(_G, "MangaViewer")
    if not MangaViewer or not viewer then return end
    if viewer == MangaViewer.Ltr then return false end
    if viewer == MangaViewer.Rtl then return true end
end

function Pairing.attach(ui)
    local self = setmetatable({ ui = ui, paging = ui.paging }, Pairing)
    local paging, own = ui.paging, ui.paging.document_settings
    local chapter, viewer = Pairing.chapter(ui)
    self.managed = chapter ~= nil
    self.series = Pairing.seriesOf(ui)
    self.wide = ui.doc_settings:readSetting("folyux_wide") or {} -- page -> true, or false when it is not
    self.fixed = ui.doc_settings:readSetting("folyux_pairs_fixed") or {} -- see Spreads.plan
    local series = Pairing.seriesSettings(self.series) or {}
    own.dual_page_mode_rtl = series.rtl ~= false
    local rtl = Pairing.rtlFromRakuyomi(viewer)
    if rtl ~= nil then own.dual_page_mode_rtl = rtl end
    self.prior = series.cover == true
    self:rebuild()

    -- Comic Reader's idea of "which pages are shown together", replaced by our plan.
    paging.getDualPageBaseFromPage = function(_, page)
        self:check()
        return self:screenOf(page)[1]
    end
    paging.getDualPagePairFromBasePage = function(_, page, ordered)
        self:check()
        local screen = self:screenOf(page)
        if ordered and screen[2] then return { screen[2], screen[1] } end
        return { screen[1], screen[2] }
    end
    paging.getMaxDualPageBase = function()
        self:check()
        return self.screens[#self.screens][1]
    end
    paging.getPairBaseByRelativeMovement = function(_, diff)
        self:check()
        local index = self:indexOf(paging.current_pair_base) + diff
        local screen = self.screens[math.max(1, math.min(index, #self.screens))]
        -- Going back, the later page is the nearer one, should they turn out not to belong together.
        return self:screenOf(diff < 0 and screen[2] or screen[1])[1]
    end

    -- Its welcome message says that zooming is not possible, which is no longer true.
    if paging.reader_settings then paging.reader_settings.first_time_dual_page_mode = false end
    local last = Prefs.get("remember") and G_reader_settings:readSetting("folyux_manga")
    self.single = last and last.two_pages == false or false -- one page was chosen while sideways
    self.double = last and last.two_pages == true or false  -- or two
    self:enableSideways()
    if self:isDual() then paging:onRedrawCurrentPage() end
    if ui.view.page_scroll then self:fillWidth() end
    return self
end

-- A strip runs over the whole width. "fit" is what separate pages go back to.
function Pairing:fillWidth()
    local fit = self.ui.zooming.zoom_mode
    if fit == "page" or fit == "content" then
        self.fit = fit
        self.ui:handleEvent(Event:new("SetZoomMode", "pagewidth"))
    end
end

function Pairing:isDual() return self.paging:isDualPageEnabled() and true or false end

function Pairing:indexOf(page)
    return self.index[self:indexed(page)]
end

function Pairing:indexed(page) return math.max(1, math.min(page or 1, self.count)) end

-- The pages shown together with this one. Their size is needed for drawing them anyway.
function Pairing:screenOf(page)
    local screen = self.screens[self:indexOf(page)]
    local again = false
    for _, number in ipairs(screen) do
        if self.wide[number] == nil then
            local size = self.ui.document:getNativePageDimensions(number)
            self.wide[number] = size.w > size.h * WIDE
            again = again or self.wide[number]
        end
    end
    if not again then return screen end
    self.ui.doc_settings:saveSetting("folyux_wide", self.wide)
    self:rebuild()
    return self:screenOf(page)
end

function Pairing:rebuild()
    local own = self.paging.document_settings
    self.count = self.paging.number_of_pages
    self.screens, self.stretch = Spreads.plan(self.count, self.wide, self.prior, self.fixed)
    self.index = {}
    for i, screen in ipairs(self.screens) do
        for _, page in ipairs(screen) do self.index[page] = i end
    end
    -- Keep the switch in Comic Reader's menu true to what is shown, so that tapping it changes something.
    own.dual_page_mode_first_page_is_cover = self.count > 1 and #self.screens[1] == 1
    self.cover, self.rtl = own.dual_page_mode_first_page_is_cover, own.dual_page_mode_rtl
end

-- Notices when the user changed the pairing or the direction in a menu: that choice wins from then on.
function Pairing:check()
    local own = self.paging.document_settings
    if own.dual_page_mode_first_page_is_cover == self.cover and own.dual_page_mode_rtl == self.rtl then return end
    if own.dual_page_mode_first_page_is_cover ~= self.cover then
        self:fix(1, own.dual_page_mode_first_page_is_cover)
    end
    Pairing.saveSeries(self.series, { rtl = own.dual_page_mode_rtl })
    self:rebuild()
end

-- Remembers how a stretch of pages has to start. For the first one, the series follows.
function Pairing:fix(start, alone)
    self.fixed[start] = alone and "alone" or "pair"
    self.ui.doc_settings:saveSetting("folyux_pairs_fixed", self.fixed)
    if start == 1 then
        self.prior = alone
        Pairing.saveSeries(self.series, { cover = alone })
    end
end

function Pairing:redraw()
    self:check()
    if self:isDual() then self.paging:onRedrawCurrentPage() end
end

-- Whether pages are joined from an odd page (1+2, 3+4) or from an even one (2+3, 4+5), where the reader is.
function Pairing:startsOdd()
    self:check()
    local start = self.stretch[self:indexed(self.paging.current_page)]
    return (start % 2 == 1) == (self.fixed[start] ~= "alone" and not (self.fixed[start] == nil and start == 1 and self.prior))
end

function Pairing:joinFrom(odd)
    if self:startsOdd() ~= odd then self:shift() end
end

-- Moves the pairing by one page, for when a drawing is split. A wide page starts the
-- counting anew, so this acts on the pages since the last one.
function Pairing:shift()
    self:check()
    local start = self.stretch[self.paging.current_page]
    local odd = self:startsOdd()
    self:fix(start, (start % 2 == 1) == odd)
    -- Stay with the later page, which is where a split drawing begins. Shifting again returns.
    local from, last = self:screenOf(self.paging.current_page), self.shifted
    local to = last and last.shown == from[1] and last.from or from[#from]
    self:rebuild()
    if not self:isDual() then return end
    self.shifted = { from = from[1], shown = self:screenOf(to)[1] }
    self.ui:handleEvent(Event:new("GotoPage", to))
    self.paging:onRedrawCurrentPage()
end

-- Reading direction changed: "true" for right to left.
function Pairing:setRtl(rtl)
    self.paging.document_settings.dual_page_mode_rtl = rtl
    self:redraw()
end

function Pairing:enableSideways()
    if landscape() and not self:isDual() and not self.ui.view.page_scroll and not self.single
            and (self.double or Prefs.get("auto_two_page")) then
        self.ui:handleEvent(Event:new("SetPageMode", 2))
    end
end

function Pairing:onDualChanged(enabled)
    if enabled then
        self.single, self.double = false, true
    elseif landscape() and not self.ui.view.page_scroll then
        self.single, self.double = true, false
    end
end

-- Called after any rotation, ours or the user's.
function Pairing:onRotated(mode)
    if mode and mode % 2 == 1 then Prefs.set("sideways_mode", mode) end
    self:enableSideways()
end

function Pairing:close() self.closed = true end

return Pairing
