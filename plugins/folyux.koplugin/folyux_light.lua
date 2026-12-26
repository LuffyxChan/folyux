--[[--
Which built-in features are loaded, and when.

Features that are switched off are not loaded at all. Nothing is deleted, and plugins that were
switched off by hand stay off. Of the others, those the first screen does not need are loaded after it
has appeared, or at once when something needs them.

KOReader's plugin loader runs this file before any plugin.
]]
local Light = {}

Light.FEATURES = {
    { "calibre", "Calibre", "Receive books from Calibre on a computer" },
    { "cloudstorage", "Cloud storage", "Dropbox, FTP and WebDAV" },
    { "kosync", "Progress sync", "Reading position on several devices" },
    { "newsdownloader", "News", "Download news feeds" },
    { "wallabag", "Wallabag", "Saved articles" },
    { "vocabbuilder", "Vocabulary builder", "Practise looked-up words" },
    { "japanese", "Japanese support", "Dictionary forms of Japanese words" },
    { "autoturn", "Auto page turn", "Turn pages by themselves" },
    { "readtimer", "Reading timer", "An alarm while reading" },
    { "bookshortcuts", "Book shortcuts", "Open a book with a gesture" },
    { "profiles", "Profiles", "Several settings at once" },
    { "docsettingtweak", "Settings per folder", "Default settings for the books in a folder" },
    { "movetoarchive", "Move to archive", "Put finished books away" },
    { "perceptionexpander", "Speed reading lines", "Vertical guide lines on the page" },
    { "coverimage", "Cover as a picture", "Save the cover of the open book" },
    { "autodim", "Auto dim", "Lower the light when idle" },
    { "autowarmth", "Auto warmth", "Warmth by the time of day" },
    { "autostandby", "Auto standby", "Save power between page turns" },
    { "keepalive", "Keep awake", "Never sleep by itself" },
    { "externalkeyboard", "External keyboard", "USB keyboards" },
    { "hotkeys", "Keyboard shortcuts", "For devices with keys" },
    { "texteditor", "Text editor", "Edit text files" },
    { "archiveviewer", "Archive viewer", "Look into ZIP files" },
    { "qrclipboard", "QR codes", "Show copied text as a QR code" },
    { "terminal", "Terminal", "A command line" },
    { "systemstat", "System information", "Memory and running time" },
    { "httpinspector", "HTTP inspector", "For developers" },
}

-- Not needed by the first screen. "manga": waits until a comic or the manga library is opened.
Light.LATER = {
    comicreader = "manga", leadingmangazoom = "manga", rakuyomi = "manga",
    batterystat = "idle", exporter = "idle", opds = "idle", movetoarchive = "idle", calibre = "idle", cloudstorage = "idle",
    newsdownloader = "idle", wallabag = "idle", vocabbuilder = "idle", texteditor = "idle", terminal = "idle", archiveviewer = "idle",
    qrclipboard = "idle", systemstat = "idle", readtimer = "idle", bookshortcuts = "idle",
}

local function disabled() return G_reader_settings:readSetting("plugins_disabled") or {} end

function Light.has(name) return not disabled()[name] end

function Light.set(name, on)
    local off, ours = disabled(), G_reader_settings:readSetting("folyux_light") or {}
    if on then off[name], ours[name] = nil, nil
    elseif not off[name] then off[name], ours[name] = true, true end
    G_reader_settings:saveSetting("plugins_disabled", off)
    G_reader_settings:saveSetting("folyux_light", ours)
end

function Light.count()
    local n = 0
    for _, f in ipairs(Light.FEATURES) do if Light.has(f[1]) then n = n + 1 end end
    return n
end

-- All of them off.
function Light.isOn() return Light.count() == 0 end
function Light.on() for _, f in ipairs(Light.FEATURES) do Light.set(f[1], false) end end

-- Back on, except those that were switched off by hand in KOReader.
function Light.off()
    for name in pairs(G_reader_settings:readSetting("folyux_light") or {}) do Light.set(name, true) end
    G_reader_settings:saveSetting("folyux_light", false)
end

-- On the first start of a version that has it.
function Light.setUp()
    if G_reader_settings:hasNot("folyux_light") then Light.on() end
end

-- Which of the found plugins to load now; the rest is kept for later.
function Light.split(found)
    local own = G_reader_settings:readSetting("folyux") or {}
    local start = G_reader_settings:readSetting("start_with") or "filemanager"
    local last = arg and arg[#arg]
    local file = last and require("libs/libkoreader-lfs").attributes(last, "mode") == "file"
    if own.home == false or own.load_later == false or start ~= "filemanager" or file then return found, {} end
    local now, later = {}, {}
    for _, plugin in ipairs(found) do
        local when = not plugin.disabled and Light.LATER[plugin.name]
        table.insert(when and later or now, plugin)
    end
    return now, later
end

return Light
