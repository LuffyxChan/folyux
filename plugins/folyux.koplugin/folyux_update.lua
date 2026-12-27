--[[--
Looks on GitHub for a newer version and downloads it when asked.

Nothing is installed here: the finished file is put where the launcher expects it, and the launcher
installs it at the next start. The add-on in KOReader has no launcher: its file is unpacked, and
folyux_swap.lua puts it in place at the next start. The file is only accepted from GitHub, over a
connection whose certificate was checked, and with the checksum that GitHub gives for it.
]]
local Device = require("device")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local Build = require("folyux_build")
local Prefs = require("folyux_prefs")
local info = Build.info
local Swap = Build.way == "addon" and require("folyux_swap") -- only the add-on has it

local Update = {
    -- The launcher's folder, or KOReader's for the add-on. Without a way to install them, no updates.
    base = Build.way == "launcher" and "/mnt/us" or Swap and require("datastorage"):getDataDir() or nil,
    address = "https://api.github.com/repos/" .. info.repo .. "/releases/latest",
    list = "https://api.github.com/repos/" .. info.repo .. "/releases?per_page=10", -- with the test versions
    files = "https://github.com/" .. info.repo .. "/releases/download/",
    cafile = "data/ca-bundle.crt",
    state = nil,   -- "checking" or "loading"
    problem = nil, -- why the last try did not work
    percent = 0,
}

function Update.allowed(host)
    return host == "api.github.com" or host == "github.com" or host:match("^[%w-]+%.githubusercontent%.com$") ~= nil
end

function Update.newer(version)
    local new, test = Build.numbers(version)
    return new ~= nil and new > Build.numbers(info.version) and (not test or Prefs.get("test_versions"))
end

-- The newer version that was found, or nil.
function Update.found()
    local found = Prefs.get("update")
    if not Update.base or not found or not Update.newer(found.version) then return end
    if found.small and found.from ~= info.version then return end -- another version was installed since: ask again
    if (found.addon == true) ~= (Swap ~= false) then return end -- from settings that were copied from the other kind of build
    return found
end

function Update.package()
    if Swap then return Update.base .. "/cache/folyux-update.zip" end -- only until it is unpacked
    return Update.base .. "/" .. info.id .. "-install.tar"
end

local function part() return require("datastorage"):getDataDir() .. "/cache/folyux-update.part" end

-- Whether the found version is downloaded and waits for the next start.
function Update.ready()
    local found = Update.found()
    if Swap then return found ~= nil and Swap.waiting() == found.version end
    return found ~= nil and Prefs.get("update_ready") == found.version and lfs.attributes(Update.package(), "size") == found.size
end

-- Test versions are only offered where they were asked for. What was found before does not count any more.
function Update.setTests(on)
    Update.stop()
    if not on and Swap then Swap.forget()
    elseif not on and Update.ready() then os.remove(Update.package()) end -- it could be a test version
    Prefs.set("test_versions", on)
    Prefs.set("update", nil)
    Prefs.set("update_day", nil)
    Update.problem, Update.tried = nil, nil
end

-- Why the last start did not put the add-on's update in place, or nil. seen: it is on the screen now, and not said again.
function Update.failed(seen)
    local why = Swap and G_reader_settings:readSetting("folyux_update_problem")
    if why and seen then G_reader_settings:delSetting("folyux_update_problem") end
    return why or nil
end

-- For the home screen.
function Update.note()
    if Update.failed() then return "Update failed" end
    if not Update.found() then return end
    return Update.ready() and "Update ready" or "Update available"
end

-- ---- In the other process -----------------------------------------------------------------------

-- Whether a certificate was made for this host.
local function isFor(cert, host)
    local names = cert and (cert:extensions() or {})["2.5.29.17"]
    for _, name in ipairs(names and names.dNSName or {}) do
        name = name:lower()
        if name == host or name:sub(1, 2) == "*." and host:match("^[^.]+(%..+)$") == name:sub(2) then return true end
    end
    return false
end

local function secure()
    local socket = require("socket")
    local create = require("ssl.https").tcp{ verify = "peer", cafile = Update.cafile }
    return function()
        local conn = create()
        local connect = conn.connect
        function conn:connect(host, port)
            connect(self, host, port)
            socket.try(isFor(self.sock:getpeercertificate(), host) or nil, "certificate of another host")
            return 1
        end
        return conn
    end
end

-- start() gives a new sink for each answer, because an answer can be a redirect.
local function fetch(address, start)
    local http, https, url = require("socket.http"), require("ssl.https"), require("socket.url")
    http.TIMEOUT, https.TIMEOUT = 30, 30
    for _ = 1, 5 do
        local to = url.parse(address)
        if to.scheme ~= "https" or not to.host or not Update.allowed(to.host:lower()) then return nil, "address not allowed" end
        local done, code, headers = http.request{
            url = address, sink = start(), redirect = false, create = secure(),
            headers = { ["user-agent"] = info.name .. "/" .. info.version, accept = "*/*" },
        }
        if not done then return nil, tostring(code) end
        if code == 200 then return true end
        if not (code == 301 or code == 302 or code == 303 or code == 307 or code == 308) or not headers.location then return nil, "answer " .. tostring(code) end
        address = url.absolute(address, headers.location)
    end
    return nil, "too many redirects"
end

-- What is new, from the text of the release: the part before the steps for installing.
function Update.notes(text)
    text = (text or ""):gsub("\r", "")
    for _, heading in ipairs{ "\n%*%*Update", "\n%*%*Install", "\n#+ *Update", "\n#+ *Install" } do
        local at = text:find(heading)
        if at then text = text:sub(1, at) end
    end
    text = text:gsub("%[([^%]]*)%]%([^)]*%)", "%1"):gsub("%*%*", ""):gsub("`", ""):gsub("\n#+ *", "\n"):gsub("^%- ", "• "):gsub("\n%- ", "\n• ")
    text = require("util").trim(text:gsub("\n\n\n+", "\n\n"))
    return require("util").fixUtf8(text:sub(1, 1500), "")
end

-- What the app needs to know of a release, or nil when it is not newer or its file is not there yet.
local function usable(release, tests)
    if type(release) ~= "table" or type(release.assets) ~= "table" or release.draft == true then return end
    if release.prerelease == true and not tests or not Update.newer(release.tag_name) then return end
    local function file(name)
        for _, asset in ipairs(release.assets) do
            local sum = type(asset.digest) == "string" and asset.digest:match("^sha256:(%x+)$")
            if asset.name == name and asset.state == "uploaded" and sum and #sum == 64 and type(asset.size) == "number"
                and type(asset.browser_download_url) == "string" and asset.browser_download_url:sub(1, #Update.files) == Update.files then
                return { url = asset.browser_download_url, size = asset.size, sha256 = sum:lower() }
            end
        end
    end
    -- Only what changed since this very version, or else everything. The add-on has its own file, and never takes one of these.
    local small = not Swap and file(info.id .. "-update-" .. info.version .. ".tar") or nil
    local found = small or file(info.id .. (Swap and "-koreader-plugin.zip" or "-install.tar"))
    if not found then return end
    found.small, found.from, found.addon = small ~= nil, info.version, Swap and true or nil
    found.version = release.tag_name:gsub("^v", "")
    found.notes = Update.notes(type(release.body) == "string" and release.body or "")
    return found
end

-- Asks for the latest release, or for the newest of all when test versions are wanted. Returns {} when there is nothing newer.
function Update.ask()
    local tests = Prefs.get("test_versions")
    local parts, length
    local ok, why = fetch(tests and Update.list or Update.address, function()
        parts, length = {}, 0
        return function(chunk)
            if chunk then
                length = length + #chunk
                if length > 1024 * 1024 then return nil, "answer too long" end
                parts[#parts + 1] = chunk
            end
            return 1
        end
    end)
    if not ok then return { problem = why } end
    local understood, release = pcall(require("json").decode, table.concat(parts))
    if not understood or type(release) ~= "table" or not tests and type(release.assets) ~= "table" or tests and release.message then
        return { problem = "answer not understood" }
    end
    local best
    for _, one in ipairs(tests and release or { release }) do
        local found = usable(one, tests)
        if found and (not best or Build.numbers(found.version) > Build.numbers(best.version)) then best = found end
    end
    return best or {}
end

-- Downloads to a separate file. It only gets its real name when it is whole and right.
function Update.fetchFile(found, to, package)
    local f, add, got
    local ok, why = fetch(found.url, function()
        if f then f:close() end
        f, add, got = io.open(to, "wb"), require("ffi/sha2").sha256(), 0
        return function(chunk)
            if not chunk then return 1 end
            got = got + #chunk
            if not f or got > found.size then return nil, f and "file too large" or "cannot write" end
            add(chunk)
            if not f:write(chunk) then return nil, "cannot write" end
            return 1
        end
    end)
    if f then
        if ok and not (f:flush() and require("ffi/util").fsyncOpenedFile(f)) then ok, why = nil, "cannot write" end
        f:close()
    end
    if ok and (got ~= found.size or add() ~= found.sha256) then ok, why = nil, "wrong checksum" end
    if ok then ok, why = os.rename(to, package) end
    if not ok then
        os.remove(to)
        return { problem = tostring(why) }
    end
    return { done = true }
end

-- ---- In the app ---------------------------------------------------------------------------------

local function words(why)
    if why:find("^bad package") then return "The downloaded file can't be used, so it was deleted. Your version stays as it is." end
    if why:find("checksum") or why:find("too large") then return "The downloaded file was not complete, so it was deleted. Please try again." end
    if why:find("cannot write") then return "The file could not be saved. Is the " .. Build.device .. " full?" end
    if why:find("certificate") then return "The connection to GitHub is not safe, so nothing was downloaded. Is the " .. Build.device .. "'s date right?" end
    if why:find("^answer") then return "GitHub did not give a usable answer. Please try again later." end
    return "GitHub could not be reached. Is the " .. Build.device .. " connected to the internet?"
end

-- Runs a job in another process, so that the screen never waits. tick: called while it runs.
local function start(state, run, done, tick)
    local ffiUtil = require("ffi/util")
    local logger = require("logger")
    local pid, fd = ffiUtil.runInSubProcess(function(_, child)
        local ok, result = pcall(run)
        ffiUtil.writeToFD(child, require("json").encode(ok and result or { problem = tostring(result) }), true)
    end, true)
    if not pid then
        Update.problem = "The connection could not be opened."
        return done()
    end
    Update.state, Update.problem, Update.pid, Update.fd = state, nil, pid, fd
    UIManager:preventStandby()
    Update.look = function()
        if not ffiUtil.isSubProcessDone(pid) then
            if tick then tick() end
            return UIManager:scheduleIn(state == "loading" and 1 or 0.3, Update.look)
        end
        local ok, result = pcall(require("json").decode, ffiUtil.readAllFromFD(fd))
        Update.fd = nil
        result = ok and type(result) == "table" and result or { problem = "stopped" }
        Update.stop(result.done)
        if result.problem then
            logger.warn("Folyux: update:", result.problem)
            Update.problem = words(result.problem)
        end
        done(result)
    end
    UIManager:scheduleIn(0.3, Update.look)
end

-- Ends what is running. Also called when the app closes or the Kindle goes to sleep. done: it had ended well by itself.
function Update.stop(done)
    if not Update.pid then return end
    local ffiUtil = require("ffi/util")
    UIManager:unschedule(Update.look)
    ffiUtil.terminateSubProcess(Update.pid)
    ffiUtil.isSubProcessDone(Update.pid, true)
    if Update.fd then ffiUtil.readAllFromFD(Update.fd) end
    UIManager:allowStandby()
    if Update.state == "loading" then
        require("pluginshare").pause_auto_suspend = Update.paused
        os.remove(part())
        if Swap and not done then -- it can have come as far as unpacking
            os.remove(Update.package())
            Swap.forget()
        end
    end
    Update.state, Update.pid, Update.fd, Update.look = nil, nil, nil, nil
end

function Update.check(done)
    if Update.state then return end
    Update.tried = os.time()
    start("checking", Update.ask, function(result)
        if result and not result.problem then
            Prefs.set("update_day", os.date("%Y-%m-%d"))
            Prefs.set("update", result.version and result or nil)
        end
        if done then done() end
    end)
end

-- Once a day while the home screen is open, and only when Wi-Fi is on anyway.
function Update.daily(delay)
    if not Update.base or not Prefs.get("update_check") or Prefs.get("update_day") == os.date("%Y-%m-%d") then return end
    if Update.tried and os.time() - Update.tried < 3600 then return end
    UIManager:unschedule(Update.quietly)
    UIManager:scheduleIn(delay, Update.quietly)
end

function Update.quietly()
    local home = require("folyux_home").instance
    if not home or home.closed or Update.state or not require("ui/network/manager"):isConnected() then return end
    local before = Update.note()
    Update.check(function()
        Update.problem = nil
        home = require("folyux_home").instance
        if home and Update.note() ~= before then home:refresh() end
    end)
end

-- show: called when there is something new to see.
function Update.load(show)
    local found = Update.found()
    if Update.state or not found then return end
    -- Room for the file, and for the new program files while the old ones are still there.
    local free = require("util").diskUsage(Update.base).available
    local room = (found.small or Swap) and 5 or 60
    if free and free < found.size + room * 1024 * 1024 then
        Update.problem = string.format("Not enough space. Please free about %d MB on the " .. Build.device .. " first.", math.ceil((found.size - free) / 1024 / 1024) + room)
        return show()
    end
    Update.percent = 0
    local to, package = part(), Update.package()
    local share = require("pluginshare")
    Update.paused = share.pause_auto_suspend
    start("loading", function()
        local result = Update.fetchFile(found, to, package)
        return Swap and result.done and Swap.unpack(package, found.version) or result
    end, function(result)
        if result and result.done then Prefs.set("update_ready", found.version) end
        show()
    end, function()
        local percent = math.floor((lfs.attributes(to, "size") or 0) * 100 / found.size)
        if percent >= Update.percent + 5 then -- not more often: each time the screen is drawn
            Update.percent = percent
            show()
        end
    end)
    if Update.state == "loading" then share.pause_auto_suspend = true end
    show()
end

return Update
