--[[
    ZombieManager.server.lua
    Handles zombie spawning, AI pathfinding, combat, and scaling.
    All zombie logic is server-authoritative — no client predictions.
    
    Zombie types:
    - WALKER: slow, weak, during day (ambient threat, not aggressive)
    - RUNNER: fast, aggressive, spawns at night
    - BRUTE: large, heavy damage, spawns from Night 3+
    
    Place in ServerScriptService.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(script.Parent.GameConfig)

local ZOMBIE_CONFIG = GameConfig.ZOMBIES
local SPAWN_CONFIG = GameConfig.ZOMBIE_SPAWN

-- State
local activeZombies = {}
local nightActive = false
local currentNightCount = 0
local spawnTask = nil

-- Remotes
local Remotes = nil

-- Workspace folders
local ZombiesFolder = nil

-- ============================================================
-- HELPERS
-- ============================================================
local function getScaleFactor()
    return 1 + (currentNightCount * 0.10)
end

local function getSpawnInterval()
    local base = SPAWN_CONFIG.NIGHT1_SPAWN_INTERVAL
    local reduction = currentNightCount * SPAWN_CONFIG.NIGHT_SPAWN_INTERVAL_DECREASE
    return math.max(SPAWN_CONFIG.MIN_SPAWN_INTERVAL, base - reduction)
end

local function getZombieHealth(baseHealth)
    return math.floor(baseHealth * getScaleFactor())
end

local function getZombieDamage(baseDamage)
    return math.floor(baseDamage * getScaleFactor())
end

local function randomPointInAnnulus(center, minR, maxR)
    local angle = math.random() * math.pi * 2
    local radius = minR + math.random() * (maxR - minR)
    return center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

local function findNearestPlayer(pos)
    local nearest = nil
    local nearestDist = math.huge
    
    for _, player in ipairs(Players:GetPlayers()) do
        local char = player.Character
        if char then
            local hrp = char:FindFirstChild("HumanoidRootPart")
            if hrp then
                local dist = (hrp.Position - pos).Magnitude
                if dist < nearestDist then
                    nearestDist = dist
                    nearest = player
                end
            end
        end
    end
    
    return nearest, nearestDist
end

-- ============================================================
-- ZOMBIE MODEL FACTORY
-- ============================================================
local function createZombieModel(zombieType, nightCount)
    local config = ZOMBIE_CONFIG[zombieType]
    if not config then return nil end

    local model = Instance.new("Model")
    model.Name = zombieType .. "_" .. tostring(os.time())
    
    -- Main body
    local bodySize = (zombieType == "BRUTE") and Vector3.new(3, 6, 2) or Vector3.new(2, 5, 1)
    local body = Instance.new("Part")
    body.Name = "HumanoidRootPart"
    body.Size = bodySize
    body.Color = (zombieType == "BRUTE") and Color3.fromRGB(60, 40, 40) or Color3.fromRGB(70, 100, 70)
    body.Material = Enum.Material.Fabric
    body.Anchored = false
    body.CanCollide = true
    body.Parent = model

    -- Head
    local headSize = (zombieType == "BRUTE") and 2.5 or 1.8
    local head = Instance.new("Part")
    head.Name = "Head"
    head.Shape = Enum.PartType.Ball
    head.Size = Vector3.new(headSize, headSize, headSize)
    head.Material = Enum.Material.Fabric
    head.CanCollide = false
    head.Color = body.Color
    head.Parent = model

    local headWeld = Instance.new("WeldConstraint")
    headWeld.Part0 = body
    headWeld.Part1 = head
    headWeld.Parent = head
    head.CFrame = body.CFrame * CFrame.new(0, bodySize.Y/2 + headSize/2, 0)

    -- Eyes (red glow)
    local eyes = Instance.new("Decal")
    eyes.Texture = "rbxassetid://6425772480"
    eyes.Face = Enum.NormalId.Front
    eyes.Name = "Face"
    eyes.Parent = head

    -- Humanoid
    local humanoid = Instance.new("Humanoid")
    humanoid.MaxHealth = getZombieHealth(config.maxHealth)
    humanoid.Health = humanoid.MaxHealth
    humanoid.WalkSpeed = config.speed
    humanoid.Parent = model

    model.PrimaryPart = body

    -- Body movers for movement
    local bodyVel = Instance.new("BodyVelocity")
    bodyVel.Name = "BodyVel"
    bodyVel.MaxForce = Vector3.new(math.huge, 0, math.huge)
    bodyVel.Velocity = Vector3.zero
    bodyVel.Parent = body

    local bodyGyro = Instance.new("BodyGyro")
    bodyGyro.Name = "BodyGyro"
    bodyGyro.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
    bodyGyro.P = 10000
    bodyGyro.D = 500
    bodyGyro.CFrame = CFrame.new()
    bodyGyro.Parent = body

    -- Attributes
    model:SetAttribute("ZombieType", zombieType)
    model:SetAttribute("MaxHealth", humanoid.Health)
    model:SetAttribute("Damage", getZombieDamage(config.damage))
    model:SetAttribute("AttackCooldown", config.attackCooldown)
    model:SetAttribute("KillRadius", config.killRadius)
    model:SetAttribute("LastAttackTime", 0)
    model:SetAttribute("NightCount", nightCount)
    model:SetAttribute("BarricadeDamage", config.barricadeDamage or 0)

    return model
end

-- ============================================================
-- ZOMBIE AI (Heartbeat loop)
-- ============================================================
local function zombieAI()
    if not nightActive then return end

    for i = #activeZombies, 1, -1 do
        local zombie = activeZombies[i]
        if not zombie or not zombie.Parent then
            table.remove(activeZombies, i)
        else
            local body = zombie:FindFirstChild("HumanoidRootPart")
            local humanoid = zombie:FindFirstChild("Humanoid")
            
            if not body or not humanoid or humanoid.Health <= 0 then
                -- Zombie died
                if zombie and zombie.Parent then
                    -- Drop loot if runner/brute
                    local zType = zombie:GetAttribute("ZombieType")
                    local config = ZOMBIE_CONFIG[zType]
                    if config and config.lootTable and #config.lootTable > 0 then
                        local x = math.random(1, 100)
                        if x <= 30 then -- 30% drop chance
                            local drop = config.lootTable[math.random(1, #config.lootTable)]
                            -- Convert world position back to container reference
                            -- For simplicity, just notify clients
                            local Remotes2 = ReplicatedStorage:FindFirstChild("Remotes")
                            if Remotes2 then
                                Remotes2.LootDropped:FireAllClients(zombie:GetAttribute("NightCount"), body.Position)
                            end
                        end
                    end
                end
                table.remove(activeZombies, i)
                continue
            end

            -- Find nearest player
            local player, dist = findNearestPlayer(body.Position)
            
            if player then
                local char = player.Character
                if char then
                    local hrp = char:FindFirstChild("HumanoidRootPart")
                    if hrp then
                        local direction = (hrp.Position - body.Position).Unit

                        -- Move toward player
                        local bodyVel = body:FindFirstChild("BodyVel")
                        local bodyGyro = body:FindFirstChild("BodyGyro")
                        
                        if bodyVel then
                            bodyVel.Velocity = Vector3.new(
                                direction.X * humanoid.WalkSpeed,
                                body.Velocity.Y,
                                direction.Z * humanoid.WalkSpeed
                            )
                        end
                        
                        if bodyGyro then
                            bodyGyro.CFrame = CFrame.lookAt(body.Position, hrp.Position)
                        end

                        -- Attack if in range
                        local killRadius = zombie:GetAttribute("KillRadius")
                        if dist <= killRadius then
                            local now = os.clock()
                            local lastAttack = zombie:GetAttribute("LastAttackTime") or 0
                            local cooldown = zombie:GetAttribute("AttackCooldown")

                            if now - lastAttack >= cooldown then
                                zombie:SetAttribute("LastAttackTime", now)
                                
                                -- Deal player damage (server-authoritative)
                                local PlayerDataManager = nil
                                local pdm = ServerStorage:FindFirstChild("PlayerDataManager")
                                if pdm then PlayerDataManager = require(pdm) end
                                
                                if PlayerDataManager then
                                    local zombieDmg = zombie:GetAttribute("Damage")
                                    local currentHP = PlayerDataManager.getHealth(player)
                                    local newHP = math.max(0, currentHP - zombieDmg)
                                    PlayerDataManager.setHealth(player, newHP)
                                    
                                    -- Notify client
                                    local Remotes2 = ReplicatedStorage:FindFirstChild("Remotes")
                                    if Remotes2 then
                                        local UpdateStats = Remotes2:FindFirstChild("UpdateStats")
                                        if UpdateStats then
                                            UpdateStats:FireClient(player, {
                                                health = newHP,
                                                source = "ZOMBIE_HIT",
                                                damage = zombieDmg,
                                                zombiePos = body.Position,
                                            })
                                        end
                                        
                                        -- Check for death
                                        if newHP <= 0 then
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
                    end
                end
            end
        end
    end
end

RunService.Heartbeat:Connect(zombieAI)

-- ============================================================
-- ZOMBIE MANAGER API
-- ============================================================
local ZombieManager = {}

function ZombieManager.startNight(nightCount)
    nightActive = true
    currentNightCount = nightCount
    
    -- Create/find workspace folder
    if not workspace:FindFirstChild("Zombies") then
        ZombiesFolder = Instance.new("Folder")
        ZombiesFolder.Name = "Zombies"
        ZombiesFolder.Parent = workspace
    else
        ZombiesFolder = workspace:FindFirstChild("Zombies")
    end

    Remotes = ReplicatedStorage:WaitForChild("Remotes")

    local spawnInterval = getSpawnInterval()
    local spawnCount = 0
    local maxZombies = SPAWN_CONFIG.MAX_PER_SERVER

    spawnTask = task.spawn(function()
        while nightActive and spawnCount < maxZombies do
            -- Determine zombie type based on night
            local zombieType = "RUNNER"
            if nightCount >= 3 and math.random() <= 0.25 then
                zombieType = "BRUTE"
            end

            local players = Players:GetPlayers()
            if #players == 0 then
                task.wait(1)
            else
                -- Random player to center spawn around
                local targetPlayer = players[math.random(1, #players)]
                local char = targetPlayer.Character
                local hrp = char and char:FindFirstChild("HumanoidRootPart")
                
                if hrp then
                    local spawnPos = randomPointInAnnulus(
                        hrp.Position,
                        SPAWN_CONFIG.SPAWN_RADIUS_MIN,
                        SPAWN_CONFIG.SPAWN_RADIUS_MAX
                    )
                    spawnPos = Vector3.new(spawnPos.X, 10, spawnPos.Z) -- spawn above

                    local zombie = createZombieModel(zombieType, nightCount)
                    if zombie then
                        zombie:SetPrimaryPartCFrame(CFrame.new(spawnPos))
                        zombie.Parent = ZombiesFolder
                        table.insert(activeZombies, zombie)
                        
                        -- Notify clients
                        local ZombieSpawned = Remotes:FindFirstChild("ZombieSpawned")
                        if ZombieSpawned then
                            ZombieSpawned:FireAllClients(zombie:GetAttribute("ZombieType"), zombie:GetAttribute("MaxHealth"))
                        end
                        
                        spawnCount = spawnCount + 1
                    end
                end
            end
            
            task.wait(spawnInterval)
        end
    end)
    
    print("[ZombieManager] Night " .. nightCount .. " started — " .. spawnInterval .. "s spawn interval")
end

function ZombieManager.endNight()
    nightActive = false
    
    if spawnTask then
        task.cancel(spawnTask)
        spawnTask = nil
    end
    
    -- Clean up all zombies
    if ZombiesFolder then
        for _, child in ipairs(ZombiesFolder:GetChildren()) do
            child:Destroy()
        end
    end
    activeZombies = {}
    
    print("[ZombieManager] Night ended — " .. currentNightCount .. " nights survived")
end

function ZombieManager.killZombie(zombie, player)
    -- Called when player deals damage to zombie
    local humanoid = zombie:FindFirstChild("Humanoid")
    if not humanoid then return false end

    -- Get weapon damage from attacker
    local PlayerDataManager = nil
    local pdm = ServerStorage:FindFirstChild("PlayerDataManager")
    if pdm then PlayerDataManager = require(pdm) end
    
    local weaponId = PlayerDataManager and PlayerDataManager.getData(player) and PlayerDataManager.getData(player).equippedWeapon
    local weaponDef = weaponId and GameConfig.ITEMS[weaponId]
    local damage = (weaponDef and weaponDef.damage) or 10

    humanoid.Health = humanoid.Health - damage

    -- Notify client of hit
    local Remotes2 = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes2 then
        local ZombieHit = Remotes2:FindFirstChild("ZombieHit")
        if ZombieHit then
            ZombieHit:FireClient(player, {
                zombieType = zombie:GetAttribute("ZombieType"),
                remainingHealth = humanoid.Health,
                maxHealth = zombie:GetAttribute("MaxHealth"),
            })
        end
    end

    if humanoid.Health <= 0 then
        -- Zombie died
        local pdm2 = ServerStorage:FindFirstChild("PlayerDataManager")
        if pdm2 then require(pdm2).incrementZombiesKilled(player) end
        
        -- Remove from active list
        for i = #activeZombies, 1, -1 do
            if activeZombies[i] == zombie then
                table.remove(activeZombies, i)
                break
            end
        end
        
        -- Notify clients
        if Remotes2 then
            local ZombieKilled = Remotes2:FindFirstChild("ZombieKilled")
            if ZombieKilled then
                ZombieKilled:FireAllClients(zombie:GetAttribute("ZombieType"), player.UserId)
            end
        end
        
        -- Despawn after a short delay
        task.delay(2, function()
            if zombie and zombie.Parent then
                zombie:Destroy()
            end
        end)
        
        return true -- killed
    end
    
    return false -- alive
end

function ZombieManager.isNightActive()
    return nightActive
end

function ZombieManager.getActiveCount()
    return #activeZombies
end

return ZombieManager
