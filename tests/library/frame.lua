-- User patch that puts each picture into a plain grey reader frame with clear corners, in 16 greys, and quits. Env: RAW, FRAMED
local Blitbuffer = require("ffi/blitbuffer")
local ffi = require("ffi")
local RenderImage = require("ui/renderimage")
local raw, framed = os.getenv("RAW"), os.getenv("FRAMED")
local EDGE, RADIUS, INNER = 24, 40, 6
local CHIN = 14 -- as the screen's own background, below the screen, so that a footer does not touch the frame
local BODY, RIM = 0x99, 0xBB
-- The pictures with much empty space keep only the part that matters, given as shares of the height.
local crops = { ["settings-text"] = { 0, 0.56 }, labels = { 0, 0.575 }, phone = { 0, 0.66 }, calendar = { 0, 0.605 },
    lock = { 0.17, 0.83 }, fonts = { 0, 0.87 }, ["manga-settings"] = { 0, 0.79 }, ["settings-search"] = { 0, 0.468 } }
-- How much of the pixel at x, y lies inside a rounded rectangle.
local function inside(x, y, w, h, r)
    local dx, dy = math.max(r - x - 0.5, x + 0.5 - (w - r), 0), math.max(r - y - 0.5, y + 0.5 - (h - r), 0)
    if x < 0 or y < 0 or x >= w or y >= h then return 0 end
    return math.min(1, math.max(0, r + 0.5 - math.sqrt(dx * dx + dy * dy)))
end
-- Dithered as a reader does it, so that shades do not turn into stripes.
local bayer = { 0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5 }
local function sixteen(v, x, y) return math.min(15, math.floor(v / 17 + (bayer[y % 4 * 4 + x % 4 + 1] + 0.5) / 16)) * 17 end
for _, name in ipairs{ "home", "books", "read-next", "manga", "controls", "phone", "statistics", "calendar", "settings", "settings-text", "reading-bar",
    "dictionary", "labels", "manga-bar", "style", "panel-page", "panel", "two-pages", "two-pages-zoomed",
    "night", "settings-search", "fonts", "series", "books-list", "lock", "features", "manga-settings", "highlights" } do
    local colour = RenderImage:renderImageFile(raw .. "/" .. name .. ".png")
    if colour then
        local w, full = colour:getWidth(), colour:getHeight()
        local screen = Blitbuffer.new(w, full, Blitbuffer.TYPE_BB8)
        screen:blitFrom(colour)
        local crop = crops[name] or { 0, 1 }
        local top, h = math.floor(full * crop[1]), math.floor(full * (crop[2] - crop[1]))
        local chin = name == "two-pages-zoomed" and 0 or CHIN -- there the art fills the screen
        local W, H = w + 2 * EDGE, h + chin + 2 * EDGE
        local out = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8A)
        for y = 0, H - 1 do
            for x = 0, W - 1 do
                local alpha, v = inside(x, y, W, H, RADIUS), BODY
                local rim = inside(x - 3, y - 3, W - 6, H - 6, RADIUS - 3)
                v = RIM + (BODY - RIM) * rim
                local glass = inside(x - EDGE, y - EDGE, w, h + chin, INNER)
                if glass > 0 then v = v + (screen:getPixel(x - EDGE, math.min(y - EDGE, h - 1) + top).a - v) * glass end
                out:setPixel(x, y, Blitbuffer.Color8A(sixteen(v, x, y), math.floor(alpha * 255 + 0.5)))
            end
        end
        out:writePNG(framed .. "/" .. name .. ".png")
    else
        print("STEP no picture: " .. name)
    end
end
-- For the top of the README: three readers side by side on a clear background.
local WIDE, GAP = 1800, 54
for file, names in pairs{ ["hero"] = { "home", "panel-page", "dictionary" } } do
    local each = math.floor((WIDE - 2 * GAP) / 3)
    local parts, height = {}, 0
    for i, name in ipairs(names) do
        local picture = assert(RenderImage:renderImageFile(framed .. "/" .. name .. ".png"), name)
        parts[i] = RenderImage:scaleBlitBuffer(picture, each, math.floor(picture:getHeight() * each / picture:getWidth() + 0.5), true)
        height = math.max(height, parts[i]:getHeight())
    end
    local out = Blitbuffer.new(WIDE, height, Blitbuffer.TYPE_BB8A)
    for y = 0, height - 1 do for x = 0, WIDE - 1 do out:setPixel(x, y, Blitbuffer.Color8A(0, 0)) end end
    for i, part in ipairs(parts) do
        for y = 0, part:getHeight() - 1 do
            for x = 0, each - 1 do
                local p = part:getPixel(x, y)
                out:setPixel((i - 1) * (each + GAP) + x, y, Blitbuffer.Color8A(p:getColor8().a, p.alpha or 255))
            end
        end
    end
    out:writePNG(framed .. "/" .. file .. ".png")
end
os.exit(0)
