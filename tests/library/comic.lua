-- User patch that draws a short comic without words and a few covers, then quits. Env: COMIC_OUT
local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local RenderImage = require("ui/renderimage")
local TextBoxWidget = require("ui/widget/textboxwidget")
local out = os.getenv("COMIC_OUT")
local seed = 7
local function rnd(a, b) seed = (seed * 1103 + 12345) % 65536 return a + (b - a) * seed / 65536 end
local function ridge(w, h, base, rough, color, n)
    local p = { string.format("M0 %d L0 %d", h, base) }
    for i = 1, n do p[#p + 1] = string.format("L%d %d", w * i / n, base + rnd(-rough, rough)) end
    return string.format('<path d="%s L%d %d Z" fill="%s"/>', table.concat(p, " "), w, h, color)
end
local function pine(x, y, s, color)
    local t = {}
    for i = 0, 2 do t[#t + 1] = string.format('<path d="M%d %d L%d %d L%d %d Z" fill="%s"/>', x - s * (0.18 + i * 0.09), y - s * (0.62 - i * 0.27), x, y - s * (1.05 - i * 0.24), x + s * (0.18 + i * 0.09), y - s * (0.62 - i * 0.27), color) end
    return table.concat(t) .. string.format('<rect x="%d" y="%d" width="%d" height="%d" fill="%s"/>', x - s * 0.03, y - s * 0.1, s * 0.06, s * 0.12, color)
end
local function walker(x, y, s)
    return string.format('<circle cx="%d" cy="%d" r="%d" fill="#ffffff" fill-opacity="0.22"/><circle cx="%d" cy="%d" r="%d" fill="#ffffff" fill-opacity="0.35"/>', x + s * 0.42, y - s * 0.42, s * 0.62, x + s * 0.42, y - s * 0.42, s * 0.32)
        .. string.format('<path d="M%d %d L%d %d L%d %d L%d %d Z" fill="#111111"/>', x - s * 0.1, y - s * 0.78, x + s * 0.12, y - s * 0.78, x + s * 0.24, y - s * 0.16, x - s * 0.26, y - s * 0.16)
        .. string.format('<circle cx="%d" cy="%d" r="%d" fill="#111111"/><path d="M%d %d L%d %d L%d %d Z" fill="#111111"/>', x + s * 0.02, y - s * 0.86, s * 0.12, x - s * 0.24, y - s * 0.87, x + s * 0.02, y - s * 1.14, x + s * 0.28, y - s * 0.87)
        .. string.format('<path d="M%d %d L%d %d M%d %d L%d %d M%d %d L%d %d" stroke="#111111" stroke-width="%d"/>', x - s * 0.08, y - s * 0.2, x - s * 0.13, y, x + s * 0.08, y - s * 0.2, x + s * 0.15, y, x + s * 0.06, y - s * 0.62, x + s * 0.42, y - s * 0.56, math.max(2, s * 0.06))
        .. string.format('<rect x="%d" y="%d" width="%d" height="%d" fill="#ffffff" stroke="#111111" stroke-width="%d"/>', x + s * 0.36, y - s * 0.52, s * 0.12, s * 0.18, math.max(2, s * 0.025))
end
local function house(x, y, s)
    return string.format('<rect x="%d" y="%d" width="%d" height="%d" fill="#1c1c1c"/><path d="M%d %d L%d %d L%d %d Z" fill="#0c0c0c"/>', x, y - s * 0.6, s, s * 0.6, x - s * 0.12, y - s * 0.58, x + s * 0.5, y - s * 1.05, x + s * 1.12, y - s * 0.58)
        .. string.format('<rect x="%d" y="%d" width="%d" height="%d" fill="#f4f4f4"/><rect x="%d" y="%d" width="%d" height="%d" fill="#444444"/>', x + s * 0.16, y - s * 0.42, s * 0.22, s * 0.2, x + s * 0.6, y - s * 0.4, s * 0.2, s * 0.4)
end
local function scene(w, h, o)
    local t = { string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', w, h, w, h) }
    local add = function(s) t[#t + 1] = s end
    local top, bottom = o.sky[1], o.sky[2]
    for i = 0, 39 do local v = math.floor(top + (bottom - top) * i / 39) add(string.format('<rect x="0" y="%d" width="%d" height="%d" fill="#%02x%02x%02x"/>', math.floor(h * i / 40), w, math.ceil(h / 40) + 1, v, v, v)) end
    if o.stars then for _ = 1, o.stars do add(string.format('<circle cx="%d" cy="%d" r="%.1f" fill="#ffffff"/>', rnd(0, w), rnd(0, h * 0.6), rnd(1, 3.2))) end end
    if o.moon then add(string.format('<circle cx="%d" cy="%d" r="%d" fill="#ffffff" fill-opacity="0.16"/><circle cx="%d" cy="%d" r="%d" fill="#fafafa"/>', w * o.moon[1], h * o.moon[2], h * o.moon[3] * 1.35, w * o.moon[1], h * o.moon[2], h * o.moon[3])) end
    for i, r in ipairs(o.ridges or {}) do add(ridge(w, h, h * r[1], h * r[2], r[3], r[4] or 12)) end
    for _, p in ipairs(o.pines or {}) do add(pine(w * p[1], h * p[2], h * p[3], p[4] or "#161616")) end
    if o.house then add(house(w * o.house[1], h * o.house[2], h * o.house[3])) end
    if o.walker then add(walker(w * o.walker[1], h * o.walker[2], h * o.walker[3])) end
    add("</svg>")
    local f = io.open(out .. "/scene.svg", "w") f:write(table.concat(t)) f:close()
    return RenderImage:renderSVGImageFile(out .. "/scene.svg", w, h)
end
local function sheet(w, h) local bb = Blitbuffer.new(w, h, Blitbuffer.TYPE_BB8) bb:fill(Blitbuffer.COLOR_WHITE) return bb end
local function panel(bb, x, y, w, h, o) bb:blitFrom(scene(w, h, o), x, y, 0, 0, w, h) bb:paintBorder(x, y, w, h, 6, Blitbuffer.COLOR_BLACK) end
local dusk, night = { 95, 215 }, { 18, 120 }
local hills = { { 0.62, 0.09, "#8a8a8a" }, { 0.74, 0.06, "#5a5a5a" }, { 0.87, 0.03, "#262626" } }

local p1 = sheet(1000, 1500)
panel(p1, 40, 40, 920, 560, { sky = dusk, moon = { 0.78, 0.26, 0.09 }, ridges = hills, house = { 0.2, 0.9, 0.34 }, pines = { { 0.62, 0.93, 0.3 }, { 0.72, 0.95, 0.4 }, { 0.92, 0.95, 0.34 } } })
panel(p1, 510, 630, 450, 380, { sky = { 60, 90 }, house = { 0.1, 0.98, 0.9 }, walker = { 0.72, 0.98, 0.5 } })
panel(p1, 40, 630, 440, 380, { sky = night, stars = 60, moon = { 0.3, 0.32, 0.17 } })
panel(p1, 40, 1040, 920, 420, { sky = night, stars = 50, ridges = { { 0.7, 0.1, "#4a4a4a" }, { 0.86, 0.03, "#1a1a1a" } }, pines = { { 0.1, 0.94, 0.7 }, { 0.2, 0.96, 0.5 }, { 0.84, 0.95, 0.62 } }, walker = { 0.5, 0.93, 0.3 } })
p1:writePNG(out .. "/1.png")
local wide = scene(2000, 1500, { sky = { 14, 150 }, stars = 170, moon = { 0.5, 0.33, 0.17 }, ridges = { { 0.56, 0.13, "#7c7c7c", 16 }, { 0.68, 0.09, "#545454", 14 }, { 0.8, 0.05, "#303030", 12 }, { 0.92, 0.02, "#121212", 12 } },
    pines = { { 0.05, 0.96, 0.5, "#0a0a0a" }, { 0.13, 0.97, 0.34, "#0a0a0a" }, { 0.86, 0.97, 0.38, "#0a0a0a" }, { 0.95, 0.97, 0.56, "#0a0a0a" }, { 0.25, 0.93, 0.16, "#141414" }, { 0.76, 0.93, 0.18, "#141414" } }, walker = { 0.4, 0.93, 0.14 } })
for i, x in ipairs{ 1000, 0 } do local bb = sheet(1000, 1500) bb:blitFrom(wide, 0, 0, x, 0, 1000, 1500) bb:writePNG(out .. "/" .. i + 1 .. ".png") end
local p4 = sheet(1000, 1500)
panel(p4, 40, 40, 440, 700, { sky = { 75, 165 }, stars = 60, ridges = { { 0.8, 0.05, "#2c2c2c" } }, walker = { 0.45, 0.95, 0.42 } })
panel(p4, 510, 40, 450, 700, { sky = { 30, 70 }, stars = 40, pines = { { 0.25, 1, 0.95 }, { 0.75, 1, 0.75 } } })
panel(p4, 40, 770, 920, 690, { sky = { 170, 245 }, moon = { 0.5, 0.62, 0.2 }, ridges = { { 0.66, 0.05, "#a0a0a0" }, { 0.8, 0.04, "#6a6a6a" }, { 0.93, 0.02, "#2a2a2a" } }, walker = { 0.3, 0.95, 0.24 } })
p4:writePNG(out .. "/4.png")
for i, c in ipairs{
    { "The Night Walk", { sky = night, stars = 80, moon = { 0.5, 0.42, 0.13 }, ridges = hills, walker = { 0.45, 0.96, 0.2 } } },
    { "Paper Lanterns", { sky = { 200, 120 }, ridges = { { 0.8, 0.02, "#3a3a3a" } }, house = { 0.25, 0.9, 0.28 }, moon = { 0.2, 0.5, 0.06 } } },
    { "Nine Winters", { sky = { 235, 205 }, ridges = { { 0.6, 0.1, "#c0c0c0" }, { 0.78, 0.04, "#f2f2f2" } }, pines = { { 0.2, 0.92, 0.34, "#3a3a3a" }, { 0.5, 0.96, 0.45, "#2a2a2a" }, { 0.82, 0.92, 0.3, "#4a4a4a" } } } },
    { "The Far Harbour", { sky = { 60, 190 }, moon = { 0.72, 0.55, 0.12 }, ridges = { { 0.74, 0.01, "#707070" }, { 0.88, 0.02, "#2b2b2b" } } } },
} do
    local bb = sheet(800, 1200) bb:blitFrom(scene(800, 1200, c[2]), 0, 0, 0, 0, 800, 1200)
    bb:paintRect(0, 60, 800, 190, Blitbuffer.COLOR_WHITE)
    local text = TextBoxWidget:new{ text = c[1], face = Font:getFace("NotoSerif-Bold.ttf", 46), width = 760, alignment = "center" }
    text:paintTo(bb, 20, 60 + math.floor((190 - text:getSize().h) / 2))
    bb:writePNG(out .. "/cover" .. i .. ".png")
end
os.remove(out .. "/scene.svg")
io.open(out .. "/finished", "w"):close()
os.exit(0)
