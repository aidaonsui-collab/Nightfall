--[[
    LootManager.server.lua
    Handles loot spawning at container locations, interaction, and collection.
    Loot appears during day only. Containers glow and are clickable.
    
    Loot tables are location-specific (HOUSE, PHARMACY, SUPERMARKET, etc.)
    Place in ServerScriptService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(script.Parent.GameConfig)

-- State
local activeLoot = {}     -- array of {container, itemId, locationName}
local lootCooldowns = {}  -- playerUserId -> lastInteractionTime

-- Remotes
local Remotes = nil

-- Loot spawn locations (world positions with location type)
local LOOT_LOCATIONS = {
    { name = "SafeHouse_Crate1", pos = Vector3.new(5, 1, 5), locationType = "SAFEHOUSE" },
    { name = "House1_LivingRoom", pos = Vector3.new(-40, 1, 20), locationType = "HOUSE" },
    { name = "House2_Bedroom", pos = Vector3.new(-30, 1, -50), locationType = "HOUSE" },
    { name = "House3_Kitchen", pos = Vector3.new(50, 1, -40), locationType = "HOUSE" },
    { name = "House4_Garage", pos = Vector3.new(80, 1, 10), locationType = "HOUSE" },
    { name = "Pharmacy_Counter", pos = Vector3.new(-70, 1, 0), locationType = "PHARMACY" },
    { name = "Pharmacy_Shelf1", pos = Vector3.new(-75, 1, 5), locationType = "PHARMACY" },
    { name = "Supermarket_Shelf1", pos = Vector3.new(20, 1, -80), locationType = "SUPERMARKET" },
    { name = "Supermarket_Shelf2", pos = Vector3.new(25, 1, -85), locationType = "SUPERMARKET" },
    { name = "Supermarket_Crate", pos = Vector3.new(30, 1, -75), locationType = "SUPERMARKET" },
    { name = "GasStation_Shelf", pos = Vector3.new(70, 1, 30), locationType = "GAS_STATION" },
    { name = "GasStation_Car1", pos = Vector3.new(75, 1, 35), locationType = "CAR" },
    { name = "GasStation_Car2", pos = Vector3.new(80, 1, 38), locationType = "CAR" },
    { name = "Street_Car3", pos = Vector3.new(0, 1, 60), locationType = "CAR" },
}

-- ============================================================
-- WEIGHTED RANDOM SELECTION
-- ============================================================
local function weightedRandomSelect(locationType)
    local table = GameConfig.LOOT_TABLES[locationType]
    if not table then
        table = GameConfig.LOOT_TABLES.HOUSE -- fallback
    end

    local totalWeight = table._totalWeight or 0
    if totalWeight == 0 then return "BANDAGE" end

    local roll = math.random() * totalWeight
    local cumulative = 0

    for _, entry in ipairs(table) do
        cumulative = cumulative + entry.weight
        if roll <= cumulative then
            return entry.itemId
        end
    end

    return "BANDAGE" -- fallback
end

-- ============================================================
-- TERRAIN HEIGHT DETECTION (BUG-3 fix)
-- ============================================================
local function getGroundY(xzPos)
    -- Cast a ray downward from high above to find terrain/part surface
    local rayOrigin = Vector3.new(xzPos.X, 200, xzPos.Z)
    local rayDir = Vector3.new(0, -300, 0)
    local raycastParams = RaycastParams.new()
    raycastParams.FilterType = Enum.RaycastFilterType.Exclude
    -- Exclude any previously spawned loot containers
    local lootFolder = workspace:FindFirstChild("LootContainers")
    if lootFolder then
        raycastParams.FilterDescendantsInstances = {lootFolder}
    end
    local result = workspace:Raycast(rayOrigin, rayDir, raycastParams)
    if result then
        return result.Position.Y
    end
    return 1  -- fallback if no terrain found
end

-- ============================================================
-- LOOT CONTAINER FACTORY
-- ============================================================
local function createLootContainer(spawnData)
    -- BUG-3 fix: detect actual terrain height instead of using hardcoded Y=1
    local groundY = getGroundY(spawnData.pos)
    local spawnPos = Vector3.new(spawnData.pos.X, groundY + 1, spawnData.pos.Z)

    -- Create interactive container part
    local container = Instance.new("Part")
    container.Name = "LootContainer"
    container.Size = Vector3.new(3, 2, 3)
    container.Position = spawnPos
    container.Anchored = true
    container.CanCollide = true
    container.Transparency = 0.3
    container.Color = Color3.fromRGB(90, 70, 50)
    container.Material = Enum.Material.Wood
    
    -- Glow to make it visible
    local light = Instance.new("PointLight")
    light.Color = Color3.fromRGB(255, 200, 80)
    light.Brightness = 1.5
    light.Range = 10
    light.Parent = container

    -- Billboard label
    local billboard = Instance.new("BillboardGui")
    billboard.Size = UDim2.new(0, 120, 0, 40)
    billboard.StudsOffset = Vector3.new(0, 4, 0)
    billboard.AlwaysOnTop = true
    billboard.Parent = container

    -- BUG-5 improvement: vary label and color by location type
    local LABEL_BY_TYPE = {
        PHARMACY   = { text = "MEDIC",  bg = Color3.fromRGB(20, 50, 40),  fg = Color3.fromRGB(80, 255, 180) },
        GAS_STATION= { text = "LOOT",   bg = Color3.fromRGB(40, 35, 10),  fg = Color3.fromRGB(255, 200, 80) },
        CAR        = { text = "LOOT",   bg = Color3.fromRGB(30, 30, 30),  fg = Color3.fromRGB(200, 200, 200) },
        SAFEHOUSE  = { text = "SUPPLY", bg = Color3.fromRGB(20, 30, 50),  fg = Color3.fromRGB(120, 180, 255) },
        SUPERMARKET= { text = "FOOD",   bg = Color3.fromRGB(30, 40, 20),  fg = Color3.fromRGB(150, 255, 100) },
    }
    local labelConfig = LABEL_BY_TYPE[spawnData.locationType] or { text = "SEARCH", bg = Color3.fromRGB(40, 30, 20), fg = Color3.fromRGB(255, 220, 120) }

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundColor3 = labelConfig.bg
    label.BackgroundTransparency = 0.3
    label.TextColor3 = labelConfig.fg
    label.Text = labelConfig.text
    label.TextScaled = true
    label.Font = Enum.Font.GothamBold
    label.Parent = billboard

    -- Click detector
    local clickDetector = Instance.new("ClickDetector")
    clickDetector.MaxActivationDistance = 12
    clickDetector.CursorIcon = "rbxassetid://6425772480"
    clickDetector.Parent = container

    -- Generate random item
    local itemId = weightedRandomSelect(spawnData.locationType)

    container:SetAttribute("LocationName", spawnData.name)
    container:SetAttribute("LocationType", spawnData.locationType)
    container:SetAttribute("ItemId", itemId)
    container:SetAttribute("HasLoot", true)

    -- Click handler
    clickDetector.MouseClick:Connect(function(player)
        if player and player:IsA("Player") then
            LootManager.onPlayerInteract(player, spawnData.name)
        end
    end)

    container.Parent = workspace:FindFirstChild("LootContainers") or workspace.LootContainers

    local lootEntry = {
        container = container,
        itemId = itemId,
        locationName = spawnData.name,
        locationType = spawnData.locationType,
    }

    table.insert(activeLoot, lootEntry)

    -- Notify clients
    if Remotes then
        local LootSpawned = Remotes:FindFirstChild("LootSpawned")
        if LootSpawned then
            LootSpawned:FireAllClients(spawnData.name, spawnData.pos)
        end
    end

    return lootEntry
end

-- ============================================================
-- LOOT MANAGER API
-- ============================================================
local LootManager = {}

function LootManager.startDayLoot()
    -- Ensure folder exists
    if not workspace:FindFirstChild("LootContainers") then
        local folder = Instance.new("Folder")
        folder.Name = "LootContainers"
        folder.Parent = workspace
    end

    -- Spawn loot at all locations
    local spawned = 0
    for _, spawnData in ipairs(LOOT_LOCATIONS) do
        if spawned >= GameConfig.LOOT and GameConfig.LOOT then
            --[[ no limit in new config ]]
        end
        createLootContainer(spawnData)
        spawned = spawned + 1
    end

    print("[LootManager] Day loot spawned: " .. spawned .. " containers")
end

function LootManager.despawnAllLoot()
    for _, lootEntry in ipairs(activeLoot) do
        local container = lootEntry.container
        if container and container.Parent then
            -- Animate fade out
            if Remotes then
                local LootDespawned = Remotes:FindFirstChild("LootDespawned")
                if LootDespawned then
                    LootDespawned:FireAllClients(lootEntry.locationName)
                end
            end
            container:Destroy()
        end
    end
    activeLoot = {}
    print("[LootManager] All loot despawned")
end

function LootManager.startNightLoot()
    -- Minimal loot at night — runners occasionally drop items
    -- No container spawning, just the drop mechanic
end

function LootManager.onPlayerInteract(player, locationName)
    local userId = player.UserId
    local now = os.clock()

    -- Rate limit (1 interaction per second)
    local lastInteraction = lootCooldowns[userId] or 0
    if now - lastInteraction < 1 then return end
    lootCooldowns[userId] = now

    -- Find the loot entry
    local lootEntry = nil
    for _, entry in ipairs(activeLoot) do
        if entry.locationName == locationName then
            lootEntry = entry
            break
        end
    end

    if not lootEntry or not lootEntry.container or not lootEntry.container.Parent then
        return
    end

    if not lootEntry.container:GetAttribute("HasLoot") then
        return -- already looted
    end

    -- Check player inventory space
    local PlayerDataManager = nil
    local pdm = ServerStorage:FindFirstChild("PlayerDataManager")
    if pdm then PlayerDataManager = require(pdm) end

    if not PlayerDataManager then return end

    -- Check for Double Resources game pass
    local lootBonus = PlayerDataManager.hasGamePass(player, "DOUBLE_RESOURCES") and 0.50 or 0

    -- Give the item
    local itemId = lootEntry.itemId
    local success = PlayerDataManager.grantItem(player, itemId, 1)
    
    if not success then
        -- Notify client: inventory full
        if Remotes then
            local LootResult = Remotes:FindFirstChild("LootResult")
            if LootResult then
                LootResult:FireClient(player, {
                    success = false,
                    reason = "INVENTORY_FULL",
                })
            end
        end
        return
    end

    -- Mark container as looted
    lootEntry.container:SetAttribute("HasLoot", false)
    lootEntry.container.Transparency = 0.8
    local light = lootEntry.container:FindFirstChildOfClass("PointLight")
    if light then light:Destroy() end

    -- Notify client of success
    local itemDef = GameConfig.ITEMS[itemId]
    if Remotes then
        local LootResult = Remotes:FindFirstChild("LootResult")
        if LootResult then
            LootResult:FireClient(player, {
                success = true,
                itemId = itemId,
                itemName = itemDef and itemDef.name or itemId,
                itemType = itemDef and itemDef.type or "UNKNOWN",
            })
        end
    end

    print("[LootManager] " .. player.Name .. " collected " .. itemId)
end

function LootManager.revealLootContainer(locationName)
    -- Called when loot respawns (every 30s for each container)
    for _, entry in ipairs(activeLoot) do
        if entry.locationName == locationName then
            local container = entry.container
            if container and container.Parent then
                local itemId = weightedRandomSelect(entry.locationType)
                entry.itemId = itemId
                container:SetAttribute("ItemId", itemId)
                container:SetAttribute("HasLoot", true)
                container.Transparency = 0.3
                
                -- BUG-4 fix: remove existing light before adding new one
                local existingLight = container:FindFirstChildOfClass("PointLight")
                if existingLight then existingLight:Destroy() end
                local light = Instance.new("PointLight")
                light.Color = Color3.fromRGB(255, 200, 80)
                light.Brightness = 1.5
                light.Range = 10
                light.Parent = container

                if Remotes then
                    local LootSpawned = Remotes:FindFirstChild("LootSpawned")
                    if LootSpawned then
                        LootSpawned:FireAllClients(locationName, container.Position)
                    end
                end
            end
            return
        end
    end
end

return LootManager
