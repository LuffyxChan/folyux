-- About Folyux: the logo, the version and whose work is in it.
local TextBoxWidget = require("ui/widget/textboxwidget")
local Page = require("folyux_page")
local UI = require("folyux_ui")

local About = Page:extend{ name = "folyux_about", title = "About" }

function About:build(width, height)
    local Build = require("folyux_build")
    local info = Build.info
    local what = Build.patched and "An unofficial build based on KOReader." or "An add-on for KOReader."
    return UI.column("center",
        UI.gap(30), UI.icon("logo", 110), UI.gap(12), UI.text(info.name, "bold", 30), UI.gap(4),
        UI.text(info.tagline, "italic", 16), UI.gap(4), UI.text(info.version and "Version " .. info.version or "", "sans", 14, nil, UI.GRAY), UI.gap(26), UI.rule(width),
        UI.gap(16), TextBoxWidget:new{
            text = what .. " Not made or supported by the KOReader team.\n\nIncludes:\n" .. info.credits,
            face = UI.face("sans", 14), width = width, height = height - UI.px(300), height_adjust = true, height_overflow_show_ellipsis = true,
        })
end

return About
