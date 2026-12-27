-- The person's own labels for highlights. A highlight keeps the id, the settings keep the name, so renaming
-- touches no book. Loaded only when labels are switched on.
local ButtonDialog = require("ui/widget/buttondialog")
local UIManager = require("ui/uimanager")
local util = require("util")
local Prefs = require("folyux_prefs")

local Labels = {}
local LONGEST = 24

local function data() return Prefs.get("labels") or { next = 1, list = {} } end

local function clean(name)
    local chars = util.splitToChars(util.trim((name or ""):gsub("%s+", " ")))
    return util.trim(table.concat(chars, "", 1, math.min(#chars, LONGEST)))
end

local function named(list, name)
    local lower = util.stringLower(name)
    for _, label in ipairs(list) do if util.stringLower(label.name) == lower then return label end end
end

local function find(list, id)
    for i, label in ipairs(list) do if label.id == id then return label, i end end
end

function Labels.on() return Prefs.get("highlight_labels") end

function Labels.list() return data().list end -- in the order they were made

-- nil for a label that was deleted.
function Labels.name(id)
    local label = find(Labels.list(), id)
    return label and label.name
end

-- Returns its id, the old one for a name that is there already, or nil for an empty name.
function Labels.add(name)
    name = clean(name)
    if name == "" then return end
    local all = data()
    local label = named(all.list, name)
    if label then return label.id end
    local id = all.next
    all.list[#all.list + 1], all.next = { id = id, name = name }, id + 1 -- never used again
    Prefs.set("labels", all)
    return id
end

function Labels.rename(id, name)
    name = clean(name)
    local all = data()
    local label, other = find(all.list, id), named(all.list, name)
    if name == "" or not label or other and other ~= label then return false end
    label.name = name
    Prefs.set("labels", all)
    return true
end

function Labels.remove(id)
    local all = data()
    local label, i = find(all.list, id)
    if not label then return end
    table.remove(all.list, i)
    Prefs.set("labels", all)
end

-- Asks for a name. take(text) returns the label's id, or nil to keep asking.
function Labels.ask(title, input, take, done, cancel)
    local dialog
    dialog = require("ui/widget/inputdialog"):new{
        title = title, input = input,
        buttons = { {
            { text = "Cancel", id = "close", callback = function()
                UIManager:close(dialog)
                if cancel then cancel() end
            end },
            { text = "Save", is_enter_default = true, callback = function()
                local id = take(dialog:getInputText())
                if not id then return end
                UIManager:close(dialog)
                done(id)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

--[[--
No label, one of the labels, or a new one.
o: done(id), cancel(), show(dialog) is told each window that opens, current (0 for no label), width, anchor(dialog)
]]
function Labels.pick(o)
    local dialog
    local function button(text, id)
        return { text = (o.current == (id or 0) and "●  " or "") .. text, callback = function()
            UIManager:close(dialog)
            o.done(id)
        end }
    end
    local list = Labels.list()
    local buttons = { { button("No label") } }
    local per_row = #list > 4 and 2 or 1
    for i, label in ipairs(list) do
        if (i - 1) % per_row == 0 then buttons[#buttons + 1] = {} end
        table.insert(buttons[#buttons], button(label.name, label.id))
    end
    local new = { text = "New label…", callback = function()
        UIManager:close(dialog)
        o.show(Labels.ask("New label", nil, Labels.add, o.done, o.cancel))
    end }
    if #list > 14 then table.insert(buttons[1], new) else buttons[#buttons + 1] = { new } end -- so many have to be scrolled
    dialog = ButtonDialog:new{
        buttons = buttons, rows_per_page = 8, width = o.width,
        anchor = o.anchor and function() return o.anchor(dialog) end,
        tap_close_callback = o.cancel,
    }
    o.show(dialog)
    UIManager:show(dialog, "[ui]")
end

return Labels
