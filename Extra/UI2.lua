-- Real+ (Update 12): Dungeon Journal's own note of looted Reals counts too.
--
-- Dungeon Journal (ForeverDungeonJournal, by ExehnTV) has a Tarnished Undermine Real page and keeps its own record,
-- per character, of which boss gave you a Real today. Most people have it installed and had it long before Real+,
-- so on the day Real+ is installed, or on a day it was switched off, the journal already knows what Real+ missed.
-- It is read through the journal's own functions, the way the DailyReals add-on does (which is where their shape
-- is taken from; the journal itself is only on CurseForge):
--   ForeverDungeonJournal_NS.ORDER                    its dungeons, by name
--   .RealDungeon(dungeon)                             does this dungeon pay Reals
--   .RealEntries(dungeon)                             { { members = { boss names }, worth = n, key = name }, ... }
--   .RealLooted(dungeon, boss name)                   looted today
-- Nothing of the journal's is changed. If it is not installed, or a later version looks different, this finds
-- nothing and changes nothing; /realplus debug says what it found.
local ADDON, RP = ...

local Secret = RP.Secret

-- the journal's names for the dungeons Real+ lists, used when it has no ORDER
local DUNGEONS = { "Scholomance", "Stratholme: Living", "Stratholme: Undead", "Lower Blackrock Spire",
    "Upper Blackrock Spire", "Dire Maul: East", "Dire Maul: West", "Dire Maul: North", "Blackmaw Hold",
    "Shaper's Terrace", "Sunken Temple", "Blackrock Depths" }
-- names the journal may use for a boss Real+ lists under another name (a pair's other half, a boss's first form)
local ALSO = {
    hazzas = "Morphaz", morphazhazzas = "Morphaz", morphazandhazzas = "Morphaz",
    weaver = "Dreamscythe", dreamscytheweaver = "Dreamscythe", dreamscytheandweaver = "Dreamscythe",
    ogomthewretched = "Jammal'an the Prophet", jammalanogom = "Jammal'an the Prophet", jammalanandogom = "Jammal'an the Prophet",
    izharel = "Izha'Rel and Tor'Rel", torrel = "Izha'Rel and Tor'Rel", izhareltorrel = "Izha'Rel and Tor'Rel",
    grandcrusaderdathrohan = "Balnazzar",
}

local seen, seenAt = {}, nil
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
        for other, name in pairs(ALSO) do byName[other] = byName[Plain(name)] end
    end
    return byName[Plain(name)]
end

local function Look()
    local found, count = {}, 0
    local fdj = rawget(_G, "ForeverDungeonJournal_NS")
    if type(fdj) ~= "table" or type(fdj.RealEntries) ~= "function" or type(fdj.RealLooted) ~= "function" then
        seen, status = found, "not found (Real+ uses its own note only)"
        return
    end
    local dungeons = type(fdj.ORDER) == "table" and fdj.ORDER or DUNGEONS
    for _, dungeon in ipairs(dungeons) do
        local pays = true
        if type(fdj.RealDungeon) == "function" then
            local ok, v = pcall(fdj.RealDungeon, dungeon)
            pays = ok and v and true or false
        end
        local ok, entries = false, nil
        if pays then ok, entries = pcall(fdj.RealEntries, dungeon) end
        if ok and type(entries) == "table" then
            for _, e in ipairs(entries) do
                local members = type(e) == "table" and type(e.members) == "table" and e.members or {}
                local first = members[1] or (type(e) == "table" and e.key)
                local got, looted = false, nil
                if first then got, looted = pcall(fdj.RealLooted, dungeon, first) end
                if got and not Secret(looted) and looted then
                    local boss = Find(type(e.key) == "string" and e.key or nil)
                    for _, m in ipairs(members) do boss = boss or Find(m) end
                    if boss and not found[boss.id] then
                        found[boss.id] = true
                        count = count + 1
                    end
                end
            end
        end
    end
    seen, status = found, "found, it has " .. count .. " " .. (count == 1 and "boss" or "bosses") .. " as looted today"
end

local function SafeLook()
    local ok, err = pcall(Look)
    if not ok then seen, status = {}, "could not be read (" .. tostring(err) .. ")" end
    seenAt = GetTime()
end

-- has the journal noted this boss's Real today (looked up afresh every few seconds, not on every redraw)
function RP.JournalPaid(boss)
    local now = GetTime()
    if not seenAt or now - seenAt > 5 or now < seenAt then SafeLook() end
    return seen[boss.id] == true
end

function RP.JournalStatus()
    SafeLook()
    return "Dungeon Journal: " .. status
end

-- the ids of the bosses the journal has as looted today and Real+ has no note of, lowest first
function RP.JournalOnly()
    local out = {}
    local looted = RP.C and RP.C.looted or {}
    for id in pairs(seen) do
        if looted[id] == nil then out[#out + 1] = id end
    end
    table.sort(out)
    return out
end

-- look again right away when something just happened
local function Stale() seenAt = nil end
RP.On("RP_LOGIN", Stale)
RP.On("PLAYER_ENTERING_WORLD", Stale)
RP.On("RP_NOTED", Stale)
RP.On("LOOT_CLOSED", Stale)
