-- Real+ (Update 10): which dungeon you are standing in, so the window can put it at the top of the list.
--
-- The game gives every instance a number (the 8th value of GetInstanceInfo). The old dungeons' numbers are known.
-- Three of them hold more than one dungeon of ours: both sides of Stratholme, both halves of Blackrock Spire, the
-- three wings of Dire Maul. There the number cannot tell them apart, so (Update 13) the name of the room you
-- stand in does: "King's Square" is the Living side, "Elders' Square" the Undead one. The room names and the two
-- new dungeons' numbers (Blackmaw Hold 2974, Shaper's Terrace 3001) are from Dungeon Journal by Exehn
-- (Systems/WingFromText.lua, Core/Journal.lua). Room names are English: in another language, or in a room not on
-- the list, all the dungeons of that instance count as "here" until a boss of one pays or is found paid; from then
-- on it is that one. An instance found only by its name has its number remembered once a boss there is noted
-- (RealPlusDB.instances). /realplus debug says where Real+ thinks you are.
local ADDON, RP = ...

local Secret = RP.Secret

local INSTANCE = {
    [289] = { "scholo" },
    [329] = { "stratlive", "stratdead" },
    [229] = { "lbrs", "ubrs" },
    [429] = { "dmeast", "dmwest", "dmnorth" },
    [109] = { "st" },
    [230] = { "brd" },
    [2974] = { "blackmaw" },
    [3001] = { "shaper" },
}
local ROOMS = {
    dmeast = { "Warpwood Quarter", "The Hidden Reach", "The Conservatory", "The Shrine of Eldretharr" },
    dmwest = { "Capital Gardens", "Court of the Highborne", "Prison of Immol'thar", "The Athenaeum" },
    dmnorth = { "Gordok Commons", "The Gordok Commons", "Halls of Destruction" },
    stratlive = { "King's Square", "Market Row", "Crusaders' Square", "Festival Lane", "The Scarlet Bastion",
        "The Hall of Lights", "The Hoard", "The Crimson Throne" },
    stratdead = { "Elders' Square", "The Gauntlet", "Slaughter Square", "The Slaughter House" },
    lbrs = { "Hordemar City", "Tazz'Alaor", "Skitterweb Tunnels", "Mok'Doom", "The Storehouse", "Halycon's Lair",
        "Chamber of Battle", "The Burning Shrine" },
    ubrs = { "Hall of Binding", "The Rookery", "Hall of Blackhand", "Blackrock Stadium", "Dragonspire Hall",
        "The Beast's Lair", "Spire Throne", "The Furnace" },
}
local NAMES = {
    blackmawhold = { "blackmaw" },
    shapersterrace = { "shaper" },
    theshapersterrace = { "shaper" },
    scholomance = { "scholo" },
    stratholme = { "stratlive", "stratdead" },
    blackrockspire = { "lbrs", "ubrs" },
    diremaul = { "dmeast", "dmwest", "dmnorth" },
    sunkentemple = { "st" },
    thetempleofatalhakkar = { "st" },
    blackrockdepths = { "brd" },
}

local byKey
local here = {}        -- dungeon -> true
local hereId, wing     -- the instance's number; the one dungeon of it a boss has pointed to
local status = "not looked yet"

local function Plain(s)
    return (s:lower():gsub("[^%a]", ""))
end

local roomOf
local function Room()
    if not GetSubZoneText then return nil end
    local sub = GetSubZoneText()
    if Secret(sub) or type(sub) ~= "string" or sub == "" then return nil end
    if not roomOf then
        roomOf = {}
        for key, rooms in pairs(ROOMS) do
            for _, room in ipairs(rooms) do roomOf[Plain(room)] = key end
        end
    end
    return roomOf[Plain(sub)]
end

local function Dungeon(key)
    if not byKey then
        byKey = {}
        for _, d in ipairs(RP.DUNGEONS) do byKey[d.key] = d end
    end
    return byKey[key]
end

local function Look()
    local found, id, name = {}, nil, nil
    if IsInInstance and IsInInstance() and GetInstanceInfo then
        local n, _, _, _, _, _, _, instance = GetInstanceInfo()
        if not Secret(instance) and type(instance) == "number" then id = instance end
        if not Secret(n) and type(n) == "string" then name = n end
        local keys = id and INSTANCE[id]
        if not keys and id and RP.DB and type(RP.DB.instances) == "table" and RP.DB.instances[id] then
            keys = { RP.DB.instances[id] }
        end
        if not keys and name then keys = NAMES[Plain(name)] end
        if not keys and GetRealZoneText then
            local zone = GetRealZoneText()
            if not Secret(zone) and type(zone) == "string" then keys = NAMES[Plain(zone)] end
        end
        if id ~= hereId then wing = nil end
        -- several dungeons under one number: the room you stand in says which
        if keys and #keys > 1 then
            local room = Room()
            for _, key in ipairs(keys) do
                if key == room then wing = key end
            end
        end
        for _, key in ipairs(keys or {}) do
            local d = Dungeon(key)
            if d and (not wing or wing == key) then found[d] = true end
        end
    else
        wing = nil
    end
    local changed, count, only = id ~= hereId, 0, nil
    for d in pairs(found) do
        count, only = count + 1, d
        if not here[d] then changed = true end
    end
    for d in pairs(here) do
        if not found[d] then changed = true end
    end
    -- walking into a dungeon you had skipped: you are running it after all
    if id ~= hereId and count == 1 and RP.C and RP.C.marked[only.key] then
        RP.C.marked[only.key] = nil
        changed = true
    end
    here, hereId = found, id
    if count == 0 then
        status = id and ("in an instance Real+ does not list (number " .. id .. ", " .. tostring(name) .. ")") or "not in a dungeon"
    else
        local names = {}
        for _, d in ipairs(RP.DUNGEONS) do
            if found[d] then names[#names + 1] = d.name end
        end
        status = table.concat(names, " / ") .. " (number " .. tostring(id) .. ")"
    end
    if changed then RP.Fire("RP_CHANGED") end
end

local function SafeLook()
    local ok, err = pcall(Look)
    if not ok then status = "could not be read (" .. tostring(err) .. ")" end
end

-- the dungeons you are in right now: { [dungeon] = true }
function RP.Here()
    return here
end

function RP.HereStatus()
    return "Where: " .. status
end

RP.On("RP_LOGIN", SafeLook)
RP.On("PLAYER_ENTERING_WORLD", SafeLook)
RP.On("ZONE_CHANGED_NEW_AREA", SafeLook)
RP.On("ZONE_CHANGED", SafeLook)
RP.On("ZONE_CHANGED_INDOORS", SafeLook)

-- a boss noted while you are inside: it says which dungeon of a shared instance this is, and teaches the number
-- of an instance that was found by name
RP.On("RP_NOTED", function(boss)
    if not (boss and hereId) then return end
    local d = boss.dungeon
    if here[d] then
        if wing ~= d.key then
            wing = d.key
            SafeLook()
        end
        if not INSTANCE[hereId] and RP.DB then
            if type(RP.DB.instances) ~= "table" then RP.DB.instances = {} end
            RP.DB.instances[hereId] = d.key
        end
    end
end)
