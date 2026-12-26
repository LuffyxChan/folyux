-- User patch that draws covers for the made-up library and quits. Env: COVERS_LIST, COVERS_OUT
local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local TextBoxWidget = require("ui/widget/textboxwidget")
local W, H = 800, 1200
local function gray(v) return Blitbuffer.Color8(v) end
local designs = {
    function(bb) for y = 0, H - 1, 4 do bb:paintRect(0, y, W, 4, gray(70 + math.floor(y / H * 120))) end bb:paintCircle(400, 780, 210, gray(235)) end,
    function(bb) bb:paintRect(0, 0, W, H, gray(238)) for i = 0, 9 do bb:paintRect(60, 700 + i * 42, W - 120 - i * 50, 18, gray(40 + i * 18)) end end,
    function(bb) bb:paintRect(0, 0, W, H, gray(45)) for i = 0, 6 do bb:paintCircle(400, 800, 300 - i * 42, gray(i % 2 == 0 and 90 or 45)) end end,
    function(bb) bb:paintRect(0, 0, W, H, gray(200)) for x = 0, W, 80 do bb:paintRect(x, 620, 40, 580 - (x * 7) % 300, gray(90 + (x * 3) % 90)) end end,
    function(bb) bb:paintRect(0, 0, W, H, gray(250)) bb:paintBorder(40, 40, W - 80, H - 80, 10, gray(30)) bb:paintBorder(64, 64, W - 128, H - 128, 3, gray(30)) bb:paintCircle(400, 800, 120, gray(60)) end,
}
local dark = { true, false, true, false, false }
local i = 0
for line in io.lines(os.getenv("COVERS_LIST")) do
    i = i + 1
    local title, author = line:match("^([^|]*)|([^|]*)")
    local bb, d = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8), (i - 1) % #designs + 1
    designs[d](bb)
    local size = 72 / require("device").screen:scaleBySize(100) * 100
    local y = 130
    for n, part in ipairs{ { title, "NotoSerif-Bold.ttf", size }, { author, "NotoSerif-Italic.ttf", size * 0.55 } } do
        local box = TextBoxWidget:new{ text = part[1], face = Font:getFace(part[2], part[3]), width = W - 200, alignment = "center",
            fgcolor = gray(dark[d] and 255 or 0), bgcolor = gray(dark[d] and 0 or 255), alpha = true }
        local size_ = box:getSize()
        local mask = Blitbuffer.new(W - 200, size_.h, Blitbuffer.TYPE_BB8)
        local plain = TextBoxWidget:new{ text = part[1], face = Font:getFace(part[2], part[3]), width = W - 200, alignment = "center" }
        mask:fill(Blitbuffer.COLOR_WHITE)
        plain:paintTo(mask, 0, 0)
        mask:invertRect(0, 0, W - 200, size_.h)
        bb:colorblitFrom(mask, 100, y, 0, 0, W - 200, size_.h, gray(dark[d] and 255 or 0))
        y = y + size_.h + 30 * n
    end
    bb:writePNG(string.format("%s/%d.png", os.getenv("COVERS_OUT"), i))
end
os.exit(0)
