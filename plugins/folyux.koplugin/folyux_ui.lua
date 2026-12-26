-- The look shared by all Folyux screens: serif titles, thin lines, wide margins, few black areas.
local BD = require("ui/bidi")
local Blitbuffer = require("ffi/blitbuffer")
local ButtonDialog = require("ui/widget/buttondialog")
local BottomContainer = require("ui/widget/container/bottomcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Font = require("ui/font")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local FrameContainer = require("ui/widget/container/framecontainer")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local IconWidget = require("ui/widget/iconwidget")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local LeftContainer = require("ui/widget/container/leftcontainer")
local LineWidget = require("ui/widget/linewidget")
local Screen = require("device").screen
local RightContainer = require("ui/widget/container/rightcontainer")
local Size = require("ui/size")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local Covers = require("folyux_covers")

local UI = {}

-- Anything that reacts to a tap: Tap:new{ callback = function, widget }
UI.Tap = InputContainer:extend{ callback = nil, id = nil }

function UI.Tap:init()
    local size = self[1]:getSize()
    self.dimen = Geom:new{ x = 0, y = 0, w = size.w, h = size.h }
    self.ges_events = {
        TapSelect = { GestureRange:new{ ges = "tap", range = function() return self.dimen end } },
    }
    if self.hold_callback then
        self.ges_events.HoldSelect = { GestureRange:new{ ges = "hold", range = function() return self.dimen end } }
    end
end

function UI.Tap:onTapSelect()
    self.callback()
    return true
end

function UI.Tap:onHoldSelect()
    self.hold_callback()
    return true
end

-- An icon above a word, filling a cell. on: underlined, for something that is switched on.
function UI.iconCell(id, icon, text, width, height, callback, on)
    local word = UI.text(text, on and "strong" or "sans", 12, width - UI.px(4))
    return UI.Tap:new{
        id = id,
        callback = callback,
        UI.center(width, height, VerticalGroup:new{
            align = "center", UI.icon(icon, 26), UI.gap(3), word, UI.gap(2),
            UI.rule(word:getSize().w, UI.px(2), on and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE),
        }),
    }
end

-- Asks for one of several values. choices: list of { value, text }
function UI.choose(title, choices, current, callback)
    local dialog
    local buttons = {}
    for _, choice in ipairs(choices) do
        local value, text = choice[1], choice[2]
        buttons[#buttons + 1] = { {
            text = (value == current and "●  " or "") .. text,
            callback = function()
                UIManager:close(dialog)
                callback(value)
            end,
        } }
    end
    dialog = ButtonDialog:new{ title = title, title_align = "center", buttons = buttons }
    UIManager:show(dialog)
    return dialog
end

local FACES = {
    serif = "NotoSerif-Regular.ttf", bold = "NotoSerif-Bold.ttf", italic = "NotoSerif-Italic.ttf",
    sans = "NotoSans-Regular.ttf", strong = "NotoSans-Bold.ttf",
}
UI.GRAY = Blitbuffer.Color8(0x60) -- second-rank text, dark enough for e-ink
UI.LINE = Blitbuffer.COLOR_GRAY

function UI.px(size) return Screen:scaleBySize(size) end
function UI.face(kind, size) return Font:getFace(FACES[kind], size) end
function UI.gap(size) return VerticalSpan:new{ width = UI.px(size) } end
function UI.space(size) return HorizontalSpan:new{ width = UI.px(size) } end

function UI.text(text, kind, size, max_width, color)
    return TextWidget:new{
        text = BD.auto(text), face = UI.face(kind, size), max_width = max_width, fgcolor = color or Blitbuffer.COLOR_BLACK,
    }
end

-- Text over at most some lines.
function UI.lines(text, kind, size, width, lines, align)
    local box = TextBoxWidget:new{ text = BD.auto(text), face = UI.face(kind, size), width = width, alignment = align or "left", line_height = 0.15 }
    local limit = lines * box:getLineHeight()
    if box:getSize().h <= limit then return box end
    box:free()
    return TextBoxWidget:new{
        text = BD.auto(text), face = UI.face(kind, size), width = width, alignment = align or "left", line_height = 0.15,
        height = limit, height_adjust = true, height_overflow_show_ellipsis = true,
    }
end

function UI.icon(name, size)
    return IconWidget:new{ file = "plugins/folyux.koplugin/icons/" .. name .. ".svg", width = UI.px(size), height = UI.px(size) }
end

function UI.rule(width, thick, color)
    return LineWidget:new{ background = color or UI.LINE, dimen = Geom:new{ w = width, h = thick or Size.line.thin } }
end

function UI.center(width, height, widget)
    return CenterContainer:new{ dimen = Geom:new{ w = width, h = height }, widget }
end

-- One thing at the left and one at the right of a line.
function UI.between(width, left, right)
    local l, r = left:getSize(), right:getSize()
    local h = math.max(l.h, r.h)
    return HorizontalGroup:new{
        LeftContainer:new{ dimen = Geom:new{ w = width - r.w, h = h }, left },
        CenterContainer:new{ dimen = Geom:new{ w = r.w, h = h }, right },
    }
end

-- Things below each other. Leaves out those that are false or nil.
function UI.column(align, ...)
    local group = VerticalGroup:new{ align = align }
    for i = 1, select("#", ...) do
        local widget = select(i, ...)
        if widget then group[#group + 1] = widget end
    end
    return group
end

-- A thin line, thicker where the book has been read.
UI.Progress = Widget:extend{ width = 0, part = 0 }
function UI.Progress:getSize() return Geom:new{ w = self.width, h = UI.px(4) } end
function UI.Progress:paintTo(bb, x, y)
    local h, thin = UI.px(4), math.max(1, UI.px(1))
    self.dimen = Geom:new{ x = x, y = y, w = self.width, h = h }
    bb:paintRect(x, y + math.floor((h - thin) / 2), self.width, thin, UI.LINE)
    local read = math.floor(self.width * math.max(0, math.min(1, self.part)) + 0.5)
    if read > 0 then bb:paintRect(BD.mirroredUILayout() and x + self.width - read or x, y, read, h, Blitbuffer.COLOR_BLACK) end
end

-- On or off.
UI.Switch = Widget:extend{ on = false, off_limits = false } -- off_limits: can't be changed now
function UI.Switch:getSize() return Geom:new{ w = UI.px(38), h = UI.px(22) } end
function UI.Switch:paintTo(bb, x, y)
    local w, h, line = UI.px(38), UI.px(22), math.max(2, UI.px(2))
    self.dimen = Geom:new{ x = x, y = y, w = w, h = h }
    local r = math.floor(h / 2)
    local gray = self.off_limits and Blitbuffer.COLOR_GRAY or UI.GRAY
    if self.on then
        bb:paintRoundedRect(x, y, w, h, self.off_limits and gray or Blitbuffer.COLOR_BLACK, r)
    else
        bb:paintRoundedRect(x, y, w, h, gray, r)
        bb:paintRoundedRect(x + line, y + line, w - 2 * line, h - 2 * line, Blitbuffer.COLOR_WHITE, r - line)
    end
    local knob = r - 2 * line
    bb:paintCircle(self.on and x + w - r or x + r, y + r, knob, self.on and Blitbuffer.COLOR_WHITE or gray)
end

--[[--
A line with a knob, moved by sliding or tapping. callback(value) runs while sliding, done(value)
when the finger is lifted.
]]
UI.Slider = InputContainer:extend{ width = 0, value = 0, min = 0, max = 100, parent = nil, callback = nil, done = nil }
function UI.Slider:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = self.width, h = UI.px(44) }
    local range = function() return self.dimen end
    self.ges_events = {
        SlideTap = { GestureRange:new{ ges = "tap", range = range } },
        SlidePan = { GestureRange:new{ ges = "pan", range = range } },
        SlideHoldPan = { GestureRange:new{ ges = "hold_pan", range = range } },
        SlideEnd = { GestureRange:new{ ges = "pan_release", range = range } },
        SlideHoldEnd = { GestureRange:new{ ges = "hold_release", range = range } },
        SlideSwipe = { GestureRange:new{ ges = "swipe", range = range } },
    }
end
function UI.Slider:getSize() return self.dimen end
function UI.Slider:paintTo(bb, x, y)
    self.dimen.x, self.dimen.y = x, y
    local r, thin, thick = UI.px(9), math.max(1, UI.px(1)), UI.px(4)
    local middle, length = y + math.floor(self.dimen.h / 2), self.width - 2 * r
    local part = self.max > self.min and (self.value - self.min) / (self.max - self.min) or 0
    if self.inverse then part = 1 - part end
    local knob = x + r + math.floor(length * part + 0.5)
    bb:paintRect(x + r, middle - math.floor(thin / 2), length, thin, UI.GRAY)
    local from, to = x + r, knob
    if self.inverse then from, to = knob, x + r + length end
    bb:paintRect(from, middle - math.floor(thick / 2), to - from, thick, Blitbuffer.COLOR_BLACK)
    bb:paintCircle(knob, middle, r, Blitbuffer.COLOR_BLACK)
end
function UI.Slider:slide(pos, finished)
    local r = UI.px(9)
    local part = math.max(0, math.min(1, (pos.x - self.dimen.x - r) / (self.width - 2 * r)))
    if self.inverse then part = 1 - part end
    local value = math.floor(self.min + part * (self.max - self.min) + 0.5)
    if value ~= self.value then
        self.value = value
        if self.callback then self.callback(value) end
        UIManager:setDirty(self.parent, function() return "fast", self.dimen end)
    end
    if finished and self.done then self.done(value) end
    return true
end
function UI.Slider:onSlideTap(_, ges) return self:slide(ges.pos, true) end
function UI.Slider:onSlidePan(_, ges) return self:slide(ges.pos) end
UI.Slider.onSlideHoldPan = UI.Slider.onSlidePan
UI.Slider.onSlideEnd = UI.Slider.onSlideTap
UI.Slider.onSlideHoldEnd = UI.Slider.onSlideTap
-- A quick slide arrives as a swipe, with its start as the position.
function UI.Slider:onSlideSwipe(_, ges)
    if ges.direction ~= "east" and ges.direction ~= "west" then return end
    return self:slide(ges.end_pos or { x = ges.pos.x + (ges.direction == "east" and 1 or -1) * ges.distance }, true)
end

-- A line to tap in a list: text, a second line below it, and at the right a switch or a value.
-- step(direction): a value with − and +, which are kept in cells.
function UI.row(row, width, height, cells)
    local px = UI.px
    local right
    if row.step then
        right = HorizontalGroup:new{ align = "center" }
        for _, side in ipairs{ { -1, "−", "_less" }, { 0 }, { 1, "+", "_more" } } do
            local part = side[1] == 0 and UI.center(px(66), height - 1, UI.text(row.value, "sans", 16, px(66)))
                or UI.tapArea(row.id .. side[3], UI.text(side[2], "sans", 24), px(48), height - 1, function() row.step(side[1]) end)
            if side[1] ~= 0 and cells then cells[row.id .. side[3]] = part end
            table.insert(right, part)
        end
    elseif row.on ~= nil then right = UI.Switch:new{ on = row.on }
    else right = UI.text(row.value or "›", "sans", 15, math.floor(width * 0.45), row.value and row.value ~= "›" and UI.GRAY or nil) end
    local room = width - right:getSize().w - px(16)
    local name = row.face and TextWidget:new{ text = BD.auto(row.text), face = row.face, max_width = room } or UI.text(row.text, "serif", 17, room)
    local left = UI.column("left", name, row.note and UI.text(row.note, "sans", 12, room, UI.GRAY))
    return UI.Tap:new{
        id = row.id, callback = row.callback or function() end, hold_callback = row.hold,
        UI.column("left", UI.center(width, height - 1, UI.between(width, left, right)), UI.rule(width, 1, Blitbuffer.COLOR_LIGHT_GRAY)),
    }
end

-- ‹ 2 of 5 ›
function UI.pager(width, page, pages, turn, cells)
    local px = UI.px
    local row = HorizontalGroup:new{}
    for _, step in ipairs{ -1, 0, 1 } do
        if step == 0 then
            table.insert(row, UI.center(px(110), px(44), UI.text(page .. " of " .. pages, "sans", 14)))
        else
            local possible = page + step >= 1 and page + step <= pages
            local area = UI.tapArea("turn", UI.text(step < 0 and "‹" or "›", "sans", 26, nil, not possible and Blitbuffer.COLOR_LIGHT_GRAY or nil),
                px(70), px(44), function() turn(step) end)
            cells[step < 0 and "previous" or "next"] = area
            table.insert(row, area)
        end
    end
    return UI.center(width, px(44), row)
end

-- Words side by side to choose from, the chosen one underlined.
function UI.words(list, current, callback, cells, prefix)
    local px, row = UI.px, HorizontalGroup:new{ align = "top" }
    for _, item in ipairs(list) do
        local on = current == item[1]
        local text = UI.text(item[2], on and "strong" or "sans", 14, nil, not on and UI.GRAY or nil)
        local area = UI.Tap:new{
            callback = function() callback(item[1]) end,
            HorizontalGroup:new{
                VerticalGroup:new{
                    UI.gap(9), text, UI.gap(3),
                    UI.rule(text:getSize().w, px(2), on and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_WHITE), UI.gap(6),
                },
                UI.space(18),
            },
        }
        cells[prefix .. item[1]] = area
        table.insert(row, area)
    end
    return row
end

function UI.message(text, timeout)
    UIManager:show(require("ui/widget/infomessage"):new{ text = text, timeout = timeout })
end

-- A cover inside a box, or the title when there is none. wanted: collects covers that still have to be read.
function UI.cover(book, w, h, wanted)
    local border = Size.border.thin
    local bb, missing
    if book.file then bb, missing = Covers.get(book.file, w - 2 * border, h - 2 * border) end
    if missing and wanted then wanted[#wanted + 1] = { book.file, w - 2 * border, h - 2 * border } end
    local inside
    if bb then
        inside = ImageWidget:new{ image = bb, image_disposable = true, width = bb:getWidth(), height = bb:getHeight() }
    else
        local small = w < UI.px(90)
        local inner = w - UI.px(small and 8 or 20)
        inside = UI.center(w - 2 * border, h - 2 * border, UI.column("center",
            UI.lines(book.title, "bold", small and 9 or (w > UI.px(180) and 20 or 13), inner, small and 3 or 5, "center"),
            book.author and not small and UI.gap(8),
            book.author and not small and UI.lines(book.author, "italic", w > UI.px(180) and 14 or 11, inner, 2, "center")
        ))
    end
    return FrameContainer:new{ bordersize = border, color = UI.GRAY, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE, inside }
end

--[[--
One page of covers with some text below each. Returns it, how many fit on a page, and the size of a cover.
window: has cells and wanted. cover(item): file, title, author. lines(item): { text, face, size, colour } each.
]]
function UI.coverGrid(o)
    local px, count = UI.px, #o.lines(o.items[1])
    local rows = math.max(1, math.floor(o.height / px(171 + 22 * count) + 0.3))
    local note_h, row_gap = px(22 * count + 2), px(12)
    local cover_h = math.floor((o.height - (rows - 1) * row_gap) / rows) - note_h
    local cover_w = math.floor(cover_h * 2 / 3)
    local columns = math.max(2, math.floor((o.width + px(14)) / (cover_w + px(14))))
    local gap = math.floor((o.width - columns * cover_w) / (columns - 1))
    local first = (o.page - 1) * rows * columns
    local page = VerticalGroup:new{ align = "left" }
    for r = 1, rows do
        local row = HorizontalGroup:new{ align = "bottom" }
        for c = 1, columns do
            local i = first + (r - 1) * columns + c
            local item = o.items[i]
            if not item then break end
            local below = VerticalGroup:new{}
            for _, line in ipairs(o.lines(item)) do table.insert(below, UI.text(line[1], line[2], line[3], cover_w, line[4])) end
            local cell = UI.Tap:new{
                callback = function() o.tap(item) end,
                hold_callback = o.hold and function() o.hold(item) end,
                VerticalGroup:new{
                    BottomContainer:new{ dimen = Geom:new{ w = cover_w, h = cover_h }, UI.cover(o.cover(item), cover_w, cover_h, o.window.wanted) },
                    UI.center(cover_w, note_h, below),
                },
            }
            o.window.cells[o.id .. i] = cell
            if c > 1 then table.insert(row, HorizontalSpan:new{ width = gap }) end
            table.insert(row, cell)
        end
        if #row > 0 then
            if r > 1 then table.insert(page, VerticalSpan:new{ width = row_gap }) end
            table.insert(page, row)
        end
    end
    local border = 2 * Size.border.thin
    return page, rows * columns, cover_w - border, cover_h - border
end

-- A button with a thin frame, used sparingly.
function UI.button(id, text, width, callback)
    local label = UI.text(text, "strong", 16, width)
    return UI.Tap:new{
        id = id, callback = callback,
        FrameContainer:new{
            bordersize = Size.border.button, radius = UI.px(4), padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
            UI.center(width - 2 * Size.border.button, UI.px(44), label),
        },
    }
end

-- Something small to tap, with room around it for a finger. edge: the widget itself touches the right margin.
function UI.tapArea(id, widget, width, height, callback, edge)
    local dimen = Geom:new{ w = width, h = height }
    return UI.Tap:new{
        id = id, callback = callback,
        edge and RightContainer:new{ dimen = dimen, widget } or CenterContainer:new{ dimen = dimen, widget },
    }
end

--[[--
Makes a full-screen window class follow the screen when it turns, whoever turned it.
The class has init(), refresh(mode) and self.dimen, and sets self.closed when it is closed.
]]
function UI.followScreen(class)
    local paint = class.paintTo
    class.follows_screen = true
    function class:onSetRotationMode()
        if self.turning then return end -- told twice about the same turn
        self.turning = true
        UIManager:nextTick(function()
            self.turning = nil
            self:refresh("full")
        end)
    end
    -- Not every turn is announced. A page is never drawn in the shape of the screen before.
    function class:paintTo(...)
        if self.dimen.w ~= Screen:getWidth() or self.dimen.h ~= Screen:getHeight() then
            self:free()
            self:init()
            UIManager:nextTick(function() if not self.closed then UIManager:setDirty(self, "full") end end)
        end
        return paint(self, ...)
    end
end

return UI
