-- A small fake World of Warcraft for Real+'s tests: enough to load the addon, open its window, click through it and
-- play a few boss kills outside the game. It is strict where typos hide:
--   * a frame method that isn't in METHODS is an error (a misspelt SetColorTexture fails the test)
--   * every global the addon reads that doesn't exist is written down (mock.unknown)
-- Timers run when mock.run(seconds) is called. mock.errors collects every error.
mock = { errors = {}, now = 1797600000, clock = 1000, timers = {}, unknown = {}, objects = {},
    reals = 0, items = 0, loot = {}, resetIn = 3600 * 5, merchant = {} }

local function fail(where, e) mock.errors[#mock.errors + 1] = where .. ": " .. tostring(e) end

function mock.call(where, fn, ...)
    local args, n = { ... }, select("#", ...)
    local ok, e = xpcall(function() return fn(unpack(args, 1, n)) end, function(m) return debug.traceback(m, 2) end)
    if not ok then fail(where, e) end
    return ok
end

---------------------------------------------------------------------------
-- Frames, textures, font strings
---------------------------------------------------------------------------
local METHODS = {}
for name in ([[
SetPoint SetAllPoints ClearAllPoints SetSize SetWidth SetHeight SetFrameStrata SetFrameLevel GetFrameLevel
SetClampedToScreen SetMovable EnableMouse RegisterForDrag RegisterForClicks StartMoving StopMovingOrSizing GetPoint
SetScript GetScript RegisterEvent UnregisterEvent Show Hide SetShown IsShown CreateTexture CreateFontString CreateLine
SetColorTexture SetTexture SetTexCoord SetMask SetHighlightTexture SetFont SetTextColor SetJustifyH SetShadowColor
SetShadowOffset SetWordWrap SetText GetText SetAutoFocus SetTextInsets SetMaxLetters ClearFocus SetFocus HasFocus
SetStatusBarTexture SetStatusBarColor SetMinMaxValues SetValue GetValue SetThickness SetStartPoint SetEndPoint
GetWidth GetHeight GetCenter GetEffectiveScale SetOwner AddLine AddDoubleLine IsOwned Click EnableMouseWheel GetLeft GetTop
]]):gmatch("%S+") do METHODS[name] = true end

local Obj = {}
local m = {}
Obj.__index = function(self, k)
    if m[k] then return m[k] end
    if METHODS[k] then return function() end end
    if type(k) == "string" and k:match("^%u") then
        error("no such method on a " .. rawget(self, "__kind") .. ": " .. k, 2)
    end
    return nil
end

local function new(kind, name, parent)
    local o = setmetatable({ __kind = kind, __name = name, __parent = parent, __scripts = {}, __shown = true,
        __text = "", __w = 0, __h = 0, __points = {} }, Obj)
    mock.objects[#mock.objects + 1] = o
    if name then _G[name] = o end
    return o
end

-- a tooltip keeps its lines so a test can read them: { left, right, r, g, b }
function m:SetOwner(owner) self.__lines = {}; self.__owner = owner end
function m:IsOwned(owner) return self.__owner == owner end
function m:AddLine(text, r, g, b) self.__lines = self.__lines or {}; self.__lines[#self.__lines + 1] = { left = text, r = r, g = g, b = b } end
function m:AddDoubleLine(left, right, r, g, b) self.__lines = self.__lines or {}; self.__lines[#self.__lines + 1] = { left = left, right = right, r = r, g = g, b = b } end
function m:SetScript(s, fn) self.__scripts[s] = fn end
function m:GetScript(s) return self.__scripts[s] end
function m:RegisterEvent(e) self.__events = self.__events or {}; self.__events[e] = true end
function m:Show()
    local was = self.__shown
    self.__shown = true
    if not was and self.__scripts.OnShow then mock.call("OnShow", self.__scripts.OnShow, self) end
end
function m:Hide()
    local was = self.__shown
    self.__shown = false
    if was and self.__scripts.OnHide then mock.call("OnHide", self.__scripts.OnHide, self) end
end
function m:SetShown(v) if v then self:Show() else self:Hide() end end
function m:IsShown() return self.__shown end
function m:SetSize(w, h) self.__w, self.__h = w, h end
function m:SetWidth(w) self.__w = w end
function m:SetHeight(h) self.__h = h end
function m:GetWidth() return self.__w end
function m:GetHeight() return self.__h end
function m:GetCenter() return 0, 0 end
function m:GetLeft() return 321 end
function m:GetTop() return 654 end
function m:GetRight() if self == UIParent then return mock.screen or 1920 end return 321 + self.__w end
function m:GetEffectiveScale() return 1 end
function m:GetFrameLevel() return self.__level or 1 end
function m:SetFrameLevel(n) self.__level = n end
function m:ClearAllPoints() self.__points = {} end
function m:SetPoint(...) self.__points[#self.__points + 1] = { ... } end
function m:GetPoint() return "CENTER", UIParent, "CENTER", 12, 34 end
function m:CreateTexture() return new("Texture", nil, self) end
function m:CreateFontString() return new("FontString", nil, self) end
function m:CreateLine() return new("Line", nil, self) end
function m:SetText(t)
    self.__text = t == nil and "" or tostring(t)
    if self.__kind == "EditBox" and self.__scripts.OnTextChanged then
        mock.call("OnTextChanged", self.__scripts.OnTextChanged, self, false)
    end
end
function m:GetText() return self.__text end
function m:SetTexture(tex) self.__tex = tex end
function m:SetFocus()
    if self.__focus then return end
    self.__focus = true
    if self.__scripts.OnEditFocusGained then mock.call("OnEditFocusGained", self.__scripts.OnEditFocusGained, self) end
end
function m:ClearFocus()
    if not self.__focus then return end
    self.__focus = false
    if self.__scripts.OnEditFocusLost then mock.call("OnEditFocusLost", self.__scripts.OnEditFocusLost, self) end
end
function m:HasFocus() return self.__focus or false end
function m:SetMinMaxValues(a, b) self.__min, self.__max = a, b end
function m:SetValue(v) self.__value = v end
function m:GetValue() return self.__value end
-- A click, the way the game delivers it: mouse down, then (if the button is still on screen) the click itself.
-- mock.focusDrops: the game takes the focus from a text box on that same mouse-down, before the button hears of it.
function m:Click()
    if mock.focusDrops then
        for _, o in ipairs(mock.objects) do
            if o.__kind == "EditBox" and o.__focus then o:ClearFocus() end
        end
    end
    if not mock.visible(self) then return end
    if self.__scripts.OnMouseDown then mock.call("OnMouseDown", self.__scripts.OnMouseDown, self, "LeftButton") end
    if mock.visible(self) and self.__scripts.OnClick then mock.call("OnClick", self.__scripts.OnClick, self, "LeftButton") end
end

function CreateFrame(kind, name, parent) return new(kind, name, parent) end

-- shown, and every parent shown too
function mock.visible(o)
    local n = 0
    while o and n < 50 do
        if not o.__shown then return false end
        o, n = o.__parent, n + 1
    end
    return true
end

-- every text on screen under `root` (font strings and edit boxes), in the order they were made
function mock.texts(root)
    local out = {}
    for _, o in ipairs(mock.objects) do
        if (o.__kind == "FontString" or o.__kind == "EditBox") and o.__text ~= "" and mock.visible(o) then
            local p, n = o, 0
            while p and p ~= root and n < 50 do p, n = p.__parent, n + 1 end
            if p == root then out[#out + 1] = o.__text end
        end
    end
    return out
end

function mock.fire(event, ...)
    for _, o in ipairs(mock.objects) do
        if o.__events and o.__events[event] and o.__scripts.OnEvent then
            mock.call(event, o.__scripts.OnEvent, o, event, ...)
        end
    end
end

function mock.run(seconds)
    local stop = mock.now + seconds
    while mock.now < stop do
        mock.now = mock.now + 1
        mock.clock = mock.clock + 1
        local due, keep = {}, {}
        for _, t in ipairs(mock.timers) do
            if t.at <= mock.now then due[#due + 1] = t else keep[#keep + 1] = t end
        end
        mock.timers = keep
        for _, t in ipairs(due) do mock.call("timer", t.fn) end
    end
end

---------------------------------------------------------------------------
-- The game's globals the addon uses
---------------------------------------------------------------------------
UIParent = new("Frame", "UIParent")
Minimap = new("Frame", "Minimap")
Minimap.__w = 140
GameTooltip = new("GameTooltip", "GameTooltip", UIParent)
UISpecialFrames = {}
SlashCmdList = {}
STANDARD_TEXT_FONT = "Fonts\\FRIZQT__.TTF"

function GetTime() return mock.clock end
function GetServerTime() return mock.now end
function time() return mock.now end
C_Timer = { After = function(sec, fn) mock.timers[#mock.timers + 1] = { at = mock.now + sec, fn = fn } end }
C_DateAndTime = { GetSecondsUntilDailyReset = function() return mock.resetIn end }
function GetQuestResetTime() return mock.resetIn end

-- (Update 8) the game's own instance records and hidden quest flags
mock.saved = {}   -- { { reset = seconds, locked = true, raid = false, bosses = { { name, killed }, ... } }, ... }
mock.here = nil   -- the dungeon you stand in: { left = seconds, bosses = { { name, killed }, ... } }
mock.flags = {}   -- quest id -> true
function GetNumSavedInstances() return #mock.saved end
function GetSavedInstanceInfo(i)
    local s = mock.saved[i]
    return "Instance " .. i, i, s.reset, 1, s.locked, false, 0, s.raid, 5, "Normal", #s.bosses, 0
end
function GetSavedInstanceEncounterInfo(i, e) local b = mock.saved[i].bosses[e] return b[1], nil, b[2] end
function RequestRaidInfo() mock.asked = (mock.asked or 0) + 1 end
function IsInInstance() return mock.here ~= nil end
function GetInstanceInfo()
    local h = mock.here
    if not h then return "Eastern Kingdoms", "none", 0, "", 0, 0, false, 0 end
    return h.name, "party", 1, "Normal", 5, 0, false, h.id
end
function GetRealZoneText() return mock.here and mock.here.name or "Stranglethorn Vale" end
function GetSubZoneText() return mock.here and mock.here.room or "" end
function GetInstanceLockTimeRemaining()
    local h = mock.here
    if not h then return 0, false, 0, 0 end
    return h.left, false, #h.bosses, 0
end
function GetInstanceLockTimeRemainingEncounter(e) local b = mock.here.bosses[e] return b[1], nil, b[2] end
C_QuestLog = {
    GetAllCompletedQuestIDs = function() local t = {} for id in pairs(mock.flags) do t[#t + 1] = id end return t end,
    IsQuestFlaggedCompleted = function(id) return mock.flags[id] == true end,
}

wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
strsplit = function(sep, s)
    local out = {}
    for part in (s .. sep):gmatch("(.-)%" .. sep) do out[#out + 1] = part end
    return unpack(out)
end

C_AddOns = { GetAddOnMetadata = function(_, key) return key == "Version" and "1" or nil end }
function UnitName() return "Petco" end
function GetRealmName() return "Forever" end
function UnitClass() return "Rogue", mock.class or "ROGUE", 4 end
function GetCursorPosition() return 0, 0 end
function geterrorhandler() return function(e) mock.errors[#mock.errors + 1] = "handler: " .. tostring(e) end end

C_CurrencyInfo = { GetCurrencyInfo = function(id)
    if id ~= 3469 then return nil end
    return { quantity = mock.reals, iconFileID = 133784, maxQuantity = 165 }
end }
C_Item = { GetItemCount = function(id) return id == 226404 and mock.items or 0 end }

-- the loot window: mock.loot = { { real = true, amount = 1, npc = 10506 }, { npc = 10506 } ... }
function GetNumLootItems() return #mock.loot end
function GetLootSlotLink(i)
    local s = mock.loot[i]
    if not s then return nil end
    if s.real then return "|cffffffff|Hcurrency:3469|h[Tarnished Undermine Real]|h|r" end
    return "|cffffffff|Hitem:12345::::::::60:::::|h[Something]|h|r"
end
function GetLootSlotInfo(i)
    local s = mock.loot[i]
    if not s then return nil end
    return 134400, s.real and "Tarnished Undermine Real" or "Something", s.amount or 1, s.real and 3469 or nil
end
function GetLootSourceInfo(i)
    local s = mock.loot[i]
    if not s or not s.npc then return nil end
    return "Creature-0-4000-289-100-" .. s.npc .. "-0000AAAAAA", s.amount or 1
end

-- Pix: mock.merchant = { { name = "Cutthroat's Signet", cost = 80 }, ... }
function GetMerchantNumItems() return #mock.merchant end
function GetMerchantItemCostInfo(i) return mock.merchant[i] and 1 or 0 end
function GetMerchantItemCostItem(i)
    local it = mock.merchant[i]
    return 133784, it.cost, "|cffffffff|Hcurrency:3469|h[Tarnished Undermine Real]|h|r", "Tarnished Undermine Real"
end
function GetMerchantItemInfo(i) return mock.merchant[i].name end
function GetMerchantItemLink(i) return "|cffa335ee|Hitem:" .. (900000 + i) .. "|h[" .. mock.merchant[i].name .. "]|h|r" end

-- everything the addon reads that doesn't exist is noted (probing for an optional game call is fine: tests list those)
setmetatable(_G, { __index = function(_, k) mock.unknown[k] = true return nil end })
