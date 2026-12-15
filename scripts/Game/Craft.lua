-- ============================================================================
-- Game/Craft.lua · M1+M6 制作系统（背包快捷制作 + 工作台 Lv1~3 + 烹饪）
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")

local Craft = {}

function Craft.FindRecipe(id)
    for _, r in ipairs(Config.Recipes) do
        if r.id == id then return r end
    end
    return nil
end

function Craft.GetWorkbenchLevel()
    local maxLv = State.data.workbenchLv or 0
    for _, f in pairs(State.data.raft.facilities) do
        if f.id == "workbench" then
            maxLv = math.max(maxLv, f.level or 1)
        end
    end
    return maxLv
end

function Craft.GetUpgradeCost(lv)
    if (lv or 1) == 1 then
        return { { "plank", 6 }, { "nail", 6 }, { "scrap", 4 } }
    elseif (lv or 1) == 2 then
        return { { "metal", 6 }, { "plank", 8 }, { "glass", 2 } }
    end
    return nil
end

function Craft.CanCraft(id)
    local r = Craft.FindRecipe(id)
    if not r then return false, "invalid" end
    if (r.wb or 0) > Craft.GetWorkbenchLevel() then
        return false, "workbench"
    end
    if not State.HasCost(r.cost) then
        return false, "cost"
    end
    return true
end

function Craft.Execute(id)
    local ok, reason = Craft.CanCraft(id)
    if not ok then return false, reason end
    local r = Craft.FindRecipe(id)
    if not State.SpendCost(r.cost) then return false, "cost" end
    State.AddItem(r.out, r.n or 1)
    State.AddXP(r.xp or 5)
    State.RecordStat("craft", id, 1)
    State.Emit("craft", id, r.out, r.n or 1)
    return true
end

function Craft.UpgradeWorkbench()
    local wb = nil
    for _, f in pairs(State.data.raft.facilities) do
        if f.id == "workbench" then wb = f; break end
    end
    if not wb then return false, "no_wb" end
    local lv = math.max(wb.level or 1, State.data.workbenchLv or 1)
    if lv >= 3 then return false, "max" end
    local cost = Craft.GetUpgradeCost(lv)
    if not State.SpendCost(cost) then return false, "cost" end
    wb.level = lv + 1
    State.data.workbenchLv = wb.level
    State.AddXP(40)
    State.Emit("raft")
    return true, wb.level
end

return Craft
