-- ============================================================================
-- Game/Fishing.lua · 干脆直觉拉杆钓鱼（甩竿 → 浮标候鱼 → 咬钩提示 → 单击拉杆判定）
-- 移除旧版别扭的绿条追鱼；成功率透明可见，鱼竿等级 / 黄金鱼潮 / 珊瑚祈福直接加成。
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local DayNight = require("Game/DayNight")

local Fishing = {}

Fishing.state = "idle" -- idle | wait | bite | pull
Fishing.timer = 0
Fishing.waitDur = 2.0
Fishing.biteDur = 3.8
Fishing.pullDur = 0.38
Fishing.bobberX = 0
Fishing.bobberY = 0
Fishing.targetFish = nil
Fishing.rodLv = 1
Fishing.inGoldTide = false
Fishing.pullChance = 0.85
Fishing.pullResult = true

-- 兼容旧渲染/测试字段（不再用于绿条追鱼）
Fishing.fishX = 0.5
Fishing.zoneX = 0.5
Fishing.zoneW = 0.4
Fishing.prog = 0

Fishing.onBite = nil
Fishing.onPullStart = nil
Fishing.onCatch = nil
Fishing.onEscape = nil

local ZONE_ALIAS = {
    near = "near", calm = "near",
    mid = "mid", kelp = "mid",
    far = "far", deep = "far",
    volcano = "volcano", glacier = "glacier", storm_grave = "storm_grave",
}
local RARITY_WEIGHT = { ["普通"] = 58, ["少见"] = 28, ["稀有"] = 11, ["传说"] = 3 }
local RARITY_PULL_BASE = { ["普通"] = 0.86, ["少见"] = 0.72, ["稀有"] = 0.58, ["传说"] = 0.44 }
local RARITY_TIER = { ["普通"] = 1, ["少见"] = 2, ["稀有"] = 3, ["传说"] = 4 }

function Fishing.GetRarityTier(fish)
    if not fish then return 1 end
    return RARITY_TIER[fish.rarity] or 1
end

function Fishing.GetPullChance(fish, rodLv, inGoldTide)
    fish = fish or Config.Fish[1]
    local lv = math.max(1, rodLv or State.RodLevel() or 1)
    local base = fish.pullBase or RARITY_PULL_BASE[fish.rarity] or 0.76
    local rodBonus = (lv - 1) * 0.10
    local bonus = 0
    if inGoldTide then bonus = bonus + 0.15 end
    if State.data and State.data.world and (State.data.world.coralBuffUntil or 0) > os.time() then
        bonus = bonus + 0.10
    end
    if State.GetEffects and State.GetEffects().hungry then
        bonus = bonus - 0.06
    end
    return math.max(0.25, math.min(0.98, base + rodBonus + bonus))
end

local function PickFish(zone, nearReef, inGoldTide)
    local normZone = ZONE_ALIAS[zone or "near"] or zone or "near"
    local phase = DayNight.GetPhase()
    local rain = (State.data.dayNight.weather == "rain" or State.data.dayNight.weather == "storm")
    local pool, totalW = {}, 0
    for _, f in ipairs(Config.Fish) do
        local ok = true
        if f.zone == "volcano" or f.zone == "glacier" or f.zone == "storm_grave" then
            ok = (normZone == f.zone)
        else
            if not inGoldTide then
                if f.zone == "mid" and normZone == "near" then ok = false end
                if f.zone == "far" and normZone == "near" then ok = false end
                if f.zone == "calm" and normZone ~= "near" then ok = false end
                if f.zone == "reef" and not nearReef then ok = false end
            end
        end
        if not inGoldTide then
            if f.phase == "night" and phase ~= "night" then ok = false end
            if f.phase == "day" and phase == "night" then ok = false end
            if f.phase == "twi" and (phase ~= "dawn" and phase ~= "dusk") then ok = false end
            if f.phase == "rain" and not rain then ok = false end
        end
        if ok then
            local w = RARITY_WEIGHT[f.rarity] or 20
            if normZone == f.zone then w = w * 2.4 end
            if inGoldTide then
                if f.rarity == "稀有" then w = w * 2.8
                elseif f.rarity == "传说" then w = w * 4.5
                elseif f.rarity == "少见" then w = w * 1.6 end
            end
            totalW = totalW + w
            pool[#pool + 1] = { fish = f, w = w }
        end
    end
    if #pool == 0 then return Config.Fish[1] end
    local roll = math.random() * totalW
    local acc = 0
    for _, entry in ipairs(pool) do
        acc = acc + entry.w
        if roll <= acc then return entry.fish end
    end
    return pool[#pool].fish
end

function Fishing.IsActive()
    return Fishing.state ~= "idle"
end

function Fishing.Start(wx, wy, zone, nearReef, opts)
    if Fishing.state ~= "idle" then return false, "busy" end
    local rodLv = State.RodLevel()
    if rodLv <= 0 then return false, "no_rod" end
    opts = opts or {}
    local inGoldTide = opts.inGoldTide == true
    Fishing.rodLv = rodLv
    Fishing.inGoldTide = inGoldTide
    Fishing.state = "wait"
    Fishing.timer = 0
    local baseWait = 1.35 + math.random() * 1.45
    local rodSpeed = 1 - (rodLv - 1) * 0.10
    Fishing.waitDur = math.max(0.75, baseWait * rodSpeed)
    if inGoldTide then Fishing.waitDur = math.max(0.65, Fishing.waitDur * 0.55) end
    local sDef = State.GetSeason and State.GetSeason()
    if sDef and (sDef.fishMult or 1) > 1 then Fishing.waitDur = Fishing.waitDur / sDef.fishMult end
    if State.data.world and (State.data.world.coralBuffUntil or 0) > os.time() then
        Fishing.waitDur = Fishing.waitDur * 0.78
    end
    if State.GetEffects().hungry then Fishing.waitDur = Fishing.waitDur * 1.18 end
    Fishing.bobberX = wx
    Fishing.bobberY = wy
    Fishing.targetFish = PickFish(zone or "near", nearReef, inGoldTide)
    Fishing.pullChance = Fishing.GetPullChance(Fishing.targetFish, rodLv, inGoldTide)
    Fishing.pullResult = true
    return true
end

function Fishing.Cancel()
    Fishing.state = "idle"
    Fishing.timer = 0
    Fishing.targetFish = nil
    Fishing.inGoldTide = false
end

--- 直接拉杆：咬钩时一击判定是否拉上鱼；未咬钩时返回 false, "wait" 不打断候鱼。
function Fishing.Pull()
    if Fishing.state == "bite" then
        Fishing.state = "pull"
        Fishing.timer = 0
        Fishing.pullChance = Fishing.GetPullChance(Fishing.targetFish, Fishing.rodLv, Fishing.inGoldTide)
        Fishing.pullResult = (math.random() <= Fishing.pullChance)
        if Fishing.onPullStart then Fishing.onPullStart(Fishing.targetFish) end
        return true, "pull"
    elseif Fishing.state == "wait" then
        return false, "wait"
    end
    return false, Fishing.state
end

-- 兼容旧调用入口
function Fishing.HookOrHold(holding)
    if holding then return Fishing.Pull() end
    return false
end

local function FinishCatch()
    local caught = Fishing.targetFish or Config.Fish[1]
    local rodLv = Fishing.rodLv or 1
    local inGoldTide = Fishing.inGoldTide == true
    local bx, by = Fishing.bobberX, Fishing.bobberY
    Fishing.Cancel()
    Fishing.bobberX, Fishing.bobberY = bx, by

    local isNew = not State.data.codex.fish[caught.id]
    State.data.codex.fish[caught.id] = true
    local qty = (State.data.world and (State.data.world.coralBuffUntil or 0) > os.time() and math.random() < 0.45) and 2 or 1
    State.AddItem(caught.id, qty)
    State.AddXP(caught.xp or 18)
    State.RecordStat("fish", caught.id, 1)
    State.data.cat.mood = math.min(20, (State.data.cat.mood or 10) + 1)

    -- 惊喜打捞航海奇物遗珍（黄金鱼潮 18% · 高阶鱼竿 8% · 日常 3%）
    local relicChance = inGoldTide and 0.18 or ((rodLv >= 3) and 0.08 or 0.03)
    local relicId, isNewRelic = nil, false
    if State.RollRelic and math.random() < relicChance then
        relicId = State.RollRelic(inGoldTide)
        if relicId then
            State.AddItem(relicId, 1, true)
            isNewRelic = State.RecordRelic and State.RecordRelic(relicId) or false
        end
    end

    State.Emit("fishCaught", caught, isNew, relicId, isNewRelic)
    if Fishing.onCatch then Fishing.onCatch(caught, isNew, relicId, isNewRelic) end
end

function Fishing.Update(dt)
    local st = Fishing.state
    if st == "idle" then return end
    Fishing.timer = Fishing.timer + dt

    if st == "wait" then
        if Fishing.timer >= Fishing.waitDur then
            Fishing.state = "bite"
            Fishing.timer = 0
            Fishing.pullChance = Fishing.GetPullChance(Fishing.targetFish, Fishing.rodLv, Fishing.inGoldTide)
            if Fishing.onBite then Fishing.onBite(Fishing.targetFish, Fishing.pullChance) end
        end
    elseif st == "bite" then
        if Fishing.timer >= Fishing.biteDur then
            Fishing.Cancel()
            if Fishing.onEscape then Fishing.onEscape("timeout") end
        end
    elseif st == "pull" then
        if Fishing.timer >= Fishing.pullDur then
            if Fishing.pullResult then
                FinishCatch()
            else
                Fishing.Cancel()
                if Fishing.onEscape then Fishing.onEscape("escape") end
            end
        end
    end
end

return Fishing
