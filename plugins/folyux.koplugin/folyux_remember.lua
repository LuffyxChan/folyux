--[[--
Carries the way manga is shown from one chapter to the next.

Every chapter is a file of its own, and KOReader keeps view settings per file. So the last used ones
are noted when a chapter is saved, and put in place just before the next one reads its settings.
Reading direction and page pairing differ between series and are kept for each of them.
]]

local ReaderPaging = require("apps/reader/modules/readerpaging")
local Screen = require("device").screen
local util = require("util")
local Pairing = require("folyux_pairing")
local Prefs = require("folyux_prefs")

local Remember = {}

-- Names in KOReader's bottom menu. Values that only fit one page or one file are left out.
local KEYS = {
    "page_margin", "auto_straighten", "contrast", "saturation", "white_threshold", "background_cleanup",
    "hw_dithering", "sw_dithering", "quality",
}

function Remember.last() return G_reader_settings:readSetting("folyux_manga") end

function Remember.forget() G_reader_settings:delSetting("folyux_manga") end

-- Before the chapter reads its settings.
function Remember.load(ui, doc_settings)
    if not Pairing.isComic(ui) then return end
    -- Comic Reader hands the same table of defaults to every book, so one chapter's choices would
    -- leak into the next. Give this one its own copy.
    local paging = util.tableDeepCopy(doc_settings:readSetting("paging") or ReaderPaging.default_document_settings)
    local last = Prefs.get("remember") and Remember.last()
    if last then
        for key, value in pairs(last.kopt) do doc_settings:saveSetting("kopt_" .. key, value) end
        doc_settings:delSetting("zoom_mode") -- would win over the two values it is made of
    end
    -- Not yet: two pages cannot be drawn in scroll view, and the view is not settled at this point.
    -- Pairing turns them on once it is.
    paging.dual_page_mode = false
    doc_settings:saveSetting("paging", paging)
    -- Tells Rakuyomi not to put its own margins, crop and page fit over these.
    ui.folyux_keep_view = last ~= nil and last ~= false or doc_settings:has("kopt_trim_page")

    if not Pairing.chapter(ui) then
        -- Rakuyomi keeps the direction and page or scroll view of its own series. For other comics, a folder is a series.
        local series = Pairing.seriesSettings(Pairing.seriesOf(ui))
        if series and series.inverse ~= nil then doc_settings:saveSetting("inverse_reading_order", series.inverse) end
        if last and last.page_scroll then doc_settings:saveSetting("kopt_page_scroll", last.page_scroll) end
    end
end

-- While the chapter is still open.
function Remember.save(ui, pairing)
    if not Pairing.isComic(ui) then return end
    local now = ui.document.configurable
    -- As it was when the chapter opened: by now, Rakuyomi may already have moved on to the next one.
    local managed = Pairing.chapter(ui) or pairing and pairing.managed

    if not managed then
        local name = Pairing.seriesOf(ui)
        local known = (Pairing.seriesSettings(name) or {}).inverse
        local inverse = ui.view.inverse_reading_order == true
        if inverse ~= (known == true) then Pairing.saveSeries(name, { inverse = inverse }) end
    end

    if not Prefs.get("remember") then return end
    local last = Remember.last() or { kopt = {} }
    local kopt = last.kopt
    if not managed then last.page_scroll = now.page_scroll end
    for _, key in ipairs(KEYS) do kopt[key] = now[key] end
    -- A crop drawn by hand belongs to its page: keep what was used before it.
    if now.trim_page == 1 or now.trim_page == 3 then kopt.trim_page = now.trim_page end
    -- The same for free zooming: only "page" and "content" fit any page. A strip has its own width.
    if ui.view.page_scroll then -- nothing to note
    elseif now.zoom_mode_genus == 3 or now.zoom_mode_genus == 4 then
        kopt.zoom_mode_genus, kopt.zoom_mode_type = now.zoom_mode_genus, now.zoom_mode_type
    end
    if not G_reader_settings:isTrue("lock_rotation") then
        kopt.rotation_mode = Screen:getRotationMode()
    end
    if Screen:getScreenMode() == "landscape" and not ui.view.page_scroll then
        last.two_pages = ui.paging:isDualPageEnabled() and true or false
    end
    G_reader_settings:saveSetting("folyux_manga", last)
end

return Remember
