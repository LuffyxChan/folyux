-- Loads the features that the first screen did not need. See folyux_light.lua.
local PluginLoader = require("pluginloader")
local UIManager = require("ui/uimanager")

local Later = {}

local function here()
    local Reader, Files = package.loaded["apps/reader/readerui"], package.loaded["apps/filemanager/filemanager"]
    return Reader and Reader.instance or Files and Files.instance
end

-- wanted(plugin) says which. ui: where they are added now; without it the next screen picks them up.
local function load(wanted, ui)
    -- Without our patches, KOReader has loaded everything already.
    if not PluginLoader.loadLater then return end
    local Light = require("folyux_light")
    local fresh = PluginLoader:loadLater(function(plugin) return wanted(plugin.name, Light.LATER[plugin.name]) end)
    if not ui or #fresh == 0 then return end
    -- What a feature wants done once the screen is put together. It already is, so that is right away.
    local lists = { "postInitCallback", "postReaderReadyCallback" }
    local before = {}
    for _, name in ipairs(lists) do before[name], ui[name] = ui[name], {} end
    for _, plugin in ipairs(fresh) do
        if ui.document or not plugin.is_doc_only then
            local ok, instance = PluginLoader:createPluginInstance(plugin, { ui = ui, dialog = ui.dialog, view = ui.view, document = ui.document })
            if ok then ui:registerModule(plugin.name, instance) end
        end
    end
    for _, name in ipairs(lists) do
        for _, callback in ipairs(ui[name]) do callback() end
        ui[name] = before[name]
    end
    ui.menu.tab_item_table = nil -- the full menu is put together again when it opens
end

function Later.all()
    load(function() return true end, here())
end

function Later.manga(ui)
    load(function(_, group) return group == "manga" end, ui)
end

-- One after another, once the first screen stands.
function Later.idle()
    local function step()
        local waiting
        for _, plugin in ipairs(PluginLoader.folyux_later or {}) do
            if require("folyux_light").LATER[plugin.name] == "idle" then
                waiting = plugin.name
                break
            end
        end
        local ui = here()
        if not waiting then return end
        if ui and ui.menu then load(function(name) return name == waiting end, ui) end
        UIManager:scheduleIn(0.3, step)
    end
    UIManager:scheduleIn(3, step)
end

-- A document with fixed pages may be a comic: what comics need has to be there before the reader is put together.
local ReaderUI = require("apps/reader/readerui")
local init = ReaderUI.init
function ReaderUI:init(...)
    if self.document and self.document.info and self.document.info.has_pages then Later.manga() end
    return init(self, ...)
end

return Later
