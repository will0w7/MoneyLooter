---@class MoneyLooter
local MoneyLooter = select(2, ...)

---@class ML_Constants
local Constants = MoneyLooter.Constants
---@class ML_LootedItem
local LootedItem = MoneyLooter.LootedItem
---@class ML_Data
local Data = MoneyLooter.Data
---@class ML_Profiler
local Profiler = MoneyLooter.Profiler
---@class ML_Appearance
local Appearance = MoneyLooter.Appearance
---@class ML_Debug
local Debug = MoneyLooter.Debug

---@class ML_Core
local Core = {}
MoneyLooter.Core = Core

------------------------------------------------------------------------------
local TSMApi = TSM_API
local AuctionatorApi = Auctionator and Auctionator.API and Auctionator.API.v1
local AuctioneerApi = Auctioneer
local RECrystallize_PriceCheck = RECrystallize_PriceCheck
local OEMarketInfo = OEMarketInfo
local AuctionMasterApi = AuctionMaster and AuctionMaster.API
local BootyBayBrokerApi = BootyBayBrokerAPI
local MidasApi = MidasAPI
------------------------------------------------------------------------------
local GetItemInfo = C_Item.GetItemInfo or GetItemInfo
local GetItemInfoFromHyperlink = GetItemInfoFromHyperlink
local GetMoney, GetUnitName, GetTime = GetMoney, GetUnitName, GetTime
local tonumber, strsplit, unpack = tonumber, strsplit, unpack
local str_match = string.match
------------------------------------------------------------------------------
local TSM_ToItemString = TSMApi and TSMApi.ToItemString
local TSM_GetCustomPriceValue = TSMApi and TSMApi.GetCustomPriceValue
local AUCTIONATOR_GetAuctionPriceByItemLink = AuctionatorApi and AuctionatorApi.GetAuctionPriceByItemLink
local AUCTIONATOR_GetDisenchantPriceByItemLink = AuctionatorApi and AuctionatorApi.GetDisenchantPriceByItemLink
------------------------------------------------------------------------------
local Measure = Profiler.Measure
local LootedItemNew = LootedItem.New
------------------------------------------------------------------------------
local IsInteractionPaused = Data.IsInteractionPaused
local NextLootEntryId = Data.NextLootEntryId
local InsertLootedItem = Data.InsertLootedItem
local AddItemsMoney = Data.AddItemsMoney
local AddTotalMoney = Data.AddTotalMoney
local SetPriciest = Data.SetPriciest
local GetForceVendorPrice = Data.GetForceVendorPrice
local GetCurrentTSMString = Data.GetCurrentTSMString
local GetCurrentTSMDisenchantString = Data.GetCurrentTSMDisenchantString
local GetUseDisenchantValue = Data.GetUseDisenchantValue
local GetForceUseDisenchantValueIndex = Data.GetForceUseDisenchantValueIndex
local GetPriceSource = Data.GetPriceSource
local GetMinPrice = Data.GetMinPrice
local IsQualityManaged = Data.IsQualityManaged
local IsLowQAndWorthIt = Data.IsLowQAndWorthIt
local IsDisenchantable = Data.IsDisenchantable
local IsArmorOrWeapon = Data.IsArmorOrWeapon
local IsJewellery = Data.IsJewellery
local IsBoP = Data.IsBoP
local IsRecipe = Data.IsRecipe
local IsWeaponTool = Data.IsWeaponTool
local IsUniqueAppearance = Appearance.IsUniqueAppearance
local ScrapIsJunk = Data.ScrapIsJunk
local GetOldMoney = Data.GetOldMoney
local AddRawMoney = Data.AddRawMoney
local SetOldMoney = Data.SetOldMoney
local SetInteractionPaused = Data.SetInteractionPaused
local UpdateLoot = MoneyLooter.UI.UpdateLoot
local UpdateRawMoney = MoneyLooter.UI.UpdateRawMoney
local GetAlwaysAuctionUniqueAppearances = Data.GetAlwaysAuctionUniqueAppearances
local GetForceVendorJewellery = Data.GetForceVendorJewellery
local GetIncludeMailboxLoot = Data.GetIncludeMailboxLoot
------------------------------------------------------------------------------
local playerName = GetUnitName("player")
local itemInfoCache = {}
local itemInfoCacheLink = {}
local priceCache = {}
local CacheTTL = 60 * 60
------------------------------------------------------------------------------
local patternsSelf = Constants.PatternsSelf
local patternsCraft = Constants.PatternsCraft
local patternsLength = #patternsSelf
local patternsCraftLength = #patternsCraft
------------------------------------------------------------------------------

---@param itemLink string
---@return integer
---@return integer
local function GetCachedPrice(itemLink)
    local entry = priceCache[itemLink]
    if not entry then return 0, Constants.ItemAction.Scan end

    if entry.expires > GetTime() then
        return entry.price, entry.action
    end

    priceCache[itemLink] = nil
    return 0, Constants.ItemAction.Scan
end

---@param itemLink string
---@param price integer
---@param action integer
local function SetCachedPrice(itemLink, price, action)
    priceCache[itemLink] = {
        price = price,
        action = action,
        expires = GetTime() + CacheTTL,
    }
end

function Core.ClearPriceCache()
    table.wipe(priceCache)
end

---@param itemString string
local function GetCachedItemInfo(itemString)
    local info = itemInfoCache[itemString]
    if not info then
        local _, _, itemQuality, _, _, _, _, _, itemEquipLoc, _, sellPrice, classID, subclassID, bindType, _, _, _ =
            GetItemInfo(itemString)
        if itemQuality == nil or classID == nil then
            return nil
        end
        info = { itemQuality, sellPrice, classID, itemEquipLoc, subclassID, bindType }
        itemInfoCache[itemString] = info
    end
    return unpack(info)
end

---@param itemString string
local function GetCachedItemInfoFromHyperlink(itemString)
    local info = itemInfoCacheLink[itemString]
    if not info then
        info = GetItemInfoFromHyperlink(itemString)
        itemInfoCacheLink[itemString] = info
    end
    return info
end

local priceSources = {
    [Constants.PriceSources.TradeSkillMaster] = {
        getPrice = function(itemLink)
            if not TSMApi then return nil end
            local tsmItemString = TSM_ToItemString(itemLink)
            return TSM_GetCustomPriceValue(GetCurrentTSMString(), tsmItemString)
        end,
        getDisenchantPrice = function(itemLink)
            if not TSMApi then return nil end
            local tsmItemString = TSM_ToItemString(itemLink)
            return TSM_GetCustomPriceValue(GetCurrentTSMDisenchantString(), tsmItemString)
        end,
    },
    [Constants.PriceSources.Auctionator] = {
        getPrice = function(itemLink)
            if not AuctionatorApi then return nil end
            return AUCTIONATOR_GetAuctionPriceByItemLink(Constants.Strings.AddonName, itemLink)
        end,
        getDisenchantPrice = function(itemLink)
            if not AuctionatorApi then return nil end
            return AUCTIONATOR_GetDisenchantPriceByItemLink(Constants.Strings.AddonName, itemLink)
        end,
    },
    [Constants.PriceSources.Auctioneer] = {
        getPrice = function(itemLink)
            if not AuctioneerApi then return nil end
            local itemKey = AuctioneerApi:ItemKeyFromLink(itemLink)
            local stats = AuctioneerApi:Statistics(itemKey)
            local overTime = stats and stats["Stats:OverTime"]
            return overTime and overTime:Best()
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
    [Constants.PriceSources.OribosExchange] = {
        getPrice = function(itemLink)
            if not (MoneyLooter.isRetail and OEMarketInfo) then return nil end
            local info = {}
            OEMarketInfo(itemLink, info)
            return info.region
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
    [Constants.PriceSources.RECrystallize] = {
        getPrice = function(itemLink)
            if not (MoneyLooter.isRetail and RECrystallize_PriceCheck) then return nil end
            return RECrystallize_PriceCheck(itemLink)
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
    [Constants.PriceSources.AuctionMasterUsual] = {
        getPrice = function(itemLink)
            if not AuctionMasterApi then return nil end
            return AuctionMasterApi.GetUsualPrice(itemLink)
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
    [Constants.PriceSources.AuctionMasterLowest] = {
        getPrice = function(itemLink)
            if not AuctionMasterApi then return nil end
            return AuctionMasterApi.GetLowestPrice(itemLink)
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
    [Constants.PriceSources.BootyBayBroker] = {
        getPrice = function(itemLink)
            if not (MoneyLooter.isRetail or MoneyLooter.isForever) then return nil end
            if not BootyBayBrokerApi then return nil end
            return BootyBayBrokerApi.GetItemPrice(itemLink)
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
    [Constants.PriceSources.MidasFair] = {
        getPrice = function(itemLink)
            if not (MoneyLooter.isClassic or MoneyLooter.isForever) then return nil end
            if not MidasApi then return nil end
            return MidasApi.GetFairPrice(itemLink)
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
    [Constants.PriceSources.MidasCurrent] = {
        getPrice = function(itemLink)
            if not (MoneyLooter.isClassic or MoneyLooter.isForever) then return nil end
            if not MidasApi then return nil end
            return MidasApi.GetCurrentPrice(itemLink)
        end,
        getDisenchantPrice = function()
            return nil
        end,
    },
}

---@param itemLink string
---@return integer
---@return integer
function Core.CalculatePrice(itemLink)
    if not itemLink then return 0, Constants.ItemAction.Invalid end

    local cachedPrice, cachedAction = GetCachedPrice(itemLink)
    if cachedAction ~= Constants.ItemAction.Scan then return cachedPrice, cachedAction end

    local itemString = str_match(itemLink, "item[%-%d:]+")
    local quality, sellPrice, classID, equipLoc, subclassID, bindType =
        Measure("GetCachedItemInfo", GetCachedItemInfo, itemString)

    if Debug.enabled then
        Debug.Info("itemLink " .. itemLink)
        Debug.Info("classID " .. classID)
        Debug.Info("subclassID " .. subclassID)
        Debug.Info("equipLoc " .. equipLoc)
        Debug.Info("isRecipe " .. tostring(IsRecipe(classID)))
        Debug.Info("isBoP " .. tostring(IsBoP(bindType)))
        Debug.Info("isJewellery " .. tostring(IsJewellery(classID, subclassID, equipLoc)))
    end

    -- lockboxes are considered junk, so we need to ignore them by name
    -- same with pouchs (like Stuffed Deviate Scale Pouch)
    if classID == Constants.ItemClass.Miscellaneous and subclassID == Constants.ItemSubclass.Junk then
        if itemLink:find("Lockbox") or itemLink:find("Pouch") then
            Debug.Warn("CanBeOpened")
            return 0, Constants.ItemAction.CanBeOpened
        end
    end

    if quality == nil or classID == nil then
        return 0, Constants.ItemAction.Invalid
    end

    local isArmorOrWeapon = IsArmorOrWeapon(classID)
    local ignoreThreshold = not isArmorOrWeapon
    local sellPriceOrZero = sellPrice or 0

    local function cacheAndReturn(price, action)
        Debug.Warn("cacheAndReturn")
        local savePrice = price or 0
        SetCachedPrice(itemLink, savePrice, action)
        return savePrice, action
    end

    local function noCacheAndReturn(price, action)
        Debug.Warn("noCacheAndReturn")
        return price or 0, action
    end

    local saveAndReturn = cacheAndReturn

    -- marked as junk on scrap
    if ScrapIsJunk(itemLink) then
        Debug.Warn("Scrap.IsJunk")
        return cacheAndReturn(sellPriceOrZero, Constants.ItemAction.Sell)
    end

    -- profession tools, ignore them
    if IsWeaponTool(classID, subclassID) then
        Debug.Warn("Tool.NoValue")
        return cacheAndReturn(0, Constants.ItemAction.NoValue)
    end

    -- not a valid quality and not reagent, tradegoods or quest item
    if not IsQualityManaged(quality, classID) and not IsLowQAndWorthIt(quality, classID) then
        Debug.Warn("Quality.Sell")
        return cacheAndReturn(sellPriceOrZero, Constants.ItemAction.Sell)
    end

    local priceSource = GetPriceSource()
    local source = priceSources[priceSource] or priceSources[Constants.PriceSources.TradeSkillMaster]
    local isBoP = IsBoP(bindType)

    if isBoP and IsRecipe(classID) then
        Debug.Warn("Recipe")
        return cacheAndReturn(0, Constants.ItemAction.Recipe)
    end

    -- ignore the minimum thresholds
    if ignoreThreshold then
        local price = Measure("CalculatePrice.ExtApi.Reagent", source.getPrice, itemLink)
        if price and price > 0 then
            Debug.Warn("Ignore.Auction")
            return cacheAndReturn(price, Constants.ItemAction.Auction)
        end

        if sellPriceOrZero == 0 then
            Debug.Warn("Ignore.NoValue")
            return cacheAndReturn(0, Constants.ItemAction.NoValue)
        end

        Debug.Warn("Ignore.Sell")
        return cacheAndReturn(sellPriceOrZero, Constants.ItemAction.Sell)
    end

    -- force vendor price for items following the thresholds
    if GetForceVendorPrice() then
        Debug.Warn("ForceSell")
        return cacheAndReturn(sellPriceOrZero, Constants.ItemAction.ForceSell)
    end

    local forceDisenchant = GetForceUseDisenchantValueIndex(quality)
    local isDisenchantable = IsDisenchantable(quality, classID, equipLoc)
    local isUniqueAppearance = IsUniqueAppearance(itemLink)

    Debug.Info("IsUniqueAppearance " .. tostring(isUniqueAppearance))
    Debug.Info("IsDisenchantable " .. tostring(isDisenchantable))
    Debug.Info("GetForceUseDisenchantValueIndex " .. tostring(forceDisenchant))

    -- disenchant it?
    if isDisenchantable and (GetUseDisenchantValue() or forceDisenchant) then
        local priceOrZero = Measure("CalculatePrice.ExtApi.Disenchantable", source.getPrice, itemLink) or 0
        local disenPriceOrZero = Measure("CalculatePrice.ExtApi.Disenchant", source.getDisenchantPrice, itemLink) or 0

        Debug.Info("priceOrZero " .. tostring(priceOrZero))
        Debug.Info("disenPriceOrZero " .. tostring(disenPriceOrZero))
        Debug.Info("sellPriceOrZero " .. tostring(sellPriceOrZero))

        -- do not disenchant, above the threshold
        local aboveThreshold = false
        if priceOrZero > GetMinPrice(quality) then aboveThreshold = true end

        -- TSM needs to load the item info and can fail determining the disenchant value
        -- the first time you get an item, do not cache the price
        if disenPriceOrZero == 0 then
            saveAndReturn = noCacheAndReturn
        else
            -- unique appearance skips disenchantment
            if not isUniqueAppearance then
                if disenPriceOrZero > sellPriceOrZero and not aboveThreshold then
                    Debug.Warn("Disenchant")
                    return cacheAndReturn(disenPriceOrZero, Constants.ItemAction.Disenchant)
                elseif forceDisenchant and disenPriceOrZero > sellPriceOrZero then
                    Debug.Warn("Force.Disenchant")
                    return cacheAndReturn(disenPriceOrZero, Constants.ItemAction.Disenchant)
                end
            end
        end
    end

    -- BoP, sell it
    if isBoP then
        if sellPriceOrZero == 0 then
            Debug.Warn("BoP.NoValue")
            return saveAndReturn(0, Constants.ItemAction.NoValue)
        end

        Debug.Warn("BoP.Sell")
        return saveAndReturn(sellPriceOrZero, Constants.ItemAction.Sell)
    end

    -- force vendor price for jewellery
    if GetForceVendorJewellery() and IsJewellery(classID, subclassID, equipLoc) then
        Debug.Warn("SellJewellery")
        return saveAndReturn(sellPriceOrZero, Constants.ItemAction.SellJewellery)
    end

    -- get the price from the selected addon
    if not isDisenchantable or not forceDisenchant then
        local price = Measure("CalculatePrice.ExtApi.Normal", source.getPrice, itemLink)
        local icon = Constants.ItemAction.Auction

        if isUniqueAppearance then
            icon = Constants.ItemAction.AuctionUnique

            if GetAlwaysAuctionUniqueAppearances() then
                Debug.Warn("AuctionUnique")
                return saveAndReturn(price, Constants.ItemAction.AuctionUnique)
            end
        end

        if price and price >= GetMinPrice(quality) then
            Debug.Warn("NoUnique.Auction")
            return saveAndReturn(price, icon)
        end
    end

    if sellPriceOrZero == 0 then
        Debug.Warn("NoValue")
        return saveAndReturn(0, Constants.ItemAction.NoValue)
    end

    Debug.Warn("Sell")
    return saveAndReturn(sellPriceOrZero, Constants.ItemAction.Sell)
end

---@param lootString string
---@return string|nil
---@return number|nil
local function GetLinkAndQuantityLoot(lootString)
    for i = 1, patternsLength do
        local pattern = patternsSelf[i]
        local item, quantity = str_match(lootString, pattern)
        if item then
            return item, tonumber(quantity) or 1
        end
    end
end

---@param craftString string
---@return string|nil
local function GetLinkAndQuantityCraft(craftString)
    for i = 1, patternsCraftLength do
        local pattern = patternsCraft[i]
        local item = str_match(craftString, pattern)
        if item then return item end
    end
    return nil
end

---@param _ any
---@return boolean
local isSecretValue = issecretvalue or function(_) return false end

---@param receivedString string
---@return boolean
local function ReceivedMoney(receivedString)
    if isSecretValue(receivedString) then return false end
    local received = str_match(receivedString, Constants.PatternsReceived[1])
    return received ~= nil
end

---@param lootString string
---@param playerName2 string
local function ChatMsgLoot(_, _, lootString, _, _, _, playerName2)
    if IsInteractionPaused() then return end
    if isSecretValue(lootString) then return end
    if lootString == nil then return end
    if GetLinkAndQuantityCraft(lootString) then return end

    local playerNameFromPN2, _ = strsplit("-", playerName2, 2)
    if playerName ~= playerNameFromPN2 then return end

    local itemLink, quantity = GetLinkAndQuantityLoot(lootString)
    if itemLink == nil or itemLink:find("battlepet:") then return end

    local price, action = Measure("CalculatePrice", Core.CalculatePrice, itemLink)
    if action == Constants.ItemAction.Invalid then return end


    local totalPrice = price * quantity
    local itemID = Measure("GetCachedItemInfoFromHyperlink", GetCachedItemInfoFromHyperlink, itemLink)
    local i = LootedItemNew(NextLootEntryId(), itemID, itemLink, price, quantity, action)
    InsertLootedItem(i)
    AddItemsMoney(totalPrice)
    AddTotalMoney(totalPrice)
    -- only price of individual items, not groups (1xBismuth not 5xBismuth)
    SetPriciest(price, itemLink)
    Measure("UpdateLoot", UpdateLoot, i)
end

local function ChatMsgMoney_QuestTurnedIn()
    -- here we dont stop interaction, if we turn in a quest with a profession
    -- window opened, we want to register the money change
    local newMoney = GetMoney()
    local change = (newMoney - GetOldMoney())
    AddRawMoney(change)
    AddTotalMoney(change)
    SetOldMoney(newMoney)
    UpdateRawMoney()
end

---@param receivedString string
local function ChatMsgSystem(_, _, receivedString)
    if not ReceivedMoney(receivedString) then return end
    local newMoney = GetMoney()
    local change = (newMoney - GetOldMoney())
    AddRawMoney(change)
    AddTotalMoney(change)
    SetOldMoney(newMoney)
    UpdateRawMoney()
end

---@param interaction Enum.PlayerInteractionType
local function PInteractionManagerShow(_, _, interaction)
    -- keep counting items taken from the mailbox if the user wants them, the
    -- mailed money is still ignored because closing the mailbox resets OldMoney
    if interaction == Enum.PlayerInteractionType.MailInfo and GetIncludeMailboxLoot() then return end

    if Constants.RelevantInteractions[interaction] then
        SetInteractionPaused(true)
    end
end

---@param interaction Enum.PlayerInteractionType
local function PInteractionManagerHide(_, _, interaction)
    if Constants.RelevantInteractions[interaction] then
        SetInteractionPaused(false)
        SetOldMoney(GetMoney())
    end
end

---@param event WowEvent
function Core.OnEvent(_, event, ...)
    if event == Constants.Events.ChatMsgLoot then
        Measure(event, ChatMsgLoot, nil, event, ...)
    elseif event == Constants.Events.ChatMsgMoney or event == Constants.Events.QuestTurnedIn then
        Measure(event, ChatMsgMoney_QuestTurnedIn)
    elseif event == Constants.Events.ChatMsgSystem then
        Measure(event, ChatMsgSystem, nil, event, ...)
    elseif event == Constants.Events.PInteractionManagerShow then
        Measure(event, PInteractionManagerShow, nil, event, ...)
    elseif event == Constants.Events.PInteractionManagerHide then
        Measure(event, PInteractionManagerHide, nil, event, ...)
    end
end
