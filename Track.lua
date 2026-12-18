-- Real+: what you hold and which bosses already paid today.
--
-- The game has no lookup for "has this boss paid me today", so Real+ keeps its own note, per character, and wipes it
-- at the daily reset. How it knows:
--   * the loot window says which corpse each slot comes from. Taking a Real from a listed boss marks that boss paid;
--     a listed boss whose loot holds no Real has already paid today (that also catches bosses looted before Real+
--     was installed, as soon as you open their corpse again).
--   * if the loot window's owner is hidden (the game hides who is who inside some dungeons), the Real goes to the
--     boss whose encounter just ended.
-- Nothing here runs on a timer except one wake-up at the daily reset.
local ADDON, RP = ...

local Secret = RP.Secret

---------------------------------------------------------------------------
-- Reals held: the currency, plus loose Real items in the bags
---------------------------------------------------------------------------
local ItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount

local lastHeld = 0

local function ReadReals()
    local n = 0
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local info = C_CurrencyInfo.GetCurrencyInfo(RP.CURRENCY)
        if type(info) == "table" and not Secret(info.quantity) and tonumber(info.quantity) then n = info.quantity end
    end
    if ItemCount then
        local c = ItemCount(RP.REAL_ITEM)
        if not Secret(c) and tonumber(c) then n = n + c end
    end
    return n
end

-- (a game call that fails or hides its answer keeps the last number known: the window never throws over it)
function RP.Reals()
    local ok, n = pcall(ReadReals)
    if ok and type(n) == "number" then lastHeld = n end
    return lastHeld
end

function RP.RealIcon()
    if C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo then
        local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, RP.CURRENCY)
        if ok and type(info) == "table" and info.iconFileID then return info.iconFileID end
    end
    return "Interface\\Icons\\INV_Misc_Coin_01"
end

---------------------------------------------------------------------------
-- The daily reset
---------------------------------------------------------------------------
local wakeFor

local function SecondsToReset()
    local left
    if C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset then
        local ok, s = pcall(C_DateAndTime.GetSecondsUntilDailyReset)
        if ok and tonumber(s) and s > 0 then left = s end
    end
    if not left and GetQuestResetTime then
        local ok, s = pcall(GetQuestResetTime)
        if ok and tonumber(s) and s > 0 then left = s end
    end
    return left
end

-- Wipes today's note once the reset has passed, and sets the wake-up for the next one. Called before anything is
-- noted, so a Real looted right after the reset isn't wiped with yesterday's.
RP.SecondsToReset = SecondsToReset

function RP.CheckReset()
    local c = RP.C
    if not c then return end
    local now = RP.Time()
    if c.resetAt and now >= c.resetAt then
        wipe(c.looted)
        wipe(c.marked)
        wipe(c.ticked)
        c.resetAt = nil
        RP.Fire("RP_CHANGED")
    end
    local left = SecondsToReset()
    if not left then return end
    local at = now + left
    c.resetAt = at
    if wakeFor and math.abs(wakeFor - at) <= 60 then return end
    wakeFor = at
    C_Timer.After(left + 2, function()
        if wakeFor ~= at then return end
        wakeFor = nil
        RP.CheckReset()
    end)
end

---------------------------------------------------------------------------
-- Today's note: looted[boss id] = Reals it paid (0: its corpse held none, so it had already paid)
---------------------------------------------------------------------------
local lastNote = 0 -- GetTime() of the last boss noted from the loot window

local function Note(boss, amount)
    local c = RP.C
    if not (c and boss) then return end
    if c.looted[boss.id] ~= nil and (amount or 0) == 0 then return end
    c.looted[boss.id] = amount or boss.reals
    lastNote = GetTime()
    RP.Fire("RP_CHANGED")
    RP.Fire("RP_NOTED", boss, amount or boss.reals) -- (Extra/Logic2.lua's recorder listens)
end

-- Is this boss out of today's plans? Yes if Real+ saw it pay, if you ticked it or skipped its dungeon by hand, if
-- the game's own instance records list it as killed today or its learned "paid today" flag is on (both
-- Extra/Logic2.lua), or if another addon's note says it paid: Dungeon Journal's (Extra/UI2.lua) or Nova Instance
-- Tracker's (Extra/Logic1.lua).
-- own: leave the dungeon's skip out of it (the side panel shows a skipped dungeon's real ticks)
function RP.Paid(boss, own)
    local c = RP.C
    if not c then return false end
    if c.looted[boss.id] ~= nil then return true end
    if c.ticked[boss.id] then return true end
    if not own and c.marked[boss.dungeon.key] then return true end
    if RP.GamePaid ~= nil and RP.GamePaid(boss) then return true end
    if RP.FlagPaid ~= nil and RP.FlagPaid(boss) then return true end
    if RP.JournalPaid ~= nil and RP.JournalPaid(boss) then return true end
    return RP.NovaPaid ~= nil and RP.NovaPaid(boss) or false
end

-- (Update 7) Skipping: a click on a dungeon's row takes it out of today's plans, whatever the reason (already ran
-- it, don't feel like it), and the plan fills up from what is left. Kept in c.marked, where the Today tab kept its
-- "already ran this" marks, so those carry over. Wiped at the daily reset with the rest of the note.
function RP.Skip(d)
    local c = RP.C
    if not (c and d) then return end
    c.marked[d.key] = true
    RP.Fire("RP_CHANGED")
end

-- (Update 8) Ticking: one boss you already did today, where Real+ could not see it. A second click takes the tick
-- off again (and Real+'s own note for that boss with it). A boss that another record has as done (the game's own,
-- Nova's) is not ours to undo.
function RP.Tick(boss)
    local c = RP.C
    if not (c and boss) then return end
    if c.ticked[boss.id] or c.looted[boss.id] ~= nil then
        c.ticked[boss.id] = nil
        c.looted[boss.id] = nil
    elseif not RP.Paid(boss) then
        c.ticked[boss.id] = true
    end
    RP.Fire("RP_CHANGED")
end

-- a skipped dungeon comes back; with no dungeon named, all of them do (ticks and loot notes stay)
function RP.Unskip(d)
    local c = RP.C
    if not c then return end
    if d then c.marked[d.key] = nil else wipe(c.marked) end
    RP.Fire("RP_CHANGED")
end

-- what is set by hand today, in the order of Data.lua: the skipped dungeons' names, and the ticked bosses' names
function RP.Hand()
    local skipped, ticked = {}, {}
    local c = RP.C
    if not c then return skipped, ticked end
    for _, d in ipairs(RP.DUNGEONS) do
        if c.marked[d.key] then
            skipped[#skipped + 1] = d.name
        else
            for _, boss in ipairs(d.bosses) do
                if c.ticked[boss.id] then ticked[#ticked + 1] = boss.name end
            end
        end
    end
    return skipped, ticked
end

-- Reals a dungeon can still pay today. quick: without its slow bosses (the Crates tab plans that way).
function RP.Left(d, quick)
    local n = 0
    for _, boss in ipairs(d.bosses) do
        if not (quick and boss.slow) and not RP.Paid(boss) then n = n + boss.reals end
    end
    return n
end

---------------------------------------------------------------------------
-- The loot window
---------------------------------------------------------------------------
local slots = {} -- loot slot -> { { boss, amount }, ... } for the slots holding Reals

local function NpcId(guid)
    if Secret(guid) or type(guid) ~= "string" then return nil end
    local kind, _, _, _, _, id = strsplit("-", guid)
    if kind ~= "Creature" and kind ~= "Vehicle" then return nil end
    return tonumber(id)
end

local function IsRealSlot(slot)
    local link = GetLootSlotLink and GetLootSlotLink(slot)
    if link and not Secret(link) and type(link) == "string" then
        local kind, id = link:match("|H(%a+):(%d+)")
        id = tonumber(id)
        if (kind == "currency" and id == RP.CURRENCY) or (kind == "item" and id == RP.REAL_ITEM) then return true end
    end
    if GetLootSlotInfo then
        local _, _, _, currencyID = GetLootSlotInfo(slot)
        if currencyID and not Secret(currencyID) and currencyID == RP.CURRENCY then return true end
    end
    return false
end

local function OnLoot()
    wipe(slots)
    if not (GetLootSourceInfo and GetNumLootItems and RP.C) then return end
    RP.CheckReset()
    local seen, paying = {}, {}
    for slot = 1, (GetNumLootItems() or 0) do
        local real = IsRealSlot(slot)
        local src = { GetLootSourceInfo(slot) } -- guid, amount, guid, amount...
        for i = 1, #src, 2 do
            local id = NpcId(src[i])
            local boss = id and RP.BY_NPC[id]
            if boss then
                seen[boss] = true
                if real then
                    paying[boss] = true
                    local amount = src[i + 1]
                    amount = (not Secret(amount) and tonumber(amount)) or boss.reals
                    slots[slot] = slots[slot] or {}
                    table.insert(slots[slot], { boss, amount })
                end
            end
        end
    end
    for boss in pairs(seen) do
        if not paying[boss] and not RP.Paid(boss) then Note(boss, 0) end
    end
end

local function OnSlotCleared(slot)
    local list = slots[slot]
    if not list then return end
    slots[slot] = nil
    for _, s in ipairs(list) do Note(s[1], s[2]) end
end

---------------------------------------------------------------------------
-- The fallback: Reals went up and the loot window didn't say whose they were
---------------------------------------------------------------------------
local held          -- Reals held when last looked
local ended         -- { boss, at }: the listed boss whose encounter ended last

local function OnEncounterEnd(encounterID, _, _, _, success)
    if Secret(encounterID) or Secret(success) then return end
    if success ~= 1 and success ~= true then return end
    local boss = RP.BY_ENC[tonumber(encounterID) or 0]
    if boss then ended = { boss, GetTime() } end
end

local function OnRealsChanged()
    local now = RP.Reals()
    local was = held
    held = now
    if was and now > was then
        -- nothing from the loot window in the last moments: give it to the boss that just died (within 15 minutes)
        if GetTime() - lastNote > 3 and ended and GetTime() - ended[2] < 900 and not RP.Paid(ended[1]) then
            RP.CheckReset()
            Note(ended[1], now - was)
        end
    end
    if was ~= now then RP.Fire("RP_CHANGED") end
end

---------------------------------------------------------------------------
-- Pix Xizzix: the real prices, straight from the vendor window
---------------------------------------------------------------------------
local function OnMerchant()
    if not (GetMerchantNumItems and GetMerchantItemCostInfo and GetMerchantItemCostItem and RP.DB) then return end
    local changed
    for i = 1, (GetMerchantNumItems() or 0) do
        local costs = GetMerchantItemCostInfo(i) or 0
        for j = 1, costs do
            local _, amount, link = GetMerchantItemCostItem(i, j)
            local id = type(link) == "string" and tonumber(link:match("|Hcurrency:(%d+)") or link:match("|Hitem:(%d+)"))
            if (id == RP.CURRENCY or id == RP.REAL_ITEM) and tonumber(amount) then
                local name
                if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
                    local info = C_MerchantFrame.GetItemInfo(i)
                    name = type(info) == "table" and info.name or nil
                end
                if not name and GetMerchantItemInfo then name = GetMerchantItemInfo(i) end
                if type(name) == "string" and name ~= "" then
                    local old = RP.DB.vendor[name]
                    if not old or old.cost ~= amount then changed = true end
                    RP.DB.vendor[name] = { cost = amount, link = GetMerchantItemLink and GetMerchantItemLink(i) or nil }
                end
            end
        end
    end
    if changed then RP.Fire("RP_CHANGED") end
end

---------------------------------------------------------------------------
-- Wiring (each handler guarded: a game call that changed must never throw into the player's face)
---------------------------------------------------------------------------
local function Safe(fn)
    return function(...)
        local ok = pcall(fn, ...)
        return ok
    end
end

RP.On("RP_LOGIN", function()
    held = RP.Reals()
    RP.CheckReset()
end)
RP.On("PLAYER_ENTERING_WORLD", Safe(function()
    if not RP.C then return end
    held = RP.Reals()
    RP.CheckReset()
end))
RP.On("LOOT_READY", Safe(OnLoot))
RP.On("LOOT_OPENED", Safe(OnLoot))
RP.On("LOOT_SLOT_CLEARED", Safe(OnSlotCleared))
RP.On("ENCOUNTER_END", Safe(OnEncounterEnd))
RP.On("CURRENCY_DISPLAY_UPDATE", Safe(OnRealsChanged))
RP.On("BAG_UPDATE_DELAYED", Safe(OnRealsChanged))
RP.On("MERCHANT_SHOW", Safe(OnMerchant))
