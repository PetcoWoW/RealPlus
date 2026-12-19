-- Real+: the window. Small (400 x 290), black and see-through, built to the signed-off mock-up:
--   title bar: Real+, the Reals you hold, close
--   Gear:   search an item, Reals held against its price, the dungeons to run today (most Reals first) and their total
--   Crates: the dungeons to run and the crates you end the day with
--   (Update 10) Nothing vanishes from a list: under the runs that count come the dungeons not needed (grey), the
--   ones done today and the ones you skipped (dim, saying so). The dungeon you stand in is on top, in gold.
--   Click a dungeon and its bosses open in a panel beside the window: tick what you already did, skip the dungeon
--   or bring it back. (Update 8 showed the bosses inside the window; Update 7 skipped on the first click.)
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

local f, gear, crates, side, search, list
local view -- the dungeon whose bosses are open in the side panel (nil: the panel is closed)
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

-- Hovering a dungeon's row: its bosses, what each pays, which are done today. A slow boss (Data.lua) is orange,
-- with why. The last line says what a click does.
local function ShowTip(owner)
    local d = owner.d
    if not d or view then return end -- (with the panel open the bosses are already on screen)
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
    GameTooltip:AddLine("Click to open", DIM[1], DIM[2], DIM[3])
    GameTooltip:Show()
end

local function HideTip()
    GameTooltip:Hide()
end

-- a line of the list: "[ ]  Scholomance            +11". Hover it for the bosses; click it and they open in the
-- panel beside the window (Update 10; click it again and the panel closes); drag it and the window moves.
-- (Update 14) The box on the left takes the place of the run numbers, which said nothing the order didn't: tick it
-- and the whole dungeon is skipped for today, untick it and it is back. A tick means "off today's list", the same
-- as a tick on a boss in the panel.
local function Row(parent, height)
    local r = CreateFrame("Frame", nil, parent)
    r:SetHeight(height)
    r.sel = Fill(r, "BACKGROUND", 1, 1, 1, 0.12) -- its panel is open
    r.sel:SetAllPoints()
    r.sel:Hide()
    r.box = CreateFrame("Button", nil, r)
    r.box:SetSize(18, height)
    r.box:SetPoint("LEFT", -3, 0)
    Fill(r.box, "HIGHLIGHT", 1, 1, 1, 0.14):SetAllPoints()
    r.box.frame = CreateFrame("Frame", nil, r.box)
    r.box.frame:SetSize(12, 12)
    r.box.frame:SetPoint("CENTER")
    Border(r.box.frame, 1, 1, 1, 0.45)
    r.box.tick = Fill(r.box.frame, "ARTWORK", 1, 1, 1, 1)
    r.box.tick:SetPoint("TOPLEFT", 3, -3)
    r.box.tick:SetPoint("BOTTOMRIGHT", -3, 3)
    r.box:SetScript("OnClick", Guard(function()
        local d = r.d
        if not d then return end
        HideTip()
        if RP.C.marked[d.key] then
            RP.Unskip(d)
        elseif RP.Left(d) > 0 then
            RP.Skip(d)
        else
            -- nothing left there: the ticks are its bosses', so show them
            view = d
            Refresh()
        end
    end))
    r.box:SetScript("OnEnter", Guard(function(self)
        local d = r.d
        if not d then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if RP.C.marked[d.key] then
            GameTooltip:AddLine("Skipped today. Click to bring it back.", 1, 1, 1)
        elseif RP.Left(d) > 0 then
            GameTooltip:AddLine("Skip this dungeon today", 1, 1, 1)
        else
            GameTooltip:AddLine("Done today", 1, 1, 1)
        end
        GameTooltip:Show()
    end))
    r.box:SetScript("OnLeave", HideTip)
    r.name = Text(r, 13, TEXT)
    r.name:SetPoint("LEFT", 22, 0)
    r.reals = Text(r, 13, GREEN, "RIGHT")
    r.reals:SetPoint("RIGHT", 0, 0)
    r.name:SetPoint("RIGHT", r.reals, "LEFT", -6, 0)
    Fill(r, "HIGHLIGHT", 1, 1, 1, 0.08):SetAllPoints()
    r:EnableMouse(true)
    r:RegisterForDrag("LeftButton")
    -- a press that turns into a drag moves the window and opens nothing
    r:SetScript("OnMouseDown", function(self) self.moved = false end)
    r:SetScript("OnDragStart", function(self) self.moved = true; f:StartMoving() end)
    r:SetScript("OnDragStop", function() f:GetScript("OnDragStop")(f) end)
    r:SetScript("OnMouseUp", Guard(function(self, button)
        if button ~= "LeftButton" or self.moved or not self.d or not self:IsShown() then return end
        view = view ~= self.d and self.d or nil
        HideTip()
        Refresh()
    end))
    r:SetScript("OnEnter", Guard(ShowTip))
    r:SetScript("OnLeave", HideTip)
    return r
end

-- One row of RP.Rows (Plan.lua) onto a line. Nothing ever just vanishes from the list (Update 10):
--   plan     white, green Reals, empty box: the runs the answer counts, the one paying most first
--   more     grey, empty box: still pays today, not needed for this item
--   done     dim, "done", green tick: nothing left there today
--   skipped  dim, "skipped", white tick: you took it out for today
-- The dungeon you are standing in is gold and says "(here)".
local function Paint(r, row)
    local kind = row.kind
    r.d, r.kind = row.d, kind
    r.box.tick:SetShown(kind == "done" or kind == "skipped")
    if kind == "done" then
        r.box.tick:SetColorTexture(GREEN[1], GREEN[2], GREEN[3], 0.7)
    else
        r.box.tick:SetColorTexture(1, 1, 1, 0.7)
    end
    r.name:SetText(row.name .. (row.here and "  (here)" or ""))
    r.reals:SetText((kind == "plan" or kind == "more") and ("+" .. row.reals) or kind)
    Color(r.name, row.here and GOLD or (kind == "plan" and TEXT or (kind == "more" and GRAY or DIM)))
    Color(r.reals, kind == "plan" and GREEN or (kind == "more" and GRAY or DIM))
    r.sel:SetShown(view == row.d)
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
    local shown, count, runs, bottom = 0, 0, 0, 41 + 14
    if item then
        local rows, plan = RP.Rows("gear", item.cost)
        gear.have:SetText(plan.have .. " / " .. item.cost)
        gear.togo:SetText(plan.need > 0 and (plan.need .. " to go") or "enough")
        gear.bar:SetMinMaxValues(0, item.cost)
        gear.bar:SetValue(math.min(plan.have, item.cost))
        count, runs = #rows, #plan.rows
        if gear.item ~= item.name then gear.item, gear.offset = item.name, 0 end
        gear.count = count
        gear.offset = math.min(gear.offset, math.max(0, count - GEAR_ROWS))
        shown = math.min(GEAR_ROWS, count)
        for i = 1, shown do Paint(gear.rows[i], rows[gear.offset + i]) end
        -- where the answer goes: under the list, or straight under the progress line when there is none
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
    gear.gain:SetShown(runs > 0)
    gear.empty:SetShown(item == nil)
    for i = 1, GEAR_ROWS do gear.rows[i]:SetShown(i <= shown) end
    return bottom
end

---------------------------------------------------------------------------
-- Crates
---------------------------------------------------------------------------
local CRATE_ROWS, CRATE_ROW_H = 8, 21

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
    local rows, plan = RP.Rows("crates")
    local n = math.min(CRATE_ROWS, #rows)
    for i = 1, CRATE_ROWS do
        local r, row = crates.rows[i], rows[i]
        if row then Paint(r, row) end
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
-- The panel beside the window (Update 10): one dungeon's bosses. Tick the ones you already did today. The window
-- itself stays as it is, so the plan can be watched while ticking. (Skipping the whole dungeon is the box on its
-- line in the list, since Update 14.)
---------------------------------------------------------------------------
local SIDE_W, SIDE_PAD, CELL_H, CELL_TOP = 214, 12, 19, 56

local function BuildSide()
    side = CreateFrame("Frame", nil, f)
    side:EnableMouse(true)
    Fill(side, "BACKGROUND", 0, 0, 0, 0.60):SetAllPoints()
    Border(side, 1, 1, 1, 0.16)
    side.title = Text(side, 14, GOLD)
    side.title:SetPoint("TOPLEFT", SIDE_PAD, -11)
    side.sub = Text(side, 12, GREEN)
    side.sub:SetPoint("TOPLEFT", SIDE_PAD, -31)
    local line = Fill(side, "ARTWORK", 1, 1, 1, 0.22)
    line:SetHeight(1)
    line:SetPoint("TOPLEFT", SIDE_PAD, -50)
    line:SetPoint("TOPRIGHT", -SIDE_PAD, -50)
    side.close = CreateFrame("Button", nil, side)
    side.close:SetSize(22, 22)
    side.close:SetPoint("TOPRIGHT", -4, -5)
    side.close.label = Text(side.close, 14, SOFT, "CENTER")
    side.close.label:SetPoint("CENTER")
    side.close.label:SetText("x")
    Fill(side.close, "HIGHLIGHT", 1, 1, 1, 0.10):SetAllPoints()
    side.close:SetScript("OnClick", Guard(function()
        view = nil
        Refresh()
    end))

    local most = 0
    for _, d in ipairs(RP.DUNGEONS) do most = math.max(most, #d.bosses) end
    side.cells = {}
    for i = 1, most do
        local b = CreateFrame("Button", nil, side)
        b:SetSize(SIDE_W - 2 * SIDE_PAD, CELL_H - 1)
        b:SetPoint("TOPLEFT", SIDE_PAD, -(CELL_TOP + (i - 1) * CELL_H))
        Fill(b, "HIGHLIGHT", 1, 1, 1, 0.10):SetAllPoints()
        b.box = CreateFrame("Frame", nil, b)
        b.box:SetSize(12, 12)
        b.box:SetPoint("LEFT", 0, 0)
        Border(b.box, 1, 1, 1, 0.45)
        b.tick = Fill(b.box, "ARTWORK", GREEN[1], GREEN[2], GREEN[3], 1)
        b.tick:SetPoint("TOPLEFT", 3, -3)
        b.tick:SetPoint("BOTTOMRIGHT", -3, 3)
        b.reals = Text(b, 12, GREEN, "RIGHT")
        b.reals:SetPoint("RIGHT", 0, 0)
        b.name = Text(b, 12, TEXT)
        b.name:SetPoint("LEFT", 17, 0)
        b.name:SetPoint("RIGHT", b.reals, "LEFT", -3, 0)
        b:SetScript("OnClick", Guard(function(self)
            if self.boss and not RP.C.marked[self.boss.dungeon.key] then RP.Tick(self.boss) end
        end))
        -- a slow boss says why when you point at it
        b:SetScript("OnEnter", Guard(function(self)
            if not (self.boss and self.boss.slow) then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(self.boss.name, ORANGE[1], ORANGE[2], ORANGE[3])
            GameTooltip:AddLine(self.boss.slow, 1, 1, 1)
            GameTooltip:Show()
        end))
        b:SetScript("OnLeave", HideTip)
        side.cells[i] = b
    end

    side.hint = Text(side, 11, DIM)
    side.hint:SetText("Tick what you already did")
end

local function RefreshSide()
    local d = view
    local skipped = RP.C.marked[d.key] == true
    local left = RP.Left(d)
    side.title:SetText(d.name)
    if skipped then
        side.sub:SetText("skipped today")
    elseif left > 0 then
        side.sub:SetText("+" .. left .. " left today")
    else
        side.sub:SetText("done today")
    end
    Color(side.sub, (not skipped and left > 0) and GREEN or DIM)
    for i, b in ipairs(side.cells) do
        local boss = d.bosses[i]
        b.boss = boss
        if boss then
            local done = RP.Paid(boss, true)
            b.tick:SetShown(done)
            b.name:SetText(boss.name)
            b.reals:SetText(done and "done" or ("+" .. boss.reals))
            Color(b.name, (done or skipped) and DIM or (boss.slow and ORANGE or TEXT))
            Color(b.reals, (done or skipped) and DIM or (boss.slow and ORANGE or GREEN))
        end
        b:SetShown(boss ~= nil)
    end
    local y = CELL_TOP + #d.bosses * CELL_H + 6
    side.hint:ClearAllPoints()
    side.hint:SetPoint("TOPLEFT", SIDE_PAD, -(y + 3))
    side.hint:SetText(skipped and "Untick it in the list to bring it back" or "Tick what you already did")
    side:SetSize(SIDE_W, y + 18 + 10)
    -- on the window's right; on its left when the screen ends there
    side:ClearAllPoints()
    local right, screen = f:GetRight(), UIParent:GetRight()
    if right and screen and right + SIDE_W + 4 > screen then
        side:SetPoint("TOPRIGHT", f, "TOPLEFT", -4, 0)
    else
        side:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, 0)
    end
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
    local version = Text(f, 10, DIM)
    version:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 16, 2)
    version:SetText("v" .. tostring(RP.VERSION))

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

    -- tabs; beside them what is left today (Gear), and "2 skipped" once a dungeon is skipped: hover it for which,
    -- click it and they all come back (one at a time: untick the dungeon's box)
    f.tabGear = Tab("Gear", PAD, "gear")
    f.tabCrates = Tab("Crates", PAD + 72 + 6, "crates")
    f.tally = Text(f, 12, SOFT, "RIGHT")
    f.tally:SetPoint("RIGHT", f, "TOPRIGHT", -PAD, -58)
    f.skip = CreateFrame("Button", nil, f)
    f.skip:SetSize(76, 18)
    f.skip.label = Text(f.skip, 12, BLUE, "RIGHT")
    f.skip.label:SetPoint("RIGHT")
    Fill(f.skip, "HIGHLIGHT", 1, 1, 1, 0.10):SetAllPoints()
    f.skip:SetScript("OnClick", Guard(function()
        HideTip()
        RP.Unskip()
    end))
    f.skip:SetScript("OnEnter", Guard(function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Skipped today", GOLD[1], GOLD[2], GOLD[3])
        for _, name in ipairs((RP.Hand())) do GameTooltip:AddLine(name, 1, 1, 1) end
        GameTooltip:AddLine("Click to bring them all back", DIM[1], DIM[2], DIM[3])
        GameTooltip:Show()
    end))
    f.skip:SetScript("OnLeave", HideTip)

    BuildGear()
    BuildCrates()
    BuildSide()

    f:SetScript("OnShow", Guard(function() RP.CheckReset(); Refresh() end))
    f:SetScript("OnHide", Guard(function()
        view = nil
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
    gear:SetShown(tab == "gear")
    crates:SetShown(tab == "crates")
    side:SetShown(view ~= nil)
    f.tally:SetShown(tab ~= "crates")
    if tab ~= "crates" then
        local left, total = RP.Tally()
        f.tally:SetText(Hex(GREEN) .. left .. "|r of " .. total .. " left today")
    end
    local skipped = #(RP.Hand())
    f.skip:SetShown(skipped > 0)
    if skipped > 0 then
        f.skip.label:SetText(skipped .. " skipped")
        f.skip:ClearAllPoints()
        if tab == "crates" then
            f.skip:SetPoint("RIGHT", f, "TOPRIGHT", -PAD, -58)
        else
            f.skip:SetPoint("RIGHT", f.tally, "LEFT", -10, 0)
        end
    end
    local tall
    if tab == "gear" then tall = RefreshGear() else tall = RefreshCrates() end
    if view then RefreshSide() end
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
