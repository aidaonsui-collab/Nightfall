# Nightfall v2.0 — Playtest Bug Report
**Date:** 2026-05-03  
**Tester:** Claude (automated playtest in Roblox Studio)  
**Session:** Night 0 full cycle (Day 1 → Warning → Night 0 → Dawn → Day 2)

---

## Fixes Applied ✅

**[FIXED] Right-click barricade cancel crash** — `MainClient.client.lua` line 782  
`game.UserInputType` → `input.UserInputType`

**[FIXED] BUG-1** — Death screen respawn: Added `LocalPlayer.CharacterAdded` handler in `MainClient.client.lua`

**[FIXED] BUG-2** — Timer doubling: Fixed `phaseStartTime = os.clock()` at lines 165, 167, 214 of `TimeManager.server.lua`

**[FIXED] BUG-3** — Loot terrain: Added `getGroundY()` raycast helper in `LootManager.server.lua` — containers now auto-position on terrain surface

**[FIXED] BUG-4** — PointLight accumulation: Destroy existing PointLight before adding new one in `revealLootContainer()`

**[IMPROVED] BUG-5** — Billboard labels now vary by container type (MEDIC, FOOD, SUPPLY, LOOT, SEARCH) with distinct colors

**[IMPROVED] E-key interaction**: E key now detects nearby loot containers (8-stud range) in addition to using inventory items. `PlayerInteract` remote added to GameManager + LootManager wired.

**[IMPROVED] Proximity hint UI**: On-screen `[E] Search` / `[E] Get Meds` etc. hint appears when player is near a loot container during DAY phase

**[IMPROVED] Crafting proximity**: C key respects proximity to `CraftingStation` parts in workspace (falls back to global access if none exist)

---

## Bugs Found (all resolved above)

### BUG-1 — CRITICAL: Death Screen Never Dismisses After Respawn
**File:** `StarterPlayer/StarterPlayerScripts/MainClient.client.lua`  
**Observed:** Character died at Night start. "YOU DIED — Inventory Lost — Respawning at Dawn" screen appeared. Dawn arrived, phase switched to DAY 2, but the death screen remained permanently. The character silhouette was visible moving behind the stuck overlay. All input blocked (`deathScreenActive = true` never resets).

**Root cause:** `PlayerDied.OnClientEvent` sets `deathScreenActive = true` and `DeathScreen.Enabled = true`, but there is no `CharacterAdded` or `PlayerRespawned` handler to reset these.

**Fix:**
```lua
-- Add near top of MainClient, after LocalPlayer is defined
LocalPlayer.CharacterAdded:Connect(function()
    deathScreenActive = false
    DeathScreen.Enabled = false
end)
```

---

### BUG-2 — HIGH: All Phase Timers Run 2× Too Long
**File:** `ServerScriptService/TimeManager.server.lua` — lines 165, 167, 214  
**Observed:**  
- DAY showed ~11:52 at start (configured: 360s = 6:00)  
- WARNING showed ~1:50 at start (configured: 60s = 1:00)  
- NIGHT showed ~5:47 at start (configured: 180s = 3:00)  

**Root cause:** `phaseStartTime` is initialized as `os.clock() + duration` instead of `os.clock()`. This makes `elapsed = now - phaseStartTime ≈ -duration` at phase start. Since `remaining = duration - elapsed = duration - (-duration) = 2 × duration`, every phase runs twice as long as configured, and phase completion (`elapsed >= duration`) fires after `2 × duration` seconds.

**Fix — three locations:**
```lua
-- Line 165 (advancePhase, WARNING case):
phaseStartTime = os.clock()          -- was: os.clock() + TIME.WARNING_DURATION

-- Line 167 (advancePhase, else):
phaseStartTime = os.clock()          -- was: os.clock() + duration

-- Line 214 (TimeManager.start):
phaseStartTime = os.clock()          -- was: os.clock() + TIME.DAY_DURATION
```

---

### BUG-3 — HIGH: Loot Containers Spawn Inside Terrain (Inaccessible)
**File:** `ServerScriptService/LootManager.server.lua` — `LOOT_LOCATIONS` table (lines 24–37)  
**Observed:** All SEARCH billboard labels were visible floating (AlwaysOnTop = true), but clicking on containers in the game viewport never triggered loot collection. No "[LootManager] Day loot spawned" message appeared in Output during any DAY phase, suggesting containers may not be successfully parented or the ClickDetectors are unreachable.

**Root cause:** All `LOOT_LOCATIONS` entries use hardcoded `Y = 1`:
```lua
{ name = "SafeHouse_Crate1", pos = Vector3.new(5, 1, 5), ... }
```
The actual map terrain and spawn platform appear to be at Y > 1 in many areas, placing container `Part`s inside or below terrain geometry. BillboardGuis with `AlwaysOnTop = true` render through terrain (making labels visible), but the container Parts and their ClickDetectors are buried — clicks pass through the terrain surface without reaching them.

**Fix:** Survey actual terrain height at each spawn position and update Y values to sit on the surface. Example approach:
```lua
-- Use Workspace:FindPartOnRay downward from a high Y to find ground level
-- then pos + Vector3.new(0, 1, 0) to sit the 2-stud-tall container on the surface
```
Also add an explicit print/warn if `container.Parent` fails to confirm containers are being added to workspace.

---

### BUG-4 — MEDIUM: PointLight Accumulates on Loot Respawn
**File:** `ServerScriptService/LootManager.server.lua` — `revealLootContainer()` lines 286–290  
**Observed:** Not directly visible in this session but code confirms it.

**Root cause:** Every time a container respawns (every 30s), `revealLootContainer` creates a new `PointLight` and parents it without removing the existing one:
```lua
local light = Instance.new("PointLight")
light.Parent = container   -- adds another light each cycle
```
After several respawn cycles, containers will accumulate multiple lights and glow increasingly bright.

**Fix:**
```lua
-- Remove existing light before adding new one
local existingLight = container:FindFirstChildOfClass("PointLight")
if existingLight then existingLight:Destroy() end
local light = Instance.new("PointLight")
light.Color = Color3.fromRGB(255, 200, 80)
light.Brightness = 1.5
light.Range = 10
light.Parent = container
```

---

### BUG-5 — LOW: Overlapping Container Billboard Labels ("SEASEARCH")
**Observed:** Multiple containers showed overlapping text: "SEASEARCH", "SEARCSEAR", "SISE/SE" etc. — two "SEARCH" billboard labels rendered slightly offset.

**Root cause:** This is a visual artifact from BUG-3. Two containers at nearby positions (e.g., `Pharmacy_Counter` at (-70, 1, 0) and `Pharmacy_Shelf1` at (-75, 1, 5)) are close enough that their `BillboardGui` labels overlap when viewed from certain camera angles. The labels say "SEARCH" for all containers regardless of location type. No duplicate label is being created in code — it's two separate containers' labels visually overlapping.

**Secondary issue:** All containers show "SEARCH" regardless of `locationType`. A `GasStation_Car` and a `House` container look identical. Consider varying the label text or billboard color by type (e.g., "LOOT" for cars, "SEARCH" for buildings, "MEDIC" for pharmacy).

---

## Working Systems ✅

- Phase transitions: DAY → WARNING → NIGHT → DAY (cycle correct)
- WARNING banner text and countdown display correctly  
- Night lighting: dramatic dark-red atmosphere on WARNING, full dark on NIGHT  
- "★ DAY 2" floating text on dawn transition  
- Night counter increments: Night 0 → Night 1 on new cycle  
- Zombie (RUNNER) entities spawn and are visible during NIGHT  
- Damage floaters: -20 numbers display during NIGHT  
- Death screen content: text, "Press R to use Extra Life Token" prompt  
- Crafting panel (C key): opens, shows all 5 recipes  
  - Bandage (2× Cloth)  
  - Spike Trap (3× Wood, 2× Scrap)  
  - Wood Barricade (4× Wood)  
  - Metal Barricade (3× Scrap)  
  - Reinforced Pipe (Pipe + 2× Scrap)  
- Hunger system: "STARVING!" indicator activates correctly  
- Inventory slots: visible, selectable (1–6 keys)  
- Q key (unequip): no crash when inventory empty  
- B key (barricade with empty inventory): no crash (returns silently)  

---

## Notes

**Loot interaction method:** Containers use `ClickDetector.MouseClick` (not E key). E key is bound to use/consume items or equip weapons from inventory. This may not be intuitive for players expecting E = interact. Consider adding a proximity prompt or E-key fallback for container interaction.

**Crafting proximity:** C key opens the crafting panel anywhere in the map, not just near a CraftingStation. Verify this is intentional design.

**DataStore errors:** All DataStore calls fail with `StudioAccessToApisNotAllowed` — expected behavior in Studio. The game falls back to defaults gracefully (PlayerDataManager loads default data).
