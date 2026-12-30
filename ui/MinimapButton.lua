---@class MoneyLooter
local MoneyLooter = select(2, ...)
---@class ML_Constants
local Constants = MoneyLooter.Constants
---@class ML_Data
local Data = MoneyLooter.Data

local ICON = "Interface\\Icons\\inv_misc_coin_02"
local RING = "Interface\\Minimap\\MiniMap-TrackingBorder"
local SOCKET = "Interface\\Minimap\\UI-Minimap-Background"

local RADIUS_OFFSET = 4
local DEFAULT_ANGLE = math.pi / 2

local function CreateMinimapButton()
    if not Minimap then
        return
    end

    local button = CreateFrame("Button", "MoneyLooterMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)

    local ring = button:CreateTexture(nil, "OVERLAY")
    ring:SetSize(53, 53)
    ring:SetTexture(RING)
    ring:SetPoint("TOPLEFT")

    local socket = button:CreateTexture(nil, "BACKGROUND")
    socket:SetSize(20, 20)
    socket:SetTexture(SOCKET)
    socket:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetSize(17, 17)
    icon:SetTexture(ICON)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)
    icon:SetPoint("TOPLEFT", 7, -6)

    local function GetRadius()
        return (Minimap:GetWidth() / 2) + RADIUS_OFFSET
    end

    local function PositionButton(angle)
        local radius = GetRadius()
        button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
    end

    local function GetMouseAngle()
        local mx, my = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        local cx, cy = Minimap:GetCenter()
        return math.atan2((my / scale) - cy, (mx / scale) - cx)
    end

    local function GetSavedAngle()
        local angle = Data.GetMinimapButtonAngle()
        if angle == nil then
            return DEFAULT_ANGLE
        end
        return angle
    end

    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")

    local isDragging = false

    button:SetScript("OnDragStart", function(self)
        isDragging = true
        GameTooltip:Hide()
        self:SetScript("OnUpdate", function()
            local angle = GetMouseAngle()
            Data.SetMinimapButtonAngle(angle)
            PositionButton(angle)
        end)
    end)

    button:SetScript("OnDragStop", function(self)
        isDragging = false
        self:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "LeftButton" then
            MoneyLooter.UI.Toggle()
        else
            MoneyLooter.Config.Toggle()
        end
    end)

    button:SetScript("OnEnter", function(self)
        if isDragging then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(Constants.Strings.Title, 0.85, 0.87, 0.21)
        GameTooltip:AddLine(_G.MONEYLOOTER_L_MINIMAP_TOOLTIP_LEFT, 1, 1, 1)
        GameTooltip:AddLine(_G.MONEYLOOTER_L_MINIMAP_TOOLTIP_RIGHT, 1, 1, 1)
        GameTooltip:Show()
    end)

    button:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    PositionButton(GetSavedAngle())
end

local initFrame = CreateFrame("Frame")
initFrame:RegisterEvent(Constants.Events.PlayerEnteringWorld)
initFrame:SetScript("OnEvent", function()
    initFrame:UnregisterEvent(Constants.Events.PlayerEnteringWorld)
    if not Data.GetDisableMinimapButton() then
        CreateMinimapButton()
    end
end)
