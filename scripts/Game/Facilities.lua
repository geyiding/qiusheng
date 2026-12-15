-- ============================================================================
-- Game/Facilities.lua · M1+M7 设施运行与交互（净水器/烤架/种植箱/打捞网等）
-- 种植箱支持绝对时间戳离线生长；雨水与自动灌溉器自动浇水。
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local DayNight = require("Game/DayNight")

local Facilities = {}

local function FindCropBySeed(seedId)
    return Config.Crops[seedId]
end

function Facilities.HasSprinklerOrRain()
    local w = State.data.dayNight.weather
    if w == "rain" or w == "storm" then return true end
    return State.FacilityCount("sprinkler") > 0
end

function Facilities.EffectiveGrowSec(seedId)
    local crop = FindCropBySeed(seedId)
    if not crop then return 180 end
    local gh = State.FacilityCount("greenhouse") > 0
    return gh and math.floor(crop.growSec * 0.7) or crop.growSec
end

function Facilities.GetCropProgress(f, now)
    if not f or not f.crop then return 0, 1 end
    now = now or os.time()
    local dur = Facilities.EffectiveGrowSec(f.crop)
    local elapsed = f.watered and math.max(0, now - (f.plantedAt or now)) or (f.pausedElapsed or 0)
    local p = math.min(1, elapsed / math.max(1, dur))
    local stage = (p >= 1) and 4 or ((p >= 0.6) and 3 or ((p >= 0.25) and 2 or 1))
    return p, stage
end

function Facilities.ScoopSeawater()
    if State.Count("cup_empty") <= 0 then return false, "no_cup" end
    State.AddItem("cup_empty", -1)
    State.AddItem("cup_seawater", 1)
    return true
end

function Facilities.StartPurifier(f)
    if not f or f.id ~= "purifier" or f.damaged or f.state ~= "idle" then return false, (f and f.damaged) and "damaged" or "busy" end
    if State.Count("cup_seawater") <= 0 or State.Count("wood") <= 0 then return false, "lack" end
    State.AddItem("cup_seawater", -1)
    State.AddItem("wood", -1)
    f.state = "working"
    f.timer = 0
    f.duration = 18
    return true
end

local GRILL_PRIORITY = {
    "fish_sardine", "fish_mackerel", "fish_seabream", "fish_grouper",
    "fish_salmon", "fish_lobster", "fish_lantern", "fish_tuna", "shark_meat", "potato",
}

function Facilities.StartGrill(f, itemId)
    if not f or f.id ~= "grill" or f.damaged or f.state ~= "idle" then return false, (f and f.damaged) and "damaged" or "busy" end
    local srcId = itemId
    if not srcId then
        for _, cand in ipairs(GRILL_PRIORITY) do
            if State.Count(cand) > 0 then srcId = cand; break end
        end
    end
    local outId = (srcId == "potato") and "potato_baked" or "fish_cooked"
    if not srcId or State.Count(srcId) <= 0 or State.Count("wood") <= 0 then return false, "lack" end
    State.AddItem(srcId, -1)
    State.AddItem("wood", -1)
    f.state = "working"
    f.timer = 0
    f.duration = 12
    f.output = outId
    return true
end

function Facilities.StartStewPot(f, recipeId)
    if not f or f.id ~= "stew_pot" or f.damaged or f.state ~= "idle" then
        return false, (f and f.damaged) and "damaged" or "busy"
    end
    local rec = nil
    for _, r in ipairs(Config.StewRecipes or {}) do
        if r.id == recipeId then rec = r; break end
    end
    if not rec then
        for _, r in ipairs(Config.StewRecipes or {}) do
            if State.HasCost(r.cost) then rec = r; break end
        end
    end
    if not rec or not State.HasCost(rec.cost) then return false, "lack" end
    State.SpendCost(rec.cost)
    f.state = "working"
    f.timer = 0
    f.duration = rec.dur or 12
    f.output = rec.out
    f.recipeLabel = rec.label
    return true
end

function Facilities.StartSmelter(f, mode)
    if not f or f.id ~= "smelter" or f.damaged or f.state ~= "idle" then return false, (f and f.damaged) and "damaged" or "busy" end
    if mode == "glass" then
        if State.Count("sand") < 4 or State.Count("wood") < 1 then return false, "lack" end
        State.AddItem("sand", -4); State.AddItem("wood", -1)
        f.output = "glass"
    else
        if State.Count("scrap") < 3 or State.Count("wood") < 1 then return false, "lack" end
        State.AddItem("scrap", -3); State.AddItem("wood", -1)
        f.output = "metal"
    end
    f.state = "working"
    f.timer = 0
    f.duration = 14
    return true
end

function Facilities.StartLoom(f)
    if not f or f.id ~= "loom" or f.damaged or f.state ~= "idle" then return false, (f and f.damaged) and "damaged" or "busy" end
    if State.Count("leaf") < 4 then return false, "lack" end
    State.AddItem("leaf", -4)
    f.state = "working"
    f.timer = 0
    f.duration = 8
    f.output = "cloth"
    return true
end

function Facilities.Plant(f, seedId)
    if not f or (f.id ~= "planter" and f.id ~= "greenhouse") then return false, "invalid" end
    if f.damaged then return false, "damaged" end
    if f.crop then return false, "occupied" end
    local crop = FindCropBySeed(seedId)
    if not crop then return false, "invalid" end
    if (crop.level or 1) > (State.data.level or 1) then return false, "level" end
    if State.Count(seedId) <= 0 then return false, "lack" end
    State.AddItem(seedId, -1)
    f.crop = seedId
    f.watered = Facilities.HasSprinklerOrRain() or (State.Count("watering_can") > 0)
    f.plantedAt = os.time()
    f.pausedElapsed = 0
    f.harvestsLeft = crop.regrow or 0
    f.state = "growing"
    State.RecordStat("plant", crop.id, 1)
    return true
end

function Facilities.Water(f)
    if not f or not f.crop or f.watered then return false end
    f.watered = true
    f.plantedAt = os.time() - (f.pausedElapsed or 0)
    return true
end

function Facilities.RipenInstant(f)
    if not f or not f.crop then return false end
    f.watered = true
    f.plantedAt = os.time() - Facilities.EffectiveGrowSec(f.crop) - 1
    return true
end

function Facilities.Harvest(f)
    if not f or not f.crop then return false, "empty" end
    local p = Facilities.GetCropProgress(f, os.time())
    if p < 1 then return false, "growing" end
    local crop = FindCropBySeed(f.crop)
    local qty = math.random(crop.yieldMin, crop.yieldMax)
    State.AddItem(crop.id, qty)
    State.AddXP(crop.xp or 12)
    State.data.codex.crops[crop.id] = true
    State.RecordStat("harvest", crop.id, 1)
    if (f.harvestsLeft or 0) > 0 then
        f.harvestsLeft = f.harvestsLeft - 1
        f.plantedAt = os.time()
        f.pausedElapsed = 0
    else
        f.crop = nil
        f.state = "idle"
        f.watered = false
    end
    return true, crop.id, qty
end

function Facilities.Collect(f)
    if not f then return false end
    if (f.id == "planter" or f.id == "greenhouse") and f.crop then
        return Facilities.Harvest(f)
    end
    if f.state == "ready" and f.output then
        local out = f.output
        local qty = f.outputCount or 1
        State.AddItem(out, qty)
        f.state = "idle"
        f.output = nil
        f.outputCount = nil
        f.timer = 0
        return true, out, qty
    end
    return false, "not_ready"
end

function Facilities.UseBed(f)
    if not f or f.id ~= "bed" then return false end
    local phase = DayNight.GetPhase()
    if phase ~= "night" and phase ~= "dusk" then return false, "daytime" end
    DayNight.SkipNight()
    State.data.hp = Config.Survival.max
    State.Emit("stats")
    return true
end

function Facilities.ToggleAnchor()
    if State.FacilityCount("anchor") <= 0 then return false end
    State.data.raft.anchored = not State.data.raft.anchored
    return true, State.data.raft.anchored
end

function Facilities.Update(dt, now)
    now = now or os.time()
    local autoWater = Facilities.HasSprinklerOrRain()
    for _, f in pairs(State.data.raft.facilities) do
        if f.damaged then
            -- 受损松动设施暂挂，等待玩家轻点抢修后恢复运转
        elseif f.state == "working" then
            f.timer = (f.timer or 0) + dt
            if f.timer >= (f.duration or 10) then
                f.state = "ready"
                f.timer = f.duration
                if f.id == "purifier" then f.output = "cup_freshwater" end
            end
        elseif f.id == "planter" or f.id == "greenhouse" then
            if f.crop then
                if autoWater and not f.watered then
                    f.watered = true
                    f.plantedAt = now - (f.pausedElapsed or 0)
                end
                local p = Facilities.GetCropProgress(f, now)
                if p >= 1 then f.state = "ready" end
            end
        elseif f.id == "rain_catcher" then
            local wx = State.data.dayNight and State.data.dayNight.weather
            local isRaining = (wx == "rain" or wx == "storm")
            if isRaining and f.state == "idle" then
                f.timer = (f.timer or 0) + dt
                if f.timer >= 25 then
                    f.timer = 0
                    f.state = "ready"
                    f.output = "cup_freshwater"
                    f.outputCount = 1
                end
            end
        elseif f.id == "net" then
            f.timer = (f.timer or 0) + dt
            if f.timer >= 30 then
                f.timer = 0
                local pick = (math.random() < 0.5) and "wood" or "scrap"
                State.AddItem(pick, 1)
            end
        elseif f.id == "coop" then
            if f.state == "idle" then
                f.timer = (f.timer or 0) + dt
                if f.timer >= 120 then
                    f.timer = 0
                    f.state = "ready"
                    f.output = "egg"
                    f.outputCount = 1
                end
            end
        elseif f.id == "beehive" then
            if f.state == "idle" then
                f.timer = (f.timer or 0) + dt
                if f.timer >= 150 then
                    f.timer = 0
                    f.state = "ready"
                    f.output = "honey"
                    f.outputCount = 1
                end
            end
        end
    end
end

return Facilities
