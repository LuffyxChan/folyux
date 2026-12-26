-- Checks how pages are grouped into screens. Run from the app folder: luajit test_spreads.lua PLUGIN_DIR
package.path = arg[1] .. "/?.lua;" .. package.path
local Spreads = require("folyux_spreads")
local failed = 0
local function check(name, want, count, wide, cover, fixed)
    local got = {}
    for _, screen in ipairs(Spreads.plan(count, wide, cover, fixed)) do got[#got + 1] = table.concat(screen, "+") end
    got = table.concat(got, " ")
    if got ~= want then failed = failed + 1 end
    print((got == want and "PASS" or "FAIL") .. " pairs: " .. name .. (got == want and "" or " (" .. got .. ")"))
end
check("plain chapter", "1+2 3+4 5+6", 6)
check("odd number of pages", "1+2 3+4 5", 5)
check("one page", "1", 1)
check("cover stands alone", "1 2+3 4+5 6", 6, nil, true)
check("wide page alone", "1+2 3 4+5", 5, { [3] = true })
check("wide page leaves the one before it alone", "1+2 3 4 5+6", 6, { [4] = true })
check("shifted after a wide page only", "1+2 3 4 5+6 7", 7, { [3] = true }, false, { [4] = "alone" })
check("shifted back at the front", "1+2 3+4", 4, nil, true, { [1] = "pair" })
local zigzag, other, blank, black = {}, {}, {}, {}
for i = 1, 1000 do
    zigzag[i] = (math.floor(i / 37) % 2 == 0) and 20 or 240
    other[i] = (math.floor(i / 53) % 3 == 0) and 20 or 240
    blank[i], black[i] = 255, 0
end
local function same(name, cond) if not cond then failed = failed + 1 end print((cond and "PASS" or "FAIL") .. " edges: " .. name) end
same("same drawing matches", Spreads.match(zigzag, zigzag) > 0.95)
same("different drawings do not", Spreads.match(zigzag, other) == 0)
same("blank margins do not", Spreads.match(blank, blank) == 0 and Spreads.match(blank, zigzag) == 0)
same("solid black does not", Spreads.match(black, black) == 0)
os.exit(failed == 0 and 0 or 1)
