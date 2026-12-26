-- Which pages are shown together in two-page view, and whether two pages hold one drawing.
local Spreads = {}

local MAX_SHIFT = 4       -- halves are often a few pixels off vertically
local DARK = 200          -- grey level below which a pixel counts as drawn
local MIN_INK = 0.1       -- both edges need at least this share of drawn pixels
local MIN_MATCH = 0.5     -- and must follow each other at least this closely

--[[--
Compares the edges where two pages meet, given as lists of grey levels from top to bottom. When a
drawing runs over them, they look alike. Returns 0 to 1. Used for the two pages on screen only.
]]
function Spreads.match(a, b)
    local n = math.min(#a, #b)
    if n < 100 then return 0 end
    local ink_a, ink_b = 0, 0
    for i = 1, n do
        if a[i] < DARK then ink_a = ink_a + 1 end
        if b[i] < DARK then ink_b = ink_b + 1 end
    end
    if ink_a < MIN_INK * n or ink_b < MIN_INK * n then return 0 end
    local best = 0
    for shift = -MAX_SHIFT, MAX_SHIFT do
        local first, last = math.max(1, 1 - shift), math.min(n, n - shift)
        local count = last - first + 1
        local sum_a, sum_b = 0, 0
        for i = first, last do
            sum_a = sum_a + a[i]
            sum_b = sum_b + b[i + shift]
        end
        local mean_a, mean_b = sum_a / count, sum_b / count
        local ab, aa, bb = 0, 0, 0
        for i = first, last do
            local u, v = a[i] - mean_a, b[i + shift] - mean_b
            ab, aa, bb = ab + u * v, aa + u * u, bb + v * v
        end
        -- Plain edges, such as solid black, match anything and prove nothing.
        if aa / count > 100 and bb / count > 100 then
            best = math.max(best, ab / math.sqrt(aa * bb))
        end
    end
    return best >= MIN_MATCH and best or 0
end

--[[--
Splits a chapter into screens of one or two pages, counting from the front.

@param count number of pages
@param wide table page -> true for pages that already hold two
@param cover bool page 1 stands alone
@param fixed table first page of a stretch -> "alone" or "pair": what the user chose for it.
    A stretch runs up to and including the next wide page.
@return list of screens, each {page} or {page, page + 1}, and the start of each page's stretch
]]
function Spreads.plan(count, wide, cover, fixed)
    wide, fixed = wide or {}, fixed or {}
    local screens, stretch, start, page = {}, {}, 1, 1
    while page <= count do
        local alone = page == start and (fixed[start] == "alone" or fixed[start] == nil and start == 1 and cover)
        stretch[page] = start
        if wide[page] or alone or page == count or wide[page + 1] then
            screens[#screens + 1] = { page }
            if wide[page] then start = page + 1 end
            page = page + 1
        else
            stretch[page + 1] = start
            screens[#screens + 1] = { page, page + 1 }
            page = page + 2
        end
    end
    return screens, stretch
end

return Spreads
