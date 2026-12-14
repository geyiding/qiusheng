-- ============================================================================
-- Game/DayNight.lua · M3 昼夜循环与天气系统（10 分钟现实一昼夜）
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local Build = require("Game/Build")

local DayNight = {}

DayNight.lightningAlpha = 0
local stormTimer_ = 6
local stormWaveTimer_ = 8.0

local function RollWeather(day)
    local pool = Config.WeatherWeights
    local total = 0
    for _, w in ipairs(pool) do
        if w.id ~= "storm" or day >= 2 then total = total + w.w end
    end
    local r = math.random() * total
    for _, w in ipairs(pool) do
        if w.id ~= "storm" or day >= 2 then
            r = r - w.w
            if r <= 0 then return w.id end
        end
    end
    return "sunny"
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

function DayNight.GetTint()
    local t = State.data.dayNight.time or 0.2
    local C = Config.DayNight
    local wid = State.data.dayNight.weather or "sunny"
    if t >= C.dayEnd and t < C.duskEnd then
        local k = math.sin(math.pi * (t - C.dayEnd) / (C.duskEnd - C.dayEnd))
        return 255, 154, 90, math.floor(52 * k)
    elseif t >= C.duskEnd and t < C.nightEnd then
        local span = C.nightEnd - C.duskEnd
        local mid = (t - C.duskEnd) / span
        local k = (mid < 0.15) and (mid / 0.15) or ((mid > 0.85) and ((1 - mid) / 0.15) or 1)
        return 11, 28, 72, math.floor(118 * k)
    elseif t >= C.nightEnd then
        local k = 1 - (t - C.nightEnd) / (1 - C.nightEnd)
        return 255, 215, 160, math.floor(32 * k)
    elseif wid == "storm" then
        return 24, 46, 78, 52
    elseif wid == "cloudy" or wid == "rain" then
        return 42, 74, 108, 28
    end
    return 0, 0, 0, 0
end

function DayNight.SkipNight()
    local dn = State.data.dayNight
    dn.day = (dn.day or 1) + 1
    dn.time = 0.08
    dn.weather = RollWeather(dn.day)
    State.Emit("dayPhase", dn.day, dn.weather)
end

function DayNight.Update(dt)
    local dn = State.data.dayNight
    local prevPhase = DayNight.GetPhase()
    dn.time = (dn.time or 0.2) + dt / Config.DayNight.cycleSec
    if dn.time >= 1.0 then
        dn.time = dn.time - 1.0
        dn.day = (dn.day or 1) + 1
        dn.weather = RollWeather(dn.day)
        State.Emit("weather", dn.weather, dn.day)
        if dn.weather == "storm" then
            stormWaveTimer_ = 8.0
            State.Emit("stormWarn")
        end
    end
    local newPhase = DayNight.GetPhase()
    if newPhase ~= prevPhase then
        State.Emit("dayPhase", dn.day, newPhase)
    end
    if dn.weather == "storm" then
        stormTimer_ = stormTimer_ - dt
        if stormTimer_ <= 0 then
            stormTimer_ = 7 + math.random() * 8
            DayNight.lightningAlpha = 180
        end
        stormWaveTimer_ = stormWaveTimer_ - dt
        if stormWaveTimer_ <= 0 then
            stormWaveTimer_ = 8.0
            Build.StormWaveHit()
        end
    elseif dn.weather == "sunny" or dn.weather == "cloudy" then
        Build.HealTiles(dt)
    end
    if DayNight.lightningAlpha > 0 then
        DayNight.lightningAlpha = math.max(0, DayNight.lightningAlpha - dt * 360)
    end
end

return DayNight
