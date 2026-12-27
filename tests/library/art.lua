-- The pictures' art (art.txt), cut to size in greys. Env: ART_DIR
local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local art = {}
local loaded = {}
local function load(id)
    if not loaded[id] then
        local colour = assert(RenderImage:renderImageFile(os.getenv("ART_DIR") .. "/" .. id .. ".jpg"), "no art " .. id)
        local grey = Blitbuffer.new(colour:getWidth(), colour:getHeight(), Blitbuffer.TYPE_BB8)
        grey:blitFrom(colour)
        colour:free()
        loaded[id] = grey
    end
    return loaded[id]
end
-- Stretches the greys so that paper is white and ink is black; gamma above 1 darkens the middle.
local function levels(bb, gamma, low, high)
    local w, h = bb:getWidth(), bb:getHeight()
    local count = {}
    for v = 0, 255 do count[v] = 0 end
    for y = 0, h - 1 do for x = 0, w - 1 do local v = bb:getPixel(x, y).a count[v] = count[v] + 1 end end
    local function at(share)
        local n, want = 0, w * h * share
        for v = 0, 255 do n = n + count[v] if n >= want then return v end end
        return 255
    end
    local lo, hi = at(low or 0.01), at(high or 0.98)
    local map = {}
    for v = 0, 255 do map[v] = Blitbuffer.Color8(math.floor(255 * math.min(1, math.max(0, (v - lo) / math.max(1, hi - lo))) ^ (gamma or 1) + 0.5)) end
    for y = 0, h - 1 do for x = 0, w - 1 do bb:setPixel(x, y, map[bb:getPixel(x, y).a]) end end
end
-- The part `box` {x0, y0, x1, y1} (shares of the picture) filling w by h; fx, fy say which part to keep where the shapes differ.
function art.cut(id, w, h, o)
    local src, box = load(id), o.box or { 0, 0, 1, 1 }
    local x, y = math.floor(src:getWidth() * box[1]), math.floor(src:getHeight() * box[2])
    local bw, bh = math.floor(src:getWidth() * (box[3] - box[1])), math.floor(src:getHeight() * (box[4] - box[2]))
    if bw * h > bh * w then
        local keep = math.floor(bh * w / h)
        x, bw = x + math.floor((bw - keep) * (o.fx or 0.5)), keep
    else
        local keep = math.floor(bw * h / w)
        y, bh = y + math.floor((bh - keep) * (o.fy or 0.5)), keep
    end
    local part = Blitbuffer.new(bw, bh, Blitbuffer.TYPE_BB8)
    part:blitFrom(src, 0, 0, x, y, bw, bh)
    local sized = RenderImage:scaleBlitBuffer(part, w, h, true)
    levels(sized, o.gamma, o.low, o.high)
    return sized
end
return art
