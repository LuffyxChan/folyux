-- "Read next": books picked to be read later, in the order they were added.
local lfs = require("libs/libkoreader-lfs")

local Next = {}

local function saved() return G_reader_settings:readSetting("folyux_next") or {} end

local function find(list, file)
    for i, other in ipairs(list) do if other == file then return i end end
end

-- Only the files that are still there.
function Next.list()
    local list = {}
    for _, file in ipairs(saved()) do
        if lfs.attributes(file, "mode") == "file" then list[#list + 1] = file end
    end
    return list
end

function Next.has(file) return find(saved(), file) ~= nil end

function Next.remove(file)
    local list = saved()
    local i = find(list, file)
    if not i then return end
    table.remove(list, i)
    G_reader_settings:saveSetting("folyux_next", list)
end

function Next.toggle(file)
    if Next.has(file) then return Next.remove(file) end
    local list = saved()
    list[#list + 1] = file
    G_reader_settings:saveSetting("folyux_next", list)
end

return Next
