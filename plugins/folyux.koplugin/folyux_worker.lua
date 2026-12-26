-- Runs slow jobs one after another in a separate process, so that the screen never waits for them.
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local logger = require("logger")

local Worker = { queue = {}, pid = nil, job = nil }

-- The cover browser's list of titles and covers. It works even when that plugin is switched off.
function Worker.books()
    if Worker.manager == nil then
        if not package.path:find("coverbrowser.koplugin", 1, true) then
            package.path = "plugins/coverbrowser.koplugin/?.lua;" .. package.path
        end
        local ok, manager = pcall(require, "bookinfomanager")
        Worker.manager = ok and manager or false
    end
    return Worker.manager or nil
end

local function check()
    if not ffiUtil.isSubProcessDone(Worker.pid) then return UIManager:scheduleIn(0.2, check) end
    local job = Worker.job
    Worker.pid, Worker.job = nil, nil
    UIManager:allowStandby()
    if job.done then job.done() end
    Worker.next()
end

function Worker.next()
    if Worker.pid or #Worker.queue == 0 then return end
    local job = table.remove(Worker.queue, 1)
    local manager = Worker.books()
    -- An open database must not be shared by two processes.
    if manager then manager:closeDbConnection() end
    local pid = ffiUtil.runInSubProcess(function()
        local ok, err = pcall(job.run)
        if not ok then logger.warn("Folyux: background job failed:", err) end
        if manager then manager:closeDbConnection() end
    end)
    if not pid then
        logger.warn("Folyux: could not start a background job")
        return
    end
    Worker.pid, Worker.job = pid, job
    UIManager:preventStandby()
    UIManager:scheduleIn(0.1, check)
end

-- name: a waiting job with the same name is replaced. first: goes before the others.
function Worker.add(name, run, done, first)
    for i = #Worker.queue, 1, -1 do
        if Worker.queue[i].name == name then table.remove(Worker.queue, i) end
    end
    table.insert(Worker.queue, first and 1 or #Worker.queue + 1, { name = name, run = run, done = done })
    Worker.next()
end

-- Whether a job with this name waits or runs.
function Worker.has(name)
    if Worker.job and Worker.job.name == name then return true end
    for _, job in ipairs(Worker.queue) do if job.name == name then return true end end
    return false
end

function Worker.stop()
    Worker.queue = {}
    if package.loaded.folyux_covers then package.loaded.folyux_covers.asked = {} end -- to be tried again
    if not Worker.pid then return end
    UIManager:unschedule(check)
    ffiUtil.terminateSubProcess(Worker.pid)
    ffiUtil.isSubProcessDone(Worker.pid, true)
    Worker.pid, Worker.job = nil, nil
    UIManager:allowStandby()
end

return Worker
