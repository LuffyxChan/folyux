--[[--
Highlights and notes: of the open book, or of all books. And the short menu for selected text.
]]
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local Device = require("device")
local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local Index = require("folyux_index")
local Page = require("folyux_page")
local Prefs = require("folyux_prefs")
local UI = require("folyux_ui")

local Highlights = Page:extend{ name = "folyux_highlights", ui = nil, kind = "all" }

local KINDS = { { "all", "All" }, { "highlight", "Highlights" }, { "note", "Notes" }, { "bookmark", "Bookmarks" } }

local function kindOf(item)
    return not item.drawer and "bookmark" or item.note and item.note ~= "" and "note" or "highlight"
end

-- Of a highlight, when labels are switched on. nil for a deleted one.
local function labelName(item)
    if item.folyux_label and Prefs.get("highlight_labels") then return require("folyux_labels").name(item.folyux_label) end
end

-- Of the open book: the live list, so that changes show at once.
local function ofOpenBook(ui)
    local list, file = {}, ui.document.file
    for i, item in ipairs(ui.annotation.annotations) do
        list[i] = { item = item, index = i, file = file, book = ui.doc_props and ui.doc_props.display_title or "", author = ui.doc_props and ui.doc_props.authors }
    end
    return list
end

local function ofBook(file, title, author, list)
    local DocSettings = require("docsettings")
    if not DocSettings:hasSidecarFile(file) then return end
    local ok, settings = pcall(function() return DocSettings:open(file) end)
    if not ok then return end
    for _, item in ipairs(settings:readSetting("annotations") or {}) do
        list[#list + 1] = { item = item, file = file, book = title, author = author }
    end
end

-- Of all books, a few at a time, so that the page reacts while it is filled.
function Highlights:collect()
    local files, seen = {}, {}
    for _, book in ipairs(Index.load()) do
        if book.status and not seen[book.file] then
            seen[book.file] = true
            files[#files + 1] = { book.file, Index.title(book), Index.author(book) }
        end
    end
    local isReading = Index.readingTest()
    for _, item in ipairs(require("readhistory").hist) do
        if not seen[item.file] and isReading(item.file) and lfs.attributes(item.file, "mode") == "file" and not item.file:find("/rakuyomi/", 1, true) then
            seen[item.file] = true
            files[#files + 1] = { item.file, Index.title{ file = item.file } }
        end
    end
    self.found, self.busy = {}, true
    local at = 0
    local function step()
        if self.closed then return end
        for _ = 1, 5 do
            at = at + 1
            if not files[at] then break end
            ofBook(files[at][1], files[at][2], files[at][3], self.found)
        end
        if at < #files then return UIManager:nextTick(step) end
        self.busy = false
        table.sort(self.found, function(a, b) return (a.item.datetime or "") > (b.item.datetime or "") end)
        self:refresh()
    end
    UIManager:nextTick(step)
end

function Highlights:items()
    local list = {}
    for _, entry in ipairs(self.ui.document and ofOpenBook(self.ui) or self.found or {}) do
        local item = entry.item
        local match = self.kind == "all" or self.kind == kindOf(item)
        if match and self.label then match = item.folyux_label == self.label end
        if match and self.search then
            local text = util.stringLower((item.text or "") .. " " .. (item.note or "") .. " " .. entry.book .. " " .. (labelName(item) or ""))
            match = text:find(util.stringLower(self.search), 1, true) ~= nil
        end
        if match then list[#list + 1] = entry end
    end
    return list
end

local function whereOf(entry, with_book)
    local item = entry.item
    local parts = { labelName(item) }
    if with_book then parts[#parts + 1] = entry.book end
    if item.chapter and item.chapter ~= "" then parts[#parts + 1] = item.chapter end
    local page = item.pageref or item.pageno or type(item.page) == "number" and item.page
    if page then parts[#parts + 1] = "page " .. page end
    return table.concat(parts, "  ·  ")
end

function Highlights:row(entry, width, height)
    local px, item = UI.px, entry.item
    local kind = kindOf(item)
    local text = item.text and item.text ~= "" and item.text or "Bookmark"
    if kind == "bookmark" then text = "Bookmark" .. (item.chapter and item.chapter ~= "" and ": " .. item.chapter or "") end
    local note = kind == "note"
    return UI.Tap:new{
        callback = function() self:go(entry) end,
        hold_callback = function() self:options(entry) end,
        UI.column("left",
            UI.center(width, height - 1, require("ui/widget/container/leftcontainer"):new{
                dimen = require("ui/geometry"):new{ w = width, h = height - 1 },
                UI.column("left",
                    UI.lines(kind == "bookmark" and text or "“" .. text .. "”", "serif", 16, width, note and 2 or 3),
                    note and UI.gap(3), note and UI.lines(item.note, "italic", 15, width, 1),
                    UI.gap(4), UI.text(whereOf(entry, not self.ui.document), "sans", 12, width, UI.GRAY)
                ),
            }),
            UI.rule(width, 1, Blitbuffer.COLOR_LIGHT_GRAY)
        ),
    }
end

function Highlights:tools()
    return {
        { "find", "search", function() self:ask() end },
        { "export", "folder", function() self:export() end },
    }
end

-- "Label ▾" at the right of the kinds, once there are labels of one's own.
function Highlights:filter(words, width)
    local Labels = Prefs.get("highlight_labels") and require("folyux_labels")
    local name = Labels and self.label and Labels.name(self.label)
    if not name then self.label = nil end -- deleted or switched off meanwhile
    if not Labels or #Labels.list() == 0 then return words end
    local px = UI.px
    local text = UI.text((name or "Label") .. " ▾", name and "strong" or "sans", 14, width - words:getSize().w, not name and UI.GRAY or nil)
    local area = UI.Tap:new{
        callback = function() self:chooseLabel() end,
        UI.column("right", UI.gap(9), text, UI.gap(3),
            UI.rule(text:getSize().w, px(2), name and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE), UI.gap(6)),
    }
    self.cells.label = area
    return UI.between(width, words, area)
end

function Highlights:chooseLabel()
    local choices = { { false, "All labels" } }
    for _, label in ipairs(require("folyux_labels").list()) do choices[#choices + 1] = { label.id, label.name } end
    self.dialog = UI.choose("Show the highlights with", choices, self.label or false, function(id)
        self.label, self.page = id or nil, 1
        self:refresh()
    end)
end

function Highlights:build(width, height)
    local words = UI.words(KINDS, self.kind, function(value)
        self.kind, self.page = value, 1
        self:refresh()
    end, self.cells, "kind_")
    words = self:filter(words, width)
    local items = self:items()
    self.shown = items
    local rest = height - words:getSize().h - UI.px(6)
    local body
    if #items == 0 then
        local text = self.busy and "Looking through your books…" or (self.search or self.label or self.kind ~= "all") and "Nothing found."
            or "Nothing highlighted yet.\n\nHold a word in a book and slide to select text."
        body = UI.center(width, math.floor(rest * 0.8), UI.lines(text, "serif", 18, math.floor(width * 0.8), 6, "center"))
    else
        body = self:list(width, rest, #items, UI.px(118), function(i)
            local cell = self:row(items[i], width, UI.px(118))
            self.cells["item" .. i] = cell
            return cell
        end)
    end
    return UI.column("left", words, UI.gap(6), body)
end

function Highlights:go(entry)
    local item, ui = entry.item, self.ui
    if ui.document then
        self:closeAll()
        if ui.link then ui.link:addCurrentLocationToStack() end
        return ui.bookmark:gotoBookmark(item.page, item.pos0)
    end
    self:closeAll()
    local ReaderUI = require("apps/reader/readerui")
    ReaderUI:showReader(entry.file, nil, nil, nil, function(reader)
        reader.bookmark:gotoBookmark(item.page, item.pos0)
    end)
end

function Highlights:options(entry)
    local dialog
    local function row(text, action)
        return { { text = text, callback = function()
            UIManager:close(dialog)
            action()
        end } }
    end
    local buttons = { row(self.ui.document and "Go there" or "Open the book there", function() self:go(entry) end) }
    if entry.item.text and Device:hasClipboard() then
        buttons[#buttons + 1] = row("Copy the text", function() Device.input.setClipboardText(entry.item.text) end)
    end
    if entry.index then -- only in the open book, where KOReader keeps the list up to date
        if entry.item.drawer then
            buttons[#buttons + 1] = row(entry.item.note and "Edit the note" or "Add a note", function()
                self.ui.bookmark:setBookmarkNote(entry.index, not entry.item.note, nil, function() self:refresh() end)
            end)
        end
        if entry.item.drawer and Prefs.get("highlight_labels") then
            buttons[#buttons + 1] = row("Label", function() self:relabel(entry.item) end)
        end
        buttons[#buttons + 1] = row("Delete", function()
            if entry.item.drawer then self.ui.highlight:deleteHighlight(entry.index) else self.ui.bookmark:removeItemByIndex(entry.index) end
            self:refresh()
        end)
    end
    dialog = ButtonDialog:new{ title = util.trim((entry.item.text or "Bookmark"):sub(1, 120)), title_align = "center", buttons = buttons }
    self.dialog = dialog
    UIManager:show(dialog)
end

function Highlights:relabel(item)
    local Labels = require("folyux_labels")
    Labels.pick{
        current = Labels.name(item.folyux_label) and item.folyux_label or 0,
        show = function(dialog) self.dialog = dialog end,
        done = function(id)
            item.folyux_label = id
            self.ui:handleEvent(Event:new("AnnotationsModified", { item })) -- KOReader notes when it was changed
            self:refresh()
        end,
    }
end

-- One text file for each book, in a folder that is easy to find from a computer.
function Highlights:export()
    local books, order = {}, {}
    for _, entry in ipairs(self.shown or {}) do
        if kindOf(entry.item) ~= "bookmark" then
            if not books[entry.file] then
                books[entry.file] = {}
                order[#order + 1] = entry.file
            end
            table.insert(books[entry.file], entry)
        end
    end
    if #order == 0 then return UI.message("There is nothing to save yet.") end
    local folder = Index.base() .. "/Notes"
    util.makePath(folder)
    local saved = 0
    for _, file in ipairs(order) do
        local list = books[file]
        table.sort(list, function(a, b)
            local x, y = a.item.pageno or 0, b.item.pageno or 0
            if x ~= y then return x < y end
            return (a.item.datetime or "") < (b.item.datetime or "")
        end)
        local out = { "# " .. list[1].book }
        if list[1].author then out[#out + 1] = (list[1].author:gsub("\n", ", ")) end
        for _, entry in ipairs(list) do
            out[#out + 1] = ""
            out[#out + 1] = "> " .. (entry.item.text or ""):gsub("\n", "\n> ")
            if entry.item.note then out[#out + 1] = "\n" .. entry.item.note end
            out[#out + 1] = "\n_" .. whereOf(entry) .. (entry.item.datetime and "  ·  " .. entry.item.datetime:sub(1, 10) or "") .. "_"
        end
        local name = util.getSafeFilename(list[1].book, nil, 120)
        if util.writeToFile(table.concat(out, "\n") .. "\n", folder .. "/" .. name .. ".md", true) then saved = saved + 1 end
    end
    if saved == 0 then return UI.message("The notes could not be saved.") end
    UI.message(string.format("Saved %s in the “Notes” folder.\nConnect the " .. require("folyux_build").device .. " to a computer to copy %s.",
        saved == 1 and "the notes of one book" or "the notes of " .. saved .. " books", saved == 1 and "the file" or "them"))
end

function Highlights:ask()
    local dialog
    dialog = require("ui/widget/inputdialog"):new{
        title = "Find in highlights and notes", input = self.search,
        buttons = { {
            { text = self.search and "Show all" or "Cancel", id = "close", callback = function()
                UIManager:close(dialog)
                self.search = nil
                self:refresh()
            end },
            { text = "Find", is_enter_default = true, callback = function()
                local text = util.trim(dialog:getInputText())
                UIManager:close(dialog)
                self.search, self.page = text ~= "" and text or nil, 1
                self:refresh()
            end },
        } },
    }
    self.dialog = dialog
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function Highlights.open(ui)
    return Page.show(Highlights, { ui = ui, title = ui.document and "Notes" or "All notes", opened = not ui.document and Highlights.collect or nil })
end

-- Next to the text, unless another place was chosen in KOReader's menu.
local function beside(module, dialog)
    local key = "highlight_dialog_position"
    local chosen = G_reader_settings:has(key)
    if not chosen then G_reader_settings:saveSetting(key, "gesture") end
    local where, down = module:_getDialogAnchor(dialog)
    if not chosen then G_reader_settings:delSetting(key) end
    return where, down
end

-- With labels switched on, the label is asked for first. Then it is saved as always.
local function highlightWithLabel(module, width)
    UIManager:close(module.highlight_dialog)
    require("folyux_labels").pick{
        width = width,
        anchor = function(dialog) return beside(module, dialog) end,
        show = function(dialog) module.highlight_dialog = dialog end,
        cancel = function() if module.hold_pos then module:clear() end end,
        done = function(id)
            module:showHighlightPrompt(id and function(index) module.ui.annotation.annotations[index].folyux_label = id end)
        end,
    }
end

-- Extending a highlight makes a new one out of the selection: the label goes with it.
local function keepLabel(module)
    local extend, save = module.extendSelection, module.saveHighlight
    module.extendSelection = function(self)
        local old = self.ui.annotation.annotations[self.highlight_idx]
        local label = old and old.folyux_label
        extend(self)
        if self.selected_text then self.selected_text.folyux_label = label end
    end
    module.saveHighlight = function(self, ...)
        local label = self.selected_text and self.selected_text.folyux_label
        local index = save(self, ...)
        if index and label then self.ui.annotation.annotations[index].folyux_label = label end
        return index
    end
end

--[[--
The short menu for selected text: highlight, note, dictionary, search, and KOReader's menu for the rest.
]]
function Highlights.attach(ui)
    local module = ui.highlight
    if not module or module.folyux_short then return end
    module.folyux_short = true
    keepLabel(module)
    local full = module.onShowHighlightMenu
    module.onShowHighlightMenu = function(self, index)
        if index or not Prefs.get("simple_highlight") or not self.selected_text then return full(self, index) end
        local function button(text, action) return { text = text, callback = action } end
        local width = math.floor(math.min(Device.screen:getWidth() * 0.94, UI.px(560)))
        self.highlight_dialog = ButtonDialog:new{
            width = width,
            buttons = { {
                button("Highlight", function()
                    if Prefs.get("highlight_labels") then return highlightWithLabel(self, width) end
                    self:showHighlightPrompt()
                end),
                button("Note", function() self:addNote() end),
                button("Dictionary", function()
                    self:lookupDict()
                    self:onClose(true)
                end),
                button("Search", function() self:onHighlightSearch() end),
                button("More", function()
                    UIManager:close(self.highlight_dialog)
                    full(self)
                end),
            } },
            anchor = function() return beside(self, self.highlight_dialog) end,
            tap_close_callback = function() if self.hold_pos then self:clear() end end,
        }
        UIManager:show(self.highlight_dialog, "[ui]")
    end
end

return Highlights
