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
            local all = {}
            for id in pairs(now) do
                if not before[id] then all[#all + 1] = id end
            end
            table.sort(all)
            if RP.LearnFlag then RP.LearnFlag(boss, all) end
            local new = {}
            for i = 1, math.min(#all, PROBE_FLAGS) do new[i] = all[i] end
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
        if RP.DB and type(RP.DB.flags) == "table" and next(RP.DB.flags) then return out end
        return { "Recorder: nothing yet (loot a Real from a boss with Real+ on, then run this again)" }
    end
    local ids = {}
    for id in pairs(probe) do ids[#ids + 1] = id end
    table.sort(ids)
    local learned = RP.DB and type(RP.DB.flags) == "table" and RP.DB.flags or {}
    for _, id in ipairs(ids) do
        if #out >= (max or 12) then break end
        local p = probe[id]
        if learned[id] then p = { name = p.name, flags = {} , skip = true } end
        local parts = {}
        for _, flag in ipairs(type(p.flags) == "table" and p.flags or {}) do
            local on = false
            if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
                local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, flag)
                on = ok and not Secret(v) and v == true
            end
            parts[#parts + 1] = tostring(flag) .. (on and "+" or "-")
        end
        if not p.skip then -- (a boss whose flag is learned is in the list above already)
            out[#out + 1] = "Recorder: " .. tostring(p.name) .. " (" .. id .. "): "
                .. (#parts > 0 and table.concat(parts, " ") or "no flag changed")
        end
    end
    return out
end

---------------------------------------------------------------------------
-- 3. (Update 9) Learning the flags and reading the day from them
--
-- Jay's first recording (Dec 18): Rattlegore's Real turned on flag 83973, and nothing else. The quest Pix gives for
-- your first Real is 83934, so that flag sits in the Reals' own block of ids: it looks like the game's "this boss
-- paid you today" mark. Wowhead lists no such quests, so there is no table to copy: Real+ learns it boss by boss.
--   * A Real lands and exactly one flag turned on: that flag is noted for the boss (RealPlusDB.flags, shared by
--     your characters), with the character and the time of the next reset.
--   * After that reset, on the same character, before the boss is looted again: flag off means it is a daily flag
--     (kept, and trusted from then on); flag still on means it is something else (not used).
--   * A trusted flag that is on = that boss has paid today, on any character, whether or not Real+ was running.
-- /realplus debug lists what is learned ("*" trusted, "?" waiting for a reset, "x" not daily) and every flag that
-- is on in the Reals' block right now.
--
-- (Update 11) Jay's second recording (Dec 18, all of Scholomance): one flag per boss, one after the other, in the
-- order the bosses stand in Data.lua: Kirtonos 83971 and Jandice 83972 (on, looted before the recorder existed),
-- Rattlegore 83973, Marduk 83974, Vectus 83975, Ras 83976, Malicia 83977, Krastinov 83978, Polkelt 83979, the
-- Ravenian 83980, Alexei 83981, Illucia 83982, Gandling 83983. Stratholme follows from 83984. Flags were also on
-- for bosses he had killed before Real+ was installed, which is exactly what this is for.
-- So only flags inside the block count (anything else turning on at that moment is some other quest), and still
-- exactly one of them: two bosses looted in the same couple of seconds turn on two, and guessing which is whose
-- would teach a wrong flag for good. Such a pair is simply learned another day. (Whether a boss paying two or three
-- Reals carries more than one flag is not known yet; if so it shows under "Recorder:" in /realplus debug.)
---------------------------------------------------------------------------
--
-- (Update 15) Jay's third recording (Dec 18, after Lower Blackrock Spire and Shaper's Terrace):
--   * Lower Blackrock Spire is 83947-83954: Omokk, Vosh'gajin (not killed, and the one flag that stayed off),
--     Voone, Smolderweb, Urok, Gizrul, Halycon, Wyrmthalak. Wyrmthalak pays three Reals and has one flag, so it
--     is one flag per boss however much it pays.
--   * The dungeons new in WoW Forever have their flags in another block: Shaper's Terrace is 96198-96203,
--     Titanosaur, Izha'Rel and Tor'Rel, Venomridge, Thunderhoof, Direhorn Matriarch, Nanaya. Six flags for the six
--     bosses Real+ lists, none in between for the four raptors.
--   * Other flags turn on with those bosses too (100486-100489), far outside both blocks; they are left alone.
--   * Counting every flag that was on in the first block (34, without Pix's quest) plus Shaper's six gives 40,
--     and Dungeon Journal had exactly 40 bosses as looted that day: every flag on was a boss that had paid.
local BLOCKS = { { 83900, 84400 }, { 96000, 96500 } }

local function InBlock(flag)
    if type(flag) ~= "number" then return false end
    for _, b in ipairs(BLOCKS) do
        if flag >= b[1] and flag <= b[2] then return true end
    end
    return false
end

local function FlagOn(flag)
    if not (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) then return false end
    local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, flag)
    return ok and not Secret(v) and v == true
end

local function Learned()
    if not RP.DB then return nil end
    if type(RP.DB.flags) ~= "table" then RP.DB.flags = {} end
    return RP.DB.flags
end

-- called by the recorder with every flag that turned on with this boss's Real
function RP.LearnFlag(boss, all)
    local flags = Learned()
    if not flags then return end
    local new = {}
    for _, flag in ipairs(all) do
        if InBlock(flag) then new[#new + 1] = flag end
    end
    if #new ~= 1 then return end
    local flag, e = new[1], flags[boss.id]
    if e and e.daily == true then return end                     -- a trusted one stands
    if e and e.flag == flag and e.daily == nil then return end   -- already waiting for its reset
    local left = RP.SecondsToReset and RP.SecondsToReset() or nil
    if not left then return end
    local now = RP.Time()
    flags[boss.id] = { flag = flag, on = now, reset = now + left, char = RP.KEY }
end

-- after a reset: is each flag learned yesterday off again?
local function Judge()
    local c, flags = RP.C, Learned()
    if not (c and flags) then return end
    -- (a quest log that has not loaded yet would read every flag as off: wait until it holds something)
    local loaded = Flags()
    if not loaded or not next(loaded) then return end
    RP.CheckReset()
    local now = RP.Time()
    for id, e in pairs(flags) do
        if type(e) == "table" and e.daily == nil and e.char == RP.KEY and type(e.reset) == "number"
            and now > e.reset + 60 and now < e.reset + 86400 - 60 and c.looted[id] == nil then
            e.daily = not FlagOn(e.flag)
        end
    end
end

-- What Update 8's recorder wrote down today counts as learned too (it is how Rattlegore's flag was found): a boss
-- with a single flag, recorded since the last reset, whose flag is on for this character right now.
local function Seed()
    local flags, probe = Learned(), RP.DB and RP.DB.probe
    local left = RP.SecondsToReset and RP.SecondsToReset() or nil
    if not (flags and type(probe) == "table" and left) then return end
    local now = RP.Time()
    for id, p in pairs(probe) do
        if not flags[id] and type(p) == "table" and type(p.flags) == "table" and type(p.at) == "number"
            and p.at > now + left - 86400 then
            -- exactly one of its flags inside the blocks, as when learning live
            local mine, count = nil, 0
            for _, flag in ipairs(p.flags) do
                if InBlock(flag) then mine, count = flag, count + 1 end
            end
            if count == 1 and FlagOn(mine) then
                flags[id] = { flag = mine, on = p.at, reset = now + left, char = RP.KEY }
            end
        end
    end
end

local function SafeJudge()
    local ok, err = pcall(function() Seed(); Judge() end)
    if not ok then RP.Oops(err) end
end

RP.On("RP_LOGIN", function() C_Timer.After(5, SafeJudge) end)
RP.On("PLAYER_ENTERING_WORLD", function() C_Timer.After(5, SafeJudge) end)

-- which bosses have a trusted flag on (looked up afresh every few seconds, not on every redraw)
local paid, paidAt = {}, nil
function RP.FlagPaid(boss)
    local flags = Learned()
    if not flags then return false end
    local now = GetTime()
    if not paidAt or now - paidAt > 3 or now < paidAt then
        paid, paidAt = {}, now
        for id, e in pairs(flags) do
            if type(e) == "table" and e.daily == true and FlagOn(e.flag) then paid[id] = true end
        end
    end
    return paid[boss.id] == true
end

-- for /realplus debug
function RP.FlagLines()
    local out = {}
    SafeJudge()
    paidAt = nil
    local flags = Learned() or {}
    local ids, trusted = {}, 0
    for id, e in pairs(flags) do
        if type(e) == "table" then
            ids[#ids + 1] = id
            if e.daily == true then trusted = trusted + 1 end
        end
    end
    table.sort(ids)
    out[#out + 1] = "Flags learned: " .. #ids .. " (" .. trusted .. " trusted)"
    local line = {}
    for i, id in ipairs(ids) do
        local e = flags[id]
        line[#line + 1] = id .. "=" .. tostring(e.flag) .. (e.daily == true and "*" or (e.daily == false and "x" or "?"))
        if #line == 6 or i == #ids then
            out[#out + 1] = "  " .. table.concat(line, " ")
            line = {}
        end
    end
    -- the flags that are on in each block, runs written short: "83971-83983"
    for _, b in ipairs(BLOCKS) do
        local on, from, to = {}, nil, nil
        for flag = b[1], b[2] + 1 do
            if flag <= b[2] and FlagOn(flag) then
                from, to = from or flag, flag
            elseif from then
                on[#on + 1] = from == to and tostring(from) or (from .. "-" .. to)
                from, to = nil, nil
            end
        end
        out[#out + 1] = "Flags on now, " .. b[1] .. " to " .. b[2] .. ": " .. (#on > 0 and table.concat(on, " ") or "none")
    end
    local looted = {}
    for id in pairs(RP.C and RP.C.looted or {}) do looted[#looted + 1] = id end
    table.sort(looted)
    out[#out + 1] = "Looted today (boss ids): " .. (#looted > 0 and table.concat(looted, " ") or "none")
    -- the bosses only Dungeon Journal has today (killed before Real+ was installed, or while it was off): with the
    -- flags above they show which flag is whose
    if RP.JournalOnly then
        local only = RP.JournalOnly()
        if #only > 0 then out[#out + 1] = "Only Dungeon Journal has (boss ids): " .. table.concat(only, " ") end
    end
    return out
end
