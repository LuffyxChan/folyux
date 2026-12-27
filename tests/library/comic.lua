-- User patch that makes a short comic without words and a few covers from Japanese prints, then quits. Env: COMIC_OUT, ART_LUA, ART_DIR
local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local TextBoxWidget = require("ui/widget/textboxwidget")
local art = dofile(os.getenv("ART_LUA"))
local out = os.getenv("COMIC_OUT")
local function sheet(w, h) local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8) bb:fill(Blitbuffer.COLOR_WHITE) return bb end
local function panel(bb, x, y, w, h, id, o) bb:blitFrom(art.cut(id, w, h, o), x, y, 0, 0, w, h) bb:paintBorder(x - 2, y - 2, w + 4, h + 4, 8, Blitbuffer.COLOR_BLACK) end

local p1 = sheet(1264, 1680) -- read right to left
panel(p1, 40, 40, 1184, 620, 36937, { box = { 0.05, 0.07, 0.95, 0.93 }, fy = 0.55 })
panel(p1, 650, 696, 574, 500, 36742, { box = { 0.04, 0.16, 0.96, 0.8 }, fy = 0.5 })
panel(p1, 40, 696, 574, 500, 36521, { box = { 0.06, 0.07, 0.94, 0.93 }, fx = 0.45 })
panel(p1, 40, 1232, 1184, 408, 55433, { box = { 0.08, 0.1, 0.92, 0.92 }, fy = 0.72 })
p1:writePNG(out .. "/1.png")
local wide = art.cut(45434, 2000, 1500, { box = { 0.035, 0.05, 0.965, 0.95 }, fx = 0, gamma = 1.15 }) -- one print across two pages
for i, x in ipairs{ 1000, 0 } do local bb = sheet(1000, 1500) bb:blitFrom(wide, 0, 0, x, 0, 1000, 1500) bb:writePNG(out .. "/" .. i + 1 .. ".png") end
local p4 = sheet(1264, 1680)
panel(p4, 40, 40, 574, 900, 54384, { box = { 0.04, 0.04, 0.96, 0.96 }, fx = 0.4 })
panel(p4, 650, 40, 574, 900, 36743, { box = { 0.08, 0.04, 0.92, 0.96 }, fy = 0.8 })
panel(p4, 40, 976, 1184, 664, 36528, { box = { 0.05, 0.07, 0.95, 0.93 }, fy = 0.5 })
p4:writePNG(out .. "/4.png")

for i, c in ipairs{
    { "The Night Walk", 56926, { box = { 0.07, 0.04, 0.93, 0.96 }, fy = 0.6 } },
    { "Paper Lanterns", 55926, { box = { 0.04, 0.04, 0.96, 0.96 }, fy = 0.4 } },
    { "Nine Winters", 55647, { box = { 0.04, 0.05, 0.82, 0.95 } } },
    { "The Far Harbour", 55741, { box = { 0.06, 0.07, 0.94, 0.93 }, fx = 0.3 } },
    { "Willow Ferry", 55712, { box = { 0.08, 0.17, 0.83, 0.9 }, fx = 0.4, fy = 0.6 } }, -- for the manga that is a file
} do
    local bb = sheet(800, 1200)
    bb:blitFrom(art.cut(c[2], 800, 960, c[3]), 0, 240, 0, 0, 800, 960)
    bb:paintRect(0, 232, 800, 8, Blitbuffer.COLOR_BLACK)
    local text = TextBoxWidget:new{ text = c[1], face = Font:getFace("NotoSerif-Bold.ttf", 80 * 100 / require("device").screen:scaleBySize(100)), width = 780, alignment = "center" }
    text:paintTo(bb, 10, math.floor((232 - text:getSize().h) / 2))
    bb:writePNG(out .. "/cover" .. i .. ".png")
end
io.open(out .. "/finished", "w"):close()
os.exit(0)
