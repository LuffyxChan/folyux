-- "Updates": what is installed, what is new, and the button to get it.
local Device = require("device")
local Event = require("ui/event")
local TextBoxWidget = require("ui/widget/textboxwidget")
local UIManager = require("ui/uimanager")
local Page = require("folyux_page")
local UI = require("folyux_ui")
local Update = require("folyux_update")
local Build = require("folyux_build")

local UpdatePage = Page:extend{ name = "folyux_updatepage", title = "Updates" }

local function megabytes(size) return string.format("%d MB", math.ceil(size / 1024 / 1024)) end

function UpdatePage:check()
    require("ui/network/manager"):runWhenConnected(function()
        if self.closed then return end
        self.failed = nil
        Update.check(function() self:refresh() end)
        self:refresh()
    end)
end

function UpdatePage:opened()
    if not Update.state and not Update.ready() and not self.failed then self:check() end
end

function UpdatePage:build(width, height)
    local px, info = UI.px, Build.info
    local found = Update.found()
    local small = math.min(width, px(260))
    local column = { UI.gap(20) }
    local function add(...) for _, widget in ipairs{ ... } do column[#column + 1] = widget end end
    local function button(id, text, callback)
        self.cells[id] = UI.button(id, text, small, callback)
        add(UI.gap(22), self.cells[id])
    end
    local function text(words, size, lines) add(UI.lines(words, "serif", size or 17, width, lines or 6)) end

    add(UI.text(found and info.name .. " " .. found.version or info.name .. " " .. info.version, "bold", 26, width), UI.gap(4))
    local problem = self.failed or Update.problem
    if Update.ready() and Build.way == "addon" then
        local restart = Device:canRestart()
        text("Downloaded and ready. Restart KOReader to install it. Your books and settings stay.")
        button("finish", restart and "Restart KOReader" or "Close KOReader", function()
            self:closeAll()
            UIManager:broadcastEvent(Event:new(restart and "Restart" or "Exit"))
        end)
    elseif Update.ready() then
        text("Downloaded and ready. Close Folyux and open it again to install it. That start takes " .. (found.small and "a moment" or "about half a minute")
            .. " longer. Your books and settings stay.")
        button("finish", "Close Folyux", function()
            self:closeAll()
            UIManager:broadcastEvent(Event:new("Exit"))
        end)
    elseif Update.state == "loading" then
        add(UI.text(Update.percent .. "% of " .. megabytes(found.size), "sans", 14, width, UI.GRAY), UI.gap(16),
            UI.Progress:new{ width = width, part = Update.percent / 100 }, UI.gap(16))
        text("Keep this page open while it downloads.")
        button("cancel", "Cancel", function()
            Update.stop()
            self:refresh()
        end)
    elseif Update.state == "checking" then
        text("Looking for a new version…")
    else
        if found then
            add(UI.text("You have " .. info.version .. "  ·  " .. megabytes(found.size) .. " to download", "sans", 14, width, UI.GRAY))
        elseif not problem and require("folyux_prefs").get("update_day") then
            text("You have the newest version.")
        end
        if problem then
            add(UI.gap(14))
            text(problem)
        end
        if found then
            button("load", "Update", function() self:load() end)
        else
            button("check", problem and "Try again" or "Check for updates", function() self:check() end)
        end
        if found and found.notes ~= "" then
            local used = 0
            for _, widget in ipairs(column) do used = used + widget:getSize().h end
            add(UI.gap(22), UI.rule(width), UI.gap(14), TextBoxWidget:new{
                text = found.notes, face = UI.face("serif", 16), width = width, height = math.max(px(60), height - used - px(44)),
                height_adjust = true, height_overflow_show_ellipsis = true,
            })
        end
    end
    return UI.column("left", unpack(column))
end

function UpdatePage:load()
    require("ui/network/manager"):runWhenConnected(function()
        if self.closed then return end
        self.failed = nil
        Update.load(function() self:refresh() end)
    end)
end

-- Leaving the page ends the download, so ask first.
function UpdatePage:leave(go)
    if Update.state ~= "loading" then return go(self) end
    UIManager:show(require("ui/widget/confirmbox"):new{
        text = "Stop the download?", ok_text = "Stop", cancel_text = "Keep going",
        ok_callback = function() go(self) end,
    })
end

function UpdatePage:goBack() self:leave(Page.goBack) end
function UpdatePage:closeAll() self:leave(Page.closeAll) end

function UpdatePage:onSuspend()
    if Update.state ~= "loading" then return end
    Update.stop()
    Update.problem = "The download stopped because the " .. Build.device .. " went to sleep."
    self:refresh()
end

function UpdatePage:onCloseWidget()
    self.closed = true
    Update.stop()
end

function UpdatePage.open(parent)
    local page = Page.show(UpdatePage, { parent = parent, failed = Update.failed(true) })
    local home = page.failed and require("folyux_home").instance
    if home then home:refresh() end -- it said so too
    return page
end

return UpdatePage
