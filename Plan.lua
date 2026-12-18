-- Real+: the planner. Plain sums over Data.lua and today's note: no state of its own.
--   Gear:   the fewest days, then the fewest runs, to afford an item, from the fast dungeons (five runs a day at most:
--           what fits in the window, and about what anyone does in a day).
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
        out[#out + 1] = { name = it[1], slot = it[2], cost = v and v.cost or it[3], mine = mine, link = v and v.link }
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

-- Items whose name or slot holds the text typed, your class's first
function RP.Search(text)
    text = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local out = {}
    for _, it in ipairs(RP.Items()) do
        if text == "" or it.name:lower():find(text, 1, true) or it.slot:lower():find(text, 1, true) then
            out[#out + 1] = it
        end
    end
    return out
end

-- The path to an item costing `cost`:
--   { have, need, rows = { { name, reals, later }, ... }, days, runs, from }
-- from: "now" (you can buy it), "today" (the plan starts today), "tomorrow" (nothing fast is left today).
-- A row's `later` means that dungeon is done for today: its number is what it pays from tomorrow.
function RP.GearPlan(cost)
    local have = RP.Reals()
    local plan = { have = have, need = math.max(0, cost - have), rows = {}, days = 0, runs = 0, from = "now" }
    if plan.need == 0 then return plan end
    local list = FastList()
    local leftToday = 0
    for _, e in ipairs(list) do leftToday = leftToday + e.left end
    plan.from = leftToday > 0 and "today" or "tomorrow"
    local first = leftToday > 0 and 1 or 0 -- how many of the days are "today"
    local pickDays, pickRuns
    for days = 1, 400 do
        local today, full = 0, 0
        for k = 1, math.min(MAX_RUNS, #list) do
            today, full = today + list[k].left, full + list[k].full
            if first * today + (days - first) * full >= plan.need then
                pickDays, pickRuns = days, k
                break
            end
        end
        if pickDays then break end
    end
    if not pickDays then return plan end
    plan.days, plan.runs = pickDays, pickRuns
    for k = 1, pickRuns do
        local e = list[k]
        local later = e.left == 0
        plan.rows[k] = { name = e.d.name, reals = later and e.full or e.left, later = later }
    end
    return plan
end

-- Crates: { have, rows = { { name, reals }, ... }, gain, crates }
function RP.CratePlan()
    local have = RP.Reals()
    local plan = { have = have, rows = {}, gain = 0 }
    for _, e in ipairs(FastList()) do
        if e.left > 0 then
            plan.rows[#plan.rows + 1] = { name = e.d.name, reals = e.left }
            plan.gain = plan.gain + e.left
        end
    end
    plan.crates = math.floor((have + plan.gain) / RP.CRATE_COST)
    return plan
end
