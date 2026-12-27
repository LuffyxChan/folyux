--[[--
The Manga page of the main window: the series in Rakuyomi, and comics in the "Manga" folder.

The list of the last time is shown at once. Rakuyomi's engine starts after that and brings the new one.
]]
local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local Persist = require("persist")
local UIManager = require("ui/uimanager")
local util = require("util")
local Actions = require("folyux_actions")
local Build = require("folyux_build")
local Index = require("folyux_index")
local UI = require("folyux_ui")

local Manga = { page = 1, state = "all" }
Manga.__index = Manga

local STATES = { { "all", "All" }, { "new", "New chapters" }, { "files", "Files" } }

function Manga.new(window) return setmetatable({ window = window }, Manga) end

local function store() return Persist:new{ path = DataStorage:getSettingsDir() .. "/folyux_manga.dat", codec = "luajit" } end

local function saved()
    if not Manga.series then
        local file = store()
        local ok, list = pcall(function() return file:exists() and file:load() end)
        Manga.series = ok and type(list) == "table" and list or {}
    end
    return Manga.series
end

-- The name of a series, for Rakuyomi's own release, which does not say it with a chapter. Ours does.
function Manga.title(source_id, manga_id)
    local function find(list)
        for _, series in ipairs(list) do
            if series.id == manga_id and series.source.id == source_id then return series.title end
        end
    end
    local title = find(saved())
    if title then return title end
    local response = require("Backend").getMangasInLibrary() -- added since the list was last shown
    return response.type ~= "ERROR" and find(response.body) or nil
end

local function number(value) return type(value) == "number" and value or tonumber(value) end

-- Only what this page and the chapter list need.
local function short(manga)
    local cover = type(manga.manga_cover) == "string" and manga.manga_cover:match("^file://(.*)$")
    return {
        id = manga.id, title = manga.title, source = { id = manga.source.id, name = manga.source.name },
        cover = cover and cover:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end) or nil,
        unread = number(manga.unread_chapters_count), last_read = number(manga.last_read),
        viewer = type(manga.viewer) == "string" and manga.viewer or nil, state_viewer = manga.state_viewer == true,
    }
end

-- Starts the engine if necessary. Returns whether it runs.
function Manga:connect()
    local fm = self.window.ui
    require("folyux_later").manga(fm)
    if not fm.rakuyomi then
        self.problem = Build.patched and "Rakuyomi is switched off. You can switch it on in Settings under Features." or Build.noRakuyomi()
        return false
    end
    local Backend = require("Backend")
    Backend.getBackend()
    if Backend.getInitialized() then
        self.problem = nil
        return true
    end
    self.problem = "The manga engine did not start."
    return false
end

-- Brings the list up to date, after the page is on the screen.
function Manga:fetch()
    if self.fetching then return end
    self.fetching = true
    UIManager:tickAfterNext(function()
        self.fetching = false
        if self.window.closed or self.window.tab ~= "manga" then return end
        if self:connect() then
            local response = require("Backend").getMangasInLibrary()
            if response.type == "ERROR" then
                self.problem = "The manga library could not be read:\n" .. tostring(response.message)
            else
                local list = {}
                for _, manga in ipairs(response.body) do list[#list + 1] = short(manga) end
                Manga.series = list
                pcall(function() store():save(list) end)
            end
        end
        self.known = true
        self.window:refreshIfChanged()
    end)
end

-- Rakuyomi's screens lie over this page. When it shows again, the list may have changed.
function Manga:painted()
    if not self.away then return end
    UIManager:nextTick(function()
        if not self.away or UIManager:getTopmostVisibleWidget() ~= self.window then return end
        self.away = false
        self:fetch()
    end)
end

local function back() Actions.mangaPage() end

function Manga:run(action)
    if not self:connect() then return self:failed() end
    self.away = true
    require("ui/trapper"):wrap(action)
end

function Manga:failed()
    if self.window.ui.rakuyomi then return self.window.ui.rakuyomi:showErrorDialog() end
    UI.message(self.problem)
end

function Manga:chapters(series)
    self:run(function() require("ChapterListing"):fetchAndShow(series, back, true) end)
end

function Manga:find(text)
    if not self:connect() then return self:failed() end
    require("ui/network/manager"):runWhenOnline(function()
        self:run(function() require("MangaSearchResults"):searchAndShow(text, nil, back) end)
    end)
end

-- One entry for each series and for each comic or folder of comics.
function Manga:items()
    local list, text = {}, self.text and util.stringLower(self.text)
    local function wanted(title) return not text or util.stringLower(title):find(text, 1, true) ~= nil end
    if self.folder then
        for _, book in ipairs(Index.comics()) do
            if book.group == self.folder then list[#list + 1] = { book = book, title = Index.title(book) } end
        end
        return list
    end
    if self.state ~= "files" then
        for _, series in ipairs(saved()) do
            if wanted(series.title) and (self.state ~= "new" or (series.unread or 0) > 0) then
                list[#list + 1] = { series = series, title = series.title, last = series.last_read or 0 }
            end
        end
    end
    if self.state ~= "new" then
        local groups = {}
        for _, book in ipairs(Index.comics()) do
            local title = book.group or Index.title(book)
            local entry = book.group and groups[book.group]
            if entry then
                entry.count, entry.last = entry.count + 1, math.max(entry.last, book.last or 0)
            elseif wanted(title) then
                entry = { book = book, title = title, last = book.last or 0, group = book.group, count = 1 }
                if book.group then groups[book.group] = entry end
                list[#list + 1] = entry
            end
        end
    end
    table.sort(list, function(a, b)
        if a.last ~= b.last then return a.last > b.last end
        return util.stringLower(a.title) < util.stringLower(b.title)
    end)
    return list
end

local function note(entry)
    if entry.series then
        local unread = entry.series.unread or 0
        return unread > 0 and unread .. " new" or entry.series.source.name or ""
    end
    if entry.group then return entry.count == 1 and "1 file" or entry.count .. " files" end
    return require("folyux_library").note(entry.book)
end

function Manga:open(entry)
    if entry.series then return self:chapters(entry.series) end
    if entry.group and not self.folder then
        self.folder, self.group_page, self.page = entry.group, self.page, 1
        return self.window:refresh()
    end
    self.window:read(entry.book.file)
end

function Manga:header(width)
    local px, title = UI.px, self.folder or self.text and "“" .. self.text .. "”" or "Manga"
    local tools = HorizontalGroup:new{}
    for _, tool in ipairs{ { "find", "search", function() self:ask() end }, { "more", "more", function() self:more() end } } do
        self.window.cells[tool[1]] = UI.tapArea(tool[1], UI.icon(tool[2], 24), px(52), px(48), tool[3], true)
        table.insert(tools, self.window.cells[tool[1]])
    end
    local room = width - tools:getSize().w - px(34)
    local left = UI.text(title, "bold", 26, room)
    if self.folder or self.text then
        left = UI.Tap:new{ callback = function() self:back() end, HorizontalGroup:new{ UI.text("‹ ", "serif", 26), left } }
        self.window.cells.back = left
    end
    return UI.between(width, left, tools)
end

function Manga:empty(width, height)
    local text, button = "Nothing here.", nil
    -- Without Rakuyomi, "Files" still says where comics go.
    if self.problem and #saved() == 0 and (Build.patched or self.state ~= "files") then
        text = self.problem
        button = { "Try again", function() self:fetch() end }
    elseif self.text then
        text = "Nothing found in your manga."
        button = { "Search online", function() self:find(self.text) end }
    elseif self.state == "new" then
        text = "No new chapters."
    elseif self.state == "files" then
        text = "Copy manga (CBZ, CBR) to the “Manga” folder and they appear here."
    elseif not self.known then
        text = "One moment…"
    else
        text = "No manga yet.\n\nSearch for a series. In the results, hold its name to add it."
        button = { "Search", function() self:ask() end }
    end
    local cell = button and UI.button("empty", button[1], UI.px(200), button[2])
    self.window.cells.empty = cell
    return UI.center(width, height, UI.column("center",
        UI.lines(text, "serif", 18, math.floor(width * 0.8), 7, "center"), cell and UI.gap(24), cell))
end

function Manga:build(width, height)
    local px, cells = UI.px, self.window.cells
    local header = self:header(width)
    local filters = not self.folder and UI.words(STATES, self.state, function(value)
        self.state, self.page = value, 1
        self.window:refresh()
    end, cells, "state_") or UI.gap(8)
    local body_h = height - header:getSize().h - filters:getSize().h - px(44) - px(12)
    local items = self:items()
    local body
    if #items == 0 then
        body, self.pages = self:empty(width, body_h), 1
    else
        for _ = 1, 2 do
            self.window.wanted = {}
            local per_page
            body, per_page = UI.coverGrid{
                window = self.window, width = width, height = body_h, items = items, page = self.page, id = "manga",
                cover = function(entry)
                    if entry.series then return { file = entry.series.cover, title = entry.title } end
                    return { file = entry.book.file, title = entry.title }
                end,
                lines = function(entry)
                    local new = entry.series and (entry.series.unread or 0) > 0
                    return { { entry.title, "serif", 13 }, { note(entry), new and "strong" or "sans", 12, not new and UI.GRAY or nil } }
                end,
                tap = function(entry) self:open(entry) end,
                hold = function(entry) self:options(entry) end,
            }
            self.per_page, self.pages = per_page, math.max(1, math.ceil(#items / per_page))
            if self.page <= self.pages then break end
            self.page = self.pages
        end
    end
    local rest = UI.center(width, math.max(0, body_h - body:getSize().h), UI.gap(0))
    local foot = self.pages > 1 and UI.pager(width, self.page, self.pages, function(step) self:turn(step) end, cells) or UI.gap(44)
    return UI.column("left", header, filters, UI.gap(12), body, rest, foot)
end

-- What the page says, to see whether it has to be drawn again.
function Manga:content()
    local parts = { tostring(self.known), tostring(self.problem) }
    for i, entry in ipairs(self:items()) do parts[i + 2] = entry.title .. "|" .. note(entry) .. "|" .. tostring(entry.series and entry.series.cover) end
    return table.concat(parts, "\n")
end

function Manga:turn(step)
    local page = math.max(1, math.min(self.pages or 1, self.page + step))
    if page == self.page then return end
    self.page = page
    self.window:refresh()
end

function Manga:back()
    if not (self.folder or self.text) then return false end
    self.page = self.folder and self.group_page or 1
    self.folder, self.text = nil, nil
    self.window:refresh()
    return true
end

function Manga:ask()
    local dialog
    local function go(online)
        return function()
            local text = util.trim(dialog:getInputText())
            if text == "" then return end
            UIManager:close(dialog)
            if online then return self:find(text) end
            self.text, self.folder, self.state, self.page = text, nil, "all", 1
            self.window:refresh()
        end
    end
    dialog = require("ui/widget/inputdialog"):new{
        title = "Search manga", input_hint = "Title",
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "My manga", callback = go() },
            { text = "Online", is_enter_default = true, callback = go(true) },
        } },
    }
    self.window.search_dialog = dialog
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

local function menu(title, rows)
    local dialog
    local buttons = {}
    for _, row in ipairs(rows) do
        buttons[#buttons + 1] = { { text = row[1], callback = function()
            UIManager:close(dialog)
            row[2]()
        end } }
    end
    dialog = require("ui/widget/buttondialog"):new{ title = title, title_align = "center", buttons = buttons }
    UIManager:show(dialog)
    return dialog
end

function Manga:more()
    self.dialog = menu("Manga", {
        { "Check for new chapters", function()
            require("ui/network/manager"):runWhenOnline(function()
                self.away = true
                Actions.library(function(library) library:refreshAllChapters() end)
            end)
        end },
        { "Sources", function() self:run(function() require("InstalledSourcesListing"):fetchAndShow(back) end) end },
        { "Rakuyomi's settings", function() self:run(function() require("Settings"):fetchAndShow(back) end) end },
        { "Rakuyomi's own library", function()
            self.away = true
            Actions.library()
        end },
    })
end

-- Holding a series or a comic.
function Manga:options(entry)
    if entry.book then
        if entry.group and not self.folder then return self:open(entry) end
        return require("folyux_library").options(self, entry.book)
    end
    local series, rows = entry.series, {}
    for _, last in ipairs(G_reader_settings:readSetting("folyux_recent_manga") or {}) do
        if last.manga_id == series.id and last.source_id == series.source.id then
            rows[1] = { "Continue: " .. (last.chapter or "last chapter"), function() Actions.continueManga(last) end }
        end
    end
    rows[#rows + 1] = { "Chapters", function() self:chapters(series) end }
    rows[#rows + 1] = { "Details", function() self:run(function() require("MangaInfoWidget"):fetchAndShow(series, back) end) end }
    rows[#rows + 1] = { "Remove from my manga", function()
        self.dialog = ConfirmBox:new{
            text = "Remove “" .. series.title .. "” from your manga?", ok_text = "Remove",
            ok_callback = function()
                if not self:connect() then return self:failed() end
                local response = require("Backend").removeMangaFromLibrary(series.source.id, series.id)
                if response.type == "ERROR" then return UI.message("It could not be removed:\n" .. tostring(response.message)) end
                self:fetch()
            end,
        }
        UIManager:show(self.dialog)
    end }
    self.dialog = menu(series.title, rows)
end

return Manga
