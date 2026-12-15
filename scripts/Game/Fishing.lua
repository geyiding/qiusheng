-- ============================================================================
-- Game/Fishing.lua · M1 钓鱼状态机（蓄力抛竿 → 等漂 → 咬钩 → 拉扯张力条）
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local DayNight = require("Game/DayNight")

local Fishing = {}

Fishing.state = "idle" -- idle | wait | bite | reel
Fishing.timer = 0
Fishing.waitDur = 4.0
Fishing.bobberX = 0
Fishing.bobberY = 0
Fishing.fishX = 0.5
Fishing.fishDir = 1
Fishing.zoneX = 0.5
Fishing.zoneW = 0.38
Fishing.prog = 0.28
Fishing.outTimer = 0
Fishing.reeling = false
Fishing.targetFish = nil

Fishing.onBite = nil
Fishing.onCatch = nil
Fishing.onEscape = nil

local ZONE_ALIAS = {
    near = "near", calm = "near",
    mid = "mid", kelp = "mid",
    far = "far", deep = "far",
    volcano = "volcano", glacier = "glacier", storm_grave = "storm_grave",
}
local RARITY_WEIGHT = { ["普通"] = 60, ["少见"] = 28, ["稀有"] = 10, ["传说"] = 2 }

local function PickFish(zone, nearReef)
    local normZone = ZONE_ALIAS[zone or "near"] or zone or "near"
    local phase = DayNight.GetPhase()
    local rain = (State.data.dayNight.weather == "rain" or State.data.dayNight.weather == "storm")
    local pool, totalW = {}, 0
    for _, f in ipairs(Config.Fish) do
        local ok = true
        if f.zone == "volcano" or f.zone == "glacier" or f.zone == "storm_grave" then
            ok = (normZone == f.zone)
        else
            if f.zone == "mid" and normZone == "near" then ok = false end
            if f.zone == "far" and normZone == "near" then ok = false end
            if f.zone == "calm" and normZone ~= "near" then ok = false end
            if f.zone == "reef" and not nearReef then ok = false end
        end
        if f.phase == "night" and phase ~= "night" then ok = false end
        if f.phase == "day" and phase == "night" then ok = false end
        if f.phase == "twi" and (phase ~= "dawn" and phase ~= "dusk") then ok = false end
        if f.phase == "rain" and not rain then ok = false end
        if ok then
            local w = RARITY_WEIGHT[f.rarity] or 20
            if normZone == f.zone then w = w * 2.5 end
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

function Fishing.Start(wx, wy, zone, nearReef)
    if Fishing.state ~= "idle" then return false, "busy" end
    if State.RodLevel() <= 0 then return false, "no_rod" end
    local rodLv = State.RodLevel()
    Fishing.state = "wait"
    Fishing.timer = 0
    Fishing.waitDur = math.max(1.2, (3.2 + math.random() * 2.5) * (1 - (rodLv - 1) * 0.15))
    local sDef = State.GetSeason and State.GetSeason()
    if sDef and (sDef.fishMult or 1) > 1 then Fishing.waitDur = Fishing.waitDur / sDef.fishMult end
    if State.data.world and (State.data.world.coralBuffUntil or 0) > os.time() then Fishing.waitDur = Fishing.waitDur * 0.72 end
    if State.GetEffects().hungry then Fishing.waitDur = Fishing.waitDur * 1.25 end
    Fishing.bobberX = wx
    Fishing.bobberY = wy
    Fishing.targetFish = PickFish(zone or "near", nearReef)
    Fishing.zoneW = math.min(0.65, Fishing.targetFish.safeW + (rodLv - 1) * 0.05)
    Fishing.zoneX = 0.5
    Fishing.fishX = 0.5
    Fishing.fishDir = 1
    Fishing.prog = 0.30
    Fishing.outTimer = 0
    Fishing.reeling = false
    return true
end

function Fishing.Cancel()
    Fishing.state = "idle"
    Fishing.reeling = false
    Fishing.targetFish = nil
end

function Fishing.HookOrHold(holding)
    if Fishing.state == "bite" then
        Fishing.state = "reel"
        Fishing.timer = 0
        Fishing.reeling = true
        return true
    elseif Fishing.state == "reel" then
        Fishing.reeling = holding == true
        return true
    end
    return false
end

function Fishing.Update(dt)
    local st = Fishing.state
    if st == "idle" then return end
    Fishing.timer = Fishing.timer + dt

    if st == "wait" then
        if Fishing.timer >= Fishing.waitDur then
            Fishing.state = "bite"
            Fishing.timer = 0
            if Fishing.onBite then Fishing.onBite() end
        end
    elseif st == "bite" then
        if Fishing.timer >= 2.6 then
            Fishing.Cancel()
            if Fishing.onEscape then Fishing.onEscape() end
        end
    elseif st == "reel" then
        local f = Fishing.targetFish or Config.Fish[1]
        -- 玩家按住向右拉安全区，松手向左回落
        local move = Fishing.reeling and 0.65 or -0.58
        Fishing.zoneX = math.max(Fishing.zoneW * 0.5, math.min(1 - Fishing.zoneW * 0.5, Fishing.zoneX + move * dt))
        -- 鱼左右游动
        if math.random() < dt * 1.8 then Fishing.fishDir = -Fishing.fishDir end
        Fishing.fishX = Fishing.fishX + Fishing.fishDir * f.speed * 0.55 * dt
        if Fishing.fishX < 0.06 then Fishing.fishX = 0.06; Fishing.fishDir = 1 end
        if Fishing.fishX > 0.94 then Fishing.fishX = 0.94; Fishing.fishDir = -1 end

        local half = Fishing.zoneW * 0.5
        local inside = math.abs(Fishing.fishX - Fishing.zoneX) <= half
        if inside then
            Fishing.prog = math.min(1, Fishing.prog + dt * 0.34)
            Fishing.outTimer = math.max(0, Fishing.outTimer - dt * 0.8)
        else
            Fishing.prog = math.max(0, Fishing.prog - dt * 0.14)
            Fishing.outTimer = Fishing.outTimer + dt
        end

        if Fishing.prog >= 1 then
            local caught = f
            Fishing.Cancel()
            local isNew = not State.data.codex.fish[caught.id]
            State.data.codex.fish[caught.id] = true
            local qty = (State.data.world and (State.data.world.coralBuffUntil or 0) > os.time() and math.random() < 0.45) and 2 or 1
            State.AddItem(caught.id, qty)
            State.AddXP(caught.xp or 15)
            State.RecordStat("fish", caught.id, 1)
            State.data.cat.mood = math.min(20, (State.data.cat.mood or 10) + 1)
            State.Emit("fishCaught", caught, isNew)
            if Fishing.onCatch then Fishing.onCatch(caught, isNew) end
        elseif Fishing.outTimer >= 1.8 then
            Fishing.Cancel()
            if Fishing.onEscape then Fishing.onEscape() end
        end
    end
end

return Fishing
