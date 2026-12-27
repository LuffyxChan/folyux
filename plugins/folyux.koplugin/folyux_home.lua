--[[--
Folyux's main window: a status line, one page, and the tabs at the bottom.

It lies over KOReader's file browser, which stays open underneath. The Home page is here, the
others are in folyux_library.lua and folyux_manga.lua.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputContainer = require("ui/widget/container/inputcontainer")
local TopContainer = require("ui/widget/container/topcontainer")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local datetime = require("datetime")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local Actions = require("folyux_actions")
local Covers = require("folyux_covers")
local Index = require("folyux_index")
local Library = require("folyux_library")
local Manga = require("folyux_manga")
local Prefs = require("folyux_prefs")
local Stats = require("folyux_stats")
local UI = require("folyux_ui")
local Screen = Device.screen

local TABS = { { "home", "Home" }, { "library", "Books" }, { "manga", "Manga" } }

local PARTS = { home = "", library = "library", manga = "manga" }

local Home = InputContainer:extend{
    name = "folyux_home",
    covers_fullscreen = true,
    ui = nil, -- the file manager, which stays open underneath
    tab = "home",
}

local function exists(file) return file and lfs.attributes(file, "mode") == "file" end
local function percent(part) return string.format("%d%%", math.floor(part * 100 + 0.5)) end

-- What was read lately, newest first: books and comics, and one entry for each manga series. Nothing else.
function Home:recent(count)
    local list = {}
    local mangas = G_reader_settings:readSetting("folyux_recent_manga")
    if not mangas then
        local last = G_reader_settings:readSetting("folyux_last_manga")
        mangas = last and { last } or {}
    end
    for _, manga in ipairs(mangas) do
        list[#list + 1] = {
            time = manga.time or 0, file = exists(manga.file) and manga.file or nil, title = manga.title or "Manga",
            note = manga.chapter, percent = manga.percent, manga = manga,
        }
    end
    local books = {}
    for _, book in ipairs(Index.load()) do books[book.file] = book end
    local found, isReading = 0, Index.readingTest()
    for _, item in ipairs(require("readhistory").hist) do
        if found >= count then break end
        if not item.file:find("/rakuyomi/", 1, true) and isReading(item.file) and exists(item.file) then
            found = found + 1
            local book = books[item.file] or { file = item.file }
            local info = require("ui/widget/booklist").getBookInfo(item.file) or {}
            list[#list + 1] = {
                time = item.time, file = item.file, title = Index.title(book), author = Index.author(book), series = Index.series(book),
                percent = info.percent_finished, pages = info.pages, finished = info.status == "complete",
            }
        end
    end
    table.sort(list, function(a, b) return a.time > b.time end)
    return list
end

local function opened(self, entry)
    if entry.manga then return Actions.continueManga(entry.manga) end
    self:read(entry.file)
end

function Home:statusBar(width)
    local px = UI.px
    local clock = UI.text(datetime.secondsToHour(os.time(), G_reader_settings:isTrue("twelve_hour_clock")), "sans", 13)
    local right = HorizontalGroup:new{}
    if require("ui/network/manager"):isWifiOn() then
        table.insert(right, UI.text("Wi-Fi", "sans", 13))
        table.insert(right, UI.space(14))
    end
    if Device:hasBattery() then table.insert(right, UI.text(Device:getPowerDevice():getCapacity() .. "%", "sans", 13)) end
    self.cells.menu = UI.tapArea("menu", UI.icon("settings", 24), px(50), px(44), function()
        self.menu = require("folyux_controls").open(self.ui, true)
    end, true)
    table.insert(right, self.cells.menu)
    local note = require("folyux_update").note()
    if note then
        self.cells.update = UI.tapArea("update", UI.text(note, "strong", 13), px(150), px(44), function() require("folyux_updatepage").open() end)
        clock = HorizontalGroup:new{ align = "center", clock, UI.space(8), self.cells.update }
    end
    return UI.between(width, clock, right)
end

function Home:tabBar(width)
    local px = UI.px
    local row, cell_w = HorizontalGroup:new{}, math.floor(width / #TABS)
    for _, tab in ipairs(TABS) do
        local id, name = tab[1], tab[2]
        local on = self.tab == id
        local cell = UI.Tap:new{
            id = "tab_" .. id,
            callback = function() self:open(id) end,
            VerticalGroup:new{
                UI.rule(cell_w, px(2), on and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE),
                UI.center(cell_w, px(58), VerticalGroup:new{ UI.icon(id, 26), UI.gap(1), UI.text(name, on and "strong" or "sans", 12, cell_w) }),
            },
        }
        self.cells["tab_" .. id] = cell
        table.insert(row, cell)
    end
    return VerticalGroup:new{ UI.rule(width), row }
end

-- The book or manga being read: a large cover, and what is known about it.
function Home:current(entry, width, height)
    local px = UI.px
    local cover_w = math.floor(math.min(height * 2 / 3, width * 0.46))
    local cover_h = math.floor(cover_w * 1.5)
    local text_w = width - cover_w - px(24)
    local cover = UI.cover(entry, cover_w, cover_h, self.wanted)
    local chapter = entry.note
    if entry.file then
        local last = G_reader_settings:readSetting("folyux_last_book")
        if not entry.manga and last and last.file == entry.file then chapter = last.chapter end
    end
    local progress = entry.percent and percent(entry.percent)
    if entry.finished then
        progress = "Finished"
    elseif entry.pages and not entry.manga and entry.percent then
        local settings = require("docsettings"):open(entry.file)
        local left = Stats.left(settings:readSetting("partial_md5_checksum"), entry.pages, entry.percent)
        if left and left >= 60 then progress = progress .. "  ·  " .. Stats.duration(left) .. " left" end
    end
    local go = function() opened(self, entry) end
    self.cells.continue = UI.button("continue", entry.finished and "Open" or "Continue", math.min(text_w, px(200)), go)
    self.cells.current = UI.Tap:new{ id = "current", callback = go, cover }
    local series_gap, series = entry.series and UI.gap(4), entry.series and UI.text(entry.series, "serif", 15, text_w, UI.GRAY)
    local text = UI.column("left",
        UI.lines(entry.title, "bold", 25, text_w, 4),
        entry.author and UI.gap(6), entry.author and UI.text(entry.author, "italic", 17, text_w),
        series_gap, series,
        chapter and UI.gap(18), chapter and UI.lines(chapter, "serif", 15, text_w, 2),
        entry.percent and UI.gap(12), entry.percent and UI.Progress:new{ width = text_w, part = entry.finished and 1 or entry.percent },
        progress and UI.gap(8), progress and UI.text(progress, "sans", 14, text_w),
        UI.gap(22), self.cells.continue
    )
    -- Sideways there may be no room for the series.
    if series and text:getSize().h > height then
        for i = #text, 1, -1 do
            if text[i] == series or text[i] == series_gap then table.remove(text, i) end
        end
        text:resetLayout()
        series:free()
    end
    return HorizontalGroup:new{ align = "center", self.cells.current, UI.space(24), text }
end

-- Today, the streak and the yearly goal.
function Home:strip(width)
    local px, stats = UI.px, Stats.short()
    local cell_w = math.floor((width - 2) / 3)
    local function cell(id, value, label, callback)
        self.cells[id] = UI.tapArea(id, VerticalGroup:new{
            UI.text(value, "serif", 20, cell_w - px(8)), UI.text(label, "sans", 12, cell_w - px(8), UI.GRAY),
        }, cell_w, px(66), callback)
        return self.cells[id]
    end
    local function calendar()
        self.stats = require("folyux_statspage").open(self.ui)
    end
    local line = function() return UI.rule(1, px(34)) end
    return VerticalGroup:new{
        UI.rule(width),
        HorizontalGroup:new{
            align = "center",
            cell("today", Stats.duration(stats.today), "read today", calendar), line(),
            cell("streak", stats.streak == 1 and "1 day" or stats.streak .. " days", "in a row", calendar), line(),
            cell("goal", stats.goal and stats.finished .. " of " .. stats.goal or tostring(stats.finished),
                stats.goal and "books in " .. stats.year or "books finished in " .. stats.year, function() self:setGoal() end),
        },
        UI.rule(width),
    }
end

function Home:setGoal()
    self.dialog = Stats.askGoal(function() self:refresh() end)
end

-- A row of covers: what was read lately, or the books of "Read next" (queued) when there are any.
function Home:shelf(entries, queued, width, height)
    local px = UI.px
    local gap, heading_h, text_h = px(16), px(40), px(56)
    local which = #queued > 0 and (Prefs.get("home_shelf") == "next" or #entries == 0) and "next" or "recent"
    if which == "next" then
        entries = {}
        for i, book in ipairs(queued) do
            entries[i] = { file = book.file, title = Index.title(book), author = Index.author(book), note = Library.note(book), book = book }
        end
    end
    self.cells.see_all = UI.Tap:new{ id = "see_all", callback = function()
        if which == "recent" then Prefs.set("library_order", "read") end
        self.library.author, self.library.series, self.library.text, self.library.page = nil, nil, nil, 1
        self.library.state = which == "next" and "next" or "all"
        self:open("library")
    end, UI.text("See all ›", "sans", 14) }
    local title
    if #queued == 0 then
        title = UI.text("Recent", "bold", 18)
    else
        title = UI.words({ { "recent", "Recent" }, { "next", "Read next" } }, which, function(value)
            Prefs.set("home_shelf", value)
            self:refresh()
        end, self.cells, "shelf_")
    end
    local heading = UI.center(width, heading_h, UI.between(width, title, self.cells.see_all))
    local columns = math.max(3, math.min(4, math.floor((width + gap) / px(120))))
    local cover_w = math.floor(math.min((width - (columns - 1) * gap) / columns, (height - heading_h - text_h) * 2 / 3))
    local cover_h = math.floor(cover_w * 1.5)
    local row = HorizontalGroup:new{ align = "top" }
    for i = 1, columns do
        local entry = entries[i]
        if not entry then break end
        local note = entry.finished and "Finished" or entry.note or entry.percent and percent(entry.percent) or "New"
        local cell = UI.Tap:new{
            id = which .. i,
            callback = function() opened(self, entry) end,
            hold_callback = entry.book and function() self.library:options(entry.book) end,
            VerticalGroup:new{
                align = "left", UI.cover(entry, cover_w, cover_h, self.wanted), UI.gap(5),
                UI.text(entry.title, "serif", 13, cover_w), UI.text(note, "sans", 12, cover_w, UI.GRAY),
            },
        }
        self.cells[which .. i] = cell
        if i > 1 then table.insert(row, HorizontalSpan:new{ width = gap }) end
        table.insert(row, cell)
    end
    return VerticalGroup:new{ align = "left", heading, row }
end

function Home:welcome(width, height)
    self.cells.continue = UI.button("continue", "Open your books", UI.px(220), function() self:open("library") end)
    return UI.center(width, height, UI.column("center",
        UI.icon("logo", 96), UI.gap(12), UI.text("Folyux", "bold", 34), UI.gap(10),
        UI.lines("Books and manga you read appear here.", "serif", 18, math.floor(width * 0.8), 3, "center"), UI.gap(24), self.cells.continue))
end

function Home:homePage(width, height)
    local px, list = UI.px, self:recent(8)
    local entry = table.remove(list, 1)
    local queued = Index.nextBooks()
    local has_shelf = #list > 0 or #queued > 0
    local strip
    if width > height then -- sideways: two halves
        local half = math.floor((width - px(40)) / 2)
        strip = self:strip(half)
        local left = entry and self:current(entry, half, height - px(20)) or self:welcome(half, height)
        return HorizontalGroup:new{
            align = "top",
            UI.center(half, height, left), UI.space(40),
            UI.center(half, height, UI.column("left", strip, UI.gap(14),
                has_shelf and self:shelf(list, queued, half, height - strip:getSize().h - px(34)))),
        }
    end
    strip = self:strip(width)
    local shelf = has_shelf and self:shelf(list, queued, width, height)
    local top_h = height - strip:getSize().h - (shelf and shelf:getSize().h + px(22) or 0)
    local top = entry and self:current(entry, width, math.min(top_h - px(24), px(420))) or self:welcome(width, math.min(top_h, px(420)))
    return UI.column("left", UI.center(width, shelf and top_h or math.min(top_h, px(470)), top), strip, shelf and UI.gap(12), shelf)
end

function Home:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.library = self.library or Library.new(self)
    self.manga = self.manga or Manga.new(self)
    self.cells, self.wanted = {}, {}
    if not self.ges_events or not self.ges_events.Swipe then
        self.ges_events = { Swipe = { GestureRange:new{ ges = "swipe", range = function() return self.dimen end } } }
    end
    local margin = UI.px(26)
    local width = self.dimen.w - 2 * margin
    local status, tabs = self:statusBar(width), self:tabBar(self.dimen.w)
    local height = self.dimen.h - status:getSize().h - tabs:getSize().h
    local part = self:part()
    local page = part and part:build(width, height) or self:homePage(width, height)
    self[1] = FrameContainer:new{
        width = self.dimen.w, height = self.dimen.h, bordersize = 0, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            HorizontalGroup:new{ HorizontalSpan:new{ width = margin }, status },
            HorizontalGroup:new{ HorizontalSpan:new{ width = margin }, TopContainer:new{ dimen = Geom:new{ w = width, h = height }, page } },
            tabs,
        },
    }
    self.drawn = self:content()
    if #self.wanted > 0 then Covers.request(self.wanted, function() self:refresh() end) end
end

-- The page of the open tab, when it is not the Home page.
function Home:part() return self[PARTS[self.tab]] end

function Home:paintTo(...)
    InputContainer.paintTo(self, ...)
    if self.tab == "manga" then self.manga:painted() end
end

-- Draws the page again when something changed.
function Home:refresh(mode)
    if self.closed then return end
    self:free()
    self:init()
    UIManager:setDirty(self, mode or "ui")
end

-- What this page says about books. The screen is only drawn again when that is different.
function Home:content()
    local parts = {}
    if self.tab == "library" then
        local items, first = self.library:items(), (self.library.page - 1) * (self.library.per_page or 1)
        parts[1] = #items
        for i = first + 1, first + (self.library.per_page or 1) do
            local item = items[i]
            if not item then break end
            parts[#parts + 1] = item.name and item.name .. #item.books
                or table.concat({ item.file, Index.title(item), item.authors or "", item.series or "", Library.note(item) }, "|")
        end
    elseif self:part() then
        return self:part():content()
    else
        for i, entry in ipairs(self:recent(8)) do
            if i > 5 then break end
            parts[i] = table.concat({ entry.title, entry.author or "", i == 1 and entry.series or "", entry.percent or "", tostring(entry.finished) }, "|")
        end
        parts[#parts + 1] = Prefs.get("home_shelf")
        for _, book in ipairs(Index.nextBooks()) do
            parts[#parts + 1] = table.concat({ book.file, Index.title(book), Library.note(book) }, "|")
        end
        parts[#parts + 1] = Index.finishedIn(os.date("*t").year)
    end
    return table.concat(parts, "\n")
end

function Home:refreshIfChanged()
    if not self.closed and self:content() ~= self.drawn then self:refresh() end
end

function Home:open(tab)
    if tab == self.tab and self:part() and self:part():back() then return end
    self.tab = tab
    self:refresh("partial")
    if tab == "manga" then self.manga:fetch() end
end

function Home:onSwipe(_, ges)
    if ges.direction == "south" then
        self.menu = require("folyux_controls").open(self.ui, true)
    elseif self:part() and (ges.direction == "west" or ges.direction == "east") then
        self:part():turn(ges.direction == "west" and 1 or -1)
    end
    return true
end

function Home:read(file)
    require("apps/filemanager/filemanagerutil").openFile(self.ui, file)
end

-- KOReader's file browser, at a file or at the books.
function Home:folders(file)
    require("folyux_later").all()
    local chooser = self.ui.file_chooser
    local path = file and util.splitFilePathName(file) or G_reader_settings:readSetting("home_dir") or Index.folders()[1]
    if path and lfs.attributes(path, "mode") == "directory" then chooser:changeToPath(path, file) end
    self:close()
end

function Home:searchManga(text)
    self:open("manga")
    self.manga:find(text)
end

function Home:onShow()
    Index.update(function() self:refreshIfChanged() end)
    if self.tab == "manga" then self.manga:fetch() end
    -- The clock moves on without a flash.
    self.tick = function()
        self:refresh()
        UIManager:scheduleIn(61 - tonumber(os.date("%S")), self.tick)
    end
    UIManager:scheduleIn(61 - tonumber(os.date("%S")), self.tick)
end

function Home:close()
    if self.closed then return end
    UIManager:close(self, "full")
end

function Home:onCloseWidget()
    self.closed = true
    if self.tick then UIManager:unschedule(self.tick) end
    if Home.instance == self then Home.instance = nil end
end

-- A book is about to open: it takes the place of the file manager and of this screen.
function Home:onShowingReader() self:close() end
Home.onSetupShowReader = Home.onShowingReader

function Home:onScreenResize() self:refresh() end

function Home.show(ui, tab)
    if not ui then return end
    if Home.instance then Home.instance:close() end
    Home.instance = Home:new{ ui = ui, tab = tab }
    UIManager:show(Home.instance, "full")
    require("folyux_update").daily(10)
    return Home.instance
end

UI.followScreen(Home)

return Home
