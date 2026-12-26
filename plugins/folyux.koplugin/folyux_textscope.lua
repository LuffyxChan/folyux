--[[--
Font, size, spacing, margins, weight and alignment: for all books, or for one.

KOReader keeps them for each book, and a long press makes one the default for books not opened yet.
Here a change counts for every book, unless "Only this book" is on for the book it was made in. The
shared values are KOReader's own defaults, so nothing is lost without Folyux.

A book that had a value of its own keeps it aside. It comes back with "Only this book".
In the settings file: folyux_text = { [name] = true }, the values that were changed for all books.
In a book's file: folyux_text = { only = true or nil, own = { [name] = value }, known = { [name] = true } }.
known: this value has followed the shared one before, so a difference is not the book's own.
]]
local Event = require("ui/event")
local util = require("util")

local Scope = {}

-- Names in KOReader's bottom menu, with the event that puts a new value to use.
local EVENTS = {
    font_size = "SetFontSize", line_spacing = "SetLineSpace", font_base_weight = "SetFontBaseWeight", font_gamma = "SetFontGamma",
    font_hinting = "SetFontHinting", font_kerning = "SetFontKerning", word_spacing = "SetWordSpacing", word_expansion = "SetWordExpansion",
    cjk_width_scaling = "SetCJKWidthScaling", h_page_margins = "SetPageHorizMargins", t_page_margin = "SetPageTopMargin",
    b_page_margin = "SetPageBottomMargin", sync_t_b_page_margins = "SyncPageTopBottomMargins",
}
local ALIGN = { "text_align_all_justify", "text_align_all_left", "text_align_most_justify", "text_align_most_left" }
local NAMES = { "font_face", "align" }
for name in pairs(EVENTS) do NAMES[#NAMES + 1] = name end
table.sort(NAMES)

local function copy(value) return type(value) == "table" and util.tableDeepCopy(value) or value end
local function same(a, b)
    if type(a) == "table" and type(b) == "table" then return util.tableEquals(a, b) end
    return a == b
end

local defaults
local function default(name)
    if name == "font_face" then return require("document/credocument").default_font end
    if not defaults then
        defaults = {}
        for _, panel in ipairs(require("ui/data/creoptions")) do
            for _, option in ipairs(panel.options) do defaults[option.name] = option.default_value end
        end
    end
    return defaults[name]
end

local function globalTweaks()
    return G_reader_settings:readSetting("style_tweaks") or util.tableDeepCopy(require("ui/data/css_tweaks").DEFAULT_GLOBAL_STYLE_TWEAKS)
end

-- Alignment is up to four of KOReader's style tweaks. As a value: the names of those that are on.
local function alignment(isOn)
    local on = {}
    for _, id in ipairs(ALIGN) do if isOn(id) then on[#on + 1] = id end end
    return table.concat(on, " ")
end

-- ── the value for all books ──
function Scope.shared(name)
    if name == "align" then
        local tweaks = globalTweaks()
        return alignment(function(id) return tweaks[id] end)
    end
    local value = G_reader_settings:readSetting(name == "font_face" and "cre_font" or "copt_" .. name)
    if value == nil then return default(name) end
    return value
end

local function share(name, value)
    if name == "align" then
        local tweaks = globalTweaks()
        for _, id in ipairs(ALIGN) do tweaks[id] = value:find(id, 1, true) and true or nil end
        G_reader_settings:saveSetting("style_tweaks", tweaks)
    else
        G_reader_settings:saveSetting(name == "font_face" and "cre_font" or "copt_" .. name, copy(value))
    end
    local changed = G_reader_settings:readSetting("folyux_text") or {}
    changed[name] = true
    G_reader_settings:saveSetting("folyux_text", changed)
end

-- ── the value in a book's file ──
local function inFile(doc_settings, name)
    if name ~= "align" then return doc_settings:readSetting(name == "font_face" and name or "copt_" .. name) end
    local tweaks, shared = doc_settings:readSetting("style_tweaks") or {}, globalTweaks()
    local any
    for _, id in ipairs(ALIGN) do any = any or tweaks[id] ~= nil end
    return any and alignment(function(id)
        if tweaks[id] ~= nil then return tweaks[id] end
        return shared[id]
    end) or nil
end

local function toFile(doc_settings, name, value)
    if name ~= "align" then return doc_settings:saveSetting(name == "font_face" and name or "copt_" .. name, copy(value)) end
    local tweaks = doc_settings:readSetting("style_tweaks")
    if not tweaks then return end
    for _, id in ipairs(ALIGN) do tweaks[id] = nil end -- then those for all books count
    doc_settings:saveSetting("style_tweaks", next(tweaks) and tweaks or nil)
end

-- ── the value in the open book ──
local function inBook(ui, name)
    if name == "font_face" then return ui.font.font_face end
    if name == "align" then return alignment(function(id) return (ui.styletweak:isTweakEnabled(id)) end) end
    return ui.document.configurable[name]
end

-- quiet: only note it, because the book is about to close.
local function toBook(ui, name, value, quiet)
    if same(inBook(ui, name), value) then return end
    if quiet and name ~= "align" then
        if name == "font_face" then ui.font.font_face = value else ui.document.configurable[name] = copy(value) end
    elseif name == "font_face" then ui:handleEvent(Event:new("SetFont", value))
    elseif name == "align" then
        local tweak = ui.styletweak
        for _, id in ipairs(ALIGN) do
            local on = value:find(id, 1, true) ~= nil
            tweak.doc_tweaks[id] = nil
            if on ~= (tweak.global_tweaks[id] == true) then tweak.doc_tweaks[id] = on end
        end
        if not quiet then tweak:updateCssText(true) end
    else
        value = copy(value)
        ui:handleEvent(Event:new("ConfigChange", name, value))
        ui:handleEvent(Event:new(EVENTS[name], name == "sync_t_b_page_margins" and value == 1 or name ~= "sync_t_b_page_margins" and value))
    end
end

-- Several changes, drawn once.
local function together(ui, change)
    ui:handleEvent(Event:new("BatchedUpdate"))
    change()
    ui:handleEvent(Event:new("BatchedUpdateDone"))
end

local function hasText(ui) return ui.document and ui.document.info and not ui.document.info.has_pages end

function Scope.onlyThisBook(ui)
    return (ui.doc_settings:readSetting("folyux_text") or {}).only == true
end

-- Before the book reads its settings.
function Scope.load(ui, doc_settings)
    if not hasText(ui) then return end
    local changed, book = G_reader_settings:readSetting("folyux_text"), doc_settings:readSetting("folyux_text") or {}
    if not changed or book.only then return end
    local own, known = book.own or {}, book.known or {}
    for name in pairs(changed) do
        local old, value = inFile(doc_settings, name), Scope.shared(name)
        if old ~= nil and not same(old, value) and not known[name] then own[name] = copy(old) end
        known[name] = true
        toFile(doc_settings, name, value)
    end
    doc_settings:saveSetting("folyux_text", { own = own, known = known })
end

-- Once the book is open: from here on, what differs was changed by the reader.
function Scope.start(ui)
    if not hasText(ui) then return end
    ui.folyux_text = {}
    for _, name in ipairs(NAMES) do ui.folyux_text[name] = copy(inBook(ui, name)) end
end

-- What was changed since, in Settings, the bottom menu, with a gesture or anything else.
function Scope.save(ui)
    local before = ui.folyux_text
    if not before then return end
    local only = Scope.onlyThisBook(ui)
    for _, name in ipairs(NAMES) do
        local now = inBook(ui, name)
        if not same(now, before[name]) then
            if not only then
                -- A value this book alone had is kept aside.
                local book = ui.doc_settings:readSetting("folyux_text") or {}
                book.own, book.known = book.own or {}, book.known or {}
                if not book.known[name] and not same(before[name], Scope.shared(name)) then book.own[name] = copy(before[name]) end
                book.known[name] = true
                ui.doc_settings:saveSetting("folyux_text", book)
                share(name, now)
                if name == "align" then
                    ui.styletweak.global_tweaks = G_reader_settings:readSetting("style_tweaks")
                    for _, id in ipairs(ALIGN) do ui.styletweak.doc_tweaks[id] = nil end
                    toFile(ui.doc_settings, name, now)
                end
            end
            before[name] = copy(now)
        end
    end
end

function Scope.setOnly(ui, only)
    Scope.save(ui)
    if only == Scope.onlyThisBook(ui) then return end
    local book = ui.doc_settings:readSetting("folyux_text") or {}
    if only then
        together(ui, function() for name, value in pairs(book.own or {}) do toBook(ui, name, value) end end)
        ui.doc_settings:saveSetting("folyux_text", { only = true })
    else
        local own, known = {}, {}
        together(ui, function()
            for name in pairs(G_reader_settings:readSetting("folyux_text") or {}) do
                known[name] = true
                local now, value = inBook(ui, name), Scope.shared(name)
                if not same(now, value) then
                    own[name] = copy(now)
                    toBook(ui, name, value)
                end
            end
        end)
        ui.doc_settings:saveSetting("folyux_text", { own = own, known = known })
    end
    Scope.start(ui)
end

-- ── for the pages of settings ──
-- Without a book, the value for all of them.
function Scope.get(ui, name)
    if hasText(ui) then return inBook(ui, name) end
    return Scope.shared(name)
end

-- values: { [name] = value }. closing: the book is about to close.
function Scope.set(ui, values, closing)
    if not hasText(ui) then
        for name, value in pairs(values) do share(name, value) end
        return
    end
    local function change() for name, value in pairs(values) do toBook(ui, name, value, closing) end end
    if closing then change() else together(ui, change) end
    Scope.save(ui)
end

return Scope
