-- ============================================================================
-- Game/Shark.lua · M3 鲨鱼威胁 AI（巡游 → 靠近 → 啃咬外圈空地基 → 击退）
-- 遵循不惩罚原则：只咬无设施外圈空地基，3次击退掉落鲨鱼肉。
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local Build = require("Game/Build")

local Shark = {
    state = "dormant", -- dormant | circle | approach | bite | flee
    x = 8,
    y = -6,
    angle = 0,
    timer = 35,
    hits = 0,
    targetTile = nil,
    biteTick = 0,
}

function Shark.Init()
    Shark.state = "dormant"
    Shark.timer = Config.Shark.circleMin
    Shark.hits = 0
    Shark.targetTile = nil
    Shark.biteTick = 0
end

function Shark.IsThreat()
    return Shark.state == "approach" or Shark.state == "bite"
end

local function CanDropSharkMeat()
    local d = State.data
    local curDay = (d.dayNight and d.dayNight.day) or 1
    if d.sharkMeatDay ~= curDay then
        d.sharkMeatDay = curDay
        d.sharkMeatCount = 0
    end
    return (d.sharkMeatCount or 0) < (Config.Shark.maxDailyMeat or 4)
end

function Shark.Hit()
    if not Shark.IsThreat() and Shark.state ~= "circle" then return false, "far" end
    local dmg = (State.Count("spear") > 0 or State.Count("harpoon_steel") > 0) and 2 or 1
    Shark.hits = Shark.hits + dmg
    if Shark.hits >= Config.Shark.hitsToRepel then
        Shark.state = "flee"
        Shark.timer = Config.Shark.fleeDuration
        Shark.cooldown = Config.Shark.threatCooldown or 90
        Shark.hits = 0
        Shark.targetTile = nil
        State.data.cat.alert = false
        local gotMeat = CanDropSharkMeat()
        if gotMeat then
            State.data.sharkMeatCount = (State.data.sharkMeatCount or 0) + 1
            State.AddItem("shark_meat", 1)
        end
        State.AddXP(30)
        State.RecordStat("repel_shark", "shark", 1)
        State.Emit("sharkRepelled", gotMeat)
        return true, "repelled", gotMeat
    end
    return true, "hit"
end

function Shark.Update(dt, raftX, raftY)
    if (State.data.level or 1) < (Config.Shark.unlockLevel or 3)
        or State.TileCount() < (Config.Shark.minTiles or 12) then
        Shark.state = "dormant"
        State.data.cat.alert = false
        return
    end
    if (Shark.cooldown or 0) > 0 then
        Shark.cooldown = math.max(0, Shark.cooldown - dt)
    end
    local eff = State.GetEffects()
    if eff.protected then
        if Shark.state ~= "dormant" and Shark.state ~= "flee" then
            Shark.state = "circle"
            Shark.targetTile = nil
            State.data.cat.alert = false
        end
        return
    end
    local S = Config.Shark
    if Shark.state == "dormant" then
        Shark.state = "circle"
        Shark.timer = S.circleMin + math.random() * (S.circleMax - S.circleMin)
    elseif Shark.state == "circle" then
        Shark.angle = Shark.angle + dt * 0.65
        Shark.x = raftX + math.cos(Shark.angle) * S.circleRadius
        Shark.y = raftY + math.sin(Shark.angle) * S.circleRadius
        Shark.timer = Shark.timer - dt
        if Shark.timer <= 0 then
            local tile = Build.FindOuterTargetTile()
            if tile then
                Shark.targetTile = tile
                Shark.state = "approach"
                Shark.hits = 0
                State.data.cat.alert = true
                State.Emit("sharkAttack", tile.gx, tile.gy)
            else
                Shark.timer = 20
            end
        end
    elseif Shark.state == "approach" then
        local tile = Shark.targetTile
        if not tile or not Build.HasTile(tile.gx, tile.gy) then
            Shark.state = "circle"
            Shark.timer = 30
            State.data.cat.alert = false
            return
        end
        local lx, ly = Build.GridToLocal(tile.gx, tile.gy)
        local tx, ty = raftX + lx, raftY + ly
        local dx, dy = tx - Shark.x, ty - Shark.y
        local d = math.sqrt(dx * dx + dy * dy)
        if d <= 0.8 then
            Shark.state = "bite"
            Shark.timer = S.biteDuration
            Shark.biteTick = 0
        else
            local spd = 3.2
            Shark.x = Shark.x + (dx / d) * spd * dt
            Shark.y = Shark.y + (dy / d) * spd * dt
            Shark.angle = math.atan(dy, dx)
        end
    elseif Shark.state == "bite" then
        local tile = Shark.targetTile
        if not tile or not Build.HasTile(tile.gx, tile.gy) then
            Shark.state = "circle"
            Shark.timer = 35
            State.data.cat.alert = false
            return
        end
        local lx, ly = Build.GridToLocal(tile.gx, tile.gy)
        Shark.x, Shark.y = raftX + lx, raftY + ly - 0.5
        Shark.biteTick = Shark.biteTick + dt
        Shark.timer = Shark.timer - dt
        if Shark.biteTick >= 1.0 then
            Shark.biteTick = Shark.biteTick - 1.0
            local ok, res = Build.DamageTile(tile.gx, tile.gy, S.biteDmgPerSec)
            if ok or res=="fenced" then State.Emit("sharkBite") end
            if not ok and res == "fenced" then
                Shark.state = "flee"
                Shark.timer = S.fleeDuration
                State.data.cat.alert = false
                return
            elseif res == "destroyed" or res == "fac_damaged" then
                Shark.state = "flee"
                Shark.timer = S.fleeDuration
                State.data.cat.alert = false
                return
            end
        end
        if Shark.timer <= 0 then
            Shark.state = "flee"
            Shark.timer = S.fleeDuration
            State.data.cat.alert = false
        end
    elseif Shark.state == "flee" then
        Shark.x = Shark.x + math.cos(Shark.angle) * 4.5 * dt
        Shark.y = Shark.y + math.sin(Shark.angle) * 4.5 * dt
        Shark.timer = Shark.timer - dt
        if Shark.timer <= 0 then
            Shark.state = "circle"
            Shark.timer = S.circleMin + math.random() * (S.circleMax - S.circleMin)
        end
    end
end

return Shark
