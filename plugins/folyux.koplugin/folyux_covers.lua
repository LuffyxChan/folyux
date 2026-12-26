-- Covers saved at exactly the size they are shown, so that a page of them appears at once.
local Blitbuffer = require("ffi/blitbuffer")
local DataStorage = require("datastorage")
local Screen = require("device").screen
local ffi = require("ffi")
local lfs = require("libs/libkoreader-lfs")
local md5 = require("ffi/sha2").md5
local zstd = require("ffi/zstd")
local Worker = require("folyux_worker")

local Covers = { asked = {} }

local function folder() return DataStorage:getDataDir() .. "/cache/folyux-covers" end

local function saved(file, w, h)
    local attr = lfs.attributes(file)
    if not attr or attr.mode ~= "file" then return end
    return string.format("%s/%s-%dx%d", folder(), md5(file .. attr.modification .. attr.size), w, h)
end

-- The cover, or nil and whether it still has to be read.
function Covers.get(file, w, h)
    local path = saved(file, w, h)
    if not path then return nil, false end
    local f = io.open(path, "rb")
    if not f then return nil, true end
    local head, data = f:read("*l"), f:read("*a")
    f:close()
    local cw, ch, stride, kind = (head or ""):match("^cover (%d+) (%d+) (%d+) (%d+)$")
    if not cw then return nil, false end
    cw, ch, stride, kind = tonumber(cw), tonumber(ch), tonumber(stride), tonumber(kind)
    local ok, pixels, size = pcall(zstd.zstd_uncompress_ctx, ffi.cast("const uint8_t*", data), #data)
    if not ok or tonumber(size) ~= stride * ch then
        os.remove(path)
        return nil, true
    end
    local bb = Blitbuffer.new(cw, ch, kind, pixels, stride, cw)
    bb:setAllocated(1)
    return bb
end

-- Large enough for the home screen; smaller sizes are made from it.
function Covers.full()
    local side = math.min(Screen:getWidth(), Screen:getHeight())
    return { max_cover_w = math.floor(side * 0.44), max_cover_h = math.floor(side * 0.66) }
end

local PICTURES = { jpg = true, jpeg = true, png = true, webp = true, gif = true }

local function fit(from_w, from_h, w, h)
    local scale = math.min(w / from_w, h / from_h)
    return math.floor(from_w * scale + 0.5), math.floor(from_h * scale + 0.5)
end

function Covers.make(file, w, h)
    local path, manager = saved(file, w, h), Worker.books()
    if not path or lfs.attributes(path, "mode") then return end
    -- A picture by itself: covers of manga series and of books on the web.
    local suffix = file:match("%.(%w+)$")
    local picture = not suffix or PICTURES[suffix:lower()] or file:find("/rakuyomi/", 1, true) and not suffix:lower():match("^cb")
    if not picture and not manager then return end
    local full = Covers.full()
    local info
    if picture then
        local ok, bb = pcall(function() return require("ui/renderimage"):renderImageFile(file, false) end)
        info = { cover_bb = ok and bb or nil, cover_fetched = true }
    else
        info = manager:getBookInfo(file, true)
    end
    if not info or not info.cover_fetched or info.has_cover and manager.isCachedCoverInvalid(info, full) then
        if info and info.cover_bb then info.cover_bb:free() end
        manager:extractBookInfo(file, full)
        info = manager:getBookInfo(file, true)
    end
    local out = io.open(path .. ".new", "wb")
    if not out then return end
    local bb = info and info.cover_bb
    if bb then
        local cw, ch = fit(bb:getWidth(), bb:getHeight(), w, h)
        bb = require("ui/renderimage"):scaleBlitBuffer(bb, math.max(1, cw), math.max(1, ch))
        local data, size = zstd.zstd_compress(bb.data, bb.stride * bb.h)
        out:write(string.format("cover %d %d %d %d\n", bb.w, bb.h, tonumber(bb.stride), bb:getType()), ffi.string(data, size))
        bb:free()
    else
        out:write("none\n")
    end
    out:close()
    os.rename(path .. ".new", path)
end

-- wanted: list of { file, w, h }. Each is tried once. done: called when they are ready.
function Covers.request(wanted, done)
    local list = {}
    for _, item in ipairs(wanted) do
        local key = table.concat(item, "|")
        if not Covers.asked[key] then
            Covers.asked[key] = true
            list[#list + 1] = item
        end
    end
    if #list == 0 then return end
    local parent = DataStorage:getDataDir() .. "/cache"
    if not lfs.attributes(parent, "mode") then lfs.mkdir(parent) end
    lfs.mkdir(folder())
    Worker.add("covers" .. #Covers.asked .. list[1][1] .. list[1][2], function()
        for _, item in ipairs(list) do pcall(Covers.make, item[1], item[2], item[3]) end
    end, done, true)
end

return Covers
