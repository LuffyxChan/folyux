-- "Send from phone": shows a QR code and takes files from a browser in the same Wi-Fi while this page is open.
local DataStorage = require("datastorage")
local Device = require("device")
local QRWidget = require("ui/widget/qrwidget")
local UIManager = require("ui/uimanager")
local ffiUtil = require("ffi/util")
local logger = require("logger")
local util = require("util")
local Index = require("folyux_index")
local Page = require("folyux_page")
local UI = require("folyux_ui")

local Receive = Page:extend{ name = "folyux_receive", title = "Send from phone", ui = nil }

local function news() return DataStorage:getDataDir() .. "/cache/folyux-upload" end

local function code()
    local f = io.open("/dev/urandom", "rb")
    local letters, out = "abcdefghijkmnpqrstuvwxyz23456789", {} -- 32, without look-alikes
    for c in f:read(10):gmatch(".") do
        local i = c:byte() % 32 + 1
        out[#out + 1] = letters:sub(i, i)
    end
    f:close()
    return table.concat(out)
end

-- This device's address in the network. Nothing is sent for that.
local function address()
    local udp = require("socket").udp()
    udp:setpeername("192.0.2.1", 9)
    local ip = udp:getsockname()
    udp:close()
    return ip ~= "0.0.0.0" and ip or nil
end

-- The Kindle's firewall lets connections to this port in only while the page is open.
local function door(open, port)
    if not Device:isKindle() then return end
    for _, rule in ipairs{
        "INPUT -p tcp --dport " .. port .. " -m conntrack --ctstate NEW,ESTABLISHED -j ACCEPT",
        "OUTPUT -p tcp --sport " .. port .. " -m conntrack --ctstate ESTABLISHED -j ACCEPT",
    } do
        os.execute("iptables -" .. (open and "A " or "D ") .. rule)
    end
end

function Receive:start()
    local Upload = require("folyux_upload")
    local ip = address()
    if not ip or not Upload.isHome(ip) then
        self.problem = "The " .. require("folyux_build").device .. " is not in a home Wi-Fi network."
        return
    end
    local server = require("socket").bind("*", 0, 16)
    if not server then
        self.problem = "The connection could not be opened."
        return
    end
    local _, port = server:getsockname()
    local o = { server = server, code = code(), books = Index.base() .. "/Books", manga = Index.mangaFolder() }
    util.makePath(o.books)
    util.makePath(o.manga)
    os.remove(o.books .. "/.folyux-upload.part")
    os.remove(o.manga .. "/.folyux-upload.part")
    os.remove(news())
    local file = news()
    o.free = function() return util.diskUsage(o.books).available end
    o.tell = function(...)
        local f = io.open(file, "a")
        if f then
            f:write(table.concat({ ... }, "\t"), "\n")
            f:close()
        end
    end
    -- Should the app end without closing this page, the other process notices, shuts the door and ends too.
    local C = require("ffi").C
    local app = C.getpid()
    o.alone = function() return C.getppid() ~= app end
    door(true, port)
    self.pid = ffiUtil.runInSubProcess(function()
        local ok, err = pcall(Upload.run, o)
        if not ok then logger.warn("Folyux: receiving failed:", err) end
        if o.alone() then
            door(false, port)
            os.remove(news())
        else
            o.tell("stopped", "", "")
        end
    end)
    server:close()
    self.port, self.address = port, string.format("http://%s:%d/%s/", ip, port, o.code)
    if not self.pid then
        self:stop()
        self.problem = "The connection could not be opened."
        return
    end
    self.books, self.manga_folder, self.read_to, self.files = o.books, o.manga, 0, {}
    UIManager:preventStandby()
    local share = require("pluginshare")
    self.paused, share.pause_auto_suspend = share.pause_auto_suspend, true
    self.look = function()
        self:news()
        if self.look then UIManager:scheduleIn(1, self.look) end
    end
    UIManager:scheduleIn(1, self.look)
end

function Receive:opened()
    require("ui/network/manager"):runWhenConnected(function()
        if self.closed or self.pid then return end
        self:start()
        self:refresh()
    end)
end

-- What the other process has told since the last look.
function Receive:news()
    local f = io.open(news())
    if not f then return end
    f:seek("set", self.read_to)
    local text = f:read("*a")
    f:close()
    local whole = text:match("^.*\n")
    if not whole then return end
    self.read_to = self.read_to + #whole
    local saved = false
    for what, name, more in whole:gmatch("(%w+)\t([^\t\n]*)\t?([^\n]*)\n") do
        if what == "stopped" then
            self:stop()
            self.problem = "Receiving was stopped. Open this page again for a new code."
        else
            local entry
            for _, other in ipairs(self.files) do if other.name == name then entry = other end end
            if not entry then
                entry = { name = name }
                table.insert(self.files, 1, entry)
            end
            entry.note = what == "part" and more .. "%" or what == "saved" and "Saved in “" .. more .. "”" or what == "broken" and "Interrupted" or more
            saved = saved or what == "saved"
            if what == "saved" then self.count = (self.count or 0) + 1 end
        end
    end
    if saved then Index.update() end
    self:refresh()
end

function Receive:build(width, height)
    local px = UI.px
    if not self.address then
        return UI.center(width, math.floor(height * 0.7), UI.lines(self.problem or "Connecting to Wi-Fi…", "serif", 18, math.floor(width * 0.8), 4, "center"))
    end
    local wide = width > height
    local side = math.floor(math.min(width * (wide and 0.4 or 0.62), height * (wide and 0.7 or 0.4)))
    local column_w = wide and math.floor(width * 0.5) or width
    local code_part = UI.center(wide and math.floor(width * 0.45) or width, side + px(50), UI.column("center",
        QRWidget:new{ text = self.address, width = side, height = side }, UI.gap(8), UI.text(self.address, "sans", 13, column_w)))
    local words = UI.column("left",
        UI.lines("1.  Connect your phone to the same Wi-Fi.\n2.  Scan the code with its camera.\n3.  Choose the books or manga to send.", "serif", 17, column_w, 5),
        UI.gap(10), UI.lines("Keep this page open meanwhile. Files are sent without encryption, so use it at home.", "sans", 13, column_w, 3), UI.gap(12))
    if #self.files > 0 then
        table.insert(words, UI.rule(column_w))
        for i = 1, math.min(#self.files, wide and 5 or 4) do
            table.insert(words, UI.center(column_w, px(38), UI.between(column_w,
                UI.text(self.files[i].name, "serif", 15, math.floor(column_w * 0.62)), UI.text(self.files[i].note, "sans", 13, math.floor(column_w * 0.36), UI.GRAY))))
        end
    end
    if wide then return require("ui/widget/horizontalgroup"):new{ align = "top", code_part, UI.space(24), words } end
    return UI.column("left", UI.gap(8), code_part, UI.gap(12), words)
end

function Receive:stop()
    if not self.pid and not self.port then return end
    if self.look then UIManager:unschedule(self.look) end
    if self.pid then
        ffiUtil.terminateSubProcess(self.pid)
        ffiUtil.isSubProcessDone(self.pid, true)
        UIManager:allowStandby()
        require("pluginshare").pause_auto_suspend = self.paused
        os.remove(self.books .. "/.folyux-upload.part")
        os.remove(self.manga_folder .. "/.folyux-upload.part")
    end
    door(false, self.port)
    self.pid, self.port, self.address, self.look = nil, nil, nil, nil
    os.remove(news())
end

function Receive:onCloseWidget()
    self.closed = true
    self:stop()
end

-- The app does not close its windows one by one when it ends.
function Receive:onExit() self:stop() end
Receive.onRestart = Receive.onExit

function Receive:onSuspend() self:goBack() end

function Receive.open(ui) return Page.show(Receive, { ui = ui }) end

return Receive
