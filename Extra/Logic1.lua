-- Real+ and Nova Instance Tracker (Update 4).
--
-- The game has no lookup for which bosses already paid Reals today, so every addon keeps its own note. Nova
-- Instance Tracker keeps one too, and most people have had it running far longer than Real+: when it is installed,
-- Real+ reads its note as well, so bosses looted before Real+ was installed (or while it was off) still count.
--
-- Nova keeps it per character: NIT.data.myChars[name].bossKills[npc id or encounter id] =
--   { looted = { [item or currency id] = true }, resetTime = when the daily reset wipes it }
-- (read from its source, Modules/LootReminder.lua; nothing of Nova's is written or changed here). If Nova isn't
-- there, or its data ever changes shape, this simply answers "no" and Real+ carries on with its own note.
local ADDON, RP = ...

local function Kills()
    local nit = _G.NIT
    local data = type(nit) == "table" and nit.data or nil
    local chars = type(data) == "table" and data.myChars or nil
    local me = type(chars) == "table" and UnitName and chars[UnitName("player")] or nil
    local kills = type(me) == "table" and me.bossKills or nil
    return type(kills) == "table" and kills or nil
end

local function Looted(entry, now)
    if type(entry) ~= "table" or type(entry.looted) ~= "table" then return false end
    if not (tonumber(entry.resetTime) and entry.resetTime > now) then return false end
    return (entry.looted[RP.REAL_ITEM] or entry.looted[RP.CURRENCY]) and true or false
end

local function Read(boss)
    local kills = Kills()
    if not kills then return false end
    local now = RP.Time()
    for _, id in ipairs(boss.npcs) do
        if Looted(kills[id], now) then return true end
    end
    for _, id in ipairs(boss.encs) do
        if Looted(kills[id], now) then return true end
    end
    return false
end

function RP.NovaPaid(boss)
    local ok, paid = pcall(Read, boss)
    return ok and paid or false
end

-- for /realplus debug
function RP.NovaStatus()
    local ok, kills = pcall(Kills)
    if not (ok and kills) then return "Nova Instance Tracker: not found (Real+ uses its own note only)" end
    local n = 0
    for _, d in ipairs(RP.DUNGEONS) do
        for _, boss in ipairs(d.bosses) do
            if RP.NovaPaid(boss) then n = n + 1 end
        end
    end
    return "Nova Instance Tracker: found, it has " .. n .. " bosses as looted today"
end
