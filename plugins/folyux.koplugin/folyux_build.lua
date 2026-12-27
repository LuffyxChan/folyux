-- What kind of build this is: our own app with its patches, or an add-on in KOReader. The one place that knows.
local Device = require("device")
local PluginLoader = require("pluginloader")

local ok, info = pcall(require, "folyux_info")
-- A folder copied from the source has no such file. No version is claimed then.
if not ok then
    info = { name = "Folyux", id = "folyux", repo = "LuffyxChan/folyux", tagline = "A reader for books and manga", credits = "Folyux (AGPL-3.0)" }
end

local Build = { info = info, patched = PluginLoader.loadLater ~= nil }
-- For texts. Our own app is the one for the Kindle, also where it is tested on a PC.
Build.device = (Build.patched or Device:isKindle()) and "Kindle" or Device:isKobo() and "Kobo" or "device"
-- How updates get in: our own app has its launcher on the Kindle, and the add-on from our zip changes its own folder.
-- Anything else, such as a folder copied from the source, gets none.
Build.way = Build.patched and Device:isKindle() and "launcher" or not Build.patched and info.addon == true and "addon" or nil

-- Versions as numbers that can be compared. 1.3.0-test2 comes after 1.3.0-test1 and before 1.3.0.
function Build.numbers(version)
    local a, b, c, rest = tostring(version):match("^v?(%d+)%.(%d+)%.(%d+)(.*)$")
    if not a then return end
    local whole = tonumber(a) * 1e6 + tonumber(b) * 1e3 + tonumber(c)
    if rest == "" then return whole end
    local test = rest:match("^%-test(%d%d?)$")
    if test then return whole - 1 + (tonumber(test) + 1) / 1000, true end
end

-- Why online manga can't be used.
function Build.noRakuyomi()
    if not Build.patched then
        for _, plugin in ipairs(PluginLoader.disabled_plugins or {}) do
            if plugin.name == "rakuyomi" then return "Rakuyomi is switched off." end
        end
        return "Rakuyomi is not installed."
    end
    return "Rakuyomi is switched off."
end

return Build
