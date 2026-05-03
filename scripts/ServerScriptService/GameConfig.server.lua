--[[
    GameConfig.server.lua
    Central configuration for NIGHTFALL.
    All item definitions, recipe definitions, timing, and constants.

    TO CHANGE GAME BALANCE: edit values in this file only.
    All other scripts reference CONFIG values from this module.
]]

local GameConfig = {}

-- ============================================================
-- DAY / NIGHT TIMING (in seconds)
-- ============================================================
GameConfig.TIME = {
    DAY_DURATION = 360,      -- 6 minutes
    WARNING_DURATION = 60,   -- 1 minute warning
    NIGHT_DURATION = 180,    -- 3 minutes
    -- Full cycle: 6 + 1 + 3 = 10 minutes per day
}

GameConfig.CYCLE_ORDER = { "DAY", "WARNING", "NIGHT" }

-- Lighting
GameConfig.LIGHTING = {
    DAY = {
        Ambient = Color3.fromRGB(80, 85, 90),
        Brightness = 2,
        OutdoorAmbient = Color3.fromRGB(90, 95, 100),
        ClockTime = 8, -- 8am
        FogColor = Color3.fromRGB(180, 185, 200),
        FogEnd = 1000,
    },
    WARNING = {
        Ambient = Color3.fromRGB(100, 50, 40),
        Brightness = 1,
        OutdoorAmbient = Color3.fromRGB(120, 60, 50),
        ClockTime = 18.5, -- sunset
        FogColor = Color3.fromRGB(180, 80, 60),
        FogEnd = 800,
    },
    NIGHT = {
        Ambient = Color3.fromRGB(10, 10, 20),
        Brightness = 0.15,
        OutdoorAmbient = Color3.fromRGB(20, 20, 30),
        ClockTime = 0, -- midnight
        FogColor = Color3.fromRGB(10, 10, 20),
        FogEnd = 300,
    },
}

-- ============================================================
-- PLAYER SETTINGS
-- ============================================================
GameConfig.PLAYER = {
    MAX_HEALTH = 100,
    MAX_HUNGER = 100,
    MAX_THIRST = 100,
    HUNGER_DRAIN_RATE = 0.1,      -- per second
    THIRST_DRAIN_RATE = 0.125,     -- per second
    STARVATION_THRESHOLD = 20,     -- below this: drain health
    STARVATION_DRAIN = 0.5,        -- HP per second when hungry/thirsty < threshold
    RESPAWN_HEAL_PERCENT = 0.50,   -- heal to 50% on dawn respawn
    BASE_INVENTORY_SLOTS = 6,
    GAMEPASS_EXTRA_SLOTS = 6,      -- Extra Storage GamePass adds 6 more = 12 total
}

-- ============================================================
-- ITEM DEFINITIONS
-- ============================================================
GameConfig.ITEMS = {
    -- === FOOD & DRINK === --
    CANNED_FOOD = {
        id = "CANNED_FOOD",
        name = "Canned Food",
        type = "FOOD",
        description = "A preserved meal. Restores 25 hunger.",
        stackable = true,
        hungerRestore = 25,
        thirstRestore = 0,
        healthRestore = 0,
    },
    WATER_BOTTLE = {
        id = "WATER_BOTTLE",
        name = "Water Bottle",
        type = "DRINK",
        description = "Clean drinking water. Restores 20 thirst.",
        stackable = true,
        hungerRestore = 0,
        thirstRestore = 20,
        healthRestore = 0,
    },
    MRE_MEAL = {
        id = "MRE_MEAL",
        name = "MRE Meal",
        type = "FOOD",
        description = "Full meal. +30 hunger, +15 thirst.",
        stackable = true,
        hungerRestore = 30,
        thirstRestore = 15,
        healthRestore = 0,
    },

    -- === MEDICAL === --
    BANDAGE = {
        id = "BANDAGE",
        name = "Bandage",
        type = "MEDICINE",
        description = "Slow heal over 10s. Restores 30 HP.",
        stackable = true,
        hungerRestore = 0,
        thirstRestore = 0,
        healthRestore = 30,
        healDuration = 10,
        cooldown = 15,
    },
    PAINKILLERS = {
        id = "PAINKILLERS",
        name = "Painkillers",
        type = "MEDICINE",
        description = "Fast heal + removes dizzy. Restores 20 HP instantly.",
        stackable = true,
        hungerRestore = 0,
        thirstRestore = 0,
        healthRestore = 20,
        healDuration = 0,
        cooldown = 20,
    },
    FIRST_AID_KIT = {
        id = "FIRST_AID_KIT",
        name = "First-Aid Kit",
        type = "MEDICINE",
        description = "Full restore. +80 HP instantly.",
        stackable = true,
        hungerRestore = 0,
        thirstRestore = 0,
        healthRestore = 80,
        healDuration = 0,
        cooldown = 30,
    },

    -- === MELEE WEAPONS === --
    PIPE = {
        id = "PIPE",
        name = "Pipe",
        type = "MELEE",
        description = "15 damage. Durable.",
        stackable = false,
        damage = 15,
        range = 5,
        durability = -1, -- infinite
        attackCooldown = 1.0,
    },
    BASEBALL_BAT = {
        id = "BASEBALL_BAT",
        name = "Baseball Bat",
        type = "MELEE",
        description = "20 damage. Durable.",
        stackable = false,
        damage = 20,
        range = 5,
        durability = -1,
        attackCooldown = 1.2,
    },
    KITCHEN_KNIFE = {
        id = "KITCHEN_KNIFE",
        name = "Kitchen Knife",
        type = "MELEE",
        description = "12 damage. Fast.",
        stackable = false,
        damage = 12,
        range = 4,
        durability = -1,
        attackCooldown = 0.6,
    },

    -- === RANGED WEAPONS === --
    PISTOL = {
        id = "PISTOL",
        name = "Pistol",
        type = "RANGED",
        description = "35 damage. 12 ammo.",
        stackable = false,
        damage = 35,
        range = 100,
        ammoCapacity = 12,
        attackCooldown = 0.5,
    },
    SHOTGUN = {
        id = "SHOTGUN",
        name = "Shotgun",
        type = "RANGED",
        description = "50 damage. 6 ammo. Wide spread.",
        stackable = false,
        damage = 50,
        range = 50,
        ammoCapacity = 6,
        attackCooldown = 1.0,
    },
    AMMO_BOX = {
        id = "AMMO_BOX",
        name = "Ammo Box",
        type = "AMMO",
        description = "Restores 12 pistol ammo or 6 shotgun shells.",
        stackable = true,
        pistolAmmo = 12,
        shotgunAmmo = 0,
    },

    -- === MATERIALS === --
    WOOD_PLANK = {
        id = "WOOD_PLANK",
        name = "Wood Plank",
        type = "MATERIAL",
        description = "Basic building material.",
        stackable = true,
    },
    METAL_SHEET = {
        id = "METAL_SHEET",
        name = "Metal Sheet",
        type = "MATERIAL",
        description = "Strong barricade material.",
        stackable = true,
    },
    SCRAP_METAL = {
        id = "SCRAP_METAL",
        name = "Scrap Metal",
        type = "MATERIAL",
        description = "Crafting ingredient.",
        stackable = true,
    },
    CLOTH = {
        id = "CLOTH",
        name = "Cloth",
        type = "MATERIAL",
        description = "Crafting ingredient.",
        stackable = true,
    },

    -- === SPECIAL === --
    SIREN = {
        id = "SIREN",
        name = "Emergency Siren",
        type = "TOOL",
        description = "Use to scare zombies away (stuns for 3s).",
        stackable = false,
    },
}

-- ============================================================
-- LOOT TABLES (weighted random selection per location type)
-- ============================================================
GameConfig.LOOT_TABLES = {
    HOUSE = {
        { itemId = "CANNED_FOOD", weight = 20 },
        { itemId = "WATER_BOTTLE", weight = 15 },
        { itemId = "BANDAGE", weight = 12 },
        { itemId = "PAINKILLERS", weight = 6 },
        { itemId = "CLOTH", weight = 15 },
        { itemId = "KITCHEN_KNIFE", weight = 8 },
        { itemId = "PIPE", weight = 5 },
        { itemId = "WOOD_PLANK", weight = 10 },
        { itemId = "SCRAP_METAL", weight = 8 },
        { itemId = "BASEBALL_BAT", weight = 3 },
    },
    PHARMACY = {
        { itemId = "BANDAGE", weight = 20 },
        { itemId = "PAINKILLERS", weight = 18 },
        { itemId = "FIRST_AID_KIT", weight = 8 },
        { itemId = "WATER_BOTTLE", weight = 12 },
        { itemId = "CANNED_FOOD", weight = 10 },
        { itemId = "PAINKILLERS", weight = 15 },
        { itemId = "CLOTH", weight = 12 },
    },
    SUPERMARKET = {
        { itemId = "CANNED_FOOD", weight = 25 },
        { itemId = "WATER_BOTTLE", weight = 25 },
        { itemId = "MRE_MEAL", weight = 8 },
        { itemId = "BANDAGE", weight = 10 },
        { itemId = "CLOTH", weight = 12 },
        { itemId = "WOOD_PLANK", weight = 10 },
        { itemId = "SCRAP_METAL", weight = 8 },
    },
    GAS_STATION = {
        { itemId = "WATER_BOTTLE", weight = 20 },
        { itemId = "CANNED_FOOD", weight = 15 },
        { itemId = "SCRAP_METAL", weight = 20 },
        { itemId = "METAL_SHEET", weight = 12 },
        { itemId = "PIPE", weight = 8 },
        { itemId = "BANDAGE", weight = 10 },
        { itemId = "BASEBALL_BAT", weight = 5 },
    },
    CAR = {
        { itemId = "PIPE", weight = 15 },
        { itemId = "BANDAGE", weight = 15 },
        { itemId = "WATER_BOTTLE", weight = 15 },
        { itemId = "AMMO_BOX", weight = 5 },
        { itemId = "SCRAP_METAL", weight = 20 },
        { itemId = "METAL_SHEET", weight = 10 },
        { itemId = "CLOTH", weight = 10 },
    },
    SAFEHOUSE = {
        { itemId = "BANDAGE", weight = 15 },
        { itemId = "WATER_BOTTLE", weight = 15 },
        { itemId = "CANNED_FOOD", weight = 15 },
        { itemId = "PAINKILLERS", weight = 8 },
        { itemId = "FIRST_AID_KIT", weight = 3 },
        { itemId = "PIPE", weight = 10 },
        { itemId = "BASEBALL_BAT", weight = 8 },
        { itemId = "WOOD_PLANK", weight = 15 },
        { itemId = "CLOTH", weight = 10 },
        { itemId = "SCRAP_METAL", weight = 10 },
    },
}

-- Calculate total weights
for location, table in pairs(GameConfig.LOOT_TABLES) do
    local total = 0
    for _, entry in ipairs(table) do
        total = total + entry.weight
    end
    GameConfig.LOOT_TABLES[location]._totalWeight = total
end

-- ============================================================
-- CRAFTING RECIPES
-- ============================================================
GameConfig.CRAFTING = {
    BANDAGE_CRAFT = {
        id = "BANDAGE_CRAFT",
        name = "Craft Bandage",
        description = "1 Wood Plank + 1 Cloth = 1 Bandage",
        type = "CRAFTING",
        ingredients = {
            { itemId = "WOOD_PLANK", count = 1 },
            { itemId = "CLOTH", count = 1 },
        },
        result = { itemId = "BANDAGE", count = 1 },
        craftTime = 2, -- seconds
    },
    SPIKE_TRAP = {
        id = "SPIKE_TRAP",
        name = "Craft Spike Trap",
        description = "1 Wood Plank + 2 Scrap Metal = 1 Spike Trap",
        type = "CRAFTING",
        ingredients = {
            { itemId = "WOOD_PLANK", count = 1 },
            { itemId = "SCRAP_METAL", count = 2 },
        },
        result = { itemId = "SPIKE_TRAP", count = 1 },
        craftTime = 3,
    },
    WOODEN_BARRICADE = {
        id = "WOODEN_BARRICADE",
        name = "Craft Wooden Barricade",
        description = "3 Wood Planks = Wooden Barricade (100 HP)",
        type = "BARRICADE",
        ingredients = {
            { itemId = "WOOD_PLANK", count = 3 },
        },
        result = { itemId = "WOODEN_BARRICADE", count = 1 },
        barricadeHP = 100,
        craftTime = 5,
    },
    METAL_BARRICADE = {
        id = "METAL_BARRICADE",
        name = "Craft Metal Barricade",
        description = "2 Metal Sheets + 1 Scrap Metal = Metal Barricade (250 HP)",
        type = "BARRICADE",
        ingredients = {
            { itemId = "METAL_SHEET", count = 2 },
            { itemId = "SCRAP_METAL", count = 1 },
        },
        result = { itemId = "METAL_BARRICADE", count = 1 },
        barricadeHP = 250,
        craftTime = 8,
    },
    REINFORCED_PIPE = {
        id = "REINFORCED_PIPE",
        name = "Craft Reinforced Pipe",
        description = "1 Pipe + 2 Scrap Metal = Reinforced Pipe (25 dmg)",
        type = "UPGRADE",
        ingredients = {
            { itemId = "PIPE", count = 1 },
            { itemId = "SCRAP_METAL", count = 2 },
        },
        result = { itemId = "REINFORCED_PIPE", count = 1 },
        damage = 25,
        craftTime = 4,
    },
}

-- ============================================================
-- ZOMBIE SETTINGS
-- ============================================================
GameConfig.ZOMBIES = {
    WALKER = {
        id = "WALKER",
        name = "Walker",
        type = "DAY",
        maxHealth = 40,
        damage = 10,
        speed = 4,
        attackCooldown = 2.0,
        killRadius = 3,
        lootTable = nil, -- walkers don't drop loot
    },
    RUNNER = {
        id = "RUNNER",
        name = "Runner",
        type = "NIGHT",
        maxHealth = 60,
        damage = 20,
        speed = 14,
        attackCooldown = 1.0,
        killRadius = 3,
        lootTable = {
            { itemId = "BANDAGE", weight = 30 },
            { itemId = "WATER_BOTTLE", weight = 25 },
            { itemId = "CANNED_FOOD", weight = 20 },
            { itemId = "CLOTH", weight = 15 },
            { itemId = "SCRAP_METAL", weight = 10 },
        },
    },
    BRUTE = {
        id = "BRUTE",
        name = "Brute",
        type = "NIGHT_NIGHT3",
        maxHealth = 200,
        damage = 35,
        speed = 6,
        attackCooldown = 2.5,
        killRadius = 5,
        barricadeDamage = 50, -- extra damage to barricades
        lootTable = {
            { itemId = "FIRST_AID_KIT", weight = 20 },
            { itemId = "PAINKILLERS", weight = 25 },
            { itemId = "METAL_SHEET", weight = 15 },
            { itemId = "SCRAP_METAL", weight = 20 },
        },
    },
}

GameConfig.ZOMBIE_SPAWN = {
    SPAWN_RADIUS_MIN = 80,
    SPAWN_RADIUS_MAX = 130,
    MAX_PER_SERVER = 40,
    NIGHT1_SPAWN_INTERVAL = 4,
    NIGHT_SPAWN_INTERVAL_DECREASE = 0.3, -- spawn faster each night
    MIN_SPAWN_INTERVAL = 1.5,
}

-- ============================================================
-- GAMEPASS & DEVPRODUCT CONFIG (IDs set in Creator Hub)
-- ============================================================
GameConfig.GAME_PASSES = {
    SURVIVOR_PACK = {
        id = "SURVIVOR_PACK",
        name = "Survivor Pack",
        priceUSD = 0.99,
        description = "Start with Pipe, Bandage, and Water Bottle",
        items = {
            { itemId = "PIPE", count = 1 },
            { itemId = "BANDAGE", count = 1 },
            { itemId = "WATER_BOTTLE", count = 1 },
        },
    },
    EXPANDED_BACKPACK = {
        id = "EXPANDED_BACKPACK",
        name = "Expanded Backpack",
        priceUSD = 1.99,
        description = "12 inventory slots instead of 6",
        extraSlots = 6,
    },
    DOUBLE_RESOURCES = {
        id = "DOUBLE_RESOURCES",
        name = "Double Resources",
        priceUSD = 0.99,
        description = "+50% better loot quality",
        lootBonus = 0.50,
    },
    MEDIC_BUNDLE = {
        id = "MEDIC_BUNDLE",
        name = "Medic Bundle",
        priceUSD = 1.99,
        description = "Start with First-Aid Kit and Painkillers",
        items = {
            { itemId = "FIRST_AID_KIT", count = 1 },
            { itemId = "PAINKILLERS", count = 2 },
            { itemId = "WATER_BOTTLE", count = 1 },
        },
    },
}

GameConfig.DEV_PRODUCTS = {
    FULL_HEAL = {
        id = "FULL_HEAL",
        name = "Full Heal",
        priceRobux = 80,
        type = "INSTANT_USE",
        effect = { healthRestore = 100 },
    },
    EMERGENCY_CRATE = {
        id = "EMERGENCY_CRATE",
        name = "Emergency Supply Crate",
        priceRobux = 50,
        type = "LOOT_BOX",
        items = {
            { itemId = "CANNED_FOOD", count = 1 },
            { itemId = "WATER_BOTTLE", count = 1 },
            { itemId = "BANDAGE", count = 1 },
            { itemId = "PIPE", count = 1 },
        },
    },
    EXTRA_LIFE = {
        id = "EXTRA_LIFE",
        name = "Extra Life Token",
        priceRobux = 100,
        type = "REVIVE_TOKEN",
        description = "Respawn at night without losing items",
    },
    HUNGER_THIRST_RESTORE = {
        id = "HUNGER_THIRST_RESTORE",
        name = "Food & Water Pack",
        priceRobux = 30,
        type = "INSTANT_USE",
        effect = { hungerRestore = 30, thirstRestore = 25 },
    },
}

-- Placeholder IDs (replace after creating in Creator Hub)
GameConfig.GAME_PASS_IDS = {
    SURVIVOR_PACK = 0,
    EXPANDED_BACKPACK = 0,
    DOUBLE_RESOURCES = 0,
    MEDIC_BUNDLE = 0,
}
GameConfig.DEV_PRODUCT_IDS = {
    FULL_HEAL = 0,
    EMERGENCY_CRATE = 0,
    EXTRA_LIFE = 0,
    HUNGER_THIRST_RESTORE = 0,
}

return GameConfig
