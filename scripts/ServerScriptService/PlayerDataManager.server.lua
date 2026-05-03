--[[
    PlayerDataManager.server.lua
    Handles all player data: health, hunger, thirst, inventory, stats.
    Uses DataStoreService for persistence (ProfileService pattern).
    Server-authoritative — clients never send direct stat changes.

    Place in ServerScriptService.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

local GameConfig = require(script.Parent.GameConfig)

local DATA_STORE_NAME = "NightfallPlayerData_v1"
local AutoSaveInterval = 60 -- seconds

-- ============================================================
-- IN-MEMORY CACHE
-- ============================================================
local PlayerCache = {} -- userId -> PlayerData

-- ============================================================
-- TYPES (Luau syntax for clarity)
-- ============================================================
--[[
PlayerData = {
    health: number,
    hunger: number,
    thirst: number,
    inventory: { ItemEntry },
    equippedWeapon: string?,
    nightsSurvived: number,
    totalZombiesKilled: number,
    totalLootCollected: number,
    ownedGamePasses: { [string]: boolean },
    hasReviveToken: boolean,
    lastSaveTime: number,
}

ItemEntry = {
    itemId: string,
    count: number,
}
]]

-- ============================================================
-- INVENTORY HELPERS
-- ============================================================
local function getMaxSlots(player)
    local data = PlayerCache[player.UserId]
    if not data then return GameConfig.PLAYER.BASE_INVENTORY_SLOTS end

    local extra = data.ownedGamePasses["EXPANDED_BACKPACK"] and GameConfig.PLAYER.GAMEPASS_EXTRA_SLOTS or 0
    return GameConfig.PLAYER.BASE_INVENTORY_SLOTS + extra
end

local function findStackSlot(player, itemId)
    local data = PlayerCache[player.UserId]
    if not data then return nil end

    for i, entry in ipairs(data.inventory) do
        if entry.itemId == itemId then
            local itemDef = GameConfig.ITEMS[itemId]
            if itemDef and itemDef.stackable then
                return i
            end
        end
    end
    return nil
end

local function findEmptySlot(player)
    local data = PlayerCache[player.UserId]
    if not data then return nil end

    for i = 1, getMaxSlots(player) do
        if not data.inventory[i] then
            return i
        end
    end
    return nil
end

-- ============================================================
-- PUBLIC API
-- ============================================================
local PlayerDataManager = {}

function PlayerDataManager.getData(player)
    return PlayerCache[player.UserId]
end

function PlayerDataManager.getStats(player)
    local data = PlayerCache[player.UserId]
    if not data then return nil end
    return {
        health = data.health,
        hunger = data.hunger,
        thirst = data.thirst,
        nightsSurvived = data.nightsSurvived,
        totalZombiesKilled = data.totalZombiesKilled,
        totalLootCollected = data.totalLootCollected,
        maxSlots = getMaxSlots(player),
    }
end

function PlayerDataManager.getInventory(player)
    local data = PlayerCache[player.UserId]
    return data and data.inventory or {}
end

function PlayerDataManager.hasItem(player, itemId)
    local data = PlayerCache[player.UserId]
    if not data then return false end
    for _, entry in ipairs(data.inventory) do
        if entry.itemId == itemId then return true end
    end
    return false
end

function PlayerDataManager.countItem(player, itemId)
    local data = PlayerCache[player.UserId]
    if not data then return 0 end
    local total = 0
    for _, entry in ipairs(data.inventory) do
        if entry.itemId == itemId then
            total = total + entry.count
        end
    end
    return total
end

function PlayerDataManager.hasGamePass(player, passId)
    local data = PlayerCache[player.UserId]
    return data and data.ownedGamePasses[passId] or false
end

function PlayerDataManager.hasReviveToken(player)
    local data = PlayerCache[player.UserId]
    return data and data.hasReviveToken or false
end

function PlayerDataManager.useReviveToken(player)
    local data = PlayerCache[player.UserId]
    if not data or not data.hasReviveToken then return false end
    data.hasReviveToken = false
    return true
end

function PlayerDataManager.grantReviveToken(player)
    local data = PlayerCache[player.UserId]
    if data then data.hasReviveToken = true end
end

function PlayerDataManager.grantGamePass(player, passId)
    local data = PlayerCache[player.UserId]
    if data then data.ownedGamePasses[passId] = true end
end

function PlayerDataManager.grantItem(player, itemId, count)
    count = count or 1
    local data = PlayerCache[player.UserId]
    if not data then return false, "NO_DATA" end

    local itemDef = GameConfig.ITEMS[itemId]
    if not itemDef then return false, "INVALID_ITEM" end

    local slots = getMaxSlots(player)
    local currentCount = #data.inventory

    -- Try to stack first
    if itemDef.stackable then
        local stackSlot = findStackSlot(player, itemId)
        if stackSlot then
            data.inventory[stackSlot].count = data.inventory[stackSlot].count + count
            data.totalLootCollected = data.totalLootCollected + count
            return true
        end
    end

    -- Find empty slot
    if currentCount >= slots then
        return false, "INVENTORY_FULL"
    end

    table.insert(data.inventory, { itemId = itemId, count = count })
    data.totalLootCollected = data.totalLootCollected + count
    return true
end

function PlayerDataManager.removeItem(player, itemId, count)
    count = count or 1
    local data = PlayerCache[player.UserId]
    if not data then return false end

    for i = #data.inventory, 1, -1 do
        if data.inventory[i].itemId == itemId then
            if data.inventory[i].count <= count then
                table.remove(data.inventory, i)
            else
                data.inventory[i].count = data.inventory[i].count - count
            end
            return true
        end
    end
    return false
end

function PlayerDataManager.removeItemAtSlot(player, slotIndex)
    local data = PlayerCache[player.UserId]
    if not data or not data.inventory[slotIndex] then return nil end
    local entry = data.inventory[slotIndex]
    table.remove(data.inventory, slotIndex)
    return entry.itemId
end

function PlayerDataManager.hasIngredients(player, recipe)
    local data = PlayerCache[player.UserId]
    if not data then return false end

    for _, need in ipairs(recipe.ingredients) do
        local have = 0
        for _, entry in ipairs(data.inventory) do
            if entry.itemId == need.itemId then
                have = have + entry.count
            end
        end
        if have < need.count then return false end
    end
    return true
end

function PlayerDataManager.consumeIngredients(player, recipe)
    local data = PlayerCache[player.UserId]
    if not data then return false end

    for _, need in ipairs(recipe.ingredients) do
        local remaining = need.count
        for i = #data.inventory, 1, -1 do
            if data.inventory[i].itemId == need.itemId then
                local take = math.min(remaining, data.inventory[i].count)
                data.inventory[i].count = data.inventory[i].count - take
                remaining = remaining - take
                if data.inventory[i].count <= 0 then
                    table.remove(data.inventory, i)
                end
                if remaining <= 0 then break end
            end
        end
    end
    return true
end

function PlayerDataManager.giveCraftingResult(player, result)
    for i = 1, result.count do
        local ok = PlayerDataManager.grantItem(player, result.itemId, 1)
        if not ok then return false end
    end
    return true
end

-- ============================================================
-- STAT MODIFIERS
-- ============================================================
function PlayerDataManager.setHealth(player, amount)
    local data = PlayerCache[player.UserId]
    if data then data.health = math.clamp(amount, 0, GameConfig.PLAYER.MAX_HEALTH) end
end

function PlayerDataManager.getHealth(player)
    local data = PlayerCache[player.UserId]
    return data and data.health or GameConfig.PLAYER.MAX_HEALTH
end

function PlayerDataManager.modifyHealth(player, delta)
    local data = PlayerCache[player.UserId]
    if data then
        data.health = math.clamp(data.health + delta, 0, GameConfig.PLAYER.MAX_HEALTH)
        return data.health
    end
    return 0
end

function PlayerDataManager.setHunger(player, amount)
    local data = PlayerCache[player.UserId]
    if data then data.hunger = math.clamp(amount, 0, GameConfig.PLAYER.MAX_HUNGER) end
end

function PlayerDataManager.getHunger(player)
    local data = PlayerCache[player.UserId]
    return data and data.hunger or GameConfig.PLAYER.MAX_HUNGER
end

function PlayerDataManager.modifyHunger(player, delta)
    local data = PlayerCache[player.UserId]
    if data then
        data.hunger = math.clamp(data.hunger + delta, 0, GameConfig.PLAYER.MAX_HUNGER)
        return data.hunger
    end
    return 0
end

function PlayerDataManager.setThirst(player, amount)
    local data = PlayerCache[player.UserId]
    if data then data.thirst = math.clamp(amount, 0, GameConfig.PLAYER.MAX_THIRST) end
end

function PlayerDataManager.getThirst(player)
    local data = PlayerCache[player.UserId]
    return data and data.thirst or GameConfig.PLAYER.MAX_THIRST
end

function PlayerDataManager.modifyThirst(player, delta)
    local data = PlayerCache[player.UserId]
    if data then
        data.thirst = math.clamp(data.thirst + delta, 0, GameConfig.PLAYER.MAX_THIRST)
        return data.thirst
    end
    return 0
end

function PlayerDataManager.incrementNightsSurvived(player)
    local data = PlayerCache[player.UserId]
    if data then data.nightsSurvived = data.nightsSurvived + 1 end
end

function PlayerDataManager.incrementZombiesKilled(player)
    local data = PlayerCache[player.UserId]
    if data then data.totalZombiesKilled = data.totalZombiesKilled + 1 end
end

-- ============================================================
-- CONSUMABLES (food, medicine, etc.)
-- ============================================================
function PlayerDataManager.consumeItem(player, slotIndex)
    local data = PlayerCache[player.UserId]
    if not data or not data.inventory[slotIndex] then return false, "INVALID_SLOT" end

    local itemId = data.inventory[slotIndex].itemId
    local itemDef = GameConfig.ITEMS[itemId]
    if not itemDef then return false, "INVALID_ITEM" end

    -- Remove from inventory
    table.remove(data.inventory, slotIndex)

    -- Apply effects
    if itemDef.hungerRestore > 0 then
        data.hunger = math.clamp(data.hunger + itemDef.hungerRestore, 0, GameConfig.PLAYER.MAX_HUNGER)
    end
    if itemDef.thirstRestore > 0 then
        data.thirst = math.clamp(data.thirst + itemDef.thirstRestore, 0, GameConfig.PLAYER.MAX_THIRST)
    end
    if itemDef.healthRestore > 0 then
        if itemDef.healDuration and itemDef.healDuration > 0 then
            -- Gradual heal (bandage)
            task.spawn(function()
                local steps = itemDef.healDuration / 2
                local healPerStep = itemDef.healthRestore / steps
                for _ = 1, steps do
                    task.wait(2)
                    if player and player.Parent and data then
                        data.health = math.clamp(data.health + healPerStep, 0, GameConfig.PLAYER.MAX_HEALTH)
                    end
                end
            end)
        else
            -- Instant heal (painkillers, first aid kit)
            data.health = math.clamp(data.health + itemDef.healthRestore, 0, GameConfig.PLAYER.MAX_HEALTH)
        end
    end

    return true, itemId, itemDef
end

-- ============================================================
-- DEATH & RESPAWN
-- ============================================================
function PlayerDataManager.onPlayerDeath(player)
    local data = PlayerCache[player.UserId]
    if not data then return end

    -- Clear inventory on death (unless they have revive token)
    if not data.hasReviveToken then
        data.inventory = {}
    end

    data.health = 0
end

function PlayerDataManager.respawnAtDawn(player)
    local data = PlayerCache[player.UserId]
    if not data then return end

    -- Revive token consumed automatically if used
    data.health = GameConfig.PLAYER.MAX_HEALTH * GameConfig.PLAYER.RESPAWN_HEAL_PERCENT
    data.hunger = GameConfig.PLAYER.MAX_HUNGER * 0.5
    data.thirst = GameConfig.PLAYER.MAX_THIRST * 0.5

    -- Keep inventory if had revive token, otherwise cleared already
end

-- ============================================================
-- DATA LOADING & SAVING
-- ============================================================
local PlayerDataStore = nil

local function createEmptyData()
    return {
        health = GameConfig.PLAYER.MAX_HEALTH,
        hunger = GameConfig.PLAYER.MAX_HUNGER,
        thirst = GameConfig.PLAYER.MAX_THIRST,
        inventory = {},
        equippedWeapon = nil,
        nightsSurvived = 0,
        totalZombiesKilled = 0,
        totalLootCollected = 0,
        ownedGamePasses = {},
        hasReviveToken = false,
        lastSaveTime = os.time(),
    }
end

local function savePlayerData(userId)
    local data = PlayerCache[userId]
    if not data then return end

    local success, err = pcall(function()
        PlayerDataStore:SetAsync(userId, {
            health = data.health,
            hunger = data.hunger,
            thirst = data.thirst,
            inventory = data.inventory,
            equippedWeapon = data.equippedWeapon,
            nightsSurvived = data.nightsSurvived,
            totalZombiesKilled = data.totalZombiesKilled,
            totalLootCollected = data.totalLootCollected,
            ownedGamePasses = data.ownedGamePasses,
            hasReviveToken = data.hasReviveToken,
        })
    end)

    if not success then
        warn("[PlayerDataManager] Failed to save data for " .. tostring(userId) .. ": " .. tostring(err))
    end

    data.lastSaveTime = os.time()
end

local function loadPlayerData(userId)
    local success, data = pcall(function()
        return PlayerDataStore:GetAsync(userId)
    end)

    if success and data then
        return {
            health = data.health or GameConfig.PLAYER.MAX_HEALTH,
            hunger = data.hunger or GameConfig.PLAYER.MAX_HUNGER,
            thirst = data.thirst or GameConfig.PLAYER.MAX_THIRST,
            inventory = data.inventory or {},
            equippedWeapon = data.equippedWeapon,
            nightsSurvived = data.nightsSurvived or 0,
            totalZombiesKilled = data.totalZombiesKilled or 0,
            totalLootCollected = data.totalLootCollected or 0,
            ownedGamePasses = data.ownedGamePasses or {},
            hasReviveToken = data.hasReviveToken or false,
            lastSaveTime = os.time(),
        }
    else
        return createEmptyData()
    end
end

-- ============================================================
-- PLAYER LIFECYCLE
-- ============================================================
local function onPlayerAdded(player)
    local userId = player.UserId

    -- Load or create player data
    pcall(function()
        PlayerDataStore = DataStoreService:GetDataStore(DATA_STORE_NAME)
    end)

    local data = loadPlayerData(userId)
    PlayerCache[userId] = data

    -- Notify client of initial data
    local Remotes = game.ReplicatedStorage:WaitForChild("Remotes")
    local InitPlayerData = Remotes:WaitForChild("InitPlayerData")
    InitPlayerData:FireClient(player, {
        health = data.health,
        hunger = data.hunger,
        thirst = data.thirst,
        inventory = data.inventory,
        maxSlots = getMaxSlots(player),
        nightsSurvived = data.nightsSurvived,
    })

    print("[PlayerDataManager] Loaded data for " .. player.Name)
end

local function onPlayerRemoving(player)
    local userId = player.UserId
    if PlayerCache[userId] then
        savePlayerData(userId)
        PlayerCache[userId] = nil
    end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)

-- Preload existing players (Studio testing)
for _, player in ipairs(Players:GetPlayers()) do
    task.spawn(onPlayerAdded, player)
end

-- Auto-save loop
task.spawn(function()
    while true do
        task.wait(AutoSaveInterval)
        for userId, _ in pairs(PlayerCache) do
            task.spawn(savePlayerData, userId)
        end
    end
end)

print("[PlayerDataManager] Initialized")
return PlayerDataManager
