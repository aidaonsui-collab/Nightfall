--[[
    BarricadeManager.server.lua
    Handles barricade placement, health, and zombie-vs-barricade combat.
    
    How it works:
    - Player has a BARICADE item (Wooden Barricade or Metal Barricade)
    - Player presses B near a door/window to place it
    - Barricade has HP, zombies attack it during night
    - When HP = 0, barricade breaks and is destroyed
    
    Place in ServerScriptService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent.GameConfig)

local activeBarricades = {} -- model -> { hp: number, maxHp: number, type: string }
local BARRICADE_HP = {
    WOODEN_BARRICADE = 100,
    METAL_BARRICADE = 250,
}

-- ============================================================
-- BARRICADE MODEL FACTORY
-- ============================================================
local function createBarricadeModel(barricadeType, position, facingAngle)
    local hp = BARRICADE_HP[barricadeType] or 100
    local model = Instance.new("Model")
    model.Name = "Barricade_" .. tostring(os.time())
    
    local isMetal = (barricadeType == "METAL_BARRICADE")
    
    -- Main panel
    local panel = Instance.new("Part")
    panel.Name = "Panel"
    panel.Size = Vector3.new(1, 6, 4)
    panel.Position = position
    panel.Anchored = true
    panel.CanCollide = true
    panel.Material = isMetal and Enum.Material.Metal or Enum.Material.Wood
    panel.Color = isMetal and Color3.fromRGB(100, 100, 110) or Color3.fromRGB(160, 120, 80)
    panel.Parent = model
    
    -- Cross beams
    local beam1 = Instance.new("Part")
    beam1.Name = "Beam1"
    beam1.Size = Vector3.new(4.2, 0.5, 0.5)
    beam1.Position = position + Vector3.new(0, 0, 0)
    beam1.Anchored = true
    beam1.CanCollide = false
    beam1.Material = panel.Material
    beam1.Color = panel.Color
    beam1.Parent = model
    
    local beam2 = Instance.new("Part")
    beam2.Name = "Beam2"
    beam2.Size = Vector3.new(4.2, 0.5, 0.5)
    beam2.Position = position + Vector3.new(0, 2, 0)
    beam2.Anchored = true
    beam2.CanCollide = false
    beam2.Material = panel.Material
    beam2.Color = panel.Color
    beam2.Parent = model
    
    local beam3 = Instance.new("Part")
    beam3.Name = "Beam3"
    beam3.Size = Vector3.new(4.2, 0.5, 0.5)
    beam3.Position = position + Vector3.new(0, -2, 0)
    beam3.Anchored = true
    beam3.CanCollide = false
    beam3.Material = panel.Material
    beam3.Color = panel.Color
    beam3.Parent = model
    
    model.PrimaryPart = panel
    
    -- Set facing direction
    if facingAngle then
        local cf = CFrame.new(position) * CFrame.Angles(0, math.rad(facingAngle), 0)
        model:SetPrimaryPartCFrame(cf)
    end
    
    -- Store HP and type as attributes
    model:SetAttribute("BarricadeType", barricadeType)
    model:SetAttribute("MaxHealth", hp)
    model:SetAttribute("CurrentHealth", hp)
    
    -- Health bar BillboardGui
    local billboard = Instance.new("BillboardGui")
    billboard.Name = "HealthBar"
    billboard.Size = UDim2.new(0, 80, 0, 12)
    billboard.StudsOffset = Vector3.new(0, 4, 0)
    billboard.AlwaysOnTop = true
    billboard.Parent = panel
    
    local bg = Instance.new("Frame")
    bg.Name = "Background"
    bg.Size = UDim2.new(1, 0, 1, 0)
    bg.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
    bg.BorderSizePixel = 0
    bg.Parent = billboard
    
    local fill = Instance.new("Frame")
    fill.Name = "Fill"
    fill.Size = UDim2.new(1, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(80, 200, 80)
    fill.BorderSizePixel = 0
    fill.Parent = bg
    
    local label = Instance.new("TextLabel")
    label.Name = "Label"
    label.Size = UDim2.new(1, 0, 1, 0)
    label.BackgroundTransparency = 1
    label.Text = tostring(hp) .. "/" .. tostring(hp)
    label.TextColor3 = Color3.fromRGB(255, 255, 255)
    label.TextSize = 10
    label.Font = Enum.Font.GothamBold
    label.Parent = billboard
    
    return model
end

-- ============================================================
-- BARRICADE MANAGER API
-- ============================================================
local BarricadeManager = {}

function BarricadeManager.place(player, barricadeItemId, position, facingAngle)
    local hp = BARRICADE_HP[barricadeItemId]
    if not hp then return false, "INVALID_BARRICADE_TYPE" end
    
    -- Verify player has the barricade item
    local PlayerDataManager = require(ServerStorage:FindFirstChild("PlayerDataManager"))
    if not PlayerDataManager.hasItem(player, barricadeItemId) then
        return false, "NO_ITEM"
    end
    
    -- Consume the item
    PlayerDataManager.removeItem(player, barricadeItemId, 1)
    
    -- Create the barricade model
    local barricadeFolder = workspace:FindFirstChild("Barricades")
    if not barricadeFolder then
        barricadeFolder = Instance.new("Folder")
        barricadeFolder.Name = "Barricades"
        barricadeFolder.Parent = workspace
    end
    
    local model = createBarricadeModel(barricadeItemId, position, facingAngle or 0)
    model.Parent = barricadeFolder
    
    -- Track it
    activeBarricades[model] = {
        hp = hp,
        maxHp = hp,
        type = barricadeItemId,
    }
    
    -- Notify all clients
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes then
        local BarricadePlaced = Remotes:FindFirstChild("BarricadePlaced")
        if BarricadePlaced then
            BarricadePlaced:FireAllClients(model.Name, barricadeItemId, position)
        end
    end
    
    -- Set up destruction handler
    model:GetPropertyChangedSignal("Parent"):Connect(function()
        if not model.Parent then
            activeBarricades[model] = nil
        end
    end)
    
    return true, model.Name
end

function BarricadeManager.damageBarricade(barricade, damage)
    local entry = activeBarricades[barricade]
    if not entry then return false end
    
    entry.hp = math.max(0, entry.hp - damage)
    barricade:SetAttribute("CurrentHealth", entry.hp)
    
    -- Update health bar UI
    local panel = barricade:FindFirstChild("Panel")
    if panel then
        local billboard = panel:FindFirstChild("HealthBar")
        if billboard then
            local fill = billboard:FindFirstChild("Background"):FindFirstChild("Fill")
            local label = billboard:FindFirstChild("Label")
            if fill then
                local pct = entry.hp / entry.maxHp
                fill.Size = UDim2.new(pct, 0, 1, 0)
                fill.BackgroundColor3 = pct > 0.5 and Color3.fromRGB(80, 200, 80)
                    or pct > 0.25 and Color3.fromRGB(200, 200, 80)
                    or Color3.fromRGB(200, 80, 80)
            end
            if label then
                label.Text = tostring(math.floor(entry.hp)) .. "/" .. tostring(entry.maxHp)
            end
        end
        
        -- Visual damage (turn more red/dark as HP drops)
        local dmgPct = 1 - (entry.hp / entry.maxHp)
        local r = panel.Color.R + (0.3 - panel.Color.R) * dmgPct * 0.5
        local g = panel.Color.G * (1 - dmgPct * 0.3)
        local b = panel.Color.B * (1 - dmgPct * 0.3)
        panel.Color = Color3.new(r, g, b)
    end
    
    -- Notify clients of damage
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes then
        local BarricadeDamaged = Remotes:FindFirstChild("BarricadeDamaged")
        if BarricadeDamaged then
            BarricadeDamaged:FireAllClients(barricade.Name, entry.hp, entry.maxHp)
        end
    end
    
    -- Check if destroyed
    if entry.hp <= 0 then
        BarricadeManager.destroyBarricade(barricade)
        return true -- destroyed
    end
    
    return false -- still standing
end

function BarricadeManager.destroyBarricade(barricade)
    local entry = activeBarricades[barricade]
    
    -- Notify clients
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes then
        local BarricadeDestroyed = Remotes:FindFirstChild("BarricadeDestroyed")
        if BarricadeDestroyed then
            BarricadeDestroyed:FireAllClients(barricade.Name)
        end
    end
    
    -- Play break effect (simple debris)
    local debris = Instance.new("Part")
    debris.Name = "Debris"
    debris.Size = Vector3.new(2, 2, 2)
    debris.Position = barricade.PrimaryPart and barricade.PrimaryPart.Position or Vector3.new(0, 0, 0)
    debris.Anchored = false
    debris.CanCollide = true
    debris.Material = barricade:GetAttribute("BarricadeType") == "METAL_BARRICADE"
        and Enum.Material.Metal or Enum.Material.Wood
    debris.Velocity = Vector3.new(math.random(-10, 10), 5, math.random(-10, 10))
    debris.Parent = workspace
    
    task.delay(0.5, function() debris:Destroy() end)
    
    activeBarricades[barricade] = nil
    barricade:Destroy()
end

-- ============================================================
-- ZOMBIE AI: ATTACK BARRICADES (integrates with zombie AI)
-- ============================================================
local function zombieAttackBarricades()
    -- Called every heartbeat
    local ZombieManager = ServerStorage:FindFirstChild("ZombieManager")
    local TimeManager = ServerStorage:FindFirstChild("TimeManager")
    
    -- Only active during night
    if not (TimeManager and require(TimeManager).isNight()) then return end
    
    for barricade, entry in pairs(activeBarricades) do
        if not barricade or not barricade.Parent then
            activeBarricades[barricade] = nil
            continue
        end
        
        local panel = barricade:FindFirstChild("Panel")
        if not panel then continue end
        
        local barricadePos = panel.Position
        
        -- Find nearest zombie within attack range of barricade
        local zombieFolder = workspace:FindFirstChild("Zombies")
        if not zombieFolder then continue end
        
        for _, zombie in ipairs(zombieFolder:GetChildren()) do
            if zombie:IsA("Model") then
                local zombieHrp = zombie:FindFirstChild("HumanoidRootPart")
                if not zombieHrp then continue end
                
                local dist = (zombieHrp.Position - barricadePos).Magnitude
                if dist <= 6 then -- attack range
                    local lastAttack = zombie:GetAttribute("LastBarricadeAttack") or 0
                    local now = os.clock()
                    local cooldown = 2.0
                    
                    if now - lastAttack >= cooldown then
                        zombie:SetAttribute("LastBarricadeAttack", now)
                        
                        -- Extra damage for Brute type
                        local zombieType = zombie:GetAttribute("ZombieType")
                        local bonusDmg = (zombieType == "BRUTE") and 30 or 10
                        
                        local destroyed = BarricadeManager.damageBarricade(barricade, bonusDmg)
                        
                        if destroyed then break end
                    end
                end
            end
        end
    end
end

RunService.Heartbeat:Connect(zombieAttackBarricades)

print("[BarricadeManager] Initialized")
return BarricadeManager
