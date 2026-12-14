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

local function PickFish(zone, nearReef)
    local phase = DayNight.GetPhase()
    local rain = (State.data.dayNight.weather == "rain" or State.data.dayNight.weather == "storm")
    local pool = {}
    for _, f in ipairs(Config.Fish) do
        local ok = true
        if f.zone == "mid" and zone == "near" then ok = false end
        if f.zone == "far" and zone ~= "far" then ok = false end
        if f.zone == "reef" and not nearReef then ok = false end
        if f.phase == "night" and phase ~= "night" then ok = false end
        if f.phase == "day" and phase == "night" then ok = false end
        if f.phase == "rain" and not rain then ok = false end
        if ok then pool[#pool + 1] = f end
    end
    if #pool == 0 then pool[1] = Config.Fish[1] end
    return pool[math.random(#pool)]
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
    Fishing.waitDur = math.max(1.5, (3.2 + math.random() * 2.5) * (1 - (rodLv - 1) * 0.15))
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
            State.AddItem(caught.id, 1)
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
