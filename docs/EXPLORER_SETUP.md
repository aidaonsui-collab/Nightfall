# NIGHTFALL — Roblox Studio Explorer Structure

Create this exact structure in Roblox Studio:

```
game
├── ServerScriptService
│   └── GameManager                  ← Script (entry point; creates Remotes, requires all modules)
│       ├── GameConfig               ← ModuleScript — items, timing, loot tables, config
│       ├── PlayerDataManager        ← ModuleScript — data persistence, inventory, stats
│       ├── TimeManager              ← ModuleScript — day/night cycle + lighting
│       ├── ZombieManager            ← ModuleScript — zombie AI + spawning
│       ├── LootManager              ← ModuleScript — loot containers + interaction
│       ├── CraftingManager          ← ModuleScript — crafting recipes
│       ├── ShopManager              ← ModuleScript — GamePass + DevProduct handling
│       ├── CombatManager            ← ModuleScript — melee/ranged attacks, ammo
│       └── BarricadeManager         ← ModuleScript — placement, HP, zombie damage
│
│   NOTE: GameManager clones all child modules into ServerStorage at runtime,
│   then requires them from there. Do NOT place modules as siblings of GameManager.
│
├── ReplicatedStorage
│   └── Remotes                      ← (auto-created by GameManager on play)
│
├── ServerStorage
│   └── (modules auto-copied here by GameManager at runtime)
│
├── StarterPlayer
│   └── StarterPlayerScripts
│       └── MainClient.client.lua    ← main client (HUD, input, UI)
│
├── StarterGui
│   ├── GameUi                       ← main HUD ScreenGui
│   └── DeathScreen                  ← death overlay ScreenGui
│
└── Workspace
    ├── Zombies                      ← (auto-created by GameManager)
    ├── LootContainers               ← (auto-created by GameManager)
    ├── Barricades                   ← (auto-created by GameManager)
    ├── SafeHouse                    ← spawn point + crafting area
    ├── Houses                       ← 4-6 house models
    ├── GasStation                   ← loot location
    ├── Pharmacy                     ← loot location
    ├── Supermarket                  ← loot location
    └── Trees/Environment            ← visual decoration
```

---

## StarterGui UI Setup

Create **GameUi** ScreenGui with:

```
GameUi (ScreenGui)
├── TopBar (Frame)
│   ├── PhaseLabel (TextLabel)          -- "DAY" / "WARNING" / "NIGHT"
│   ├── TimerLabel (TextLabel)          -- "5:30" countdown
│   ├── NightLabel (TextLabel)          -- "Night 3"
│   ├── HealthBar (Frame)
│   │   ├── Background (Frame)
│   │   └── Fill (Frame)                -- red, width = health%
│   ├── HungerBar (Frame)
│   │   ├── Background (Frame)
│   │   └── Fill (Frame)                -- orange, width = hunger%
│   └── ThirstBar (Frame)
│       ├── Background (Frame)
│       └── Fill (Frame)                -- blue, width = thirst%
│
├── Inventory (Frame)                   -- shown/hidden with Tab
│   ├── Slot1 (TextButton)              -- click to select, right-click to drop
│   │   └── ItemLabel (TextLabel)
│   ├── Slot2 (TextButton)
│   │   └── ItemLabel (TextLabel)
│   ├── Slot3 (TextButton)
│   │   └── ItemLabel (TextLabel)
│   ├── Slot4 (TextButton)
│   │   └── ItemLabel (TextLabel)
│   ├── Slot5 (TextButton)
│   │   └── ItemLabel (TextLabel)
│   ├── Slot6 (TextButton)
│   │   └── ItemLabel (TextLabel)
│   └── SlotCount (TextLabel)           -- "6" slot count
│
├── CraftingPanel (Frame)               -- shown with C key
│   ├── Title (TextLabel)                -- "CRAFTING"
│   ├── CraftList (ScrollingFrame)
│   │   ├── BandageCraft (TextButton)   -- click to craft
│   ├── SpikeTrapCraft (TextButton)
│   ├── WoodenBarricadeCraft (TextButton)
│   ├── MetalBarricadeCraft (TextButton)
│   └── ReinforcedPipeCraft (TextButton)
│   └── CloseButton (TextButton)
│
├── WarningBanner (Frame)                -- visible during WARNING
│   └── TextLabel                        -- "NIGHT IN 30s" (red, pulsing)
│
├── FloatingText (Frame)                 -- for +damage, +item popups
│
└── NightTint (Frame)                    -- red overlay during night

DeathScreen (ScreenGui, initially disabled)
├── Background (Frame)                   -- semi-transparent black
├── TitleLabel (TextLabel)               -- "YOU DIED"
├── RespawnText (TextLabel)             -- "Respawning at dawn..."
└── ExtraLifePrompt (TextLabel)        -- "Press R to use Extra Life Token"
```

---

## Workspace Map Layout

Create these at the specified coordinates:

| Object | Position | Purpose |
|--------|----------|---------|
| SafeHouse | (0, 1, 0) | Spawn point + crafting station |
| House1 | (-40, 1, 20) | Loot location |
| House2 | (-30, 1, -50) | Loot location |
| House3 | (50, 1, -40) | Loot location |
| House4 | (80, 1, 10) | Loot location |
| GasStation | (70, 1, 30) | Loot location |
| Pharmacy | (-70, 1, 0) | Loot location |
| Supermarket | (20, 1, -80) | Loot location |

SafeHouse should contain:
- A **Part** named "CraftingStation" (player stands near it and presses C)
- A **SpawnLocation** part (players respawn here at dawn)
- Visual decorations: walls, roof, door

For testing without full map: just create terrain + a few basic structures at those coordinates. Loot containers are created by scripts at matching positions.
