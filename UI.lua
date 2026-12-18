-- Real+: the window. Small (400 x 290), black and see-through, built to the signed-off mock-up:
--   title bar: Real+, the Reals you hold, close
--   Gear:   search an item, Reals held against its price, the dungeons to run, one line saying when you have it
--   Crates: the dungeons to run and the crates you end the day with
-- It is built the first time it opens and only redraws while it is open.
local ADDON, RP = ...

local UI = {}
RP.UI = UI

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local W, H, PAD = 400, 290, 14

local GOLD  = { 0.886, 0.702, 0.290 }
local GREEN = { 0.561, 0.831, 0.498 }
local TEXT  = { 0.949, 0.933, 0.894 }
local SOFT  = { 0.847, 0.824, 0.769 }
local GRAY  = { 0.788, 0.765, 0.714 }
local BLUE  = { 0.498, 0.698, 1.000 }
local DARK  = { 0.106, 0.114, 0.133 }
local WHITE = { 1, 1, 1 }

local f, gear, crates, search, list
local Refresh
local Guard = RP.Guard

---------------------------------------------------------------------------
-- Small pieces
---------------------------------------------------------------------------
local function Fill(parent, layer, r, g, b, a)
    local t = parent:CreateTexture(nil, layer or "BACKGROUND")
    t:SetColorTexture(r, g, b, a or 1)
    return t
end

local function Border(parent, r, g, b, a)
    local edges = {}
    for i = 1, 4 do edges[i] = Fill(parent, "BORDER", r, g, b, a) end
    edges[1]:SetPoint("TOPLEFT"); edges[1]:SetPoint("TOPRIGHT"); edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT"); edges[2]:SetPoint("BOTTOMRIGHT"); edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT"); edges[3]:SetPoint("BOTTOMLEFT"); edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT"); edges[4]:SetPoint("BOTTOMRIGHT"); edges[4]:SetWidth(1)
    return edges
end

local function Text(parent, size, color, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FONT, size, "")
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH(justify or "LEFT")
    fs:SetShadowColor(0, 0, 0, 0.9)
    fs:SetShadowOffset(1, -1)
    fs:SetWordWrap(false)
    return fs
end

local function Hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

-- a numbered line: "1  Scholomance            +11"
local function Row(parent, height)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(height)
    r.n = Text(r, 13, GRAY)
    r.n:SetPoint("LEFT", 0, 0)
    r.n:SetWidth(14)
    r.name = Text(r, 13, TEXT)
    r.name:SetPoint("LEFT", 22, 0)
    r.reals = Text(r, 13, GREEN, "RIGHT")
    r.reals:SetPoint("RIGHT", 0, 0)
    r.name:SetPoint("RIGHT", r.reals, "LEFT", -8, 0)
    return r
end

---------------------------------------------------------------------------
-- The search list (drops over the plan while you type)
---------------------------------------------------------------------------
local LIST_ROWS = 5

-- put the list away now and show what is picked
local function CloseList()
    list.closing = nil
    list:Hide()
    Refresh()
end

local function Pick(item)
    RP.C.pick = item.name
    search.typing = false
    CloseList()
    search:ClearFocus()
end

local function ShowList(text)
    local found = RP.Search(text)
    list.found = found
    local n = math.min(LIST_ROWS, #found)
    for i = 1, LIST_ROWS do
        local b = list.rows[i]
        local it = found[i]
        if i <= n then
            b.item = it
            b.name:SetText(it.name)
            b.slot:SetText(it.slot)
            b.cost:SetText(it.cost)
            b:Show()
        else
            b.item = nil
            b:Hide()
        end
    end
    local note
    if #found == 0 then note = "No item by that name."
    elseif #found > LIST_ROWS then note = "Keep typing to narrow it down." end
    list.note:SetShown(note ~= nil)
    if note then
        list.note:SetText(note)
        list.note:ClearAllPoints()
        list.note:SetPoint("TOPLEFT", 11, -(6 + n * 29))
    end
    list:SetHeight(6 + n * 29 + (note and 20 or 0))
    list:Show()
end

local function BuildList()
    list = CreateFrame("Frame", nil, gear)
    list:SetPoint("TOPLEFT", search, "BOTTOMLEFT", 0, -3)
    list:SetPoint("TOPRIGHT", search, "BOTTOMRIGHT", 0, -3)
    list:SetFrameLevel(gear:GetFrameLevel() + 20)
    list:EnableMouse(true)
    Fill(list, "BACKGROUND", 0.07, 0.07, 0.07, 1):SetAllPoints()
    Border(list, 1, 1, 1, 0.28)
    list.rows = {}
    for i = 1, LIST_ROWS do
        local b = CreateFrame("Button", nil, list)
        b:SetHeight(28)
        b:SetPoint("TOPLEFT", 3, -(3 + (i - 1) * 29))
        b:SetPoint("TOPRIGHT", -3, -(3 + (i - 1) * 29))
        Fill(b, "BACKGROUND", 0.118, 0.118, 0.118, 1):SetAllPoints()
        Fill(b, "HIGHLIGHT", 1, 1, 1, 0.10):SetAllPoints()
        b.cost = Text(b, 13, GOLD, "RIGHT")
        b.cost:SetPoint("RIGHT", -8, 0)
        b.cost:SetWidth(30)
        b.slot = Text(b, 12, GRAY, "RIGHT")
        b.slot:SetPoint("RIGHT", b.cost, "LEFT", -8, 0)
        b.name = Text(b, 13, BLUE)
        b.name:SetPoint("LEFT", 8, 0)
        b.name:SetPoint("RIGHT", b.slot, "LEFT", -8, 0)
        -- (Update 3) picked as the mouse goes down: the game can take the search box's focus on that same click,
        -- and a pick that waited for the mouse to come up arrived after the list was gone (so nothing happened)
        local pick = Guard(function(self) if self.item then Pick(self.item) end end)
        b:SetScript("OnMouseDown", pick)
        b:SetScript("OnClick", pick)
        list.rows[i] = b
    end
    list.note = Text(list, 12, GRAY)
    list:Hide()
end

---------------------------------------------------------------------------
-- Gear
---------------------------------------------------------------------------
local GEAR_ROWS, GEAR_ROW_H, GEAR_TOP = 5, 21, 64

local function BuildGear()
    gear = CreateFrame("Frame", nil, f)
    gear:SetPoint("TOPLEFT", PAD, -78)
    gear:SetPoint("BOTTOMRIGHT", -PAD, 10)

    search = CreateFrame("EditBox", nil, gear)
    search:SetPoint("TOPLEFT")
    search:SetPoint("TOPRIGHT")
    search:SetHeight(30)
    search:SetAutoFocus(false)
    search:SetFont(FONT, 13, "")
    search:SetTextColor(1, 1, 1)
    search:SetTextInsets(10, 54, 0, 0)
    search:SetMaxLetters(40)
    Fill(search, "BACKGROUND", 1, 1, 1, 0.08):SetAllPoints()
    Border(search, 1, 1, 1, 0.28)
    search.cost = Text(search, 13, GOLD, "RIGHT")
    search.cost:SetPoint("RIGHT", -10, 0)
    search.hint = Text(search, 13, GRAY)
    search.hint:SetPoint("LEFT", 10, 0)
    search.hint:SetText("Search item or slot")

    search:SetScript("OnEditFocusGained", Guard(function(self)
        self.typing = true
        list.closing = nil
        self:SetText("")
        self.cost:Hide()
        self.hint:Show()
        ShowList("")
    end))
    search:SetScript("OnTextChanged", Guard(function(self)
        if not self.typing then return end
        local t = self:GetText() or ""
        self.hint:SetShown(t == "")
        ShowList(t)
    end))
    search:SetScript("OnEscapePressed", Guard(function(self)
        self.typing = false
        CloseList()
        self:ClearFocus()
    end))
    search:SetScript("OnEnterPressed", Guard(function(self)
        local first = list.found and list.found[1]
        if first and self.typing then Pick(first) else
            self.typing = false
            CloseList()
            self:ClearFocus()
        end
    end))
    -- Focus gone without a pick (a click somewhere else): the list stays up a moment longer, so that if the click
    -- was on one of its rows, the row still gets it. Then it goes away and the box shows what is picked.
    search:SetScript("OnEditFocusLost", Guard(function(self)
        if not self.typing then return end
        self.typing = false
        local mark = {}
        list.closing = mark
        C_Timer.After(0.3, function()
            if list.closing == mark and not search.typing then CloseList() end
        end)
    end))

    gear.have = Text(gear, 13, WHITE)
    gear.have:SetPoint("TOPLEFT", 0, -41)
    gear.togo = Text(gear, 13, GOLD, "RIGHT")
    gear.togo:SetPoint("TOPRIGHT", 0, -41)
    gear.bar = CreateFrame("StatusBar", nil, gear)
    gear.bar:SetHeight(8)
    gear.bar:SetPoint("LEFT", gear.have, "RIGHT", 10, 0)
    gear.bar:SetPoint("RIGHT", gear.togo, "LEFT", -10, 0)
    gear.bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    gear.bar:SetStatusBarColor(GOLD[1], GOLD[2], GOLD[3])
    Fill(gear.bar, "BACKGROUND", 1, 1, 1, 0.16):SetAllPoints()

    gear.rows = {}
    for i = 1, GEAR_ROWS do
        local r = Row(gear, GEAR_ROW_H)
        r:SetPoint("TOPLEFT", 0, -(GEAR_TOP + (i - 1) * GEAR_ROW_H))
        r:SetPoint("TOPRIGHT", 0, -(GEAR_TOP + (i - 1) * GEAR_ROW_H))
        gear.rows[i] = r
    end
    gear.verdict = Text(gear, 13, GOLD)

    BuildList()
end

local function Verdict(plan, item)
    local what = item.slot ~= "" and item.slot or "It"
    local runs = plan.runs == 1 and "1 run" or (plan.runs .. " runs")
    if plan.from == "now" then return "You can buy it now." end
    if plan.runs == 0 then return "" end
    if plan.from == "today" then
        if plan.days == 1 then return "Done today in " .. runs .. "." end
        if plan.days == 2 then return "Run these today and tomorrow. " .. what .. " on day 2." end
        return "Run these " .. plan.days .. " days in a row. " .. what .. " on day " .. plan.days .. "."
    end
    if plan.days == 1 then return "Nothing left today. Done tomorrow in " .. runs .. "." end
    return "Nothing left today. " .. what .. " after " .. plan.days .. " days of these runs."
end

local function RefreshGear()
    local item = RP.FindItem(RP.C.pick)
    if not search.typing then
        search:SetText(item and item.name or "")
        search.cost:SetShown(item ~= nil)
        search.cost:SetText(item and item.cost or "")
        search.hint:SetShown(item == nil)
    end
    local shown = 0
    if item then
        local plan = RP.GearPlan(item.cost)
        gear.have:SetText(plan.have .. " / " .. item.cost)
        gear.togo:SetText(plan.need > 0 and (plan.need .. " to go") or "enough")
        gear.bar:SetMinMaxValues(0, item.cost)
        gear.bar:SetValue(math.min(plan.have, item.cost))
        for i, row in ipairs(plan.rows) do
            local r = gear.rows[i]
            r.n:SetText(i)
            r.name:SetText(row.name)
            r.reals:SetText("+" .. row.reals)
            local c = row.later and GRAY or GREEN
            r.reals:SetTextColor(c[1], c[2], c[3])
            shown = i
        end
        gear.verdict:SetText(Verdict(plan, item))
    else
        gear.verdict:SetText("Search for what you want from Pix.")
    end
    gear.have:SetShown(item ~= nil)
    gear.togo:SetShown(item ~= nil)
    gear.bar:SetShown(item ~= nil)
    for i = 1, GEAR_ROWS do gear.rows[i]:SetShown(i <= shown) end
    gear.verdict:ClearAllPoints()
    if item then
        gear.verdict:SetPoint("TOPLEFT", 0, -(GEAR_TOP + shown * GEAR_ROW_H + (shown > 0 and 6 or 0)))
    else
        gear.verdict:SetPoint("TOPLEFT", 0, -41)
    end
end

---------------------------------------------------------------------------
-- Crates
---------------------------------------------------------------------------
local CRATE_ROWS, CRATE_ROW_H = 7, 22

local function BuildCrates()
    crates = CreateFrame("Frame", nil, f)
    crates:SetPoint("TOPLEFT", PAD, -78)
    crates:SetPoint("BOTTOMRIGHT", -PAD, 10)
    crates.rows = {}
    for i = 1, CRATE_ROWS do
        local r = Row(crates, CRATE_ROW_H)
        r:SetPoint("TOPLEFT", 0, -((i - 1) * CRATE_ROW_H))
        r:SetPoint("TOPRIGHT", 0, -((i - 1) * CRATE_ROW_H))
        crates.rows[i] = r
    end
    crates.line = Fill(crates, "ARTWORK", 1, 1, 1, 0.22)
    crates.line:SetHeight(1)
    crates.total = Text(crates, 15, GOLD)
    crates.gain = Text(crates, 13, GREEN, "RIGHT")
end

local function RefreshCrates()
    local plan = RP.CratePlan()
    local n = math.min(CRATE_ROWS, #plan.rows)
    for i = 1, CRATE_ROWS do
        local r, row = crates.rows[i], plan.rows[i]
        if row then
            r.n:SetText(i)
            r.name:SetText(row.name)
            r.reals:SetText("+" .. row.reals)
        end
        r:SetShown(row ~= nil)
    end
    local y = n * CRATE_ROW_H + (n > 0 and 6 or 0)
    crates.line:ClearAllPoints()
    crates.line:SetPoint("TOPLEFT", 0, -y)
    crates.line:SetPoint("TOPRIGHT", 0, -y)
    crates.line:SetShown(n > 0)
    crates.total:ClearAllPoints()
    crates.total:SetPoint("TOPLEFT", 0, -(y + 8))
    crates.total:SetText(plan.crates .. (plan.crates == 1 and " crate today" or " crates today"))
    crates.gain:ClearAllPoints()
    crates.gain:SetPoint("TOPRIGHT", 0, -(y + 9))
    crates.gain:SetText("+" .. plan.gain)
end

---------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------
local function Tab(label, x, key)
    local b = CreateFrame("Button", nil, f)
    b:SetSize(72, 28)
    b:SetPoint("TOPLEFT", x, -44)
    b.bg = Fill(b, "BACKGROUND", 1, 1, 1, 0.06)
    b.bg:SetAllPoints()
    b.edges = Border(b, 1, 1, 1, 0.22)
    b.label = Text(b, 13, TEXT, "CENTER")
    b.label:SetPoint("CENTER")
    b.label:SetText(label)
    b:SetScript("OnClick", Guard(function()
        RP.C.tab = key
        if search then
            search.typing = false
            CloseList()
            search:ClearFocus()
        else
            Refresh()
        end
    end))
    function b.Set(on)
        if on then
            b.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
            b.label:SetTextColor(DARK[1], DARK[2], DARK[3])
            b.label:SetShadowColor(0, 0, 0, 0)
        else
            b.bg:SetColorTexture(1, 1, 1, 0.06)
            b.label:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
            b.label:SetShadowColor(0, 0, 0, 0.9)
        end
        for _, e in ipairs(b.edges) do e:SetShown(not on) end
    end
    return b
end

local function Place()
    f:ClearAllPoints()
    local p = RP.C.pos
    if type(p) == "table" and p[1] and p[2] and tonumber(p[3]) and tonumber(p[4]) then
        f:SetPoint(p[1], UIParent, p[2], p[3], p[4])
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    end
end

local function Build()
    f = CreateFrame("Frame", "RealPlusFrame", UIParent)
    f:SetSize(W, H)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        RP.C.pos = { point, rel, x, y }
    end)
    f:SetScript("OnMouseDown", Guard(function()
        if search and search.typing then
            search.typing = false
            CloseList()
            search:ClearFocus()
        end
    end))
    f:Hide()
    Fill(f, "BACKGROUND", 0, 0, 0, 0.60):SetAllPoints()
    Border(f, 1, 1, 1, 0.16)
    table.insert(UISpecialFrames, "RealPlusFrame") -- Escape closes it

    -- title bar
    local title = Text(f, 20, GOLD)
    title:SetPoint("TOPLEFT", PAD, -13)
    title:SetText("Real")
    local plus = Text(f, 15, GREEN)
    plus:SetPoint("BOTTOMLEFT", title, "TOPRIGHT", 1, -11)
    plus:SetText("+")

    local close = CreateFrame("Button", nil, f)
    close:SetSize(30, 30)
    close:SetPoint("TOPRIGHT", -4, -8)
    if close.CreateLine then
        for i = 1, 2 do
            local l = close:CreateLine(nil, "ARTWORK")
            l:SetColorTexture(SOFT[1], SOFT[2], SOFT[3], 1)
            l:SetThickness(2)
            l:SetStartPoint("CENTER", close, -5, i == 1 and 5 or -5)
            l:SetEndPoint("CENTER", close, 5, i == 1 and -5 or 5)
        end
    else
        local x = Text(close, 16, SOFT, "CENTER")
        x:SetPoint("CENTER")
        x:SetText("x")
    end
    Fill(close, "HIGHLIGHT", 1, 1, 1, 0.10):SetAllPoints()
    close:SetScript("OnClick", Guard(function() f:Hide() end))

    local label = Text(f, 12, SOFT, "RIGHT")
    label:SetPoint("RIGHT", close, "LEFT", -2, 0)
    label:SetText("Reals")
    f.count = Text(f, 16, WHITE, "RIGHT")
    f.count:SetPoint("RIGHT", label, "LEFT", -5, 0)
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(16, 16)
    f.icon:SetPoint("RIGHT", f.count, "LEFT", -5, 0)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    -- tabs, and what is left today beside them (Gear only)
    f.tabGear = Tab("Gear", PAD, "gear")
    f.tabCrates = Tab("Crates", PAD + 72 + 6, "crates")
    f.tally = Text(f, 12, SOFT, "RIGHT")
    f.tally:SetPoint("RIGHT", f, "TOPRIGHT", -PAD, -58)

    BuildGear()
    BuildCrates()

    f:SetScript("OnShow", Guard(function() RP.CheckReset(); Refresh() end))
    f:SetScript("OnHide", Guard(function()
        if search then
            search.typing = false
            list.closing = nil
            list:Hide()
            search:ClearFocus()
        end
    end))
end

Refresh = function()
    if not (f and f:IsShown() and RP.C) then return end
    f.count:SetText(RP.Reals())
    f.icon:SetTexture(RP.RealIcon())
    local onGear = RP.C.tab ~= "crates"
    f.tabGear.Set(onGear)
    f.tabCrates.Set(not onGear)
    gear:SetShown(onGear)
    crates:SetShown(not onGear)
    f.tally:SetShown(onGear)
    if onGear then
        local left, total = RP.Tally()
        f.tally:SetText(Hex(GREEN) .. left .. "|r of " .. total .. " left today")
        RefreshGear()
    else
        RefreshCrates()
    end
end

function UI.Toggle()
    if not RP.C then return end
    if not f then
        Build()
        Place()
    end
    if f:IsShown() then f:Hide() else f:Show() end
end

RP.On("RP_CHANGED", function() if f and f:IsShown() then Refresh() end end)
