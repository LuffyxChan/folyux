-- User patch that makes covers for the made-up library from public-domain art and quits. Env: COVERS_LIST, COVERS_OUT, ART_LUA, ART_DIR
local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local TextBoxWidget = require("ui/widget/textboxwidget")
local art = dofile(os.getenv("ART_LUA"))
local W, H = 800, 1200
local function grey(v) return Blitbuffer.Color8(v) end
-- One per line of books.txt: the art, the part of it that is used, and where the title goes.
local plan = {
    { 436853, "foot", box = { 0.06, 0.04, 0.94, 0.96 }, fx = 0.45, fy = 0.2 },
    { 11144, "head", box = { 0.04, 0.06, 0.96, 0.96 }, fx = 0.45, fy = 0.3 },
    { 372510, "plate", box = { 0.08, 0.07, 0.92, 0.9 } },
    { 372506, "foot_dark", box = { 0.06, 0.07, 0.94, 0.93 }, fx = 0.3, title = "The Sign\nof the Four" },
    { 441769, "head_dark", box = { 0.02, 0.02, 0.98, 0.98 }, fx = 0.25, gamma = 0.75 },
    { 53783, "plate", box = { 0.08, 0.07, 0.9, 0.93 }, fy = 0.8, title = "Twenty Thousand\nLeagues Under\nthe Seas", size = 62 },
    { 371937, "foot", box = { 0.06, 0.07, 0.94, 0.83 }, fx = 0.02 },
    { 438417, "head_dark", box = { 0.03, 0.03, 0.97, 0.97 }, fx = 0.2, gamma = 0.65 },
    { 10209, "foot_dark", box = { 0.02, 0.02, 0.98, 0.98 }, fx = 0.4, fy = 0.6 },
    { 435802, "foot", box = { 0.03, 0.03, 0.97, 0.97 }, fy = 0.1, gamma = 0.75 },
    { 195735, "head", box = { 0.08, 0.03, 0.92, 0.99 } },
    { 400194, "head", box = { 0.06, 0.07, 0.94, 0.83 }, fx = 0.4 },
    { 59689, "foot_dark", box = { 0.04, 0.04, 0.96, 0.96 }, fx = 0.4, low = 0.2 },
    { 36490, "foot", box = { 0.05, 0.05, 0.95, 0.95 }, fx = 0.85 },
    { 360188, "plate", box = { 0.12, 0.1, 0.88, 0.82 } },
}
local function words(bb, text, font, size, y, ink, x, width)
    local box = TextBoxWidget:new{ text = text, face = Font:getFace(font, size * 100 / require("device").screen:scaleBySize(100)), width = width, alignment = "center" }
    local h = box:getSize().h
    local mask = Blitbuffer.new(width, h, Blitbuffer.TYPE_BB8)
    mask:fill(Blitbuffer.COLOR_WHITE)
    box:paintTo(mask, 0, 0)
    mask:invertRect(0, 0, width, h)
    bb:colorblitFrom(mask, x, y, 0, 0, width, h, grey(ink))
    return h
end
local function height(text, font, size, width)
    return TextBoxWidget:new{ text = text, face = Font:getFace(font, size * 100 / require("device").screen:scaleBySize(100)), width = width, alignment = "center" }:getSize().h
end
local i = 0
for line in io.lines(os.getenv("COVERS_LIST")) do
    i = i + 1
    local title, author = line:match("^([^|]*)|([^|]*)")
    local p = plan[i]
    local layout = p[2]
    local main, sub = title:match("^(.-);%s*(.*)$") -- "Frankenstein; or, ...": the second half is left to the list
    title = p.title or main or title
    local size = p.size or (#title > 30 and 68 or 82)
    local plate = layout == "plate"
    local width = plate and W - 200 or W - 90
    local th, ah = height(title, "NotoSerif-Bold.ttf", size, width), height(author, "NotoSerif-Italic.ttf", 50, width)
    local band = th + ah + 70
    local dark = layout:match("_dark") ~= nil
    local paper, ink = dark and 0 or 255, dark and 255 or 0 -- plain, so that no dither pattern lies behind the words
    local bb = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8)
    local top
    if plate then
        bb:blitFrom(art.cut(p[1], W, H, p), 0, 0, 0, 0, W, H)
        top = H - band - 70
        bb:paintRect(56, top, W - 112, band, grey(paper))
        bb:paintBorder(68, top + 12, W - 136, band - 24, 3, grey(60))
    else
        local head = layout:match("^head") ~= nil
        bb:fill(grey(paper))
        bb:blitFrom(art.cut(p[1], W, H - band, p), 0, head and band or 0, 0, 0, W, H - band)
        top = head and 0 or H - band
        bb:paintRect(0, head and band - 4 or top, W, 4, grey(dark and 200 or 30))
    end
    local x = math.floor((W - width) / 2)
    words(bb, title, "NotoSerif-Bold.ttf", size, top + 28, ink, x, width)
    words(bb, author, "NotoSerif-Italic.ttf", 50, top + 38 + th, ink, x, width)
    bb:writePNG(string.format("%s/%d.png", os.getenv("COVERS_OUT"), i))
end
os.exit(0)
