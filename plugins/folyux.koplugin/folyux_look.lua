--[[--
The Folyux look for everything that is not Folyux's own: loaded by reader.lua before any screen exists,
because KOReader's widgets read these values once. The same values as in folyux_ui.lua.
]]
local Font = require("ui/font")
local Screen = require("device").screen
local Size = require("ui/size")

local function px(size) return Screen:scaleBySize(size) end

-- Titles in a serif, text without.
for _, name in ipairs{ "tfont", "smalltfont", "x_smalltfont" } do Font.fontmap[name] = "NotoSerif-Bold.ttf" end
for name, size in pairs{
    tfont = 24, smalltfont = 24, x_smalltfont = 19, infofont = 19, smallinfofont = 18, smallinfofontbold = 18,
    x_smallinfofont = 17, ffont = 17, pgfont = 16, cfont = 20,
} do Font.sizemap[name] = size end

Size.radius.window, Size.radius.button = px(4), px(4)
Size.border.inputtext = px(1)
Size.line.thick = px(1)
Size.padding.fullscreen = px(26)
Size.padding.buttontable = px(8)

-- KOReader stored its own default number of rows as if somebody had chosen it.
if G_reader_settings:hasNot("folyux_rows") then
    G_reader_settings:makeTrue("folyux_rows")
    for _, name in ipairs{ "toc_items_per_page", "bookmarks_items_per_page", "items_per_page" } do
        if G_reader_settings:readSetting(name) == 14 then
            G_reader_settings:delSetting(name)
            G_reader_settings:delSetting((name:gsub("per_page", "font_size")))
        end
    end
end
