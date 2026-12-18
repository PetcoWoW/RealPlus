-- Real+: the window. Small (400 x 290), black and see-through, built to the signed-off mock-up:
--   title bar: Real+, the Reals you hold, close
--   Gear:   search an item, Reals held against its price, the dungeons to run today (most Reals first) and their total
--   Crates: the dungeons to run and the crates you end the day with
--   Today:  (Update 4) every dungeon and what it still pays today; click one you already ran to mark it done
-- (Update 5) The window is as tall as what it shows (290 at most, as in the mock-up): no dead space under a short
-- list, and a list longer than fits scrolls with the mouse wheel.
-- It is built the first time it opens and only redraws while it is open.
local ADDON, RP = ...

local UI = {}
RP.UI = UI

local FONT = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
local W, H, PAD = 400, 290, 14
local TOP, BOTTOM = 78, 12 -- above the tab's content (title bar and tabs), and under it

local GOLD  = { 0.886, 0.702, 0.290 }
local GREEN = { 0.561, 0.831, 0.498 }
local TEXT  = { 0.949, 0.933, 0.894 }
local SOFT  = { 0.847, 0.824, 0.769 }
local GRAY  = { 0.788, 0.765, 0.714 }
local DIM   = { 0.600, 0.580, 0.540 }
local BLUE  = { 0.498, 0.698, 1.000 }
local ORANGE = { 0.949, 0.573, 0.243 }
local DARK  = { 0.106, 0.114, 0.133 }
local WHITE = { 1, 1, 1 }

local f, gear, crates, today, search, list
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

local function Color(fs, c)
    fs:SetTextColor(c[1], c[2], c[3])
end

local function Hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end

-- Hovering a dungeon: its bosses, what each pays, which are done today. A slow boss (Data.lua) is orange, with why.
local function ShowTip(owner)
    local d = owner.d
    if not d then return end
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:AddLine(d.name, GOLD[1], GOLD[2], GOLD[3])
    for _, boss in ipairs(d.bosses) do
        if RP.Paid(boss) then
            GameTooltip:AddDoubleLine(boss.name, "done", 0.6, 0.6, 0.6, 0.6, 0.6, 0.6)
        elseif boss.slow then
            GameTooltip:AddDoubleLine(boss.name, "+" .. boss.reals, ORANGE[1], ORANGE[2], ORANGE[3], ORANGE[1], ORANGE[2], ORANGE[3])
            GameTooltip:AddLine("   " .. boss.slow, DIM[1], DIM[2], DIM[3])
        else
            GameTooltip:AddDoubleLine(boss.name, "+" .. boss.reals, 1, 1, 1, GREEN[1], GREEN[2], GREEN[3])
        end
    end
    GameTooltip:Show()
end

local function HideTip()
    GameTooltip:Hide()
end

-- a numbered line: "1  Scholomance            +11". Hover it for the bosses; drag it and the window moves.
local function Row(parent, height)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(height)
    r.n = Text(r, 13, GRAY)
    r.n:SetPoint("LEFT", 0, 0)
    r.n:SetWidth(16)
    r.name = Text(r, 13, TEXT)
    r.name:SetPoint("LEFT", 22, 0)
    r.reals = Text(r, 13, GREEN, "RIGHT")
    r.reals:SetPoint("RIGHT", 0, 0)
    r.name:SetPoint("RIGHT", r.reals, "LEFT", -6, 0)
    r:EnableMouse(true)
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", function() f:StartMoving() end)
    r:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
    r:SetScript("OnEnter", Guard(ShowTip))
    r:SetScript("OnLeave", HideTip)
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
-- Five runs fit; a longer list scrolls with the mouse wheel (a thin bar at the right shows where you are).
local GEAR_ROWS, GEAR_ROW_H, GEAR_TOP = 5, 20, 64

local function BuildGear()
    gear = CreateFrame("Frame", nil, f)
    gear:SetPoint("TOPLEFT", PAD, -TOP)
    gear:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)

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
    gear.thumb = Fill(gear, "ARTWORK", 1, 1, 1, 0.35)
    gear.thumb:SetWidth(2)
    gear.line = Fill(gear, "ARTWORK", 1, 1, 1, 0.22)
    gear.line:SetHeight(1)
    -- the answer and the sum, as on the Crates tab: "Ring today in 4 runs          +42"
    gear.verdict = Text(gear, 15, GOLD)
    gear.gain = Text(gear, 13, GREEN, "RIGHT")
    gear.empty = Text(gear, 13, GOLD)
    gear.empty:SetPoint("TOPLEFT", 0, -41)
    gear.empty:SetText("Search for what you want from Pix.")

    gear.offset, gear.count = 0, 0
    gear:EnableMouseWheel(true)
    gear:SetScript("OnMouseWheel", Guard(function(self, delta)
        local last = math.max(0, self.count - GEAR_ROWS)
        local to = math.min(last, math.max(0, self.offset - delta))
        if to ~= self.offset then
            self.offset = to
            Refresh()
        end
    end))

    BuildList()
end

local function Runs(n)
    return n == 1 and "1 run" or (n .. " runs")
end

-- One plain line about today (Update 5: no second option, no other days)
local function Verdict(plan, item)
    if plan.need == 0 then return "You can buy it now." end
    if #plan.rows == 0 then return "Nothing left today." end
    if plan.short > 0 then return plan.short .. " short after today" end
    return (item.slot ~= "" and item.slot or "Yours") .. " today in " .. Runs(#plan.rows)
end

-- returns how tall the tab's content is
local function RefreshGear()
    local item = RP.FindItem(RP.C.pick)
    if not search.typing then
        search:SetText(item and item.name or "")
        search.cost:SetShown(item ~= nil)
        search.cost:SetText(item and item.cost or "")
        search.hint:SetShown(item == nil)
    end
    local shown, count, bottom = 0, 0, 41 + 14
    if item then
        local plan = RP.GearPlan(item.cost)
        gear.have:SetText(plan.have .. " / " .. item.cost)
        gear.togo:SetText(plan.need > 0 and (plan.need .. " to go") or "enough")
        gear.bar:SetMinMaxValues(0, item.cost)
        gear.bar:SetValue(math.min(plan.have, item.cost))
        count = #plan.rows
        if gear.item ~= item.name then gear.item, gear.offset = item.name, 0 end
        gear.count = count
        gear.offset = math.min(gear.offset, math.max(0, count - GEAR_ROWS))
        shown = math.min(GEAR_ROWS, count)
        for i = 1, shown do
            local row, r = plan.rows[gear.offset + i], gear.rows[i]
            r.d = row.d
            r.n:SetText(gear.offset + i)
            r.name:SetText(row.name)
            r.reals:SetText("+" .. row.reals)
        end
        -- where the answer goes: under the runs, or straight under the progress line when there are none
        local y = count > 0 and (GEAR_TOP + shown * GEAR_ROW_H + 6) or (41 + 14)
        gear.line:ClearAllPoints()
        gear.line:SetPoint("TOPLEFT", 0, -y)
        gear.line:SetPoint("TOPRIGHT", 0, -y)
        gear.verdict:ClearAllPoints()
        gear.verdict:SetPoint("TOPLEFT", 0, -(y + 8))
        gear.verdict:SetText(Verdict(plan, item))
        gear.gain:ClearAllPoints()
        gear.gain:SetPoint("TOPRIGHT", 0, -(y + 9))
        gear.gain:SetText("+" .. plan.gain)
        bottom = y + 8 + 16
    end
    -- the scroll bar: only when there is more than fits
    if count > GEAR_ROWS then
        local track = GEAR_ROWS * GEAR_ROW_H
        local len = math.max(12, track * GEAR_ROWS / count)
        local at = (track - len) * gear.offset / (count - GEAR_ROWS)
        gear.thumb:ClearAllPoints()
        gear.thumb:SetPoint("TOPRIGHT", 7, -(GEAR_TOP + at))
        gear.thumb:SetHeight(len)
    end
    gear.thumb:SetShown(count > GEAR_ROWS)
    gear.have:SetShown(item ~= nil)
    gear.togo:SetShown(item ~= nil)
    gear.bar:SetShown(item ~= nil)
    gear.line:SetShown(count > 0)
    gear.verdict:SetShown(item ~= nil)
    gear.gain:SetShown(count > 0)
    gear.empty:SetShown(item == nil)
    for i = 1, GEAR_ROWS do gear.rows[i]:SetShown(i <= shown) end
    return bottom
end

---------------------------------------------------------------------------
-- Crates
---------------------------------------------------------------------------
local CRATE_ROWS, CRATE_ROW_H = 7, 22

local function BuildCrates()
    crates = CreateFrame("Frame", nil, f)
    crates:SetPoint("TOPLEFT", PAD, -TOP)
    crates:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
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

-- returns how tall the tab's content is
local function RefreshCrates()
    local plan = RP.CratePlan()
    local n = math.min(CRATE_ROWS, #plan.rows)
    for i = 1, CRATE_ROWS do
        local r, row = crates.rows[i], plan.rows[i]
        if row then
            r.d = row.d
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
    return y + 8 + 16
end

---------------------------------------------------------------------------
-- Today: every dungeon, what it still pays, and a click to say "I already ran this one"
---------------------------------------------------------------------------
local TODAY_H, COL_W, COL_GAP = 23, 180, 12

local function BuildToday()
    today = CreateFrame("Frame", nil, f)
    today:SetPoint("TOPLEFT", PAD, -TOP)
    today:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    today.cells = {}
    local perCol = math.ceil(#RP.DUNGEONS / 2)
    for i, d in ipairs(RP.DUNGEONS) do
        local col = i > perCol and 1 or 0
        local line = i - 1 - col * perCol
        local b = CreateFrame("Button", nil, today)
        b:SetSize(COL_W, TODAY_H - 1)
        b:SetPoint("TOPLEFT", col * (COL_W + COL_GAP), -(line * TODAY_H))
        b.d = d
        Fill(b, "HIGHLIGHT", 1, 1, 1, 0.10):SetAllPoints()
        b.box = CreateFrame("Frame", nil, b)
        b.box:SetSize(12, 12)
        b.box:SetPoint("LEFT", 2, 0)
        Border(b.box, 1, 1, 1, 0.45)
        b.tick = Fill(b.box, "ARTWORK", GREEN[1], GREEN[2], GREEN[3], 1)
        b.tick:SetPoint("TOPLEFT", 3, -3)
        b.tick:SetPoint("BOTTOMRIGHT", -3, 3)
        b.reals = Text(b, 12, GREEN, "RIGHT")
        b.reals:SetPoint("RIGHT", -2, 0)
        b.name = Text(b, 12, TEXT)
        b.name:SetPoint("LEFT", 20, 0)
        b.name:SetPoint("RIGHT", b.reals, "LEFT", -4, 0)
        b:SetScript("OnClick", Guard(function(self)
            RP.ToggleDone(self.d)
            if GameTooltip:IsOwned(self) then ShowTip(self) end
        end))
        b:SetScript("OnEnter", Guard(ShowTip))
        b:SetScript("OnLeave", HideTip)
        today.cells[i] = b
    end
    today.hint = Text(today, 12, GRAY)
    today.hint:SetPoint("TOPLEFT", 0, -(perCol * TODAY_H + 8))
    today.hint:SetText("Click a dungeon you already ran today.")
end

local function RefreshToday()
    for _, b in ipairs(today.cells) do
        local left = RP.Left(b.d)
        local done = left == 0
        b.tick:SetShown(done)
        b.reals:SetText(done and "done" or ("+" .. left))
        Color(b.reals, done and DIM or GREEN)
        Color(b.name, done and DIM or TEXT)
        b.name:SetText(b.d.name)
    end
    return math.ceil(#today.cells / 2) * TODAY_H + 8 + 13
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

-- Kept by its top left corner (Update 5), so a taller or shorter list moves the bottom edge, never the title bar
local function Place()
    f:ClearAllPoints()
    local p = RP.C.pos
    if type(p) == "table" and tonumber(p.x) and tonumber(p.y) then
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    else
        f:SetPoint("TOPLEFT", UIParent, "CENTER", -W / 2, 200)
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
        local x, y = self:GetLeft(), self:GetTop()
        if x and y then
            RP.C.pos = { x = x, y = y }
            Place()
        end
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

    -- tabs, and what is left today beside them (Gear and Today)
    f.tabGear = Tab("Gear", PAD, "gear")
    f.tabCrates = Tab("Crates", PAD + 72 + 6, "crates")
    f.tabToday = Tab("Today", PAD + 2 * (72 + 6), "today")
    f.tally = Text(f, 12, SOFT, "RIGHT")
    f.tally:SetPoint("RIGHT", f, "TOPRIGHT", -PAD, -58)

    BuildGear()
    BuildCrates()
    BuildToday()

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
    local tab = RP.C.tab
    f.tabGear.Set(tab == "gear")
    f.tabCrates.Set(tab == "crates")
    f.tabToday.Set(tab == "today")
    gear:SetShown(tab == "gear")
    crates:SetShown(tab == "crates")
    today:SetShown(tab == "today")
    f.tally:SetShown(tab ~= "crates")
    if tab ~= "crates" then
        local left, total = RP.Tally()
        f.tally:SetText(Hex(GREEN) .. left .. "|r of " .. total .. " left today")
    end
    local tall
    if tab == "gear" then tall = RefreshGear() elseif tab == "crates" then tall = RefreshCrates() else tall = RefreshToday() end
    f:SetHeight(math.min(H, TOP + tall + BOTTOM))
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
