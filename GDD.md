# NIGHTFALL — Zombie Survival

## Concept
Co-op survival horror in an abandoned suburban neighborhood. Scavenge by day, survive by night. Hunger/thirst add urgency, crafting lets you build defenses, and co-op means shared survival.

---

## Core Loop

```
[DAY] ~6 min — slow zombies, explore, loot, manage hunger/thirst
    ↓ 60s WARNING — siren, red sky, countdown on screen
[NIGHT] ~3 min — fast zombies, defend base, survive
    ↓
REPEAT — each night harder (+10% zombie stats)
```

---

## Player Stats

| Stat | Drain Rate | Death Condition |
|------|------------|-----------------|
| Health | Zombie hits, hunger=0, thirst=0 | 0 HP = death |
| Hunger | -1 per 10s always | <20 = -0.5 HP/s |
| Thirst | -1 per 8s always | <20 = -0.5 HP/s |

---

## Items

### Food & Drink
- Canned Food: +20 hunger
- Water Bottle: +15 thirst
- MRE Meal: +30 hunger + thirst
- Painkillers: heal 20 HP + remove "dizzy" status
- Bandage: heal 30 HP over 10s
- First-Aid Kit: heal 80 HP instantly

### Tools & Weapons
- Pipe: 15 dmg, melee, infinite
- Baseball Bat: 20 dmg, melee, infinite
- Kitchen Knife: 12 dmg, melee, infinite
- Pistol: 35 dmg, 12 ammo, ranged
- Shotgun: 50 dmg, 6 ammo, ranged

### Materials
- Wood Plank: barricade material
- Metal Sheet: strong barricade
- Scrap Metal: crafting ingredient
- Cloth: crafting ingredient

### Crafting Recipes (at Safe House)
- Wood Plank + Cloth = Bandage
- Wood Plank + Scrap Metal = Spike Trap (kills 1 zombie)
- Wood Plank x3 = Wooden Barricade (100 HP, slows zombies)
- Metal Sheet x2 + Scrap Metal = Metal Barricade (250 HP)
- Pipe + Scrap Metal = Reinforced Pipe (25 dmg)

---

## Map Layout

```
[SAFE HOUSE - center, spawn point]
     |
[Gas Station]---[Street]---[Pharmacy]
     |              |             |
[Supermarket]  [Street]  [House 1]
     |              |             |
[House 2]-------[Street]---[House 3]
                    |
               [House 4]
                    |
                 [woods]
                  ↑
           ZOMBIE SPAWN EDGE
```

Safe House has: crafting table, shared storage chest (30 slots), respawn point.

---

## Economy (GamePasses & DevProducts)

### GamePasses
| Name | Price | Effect |
|------|-------|--------|
| Survivor Pack | $0.99 | Start with Pipe, Bandage, Water Bottle |
| Expanded Backpack | $1.99 | 12 inventory slots (vs 6 default) |
| Double Resources | $0.99 | +50% better loot quality |
| Medic Bundle | $1.99 | Start with First-Aid Kit + Painkillers |

### DevProducts
| Name | Price | Effect |
|------|-------|--------|
| Full Heal | 80 Robux | Instant 100% HP |
| Emergency Crate | 50 Robux | Random 3 items (food + weapon) |
| Extra Life | 100 Robux | Revive token, respawn at night without losing items |
| Water + Canned Food | 30 Robux | +30 hunger, +20 thirst |

---

## UI Screens

1. **Main HUD** (always visible)
   - Top-left: Health / Hunger / Thirst bars (3 horizontal bars)
   - Top-center: Day counter + Night timer
   - Top-right: Inventory button (Tab to toggle)
   - Center: Warning countdown when 60s remain

2. **Inventory Panel** (Tab to open)
   - 6-slot grid (or 12 with GamePass)
   - Click item to use (food/medicine)
   - Right-click to drop
   - Drag to reorganize

3. **Crafting Panel** (E at Safe House)
   - Recipe list with required materials
   - Craft button per recipe
   - Shows what you have vs need

4. **Death Screen**
   - "YOU DIED" overlay
   - Respawn countdown or Extra Life prompt

---

## Zombie Types

**Walker (Day)** — slow, 40 HP, 10 dmg, wanders randomly
**Runner (Night)** — fast, 60 HP, 20 dmg, actively hunts players
**Brute (Night, Night 3+)** — large, 200 HP, 35 dmg, breaks barricades fast

Zombie stats scale +10% per night survived.

---

## MVP Scope (this build)

- Day/Night cycle with Lighting.ClockTime transitions
- 60s warning with siren sound + red UI countdown
- 2 zombie types (Walker/Runner), Brute as later addition
- 8 hunger/thirst/item system
- Basic inventory with 6 slots
- 4 craftable recipes
- Placeable wooden barricades
- Co-op (up to 8 players, shared data)
- Data persistence (ProfileService-style)
- Full HUD with health/hunger/thirst bars

**Post-MVP:** Metal barricades, more buildings, vehicles, permadeath mode, global leaderboard, cosmetic skins
