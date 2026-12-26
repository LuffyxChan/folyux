--[[--
Panel by panel: holding a comic's panel shows it as large as the screen allows, a tap shows the next one.

The page is looked at in a small copy. White (or black) gaps cut it into rows and columns, and where no
straight gap goes through, pieces that do not touch each other are separate panels. When nothing clear
is found, the whole page is one panel. In two-page view, both pages are looked at together, so that a
drawing across them stays in one piece. All this happens only when a panel is held, not while reading.
]]
local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Event = require("ui/event")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local UIManager = require("ui/uimanager")
local ffi = require("ffi")
local logger = require("logger")
local Spreads = require("folyux_spreads")
local Screen = Device.screen

local Panels = {}

local SMALL = 300 -- width of the small copy

--[[--
Finds the panels in a small copy of a page.
white, black: arrays of w * h bytes, 0 where the page is white (black), so where such a gap could be.
rtl: reading direction. fine: grey levels at twice the size, for
slanted gaps, which are too narrow to be seen in the small copy. ranges: { first x, last x } of each part to be read by itself, in order.
Returns a list of { x, y, w, h } in reading order.
]]
function Panels.find(white, black, w, h, rtl, ranges, fine)
    local min_w, min_h = math.floor(SMALL * 0.12), math.floor(h * 0.08)

    -- The part of a rectangle that has something in it.
    local function trim(ink, x0, y0, x1, y1)
        local a, b, c, d = x1, y1, x0 - 1, y0 - 1
        for y = y0, y1 do
            local row = y * w
            for x = x0, x1 do
                if ink[row + x] == 1 then
                    if x < a then a = x end
                    if x > c then c = x end
                    if y < b then b = y end
                    d = y
                end
            end
        end
        if c < a then return end
        return a, b, c, d
    end

    -- Cuts along gaps. across: gaps from left to right. A line may cross a speech bubble that sticks out
    -- into the gap, but not a panel: that has its frame at both ends of the line.
    local function cut(ink, x0, y0, x1, y1, across, widest)
        local from, to = across and y0 or x0, across and y1 or x1
        local a, b = across and x0 or y0, across and x1 or y1
        local length = b - a + 1
        local allowed, edge = math.floor(length * 0.05), math.max(2, math.floor(length * 0.04))
        local parts, start, gap = {}, from, nil
        for i = from, to + 1 do
            local blank = false
            if i <= to then
                local count, first, last = 0, nil, nil
                local at, step = across and i * w + a or a * w + i, across and 1 or w
                for j = 0, length - 1 do
                    if ink[at + j * step] == 1 then
                        count, first, last = count + 1, first or j, j
                        if count > allowed then break end
                    end
                end
                blank = count == 0 or count <= allowed and first >= edge and last < length - edge
            end
            if blank then
                gap = gap or i
            elseif gap then
                if i - gap >= widest then
                    parts[#parts + 1] = { start, gap - 1 }
                    start = i
                end
                gap = nil
            end
        end
        parts[#parts + 1] = { start, to }
        -- Thin pieces, such as a line of text, belong to their neighbour.
        local least = across and min_h or min_w
        local i = 1
        while i <= #parts and #parts > 1 do
            local part = parts[i]
            if part[2] - part[1] + 1 < least then
                local before, after = parts[i - 1], parts[i + 1]
                if before and (not after or part[1] - before[2] <= after[1] - part[2]) then before[2] = part[2] else after[1] = part[1] end
                table.remove(parts, i)
                i = 1
            else
                i = i + 1
            end
        end
        return parts
    end

    -- A slanted gap from one side to the other: a white line with the frames of two panels beside it.
    -- It is open at both ends, where a line inside a panel meets its frame. Straight gaps are found by cut().
    -- Returns where it starts and how far it moves on the way.
    local function slanted(x0, y0, x1, y1, across)
        local from, to = 2 * (across and y0 or x0), 2 * (across and y1 or x1) + 1
        local a, b = 2 * (across and x0 or y0), 2 * (across and x1 or y1) + 1
        local length, least = b - a + 1, 2 * (across and min_h or min_w)
        if to - from + 1 < 2 * least then return end
        local along, step = across and 1 or 2 * w, across and 2 * w or 1
        -- 128 places on the line, not from one end to the other but in jumps, so that most lines are
        -- ruled out after a few looks.
        local places, count = ffi.new("int[128]"), 128
        for k = 0, count - 1 do places[k] = math.floor(((k * 53) % count + 0.5) * length / count) end
        local most, best, best_at, best_move = math.floor(length * 0.25), 0, nil, nil
        local shifts = ffi.new("int[128]")
        for move = -most, most, 3 do
            local straight = math.abs(move) < 0.02 * length
            for k = 0, count - 1 do shifts[k] = (a + places[k]) * along + math.floor(move * places[k] / length + 0.5) * step end
            for i = from + least - math.min(0, move), straight and 0 or to - least - math.max(0, move) do
                local bad = 0
                for k = 0, count - 1 do
                    if fine[shifts[k] + i * step] <= 190 then
                        bad = bad + 1
                        if bad > 4 then break end
                    end
                end
                for j = 0, bad <= 4 and 9 or -1 do
                    if fine[(a + j) * along + i * step] <= 190 or fine[(b - j) * along + (i + move) * step] <= 190 then bad = count break end
                end
                if bad <= 4 then
                    local before, after = 0, 0
                    for beside = 2, 9 do
                        local m, n = 0, 0
                        for k = 0, count - 1 do
                            if fine[shifts[k] + (i - beside) * step] < 100 then m = m + 1 end
                            if fine[shifts[k] + (i + beside) * step] < 100 then n = n + 1 end
                        end
                        before, after = math.max(before, m), math.max(after, n)
                    end
                    local score = math.min(before, after) - bad
                    if score > 0.33 * count and score > best then best, best_at, best_move = score, i, move end
                end
            end
        end
        if best_at then return best_at / 2, best_move / 2, a / 2, length / 2 end
    end

    -- Copies without what lies on the other side of a slanted gap.
    local function side(ink, across, at, move, a, length, after)
        local out = ffi.new("uint8_t[?]", w * h)
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local i, j = across and y or x, (across and x or y) - a
                if (i > at + move * j / length) == after then out[y * w + x] = ink[y * w + x] end
            end
        end
        return out
    end

    -- Pieces that do not touch each other.
    local function pieces(ink, x0, y0, x1, y1)
        local seen, stack, list = ffi.new("uint8_t[?]", w * h), ffi.new("int32_t[?]", w * h), {}
        for y = y0, y1 do
            for x = x0, x1 do
                local at = y * w + x
                if ink[at] == 1 and seen[at] == 0 then
                    local n, a, b, c, d = 1, x, y, x, y
                    stack[0], seen[at] = at, 1
                    while n > 0 do
                        n = n - 1
                        local p = stack[n]
                        local px = p % w
                        local py = (p - px) / w
                        if px < a then a = px elseif px > c then c = px end
                        if py < b then b = py elseif py > d then d = py end
                        for ny = math.max(y0, py - 1), math.min(y1, py + 1) do
                            for nx = math.max(x0, px - 1), math.min(x1, px + 1) do
                                local q = ny * w + nx
                                if ink[q] == 1 and seen[q] == 0 then
                                    seen[q] = 1
                                    stack[n] = q
                                    n = n + 1
                                end
                            end
                        end
                    end
                    if c - a + 1 >= min_w and d - b + 1 >= min_h then list[#list + 1] = { x = a, y = b, w = c - a + 1, h = d - b + 1 } end
                end
            end
        end
        -- What lies mostly inside something larger is part of it.
        for i = #list, 1, -1 do
            for j, other in ipairs(list) do
                if i ~= j and other.w * other.h >= list[i].w * list[i].h then
                    local one = list[i]
                    local ow = math.min(one.x + one.w, other.x + other.w) - math.max(one.x, other.x)
                    local oh = math.min(one.y + one.h, other.y + other.h) - math.max(one.y, other.y)
                    if ow > 0 and oh > 0 and ow * oh > 0.45 * one.w * one.h then
                        table.remove(list, i)
                        break
                    end
                end
            end
        end
        -- Together they have to hold most of the drawing, or panels were missed.
        local all, held = 0, 0
        for y = y0, y1, 2 do
            for x = x0, x1, 2 do
                if ink[y * w + x] == 1 then
                    all = all + 1
                    for _, box in ipairs(list) do
                        if x >= box.x and x < box.x + box.w and y >= box.y and y < box.y + box.h then
                            held = held + 1
                            break
                        end
                    end
                end
            end
        end
        if #list < 2 or held < 0.9 * all then return end
        -- Above comes first, then the side where reading starts.
        local function above(a, b) return a.y + a.h <= b.y + 0.5 * math.min(a.h, b.h) end
        local function before(a, b)
            if above(a, b) then return true end
            if above(b, a) then return false end
            local ca, cb = a.x + a.w / 2, b.x + b.w / 2
            if rtl then return ca > cb end
            return ca < cb
        end
        local ordered = {}
        while #list > 0 do
            local best, least
            for i, box in ipairs(list) do
                local earlier = 0
                for j, other in ipairs(list) do if i ~= j and before(other, box) then earlier = earlier + 1 end end
                if not least or earlier < least or earlier == least and box.y < list[best].y then best, least = i, earlier end
            end
            ordered[#ordered + 1] = table.remove(list, best)
        end
        return ordered
    end

    local out = {}
    local function divide(white, black, x0, y0, x1, y1, depth)
        x0, y0, x1, y1 = trim(white, x0, y0, x1, y1)
        if not x0 then return end
        -- White gaps first. Some pages, or parts of one, have black gaps instead.
        for round = 1, depth < 8 and 3 or 0 do
            local ink = round % 2 == 1 and white or black
            local a, b, c, d = trim(ink, x0, y0, x1, y1)
            if a and round < 3 then
                local widest = ink == black and 3 or 2
                local parts = cut(ink, a, b, c, d, true, widest)
                if #parts > 1 then
                    for _, part in ipairs(parts) do divide(white, black, a, part[1], c, part[2], depth + 1) end
                    return
                end
                parts = cut(ink, a, b, c, d, false, widest)
                if #parts > 1 then
                    for i = 1, #parts do
                        local part = parts[rtl and #parts - i + 1 or i]
                        divide(white, black, part[1], b, part[2], d, depth + 1)
                    end
                    return
                end
            elseif a and fine then
                for _, across in ipairs{ false, true } do
                    local at, move, start, length = slanted(a, b, c, d, across)
                    if at then
                        local later = not across and rtl or false -- the right side comes first in manga
                        for _, after in ipairs{ later, not later } do
                            divide(side(white, across, at, move, start, length, after), side(black, across, at, move, start, length, after), a, b, c, d, depth + 1)
                        end
                        return
                    end
                end
            end
        end
        for _, box in ipairs(pieces(white, x0, y0, x1, y1) or { { x = x0, y = y0, w = x1 - x0 + 1, h = y1 - y0 + 1 } }) do
            if box.w >= min_w / 2 and box.h >= min_h / 2 then out[#out + 1] = box end
        end
    end
    for _, range in ipairs(ranges or { { 0, w - 1 } }) do divide(white, black, range[1], 0, range[2], h - 1, 0) end
    -- So many small parts are not panels.
    if #out > 14 * (ranges and #ranges or math.ceil(w / SMALL / 1.2)) then return {} end
    return out
end

-- One or two pages side by side, at the height of the first. Everything below is measured in this layout.
function Panels.layout(document, pages, rtl)
    local layout = { w = 0 }
    for i = 1, #pages do
        local number = pages[rtl and #pages - i + 1 or i]
        local size = document:getNativePageDimensions(number)
        layout.h = layout.h or document:getNativePageDimensions(pages[1]).h
        local scale = layout.h / size.h
        layout[i] = { page = number, x = layout.w, w = size.w * scale, scale = scale }
        layout.w = layout.w + size.w * scale
    end
    return layout
end

-- The small copy, as Panels.find wants it.
function Panels.look(document, layout, rtl)
    local DrawContext = require("ffi/drawcontext")
    local first = layout[1]
    local zoom = SMALL / (first.w / (first.w > layout.h * 1.2 and 2 or 1))
    local h, w = math.floor(layout.h * zoom), 0
    for _, part in ipairs(layout) do
        part.small_x, part.small_w = w, math.floor(part.w * zoom)
        w = w + part.small_w
    end
    local white, black, fine = ffi.new("uint8_t[?]", w * h), ffi.new("uint8_t[?]", w * h), ffi.new("uint8_t[?]", 4 * w * h)
    for _, part in ipairs(layout) do
        local page = document._document:openPage(part.page)
        local dc = DrawContext.new()
        dc:setZoom(2 * zoom * part.scale)
        local bb = page:draw_new(dc, 2 * part.small_w, 2 * h, 0, 0)
        page:close()
        if bb:getType() ~= Blitbuffer.TYPE_BB8 then
            local gray = Blitbuffer.new(2 * part.small_w, 2 * h, Blitbuffer.TYPE_BB8)
            gray:blitFrom(bb, 0, 0, 0, 0, 2 * part.small_w, 2 * h)
            bb:free()
            bb = gray
        end
        local data, stride = ffi.cast("uint8_t*", bb.data), tonumber(bb.stride)
        part.left, part.right = {}, {}
        for y = 0, 2 * h - 1 do ffi.copy(fine + y * 2 * w + 2 * part.small_x, data + y * stride, 2 * part.small_w) end
        for y = 0, h - 1 do
            local row = 4 * y * w + 2 * part.small_x
            for x = 0, part.small_w - 1 do
                local p, at = row + 2 * x, y * w + part.small_x + x
                local level = (fine[p] + fine[p + 1] + fine[p + 2 * w] + fine[p + 2 * w + 1]) / 4
                if level < 205 then white[at] = 1 end
                if level > 60 then black[at] = 1 end
                if x == 0 then part.left[y + 1] = level elseif x == part.small_w - 1 then part.right[y + 1] = level end
            end
        end
        bb:free()
    end
    -- Pages that are not one drawing are read one after the other.
    local ranges
    if layout[2] and Spreads.match(layout[1].right, layout[2].left) == 0 then
        ranges = {}
        for i = 1, #layout do
            local part = layout[rtl and #layout - i + 1 or i]
            ranges[i] = { part.small_x, part.small_x + part.small_w - 1 }
        end
    end
    return white, black, w, h, ranges, zoom, fine
end

-- Panels of one or two pages, in reading order, with a little room around them.
function Panels.ofPages(document, layout, rtl)
    local ok, list = pcall(function()
        local white, black, w, h, ranges, zoom, fine = Panels.look(document, layout, rtl)
        local out, room = {}, 0.008 * SMALL / zoom
        for _, box in ipairs(Panels.find(white, black, w, h, rtl, ranges, fine)) do
            local x, y = math.max(0, box.x / zoom - room), math.max(0, box.y / zoom - room)
            out[#out + 1] = {
                x = math.floor(x), y = math.floor(y),
                w = math.floor(math.min(layout.w, (box.x + box.w) / zoom + room) - x), h = math.floor(math.min(layout.h, (box.y + box.h) / zoom + room) - y),
            }
        end
        return out
    end)
    if not ok then logger.warn("Folyux: looking for panels failed:", list) end
    if not ok or #list == 0 then return { { x = 0, y = 0, w = layout.w, h = layout.h } } end
    return list
end

local Viewer = InputContainer:extend{ name = "folyux_panels", covers_fullscreen = true, ui = nil, page = 1, index = 1 }

function Viewer:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    local range = function() return self.dimen end
    self.ges_events = {}
    for _, kind in ipairs{ "tap", "swipe", "hold", "pinch", "spread", "two_finger_tap" } do
        self.ges_events[kind:gsub("_%a", string.upper):gsub("^%l", string.upper):gsub("_", "")] = { GestureRange:new{ ges = kind, range = range } }
    end
    if Device:hasKeys() then
        local group = Device.input.group
        self.key_events = { Close = { { group.Back } }, Next = { { group.PgFwd } }, Previous = { { group.PgBack } } }
    end
    self.known, self.layouts = {}, {}
    self.pairing = self.ui.folyux and self.ui.folyux.pairing
    self.rtl = self.ui.paging.document_settings.dual_page_mode_rtl ~= false
    self.count = self.ui.document:getPageCount()
end

-- The pages that are on the screen together with this one. The first of them stands for all.
function Viewer:pages(page)
    return self.pairing and self.pairing:isDual() and self.pairing:screenOf(page) or { page }
end

function Viewer:panels(page)
    if not self.known[page] then
        self.layouts[page] = Panels.layout(self.ui.document, self:pages(page), self.rtl)
        self.known[page] = Panels.ofPages(self.ui.document, self.layouts[page], self.rtl)
    end
    return self.known[page]
end

-- The panel after or before one, on this screen or the next. nil at the ends.
function Viewer:beside(page, index, step)
    index = index + step
    if self:panels(page)[index] then return page, index end
    local pages = self:pages(page)
    page = step > 0 and pages[#pages] + 1 or pages[1] - 1
    if page < 1 or page > self.count then return end
    page = self:pages(page)[1]
    return page, step > 0 and 1 or #self:panels(page)
end

-- Draws a panel as large as the screen allows. Returns the picture, its size, and whether it is ours to free.
function Viewer:draw(page, index, larger)
    local document, panel, layout = self.ui.document, self:panels(page)[index], self.layouts[page]
    local sw, sh, gamma = self.dimen.w * (larger or 1), self.dimen.h * (larger or 1), self.ui.view.state.gamma or 1.0
    -- Not without limit: a tiny panel would only get blurry.
    local zoom = math.min(sw / panel.w, sh / panel.h, 3 * math.min(sw / layout[1].w, sh / layout.h))
    local whole, only
    local w, h = math.floor(panel.w * zoom), math.floor(panel.h * zoom)
    for _, part in ipairs(layout) do
        local from, to = math.max(panel.x, part.x), math.min(panel.x + panel.w, part.x + part.w)
        if to - from >= 1 then
            local box = Geom:new{ x = (from - part.x) / part.scale, y = panel.y / part.scale, w = (to - from) / part.scale, h = panel.h / part.scale }
            local own = zoom * part.scale
            box.scaled_rect = document:transformRect(box, own, 0)
            local bb = document:renderPage(part.page, box, own, 0, gamma, 1.0, true).bb
            if from <= panel.x and to >= panel.x + panel.w then
                only = bb
                w, h = box.scaled_rect.w, box.scaled_rect.h
            else
                if not whole then
                    whole = Blitbuffer.new(w, h, bb:getType())
                    whole:fill(Blitbuffer.COLOR_WHITE)
                end
                local x = math.min(w - 1, math.floor((from - panel.x) * zoom + 0.5))
                whole:blitFrom(bb, x, 0, 0, 0, math.min(box.scaled_rect.w, w - x), math.min(box.scaled_rect.h, h))
            end
        end
    end
    return only or whole, w, h, whole ~= nil
end

function Viewer:show(page, index)
    self.page, self.index = page, index
    local bb, w, h, own = self:draw(page, index)
    if self.image then self.image:free() end
    -- A copy: the drawn part belongs to the page cache, which can drop it at any time.
    self.image = own and bb or bb:copy()
    self.w, self.h = w, h
    UIManager:setDirty(self, "partial")
    if self.ahead then UIManager:unschedule(self.ahead) end
    self.ahead = function()
        if self.closed then return end
        local next_page, next_index = self:beside(self.page, self.index, 1)
        if next_page then
            local ready, _, _, ours = self:draw(next_page, next_index)
            if ours then ready:free() end
        end
    end
    UIManager:scheduleIn(0.2, self.ahead)
end

function Viewer:paintTo(bb, x, y)
    bb:paintRect(x, y, self.dimen.w, self.dimen.h, Blitbuffer.COLOR_WHITE)
    local w, h = math.min(self.w, self.dimen.w), math.min(self.h, self.dimen.h)
    bb:blitFrom(self.image, x + math.floor((self.dimen.w - w) / 2), y + math.floor((self.dimen.h - h) / 2), 0, 0, w, h)
end

function Viewer:move(step)
    local page, index = self:beside(self.page, self.index, step)
    if page then
        self:show(page, index)
    else
        self:close()
        -- As with a normal page turn: the end of the chapter, or nothing at its start.
        if step > 0 then self.ui:handleEvent(Event:new("GotoViewRel", 1)) end
    end
    return true
end

function Viewer:onNext() return self:move(1) end
function Viewer:onPrevious() return self:move(-1) end

-- The side the previous page lies on goes back, the rest goes on.
function Viewer:onTap(_, ges)
    local part_x = (ges.pos.x - self.dimen.x) / self.dimen.w
    if self.rtl then part_x = 1 - part_x end
    return self:move(part_x < 0.25 and -1 or 1)
end

function Viewer:onSwipe(_, ges)
    if ges.direction == "west" or ges.direction == "east" then return self:move((ges.direction == "west") ~= self.rtl and 1 or -1) end
    return self:close()
end

function Viewer:onSpread()
    local ImageViewer = require("ui/widget/imageviewer")
    local bb, _, _, own = self:draw(self.page, self.index, 2)
    local viewer = ImageViewer:new{ image = own and bb or bb:copy(), image_disposable = true, with_title_bar = false, fullscreen = true, scale_factor = 1 }
    viewer.onTap = function(this) return this:onClose() or true end
    UIManager:show(viewer)
    return true
end

function Viewer:close()
    if not self.closed then UIManager:close(self, "partial") end
    return true
end

Viewer.onClose, Viewer.onHold, Viewer.onPinch, Viewer.onTwoFingerTap = Viewer.close, Viewer.close, Viewer.close, Viewer.close
function Viewer:onSuspend() self:close() end
function Viewer:onSetRotationMode() self:close() end
function Viewer:onScreenResize() self:close() end
function Viewer:onCloseDocument() self:close() end

function Viewer:onCloseWidget()
    if self.closed then return end
    self.closed = true
    UIManager:unschedule(self.ahead)
    if self.image then self.image:free() end
    self.image = nil
    -- Reading goes on where the panels ended.
    local ui = self.ui
    if not ui.document then return end
    for _, page in ipairs(self:pages(ui:getCurrentPage())) do if page == self.page then return end end
    ui:handleEvent(Event:new("GotoPage", self.page))
end

-- Opens the panel at a place on a page.
function Panels.open(ui, page, x, y)
    local viewer = Viewer:new{ ui = ui }
    local first = viewer:pages(page)[1]
    local list, index, nearest = viewer:panels(first), 1, nil
    for _, part in ipairs(viewer.layouts[first]) do
        if part.page == page then x, y = part.x + x * part.scale, y * part.scale end
    end
    for i, box in ipairs(list) do
        local dx = math.max(box.x - x, 0, x - box.x - box.w)
        local dy = math.max(box.y - y, 0, y - box.y - box.h)
        -- Of panels that lie over each other, the smaller one was meant.
        local far = dx * dx + dy * dy + box.w * box.h * 1e-9
        if not nearest or far < nearest then index, nearest = i, far end
    end
    viewer:show(first, index)
    UIManager:show(viewer, "partial")
    if not G_reader_settings:isTrue("folyux_panels_known") then
        G_reader_settings:makeTrue("folyux_panels_known")
        require("folyux_ui").message("Tap for the next panel, or at the other side for the one before.\nHold to go back to the page.", 6)
    end
    return true
end

function Panels.attach(ui)
    local highlight = ui.highlight
    if not highlight or highlight.folyux_panels then return end
    highlight.folyux_panels = true
    local Prefs = require("folyux_prefs")
    local original = highlight.onPanelZoom
    if Prefs.get("panels") then highlight.panel_zoom_enabled = true end
    highlight.onPanelZoom = function(self, arg, ges)
        if not Prefs.get("panels") then return original(self, arg, ges) end
        self:clear()
        local pos = self.view:screenToPageTransform(ges.pos)
        if not pos or not pos.page then return false end
        return Panels.open(ui, pos.page, pos.x, pos.y)
    end
end

return Panels
