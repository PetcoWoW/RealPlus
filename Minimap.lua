-- Real+: a minimap button with its own icon (media/icon.tga: a gold R with a green plus). Click: the window.
-- Drag: move it around the minimap.
local ADDON, RP = ...

local mb

local function Place()
    local a = math.rad(RP.DB.minimapAngle or 295) -- away from where Wolf (205), Wolf Lab (235) and GHCLabs (265) sit
    local r = (Minimap:GetWidth() or 140) / 2 + 8
    mb:ClearAllPoints()
    mb:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * r, math.sin(a) * r)
end

local function Build()
    mb = CreateFrame("Button", "RealPlusMinimapButton", Minimap)
    mb:SetSize(31, 31)
    mb:SetFrameStrata("MEDIUM")
    mb:SetFrameLevel(8)
    mb:RegisterForClicks("LeftButtonUp")
    mb:RegisterForDrag("LeftButton")
    mb:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local bg = mb:CreateTexture(nil, "BACKGROUND")
    bg:SetSize(22, 22)
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetPoint("CENTER")
    local icon = mb:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetTexture(RP.ICON)
    if icon.SetMask then icon:SetMask("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
    icon:SetPoint("CENTER")
    local border = mb:CreateTexture(nil, "OVERLAY")
    border:SetSize(52, 52)
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetPoint("TOPLEFT")
    mb:SetScript("OnClick", function() RP.Toggle() end)
    mb:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", function()
            local mx, my = Minimap:GetCenter()
            local px, py = GetCursorPosition()
            local s = Minimap:GetEffectiveScale()
            if mx and px and s and s > 0 then
                RP.DB.minimapAngle = math.deg(math.atan2(py / s - my, px / s - mx))
                Place()
            end
        end)
    end)
    mb:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
    mb:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Real+", 0.886, 0.702, 0.29)
        GameTooltip:AddLine("Click: open", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Drag: move it", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    mb:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Ensure()
    if not (RP.DB and Minimap) then return end
    if not mb then Build() end
    Place()
    mb:Show()
end

-- at login, and again on entering the world (a loading screen later must find it still there)
RP.On("RP_LOGIN", Ensure)
RP.On("PLAYER_ENTERING_WORLD", Ensure)
