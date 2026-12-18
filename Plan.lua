-- Real+: the planner. Plain sums over Data.lua and today's note: no state of its own.
--   Gear:   (Update 5) today only, and simple: the dungeons that still pay, the one paying most first, as many as it
--           takes to afford the item. That is also the fewest runs. Slow dungeons are listed like any other.
--   Crates: every fast dungeon that still pays today, most Reals first, and the crates you end the day with.
--           (Update 6) Slow bosses (Data.lua) are left out of these sums: a crate run skips them.
local ADDON, RP = ...

-- the dungeons you are standing in (Extra/UI1.lua)
local function Here()
    return RP.Here and RP.Here() or {}
end

-- The dungeons that still pay today: the one you are standing in first (Update 10), then the one paying most
-- (on a tie the fast one, then by name).
-- quick: fast dungeons only (and the one you are in), counted without their slow bosses.
local function Paying(quick)
    local list, here = {}, Here()
    for _, d in ipairs(RP.DUNGEONS) do
        if d.fast or not quick or here[d] then
            local left = RP.Left(d, quick)
            if left > 0 then list[#list + 1] = { d = d, left = left } end
        end
    end
    table.sort(list, function(a, b)
        if (here[a.d] or false) ~= (here[b.d] or false) then return here[a.d] or false end
        if a.left ~= b.left then return a.left > b.left end
        if (a.d.fast or false) ~= (b.d.fast or false) then return a.d.fast or false end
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

-- The path to an item costing `cost`, today:
--   { have, need, rows = { { name, reals, d }, ... }, gain, short }
-- need 0: you can buy it now (no rows). Otherwise the rows are the runs, biggest first, until their Reals (gain)
-- cover the need; if everything left today still isn't enough, the rows are everything and `short` is what's missing.
function RP.GearPlan(cost)
    local have = RP.Reals()
    local plan = { have = have, need = math.max(0, cost - have), rows = {}, gain = 0, short = 0 }
    if plan.need == 0 then return plan end
    for _, e in ipairs(Paying(false)) do
        if plan.gain >= plan.need then break end
        plan.rows[#plan.rows + 1] = { name = e.d.name, reals = e.left, d = e.d }
        plan.gain = plan.gain + e.left
    end
    plan.short = math.max(0, plan.need - plan.gain)
    return plan
end

-- Crates: { have, rows = { { name, reals, d }, ... }, gain, crates }
function RP.CratePlan()
    local have = RP.Reals()
    local plan = { have = have, rows = {}, gain = 0 }
    for _, e in ipairs(Paying(true)) do
        plan.rows[#plan.rows + 1] = { name = e.d.name, reals = e.left, d = e.d }
        plan.gain = plan.gain + e.left
    end
    plan.crates = math.floor((have + plan.gain) / RP.CRATE_COST)
    return plan
end

-- (Update 10) Every line of a tab's list, in order, so that nothing just vanishes:
--   { d, name, kind, reals, n, here }
--   kind "plan": a run the answer counts (n is its number); "more": still pays, not needed; "done": nothing left
--   there today; "skipped": taken out by hand. The dungeon you stand in leads even when it is not a run.
-- Crates lists the fast dungeons only (and where you are). Also returns the plan itself (its sums).
function RP.Rows(tab, cost)
    local c = RP.C
    local quick = tab == "crates"
    local plan = quick and RP.CratePlan() or RP.GearPlan(cost or 0)
    local rows, used, here = {}, {}, Here()
    if not c or (not quick and plan.need == 0) then return rows, plan end
    local function add(d, kind, reals, n)
        rows[#rows + 1] = { d = d, name = d.name, kind = kind, reals = reals, n = n, here = here[d] == true }
        used[d] = true
    end
    local planned = {}
    for _, r in ipairs(plan.rows) do planned[r.d] = true end
    for _, d in ipairs(RP.DUNGEONS) do
        if here[d] and not planned[d] and not c.marked[d.key] then
            local left = RP.Left(d, quick)
            add(d, left > 0 and "more" or "done", left)
        end
    end
    for i, r in ipairs(plan.rows) do add(r.d, "plan", r.reals, i) end
    for _, e in ipairs(Paying(quick)) do
        if not used[e.d] then add(e.d, "more", e.left) end
    end
    for _, d in ipairs(RP.DUNGEONS) do
        if not used[d] and (d.fast or not quick) and not c.marked[d.key] and RP.Left(d, quick) == 0 then add(d, "done", 0) end
    end
    for _, d in ipairs(RP.DUNGEONS) do
        if not used[d] and (d.fast or not quick) and c.marked[d.key] then add(d, "skipped", 0) end
    end
    return rows, plan
end
