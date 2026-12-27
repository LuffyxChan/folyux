--[[--
The small dictionary card: the word, its meaning, and one row of buttons, near the word that was tapped.

KOReader's own window (DictQuickLookup) does the rest: patches/koreader/07-lookup-card.patch lets it ask
this file for its layout. "More" opens that window with everything it can do.
]]
local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local MovableContainer = require("ui/widget/container/movablecontainer")
local Screen = require("device").screen
local Size = require("ui/size")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local UI = require("folyux_ui")
local _ = require("gettext")

local Card = { LINE_HEIGHT = 0.45 } -- in letter heights; KOReader's is 0.3

-- The meaning, as high as it needs to be and at most `room` high.
local function meaning(self, room)
    local line = math.floor((1 + Card.LINE_HEIGHT) * self.content_face.size + 0.5)
    local most = math.max(3, math.floor(room / line))
    self.definition_line_height, self.definition_height = line, most * line
    self:_instantiateScrollWidget()
    if self.is_html then
        local widget = self.shw_widget
        local needed = widget:getSinglePageHeight() -- nil: more than one page
        needed = needed and needed + math.floor(line / 4)
        if needed and needed < self.definition_height then
            -- Nothing was drawn yet, so it only has to be told.
            self.definition_height = needed
            widget.height, widget.htmlbox_widget.dimen.h, widget.v_scroll_bar.height = needed, needed, needed
            widget[1]:resetLayout()
            widget.dimen = Geom:new(widget[1]:getSize())
        end
    else
        local lines = self.stw_widget.text_widget:getAllLineCount()
        if lines < most then
            self.stw_widget:free()
            self.definition_height = lines * line
            self:_instantiateScrollWidget()
        end
    end
    return self.text_widget
end

local function buttons(self)
    local pool, row = self:_getButtonPool(), {}
    if pool.highlight.enabled then
        if self.save_highlight then pool.highlight.text = _("Unhighlight") end
        row[#row + 1] = pool.highlight
    end
    if #self.results > 1 then
        row[#row + 1] = { id = "next_dict", text = "Next dictionary", callback = function() self:onChangeToNextDict() end }
    end
    row[#row + 1] = pool.wikipedia
    row[#row + 1] = { id = "more", text = "More", callback = function() Card.more(self) end }
    -- Long words get more room than short ones.
    local width, total, spans = self.content_width, 0, {}
    for i, button in ipairs(row) do
        local text = UI.text(button.text or button.text_func(), "sans", 15)
        spans[i] = text:getSize().w + UI.px(20)
        total = total + spans[i]
        text:free()
    end
    for i, button in ipairs(row) do
        button.font_face, button.font_size, button.font_bold = "cfont", 15, false
        button.width = math.floor(width * spans[i] / total)
    end
    return ButtonTable:new{ width = width, buttons = { row }, zero_sep = true, show_parent = self }
end

-- Below the word when there is room, else above it. Without a word on the page: in the middle.
local function place(self, height)
    local gap = UI.px(8)
    local top, bottom = Size.margin.default, Screen:getHeight() - Size.margin.default
    local view = self.ui and self.ui.view
    if view and view.footer_visible then bottom = bottom - view.footer:getHeight() end
    self.region = Geom:new{ x = 0, y = top, w = Screen:getWidth(), h = bottom - top }
    self.align = "center"
    if not self.word_boxes or #self.word_boxes == 0 then return end
    local first, last = math.huge, 0
    for _i, box in ipairs(self.word_boxes) do
        first, last = math.min(first, box.y), math.max(last, box.y + box.h)
    end
    if last + gap + height <= bottom then
        self.region.y, self.region.h, self.align = last + gap, bottom - last - gap, "top"
    elseif first - gap - height >= top then
        self.region.h, self.align = first - gap - top, "bottom"
    end
end

-- Builds what the window shows. Called once, and again for another dictionary's answer.
function Card.build(self)
    local px, border = UI.px, Size.border.window
    local sideways = Screen:getWidth() > Screen:getHeight()
    self.width = math.min(Screen:getWidth() - px(32), px(600))
    self.content_width = self.width - 2 * border - 2 * px(20)
    local width = self.content_width

    local close = UI.tapArea("close", UI.icon("close", 20), px(44), px(44), function() self:onClose() end, true)
    self.lookup_word_text = UI.text(self.displayword, "bold", 24, width - px(52))
    local head = UI.between(width, self.lookup_word_text, close)
    local source = self.dictionary or ""
    if #self.results > 1 then source = string.format("%d of %d  ·  %s", self.dict_index, #self.results, source) end
    local below = UI.text(source, "sans", 12, width, UI.GRAY)
    self.button_table = buttons(self)

    local others = 2 * border + px(8) + head:getSize().h + below:getSize().h + px(10) + px(10) + self.button_table:getSize().h
    local text = meaning(self, Screen:getHeight() * (sideways and 0.6 or 0.45) - others)
    self.height = others + self.definition_height
    place(self, self.height)

    self.definition_widget = FrameContainer:new{ padding = 0, margin = 0, bordersize = 0, text }
    self.dict_frame = FrameContainer:new{
        radius = Size.radius.window, bordersize = border, padding = 0, margin = 0, background = Blitbuffer.COLOR_WHITE,
        CenterContainer:new{
            dimen = Geom:new{ w = self.width - 2 * border, h = self.height - 2 * border },
            UI.column("left", UI.gap(8), head, below, UI.gap(10), self.definition_widget, UI.gap(10), self.button_table),
        },
    }
    -- What KOReader's code asks its title bar for.
    self.dict_title = self.dict_title or {
        dimen = Geom:new{}, setTitle = function() end, left_icon_tap_callback = function() Card.more(self) return true end,
        left_button = { image = { dimen = Geom:new{ x = self.region.x + px(16), y = self.region.y, w = 0, h = 0 } } },
    }
    self.movable = MovableContainer:new{
        ignore_events = { "swipe", "hold", "hold_release", "hold_pan", "touch", "pan", "pan_release" }, -- as in KOReader's window
        is_movable_with_keys = false,
        self.dict_frame,
    }
    self[1] = WidgetContainer:new{ align = self.align, dimen = self.region, self.movable }
end

-- Another dictionary's answer, which can be longer or shorter.
function Card.update(self)
    local before, moved, height = self.dict_frame.dimen:copy(), self.movable:getMovedOffset(), self.height
    self[1]:free()
    Card.build(self)
    self.movable:setMovedOffset(moved)
    -- A smaller card uncovers part of the page.
    UIManager:setDirty(self.height < height and "all" or self, function() return "ui", before:combine(self.dict_frame.dimen) end)
end

-- KOReader's full window with the same answers.
function Card.more(self)
    local full = require("ui/widget/dictquicklookup"):new{
        full_window = true, dict_index = self.dict_index, save_highlight = self.save_highlight,
        ui = self.ui, highlight = self.highlight, dialog = self.dialog, word = self.word, selected_link = self.selected_link,
        results = self.results, word_boxes = self.word_boxes, preferred_dictionaries = self.preferred_dictionaries, is_wiki = self.is_wiki,
        refresh_callback = self.refresh_callback, html_dictionary_link_tapped_callback = self.html_dictionary_link_tapped_callback,
        dict_close_callback = self.dict_close_callback,
    }
    if self.save_highlight then
        local button = full.button_table:getButtonById("highlight")
        if button then button:setText(_("Unhighlight"), button.width) end
    end
    -- The full window does these when it closes.
    self.save_highlight, self.dict_close_callback = nil, nil
    if self.ui and self.ui.dictionary then self.ui.dictionary.dict_window = full end
    self:onClose(true)
    UIManager:show(full)
end

return Card
