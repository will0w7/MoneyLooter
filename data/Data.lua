---@class MoneyLooter
local MoneyLooter = select(2, ...)

---@class ML_Utils
local Utils = MoneyLooter.Utils
---@class ML_Constants
local Constants = MoneyLooter.Constants
---@class ML_CircularBuffer
local CircularBuffer = MoneyLooter.CircularBuffer
---@class ML_CBFunctions
local CBFunctions = MoneyLooter.CBFunctions
---@class ML_Summary
local Summary = MoneyLooter.Summary
---@class ML_SMFunctions
local SMFunctions = MoneyLooter.SMFunctions
---@class ML_Profiler
local Profiler = MoneyLooter.Profiler

---@class ML_Data
local Data = {}
MoneyLooter.Data = Data

local CBCapacity = 200
Data.CBCapacity = CBCapacity

Data.callbacks = {}

---@param eventName string
---@param callback function
function Data.RegisterCallback(eventName, callback)
    if not Data.callbacks[eventName] then
        Data.callbacks[eventName] = {}
    end
    table.insert(Data.callbacks[eventName], callback)
end

---@param eventName string
---@param ... any
function Data.TriggerEvent(eventName, ...)
    if Data.callbacks[eventName] then
        for _, cb in ipairs(Data.callbacks[eventName]) do
            Profiler.Measure("MLEvent." .. eventName, cb, ...)
        end
    end
end

Data.DB = {}

---@class ML_DB
---@field CurrentStartText string
Data.DB.prototype = {
    Visible = true,
    ScrollLootFrameVisible = true,
    ----------------------------------------------
    Running = false,
    ----------------------------------------------
    OldMoney = 0,
    RawMoney = 0,
    ItemsMoney = 0,
    TotalMoney = 0,
    EMA_GPH = 0,
    Priciest = 0,
    PriciestLink = "",
    ListLootedItems = CircularBuffer,
    Summary = Summary,
    NextEntryId = 1,
    ----------------------------------------------
    Timer = 0,
    ----------------------------------------------
    CurrentStartText = _G.MONEYLOOTER_L_START,
    ----------------------------------------------
    ForceVendorPrice = false,
    UseDisenchantValue = false,
    ForceUseDisenchantValue = { false, false, false, false },
    AlwaysAuctionUniqueAppearances = false,
    ForceVendorJewellery = false,
    DisableSellButton = false,
    MinimapButtonAngle = math.pi / 2,
    DisableMinimapButton = false,
    IncludeMailboxLoot = false
}

Data.DB.mt = {}

Data.DB.mt.__index = function(_, key)
    return Data.DB.prototype[key]
end

local function initialize_db()
    if not MoneyLooterDB then
        ---@class ML_DB
        MoneyLooterDB = {}
    end
    if getmetatable(MoneyLooterDB) then
        setmetatable(MoneyLooterDB, nil)
    end
    setmetatable(MoneyLooterDB, Data.DB.mt)

    -- Migrate the misspelled key
    if rawget(MoneyLooterDB, "AlwaysAuctionUniqueAppearances") == nil
        and rawget(MoneyLooterDB, "AlwaysAuctionUniqueAppareances") ~= nil then
        MoneyLooterDB.AlwaysAuctionUniqueAppearances =
            rawget(MoneyLooterDB, "AlwaysAuctionUniqueAppareances")
    end
    MoneyLooterDB.AlwaysAuctionUniqueAppareances = nil
end

Data.XDB = {}

---@class ML_CrossDB
Data.XDB.prototype = {
    CurrentTSMString = Constants.Strings.TSMString,
    CurrentTSMDisenchantString = Constants.Strings.TSMDisenchantString,
    PriceSource = Constants.PriceSources.TradeSkillMaster,
    ------------------------------
    MinPrices = { [0] = 0, 0, 0, 0, 0 },
    UIScale = 1
}

Data.XDB.mt = {}

Data.XDB.mt.__index = function(_, key)
    return Data.XDB.prototype[key]
end

local function initialize_xdb()
    if not MoneyLooterXDB then
        MoneyLooterXDB = {}
    end
    if getmetatable(MoneyLooterXDB) then
        setmetatable(MoneyLooterXDB, nil)
    end
    setmetatable(MoneyLooterXDB, Data.XDB.mt)

    if MoneyLooterXDB.MinPrices == nil then
        MoneyLooterXDB.MinPrices = {}
    end
    for quality = 1, 4 do
        local legacyKey = "MinPrice" .. quality
        if MoneyLooterXDB[legacyKey] ~= nil then
            MoneyLooterXDB.MinPrices[quality] = MoneyLooterXDB[legacyKey]
            MoneyLooterXDB[legacyKey] = nil
        end
    end
end

---@class ML_TempData
local MoneyLooterTempData = {
    InteractionPaused = false,
    SummaryMode = false
}

---@return boolean
function Data.IsVisible()
    return MoneyLooterDB.Visible
end

---@param visible boolean
function Data.SetVisible(visible)
    if visible ~= nil then
        MoneyLooterDB.Visible = visible
    end
end

---@return boolean
function Data.IsRunning()
    return MoneyLooterDB.Running
end

---@param running boolean
function Data.SetRunning(running)
    if running ~= nil then
        MoneyLooterDB.Running = running
    end
end

---@return integer
function Data.GetRawMoney()
    return MoneyLooterDB.RawMoney
end

---@param money integer
function Data.AddRawMoney(money)
    if money ~= nil then
        MoneyLooterDB.RawMoney = MoneyLooterDB.RawMoney + money
    end
end

---@return integer
function Data.GetItemsMoney()
    return MoneyLooterDB.ItemsMoney
end

---@param money integer
function Data.AddItemsMoney(money)
    if money ~= nil then
        MoneyLooterDB.ItemsMoney = MoneyLooterDB.ItemsMoney + money
    end
end

---@param money integer
function Data.SubItemsMoney(money)
    if money ~= nil then
        MoneyLooterDB.ItemsMoney = MoneyLooterDB.ItemsMoney - money
        if MoneyLooterDB.ItemsMoney < 0 then
            MoneyLooterDB.ItemsMoney = 0
        end
    end
end

---@param money integer
function Data.AddTotalMoney(money)
    if money ~= nil then
        MoneyLooterDB.TotalMoney = MoneyLooterDB.TotalMoney + money
    end
end

---@param money integer
function Data.SubTotalMoney(money)
    if money ~= nil then
        MoneyLooterDB.TotalMoney = MoneyLooterDB.TotalMoney - money
        if MoneyLooterDB.TotalMoney < 0 then
            MoneyLooterDB.TotalMoney = 0
        end
    end
end

---@return integer
function Data.GetPriciest()
    return MoneyLooterDB.Priciest
end

---@param itemLink string
---@param money integer
function Data.SetPriciest(money, itemLink)
    if money ~= nil and money > MoneyLooterDB.Priciest then
        MoneyLooterDB.Priciest = money
        MoneyLooterDB.PriciestLink = itemLink
    end
end

---@return string
function Data.GetPriciestLink()
    return MoneyLooterDB.PriciestLink
end

function Data.InitListLootedItems()
    if MoneyLooterDB.ListLootedItems == nil or MoneyLooterDB.ListLootedItems.buffer == nil then
        MoneyLooterDB.ListLootedItems = CBFunctions.New(MoneyLooterDB.ListLootedItems, Data.CBCapacity)
    end
end

---@return ML_CircularBuffer
function Data.GetListLootedItems()
    return MoneyLooterDB.ListLootedItems
end

---@return integer
function Data.NextLootEntryId()
    local nextId = MoneyLooterDB.NextEntryId or 1
    MoneyLooterDB.NextEntryId = nextId + 1
    return nextId
end

---@param lootedItem ML_Item
function Data.InsertLootedItem(lootedItem)
    if lootedItem == nil then return end
    CBFunctions.Push(MoneyLooterDB.ListLootedItems, lootedItem)
end

---@param lootedItem ML_Item
---@return boolean
function Data.RemoveLootedItem(lootedItem)
    if lootedItem == nil or lootedItem.entryId == nil or MoneyLooterDB.ListLootedItems == nil then return false end
    local removed = CBFunctions.RemoveItem(MoneyLooterDB.ListLootedItems, lootedItem)
    if not removed then return false end

    local itemTotal = lootedItem.value * lootedItem.quantity
    Data.SubItemsMoney(itemTotal)
    Data.SubTotalMoney(itemTotal)

    Data.TriggerEvent("ML_OnItemRemoved")
    return true
end

---@param lootedItem ML_Item
function Data.RemoveAllLootedItemsByID(lootedItem)
    if lootedItem == nil or lootedItem.id == nil or MoneyLooterDB.ListLootedItems == nil then return false end
    local removed = CBFunctions.RemoveAllItemsByID(MoneyLooterDB.ListLootedItems, lootedItem)
    print(removed)
    if not removed then return end

    local itemTotal = lootedItem.value * lootedItem.quantity
    Data.SubItemsMoney(itemTotal)
    Data.SubTotalMoney(itemTotal)

    Data.TriggerEvent("ML_OnItemRemoved")
end

---@return integer
function Data.GetListLootedItemsCount()
    return CBFunctions.GetSize(MoneyLooterDB.ListLootedItems)
end

---@return integer
function Data.GetOldMoney()
    return MoneyLooterDB.OldMoney
end

---@param money integer
function Data.SetOldMoney(money)
    if money ~= nil then
        MoneyLooterDB.OldMoney = money
    end
end

---@return integer
function Data.GetTimer()
    return MoneyLooterDB.Timer
end

---@return integer
function Data.AddOneToTimer()
    MoneyLooterDB.Timer = MoneyLooterDB.Timer + 1
    return MoneyLooterDB.Timer
end

---@param time integer
function Data.AddXToTimer(time)
    MoneyLooterDB.Timer = MoneyLooterDB.Timer + time
end

---@param time integer
function Data.SubXFromTimer(time)
    if MoneyLooterDB.Timer - time >= 0 then
        MoneyLooterDB.Timer = MoneyLooterDB.Timer - time
    else
        MoneyLooterDB.Timer = 0
    end
end

---@return string
function Data.GetCurrentStartText()
    return MoneyLooterDB.CurrentStartText
end

---@param text string
---@return string
function Data.SetCurrentStartText(text)
    if text ~= nil then
        MoneyLooterDB.CurrentStartText = text
    end
    return MoneyLooterDB.CurrentStartText
end

---@param quality integer
---@return integer
function Data.GetMinPrice(quality)
    return MoneyLooterXDB.MinPrices[quality] or 0
end

---@param quality integer
---@param money integer
function Data.SetMinPrice(quality, money)
    MoneyLooterXDB.MinPrices[quality] = money
end

---@return table
function Data.GetMinPrices()
    return MoneyLooterXDB.MinPrices
end

---@param value table
function Data.SetMinPrices(value)
    MoneyLooterXDB.MinPrices = value
end

---@param money integer
function Data.SetAllMinPrices(money)
    for quality = Constants.ItemQuality.Min, Constants.ItemQuality.Max do
        MoneyLooterXDB.MinPrices[quality] = money
    end
end

---@param class integer
---@return boolean
function Data.IsArmorOrWeapon(class)
    return class == Constants.ItemClass.Weapon or class == Constants.ItemClass.Armor
end

---@param subclass integer
---@return boolean
function Data.IsJewellery(class, subclass, equipLoc)
    return (class == Constants.ItemClass.Armor and subclass == Constants.ItemSubclass.ArmorGeneric) and
        equipLoc ~= Constants.EquipLoc.OffHand
end

---@param quality integer
---@param class integer
---@return boolean
function Data.IsLowQAndWorthIt(quality, class)
    if quality == Constants.ItemQuality.Poor and (class == Constants.ItemClass.Reagent or
            class == Constants.ItemClass.Quest or class == Constants.ItemClass.Tradegoods) then
        return true
    elseif quality == Constants.ItemQuality.Common and (class == Constants.ItemClass.Reagent or
            class == Constants.ItemClass.Quest or class == Constants.ItemClass.Tradegoods or
            class == Constants.ItemClass.Recipe or class == Constants.ItemClass.Miscellaneous or
            class == Constants.ItemClass.Key or class == Constants.ItemClass.Consumable)
    then
        return true
    end

    return false
end

---@param class integer
---@return boolean
function Data.IsDisenchantableClass(class)
    if Data.IsArmorOrWeapon(class) then
        return true
    end
    -- retail only, profession items, keep? can you loot them?
    return MoneyLooter.isRetail and (class == Constants.ItemClass.Profession)
end

---@param quality integer
---@param class integer
---@param equipLoc string|nil
---@return boolean
function Data.IsDisenchantable(quality, class, equipLoc)
    if quality < Constants.ItemQuality.DisenchantableMin
        or quality > Constants.ItemQuality.DisenchantableMax then
        return false
    end
    if equipLoc == Constants.NotDisenchantable.BodyType or equipLoc == Constants.NotDisenchantable.TabardType then
        return false
    end
    return Data.IsDisenchantableClass(class)
end

---@param quality integer
---@param class integer
---@return boolean
function Data.IsQualityManaged(quality, class)
    if quality < Constants.ItemQuality.Min or quality > Constants.ItemQuality.Max then return false end
    -- retail only for transmogs
    if quality == Constants.ItemQuality.Poor or quality == Constants.ItemQuality.Common then
        return (MoneyLooter.isRetail == true) and Data.IsArmorOrWeapon(class)
    end
    return true
end

---@return string
function Data.GetPriceSource()
    return MoneyLooterXDB.PriceSource
end

---@param source string
function Data.SetPriceSource(source)
    MoneyLooterXDB.PriceSource = source
end

---@return string
function Data.GetCurrentTSMString()
    return MoneyLooterXDB.CurrentTSMString
end

---@param tsmString string
function Data.SetTSMString(tsmString)
    local TSM_API = TSM_API
    if TSM_API == nil then
        print(_G.MONEYLOOTER_L_TSM_NOT_AVAILABLE)
        return
    end
    if not TSM_API.IsCustomPriceValid(tsmString) then
        print(_G.MONEYLOOTER_L_TSM_CUSTOM_STRING_NOT_VALID .. "|cFF36e8e6" .. tsmString .. "|r")
        return
    end
    MoneyLooterXDB.CurrentTSMString = tsmString
    print(_G.MONEYLOOTER_L_TSM_CUSTOM_STRING_VALID .. "|cFF36e8e6" .. tsmString .. "|r")
end

---@return string
function Data.GetCurrentTSMDisenchantString()
    return MoneyLooterXDB.CurrentTSMDisenchantString
end

---@param tsmString string
function Data.SetTSMDisenchantString(tsmString)
    local TSM_API = TSM_API
    if TSM_API == nil then
        print(_G.MONEYLOOTER_L_TSM_NOT_AVAILABLE)
        return
    end
    if not TSM_API.IsCustomPriceValid(tsmString) then
        print(_G.MONEYLOOTER_L_TSM_CUSTOM_STRING_NOT_VALID .. "|cFF36e8e6" .. tsmString .. "|r")
        return
    end
    MoneyLooterXDB.CurrentTSMDisenchantString = tsmString
    print(_G.MONEYLOOTER_L_TSM_CUSTOM_STRING_VALID .. "|cFF36e8e6" .. tsmString .. "|r")
end

---@return boolean
function Data.IsScrollLootFrameVisible()
    return MoneyLooterDB.ScrollLootFrameVisible
end

---@param visible boolean
function Data.SetScrollLootFrameVisible(visible)
    if visible ~= nil then
        MoneyLooterDB.ScrollLootFrameVisible = visible
    end
end

---@return integer
function Data.CalcGPH()
    local total = MoneyLooterDB.TotalMoney
    local timer = MoneyLooterDB.Timer

    local baseAlpha = 0.1
    local warmupSeconds = 30
    local alpha = baseAlpha * math.min(1, timer / warmupSeconds)

    local currentRate = 0
    if total > 0 and timer > 0 then
        currentRate = (total / timer) * 3600
    end

    if not MoneyLooterDB.EMA_GPH then
        MoneyLooterDB.EMA_GPH = 0
    end

    MoneyLooterDB.EMA_GPH = alpha * currentRate + (1 - alpha) * MoneyLooterDB.EMA_GPH
    return math.floor(MoneyLooterDB.EMA_GPH)
end

function Data.ResetMoneyLooterDB()
    if MoneyLooterDB == nil then
        MoneyLooterDB = {}
    else
        table.wipe(MoneyLooterDB)
    end
    initialize_db()
    MoneyLooterDB.ListLootedItems = CBFunctions.New(MoneyLooterDB.ListLootedItems, Data.CBCapacity)
end

function Data.UpdateMLDB()
    initialize_db()
end

function Data.UpdateMLXDB()
    initialize_xdb()
end

---@return boolean
function Data.IsInteractionPaused()
    return MoneyLooterTempData.InteractionPaused
end

---@param paused boolean
function Data.SetInteractionPaused(paused)
    if paused == nil then return end
    MoneyLooterTempData.InteractionPaused = paused
end

function Data.IsSummaryMode()
    return MoneyLooterTempData.SummaryMode
end

function Data.SetSummaryMode(summaryMode)
    if summaryMode == nil then return end
    MoneyLooterTempData.SummaryMode = summaryMode
end

---@param lootedItem ML_Item
function Data.InsertSummaryItem(lootedItem)
    if MoneyLooterDB.Summary == nil then MoneyLooterDB.Summary = {} end
    if lootedItem == nil then return end
    MoneyLooterDB.Summary = SMFunctions.InsertLootedItem(MoneyLooterDB.Summary, lootedItem)
end

function Data.ResetSummary()
    if MoneyLooterDB.Summary ~= nil then
        table.wipe(MoneyLooterDB.Summary)
    end
    MoneyLooterDB.Summary = {}
end

function Data.GetSummary()
    if MoneyLooterDB.Summary == nil then
        MoneyLooterDB.Summary = {}
    end
    return MoneyLooterDB.Summary
end

---@return boolean State_ForceVendorPrice
function Data.ToggleForceVendorPrice()
    MoneyLooterDB.ForceVendorPrice = not MoneyLooterDB.ForceVendorPrice
    return MoneyLooterDB.ForceVendorPrice
end

---@return boolean ForceVendorPrice
function Data.GetForceVendorPrice()
    return MoneyLooterDB.ForceVendorPrice
end

---@param force boolean
function Data.SetForceVendorPrice(force)
    MoneyLooterDB.ForceVendorPrice = force
end

function Data.GetUseDisenchantValue()
    return MoneyLooterDB.UseDisenchantValue
end

---@param value boolean
function Data.SetUseDisenchantValue(value)
    MoneyLooterDB.UseDisenchantValue = value
end

function Data.GetForceUseDisenchantValue()
    return MoneyLooterDB.ForceUseDisenchantValue
end

---@param value table
function Data.SetForceUseDisenchantValue(value)
    MoneyLooterDB.ForceUseDisenchantValue = value
end

function Data.GetForceUseDisenchantValueIndex(index)
    return MoneyLooterDB.ForceUseDisenchantValue[index]
end

---@param value boolean
function Data.SetForceUseDisenchantValueIndex(value, index)
    MoneyLooterDB.ForceUseDisenchantValue[index] = value
end

---@return number
function Data.GetUIScale()
    return MoneyLooterXDB.UIScale
end

---@param scale number
function Data.SetUIScale(scale)
    if scale == nil then return end
    if scale < Constants.UIScale.Min then
        scale = Constants.UIScale.Min
    elseif scale > Constants.UIScale.Max then
        scale = Constants.UIScale.Max
    end
    MoneyLooterXDB.UIScale = scale
end

---@param value boolean
function Data.SetAlwaysAuctionUniqueAppearances(value)
    MoneyLooterDB.AlwaysAuctionUniqueAppearances = value
end

---@return boolean
function Data.GetAlwaysAuctionUniqueAppearances()
    return MoneyLooterDB.AlwaysAuctionUniqueAppearances
end

---@param value boolean
function Data.SetForceVendorJewellery(value)
    MoneyLooterDB.ForceVendorJewellery = value
end

---@return boolean
function Data.GetForceVendorJewellery()
    return MoneyLooterDB.ForceVendorJewellery
end

---@param value boolean
function Data.SetDisableSellButton(value)
    MoneyLooterDB.DisableSellButton = value
end

---@return boolean
function Data.GetDisableSellButton()
    return MoneyLooterDB.DisableSellButton
end

---@return number
function Data.GetMinimapButtonAngle()
    return MoneyLooterDB.MinimapButtonAngle
end

---@param angle number
function Data.SetMinimapButtonAngle(angle)
    MoneyLooterDB.MinimapButtonAngle = angle
end

---@return boolean
function Data.GetDisableMinimapButton()
    return MoneyLooterDB.DisableMinimapButton
end

---@param value boolean
function Data.SetDisableMinimapButton(value)
    MoneyLooterDB.DisableMinimapButton = value
end

---@return boolean
function Data.GetIncludeMailboxLoot()
    return MoneyLooterDB.IncludeMailboxLoot
end

---@param value boolean
function Data.SetIncludeMailboxLoot(value)
    MoneyLooterDB.IncludeMailboxLoot = value
end

---@param bindType integer
---@return boolean
function Data.IsBoP(bindType)
    return (bindType == Constants.BindType.OnAcquire or bindType == Constants.BindType.ToWoWAccount
        or bindType == Constants.BindType.ToBnetAccount or bindType == Constants.BindType.ToBnetAccountUntilEquipped)
end

---@param class integer
---@return boolean
function Data.IsRecipe(class)
    return class == Constants.ItemClass.Recipe
end

---@param class integer
---@param subclass integer
---@return boolean
function Data.IsWeaponTool(class, subclass)
    return class == Constants.ItemClass.Weapon and subclass == Constants.ItemSubclass.WeaponGeneric
end

function Data.ScrapIsJunk(itemLink)
    local scrap = Scrap
    if scrap == nil or scrap.IsJunk == nil then return false end

    local id = tonumber(itemLink:match("item:(%d+)"))
    if not id then return false end

    local isJunk = scrap:IsJunk(id)
    return isJunk or false
end
