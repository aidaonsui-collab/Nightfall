--[[
    ShopManager.server.lua
    Handles GamePass purchases and DevProduct purchases via MarketplaceService.
    All purchases are verified server-side via ownership checks and receipt processing.
    
    Place in ServerScriptService.
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(script.Parent.GameConfig)

local GAME_PASSES = GameConfig.GAME_PASSES
local DEV_PRODUCTS = GameConfig.DEV_PRODUCTS
local GAME_PASS_IDS = GameConfig.GAME_PASS_IDS
local DEV_PRODUCT_IDS = GameConfig.DEV_PRODUCT_IDS

local ShopManager = {}

-- ============================================================
-- HELPERS
-- ============================================================
local function getPlayerDataManager()
    local pdm = ServerStorage:FindFirstChild("PlayerDataManager")
    return pdm and require(pdm) or nil
end

local function userOwnsGamePass(userId, passId)
    local realId = GAME_PASS_IDS[passId] or 0
    if realId == 0 then return false end -- not configured
    
    local success, result = pcall(function()
        return MarketplaceService:UserOwnsGamePassAsync(userId, realId)
    end)
    return success and result
end

local function hasGamePass(player, passId)
    local pdm = getPlayerDataManager()
    return pdm and pdm.hasGamePass(player, passId)
end

-- ============================================================
-- GAME PASS HANDLERS
-- ============================================================
local function onGamePassPurchaseRequested(player, passId)
    local passInfo = GAME_PASSES[passId]
    if not passInfo then
        return false, "UNKNOWN_PASS"
    end

    local pdm = getPlayerDataManager()
    if not pdm then return false, "DATA_ERROR" end

    local realId = GAME_PASS_IDS[passId] or 0
    
    if realId == 0 then
        -- Dev/test mode: auto-grant without real purchase
        pdm.grantGamePass(player, passId)
        
        -- Also grant starting items if the pass includes them
        if passInfo.items then
            for _, item in ipairs(passInfo.items) do
                pdm.grantItem(player, item.itemId, item.count)
            end
        end
        
        return true, "DEV_MODE_GRANTED"
    end

    -- Verify ownership via Roblox
    if userOwnsGamePass(player.UserId, passId) then
        pdm.grantGamePass(player, passId)
        
        if passInfo.items then
            for _, item in ipairs(passInfo.items) do
                pdm.grantItem(player, item.itemId, item.count)
            end
        end
        
        return true, "GRANTED"
    else
        return false, "NOT_OWNED"
    end
end

-- ============================================================
-- DEV PRODUCT HANDLERS
-- ============================================================
local function promptDevProduct(player, productId)
    local realId = DEV_PRODUCT_IDS[productId] or 0
    if realId == 0 then return false end
    
    pcall(function()
        MarketplaceService:PromptProductPurchase(player, realId)
    end)
    return true
end

local function fulfillDevProduct(player, productId)
    local pdm = getPlayerDataManager()
    if not pdm then return false end

    local product = DEV_PRODUCTS[productId]
    if not product then return false end

    if product.type == "INSTANT_USE" then
        -- Full heal
        if product.effect and product.effect.healthRestore then
            pdm.setHealth(player, product.effect.healthRestore)
        end
        if product.effect and product.effect.hungerRestore then
            pdm.setHunger(player, pdm.getHunger(player) + product.effect.hungerRestore)
        end
        if product.effect and product.effect.thirstRestore then
            pdm.setThirst(player, pdm.getThirst(player) + product.effect.thirstRestore)
        end
        return true, "APPLIED"
        
    elseif product.type == "LOOT_BOX" then
        -- Give random items from the product's item list
        if product.items then
            local results = {}
            for _, itemDef in ipairs(product.items) do
                local ok = pdm.grantItem(player, itemDef.itemId, itemDef.count)
                if ok then
                    table.insert(results, itemDef.itemId)
                end
            end
            return true, results
        end
        return false, "NO_ITEMS"
        
    elseif product.type == "REVIVE_TOKEN" then
        pdm.grantReviveToken(player)
        return true, "GRANTED"
    end

    return false, "UNKNOWN_TYPE"
end

-- ============================================================
-- PROCESS RECEIPT (called by Roblox after DevProduct purchase)
-- ============================================================
MarketplaceService.PromptProductPurchaseFinished:Connect(function(player, productId, purchaseWasCompleted)
    -- This event fires when the purchase prompt closes
    -- Actual fulfillment happens in ProcessReceipt
end)

MarketplaceService.ProcessReceipt:Connect(function(receiptInfo)
    local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
    if not player then
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end

    -- Find which product this receipt belongs to
    local productId = nil
    local productConfig = nil
    
    for id, realId in pairs(DEV_PRODUCT_IDS) do
        if realId == receiptInfo.ProductId then
            productId = id
            productConfig = DEV_PRODUCTS[id]
            break
        end
    end

    if productId and productConfig then
        local ok, result = fulfillDevProduct(player, productId)
        if ok then
            return Enum.ProductPurchaseDecision.PurchaseGranted
        end
    end

    return Enum.ProductPurchaseDecision.NotProcessedYet
end)

-- ============================================================
-- REMOTE EVENT HANDLERS
-- ============================================================
local function setupRemoteHandlers()
    local Remotes = ReplicatedStorage:WaitForChild("Remotes")
    
    local RequestPurchase = Remotes:WaitForChild("RequestPurchase")
    RequestPurchase.OnServerEvent:Connect(function(player, purchaseType, id)
        if purchaseType == "GAME_PASS" then
            local ok, msg = onGamePassPurchaseRequested(player, id)
            local PurchaseResult = Remotes:FindFirstChild("PurchaseResult")
            if PurchaseResult then
                PurchaseResult:FireClient(player, {
                    success = ok,
                    purchaseType = "GAME_PASS",
                    id = id,
                    message = msg,
                })
            end
        elseif purchaseType == "DEV_PRODUCT" then
            local product = DEV_PRODUCTS[id]
            local realId = DEV_PRODUCT_IDS[id] or 0
            
            if realId == 0 then
                -- Dev mode: instant fulfill without real purchase
                fulfillDevProduct(player, id)
                local PurchaseResult = Remotes:FindFirstChild("PurchaseResult")
                if PurchaseResult then
                    PurchaseResult:FireClient(player, {
                        success = true,
                        purchaseType = "DEV_PRODUCT",
                        id = id,
                        message = "DEV_MODE",
                    })
                end
            else
                -- Real purchase: prompt the player
                promptDevProduct(player, id)
            end
        end
    end)
    
    -- Send shop config to player on join
    local function onPlayerAdded(player)
        local Remotes2 = ReplicatedStorage:FindFirstChild("Remotes")
        local ShopConfig = Remotes2 and Remotes2:FindFirstChild("ShopConfig")
        if ShopConfig then
            ShopConfig:FireClient(player, {
                gamePasses = GAME_PASSES,
                devProducts = DEV_PRODUCTS,
                passIds = GAME_PASS_IDS,
                productIds = DEV_PRODUCT_IDS,
            })
        end
    end
    
    Players.PlayerAdded:Connect(onPlayerAdded)
end

task.spawn(setupRemoteHandlers)
print("[ShopManager] Initialized")

return ShopManager
