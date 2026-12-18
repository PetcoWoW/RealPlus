-- Real+ (Update 8): what the game itself can tell about today, so less has to be ticked by hand.
--
-- 1. The game's own instance records. Where the game lists a dungeon's bosses as killed in a lockout that ends by
--    today's reset (the saved-instances list, and the lock of the dungeon you are standing in), those bosses have
--    paid today. Whether WoW Forever lists its five-player dungeons there is not known yet: where it doesn't, this
--    finds nothing and changes nothing. /realplus debug says what it found.
-- 2. A recorder. The game keeps hidden "done today" flags for a lot of once-a-day loot. If a boss's Real has one,
--    it can be asked for at any time, which would make the whole lockout readable with no note-keeping at all.
--    Nobody has published such flags for Reals, so each time a Real lands this writes down which flags turned on
--    right then (RealPlusDB.probe). /realplus debug lists them: "+" still on, "-" off again (off after a reset
--    means it is a daily flag, which is the one we are after).
local ADDON, RP = ...

local Secret = RP.Secret

---------------------------------------------------------------------------
-- 1. Bosses the game lists as killed in a lockout that ends by today's reset
---------------------------------------------------------------------------
local seen = {}
local status = "not looked yet"
local byName

local function Plain(s)
    return (s:lower():gsub("[^%a]", ""))
end

local function Find(name)
    if Secret(name) or type(name) ~= "string" then return nil end
    if not byName then
        byName = {}
        for _, d in ipairs(RP.DUNGEONS) do
            for _, boss in ipairs(d.bosses) do byName[Plain(boss.name)] = boss end
        end
    end
    return byName[Plain(name)]
end

-- a lock counts when it is running and over by today's reset (a longer one says nothing about today)
local function Today(left, daily)
    return not Secret(left) and type(left) == "number" and left > 0 and left <= daily + 300
end

local function Look()
    local daily = RP.SecondsToReset and RP.SecondsToReset() or nil
    if not daily then return end
    local found, locks, here, matched = {}, 0, 0, 0
    if GetNumSavedInstances and GetSavedInstanceInfo and GetSavedInstanceEncounterInfo then
        local n = GetNumSavedInstances()
        for i = 1, (not Secret(n) and tonumber(n)) or 0 do
            local _, _, reset, _, locked, _, _, isRaid, _, _, bosses = GetSavedInstanceInfo(i)
            if not Secret(locked) and not Secret(isRaid) and locked and not isRaid and Today(reset, daily)
                and not Secret(bosses) and type(bosses) == "number" then
                locks = locks + 1
                for e = 1, bosses do
                    local name, _, killed = GetSavedInstanceEncounterInfo(i, e)
                    if not Secret(killed) and killed == true then
                        local boss = Find(name)
                        if boss then found[boss.id] = true end
                    end
                end
            end
        end
    end
    if GetInstanceLockTimeRemaining and GetInstanceLockTimeRemainingEncounter and IsInInstance and IsInInstance() then
        local left, _, total = GetInstanceLockTimeRemaining()
        if Today(left, daily) and not Secret(total) and type(total) == "number" then
            for e = 1, total do
                local name, _, killed = GetInstanceLockTimeRemainingEncounter(e)
                here = here + 1
                if not Secret(killed) and killed == true then
                    local boss = Find(name)
                    if boss then found[boss.id] = true end
                end
            end
        end
    end
    local changed = false
    for id in pairs(found) do
        matched = matched + 1
        if not seen[id] then changed = true end
    end
    for id in pairs(seen) do
        if not found[id] then changed = true end
    end
    seen = found
    status = "dungeon locks ending today " .. locks .. ", bosses listed in this dungeon " .. here
        .. ", bosses it counts as done " .. matched
    if changed then RP.Fire("RP_CHANGED") end
end

local function SafeLook()
    local ok, err = pcall(Look)
    if not ok then status = "could not be read (" .. tostring(err) .. ")" end
end

-- the saved-instances list only fills in after it is asked for; the answer comes as UPDATE_INSTANCE_INFO
local function Ask()
    if RequestRaidInfo then pcall(RequestRaidInfo) end
    SafeLook()
end

function RP.GamePaid(boss)
    return seen[boss.id] == true
end

function RP.GameStatus()
    return "Game's own records: " .. status
end

RP.On("RP_LOGIN", Ask)
RP.On("PLAYER_ENTERING_WORLD", Ask)
RP.On("UPDATE_INSTANCE_INFO", SafeLook)
RP.On("ENCOUNTER_END", function() C_Timer.After(3, Ask) end)

---------------------------------------------------------------------------
-- 2. The recorder: which hidden flags turn on when a Real lands
---------------------------------------------------------------------------
local PROBE_FLAGS, PROBE_BOSSES = 8, 40
local snap

local function Flags()
    local ids
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        local ok, t = pcall(C_QuestLog.GetAllCompletedQuestIDs)
        if ok then ids = t end
    end
    if type(ids) ~= "table" then return nil end
    local set = {}
    for _, id in ipairs(ids) do
        if not Secret(id) then set[id] = true end
    end
    return set
end

local function Baseline()
    snap = Flags() or snap
end

RP.On("RP_LOGIN", Baseline)
RP.On("PLAYER_ENTERING_WORLD", Baseline)

RP.On("RP_NOTED", function(boss, amount)
    if not boss or (amount or 0) <= 0 or not RP.DB then return end
    local before = snap
    C_Timer.After(2, function()
        local ok, err = pcall(function()
            local now = Flags()
            if not now then return end
            snap = now
            if not before then return end
            local new = {}
            for id in pairs(now) do
                if not before[id] and #new < PROBE_FLAGS then new[#new + 1] = id end
            end
            table.sort(new)
            local probe = type(RP.DB.probe) == "table" and RP.DB.probe or {}
            RP.DB.probe = probe
            local count = 0
            for _ in pairs(probe) do count = count + 1 end
            if probe[boss.id] or count < PROBE_BOSSES then
                probe[boss.id] = { name = boss.name, flags = new, at = RP.Time() }
            end
        end)
        if not ok then RP.Oops(err) end
    end)
end)

-- for /realplus debug: one line per boss recorded, at most `max` lines
function RP.ProbeLines(max)
    local out = {}
    local probe = RP.DB and RP.DB.probe
    if type(probe) ~= "table" or not next(probe) then
        return { "Recorder: nothing yet (loot a Real from a boss with Real+ on, then run this again)" }
    end
    local ids = {}
    for id in pairs(probe) do ids[#ids + 1] = id end
    table.sort(ids)
    for _, id in ipairs(ids) do
        if #out >= (max or 12) then break end
        local p = probe[id]
        local parts = {}
        for _, flag in ipairs(type(p.flags) == "table" and p.flags or {}) do
            local on = false
            if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
                local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, flag)
                on = ok and not Secret(v) and v == true
            end
            parts[#parts + 1] = tostring(flag) .. (on and "+" or "-")
        end
        out[#out + 1] = "Recorder: " .. tostring(p.name) .. " (" .. id .. "): "
            .. (#parts > 0 and table.concat(parts, " ") or "no flag changed")
    end
    return out
end
