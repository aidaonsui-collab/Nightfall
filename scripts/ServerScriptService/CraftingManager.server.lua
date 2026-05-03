--[[
    CraftingManager.server.lua
    Handles crafting recipes and crafting station logic.
    Players craft at the Safe House crafting table.
    
    Recipe check → consume ingredients → give result item.
    Place in ServerScriptService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local GameConfig = require(script.Parent.GameConfig)

local CRAFTING = GameConfig.CRAFTING
local ITEMS = GameConfig.ITEMS

local CraftingManager = {}

-- Check if player has all ingredients for a recipe
function CraftingManager.canCraft(player, recipeId)
    local recipe = CRAFTING[recipeId]
    if not recipe then return false, "UNKNOWN_RECIPE" end

    local PlayerDataManager = nil
    local pdm = ServerStorage:FindFirstChild("PlayerDataManager")
    if pdm then PlayerDataManager = require(pdm) end

    if not PlayerDataManager then return false, "NO_DATA" end

    -- Check each ingredient
    for _, need in ipairs(recipe.ingredients) do
        local have = PlayerDataManager.countItem(player, need.itemId)
        if have < need.count then
            return false, "MISSING_INGREDIENTS"
        end
    end

    return true, recipe
end

-- Execute crafting
function CraftingManager.craft(player, recipeId)
    local ok, result = CraftingManager.canCraft(player, recipeId)
    if not ok then
        return false, result
    end

    local recipe = result
    local PlayerDataManager = nil
    local pdm = ServerStorage:FindFirstChild("PlayerDataManager")
    if pdm then PlayerDataManager = require(pdm) end

    if not PlayerDataManager then return false, "NO_DATA" end

    -- Consume ingredients
    local consumed = PlayerDataManager.consumeIngredients(player, recipe)
    if not consumed then return false, "CONSUME_FAILED" end

    -- Give result item
    local given = PlayerDataManager.giveCraftingResult(player, recipe.result)
    if not given then return false, "INVENTORY_FULL" end

    -- Notify client
    local Remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if Remotes then
        local CraftingComplete = Remotes:FindFirstChild("CraftingComplete")
        if CraftingComplete then
            local resultDef = ITEMS[recipe.result.itemId]
            CraftingComplete:FireClient(player, {
                recipeId = recipeId,
                resultItemId = recipe.result.itemId,
                resultItemName = resultDef and resultDef.name or recipe.result.itemId,
                count = recipe.result.count,
            })
        end
    end

    return true, recipe
end

-- Get all available recipes (for client UI)
function CraftingManager.getRecipes()
    local recipes = {}
    for id, recipe in pairs(CRAFTING) do
        table.insert(recipes, {
            id = id,
            name = recipe.name,
            description = recipe.description,
            ingredients = recipe.ingredients,
            result = recipe.result,
            craftTime = recipe.craftTime,
        })
    end
    return recipes
end

-- Check which recipes player can craft
function CraftingManager.getAvailableRecipes(player)
    local PlayerDataManager = nil
    local pdm = ServerStorage:FindFirstChild("PlayerDataManager")
    if pdm then PlayerDataManager = require(pdm) end

    if not PlayerDataManager then return {} end

    local available = {}
    for id, recipe in pairs(CRAFTING) do
        local canCraft = true
        for _, need in ipairs(recipe.ingredients) do
            local have = PlayerDataManager.countItem(player, need.itemId)
            if have < need.count then
                canCraft = false
                break
            end
        end
        table.insert(available, {
            id = id,
            name = recipe.name,
            canCraft = canCraft,
        })
    end
    return available
end

return CraftingManager
