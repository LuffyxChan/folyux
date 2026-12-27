--[[--
Puts a downloaded update of the add-on in place.

KOReader does not know our updates and has no launcher for them, so the add-on changes its own folder. The new
version is unpacked into the cache while the old one runs. At the next start it takes the old one's place, before
the rest of Folyux is loaded, so that old and new code never run together. The old one stays beside it until the
new one has shown its first screen. Should KOReader end before that, the next start puts the old one back.

Our own app for the Kindle has the launcher for all this and never loads this file.
]]
local DataStorage = require("datastorage")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")

local Swap = {}

local NAME = "folyux.koplugin"  -- all that may be in the zip
local LIMIT = 5 * 1024 * 1024   -- unpacked. It is about a tenth of that.
-- The old version, beside the new one. KOReader passes over a folder with this ending, and nobody gives it one by hand:
-- a folyux.koplugin.old is its owner's and is left alone.
local KEPT = ".before-update"

local function room() return DataStorage:getDataDir() .. "/cache/folyux-update" end
local function fresh() return room() .. "/" .. NAME end
local function marker() return room() .. "/ready" end

-- A file, or a folder with all that is in it. Returns whether nothing is left.
local function remove(path)
    local kind = lfs.symlinkattributes(path, "mode")
    if kind == "directory" then pcall(ffiUtil.purgeDir, path) elseif kind then os.remove(path) end
    return lfs.symlinkattributes(path, "mode") == nil
end

-- A version from a file, or nil when it is not all there.
local function read(path)
    local f = io.open(path)
    if not f then return end
    local text = f:read("*a")
    f:close()
    return text and text:match("^(%S+)\n$")
end

-- The version that waits for the next start, or nil. The file is written last, so without it nothing is ready.
function Swap.waiting() return read(marker()) end

-- Deletes what waits, the marker first. Returns whether it is gone.
function Swap.forget()
    os.remove(marker())
    remove(room())
    return Swap.waiting() == nil
end

-- What a version says of itself. Its file is only a table, and is not given anything to do more with.
local function infoOf(folder)
    local read = loadfile(folder .. "/folyux_info.lua")
    if not read then return end
    local ok, info = pcall(setfenv(read, {}))
    return ok and type(info) == "table" and info or nil
end

-- ---- In the other process, after the download ---------------------------------------------------

local function write(path, text)
    local f = io.open(path, "wb")
    local ok = f and f:write(text) and f:flush() and ffiUtil.fsyncOpenedFile(f, true)
    if f then f:close() end
    if not ok then error("cannot write", 0) end
end

local function unpackAll(zip, version)
    local util = require("util")
    local function check(ok, why) if not ok then error(why, 0) end end
    check(Swap.forget() and util.makePath(room()), "cannot write")
    local reader = require("ffi/archiver").Reader:new()
    check(reader:open(zip), "not a zip")
    local size, code, folders = 0, {}, { [room()] = true }
    for entry in reader:iterate() do
        local path = entry.path
        check(path:sub(1, #NAME + 1) == NAME .. "/" and not path:find("\\", 1, true) and not (path .. "/"):find("/%.%.?/"), "not allowed: " .. path)
        if entry.mode ~= "directory" then
            check(entry.mode == "file", "not a file: " .. path)
            size = size + tonumber(entry.size)
            check(entry.size >= 0 and size <= LIMIT, "more in it than there should be")
            local text = reader:extractToMemory(entry.index)
            check(text, "damaged: " .. path)
            local folder = room() .. "/" .. path:match("^(.*)/")
            check(util.makePath(folder), "cannot write")
            write(room() .. "/" .. path, text)
            folders[folder] = true
            if path:sub(-4) == ".lua" then code[#code + 1] = room() .. "/" .. path end
        end
    end
    check(not reader.err, "damaged")
    reader:close()
    for _, name in ipairs{ "main.lua", "_meta.lua", "folyux_info.lua" } do
        check(lfs.attributes(fresh() .. "/" .. name, "mode") == "file", "without " .. name)
    end
    for _, file in ipairs(code) do check(loadfile(file)) end
    local info = infoOf(fresh())
    check(info and info.addon == true and info.version == version, "not the version that was promised")
    -- All of it has to be on the drive before the marker is, or a power cut could leave the marker with empty files.
    for folder in pairs(folders) do ffiUtil.fsyncDirectory(folder) end
    write(marker(), version .. "\n")
    ffiUtil.fsyncDirectory(room())
end

-- Unpacks a zip that was checked already. The running version is not touched.
function Swap.unpack(zip, version)
    local ok, why = pcall(unpackAll, zip, version)
    os.remove(zip)
    if ok then return { done = true } end
    Swap.forget()
    return { problem = why == "cannot write" and why or "bad package: " .. tostring(why) }
end

-- ---- At the start of KOReader -------------------------------------------------------------------

local function unload()
    for name in pairs(package.loaded) do
        if type(name) == "string" and name:find("^folyux_") then package.loaded[name] = nil end
    end
end

-- While the new version is on trial, this file in the old one's folder names it.
local function trial(here) return here .. KEPT .. "/folyux_trial" end

-- Takes the new version out again and puts the one from before back.
local function back(here, version)
    require("util").makePath(room())
    if not os.rename(here, fresh()) then remove(here) end
    os.rename(here .. KEPT, here)
    os.remove(here .. "/folyux_trial")
    local before = infoOf(here)
    local problem = "Folyux " .. version .. " did not start, so " .. (before and before.version or "the one before") .. " was put back. Your books and settings are still there."
    logger.warn("Folyux: update:", problem)
    Swap.forget()
    unload()
    G_reader_settings:saveSetting("folyux_update_problem", problem)
end

-- Called first of all in main.lua, with its own path as Lua knows it: the folder can also be in one of KOReader's
-- extra_plugin_paths. Returns the new version's module, or nil when this version goes on.
function Swap.start(source)
    Swap.here = source:match("^@(.*)/[^/]*$")
    -- This version was started before and is still on trial: it ended KOReader, or did not get to its first screen.
    local tried = package.loaded.folyux_trial == nil and read(trial(Swap.here))
    if tried and tried == (infoOf(Swap.here) or {}).version then
        back(Swap.here, tried)
        return dofile(Swap.here .. "/main.lua")
    end
    local version = Swap.waiting()
    if not version then return end
    local Build = require("folyux_build")
    if Build.way ~= "addon" then return end -- someone's own copy of the source
    local info = infoOf(fresh())
    local new = info and info.version == version and Build.numbers(version)
    -- Another version may have been copied here by hand since, or the change was made but not finished.
    if not new or new <= (Build.numbers(Build.info.version) or math.huge) then
        Swap.forget()
        return
    end
    -- One try for each download: without the marker, no later start looks at it again.
    os.remove(marker())
    if Swap.waiting() then return end

    local here, old = Swap.here, Swap.here .. KEPT
    local problem = "Folyux " .. version .. " could not be put in place, so nothing was changed."
    local moved = remove(old) and os.rename(here, old)
    if moved then
        local ok, _, code = os.rename(fresh(), here)
        if not ok then
            os.rename(old, here)
            moved = false
            if code == 18 then -- EXDEV
                problem = problem .. " KOReader's cache and this plugin are on different drives, such as the device and a memory card. Please copy the new version there by hand."
            end
        end
    end
    if moved then
        -- Both renames go to the drive now, so that a power cut has as little time as possible to come between them.
        pcall(ffiUtil.fsyncDirectory, here:match("^(.*)/[^/]*$") or ".")
        pcall(ffiUtil.fsyncDirectory, room())
        pcall(write, trial(here), version .. "\n")
        unload()
        package.loaded.folyux_trial = true -- this is the first start
        local ok, module = pcall(dofile, here .. "/main.lua")
        if ok and type(module) == "table" then
            remove(room())
            G_reader_settings:delSetting("folyux_update_problem")
            return module
        end
        logger.warn("Folyux: update:", module)
        back(here, version)
        package.loaded.folyux_swap = Swap
        return
    end
    logger.warn("Folyux: update:", problem)
    Swap.forget()
    unload()
    package.loaded.folyux_swap = Swap
    G_reader_settings:saveSetting("folyux_update_problem", problem)
end

-- The trial is over: this version works. Also called when KOReader is left the normal way, however early that is.
function Swap.over() os.remove(trial(Swap.here)) end

-- The version before goes when this one has shown its first screen, and has not ended KOReader for a moment after that.
function Swap.finish()
    if require("folyux_build").way ~= "addon" then return end
    local UIManager = require("ui/uimanager")
    local covered
    local function look()
        -- What lies under the PIN page has not been drawn yet.
        local Lock, was = package.loaded.folyux_lock, covered
        covered = Lock and Lock.page and lfs.attributes(trial(Swap.here), "mode")
        if covered or was then return UIManager:scheduleIn(covered and 1 or 3, look) end
        Swap.over()
        remove(Swap.here .. KEPT)
    end
    -- A task that is set here can still run before the first screen is drawn. One that is set by a task can't.
    UIManager:nextTick(function() UIManager:scheduleIn(3, look) end)
end

return Swap
