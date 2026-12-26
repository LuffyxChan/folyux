-- Which files are books or comics. KOReader opens much more, such as pictures and its own help pages.
local Kinds = {}

local COMICS = " cbz cbr cbt cb7 "
local BOOKS = " epub epub3 kepub pdf mobi azw azw3 prc pdb fb2 fb3 fbz doc docx odt rtf djvu djv chm xps "
-- A book or comic in the folders for those, anything at all elsewhere.
local TEXTS = " txt htm html htmlz xhtml md "
local PACKED = " zip "

-- "manga", "books", "text", "packed" or nil
function Kinds.of(name)
    name = name:lower()
    if name:match("%.fb2%.zip$") then return "books" end
    local suffix = " " .. (name:match("%.(%w+)$") or "?") .. " "
    return COMICS:find(suffix, 1, true) and "manga" or BOOKS:find(suffix, 1, true) and "books" or TEXTS:find(suffix, 1, true) and "text"
        or PACKED:find(suffix, 1, true) and "packed" or nil
end

-- Whether a file that was opened once is something to read. folders: where the books are.
function Kinds.isReading(file, folders)
    local kind = Kinds.of(file)
    if kind ~= "text" and kind ~= "packed" then return kind ~= nil end
    if file:match("/My Clippings%.txt$") then return false end -- the Kindle's own notes
    for _, folder in ipairs(folders) do
        if file:sub(1, #folder + 1) == folder .. "/" then return true end
    end
    return false
end

return Kinds
