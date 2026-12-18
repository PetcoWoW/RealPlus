-- Real+: a small planner for Tarnished Undermine Reals in WoW Forever. Pick an item (or go for crates) and it says
-- which dungeons to run. It keeps its own note of which bosses already paid today (the game has no lookup for that)
-- and forgets it at the daily reset. No chat lines, no sounds, no pop-ups: one small window, /realplus.
local ADDON, RP = ...

local GetMeta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
RP.VERSION = (GetMeta and GetMeta(ADDON, "Version")) or "dev"
RP.BUILD = tonumber(GetMeta and GetMeta(ADDON, "X-Build") or "") or 0
RP.ICON = "Interface\\AddOns\\" .. ADDON .. "\\media\\icon"

-- now, by the game server's clock (a computer clock that is off must not move the daily reset)
function RP.Time()
    if GetServerTime then
        local ok, t = pcall(GetServerTime)
        if ok and t then return t end
    end
    return time()
end

-- inside dungeons the game can hand addons "secret" values that can't be compared or used as keys: skip those
local issecret = _G.issecretvalue
function RP.Secret(v)
    return issecret ~= nil and issecret(v) or false
end

---------------------------------------------------------------------------
-- When something of ours fails: keep the last few (for /realplus debug), then tell the game's error handler as usual
---------------------------------------------------------------------------
function RP.Oops(err)
    local db = RP.DB
    if db then
        db.errors = type(db.errors) == "table" and db.errors or {}
        table.insert(db.errors, 1, "v" .. tostring(RP.VERSION) .. " " .. tostring(err))
        while #db.errors > 5 do table.remove(db.errors) end
    end
    if geterrorhandler then geterrorhandler()(err) end
end

-- for the window's buttons and boxes: the same, around one script
function RP.Guard(fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then RP.Oops(err) end
    end
end

---------------------------------------------------------------------------
-- Events: game events and our own ("RP_*") share one dispatcher
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

function RP.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        if not event:find("^RP_") then pcall(eventFrame.RegisterEvent, eventFrame, event) end
    end
    table.insert(handlers[event], fn)
end

-- Each handler runs on its own: if one fails, the game's error handler hears of it and the rest still run (a failed
-- handler must never cost the others their turn: the minimap button is made by one).
function RP.Fire(event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        local ok, err = pcall(list[i], ...)
        if not ok then RP.Oops(err) end
    end
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    RP.Fire(event, ...)
end)

---------------------------------------------------------------------------
-- Saved data: one table, one entry per character (Reals and the daily lockout are per character)
---------------------------------------------------------------------------
local function CharKey()
    local name = UnitName and UnitName("player") or "?"
    local realm = GetRealmName and GetRealmName() or "?"
    return tostring(name) .. "-" .. tostring(realm)
end

local function InitDB()
    RealPlusDB = type(RealPlusDB) == "table" and RealPlusDB or {}
    local db = RealPlusDB
    db.chars = type(db.chars) == "table" and db.chars or {}
    db.vendor = type(db.vendor) == "table" and db.vendor or {}
    local key = CharKey()
    local c = type(db.chars[key]) == "table" and db.chars[key] or {}
    db.chars[key] = c
    c.looted = type(c.looted) == "table" and c.looted or {}
    c.marked = type(c.marked) == "table" and c.marked or {}
    c.ticked = type(c.ticked) == "table" and c.ticked or {}
    c.tab = c.tab == "crates" and c.tab or "gear" -- (the Today tab is gone since Update 7)
    RP.DB, RP.C, RP.KEY = db, c, key
end

RP.On("ADDON_LOADED", function(name)
    if name ~= ADDON then return end
    InitDB()
    RP.Fire("RP_READY")
end)

-- the character's name can still be unknown when the addon loads: settle the entry again at login
RP.On("PLAYER_LOGIN", function()
    InitDB()
    RP.Fire("RP_LOGIN")
end)

---------------------------------------------------------------------------
-- Opening it: /realplus, the minimap button, or a key binding of your own (RealPlus_Toggle)
---------------------------------------------------------------------------
function RP.Toggle()
    if RP.UI and RP.UI.Toggle then RP.UI.Toggle() end
end

RealPlus_Toggle = RP.Toggle
SLASH_REALPLUS1 = "/realplus"
-- /realplus debug: what Real+ knows, in chat, for a screenshot when something looks wrong (the only chat it ever writes)
local function Debug()
    local c = RP.C or {}
    local paid = 0
    for _ in pairs(c.looted or {}) do paid = paid + 1 end
    print("|cffe2b34aReal+|r " .. tostring(RP.VERSION) .. " (build " .. tostring(RP.BUILD) .. ")")
    print("  Reals " .. tostring(RP.Reals and RP.Reals()) .. ", tab " .. tostring(c.tab) .. ", picked " .. tostring(c.pick)
        .. ", bosses noted today " .. paid)
    if RP.NovaStatus then print("  " .. RP.NovaStatus()) end
    if RP.JournalStatus then print("  " .. RP.JournalStatus()) end
    if RP.HereStatus then print("  " .. RP.HereStatus()) end
    if RP.GameStatus then print("  " .. RP.GameStatus()) end
    if RP.FlagLines then
        for _, line in ipairs(RP.FlagLines()) do print("  " .. line) end
    end
    if RP.ProbeLines then
        for _, line in ipairs(RP.ProbeLines(6)) do print("  " .. line) end
    end
    local errors = RP.DB and RP.DB.errors or {}
    if #errors == 0 then print("  no errors noted") end
    for i, e in ipairs(errors) do print("  error " .. i .. ": " .. tostring(e)) end
end

SlashCmdList.REALPLUS = function(msg)
    if type(msg) == "string" and msg:lower():find("debug", 1, true) then Debug() else RP.Toggle() end
end
