--[[
    CombatManager.server.lua
    Handles player attacks (melee + ranged), weapon usage, and ammo consumption.
    Server-authoritative — all damage calculations happen here.
    
    Weapons available:
    - Pipe / Reinforced Pipe: melee, left-click
    - Baseball Bat: melee, left-click
    - Kitchen Knife: melee, fast, short range
    - Pistol: ranged, left-click, uses ammo
    - Shotgun: ranged, left-click, wide spread, uses ammo
    
    Place in ServerScriptService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(script.Parent.GameConfig)

local ITEMS = GameConfig.ITEMS
local PLAYER_CONFIG = GameConfig.PLAYER

-- Per-player attack cooldowns (prevents spam)
local AttackCooldowns = {} -- userId -> lastAttackTime

local REMOTES = nil

-- ============================================================
-- WEAPON DEFINITIONS (runtime overrides from GameConfig)
-- ============================================================
local WEAPONS = {
    PIPE = {
        itemId = "PIPE",
        type = "MELEE",
        damage = 15,
        range = 8,
        attackCooldown = 1.0,
        soundId = "rbxassetid://9125402735", -- metal clang
    },
    REINFORCED_PIPE = {
        itemId = "REINFORCED_PIPE",
        type = "MELEE",
        damage = 25,
        range = 8,
        attackCooldown = 1.0,
        soundId = "rbxassetid://9125402735",
    },
    BASEBALL_BAT = {
        itemId = "BASEBALL_BAT",
        type = "MELEE",
        damage = 20,
        range = 9,
        attackCooldown = 1.2,
        soundId = "rbxassetid://9125402735",
    },
    KITCHEN_KNIFE = {
        itemId = "KITCHEN_KNIFE",
        type = "MELEE",
        damage = 12,
        range = 5,
        attackCooldown = 0.6,
        soundId = "rbxassetid://9125402735",
    },
    PISTOL = {
        itemId = "PISTOL",
        type = "RANGED",
        damage = 35,
        range = 100,
        attackCooldown = 0.5,
        ammoCapacity = 12,
        soundId = "rbxassetid://9125402735", -- gunshot
    },
    SHOTGUN = {
        itemId = "SHOTGUN",
        type = "RANGED",
        damage = 50,
        range = 50,
        attackCooldown = 1.0,
        ammoCapacity = 6,
        soundId = "rbxassetid://9125402735", -- blast
    },
}

-- ============================================================
-- ATTACK HANDLER
-- ============================================================
local CombatManager = {}

function CombatManager.getWeaponConfig(itemId)
    return WEAPONS[itemId]
end

function CombatManager.attack(player, targetZombieName, isRanged)
    local userId = player.UserId
    local now = os.clock()
    
    -- Get player's equipped weapon
    local PlayerDataManager = require(ServerStorage:FindFirstChild("PlayerDataManager"))
    local playerData = PlayerDataManager and PlayerDataManager.getData(player)
    if not playerData then return false end
    
    local weaponId = playerData.equippedWeapon
    if not weaponId then return false end
    
    local weapon = WEAPONS[weaponId]
    if not weapon then return false end
    
    -- Check cooldown
    local lastAttack = AttackCooldowns[userId] or 0
    if now - lastAttack < weapon.attackCooldown then
        return false, "COOLDOWN"
    end
    AttackCooldowns[userId] = now
    
    -- For ranged weapons, check ammo
    if weapon.type == "RANGED" then
        local ammoItem = (weaponId == "SHOTGUN") and "SHOTGUN_AMMO" or "PISTOL_AMMO"
        local ammoCount = 0
        for _, entry in ipairs(playerData.inventory) do
            if entry.itemId == "AMMO_BOX" then
                ammoCount = entry.count
                break
            end
        end
        if ammoCount <= 0 then
            return false, "NO_AMMO"
        end
        -- Consume 1 ammo
        PlayerDataManager.removeItem(player, "AMMO_BOX", 1)
    end
    
    -- Find the target zombie
    local zombieFolder = workspace:FindFirstChild("Zombies")
    if not zombieFolder then return false end
    local zombie = zombieFolder:FindFirstChild(targetZombieName)
    if not zombie or not zombie.Parent then return false end
    
    -- Validate range
    local char = player.Character
    if not char then return false end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    local zombieHrp = zombie:FindFirstChild("HumanoidRootPart")
    if not hrp or not zombieHrp then return false end
    
    local dist = (hrp.Position - zombieHrp.Position).Magnitude
    if dist > weapon.range then
        return false, "OUT_OF_RANGE"
    end
    
    -- Deal damage to zombie
    local ZombieManager = require(ServerStorage:FindFirstChild("ZombieManager"))
    local killed = ZombieManager.killZombie(zombie, player)
    
    -- Notify client of hit
    if REMOTES then
        local ZombieHit = REMOTES:FindFirstChild("ZombieHit")
        if ZombieHit then
            local humanoid = zombie:FindFirstChild("Humanoid")
            ZombieHit:FireClient(player, {
                zombieName = targetZombieName,
                zombieType = zombie:GetAttribute("ZombieType"),
                damage = weapon.damage,
                killed = killed,
                remainingHealth = humanoid and humanoid.Health or 0,
                maxHealth = zombie:GetAttribute("MaxHealth") or 100,
            })
        end
    end
    
    return true, weapon.damage, killed
end

function CombatManager.equipWeapon(player, itemId)
    local PlayerDataManager = require(ServerStorage:FindFirstChild("PlayerDataManager"))
    local playerData = PlayerDataManager and PlayerDataManager.getData(player)
    if not playerData then return false end
    
    local validWeapons = {
        PIPE = true, REINFORCED_PIPE = true, BASEBALL_BAT = true,
        KITCHEN_KNIFE = true, PISTOL = true, SHOTGUN = true,
    }
    
    if not validWeapons[itemId] then return false end
    
    -- Verify player has the item
    if not PlayerDataManager.hasItem(player, itemId) then return false end
    
    playerData.equippedWeapon = itemId
    return true
end

function CombatManager.unequipWeapon(player)
    local PlayerDataManager = require(ServerStorage:FindFirstChild("PlayerDataManager"))
    local playerData = PlayerDataManager and PlayerDataManager.getData(player)
    if playerData then
        playerData.equippedWeapon = nil
    end
end

function CombatManager.getEquippedWeapon(player)
    local PlayerDataManager = require(ServerStorage:FindFirstChild("PlayerDataManager"))
    local playerData = PlayerDataManager and PlayerDataManager.getData(player)
    return playerData and playerData.equippedWeapon or nil
end

function CombatManager.init(remotes)
    REMOTES = remotes
    print("[CombatManager] Initialized")
end

return CombatManager
