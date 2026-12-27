--[[--
The list of books: title, author, series and how far each one is read.

The saved list is shown at once. A separate process looks for changes and saves a new list, so that
a large library does not slow anything down.
]]
local DataStorage = require("datastorage")
local Persist = require("persist")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local Covers = require("folyux_covers")
local Kinds = require("folyux_kinds")
local Pairing = require("folyux_pairing")
local Worker = require("folyux_worker")

local Index = { books = nil }
local AT_ONCE = 12 -- new books read before the list is saved and shown, five times as many after the first time

local function store() return Persist:new{ path = DataStorage:getSettingsDir() .. "/folyux_library.dat", codec = "luajit" } end

function Index.base()
    local home = require("device").home_dir
    return home and lfs.attributes(home, "mode") == "directory" and home or DataStorage:getDataDir()
end

function Index.mangaFolder() return Index.base() .. "/Manga" end

function Index.folders()
    local list, seen = {}, {}
    for _, path in ipairs{ Index.base() .. "/Books", Index.mangaFolder(), G_reader_settings:readSetting("home_dir") or "" } do
        path = path:gsub("/+$", "")
        -- The whole storage as home folder would also bring in the apps' own files.
        if not seen[path] and path ~= Index.base() and lfs.attributes(path, "mode") == "directory" then
            seen[path] = true
            list[#list + 1] = path
        end
    end
    -- Without a Books folder: where the Kindle itself keeps books.
    if #list == 0 and lfs.attributes(Index.base() .. "/documents", "mode") == "directory" then list[1] = Index.base() .. "/documents" end
    return list
end

-- Whether a file that was opened once is a book or a comic.
function Index.readingTest()
    local folders = Index.folders()
    folders[#folders + 1] = Index.base() .. "/documents"
    return function(file) return Kinds.isReading(file, folders) end
end

function Index.load()
    if not Index.books then
        local saved = store()
        local ok, books = pcall(function() return saved:exists() and saved:load() end)
        Index.books = {}
        for _, book in ipairs(ok and type(books) == "table" and books or {}) do
            if Kinds.of(book.file) then table.insert(Index.books, book) end -- 0.5.3 also listed pictures
        end
    end
    return Index.books
end

local function find(folder, found, depth)
    local ok, iter, dir = pcall(lfs.dir, folder)
    if not ok or depth > 12 then return end
    for name in iter, dir do
        if name:sub(1, 1) ~= "." and not name:match("%.sdr$") then
            local path = folder .. "/" .. name
            local attr = lfs.attributes(path) or {}
            if attr.mode == "directory" then
                find(path, found, depth + 1)
            elseif attr.mode == "file" and Kinds.of(name) and require("document/documentregistry"):hasProvider(path) then
                found[#found + 1] = { file = path, time = attr.modification, size = attr.size }
            end
        end
    end
end

local function progress(book)
    local DocSettings = require("docsettings")
    local sidecar = DocSettings:findSidecarFile(book.file)
    local changed = sidecar and lfs.attributes(sidecar, "modification") or 0
    if changed == book.sidecar then return end
    book.sidecar, book.percent, book.status, book.finished = changed, nil, nil, nil
    if not sidecar then return true end
    local settings = DocSettings:open(book.file)
    local summary = settings:readSetting("summary") or {}
    book.percent, book.status = settings:readSetting("percent_finished") or 0, summary.status or "reading"
    if book.status == "complete" then book.finished = summary.modified end
    return true
end

-- Runs in the separate process. Returns after a few new books, so that covers on screen can go first.
local function scan(old, folders, stop_file, at_once)
    local known, found, list, changed, fresh = {}, {}, {}, false, 0
    for _, book in ipairs(old) do known[book.file] = book end
    for _, folder in ipairs(folders) do find(folder, found, 1) end
    -- Books that were read lately are on the home screen, so they go first.
    local last = {}
    for _, item in ipairs(require("readhistory").hist) do last[item.file] = last[item.file] or item.time end
    table.sort(found, function(a, b)
        local x, y = last[a.file] or 0, last[b.file] or 0
        if x ~= y then return x > y end
        return a.file < b.file
    end)
    local seen, manager = {}, Worker.books()
    for _, item in ipairs(found) do
        if not seen[item.file] then
            seen[item.file] = true
            local book = known[item.file]
            if not book or book.time ~= item.time or book.size ~= item.size then
                book, changed = item, true
            end
            if not book.read and fresh < at_once then
                fresh, changed = fresh + 1, true
                local info = manager and manager:getBookInfo(book.file)
                if manager and not (info and info.cover_fetched) then
                    pcall(manager.extractBookInfo, manager, book.file, Covers.full())
                    info = manager:getBookInfo(book.file)
                end
                info = info and not info.ignore_meta and info or {}
                book.read, book.title, book.authors = true, info.title, info.authors
                book.series, book.series_index = info.series, tonumber(info.series_index)
            end
            if progress(book) then changed = true end
            list[#list + 1] = book
        end
    end
    if #list ~= #old then changed = true end
    if changed then store():save(list) end
    if fresh >= at_once then io.open(stop_file, "w"):close() end
end

-- Looks for new, changed and removed books. changed() is called each time there is something new to show.
function Index.update(changed, again)
    local old, folders = Index.load(), Index.folders()
    local path = DataStorage:getSettingsDir() .. "/folyux_library.dat"
    local more = DataStorage:getDataDir() .. "/cache/folyux-more"
    local function stamp()
        local attr = lfs.attributes(path) or {}
        return tostring(attr.modification) .. "/" .. tostring(attr.size) .. "/" .. tostring(attr.ino)
    end
    local before = stamp()
    os.remove(more)
    Worker.add("library", function() scan(old, folders, more, again and 5 * AT_ONCE or AT_ONCE) end, function()
        local unfinished = os.remove(more)
        if stamp() ~= before or unfinished then
            Index.books = nil
            if changed then changed() end
        end
        if unfinished then Index.update(changed, true) end
    end)
end

-- What just happened in the reader, without waiting for the next look.
function Index.note(file, percent, status)
    for _, book in ipairs(Index.load()) do
        if book.file == file then book.percent, book.status = percent, status or book.status or "reading" end
    end
end

function Index.title(book)
    if book.title and book.title ~= "" then return book.title end
    local _, name = util.splitFilePathName(book.file)
    return (util.splitFileNameSuffix(name))
end

function Index.author(book) return book.authors and book.authors ~= "" and (book.authors:gsub("\n.*", "")) or nil end

function Index.isManga(book)
    return util.stringStartsWith(book.file, Index.mangaFolder() .. "/") or false
end

function Index.state(book)
    if book.status == "complete" then return "finished" end
    if book.status == "abandoned" then return "hold" end -- KOReader's name for "On hold"
    return book.status and "reading" or "unread"
end

-- "Name #2", or nil without a series.
function Index.series(book)
    local series = book.series
    if series and book.series_index then series = series .. " #" .. tostring(book.series_index):gsub("%.0$", "") end
    return series
end

-- The books on "Read next", in the order they were added. Its file is only loaded when something is on it.
function Index.nextBooks()
    local out, saved = {}, G_reader_settings:readSetting("folyux_next")
    if not (saved and saved[1]) then return out end
    local known = {}
    for _, book in ipairs(Index.load()) do known[book.file] = book end
    for _, file in ipairs(require("folyux_next").list()) do
        local book = known[file]
        if book and not Index.isManga(book) then out[#out + 1] = book end
    end
    return out
end

local function key(text) return (util.stringLower(text):gsub("^the ", ""):gsub("^an? ", "")) end

local ORDERS = {
    title = function(b) return key(Index.title(b)) end,
    read = function(b) return -(b.last or 0) end,
    added = function(b) return -b.time end,
}

-- options: state, order, text, author, series. The state "next" keeps the order of that list.
function Index.list(options)
    local out, last = {}, {}
    for _, item in ipairs(require("readhistory").hist) do last[item.file] = last[item.file] or item.time end
    local text = options.text and util.stringLower(options.text)
    local queued = options.state == "next"
    for _, book in ipairs(queued and Index.nextBooks() or Index.load()) do
        local hay = text and util.stringLower(Index.title(book) .. "\n" .. (book.authors or "") .. "\n" .. (book.series or ""))
        if not Index.isManga(book)
                and (queued or not options.state or options.state == "all" or Index.state(book) == options.state)
                and (not options.author or (Index.author(book) or "Unknown author") == options.author)
                and (not options.series or book.series == options.series)
                and (not text or hay:find(text, 1, true)) then
            book.last = last[book.file]
            out[#out + 1] = book
        end
    end
    if queued then return out end
    local by = ORDERS[options.order] or ORDERS.title
    if options.series then by = function(b) return b.series_index or 9999 end end
    local keys = {}
    for _, book in ipairs(out) do keys[book] = by(book) end
    table.sort(out, function(a, b)
        if keys[a] ~= keys[b] then return keys[a] < keys[b] end
        return a.file < b.file
    end)
    return out
end

-- Comics in the Manga folder, in the order of their names; group is the folder of a series.
function Index.comics()
    local out, base, last = {}, Index.mangaFolder(), {}
    for _, item in ipairs(require("readhistory").hist) do last[item.file] = last[item.file] or item.time end
    for _, book in ipairs(Index.load()) do
        if Index.isManga(book) then
            book.group, book.last = book.file:sub(#base + 2):match("^(.*)/[^/]+$"), last[book.file]
            out[#out + 1] = book
        end
    end
    local natural = require("sort").natsort_cmp()
    table.sort(out, function(a, b) return natural(a.file, b.file) end)
    return out
end

-- Authors or series with their books.
function Index.groups(field, options)
    local groups, by_name = {}, {}
    for _, book in ipairs(Index.list(options)) do
        local name = book.series
        if field == "author" then name = Index.author(book) or "Unknown author" end
        if name then
            if not by_name[name] then
                by_name[name] = { name = name, books = {} }
                groups[#groups + 1] = by_name[name]
            end
            table.insert(by_name[name].books, book)
        end
    end
    table.sort(groups, function(a, b) return key(a.name) < key(b.name) end)
    return groups
end

-- when: a year, or a month as "2026-12".
function Index.finishedIn(when)
    local n, prefix = 0, tostring(when)
    for _, book in ipairs(Index.load()) do
        if book.finished and book.finished:sub(1, #prefix) == prefix and not Index.isManga(book) then n = n + 1 end
    end
    return n
end

Index.isComicFile = Pairing.isComicFile

return Index
