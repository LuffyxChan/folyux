--[[--
The small web server behind "Send from phone". It runs in its own process while that page is open.

It can do three things, and only for whoever knows the code in the address: show the upload page, say
whether a file would be accepted, and save a file that is not there yet. It never reads out, replaces
or deletes anything.
]]
local lfs = require("libs/libkoreader-lfs")
local socket = require("socket")
local Kinds = require("folyux_kinds")
local device = require("folyux_build").device

local Upload = {}

local LARGEST = 2 * 1024 * 1024 * 1024
local SPARE = 30 * 1024 * 1024 -- room that is always left on the Kindle

function Upload.kind(name)
    local kind = Kinds.of(name)
    -- Not what KOReader has no way to open: it would arrive and never be shown.
    if kind == "packed" or not require("document/documentregistry"):hasProvider(name) then return end
    return kind == "text" and "books" or kind
end

-- Only the last part of a path, without anything a file name must not have. nil when nothing is left.
function Upload.safeName(name)
    name = name:gsub("%z", ""):gsub("^.*[/\\]", ""):gsub('[%c:*?"<>|]', " "):gsub("%s+", " "):gsub("^[%. ]+", ""):gsub("[%. ]+$", "")
    local stem, suffix = name:match("^(.+)%.(%w+)$")
    if not stem then return end
    stem = stem:sub(1, 180):gsub("[\192-\255][\128-\191]*$", function(last) -- a letter cut in half
        local lead = last:byte()
        local want = lead >= 240 and 4 or lead >= 224 and 3 or 2
        return #last == want and last or ""
    end):gsub("[%. ]+$", "")
    return stem ~= "" and stem .. "." .. suffix:lower() or nil
end

local function decode(text) return (text:gsub("+", " "):gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end)) end

-- Why a file is not accepted, or where it goes.
function Upload.check(o, name, to, size)
    name = Upload.safeName(name or "")
    local kind = name and Upload.kind(name)
    if not kind then return nil, 415, "This kind of file can't be opened." end
    if name:match("%.pdf$") and to == "manga" then kind = "manga" end
    if not size or size <= 0 then return nil, 411, "The file is empty." end
    if size > LARGEST then return nil, 413, "The file is too large." end
    local folder = kind == "manga" and o.manga or o.books
    local path = folder .. "/" .. name
    if lfs.attributes(path, "mode") then return nil, 409, "A file with this name is already there." end
    local free = o.free and o.free()
    if free and size + SPARE > free then return nil, 507, "There is not enough space on the " .. device .. "." end
    return path, name, kind == "manga" and "Manga" or "Books"
end

local PAGE = [[<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Send to Folyux</title><style>
body{font:18px/1.45 Georgia,serif;margin:0 auto;padding:28px 22px;max-width:34em;color:#111;background:#fff}h1{font-size:30px;margin:0 0 6px}
p{margin:0 0 18px;color:#444}label.b{display:block;text-align:center;border:2px solid #111;border-radius:6px;padding:16px;font-weight:bold}
label.b:focus-within{outline:3px solid #888}input[type=file]{position:absolute;opacity:0;width:1px;height:1px}fieldset{border:0;padding:0;margin:18px 0}
legend{padding:0;color:#444}fieldset label{margin-right:22px}ul{list-style:none;padding:0;margin:22px 0}li{border-top:1px solid #ccc;padding:11px 0;overflow-wrap:anywhere}
li span{display:block;color:#555;font-size:15px}progress{width:100%;height:8px}
@media(prefers-color-scheme:dark){body{background:#111;color:#eee}p,legend,li span{color:#bbb}label.b{border-color:#eee}li{border-color:#444}}</style>
<h1>Send to Folyux</h1><p>Books go to “Books”, manga (CBZ, CBR) to “Manga”. Keep this page open until all files are sent.</p>
<label class="b">Choose files<input type="file" id="f" multiple></label>
<fieldset><legend>PDF files are</legend><label><input type="radio" name="t" value="books" checked> books</label><label><input type="radio" name="t" value="manga"> manga</label></fieldset>
<ul id="l"></ul><script>
var q=[],busy=false,l=document.getElementById('l');
document.getElementById('f').onchange=function(){for(var i=0;i<this.files.length;i++)add(this.files[i]);this.value='';next()};
function add(f){var li=document.createElement('li'),s=document.createElement('span');li.textContent=f.name;s.textContent='Waiting';li.appendChild(s);l.insertBefore(li,l.firstChild);
q.push({f:f,s:s,t:document.querySelector('[name=t]:checked').value})}
function next(){if(busy||!q.length)return;busy=true;var j=q.shift(),a='?to='+j.t+'&size='+j.f.size+'&name='+encodeURIComponent(j.f.name);
function end(t){j.s.textContent=t;busy=false;next()}
var c=new XMLHttpRequest();c.open('GET','check'+a);c.onerror=function(){end('No connection to the ]] .. device .. [[. Is the page on it still open?')};
c.onload=function(){if(c.status!=200)return end(c.responseText);var x=new XMLHttpRequest(),p=document.createElement('progress');p.max=j.f.size;j.s.textContent='Sending';j.s.appendChild(p);
x.open('PUT','file'+a);x.upload.onprogress=function(e){p.value=e.loaded};x.onerror=function(){end('The connection was interrupted. Choose the file again.')};
x.onload=function(){end(x.responseText)};x.send(j.f)};c.send()}
</script></html>]]

local NAMES = { [200] = "OK", [201] = "Created", [400] = "Bad Request", [404] = "Not Found", [409] = "Conflict", [411] = "Length Required",
    [413] = "Content Too Large", [415] = "Unsupported Media Type", [507] = "Insufficient Storage" }

local function answer(client, code, text, kind)
    client:send(table.concat({
        "HTTP/1.1 " .. code .. " " .. (NAMES[code] or "Error"), "Content-Type: " .. (kind or "text/plain") .. "; charset=utf-8", "Content-Length: " .. #text,
        "Connection: close", "Cache-Control: no-store", "Referrer-Policy: no-referrer", "X-Content-Type-Options: nosniff",
        "Content-Security-Policy: default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'", "", text,
    }, "\r\n"))
end

local function save(o, client, path, size, name)
    local part = path:gsub("[^/]+$", ".") .. "folyux-upload.part"
    local out = io.open(part, "wb")
    if not out then return false, 507, "The file could not be written." end
    local left, told = size, 0
    while left > 0 do
        local data, err, some = client:receive(math.min(left, 65536))
        data = data or some
        if data and #data > 0 then
            left = left - #data
            if not out:write(data) or left == 0 and not out:flush() then
                out:close()
                os.remove(part)
                return false, 507, "There is not enough space on the " .. device .. "."
            end
        end
        if err then
            out:close()
            os.remove(part)
            o.tell("broken", name)
            return false
        end
        if os.time() - told >= 2 then
            told = os.time()
            o.tell("part", name, string.format("%d", (size - left) * 100 / size))
        end
    end
    if not out:close() or lfs.attributes(path, "mode") or not os.rename(part, path) then
        os.remove(part)
        return false, 507, "The file could not be saved."
    end
    return true
end

-- One request. Returns false when the code was wrong.
function Upload.serve(o, client)
    client:settimeout(20)
    local first = client:receive("*l")
    if not first or #first > 4000 then return true end
    local headers, total = {}, 0
    while true do
        local line = client:receive("*l")
        if not line then return true end
        if line == "" then break end
        total = total + #line
        if total > 16000 then return true end
        local key, value = line:match("^([^:]+):%s*(.-)%s*$")
        if key then headers[key:lower()] = value end
    end
    local method, code, rest = first:match("^(%u+) /([^/ ]*)(%S*) HTTP/")
    if code ~= o.code then
        answer(client, 404, "Not found")
        return code == nil or code == "" or code == "favicon.ico"
    end
    local what, query = rest:match("^/([^?]*)%??(.*)$")
    if not what then
        client:send("HTTP/1.1 302 Found\r\nLocation: /" .. o.code .. "/\r\nContent-Length: 0\r\nConnection: close\r\n\r\n")
        return true
    end
    if method == "GET" and what == "" then return answer(client, 200, PAGE, "text/html") or true end
    local args = {}
    for key, value in query:gmatch("([^&=]+)=([^&]*)") do args[key] = decode(value) end
    if method == "GET" and what == "check" then
        local path, status, why = Upload.check(o, args.name, args.to, tonumber(args.size))
        answer(client, path and 200 or status, path and "ok" or why)
        return true
    end
    if method ~= "PUT" or what ~= "file" then return answer(client, 404, "Not found") or true end
    local size = tonumber((headers["content-length"] or ""):match("^%d+$"))
    local path, name, where = Upload.check(o, args.name, args.to, size)
    if not path then return answer(client, name, where) or true end -- here: the status and why
    if (headers.expect or ""):lower() == "100-continue" then client:send("HTTP/1.1 100 Continue\r\n\r\n") end
    local ok, status, why = save(o, client, path, size, name)
    if ok then
        o.tell("saved", name, where)
        answer(client, 201, "Saved in “" .. where .. "”")
    elseif status then
        o.tell("failed", name, why)
        answer(client, status, why)
    end
    return true
end

local function isHome(address)
    return address and (address:match("^127%.") or address:match("^10%.") or address:match("^192%.168%.") or address:match("^169%.254%.")
        or tonumber(address:match("^172%.(%d+)%.") or 0) >= 16 and tonumber(address:match("^172%.(%d+)%.")) <= 31) and true or false
end
Upload.isHome = isHome

--[[--
o: server (a listening socket), code, books, manga (folders), free(), tell(what, name, more), alone() (the app has ended).
Connections that say nothing yet, which phones open in advance, do not hold up the others.
]]
function Upload.run(o)
    local waiting, wrong = {}, 0
    o.server:settimeout(0)
    while wrong < 20 and not (o.alone and o.alone()) do -- 20: somebody is guessing the code
        local list = { o.server }
        for _, client in ipairs(waiting) do list[#list + 1] = client.socket end
        local ready = socket.select(list, nil, 5)
        for _, one in ipairs(ready) do
            if one == o.server then
                local client = one:accept()
                if client then
                    if isHome((client:getpeername())) and #waiting < 24 then waiting[#waiting + 1] = { socket = client, since = os.time() } else client:close() end
                end
            else
                for i, client in ipairs(waiting) do
                    if client.socket == one then
                        table.remove(waiting, i)
                        break
                    end
                end
                local ok, known = pcall(Upload.serve, o, one)
                if ok and not known then wrong = wrong + 1 end
                one:shutdown("send")
                one:close()
            end
        end
        for i = #waiting, 1, -1 do
            if os.time() - waiting[i].since > 60 then table.remove(waiting, i).socket:close() end
        end
    end
end

return Upload
