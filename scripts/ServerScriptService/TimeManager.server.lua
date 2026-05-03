--[[
    TimeManager.server.lua
    Controls day/night cycle, phase transitions, and lighting.
    Server-authoritative. Broadcasts phase changes to all clients.
    
    Cycle: DAY (6 min) → WARNING (1 min) → NIGHT (3 min) → repeat
    
    Place in ServerScriptService.
]]

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")

local GameConfig = require(script.Parent.GameConfig)

local PHASES = { "DAY", "WARNING", "NIGHT" }
local TIME = GameConfig.TIME

-- State
local currentPhaseIndex = 1
local phaseStartTime = 0
local nightCount = 0
local isRunning = false

-- External manager references
local ZombieManagerRef = nil
local LootManagerRef = nil

-- Remotes
local Remotes = nil

local TimeManager = {}

function TimeManager.setReferences(zombieMgr, lootMgr)
    ZombieManagerRef = zombieMgr
    LootManagerRef = lootMgr
end

local function applyLightingPhase(phaseName)
    local lightingConfig = GameConfig.LIGHTING[phaseName]
    if not lightingConfig then return end

    local tweenInfo = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
    
    local tweenAmbient = RunService:CreateTween(
        Lighting,
        tweenInfo,
        { Ambient = lightingConfig.Ambient }
    )
    local tweenBrightness = RunService:CreateTween(
        Lighting,
        tweenInfo,
        { Brightness = lightingConfig.Brightness }
    )
    local tweenOutdoorAmbient = RunService:CreateTween(
        Lighting,
        tweenInfo,
        { OutdoorAmbient = lightingConfig.OutdoorAmbient }
    )
    local tweenClockTime = RunService:CreateTween(
        Lighting,
        tweenInfo,
        { ClockTime = lightingConfig.ClockTime }
    )
    local tweenFogColor = RunService:CreateTween(
        Lighting,
        tweenInfo,
        { FogColor = lightingConfig.FogColor }
    )
    local tweenFogEnd = RunService:CreateTween(
        Lighting,
        tweenInfo,
        { FogEnd = lightingConfig.FogEnd }
    )

    tweenAmbient:Play()
    tweenBrightness:Play()
    tweenOutdoorAmbient:Play()
    tweenClockTime:Play()
    tweenFogColor:Play()
    tweenFogEnd:Play()
end

local function broadcastPhase(phaseName, timeRemaining)
    if not Remotes then return end
    
    Remotes.PhaseUpdate:FireAllClients({
        phase = phaseName,
        timeRemaining = timeRemaining,
        nightCount = nightCount,
    })
end

local function broadcastWarning(seconds)
    if not Remotes then return end
    Remotes.WarningCountdown:FireAllClients(seconds)
end

local function onPhaseEnter(phaseName)
    print("[TimeManager] Phase: " .. phaseName .. " | Night " .. nightCount)
    
    -- Apply visual lighting
    applyLightingPhase(phaseName)

    -- Phase-specific actions
    if phaseName == "DAY" then
        -- End of night: heal surviving players
        local Players = game:GetService("Players")
        local PlayerDataManager = nil
        local dm = game.ServerStorage:FindFirstChild("PlayerDataManager")
        if dm then PlayerDataManager = require(dm) end
        
        for _, player in ipairs(Players:GetPlayers()) do
            if PlayerDataManager then
                local currentHealth = PlayerDataManager.getHealth(player)
                local healAmount = GameConfig.PLAYER.MAX_HEALTH * GameConfig.PLAYER.RESPAWN_HEAL_PERCENT
                PlayerDataManager.setHealth(player, healAmount)
                
                local Remotes2 = game.ReplicatedStorage:FindFirstChild("Remotes")
                if Remotes2 then
                    local UpdateStats = Remotes2:FindFirstChild("UpdateStats")
                    if UpdateStats then
                        UpdateStats:FireClient(player, {
                            health = healAmount,
                            hunger = PlayerDataManager.getHunger(player),
                            thirst = PlayerDataManager.getThirst(player),
                            source = "DAWN_HEAL",
                        })
                    end
                end
            end
        end
        
        if ZombieManagerRef then ZombieManagerRef.endNight() end
        if LootManagerRef then LootManagerRef.startDayLoot() end
        
    elseif phaseName == "WARNING" then
        -- Despawn day loot
        if LootManagerRef then LootManagerRef.despawnAllLoot() end
        -- Notify all clients (siren sound handled client-side)
        
    elseif phaseName == "NIGHT" then
        -- Start zombie spawning
        if ZombieManagerRef then
            ZombieManagerRef.startNight(nightCount)
        end
        -- Night loot is minimal — runners can drop items
        if LootManagerRef then LootManagerRef.startNightLoot() end
    end
end

local function advancePhase()
    currentPhaseIndex = currentPhaseIndex + 1
    if currentPhaseIndex > #PHASES then
        currentPhaseIndex = 1
        nightCount = nightCount + 1
    end

    local phaseName = PHASES[currentPhaseIndex]
    local duration = TIME[phaseName .. "_DURATION"] or TIME[phaseName] or 60

    -- Special case: WARNING uses WARNING_DURATION, not phase-keyed
    if phaseName == "WARNING" then
        phaseStartTime = os.clock()  -- BUG-2 fix: was os.clock() + TIME.WARNING_DURATION
    else
        phaseStartTime = os.clock()  -- BUG-2 fix: was os.clock() + duration
    end

    onPhaseEnter(phaseName)
    broadcastPhase(phaseName, duration)
end

local function tickLoop()
    while isRunning do
        task.wait(1)
        
        local now = os.clock()
        local elapsed = now - phaseStartTime
        local phaseName = PHASES[currentPhaseIndex]
        local duration = (phaseName == "WARNING") and TIME.WARNING_DURATION 
            or TIME[phaseName .. "_DURATION"] 
            or TIME[phaseName] 
            or 60
        local remaining = math.max(0, math.ceil(duration - elapsed))

        -- Update all clients
        broadcastPhase(phaseName, remaining)

        -- Warning countdown tick (every second during warning)
        if phaseName == "WARNING" and remaining <= 60 and remaining > 0 then
            broadcastWarning(remaining)
        end

        -- Phase complete
        if elapsed >= duration then
            advancePhase()
        end
    end
end

-- ============================================================
-- PUBLIC API
-- ============================================================
function TimeManager.start()
    if isRunning then return end
    isRunning = true
    
    Remotes = ReplicatedStorage:WaitForChild("Remotes")
    
    -- Start at DAY phase
    currentPhaseIndex = 1
    nightCount = 0
    phaseStartTime = os.clock()  -- BUG-2 fix: was os.clock() + TIME.DAY_DURATION
    
    -- Apply initial lighting
    applyLightingPhase("DAY")
    
    -- Notify clients
    broadcastPhase("DAY", TIME.DAY_DURATION)
    
    -- Start loot immediately
    task.spawn(function()
        if LootManagerRef then LootManagerRef.startDayLoot() end
    end)
    
    -- Start tick loop
    task.spawn(tickLoop)
    
    print("[TimeManager] Started — DAY phase, " .. TIME.DAY_DURATION .. "s")
end

function TimeManager.stop()
    isRunning = false
end

function TimeManager.getCurrentPhase()
    return PHASES[currentPhaseIndex]
end

function TimeManager.getNightCount()
    return nightCount
end

function TimeManager.getTimeRemaining()
    local phaseName = PHASES[currentPhaseIndex]
    local duration = (phaseName == "WARNING") and TIME.WARNING_DURATION
        or TIME[phaseName .. "_DURATION"]
        or TIME[phaseName]
        or 60
    return math.max(0, math.ceil(duration - (os.clock() - phaseStartTime)))
end

function TimeManager.isNight()
    return PHASES[currentPhaseIndex] == "NIGHT"
end

function TimeManager.isWarning()
    return PHASES[currentPhaseIndex] == "WARNING"
end

return TimeManager
