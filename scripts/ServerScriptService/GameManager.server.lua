--[[
    GameManager.server.lua
    Main server entry point for Nightfall.
    Wires all managers together, creates Remotes, starts the game.
    
    Manager order:
    1. GameConfig (sibling require)
    2. PlayerDataManager
    3. TimeManager (needs refs to ZombieManager, LootManager)
    4. LootManager
    5. ZombieManager
    6. CraftingManager
    7. ShopManager
    8. CombatManager
    9. BarricadeManager
    
    Place in ServerScriptService.
]]

local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

task.wait(0.5)

-- ============================================================
-- CREATE REMOTES FOLDER
-- ============================================================
local Remotes = Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = ReplicatedStorage

local function newRemote(name, className)
    local r = Instance.new(className)
    r.Name = name
    r.Parent = Remotes
    return r
end

-- Time / Phase
newRemote("PhaseUpdate", "RemoteEvent")
newRemote("WarningCountdown", "RemoteEvent")

-- Player stats
newRemote("InitPlayerData", "RemoteEvent")
newRemote("UpdateStats", "RemoteEvent")
newRemote("PlayerDied", "RemoteEvent")

-- Zombies
newRemote("ZombieSpawned", "RemoteEvent")
newRemote("ZombieHit", "RemoteEvent")       -- player hit zombie
newRemote("ZombieKilled", "RemoteEvent")

-- Loot
newRemote("LootSpawned", "RemoteEvent")
newRemote("LootDespawned", "RemoteEvent")
newRemote("LootResult", "RemoteEvent")
newRemote("LootDropped", "RemoteEvent")

-- Crafting
newRemote("CraftingComplete", "RemoteEvent")
newRemote("CraftRequest", "RemoteEvent")

-- Shop
newRemote("ShopConfig", "RemoteEvent")
newRemote("RequestPurchase", "RemoteEvent")
newRemote("PurchaseResult", "RemoteEvent")

-- Combat
newRemote("PlayerAttack", "RemoteEvent")    -- player attacks zombie

-- Barricades
newRemote("BarricadePlaced", "RemoteEvent")
newRemote("BarricadeDamaged", "RemoteEvent")
newRemote("BarricadeDestroyed", "RemoteEvent")
newRemote("BarricadePlace", "RemoteEvent")  -- player places barricade

-- Items
newRemote("UseItem", "RemoteEvent")
newRemote("DropItem", "RemoteEvent")

-- E-key container interaction (gameplay improvement)
newRemote("PlayerInteract", "RemoteEvent")

print("[GameManager] Remotes created")

-- ============================================================
-- COPY MODULES TO SERVERSTORAGE
-- ============================================================
local moduleNames = {
    "GameConfig",
    "PlayerDataManager",
    "TimeManager",
    "ZombieManager",
    "LootManager",
    "CraftingManager",
    "ShopManager",
    "CombatManager",
    "BarricadeManager",
}

for _, moduleName in ipairs(moduleNames) do
    local src = script:FindFirstChild(moduleName)
    if src then
        if not ServerStorage:FindFirstChild(moduleName) then
            local copy = src:Clone()
            copy.Parent = ServerStorage
            print("[GameManager] " .. moduleName .. " → ServerStorage")
        end
    else
        warn("[GameManager] Module not found: " .. moduleName)
    end
end

task.wait(0.5)

-- ============================================================
-- REQUIRE ALL MANAGERS
-- ============================================================
local GameConfig = require(ServerStorage:WaitForChild("GameConfig"))
local PlayerDataManager = require(ServerStorage:WaitForChild("PlayerDataManager"))
local LootManager = require(ServerStorage:WaitForChild("LootManager"))
local ZombieManager = require(ServerStorage:WaitForChild("ZombieManager"))
local TimeManager = require(ServerStorage:WaitForChild("TimeManager"))
local CraftingManager = require(ServerStorage:WaitForChild("CraftingManager"))
local ShopManager = require(ServerStorage:WaitForChild("ShopManager"))
local CombatManager = require(ServerStorage:WaitForChild("CombatManager"))
local BarricadeManager = require(ServerStorage:WaitForChild("BarricadeManager"))

CombatManager.init(Remotes)

print("[GameManager] All managers loaded")

-- ============================================================
-- WIRE REMOTE HANDLERS
-- ============================================================

-- PlayerAttack: player attacks a zombie
local PlayerAttack = Remotes:WaitForChild("PlayerAttack")
PlayerAttack.OnServerEvent:Connect(function(player, zombieName)
    CombatManager.attack(player, zombieName)
end)

-- CraftRequest
local CraftRequest = Remotes:WaitForChild("CraftRequest")
CraftRequest.OnServerEvent:Connect(function(player, recipeId)
    local ok, result = CraftingManager.craft(player, recipeId)
    local Remotes2 = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes2 then
        local CraftingComplete = Remotes2:FindFirstChild("CraftingComplete")
        if CraftingComplete then
            if not ok then
                CraftingComplete:FireClient(player, {
                    success = false,
                    reason = result,
                    recipeId = recipeId,
                })
            end
        end
    end
end)

-- UseItem: consume food/medicine
local UseItem = Remotes:WaitForChild("UseItem")
UseItem.OnServerEvent:Connect(function(player, slotIndex)
    local success, itemId, itemDef = PlayerDataManager.consumeItem(player, slotIndex)
    if not success then return end
    
    -- Broadcast stat update
    local Remotes2 = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes2 then
        local UpdateStats = Remotes2:FindFirstChild("UpdateStats")
        if UpdateStats then
            UpdateStats:FireClient(player, {
                health = PlayerDataManager.getHealth(player),
                hunger = PlayerDataManager.getHunger(player),
                thirst = PlayerDataManager.getThirst(player),
                source = "CONSUME",
            })
        end
    end
end)

-- DropItem
local DropItem = Remotes:WaitForChild("DropItem")
DropItem.OnServerEvent:Connect(function(player, slotIndex)
    PlayerDataManager.removeItemAtSlot(player, slotIndex)
end)

-- PlayerInteract: E-key proximity loot interaction (gameplay improvement)
local PlayerInteract = Remotes:WaitForChild("PlayerInteract")
PlayerInteract.OnServerEvent:Connect(function(player, locationName)
    if typeof(locationName) == "string" then
        LootManager.onPlayerInteract(player, locationName)
    end
end)

-- BarricadePlace: player places a barricade
local BarricadePlace = Remotes:WaitForChild("BarricadePlace")
BarricadePlace.OnServerEvent:Connect(function(player, barricadeItemId, position, facingAngle)
    local ok, result = BarricadeManager.place(player, barricadeItemId, position, facingAngle)
    if not ok then
        print("[BarricadeManager] Placement failed: " .. result)
    end
end)

-- ============================================================
-- CREATE WORKSPACE FOLDERS
-- ============================================================
for _, name in ipairs({ "Zombies", "LootContainers", "Barricades" }) do
    if not workspace:FindFirstChild(name) then
        local f = Instance.new("Folder")
        f.Name = name
        f.Parent = workspace
    end
end

print("[GameManager] Workspace folders ready")

-- ============================================================
-- STAT DRAIN LOOP (Hunger + Thirst + Starvation)
-- ============================================================
task.spawn(function()
    while true do
        task.wait(1)
        
        local P = GameConfig.PLAYER
        
        for _, player in ipairs(Players:GetPlayers()) do
            local hp = PlayerDataManager.getHealth(player)
            if hp <= 0 then continue end

            local h = PlayerDataManager.getHunger(player)
            local t = PlayerDataManager.getThirst(player)

            local newHunger = math.max(0, h - P.HUNGER_DRAIN_RATE)
            local newThirst = math.max(0, t - P.THIRST_DRAIN_RATE)
            PlayerDataManager.setHunger(player, newHunger)
            PlayerDataManager.setThirst(player, newThirst)

            local starveDmg = 0
            if newHunger < P.STARVATION_THRESHOLD then
                starveDmg = starveDmg + P.STARVATION_DRAIN
            end
            if newThirst < P.STARVATION_THRESHOLD then
                starveDmg = starveDmg + P.STARVATION_DRAIN
            end

            if starveDmg > 0 then
                local newHp = math.max(0, PlayerDataManager.getHealth(player) - starveDmg)
                PlayerDataManager.setHealth(player, newHp)
                
                local Remotes2 = ReplicatedStorage:FindFirstChild("Remotes")
                if Remotes2 then
                    local UpdateStats = Remotes2:FindFirstChild("UpdateStats")
                    if UpdateStats then
                        UpdateStats:FireClient(player, {
                            health = newHp,
                            hunger = newHunger,
                            thirst = newThirst,
                            source = "STARVATION",
                        })
                    end
                    if newHp <= 0 then
                        PlayerDataManager.onPlayerDeath(player)
                        local PlayerDied = Remotes2:FindFirstChild("PlayerDied")
                        if PlayerDied then
                            PlayerDied:FireClient(player, {
                                hasReviveToken = PlayerDataManager.hasReviveToken(player),
                            })
                        end
                    end
                end
            end
        end
    end
end)

-- ============================================================
-- CONNECT MANAGER REFS + START
-- ============================================================
TimeManager.setReferences(ZombieManager, LootManager)

-- Give starting items based on owned game passes
Players.PlayerAdded:Connect(function(player)
    task.wait(1)
    
    local passesToCheck = { "SURVIVOR_PACK", "MEDIC_BUNDLE" }
    for _, passId in ipairs(passesToCheck) do
        if PlayerDataManager.hasGamePass(player, passId) then
            local passInfo = GameConfig.GAME_PASSES[passId]
            if passInfo and passInfo.items then
                for _, item in ipairs(passInfo.items) do
                    PlayerDataManager.grantItem(player, item.itemId, item.count)
                end
            end
        end
    end
end)

TimeManager.start()

print("=== NIGHTFALL v2.0 — Combat + Barricades initialized ===")
