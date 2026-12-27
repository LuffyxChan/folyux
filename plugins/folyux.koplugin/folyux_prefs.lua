-- Folyux's own settings, with their defaults. Kept in KOReader's settings file.
local DEFAULTS = {
    auto_two_page = true,       -- two pages whenever the screen is sideways
    sideways_mode = 3,          -- the last sideways position used
    remember = true,            -- carry view settings from chapter to chapter
    home = true,                -- start on the home screen
    short_menu = true,          -- tapping the top opens the controls
    quick_buttons = true,       -- tapping the bottom opens the reading bar
    simple_highlight = true,    -- the short menu for selected text
    highlight_labels = false,   -- ask for a label of one's own when highlighting
    -- labels: { next, list = { { id, name } } }, the person's own, none at first
    lookup_card = true,         -- a small card for the meaning of a word; the patch in dictquicklookup.lua reads it too
    panels = true,              -- holding a panel reads panel by panel
    prepare_pages = true,       -- draw the next screen ahead of time
    library_view = "covers",    -- or "list"
    library_order = "title",    -- "title", "read", "added", "author" or "series"
    home_shelf = "recent",      -- the row of books on Home: or "next"
    -- goal: books to finish this year, not set at first
    -- daily_goal: minutes to read each day, not set at first
    -- streak: { days, date } brought along from another app, not set at first
    update_check = true,        -- look on GitHub once a day for a newer version
    test_versions = false,      -- also offer versions that are still being tested
    -- update: the newer version that was found; update_day: when that was; update_ready: the version that was downloaded
    -- pin: { salt, hash } of the PIN lock, not set at first
    timing = false,             -- write start and page-turn times to a file
}

local Prefs = {}

function Prefs.get(key)
    local saved = (G_reader_settings:readSetting("folyux") or {})[key]
    if saved == nil then return DEFAULTS[key] end
    return saved
end

function Prefs.set(key, value)
    local all = G_reader_settings:readSetting("folyux") or {}
    all[key] = value
    G_reader_settings:saveSetting("folyux", all)
end

function Prefs.toggle(key) Prefs.set(key, not Prefs.get(key)) end

return Prefs
