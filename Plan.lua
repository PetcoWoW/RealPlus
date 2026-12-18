-- Real+: the planner. Plain sums over Data.lua and today's note: no state of its own.
--   Gear:   the same day if what is left today can cover the item (however many runs), else the fewest days at an
--           easy pace: five fast runs a day at most.
--   Crates: every fast dungeon that still pays today, and the crates you end the day with.
local ADDON, RP = ...

local MAX_RUNS = 5

-- The fast dungeons, best first: Reals still to get today for the time a clear takes; the ones with nothing left
-- today go last, by what a full clear pays.
local function FastList()
    local list = {}
    for _, d in ipairs(RP.DUNGEONS) do
        if d.fast then
            list[#list + 1] = { d = d, left = RP.Left(d), full = d.total }
        end
    end
    table.sort(list, function(a, b)
        local ra, rb = a.left / a.d.minutes, b.left / b.d.minutes
        if ra ~= rb then return ra > rb end
        local fa, fb = a.full / a.d.minutes, b.full / b.d.minutes
        if fa ~= fb then return fa > fb end
        return a.d.name < b.d.name
    end)
    return list
end

-- Reals still to get today everywhere (slow dungeons too), and what a full day pays
function RP.Tally()
    local left = 0
    for _, d in ipairs(RP.DUNGEONS) do left = left + RP.Left(d) end
    return left, RP.TOTAL
end

-- What Pix sells, the built-in list with the vendor's own prices over it, your class's things first.
-- Each: { name, slot, cost, mine (true: your class can use it), link }
function RP.Items()
    local _, class = UnitClass("player")
    local out, known = {}, {}
    local vendor = RP.DB and RP.DB.vendor or {}
    for _, it in ipairs(RP.ITEMS) do
        local v = vendor[it[1]]
        local mine = it[4] == nil or (class ~= nil and it[4]:find(class, 1, true) ~= nil)
        out[#out + 1] = { name = it[1], slot = it[2], cost = v and v.cost or it[3], mine = mine, link = v and v.link,
            classes = it[4] }
        known[it[1]] = true
    end
    for name, v in pairs(vendor) do
        -- the crate has its own tab
        if not known[name] and not name:find("Crate", 1, true) then
            out[#out + 1] = { name = name, slot = "", cost = v.cost, mine = true, link = v.link }
        end
    end
    table.sort(out, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        return a.name < b.name
    end)
    return out
end

function RP.FindItem(name)
    if not name then return nil end
    for _, it in ipairs(RP.Items()) do
        if it.name == name then return it end
    end
    return nil
end

---------------------------------------------------------------------------
-- Search: forgiving. "cuthroat", "ring awarness" and "trinkt" all find what was meant.
---------------------------------------------------------------------------
local function Norm(s)
    return (s:lower():gsub("'", ""):gsub("[^%w%s]", " "))
end

-- how many single-letter edits turn a into b (both short)
local function Edits(a, b)
    local la, lb = #a, #b
    if math.abs(la - lb) > 2 then return 99 end
    local prev, cur = {}, {}
    for j = 0, lb do prev[j] = j end
    for i = 1, la do
        cur[0] = i
        local ca = a:byte(i)
        for j = 1, lb do
            local cost = ca == b:byte(j) and 0 or 1
            local v = prev[j] + 1
            if cur[j - 1] + 1 < v then v = cur[j - 1] + 1 end
            if prev[j - 1] + cost < v then v = prev[j - 1] + cost end
            cur[j] = v
        end
        prev, cur = cur, prev
    end
    return prev[lb]
end

-- how well one typed word fits one word of an item: 100 the word itself, 90 its start, 80 inside it; below that
-- the forgiving matches: a typo or two (70, 60), or its letters in order (45). nil: no fit.
local function Fit(typed, word)
    if word == typed then return 100 end
    local n = #typed
    if word:sub(1, n) == typed then return 90 end
    if word:find(typed, 1, true) then return 80 end
    -- (typos are looked for only where the first letter is right: that is where they almost never are, and it
    -- keeps a search to a fraction of a millisecond)
    if n >= 3 and word:byte(1) == typed:byte(1) then
        local allow = n >= 7 and 2 or 1
        local best = Edits(typed, word)
        -- a typo in a word still being typed: against the word's start too
        local d = Edits(typed, word:sub(1, n))
        if d < best then best = d end
        d = Edits(typed, word:sub(1, n + 1))
        if d < best then best = d end
        if best <= allow then return 70 - best * 10 end
    end
    if n >= 4 and word:sub(1, 1) == typed:sub(1, 1) then
        local pos = 1
        for i = 1, n do
            local at = word:find(typed:sub(i, i), pos, true)
            if not at then return nil end
            pos = at + 1
        end
        return 45
    end
    return nil
end

local wordsOf = {} -- item name -> its words, worked out once

-- The items that fit the text typed, best first. Straight matches (the text is in the name, slot or class) come
-- alone when there are any; the forgiving ones only show when nothing matches straight. Your class's things lead.
function RP.Search(text)
    local items = RP.Items()
    local q = Norm(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
    if q == "" then return items end
    local typed = {}
    for w in q:gmatch("%S+") do typed[#typed + 1] = w end
    local out, straight = {}, false
    for _, it in ipairs(items) do
        local known = wordsOf[it.name]
        if not known then
            known = { name = Norm(it.name), words = {} }
            for w in (known.name .. " " .. Norm(it.slot) .. " " .. Norm(it.classes or "")):gmatch("%S+") do
                known.words[#known.words + 1] = w
            end
            wordsOf[it.name] = known
        end
        local name, words = known.name, known.words
        local total, low = 0, 100
        for _, tw in ipairs(typed) do
            local best
            for _, w in ipairs(words) do
                local s = Fit(tw, w)
                if s and (not best or s > best) then best = s end
            end
            if not best then total = nil break end
            total = total + best
            if best < low then low = best end
        end
        if total then
            it.score = total / #typed + (name:find(q, 1, true) and 20 or 0)
            it.straight = low >= 80
            straight = straight or it.straight
            out[#out + 1] = it
        end
    end
    if straight then
        local only = {}
        for _, it in ipairs(out) do if it.straight then only[#only + 1] = it end end
        out = only
    end
    table.sort(out, function(a, b)
        if a.mine ~= b.mine then return a.mine end
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)
    return out
end

-- The slow dungeons that still pay today, the ones paying most first (fewest extra runs)
local function SlowList()
    local list = {}
    for _, d in ipairs(RP.DUNGEONS) do
        if not d.fast then
            local left = RP.Left(d)
            if left > 0 then list[#list + 1] = { d = d, left = left, full = d.total } end
        end
    end
    table.sort(list, function(a, b)
        if a.left ~= b.left then return a.left > b.left end
        return a.d.name < b.d.name
    end)
    return list
end

-- The easy pace: five fast runs a day at most, over the fewest days. Returns days, runs (nil: never).
local function Light(need, fast, first)
    for days = 1, 400 do
        local today, full = 0, 0
        for k = 1, math.min(MAX_RUNS, #fast) do
            today, full = today + fast[k].left, full + fast[k].full
            if first * today + (days - first) * full >= need then return days, k end
        end
    end
    return nil
end

-- The path to an item costing `cost` (Update 4: the same day first):
--   { have, need, rows = { { name, reals, d, slow, later }, ... }, days, runs, from, alt }
-- from: "now"      you can buy it
--       "today"    what is left today covers it: the rows are every run it takes, fast dungeons first, slow ones
--                  only when the fast ones don't reach. alt = { days, runs, tomorrow }: the easy pace, given when
--                  today's way is long or uses a slow dungeon (tomorrow: its days start tomorrow).
--       "short"    today can't cover it: the rows are the easy pace's daily run, over `days` days
--       "tomorrow" nothing fast is left today: the same, starting tomorrow
-- A row's `later` means that dungeon is done for today: its number is what it pays from tomorrow.
function RP.GearPlan(cost)
    local have = RP.Reals()
    local plan = { have = have, need = math.max(0, cost - have), rows = {}, days = 0, runs = 0, from = "now" }
    if plan.need == 0 then return plan end
    local fast, slow = FastList(), SlowList()
    local fastLeft, slowLeft = 0, 0
    for _, e in ipairs(fast) do fastLeft = fastLeft + e.left end
    for _, e in ipairs(slow) do slowLeft = slowLeft + e.left end
    local first = fastLeft > 0 and 1 or 0 -- how many of the easy pace's days are "today"

    if plan.need <= fastLeft + slowLeft then
        plan.from, plan.days = "today", 1
        local got, usedSlow = 0, false
        for _, e in ipairs(fast) do
            if got >= plan.need then break end
            if e.left > 0 then
                plan.rows[#plan.rows + 1] = { name = e.d.name, reals = e.left, d = e.d }
                got = got + e.left
            end
        end
        for _, e in ipairs(slow) do
            if got >= plan.need then break end
            plan.rows[#plan.rows + 1] = { name = e.d.name, reals = e.left, d = e.d, slow = true }
            got, usedSlow = got + e.left, true
        end
        plan.runs = #plan.rows
        -- today's way is long, or leans on a slow dungeon: say what the easy pace would be
        if plan.runs > MAX_RUNS or usedSlow then
            local days, runs = Light(plan.need, fast, first)
            if days and first == 0 then
                plan.alt = { days = days, runs = runs, tomorrow = true }
            elseif days and days > 1 then
                plan.alt = { days = days, runs = runs }
            end
        end
        return plan
    end

    plan.from = fastLeft > 0 and "short" or "tomorrow"
    local days, runs = Light(plan.need, fast, first)
    if not days then return plan end
    plan.days, plan.runs = days, runs
    for k = 1, runs do
        local e = fast[k]
        local later = e.left == 0
        plan.rows[k] = { name = e.d.name, reals = later and e.full or e.left, d = e.d, later = later }
    end
    return plan
end

-- Crates: { have, rows = { { name, reals }, ... }, gain, crates }
function RP.CratePlan()
    local have = RP.Reals()
    local plan = { have = have, rows = {}, gain = 0 }
    for _, e in ipairs(FastList()) do
        if e.left > 0 then
            plan.rows[#plan.rows + 1] = { name = e.d.name, reals = e.left, d = e.d }
            plan.gain = plan.gain + e.left
        end
    end
    plan.crates = math.floor((have + plan.gain) / RP.CRATE_COST)
    return plan
end
