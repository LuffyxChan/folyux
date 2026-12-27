-- The Library page of the main window: all books, as covers or as a list.
local Blitbuffer = require("ffi/blitbuffer")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local InputDialog = require("ui/widget/inputdialog")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local util = require("util")
local Index = require("folyux_index")
local Prefs = require("folyux_prefs")
local UI = require("folyux_ui")

local STATES = {
    { "all", "All" }, { "unread", "Unread" }, { "reading", "Reading" }, { "finished", "Finished" },
    { "next", "Read next" }, { "hold", "On hold" },
}
local ORDERS = {
    { "title", "Title" }, { "read", "Recently read" }, { "added", "Recently added" }, { "author", "Authors" }, { "series", "Series" },
}

local Library = { state = "all", page = 1 }
Library.__index = Library

function Library.new(window) return setmetatable({ window = window }, Library) end

local function label(list, value)
    for _, item in ipairs(list) do if item[1] == value then return item[2] end end
end

function Library.note(book)
    if book.status == "complete" then return "Finished" end
    if not book.status then return "New" end
    if book.status == "abandoned" then return "On hold" end
    return string.format("%d%%", math.floor((book.percent or 0) * 100 + 0.5))
end

function Library:items()
    local order = Prefs.get("library_order")
    local options = { state = self.state, order = order, text = self.text, author = self.author, series = self.series }
    local grouped = self.state ~= "next" and (order == "author" or order == "series") and not self.author and not self.series and not self.text
    if grouped then return Index.groups(order, options), true end
    return Index.list(options), false
end

function Library:header(width)
    local px = UI.px
    local title = self.author or self.series or self.text and ("“" .. self.text .. "”") or "Books"
    local tools = HorizontalGroup:new{}
    local function tool(id, icon, callback)
        local area = UI.tapArea(id, UI.icon(icon, 24), px(52), px(48), callback, true)
        self.window.cells[id] = area
        table.insert(tools, area)
    end
    tool("find", "search", function() self:ask() end)
    local list = Prefs.get("library_view") == "list"
    tool("view", list and "grid" or "list", function()
        Prefs.set("library_view", list and "covers" or "list")
        self.page = 1
        self.window:refresh()
    end)
    local room = width - tools:getSize().w - px(10)
    local left = UI.text(title, "bold", 26, room)
    if self.author or self.series or self.text then
        left = HorizontalGroup:new{ UI.text("‹ ", "serif", 26), UI.text(title, "bold", 26, room - px(24)) }
        left = UI.Tap:new{ callback = function() self:back() end, left }
        self.window.cells.back = left
    end
    return UI.between(width, left, tools)
end

-- "Read next" and "On hold" are only offered while they have a book.
function Library:states()
    local has = { next = #Index.nextBooks() > 0 }
    for _, book in ipairs(Index.load()) do
        if Index.state(book) == "hold" and not Index.isManga(book) then
            has.hold = true
            break
        end
    end
    local list = {}
    for _, state in ipairs(STATES) do
        local value = state[1]
        if value ~= "next" and value ~= "hold" or has[value] then
            list[#list + 1] = state
        elseif self.state == value then
            self.state, self.page = "all", 1
        end
    end
    return list
end

function Library:filters(width)
    local px = UI.px
    local states = self:states() -- before self.state is read: an emptied one falls back to "all"
    local row = UI.words(states, self.state, function(value)
        self.state, self.page = value, 1
        self.window:refresh()
    end, self.window.cells, "state_")
    local order = Prefs.get("library_order")
    local sort = UI.Tap:new{
        callback = function()
            self.dialog = UI.choose("Show books by", ORDERS, order, function(value)
                Prefs.set("library_order", value)
                self.author, self.series, self.page = nil, nil, 1
                self.window:refresh()
            end)
        end,
        VerticalGroup:new{ VerticalSpan:new{ width = px(9) }, UI.text(label(ORDERS, order) .. " ▾", "sans", 14), VerticalSpan:new{ width = px(11) } },
    }
    self.window.cells.order = sort
    return UI.between(width, row, sort)
end

local function asCover(book)
    return { file = book.file, title = Index.title(book), author = Index.author(book) }
end

function Library:grid(items, width, height)
    if #items == 0 then
        self.per_page = 1
        return UI.gap(0)
    end
    local page
    page, self.per_page = UI.coverGrid{
        window = self.window, width = width, height = height, items = items, page = self.page, id = "book",
        cover = asCover,
        lines = function(book) return { { Library.note(book), "sans", 12, UI.GRAY } } end,
        tap = function(book) self.window:read(book.file) end,
        hold = function(book) self:options(book) end,
    }
    return page
end

function Library:rows(items, width, height, first, grouped)
    local px = UI.px
    self.per_page = math.max(1, math.floor(height / px(grouped and 70 or 94)))
    local row_h = math.floor(height / self.per_page)
    local cover_h = row_h - px(14)
    local cover_w = math.floor(cover_h * 2 / 3)
    local page = VerticalGroup:new{ align = "left" }
    for i = first, math.min(#items, first + self.per_page - 1) do
        local item = items[i]
        local content, callback, hold
        if grouped then
            local count = #item.books == 1 and "1 book" or #item.books .. " books"
            content = UI.between(width, UI.text(item.name, "serif", 20, width - px(110)), UI.text(count .. "  ›", "sans", 14, nil, UI.GRAY))
            callback = function()
                self[Prefs.get("library_order")], self.page, self.group_page = item.name, 1, self.page
                self.window:refresh()
            end
        else
            local note = UI.text(Library.note(item), "sans", 14, nil, UI.GRAY)
            local text_w = width - cover_w - px(16) - px(80)
            local author, series = Index.author(item), Index.series(item)
            local text = UI.column("left",
                UI.text(Index.title(item), "bold", 18, text_w),
                (author or series) and UI.text(table.concat({ author or series, author and series or nil }, "  ·  "), "italic", 14, text_w, UI.GRAY),
                item.status == "reading" and UI.gap(5),
                item.status == "reading" and UI.Progress:new{ width = math.floor(text_w * 0.6), part = item.percent or 0 }
            )
            content = UI.between(width, HorizontalGroup:new{
                UI.center(cover_w, cover_h, UI.cover(asCover(item), cover_w, cover_h, self.window.wanted)), UI.space(16), text,
            }, note)
            callback = function() self.window:read(item.file) end
            hold = function() self:options(item) end
        end
        local cell = UI.Tap:new{ callback = callback, hold_callback = hold, UI.center(width, row_h - 1, content) }
        self.window.cells[(grouped and "group" or "book") .. i] = cell
        table.insert(page, cell)
        table.insert(page, UI.rule(width, 1, Blitbuffer.COLOR_LIGHT_GRAY))
    end
    return page
end

function Library:footer(width)
    local px, pages = UI.px, self.pages
    if pages < 2 then return UI.center(width, px(44), UI.gap(1)) end
    return UI.pager(width, self.page, pages, function(step) self:turn(step) end, self.window.cells)
end

function Library:turn(step)
    local page = math.max(1, math.min(self.pages or 1, self.page + step))
    if page == self.page then return end
    self.page = page
    self.window:refresh()
end

function Library:build(width, height)
    local px = UI.px
    local header, filters = self:header(width), self:filters(width)
    local body_h = height - header:getSize().h - filters:getSize().h - px(44) - px(12)
    local items, grouped = self:items()
    local list = grouped or Prefs.get("library_view") == "list"
    local body
    for _ = 1, 2 do -- the second time only if the last pages are gone
        local first = (self.page - 1) * (self.per_page or 0) + 1
        self.window.wanted = {}
        body = list and self:rows(items, width, body_h, first, grouped) or self:grid(items, width, body_h)
        self.pages = math.max(1, math.ceil(#items / self.per_page))
        if (self.page - 1) * self.per_page + 1 == first and self.page <= self.pages then break end
        self.page = math.min(self.page, self.pages)
        body:free()
    end
    if #items == 0 then
        local text = "No books here."
        if self.text then text = "Nothing found."
        elseif self.state == "all" and Prefs.get("library_order") == "series" then text = "None of your books belongs to a series."
        elseif self.state == "all" then text = "No books yet.\n\nCopy books to the “Books” folder and they appear here." end
        body = UI.center(width, body_h, UI.lines(text, "serif", 18, math.floor(width * 0.8), 6, "center"))
    end
    local rest = body_h - body:getSize().h
    return VerticalGroup:new{
        align = "left", header, filters, UI.gap(12), body, VerticalSpan:new{ width = math.max(0, rest) }, self:footer(width),
    }
end

-- Leaves an author, a series or a search. Returns false when there is nothing to leave.
function Library:back()
    if not (self.author or self.series or self.text) then return false end
    self.page = not self.text and self.group_page or 1
    self.author, self.series, self.text, self.group_page = nil, nil, nil, nil
    self.window:refresh()
    return true
end

function Library:ask()
    local dialog
    local function go(manga)
        return function()
            local text = util.trim(dialog:getInputText())
            if text == "" then return end
            UIManager:close(dialog)
            if manga then return self.window:searchManga(text) end
            self:search(text)
        end
    end
    dialog = InputDialog:new{
        title = "Search", input_hint = "Title, author or series",
        buttons = { {
            { text = "Cancel", id = "close", callback = function() UIManager:close(dialog) end },
            { text = "Manga", callback = go(true) },
            { text = "Books", is_enter_default = true, callback = go() },
        } },
    }
    self.window.search_dialog = dialog
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Library:search(text)
    self.author, self.series, self.state, self.text, self.page = nil, nil, "all", text, 1
    self.window.tab = "library"
    self.window:refresh("partial")
end

-- Holding a book.
function Library:options(book)
    local util_fm = require("apps/filemanager/filemanagerutil")
    local BookList = require("ui/widget/booklist")
    local dialog
    local function close() UIManager:close(dialog) end
    local function mark(status)
        return function()
            close()
            local settings = require("docsettings"):open(book.file)
            local summary = settings:readSetting("summary") or {}
            summary.status = status
            util_fm.saveSummary(settings, summary)
            BookList.resetBookInfoCache(book.file)
            Index.note(book.file, book.percent or 0, status)
            if status == "complete" then require("folyux_next").remove(book.file) end
            self.window:refresh()
            Index.update(function() self.window:refresh() end)
        end
    end
    local finished = book.status == "complete"
    local buttons = {
        { { text = "Read", callback = function() close() self.window:read(book.file) end } },
        { { text = finished and "Mark as reading" or "Mark as finished", callback = mark(finished and "reading" or "complete") } },
        { { text = "Details", callback = function()
            close()
            self.window.ui.bookinfo:show(book.file)
        end } },
        { { text = "Show in folder", callback = function()
            close()
            self.window:folders(book.file)
        end } },
    }
    local Next = require("folyux_next")
    local queued, at = Next.has(book.file), 2
    if queued or not finished then
        table.insert(buttons, at, { { text = queued and "Take off Read next" or "Read next", callback = function()
            close()
            Next.toggle(book.file)
            self.window:refresh()
        end } })
        at = at + 1
    end
    if book.status and not finished then
        local held = book.status == "abandoned"
        table.insert(buttons, at, { { text = held and "Continue reading" or "Put on hold", callback = mark(held and "reading" or "abandoned") } })
    end
    dialog = require("ui/widget/buttondialog"):new{ title = Index.title(book), title_align = "center", buttons = buttons }
    self.dialog = dialog
    UIManager:show(dialog)
end

return Library
