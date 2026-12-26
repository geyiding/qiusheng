-- ============================================================================
-- Game/DayNight.lua · M3 昼夜循环与天气系统（10 分钟现实一昼夜）
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local Build = require("Game/Build")

local DayNight = {}

DayNight.rainIntensity = 0
DayNight.stormIntensity = 0
DayNight.windGust = 0
DayNight.lightningAlpha = 0
DayNight.lightningFlashT = 0
DayNight.lightningBolt = { active = false, xNorm = 0.5, seed = 1, life = 0, maxLife = 0.24 }
DayNight.quakeT = 0
DayNight.quakeAmp = 0
DayNight.windAngle = 0.6

local stormTimer_ = 6
local stormWaveTimer_ = 8.0
local gustClock_ = 0

local function WeatherTargets(wid)
    if wid == "storm" then return 1.0, 1.0 end
    if wid == "rain" then return 0.62, 0.0 end
    return 0.0, 0.0
end

local function RollWeather(day)
    if (day or 1) <= 1 or (State.data.quest or 1) <= 4 then
        return (math.random() < 0.72) and "sunny" or "cloudy"
    end
    local pool = Config.WeatherWeights
    local s = State.GetSeason()
    local rainBoost = (s and s.rainBoost) or 0
    local total = 0
    local weights = {}
    for i, w in ipairs(pool) do
        local weight = w.w
        if w.id == "rain" or w.id == "storm" then
            weight = math.max(2, weight + rainBoost * 0.5)
        elseif w.id == "sunny" then
            weight = math.max(15, weight - rainBoost * 0.5)
        end
        weights[i] = weight
        if w.id ~= "storm" or day >= 2 then total = total + weight end
    end
    local r = math.random() * total
    for i, w in ipairs(pool) do
        if w.id ~= "storm" or day >= 2 then
            r = r - weights[i]
            if r <= 0 then return w.id end
        end
    end
    return "sunny"
end

function DayNight.GetSeasonName()
    local s = State.GetSeason()
    return (s and s.name) or "晴季"
end

function DayNight.IsAurora()
    local p = DayNight.GetPhase()
    if p ~= "night" and p ~= "dusk" then return false end
    local s = State.GetSeason()
    if s and s.aurora then return true end
    local d = State.data and State.data.world
    if d and State.BiomeAt(d.raftX or 0, d.raftY or 0) == "glacier" then return true end
    return false
end

local WIND_DIRS = { "东风", "东北风", "北风", "西北风", "西风", "西南风", "南风", "东南风" }
function DayNight.GetWindDirName()
    local a = (DayNight.windAngle or 0) % (math.pi * 2)
    local idx = math.floor(a / (math.pi * 0.25) + 0.5) % 8
    return WIND_DIRS[idx + 1] or "海风"
end

function DayNight.GetPhase()
    local t = State.data.dayNight.time or 0.2
    local C = Config.DayNight
    if t < C.dayEnd then return "day" end
    if t < C.duskEnd then return "dusk" end
    if t < C.nightEnd then return "night" end
    return "dawn"
end

function DayNight.GetWeatherName()
    local wid = State.data.dayNight.weather or "sunny"
    for _, w in ipairs(Config.WeatherWeights) do
        if w.id == wid then return w.name end
    end
    return "晴"
end

function DayNight.GetPhaseName()
    local p = DayNight.GetPhase()
    if p == "day" then return "昼" end
    if p == "dusk" then return "黄昏" end
    if p == "night" then return "夜" end
    return "晨"
end

function DayNight.NightFactor()
    local t = State.data.dayNight.time or 0.2
    local C = Config.DayNight
    local f = 0
    if t >= C.dayEnd and t < C.duskEnd then
        f = 0.65 * math.sin((math.pi * 0.5) * (t - C.dayEnd) / math.max(0.01, C.duskEnd - C.dayEnd))
    elseif t >= C.duskEnd and t < C.nightEnd then
        f = 1.0
    elseif t >= C.nightEnd then
        f = 0.55 * (1 - (t - C.nightEnd) / math.max(0.01, 1 - C.nightEnd))
    end
    local wid = State.data.dayNight.weather or "sunny"
    local wf = (wid == "storm") and 0.55 or ((wid == "rain") and 0.35 or 0)
    return math.max(f, wf)
end

function DayNight.SnapWeather()
    local wid = (State.data and State.data.dayNight and State.data.dayNight.weather) or "sunny"
    DayNight.rainIntensity, DayNight.stormIntensity = WeatherTargets(wid)
    if wid ~= "storm" then
        DayNight.lightningAlpha = 0
        DayNight.lightningFlashT = 0
        DayNight.lightningBolt.active = false
        DayNight.quakeT = 0
        DayNight.quakeAmp = 0
    end
end

function DayNight.TriggerLightning()
    local b = DayNight.lightningBolt
    b.active = true
    b.xNorm = 0.16 + math.random() * 0.68
    b.seed = math.random(1, 9999)
    b.life = 0
    b.maxLife = 0.24
    DayNight.lightningFlashT = 0.42
    DayNight.lightningAlpha = 125
    DayNight.quakeT = 0.26
    DayNight.quakeAmp = 2.6
    State.Emit("thunder")
end

function DayNight.TriggerWaveQuake()
    DayNight.quakeT = math.max(DayNight.quakeT, 0.20)
    DayNight.quakeAmp = math.max(DayNight.quakeAmp, 1.8)
end

function DayNight.GetTint()
    local t = State.data.dayNight.time or 0.2
    local C = Config.DayNight
    local wid = State.data.dayNight.weather or "sunny"
    local r, g, b, a = 0, 0, 0, 0
    if t >= C.dayEnd and t < C.duskEnd then
        local k = math.sin(math.pi * (t - C.dayEnd) / (C.duskEnd - C.dayEnd))
        r, g, b, a = 255, 154, 90, math.floor(52 * k)
    elseif t >= C.duskEnd and t < C.nightEnd then
        local span = C.nightEnd - C.duskEnd
        local mid = (t - C.duskEnd) / span
        local k = (mid < 0.15) and (mid / 0.15) or ((mid > 0.85) and ((1 - mid) / 0.15) or 1)
        r, g, b, a = 11, 28, 72, math.floor(118 * k)
    elseif t >= C.nightEnd then
        local k = 1 - (t - C.nightEnd) / (1 - C.nightEnd)
        r, g, b, a = 255, 215, 160, math.floor(32 * k)
    else
        if wid == "storm" then
            return 12, 28, 56, 88
        elseif wid == "rain" then
            return 22, 48, 82, 48
        elseif wid == "cloudy" then
            return 38, 66, 98, 24
        end
        return 0, 0, 0, 0
    end
    if wid == "storm" or wid == "rain" then
        local boost = (wid == "storm") and 26 or 16
        local mixK = (wid == "storm") and 0.45 or 0.28
        r = math.floor(r + (18 - r) * mixK + 0.5)
        g = math.floor(g + (42 - g) * mixK + 0.5)
        b = math.floor(b + (78 - b) * mixK + 0.5)
        a = math.min(142, a + boost)
    end
    return r, g, b, a
end

function DayNight.SkipNight()
    local dn = State.data.dayNight
    dn.day = (dn.day or 1) + 1
    dn.time = 0.08
    dn.weather = RollWeather(dn.day)
    State.EnsureAdLimitsDay()
    State.Emit("dayPhase", dn.day, dn.weather)
end

function DayNight.Update(dt, ashore)
    local dn = State.data.dayNight
    local prevPhase = DayNight.GetPhase()
    dn.time = (dn.time or 0.2) + dt / Config.DayNight.cycleSec
    local nextDay = dn.time >= 1.0
    if nextDay then
        dn.time = dn.time - 1.0
        dn.day = (dn.day or 1) + 1
        dn.weather = RollWeather(dn.day)
        State.EnsureAdLimitsDay()
        State.Emit("weather", dn.weather, dn.day)
        if dn.weather == "storm" then
            stormWaveTimer_ = 8.0
            State.Emit("stormWarn")
        end
    end
    local newPhase = DayNight.GetPhase()
    if newPhase ~= prevPhase or (ashore and nextDay) then
        State.Emit("dayPhase", dn.day, newPhase)
    end

    local wid = dn.weather or "sunny"
    local tgtRain, tgtStorm = WeatherTargets(wid)
    local blend = math.min(1, dt * 2.4)
    DayNight.rainIntensity = DayNight.rainIntensity + (tgtRain - DayNight.rainIntensity) * blend
    DayNight.stormIntensity = DayNight.stormIntensity + (tgtStorm - DayNight.stormIntensity) * blend
    if tgtRain == 0 and DayNight.rainIntensity < 0.002 then DayNight.rainIntensity = 0 end
    if tgtStorm == 0 and DayNight.stormIntensity < 0.002 then DayNight.stormIntensity = 0 end

    gustClock_ = gustClock_ + dt
    DayNight.windAngle = ((State.data and State.data.world and State.data.world.windAngle) or DayNight.windAngle or 0.6) + dt * 0.012
    if State.data and State.data.world then
        State.data.world.windAngle = DayNight.windAngle
    end
    DayNight.windGust = DayNight.stormIntensity * (
        0.55 * math.sin(gustClock_ * 1.25)
        + 0.30 * math.sin(gustClock_ * 3.1 + 0.7)
        + 0.15 * math.cos(gustClock_ * 5.3)
    )

    if ashore then return end
    if wid == "storm" then
        stormTimer_ = stormTimer_ - dt
        if stormTimer_ <= 0 then
            stormTimer_ = 6.5 + math.random() * 7.5
            DayNight.TriggerLightning()
        end
        stormWaveTimer_ = stormWaveTimer_ - dt
        if stormWaveTimer_ <= 0 then
            stormWaveTimer_ = 8.0
            Build.StormWaveHit()
            DayNight.TriggerWaveQuake()
        end
    elseif wid == "sunny" or wid == "cloudy" then
        Build.HealTiles(dt)
    end

    if DayNight.lightningFlashT > 0 then
        DayNight.lightningFlashT = math.max(0, DayNight.lightningFlashT - dt)
        if DayNight.lightningFlashT <= 0 then
            DayNight.lightningAlpha = 0
        else
            local e = 0.42 - DayNight.lightningFlashT
            if e < 0.08 then
                DayNight.lightningAlpha = math.floor(125 * (1 - 0.58 * (e / 0.08)) + 0.5)
            elseif e < 0.15 then
                local k = (e - 0.08) / 0.07
                DayNight.lightningAlpha = math.floor(52 + (98 - 52) * k + 0.5)
            else
                local k = 1 - (e - 0.15) / 0.27
                DayNight.lightningAlpha = math.floor(98 * (k * k) + 0.5)
            end
        end
    elseif DayNight.lightningAlpha > 0 then
        DayNight.lightningAlpha = math.max(0, DayNight.lightningAlpha - dt * 360)
    end

    local bolt = DayNight.lightningBolt
    if bolt.active then
        bolt.life = bolt.life + dt
        if bolt.life >= bolt.maxLife then bolt.active = false end
    end

    if DayNight.quakeT > 0 then
        DayNight.quakeT = math.max(0, DayNight.quakeT - dt)
        if DayNight.quakeT <= 0 then DayNight.quakeAmp = 0 end
    end
end

return DayNight
