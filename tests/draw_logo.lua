-- Draws resources/logo.png and resources/entry.png (the picture in the Kindle's library) from the logo.
-- In the unpacked app: ./luajit tests/draw_logo.lua OUT-FOLDER, then colour_png.py on entry.png
require("setupkoenv")
G_defaults = require("luadefaults"):open()
G_reader_settings = require("luasettings"):open("/dev/null")
require("document/canvascontext"):init(require("device"))
local Blitbuffer = require("ffi/blitbuffer")
local RenderImage = require("ui/renderimage")
local out, svg = arg[1], "plugins/folyux.koplugin/icons/logo.svg"
local function put(bb, size, x, y)
    local logo = RenderImage:renderSVGImageFile(svg, size, size)
    bb:alphablitFrom(logo, x, y, 0, 0, size, size)
end
local logo = Blitbuffer.new(600, 600, Blitbuffer.TYPE_BB8)
logo:fill(Blitbuffer.COLOR_WHITE)
put(logo, 440, 80, 80)
logo:writePNG(out .. "/logo.png")

local entry = Blitbuffer.new(480, 734, Blitbuffer.TYPE_BB8)
entry:fill(Blitbuffer.COLOR_WHITE)
put(entry, 280, 100, 150)
local Freetype = require("ffi/freetype")
local face = Freetype.newFaceSize("fonts/noto/NotoSerif-Bold.ttf", 76)
local word, width = "Folyux", 0
local glyphs = {}
for c in word:gmatch(".") do
    local g = face:renderGlyph(c:byte(), false)
    glyphs[#glyphs + 1] = g
    width = width + g.ax
end
local x = math.floor((480 - width) / 2)
for _, g in ipairs(glyphs) do
    entry:colorblitFrom(g.bb, x + g.l, 560 - g.t, 0, 0, g.bb:getWidth(), g.bb:getHeight(), Blitbuffer.COLOR_BLACK)
    x = x + g.ax
end
entry:paintBorder(0, 0, 480, 734, 3, Blitbuffer.COLOR_GRAY)
entry:writePNG(out .. "/entry.png")
