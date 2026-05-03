--[[
    MainClient.client.lua
    Nightfall client — HUD, input, combat, barricade placement.
    
    Combat:
    - Left-click to attack (melee or ranged depending on equipped weapon)
    - Weapons auto-equipped when collected (if none equipped)
    - Barricades: press B to enter placement mode, click to place
    
    Controls:
    - 1-6: select inventory slot
    - Tab: toggle inventory
    - E: interact with nearby loot container (within 8 studs) OR use/consume selected item
    - C: toggle crafting panel
    - B: toggle barricade placement mode
    - Left-click: attack (when weapon equipped) or place barricade (in placement mode)
    
    Place in StarterPlayer/StarterPlayerScripts as a LocalScript.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Debris = game:GetService("Debris")
local CAS = game:GetService("ContextActionService")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local Mouse = LocalPlayer:GetMouse()

local Remotes = ReplicatedStorage:WaitForChild("Remotes")

-- ============================================================
-- STATE
-- ============================================================
local currentPhase = "DAY"
local phaseTimeRemaining = 360
local nightCount = 0
local health = 100
local hunger = 100
local thirst = 100
local inventory = {}       -- array of { slot, itemId, name, type }
local maxInventorySlots = 6
local selectedSlot = 1
local equippedWeapon = nil  -- itemId of equipped weapon
local craftingPanelOpen = false
local deathScreenActive = false
local barricadePlacementMode = false

-- Weapon tool handles
local currentTool = nil
local isAttacking = false
local attackCooldown = 0

-- ============================================================
-- UI REFERENCES
-- ============================================================
local GameUi = PlayerGui:WaitForChild("GameUi")
local TopBar = GameUi:WaitForChild("TopBar")
local PhaseLabel = TopBar:WaitForChild("PhaseLabel")
local TimerLabel = TopBar:WaitForChild("TimerLabel")
local NightLabel = TopBar:WaitForChild("NightLabel")
local HealthBar = TopBar:WaitForChild("HealthBar")
local HungerBar = TopBar:WaitForChild("HungerBar")
local ThirstBar = TopBar:WaitForChild("ThirstBar")
local WeaponIndicator = TopBar:WaitForChild("WeaponIndicator")
local InventoryFrame = GameUi:WaitForChild("Inventory")
local CraftingPanel = GameUi:WaitForChild("CraftingPanel")
local WarningBanner = GameUi:WaitForChild("WarningBanner")
local DeathScreen = PlayerGui:WaitForChild("DeathScreen")
local FloatingTextFrame = GameUi:WaitForChild("FloatingText")
local BarricadePrompt = GameUi:WaitForChild("BarricadePrompt")

-- ============================================================
-- FLOATING TEXT
-- ============================================================
local function showFloatingText(text, color, worldPos)
    local camera = workspace.CurrentCamera
    if not camera then return end
    
    local screenPos, onScreen
    
    if worldPos then
        screenPos, onScreen = camera:WorldToScreenPoint(worldPos)
    else
        screenPos = Vector2.new(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2 - 50)
        onScreen = true
    end
    
    if not onScreen then return end
    
    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(0, 200, 0, 40)
    label.Position = UDim2.new(0, screenPos.X - 100, 0, screenPos.Y - 20)
    label.AnchorPoint = Vector2.new(0.5, 0.5)
    label.BackgroundTransparency = 1
    label.Text = text
    label.TextColor3 = color or Color3.fromRGB(255, 255, 255)
    label.TextSize = 26
    label.Font = Enum.Font.GothamBold
    label.Parent = FloatingTextFrame
    
    -- Animate upward + fade
    local tween = TweenService:Create(label, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
        Position = UDim2.new(0, screenPos.X - 100, 0, screenPos.Y - 80),
        TextTransparency = 1,
    })
    tween:Play()
    tween.Completed:Connect(function()
        label:Destroy()
    end)
    Debris:AddItem(label, 1.5)
end

-- ============================================================
-- HUD UPDATERS
-- ============================================================
local function updateHealthBar()
    local fill = HealthBar:FindFirstChild("Fill")
    if fill then
        fill.Size = UDim2.new(math.clamp(health / 100, 0, 1), 0, 1, 0)
    end
end

local function updateHungerBar()
    local fill = HungerBar:FindFirstChild("Fill")
    if fill then
        fill.Size = UDim2.new(math.clamp(hunger / 100, 0, 1), 0, 1, 0)
    end
end

local function updateThirstBar()
    local fill = ThirstBar:FindFirstChild("Fill")
    if fill then
        fill.Size = UDim2.new(math.clamp(thirst / 100, 0, 1), 0, 1, 0)
    end
end

local function updateInventorySlots()
    for i = 1, maxInventorySlots do
        local slot = InventoryFrame:FindFirstChild("Slot" .. i)
        if slot then
            local item = inventory[i]
            local itemLabel = slot:FindFirstChild("ItemLabel")
            local isWeapon = item and (item.type == "MELEE" or item.type == "RANGED")
            
            if item then
                slot.BackgroundColor3 = isWeapon and Color3.fromRGB(80, 60, 40) or Color3.fromRGB(70, 55, 45)
                if itemLabel then itemLabel.Text = item.name or item.itemId end
            else
                slot.BackgroundColor3 = Color3.fromRGB(45, 38, 32)
                if itemLabel then itemLabel.Text = "" end
            end
            
            slot.BorderColor3 = (i == selectedSlot) and Color3.fromRGB(255, 200, 50) or Color3.fromRGB(80, 70, 60)
            slot.BorderSizePixel = (i == selectedSlot) and 3 or 1
        end
    end
    
    local slotCount = InventoryFrame:FindFirstChild("SlotCount")
    if slotCount then slotCount.Text = tostring(maxInventorySlots) end
end

local function updateWeaponIndicator()
    if equippedWeapon then
        WeaponIndicator.Text = "[" .. equippedWeapon .. "]"
    else
        WeaponIndicator.Text = ""
    end
end

-- ============================================================
-- WEAPON / COMBAT SYSTEM
-- ============================================================
local MELEE_WEAPONS = {
    PIPE = { damage = 15, range = 8, cooldown = 1.0, swingTime = 0.3 },
    REINFORCED_PIPE = { damage = 25, range = 8, cooldown = 1.0, swingTime = 0.3 },
    BASEBALL_BAT = { damage = 20, range = 9, cooldown = 1.2, swingTime = 0.4 },
    KITCHEN_KNIFE = { damage = 12, range = 5, cooldown = 0.6, swingTime = 0.2 },
}

local RANGED_WEAPONS = {
    PISTOL = { damage = 35, range = 100, cooldown = 0.5 },
    SHOTGUN = { damage = 50, range = 50, cooldown = 1.0 },
}

local function getWeaponData(itemId)
    return MELEE_WEAPONS[itemId] or RANGED_WEAPONS[itemId]
end

local function autoEquipWeapon(itemId)
    if not MELEE_WEAPONS[itemId] and not RANGED_WEAPONS[itemId] then return end
    
    -- Unequip current if any
    if currentTool then
        currentTool:Destroy()
        currentTool = nil
    end
    
    equippedWeapon = itemId
    updateWeaponIndicator()
    
    -- Create a Tool for animation purposes
    local tool = Instance.new("Tool")
    tool.Name = itemId
    tool.RequiresHandle = true
    tool.CanBeDropped = false
    tool.Grip = CFrame.new(0, 0, 0) * CFrame.Angles(math.rad(-90), 0, 0)
    
    local handle = Instance.new("Part")
    handle.Name = "Handle"
    handle.Size = Vector3.new(1, 1, 4)
    handle.Material = (itemId == "PISTOL" or itemId == "SHOTGUN") and Enum.Material.Metal or Enum.Material.Metal
    handle.Color = (itemId == "BASEBALL_BAT") and Color3.fromRGB(200, 160, 80)
        or (itemId == "KITCHEN_KNIFE") and Color3.fromRGB(180, 180, 190)
        or Color3.fromRGB(120, 120, 130)
    handle.CanCollide = false
    handle.Parent = tool
    
    tool.Parent = LocalPlayer.Character
    
    currentTool = tool
    
    -- Play equip animation
    local tween = TweenService:Create(handle, TweenInfo.new(0.2), {
        Size = Vector3.new(1, 1, 4),
    })
    tween:Play()
    
    print("[Client] Equipped: " .. itemId)
end

local function performMeleeAttack()
    if isAttacking or not equippedWeapon then return end
    
    local weaponData = MELEE_WEAPONS[equippedWeapon]
    if not weaponData then return end
    
    if attackCooldown > 0 then return end
    
    isAttacking = true
    attackCooldown = weaponData.cooldown
    
    -- Animate the tool swing
    if currentTool then
        local handle = currentTool:FindFirstChild("Handle")
        if handle then
            -- Swing up then down
            local t1 = TweenService:Create(handle, TweenInfo.new(weaponData.swingTime / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
                CFrame = handle.CFrame * CFrame.Angles(math.rad(-60), 0, 0),
            })
            t1:Play()
            t1.Completed:Connect(function()
                local t2 = TweenService:Create(handle, TweenInfo.new(weaponData.swingTime / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
                    CFrame = handle.CFrame * CFrame.Angles(math.rad(30), 0, 0),
                })
                t2:Play()
            end)
        end
    end
    
    -- Find zombie under mouse
    local zombieUnderMouse = Mouse.Target
    if zombieUnderMouse then
        local zombieModel = zombieUnderMouse.Parent
        if zombieModel and zombieModel:IsA("Model") and zombieModel:GetAttribute("ZombieType") then
            local ZombieHit = Remotes:WaitForChild("ZombieHit")
            local PlayerAttack = Remotes:WaitForChild("PlayerAttack")
            PlayerAttack:FireServer(zombieModel.Name)
        end
    end
    
    task.delay(weaponData.cooldown, function()
        isAttacking = false
    end)
    
    task.spawn(function()
        while attackCooldown > 0 do
            task.wait(0.1)
            attackCooldown = math.max(0, attackCooldown - 0.1)
        end
    end)
end

local function performRangedAttack()
    if isAttacking or not equippedWeapon then return end
    
    local weaponData = RANGED_WEAPONS[equippedWeapon]
    if not weaponData then return end
    
    if attackCooldown > 0 then return end
    
    -- Check ammo
    local hasAmmo = false
    for _, entry in ipairs(inventory) do
        if entry.itemId == "AMMO_BOX" and entry.count > 0 then
            hasAmmo = true
            break
        end
    end
    if not hasAmmo then
        showFloatingText("NO AMMO!", Color3.fromRGB(255, 100, 100))
        return
    end
    
    isAttacking = true
    attackCooldown = weaponData.cooldown
    
    -- Visual: muzzle flash
    if currentTool then
        local handle = currentTool:FindFirstChild("Handle")
        if handle then
            local flash = Instance.new("PointLight")
            flash.Color = Color3.fromRGB(255, 200, 50)
            flash.Brightness = 5
            flash.Range = 10
            flash.Parent = handle
            Debris:AddItem(flash, 0.1)
            
            -- Recoil
            local tween = TweenService:Create(handle, TweenInfo.new(0.1), {
                CFrame = handle.CFrame * CFrame.new(0, 0, 0.5),
            })
            tween:Play()
        end
    end
    
    -- Raycast from camera
    local camera = workspace.CurrentCamera
    local ray = Ray.new(camera.CFrame.Position, camera.CFrame.LookVector * weaponData.range)
    local hit, pos = workspace:FindPartOnRay(ray, LocalPlayer.Character)
    
    -- Find zombie in path (if ray hit a zombie, deal damage)
    if hit then
        local zombieModel = hit.Parent
        if zombieModel and zombieModel:IsA("Model") and zombieModel:GetAttribute("ZombieType") then
            local PlayerAttack = Remotes:WaitForChild("PlayerAttack")
            PlayerAttack:FireServer(zombieModel.Name)
        end
    end
    
    -- Use ammo (1 box per shot, client optimistically removes it)
    for i, entry in ipairs(inventory) do
        if entry.itemId == "AMMO_BOX" then
            entry.count = entry.count - 1
            if entry.count <= 0 then
                table.remove(inventory, i)
            end
            break
        end
    end
    updateInventorySlots()
    
    task.delay(weaponData.cooldown, function()
        isAttacking = false
    end)
    
    task.spawn(function()
        while attackCooldown > 0 do
            task.wait(0.1)
            attackCooldown = math.max(0, attackCooldown - 0.1)
        end
    end)
end

-- ============================================================
-- BARRICADE PLACEMENT SYSTEM
-- ============================================================
local BARICADE_ITEMS = {
    WOODEN_BARRICADE = true,
    METAL_BARRICADE = true,
}

local function enterBarricadePlacementMode()
    if barricadePlacementMode then
        -- Exit placement mode
        barricadePlacementMode = false
        BarricadePrompt.Visible = false
        Mouse.Icon = "rbxasset://textures/AisenAO/cursors.png"
        return
    end
    
    -- Check if player has a barricade item
    local hasBarricade = false
    local barricadeItem = nil
    for _, entry in ipairs(inventory) do
        if BARICADE_ITEMS[entry.itemId] then
            hasBarricade = true
            barricadeItem = entry.itemId
            break
        end
    end
    
    if not hasBarricade then
        showFloatingText("No barricades in inventory!", Color3.fromRGB(255, 200, 100))
        return
    end
    
    barricadePlacementMode = true
    BarricadePrompt.Visible = true
    BarricadePrompt.TextLabel.Text = "[B] Place Barricade — Click to place, B to cancel"
    Mouse.Icon = "rbxasset://textures/AisenAO/cursors.png" -- crosshair
    
    showFloatingText("Click where to place", Color3.fromRGB(200, 200, 100))
end

local function placeBarricade()
    if not barricadePlacementMode then return end
    
    local targetPos = Mouse.Hit.Position
    local targetSurface = Mouse.TargetSurface
    
    -- Determine facing angle based on where player clicked
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    
    local lookDir = (targetPos - hrp.Position).Unit
    local facingAngle = math.deg(math.atan2(-lookDir.X, -lookDir.Z))
    
    -- Find which barricade item player has
    local barricadeItem = nil
    for _, entry in ipairs(inventory) do
        if BARICADE_ITEMS[entry.itemId] then
            barricadeItem = entry.itemId
            break
        end
    end
    
    if not barricadeItem then
        barricadePlacementMode = false
        BarricadePrompt.Visible = false
        return
    end
    
    -- Fire server
    local BarricadePlace = Remotes:WaitForChild("BarricadePlace")
    BarricadePlace:FireServer(barricadeItem, targetPos, facingAngle)
    
    -- Remove from local inventory
    for i, entry in ipairs(inventory) do
        if entry.itemId == barricadeItem then
            table.remove(inventory, i)
            break
        end
    end
    updateInventorySlots()
    
    -- Exit placement mode after placing
    barricadePlacementMode = false
    BarricadePrompt.Visible = false
    Mouse.Icon = "rbxasset://textures/AisenAO/cursors.png"
end

-- ============================================================
-- REMOTE EVENT HANDLERS
-- ============================================================

-- InitPlayerData
local InitPlayerData = Remotes:WaitForChild("InitPlayerData")
InitPlayerData.OnClientEvent:Connect(function(data)
    health = data.health
    hunger = data.hunger or 100
    thirst = data.thirst or 100
    inventory = {}
    for i, entry in ipairs(data.inventory or {}) do
        inventory[i] = entry
    end
    maxInventorySlots = data.maxSlots or 6
    nightCount = data.nightsSurvived or 0
    
    updateHealthBar()
    updateHungerBar()
    updateThirstBar()
    updateInventorySlots()
    NightLabel.Text = "Night " .. nightCount
end)

-- UpdateStats
local UpdateStats = Remotes:WaitForChild("UpdateStats")
UpdateStats.OnClientEvent:Connect(function(data)
    local oldHealth = health
    health = data.health
    hunger = data.hunger or hunger
    thirst = data.thirst or thirst
    
    updateHealthBar()
    updateHungerBar()
    updateThirstBar()
    
    if data.source == "ZOMBIE_HIT" then
        local flash = Instance.new("Frame")
        flash.Size = UDim2.new(1, 0, 1, 0)
        flash.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
        flash.BackgroundTransparency = 0.6
        flash.ZIndex = 20
        flash.Parent = GameUi
        TweenService:Create(flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
        flash:GetPropertyChangedSignal("BackgroundTransparency"):Connect(function()
            if flash.BackgroundTransparency >= 1 then flash:Destroy() end
        end)
        
        if data.zombiePos then
            showFloatingText("-" .. tostring(data.damage or 10), Color3.fromRGB(255, 80, 80), data.zombiePos)
        else
            showFloatingText("-" .. tostring(data.damage or 10), Color3.fromRGB(255, 80, 80))
        end
        
    elseif data.source == "STARVATION" then
        showFloatingText("STARVING!", Color3.fromRGB(255, 100, 50))
        
    elseif data.source == "DAWN_HEAL" then
        showFloatingText("DAWN — Healed to 50%", Color3.fromRGB(100, 255, 100))
    end
end)

-- PhaseUpdate
local PhaseUpdate = Remotes:WaitForChild("PhaseUpdate")
PhaseUpdate.OnClientEvent:Connect(function(data)
    currentPhase = data.phase
    phaseTimeRemaining = data.timeRemaining
    nightCount = data.nightCount
    
    PhaseLabel.Text = data.phase
    NightLabel.Text = "Night " .. nightCount
    
    if data.phase == "WARNING" then
        WarningBanner.Visible = true
        WarningBanner.TextLabel.Text = "⚠ NIGHT IN " .. data.timeRemaining .. "s — FIND SHELTER! ⚠"
        WarningBanner.TextLabel.TextColor3 = Color3.fromRGB(255, 50, 50)
        
        -- Pulse animation
        local pulseTween = TweenService:Create(WarningBanner.TextLabel, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, true), {
            TextSize = 28,
        })
        pulseTween:Play()
        
        -- Play siren sound (client-side)
        local siren = Instance.new("Sound")
        siren.SoundId = "rbxassetid://9125402735" -- placeholder siren
        siren.Volume = 0.8
        siren.Looped = true
        siren.Parent = workspace
        siren:Play()
        task.delay(data.timeRemaining, function()
            siren:Stop()
            siren:Destroy()
        end)
        
    elseif data.phase == "NIGHT" then
        WarningBanner.Visible = false
        local nightTint = GameUi:FindFirstChild("NightTint")
        if nightTint then nightTint.Visible = true end
        
    elseif data.phase == "DAY" then
        WarningBanner.Visible = false
        local nightTint = GameUi:FindFirstChild("NightTint")
        if nightTint then nightTint.Visible = false end
        showFloatingText("☀ DAY " .. (nightCount + 1), Color3.fromRGB(100, 255, 100))
    end
end)

-- WarningCountdown
local WarningCountdown = Remotes:WaitForChild("WarningCountdown")
WarningCountdown.OnClientEvent:Connect(function(seconds)
    if WarningBanner.Visible then
        WarningBanner.TextLabel.Text = "⚠ NIGHT IN " .. seconds .. "s ⚠"
    end
end)

-- LootResult
local LootResult = Remotes:WaitForChild("LootResult")
LootResult.OnClientEvent:Connect(function(data)
    if data.success then
        showFloatingText("+" .. data.itemName, Color3.fromRGB(255, 220, 100))
        
        -- Auto-equip weapon if no weapon equipped
        local isWeapon = MELEE_WEAPONS[data.itemId] or RANGED_WEAPONS[data.itemId]
        if isWeapon and not equippedWeapon then
            autoEquipWeapon(data.itemId)
        end
        
        -- Add to local inventory
        table.insert(inventory, { itemId = data.itemId, name = data.itemName, type = data.itemType })
        updateInventorySlots()
    else
        showFloatingText("FULL!", Color3.fromRGB(255, 100, 100))
    end
end)

-- CraftingComplete
local CraftingComplete = Remotes:WaitForChild("CraftingComplete")
CraftingComplete.OnClientEvent:Connect(function(data)
    if data.success ~= false then
        showFloatingText("Crafted: " .. (data.resultItemName or "Item"), Color3.fromRGB(150, 220, 255))
        updateInventorySlots()
        
        -- Auto-equip if it's a weapon
        if data.resultItemId and (MELEE_WEAPONS[data.resultItemId] or RANGED_WEAPONS[data.resultItemId]) then
            if not equippedWeapon then
                -- Find it in inventory and auto-equip
                for _, entry in ipairs(inventory) do
                    if entry.itemId == data.resultItemId then
                        autoEquipWeapon(data.resultItemId)
                        break
                    end
                end
            end
        end
    else
        showFloatingText("FAIL: " .. (data.reason or "?"), Color3.fromRGB(255, 100, 100))
    end
end)

-- PlayerDied
local PlayerDied = Remotes:WaitForChild("PlayerDied")
PlayerDied.OnClientEvent:Connect(function(data)
    deathScreenActive = true
    DeathScreen.Enabled = true
    
    -- Unequip weapon on death
    if currentTool then
        currentTool:Destroy()
        currentTool = nil
    end
    equippedWeapon = nil
    updateWeaponIndicator()
    
    local respawnText = DeathScreen:FindFirstChild("RespawnText")
    if respawnText then
        respawnText.Text = data.hasReviveToken
            and "EXTRA LIFE TOKEN — Respawning now..."
            or "YOU DIED — Inventory Lost — Respawning at Dawn"
    end
end)

-- Dismiss death screen on respawn (BUG-1 fix)
LocalPlayer.CharacterAdded:Connect(function()
    deathScreenActive = false
    DeathScreen.Enabled = false
end)

-- ZombieHit (from CombatManager — floating damage)
local ZombieHit = Remotes:WaitForChild("ZombieHit")
ZombieHit.OnClientEvent:Connect(function(data)
    -- Show floating damage number on the zombie
    local zombieFolder = workspace:FindFirstChild("Zombies")
    if zombieFolder then
        local zombie = zombieFolder:FindFirstChild(data.zombieName)
        if zombie then
            local hrp = zombie:FindFirstChild("HumanoidRootPart")
            if hrp then
                showFloatingText("-" .. tostring(data.damage), Color3.fromRGB(255, 150, 50), hrp.Position + Vector3.new(0, 3, 0))
            end
            
            -- Flash zombie red briefly
            local body = zombie:FindFirstChild("HumanoidRootPart")
            if body then
                local origColor = body.Color
                body.Color = Color3.fromRGB(255, 50, 50)
                task.delay(0.1, function()
                    if body and body.Parent then
                        body.Color = origColor
                    end
                end)
            end
        end
    end
    
    if data.killed then
        showFloatingText("KILLED!", Color3.fromRGB(100, 255, 100))
    end
end)

-- BarricadePlaced
local BarricadePlaced = Remotes:WaitForChild("BarricadePlaced")
BarricadePlaced.OnClientEvent:Connect(function(barricadeName, barricadeType, position)
    showFloatingText("Barricade placed!", Color3.fromRGB(200, 180, 100))
end)

-- BarricadeDamaged
local BarricadeDamaged = Remotes:WaitForChild("BarricadeDamaged")
BarricadeDamaged.OnClientEvent:Connect(function(barricadeName, hp, maxHp)
    -- Update health bar (handled server-side via model, but play sound)
    local hit = Instance.new("Sound")
    hit.SoundId = "rbxassetid://9125402735"
    hit.Volume = 0.5
    hit.Parent = workspace
    hit:Play()
    hit.Ended:Connect(function() hit:Destroy() end)
end)

-- BarricadeDestroyed
local BarricadeDestroyed = Remotes:WaitForChild("BarricadeDestroyed")
BarricadeDestroyed.OnClientEvent:Connect(function(barricadeName)
    showFloatingText("BARRICADE DESTROYED!", Color3.fromRGB(255, 80, 80))
    
    local breakSound = Instance.new("Sound")
    breakSound.SoundId = "rbxassetid://9125402735"
    breakSound.Volume = 0.8
    breakSound.Parent = workspace
    breakSound:Play()
    breakSound.Ended:Connect(function() breakSound:Destroy() end)
end)

-- ============================================================
-- INPUT HANDLING
-- ============================================================
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if deathScreenActive then return end
    
    -- Number keys: select inventory slot
    if input.KeyCode == Enum.KeyCode.One then selectedSlot = 1 updateInventorySlots()
    elseif input.KeyCode == Enum.KeyCode.Two then selectedSlot = 2 updateInventorySlots()
    elseif input.KeyCode == Enum.KeyCode.Three then selectedSlot = 3 updateInventorySlots()
    elseif input.KeyCode == Enum.KeyCode.Four then selectedSlot = 4 updateInventorySlots()
    elseif input.KeyCode == Enum.KeyCode.Five then selectedSlot = 5 updateInventorySlots()
    elseif input.KeyCode == Enum.KeyCode.Six then selectedSlot = 6 updateInventorySlots()
    
    -- Tab: toggle inventory
    elseif input.KeyCode == Enum.KeyCode.Tab then
        InventoryFrame.Visible = not InventoryFrame.Visible
        craftingPanelOpen = false
        CraftingPanel.Visible = false
    
    -- E: interact with nearby loot container OR use/consume selected item
    elseif input.KeyCode == Enum.KeyCode.E then
        -- Gameplay improvement: E key first checks for nearby loot containers
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local interacted = false
        if hrp and currentPhase == "DAY" then
            local lootFolder = workspace:FindFirstChild("LootContainers")
            if lootFolder then
                local closest, closestDist = nil, 8  -- 8-stud reach
                for _, container in ipairs(lootFolder:GetChildren()) do
                    if container:IsA("BasePart") and container:GetAttribute("HasLoot") then
                        local dist = (container.Position - hrp.Position).Magnitude
                        if dist < closestDist then
                            closest = container
                            closestDist = dist
                        end
                    end
                end
                if closest then
                    -- Fire the same remote as ClickDetector
                    local locationName = closest:GetAttribute("LocationName")
                    if locationName then
                        local PlayerInteract = Remotes:FindFirstChild("PlayerInteract")
                        if PlayerInteract then
                            PlayerInteract:FireServer(locationName)
                            interacted = true
                        end
                    end
                end
            end
        end
        if not interacted then
            -- Fall back to use/consume selected item
            local item = inventory[selectedSlot]
            if not item then return end
            if item.type == "FOOD" or item.type == "DRINK" or item.type == "MEDICINE" then
                local UseItem = Remotes:WaitForChild("UseItem")
                UseItem:FireServer(selectedSlot)
                table.remove(inventory, selectedSlot)
                updateInventorySlots()
            elseif MELEE_WEAPONS[item.itemId] or RANGED_WEAPONS[item.itemId] then
                autoEquipWeapon(item.itemId)
            end
        end
    
    -- C: toggle crafting panel (gameplay improvement: proximity check if CraftingStation exists)
    elseif input.KeyCode == Enum.KeyCode.C then
        local canCraft = true
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local craftStation = workspace:FindFirstChild("CraftingStation")
        if craftStation and hrp then
            local dist = (craftStation.Position - hrp.Position).Magnitude
            if dist > 15 then
                canCraft = false
                showFloatingText("Must be near a Workbench to craft!", Color3.fromRGB(255, 100, 100))
            end
        end
        -- If no CraftingStation in world, crafting works anywhere (backward compat)
        if canCraft then
            craftingPanelOpen = not craftingPanelOpen
            CraftingPanel.Visible = craftingPanelOpen
        end
    
    -- B: toggle barricade placement
    elseif input.KeyCode == Enum.KeyCode.B then
        enterBarricadePlacementMode()
    
    -- Q: unequip weapon
    elseif input.KeyCode == Enum.KeyCode.Q then
        if equippedWeapon then
            if currentTool then
                currentTool:Destroy()
                currentTool = nil
            end
            equippedWeapon = nil
            updateWeaponIndicator()
            showFloatingText("Weapon unequipped", Color3.fromRGB(200, 200, 200))
        end
    end
end)

-- Left mouse button: attack OR place barricade
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if deathScreenActive then return end
    
    if input.UserInputType == Enum.UserInputType.MouseButton1 then
        if barricadePlacementMode then
            placeBarricade()
        elseif equippedWeapon then
            if MELEE_WEAPONS[equippedWeapon] then
                performMeleeAttack()
            elseif RANGED_WEAPONS[equippedWeapon] then
                performRangedAttack()
            end
        end
    end
end)

-- Right mouse button: secondary (cancel barricade placement)
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        if barricadePlacementMode then
            barricadePlacementMode = false
            BarricadePrompt.Visible = false
            showFloatingText("Barricade placement cancelled", Color3.fromRGB(200, 200, 200))
        end
    end
end)

-- Inventory slot click
for i = 1, 12 do
    local slot = InventoryFrame:FindFirstChild("Slot" .. i)
    if slot then
        slot.MouseButton1Click:Connect(function()
            selectedSlot = i
            updateInventorySlots()
            
            -- Auto-equip weapon on click
            local item = inventory[i]
            if item and (MELEE_WEAPONS[item.itemId] or RANGED_WEAPONS[item.itemId]) then
                autoEquipWeapon(item.itemId)
            end
        end)
        
        slot.MouseButton2Click:Connect(function()
            local item = inventory[i]
            if not item then return end
            
            -- Drop item
            local DropItem = Remotes:WaitForChild("DropItem")
            DropItem:FireServer(i)
            table.remove(inventory, i)
            updateInventorySlots()
            
            if equippedWeapon == item.itemId then
                if currentTool then
                    currentTool:Destroy()
                    currentTool = nil
                end
                equippedWeapon = nil
                updateWeaponIndicator()
            end
            
            showFloatingText("Dropped: " .. item.name, Color3.fromRGB(200, 200, 200))
        end)
    end
end

-- ============================================================
-- PROXIMITY INTERACT HINT (Gameplay improvement: shows "Press E" near containers)
-- ============================================================
local interactHint = Instance.new("ScreenGui")
interactHint.Name = "InteractHint"
interactHint.ResetOnSpawn = false
interactHint.Parent = PlayerGui

local hintFrame = Instance.new("Frame")
hintFrame.Size = UDim2.new(0, 220, 0, 40)
hintFrame.AnchorPoint = Vector2.new(0.5, 1)
hintFrame.Position = UDim2.new(0.5, 0, 0.85, 0)
hintFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
hintFrame.BackgroundTransparency = 0.4
hintFrame.BorderSizePixel = 0
hintFrame.Visible = false
hintFrame.Parent = interactHint

local hintLabel = Instance.new("TextLabel")
hintLabel.Size = UDim2.new(1, 0, 1, 0)
hintLabel.BackgroundTransparency = 1
hintLabel.TextColor3 = Color3.fromRGB(255, 220, 120)
hintLabel.Font = Enum.Font.GothamBold
hintLabel.TextScaled = true
hintLabel.Text = "[E] Search"
hintLabel.Parent = hintFrame

-- ============================================================
-- CLOCK TICK + PROXIMITY CHECK
-- ============================================================
RunService.Heartbeat:Connect(function(dt)
    if phaseTimeRemaining > 0 then
        phaseTimeRemaining = phaseTimeRemaining - dt
        local mins = math.floor(phaseTimeRemaining / 60)
        local secs = math.floor(phaseTimeRemaining % 60)
        TimerLabel.Text = string.format("%d:%02d", mins, secs)
        if phaseTimeRemaining < 0 then phaseTimeRemaining = 0 end
    end

    -- Show/hide proximity interact hint
    if not deathScreenActive and currentPhase == "DAY" then
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local lootFolder = workspace:FindFirstChild("LootContainers")
        if hrp and lootFolder then
            local nearest, nearestDist = nil, 8
            for _, container in ipairs(lootFolder:GetChildren()) do
                if container:IsA("BasePart") and container:GetAttribute("HasLoot") then
                    local dist = (container.Position - hrp.Position).Magnitude
                    if dist < nearestDist then
                        nearest = container
                        nearestDist = dist
                    end
                end
            end
            if nearest then
                local locType = nearest:GetAttribute("LocationType") or "HOUSE"
                local HINT_LABELS = {
                    PHARMACY = "[E] Get Meds",
                    GAS_STATION = "[E] Loot",
                    CAR = "[E] Search Car",
                    SAFEHOUSE = "[E] Open Supply",
                    SUPERMARKET = "[E] Get Food",
                }
                hintLabel.Text = HINT_LABELS[locType] or "[E] Search"
                hintFrame.Visible = true
            else
                hintFrame.Visible = false
            end
        else
            hintFrame.Visible = false
        end
    else
        hintFrame.Visible = false
    end
end)

print("[MainClient] Nightfall combat client initialized")
