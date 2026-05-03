# NIGHTFALL — Testing & Deployment Guide

---

## PART 1: STUDIO SETUP

### Step 1: Create new game
```
Open Roblox Studio → New → Game → Save to Roblox as "Nightfall"
```

### Step 2: Create scripts in ServerScriptService
For each script file in `scripts/ServerScriptService/`:
1. In Studio, in ServerScriptService → Right-click → Insert Object → Script
2. Rename to match the file (e.g., "GameManager")
3. Delete the default code
4. Copy-paste the full content from each `.lua` file

Order matters! Create them in this order:
1. GameConfig
2. PlayerDataManager
3. TimeManager
4. ZombieManager
5. LootManager
6. CraftingManager
7. ShopManager
8. GameManager (last — this is the entry point)

### Step 3: Create the client script
In StarterPlayer → StarterPlayerScripts:
- Insert → Script → rename to "MainClient"
- Set to **LocalScript** (not Script)
- Paste contents from `MainClient.client.lua`

### Step 4: Create UI in StarterGui
Follow the hierarchy in **EXPLORER_SETUP.md**:
- Create ScreenGui "GameUi"
- Add all elements listed (TopBar, Inventory, CraftingPanel, etc.)
- Create DeathScreen ScreenGui (disabled by default)

### Step 5: Basic map
Create in Workspace:
- **Terrain**: Create Terrain with default settings
- **SafeHouse**: A few Parts forming a small building at (0, 1, 0)
- **SpawnLocation**: A Part with SpawnLocation set to true at SafeHouse

### Step 6: Map markers (for loot)
Create simple Part objects at each loot location (for visual reference):
- House1: (-40, 1, 20)
- House2: (-30, 1, -50)
- House3: (50, 1, -40)
- House4: (80, 1, 10)
- GasStation: (70, 1, 30)
- Pharmacy: (-70, 1, 0)
- Supermarket: (20, 1, -80)

These are just visual placeholders — LootManager creates the actual interactive containers.

---

## PART 2: TESTING

### Single player test
1. Click **Play** (green arrow)
2. Watch the phase label — should say "DAY" with 6:00 timer
3. Walk toward any glowing yellow container (loot spawn points)
4. **Click** the container to collect an item
5. Open inventory with **Tab**
6. Press **E** on a food item to use it
7. Watch health/hunger/thirst bars drain

### Full cycle test (10 min)
1. Start at DAY (6 min)
2. Wait for WARNING (60s) — red banner appears, siren would play
3. Night (3 min) — zombies spawn, screen goes dark, red tint
4. After night: DAWN again — healed to 50%

### Weapon test
1. Get a weapon (Pipe, Bat, Knife, Pistol)
2. Click on a zombie (at night) while holding it
3. Zombie HP bar decreases — 0 = death

### Multiplayer test
1. In Studio: Game Settings → Security → enable "Allow HTTP Requests"
2. File → Simulation → Network → Number of Players = 2
3. Or publish and test with a friend

---

## PART 3: MONETIZATION SETUP

### GamePasses (create in Creator Hub)

1. Go to [create.roblox.com](https://create.roblox.com) → Games → Nightfall → Configure
2. Game Passes → Create New

| Name | Price | Description |
|------|-------|-------------|
| Survivor Pack | $0.99 | Start with Pipe, Bandage, Water Bottle |
| Expanded Backpack | $1.99 | 12 inventory slots instead of 6 |
| Double Resources | $0.99 | +50% better loot quality |
| Medic Bundle | $1.99 | Start with First-Aid Kit + Painkillers |

3. For each: copy the **Game Pass ID** from the URL
   URL looks like: `create.roblox.com/passes/1234567890`
   The number is the ID

4. In **ShopManager.server.lua**, update:
   ```lua
   GAME_PASS_IDS = {
       SURVIVOR_PACK = 1234567890,   -- your real ID
       EXPANDED_BACKPACK = 1234567891,
       DOUBLE_RESOURCES = 1234567892,
       MEDIC_BUNDLE = 1234567893,
   }
   ```

### DevProducts (create in Creator Hub)

1. In same Nightfall game page: Developer Products → Create New

| Name | Price | Description |
|------|-------|-------------|
| Full Heal | 80 Robux | Instant 100% HP |
| Emergency Crate | 50 Robux | Random 3 items |
| Extra Life Token | 100 Robux | Revive without losing items |
| Food & Water Pack | 30 Robux | +30 hunger, +25 thirst |

2. Copy the **Product ID** from the URL

3. In **ShopManager.server.lua**, update:
   ```lua
   DEV_PRODUCT_IDS = {
       FULL_HEAL = 9876543210,
       EMERGENCY_CRATE = 9876543211,
       EXTRA_LIFE = 9876543212,
       HUNGER_THIRST_RESTORE = 9876543213,
   }
   ```

---

## PART 4: PUBLISHING

### Pre-publish checklist
- [ ] All scripts compile without errors (Output window shows no red)
- [ ] Game starts in Studio without crashing
- [ ] Day/night cycle runs through all 3 phases
- [ ] Zombies spawn at night and attack players
- [ ] Loot can be collected
- [ ] Health/hunger/thirst bars update correctly
- [ ] Inventory works (Tab to open, E to use, right-click to drop)
- [ ] GamePass + DevProduct IDs updated with real IDs
- [ ] Age Recommendation set (Settings → Age Recommendation → All Ages or 9+)
- [ ] Roblox Premium account (required to monetize)

### Publish steps
1. File → Publish to Roblox
2. Name: **Nightfall: Zombie Survival**
3. Description: "Co-op zombie survival. Scavenge by day, survive by night. Manage hunger and thirst, craft defenses, and fight to live another day."
4. Genre: Survival / Horror
5. Max Players: 8 (or 12 — co-op focused)
6. Set thumbnail (can use AI-generated art or Studio screenshot)
7. Publish

---

## PART 5: SOUNDS TO ADD (Optional but recommended)

Add these to Workspace or Lighting for extra polish:

1. **Warning Siren** — play during WARNING phase
   - Use "rbxassetid://..." with a free air raid siren sound
   - Client-side: in PhaseUpdate handler, play sound when phase == "WARNING"

2. **Zombie Growl** — when zombies spawn
   - Sound file: "rbxassetid://..." (zombie sound)
   - Play on ZombieSpawned remote event

3. **Footsteps** — player movement
   - Use default Roblox character sounds

4. **Heartbeat** — when health is low
   - Play when health < 30

---

## PART 6: KNOWN LIMITATIONS (for future updates)

- No barricade placement system yet (Wooden Barricade item exists but can't be placed)
- No weapon durability (pipes last forever)
- No flashlight (flashlight item exists but no visual effect)
- No global leaderboard (local session only)
- No trading between players
- No permadeath mode
- Single map size (could expand to larger neighborhood)

These can all be added as separate features after the MVP is live.

---

## PART 7: COMBAT TESTING (after basic loop is working)

### Weapon Types & Damage Values

| Weapon | Type | Damage | Attack Cooldown | Range |
|--------|------|--------|-----------------|-------|
| Pipe | Melee | 15 | 1.0s | 8 studs |
| Reinforced Pipe | Melee | 25 | 1.0s | 8 studs |
| Baseball Bat | Melee | 20 | 1.2s | 9 studs |
| Kitchen Knife | Melee | 12 | 0.6s | 5 studs |
| Pistol | Ranged | 35 | 0.5s | 100 studs |
| Shotgun | Ranged | 50 | 1.0s | 50 studs |

### How to Test Combat

1. **Get a weapon** — loot a House or Pharmacy container until you find Pipe, Bat, Knife, or Pistol
2. **Auto-equip** — when you pick up a weapon, it auto-equips (check top bar for `[PIPE]` etc.)
3. **Attack** — **Left-click** on a zombie to attack
4. **Melee** — walk close (within ~8 studs), left-click, watch tool swing animation + floating damage number
5. **Ranged** — aim at zombie, left-click, muzzle flash + raycast hit detection
6. **Ammo** — Pistol/Shotgun consume AMMO_BOX items (1 per shot); if no ammo, "NO AMMO!" floats
7. **Cooldown** — each weapon has a cooldown; don't spam-click

### Barricade Placement Test

1. **Craft a barricade** — at Safe House, use 3 Wood Planks → Wooden Barricade (or 2 Metal Sheets + 1 Scrap Metal → Metal Barricade)
2. **Enter placement mode** — press **B**
3. **Place** — click on the ground/doorway where you want it
4. **Cancel** — press **B** again or right-click to cancel placement
5. **Watch it work** — at night, zombies will attack the barricade and the health bar will decrease
6. **Destruction** — when HP hits 0, barricade breaks with debris effect

### Barricade Health

| Barricade | HP | Zombie Damage per Hit |
|-----------|----|-----------------------|
| Wooden Barricade | 100 | ~10 (Walker) / 30 (Brute) |
| Metal Barricade | 250 | ~10 (Walker) / 30 (Brute) |

### Quick Combat Test Sequence

1. Start game → wait for DAY
2. Loot House containers → find a Pipe and some food
3. Wait for WARNING → night starts
4. Approach a zombie → left-click to attack
5. Watch floating damage number and zombie HP decrease
6. Place a Wooden Barricade before night (at Safe House)
7. Let zombies attack the barricade → watch health bar decrease
8. If barricade breaks, you see destruction effect

### Debug Commands (add to chat, for testing)

These are NOT in the game yet — but if you want to test specific features, you can:
- Drop items manually via right-click on inventory slot
- Craft recipes via the crafting panel (C key at Safe House)
