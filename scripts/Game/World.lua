-- ============================================================================
-- Game/World.lua · 2D 俯视海面与登岛世界逻辑（纯 Lua）
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local Build = require("Game/Build")
local DayNight = require("Game/DayNight")
local Fishing = require("Game/Fishing")
local Facilities = require("Game/Facilities")
local Shark = require("Game/Shark")
local Island = require("Game/Island")
local Dive = require("Game/Dive")

local World = {}

local rand = math.random

World.time = 0
World.mode = "ocean" -- ocean | island
World.raft = { x = 0, y = 0, vx = 0, vy = 0, speed = 0, face = math.pi * 0.5, throwFace = nil }
World.cam = { x = 0, y = 0 }
World.view = { x = 0, y = 0, w = 390, h = 844, ppm = 39 }
World.camMeters = Config.View.metersAcross
local lastVehicleTier_ = 1
World.debris = {}
World.hook = { state = "idle", t = 0, slot = nil, x = 0, y = 0, h = 0, cooldown = 0, k = 0 }
World.marker = { slot = nil, inRange = false, t = 0 }
World.wake = {}
World.splash = {}
World.islandDist = 999
World.boostType = nil
World.merchantPos = { x = 5.5, y = -3.8 }

local WAKE_N = 22
local SPLASH_N = 6
local CHAR_X, CHAR_Y = 0.55, -0.35
World.CHAR_X, World.CHAR_Y = CHAR_X, CHAR_Y

local function Dist2(ax, ay, bx, by)
    local dx, dy = ax - bx, ay - by
    return dx * dx + dy * dy
end

local function AngleLerp(a, b, k)
    local d = (b - a + math.pi) % (math.pi * 2) - math.pi
    return a + d * k
end

local obstacles_ = {}

local function BuildObstacles()
    obstacles_ = {}
    local isls = Config.World.islands or { Config.World.island }
    for _, I in ipairs(isls) do
        obstacles_[#obstacles_ + 1] = { x = I.x, y = I.y, r = I.radius + 1.2 }
    end
    for _, r in ipairs(Config.World.rocks) do
        obstacles_[#obstacles_ + 1] = { x = r.x, y = r.y, r = 1.0 * r.s + 0.6 }
    end
    for _, w in ipairs(Config.World.wrecks) do
        obstacles_[#obstacles_ + 1] = { x = w.x, y = w.y, r = 1.5 * w.s + 0.6 }
    end
end

local function InsideObstacle(x, y, pad)
    for i = 1, #obstacles_ do
        local o = obstacles_[i]
        if Dist2(x, y, o.x, o.y) < (o.r + (pad or 0)) ^ 2 then return true end
    end
    return false
end

function World.HullRadius()
    return (State.VehicleDef().hullR) or Config.Raft.radius
end

local function HullExtra()
    return math.max(0, World.HullRadius() - Config.Raft.radius)
end

function World.TargetCamMeters()
    if World.mode ~= "ocean" then return Config.View.metersAcross end
    local base = (State.VehicleDef().camMeters) or Config.View.metersAcross
    return Build.mode.active and (base + 2.5) or base
end

function World.GetCharLocalPos()
    local vTier = (State.data and State.data.raft and State.data.raft.vehicle) or 1
    local maxD = State.MaxDecks()
    local curD = State.ActiveDeck()
    if vTier >= 6 and curD == maxD then
        if vTier == 6 then return 0.35, -4.2
        elseif vTier == 7 then return 0.35, -6.4
        else return 0.40, -9.7 end
    end
    return CHAR_X, CHAR_Y
end

local function SalvageRange()
    local S = Config.Salvage
    local r = S.range + (State.HookLevel() - 1) * S.rangePerHook + HullExtra()
    local eff = State.GetEffects()
    if eff.darkNight then r = r * 0.8 end
    return r
end

local function PickType()
    local lv = State.data.level or 1
    local isStorm = State.data.dayNight.weather == "storm"
    local total = 0
    for _, t in ipairs(Config.DebrisOrder) do
        local dt = Config.DebrisTypes[t]
        local w = (lv >= 5 and dt.w3) or (lv >= 2 and dt.w2) or dt.weight
        if t == World.boostType then w = w * 4 end
        if isStorm and (t == "supply" or t == "message") then w = w * 3 end
        total = total + w
    end
    local r = rand() * total
    for _, t in ipairs(Config.DebrisOrder) do
        local dt = Config.DebrisTypes[t]
        local w = (lv >= 5 and dt.w3) or (lv >= 2 and dt.w2) or dt.weight
        if t == World.boostType then w = w * 4 end
        if isStorm and (t == "supply" or t == "message") then w = w * 3 end
        r = r - w
        if r <= 0 then return t end
    end
    return Config.DebrisOrder[1]
end

local function PlaceSlot(slot, t, x, y)
    slot.active = true
    slot.pulled = false
    slot.type = t
    slot.x, slot.y = x, y
    slot.ox, slot.oy = nil, nil
    slot.rot = rand() * math.pi * 2
    slot.spin = (rand() - 0.5) * 0.5
    slot.phase = rand() * math.pi * 2
    slot.scale = 1
    slot.age = 0
end

local function RespawnSlot(slot, t, minD, maxD)
    local D = Config.Debris
    local raft = World.raft
    local baseA
    if raft.speed > 0.6 then
        baseA = math.atan(raft.vy, raft.vx)
    else
        baseA = math.atan(-D.current.y, -D.current.x)
    end
    local extra = HullExtra()
    minD, maxD = (minD or D.spawnMin) + extra, (maxD or D.spawnMax) + extra
    local x, y = raft.x, raft.y + minD
    for _ = 1, 6 do
        local a = baseA + (rand() - 0.5) * 2.2
        local d = minD + rand() * (maxD - minD)
        x, y = raft.x + math.cos(a) * d, raft.y + math.sin(a) * d
        if not InsideObstacle(x, y, 1.0) then break end
    end
    PlaceSlot(slot, t or PickType(), x, y)
end

local function InitDebris()
    local D = Config.Debris
    World.debris = {}
    for i = 1, D.poolSize do
        World.debris[i] = { active = false, pulled = false, type = "plank", x = 0, y = 0, rot = 0, spin = 0, phase = 0, scale = 1, age = 0 }
    end
    local preset = {
        { "crate", D.firstSpawn.x, D.firstSpawn.y },
        { "plank", -2.6, 6.4 },
        { "barrel", 3.4, 9.2 },
        { "leaves", -3.2, -4.6 },
        { "plank", 2.8, -7.4 },
        { "coconut", -1.4, 11.8 },
    }
    for i = 1, math.min(#preset, #World.debris) do
        local p = preset[i]
        PlaceSlot(World.debris[i], p[1], p[2], p[3])
    end
    for i = #preset + 1, #World.debris do
        RespawnSlot(World.debris[i], nil, 9, D.spawnMax)
    end
end

local function NearestSlot(maxDist)
    local raft = World.raft
    local best, bestD = nil, maxDist * maxDist
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active and not s.pulled then
            local d = Dist2(s.x, s.y, raft.x, raft.y)
            if d < bestD then best, bestD = s, d end
        end
    end
    return best
end

local wakeNext_, splashNext_ = 1, 1
local wakeTimer_ = 0

local function InitFx()
    World.wake, World.splash = {}, {}
    for i = 1, WAKE_N do World.wake[i] = { on = false, x = 0, y = 0, t = 0, life = 1.4, s = 1 } end
    for i = 1, SPLASH_N do World.splash[i] = { on = false, x = 0, y = 0, t = 0, life = 0.6, s = 1 } end
end

local function SpawnWake(x, y, s)
    local w = World.wake[wakeNext_]
    wakeNext_ = wakeNext_ % WAKE_N + 1
    w.on, w.x, w.y, w.t, w.s = true, x, y, 0, s
end

local function SpawnSplash(x, y, s)
    local p = World.splash[splashNext_]
    splashNext_ = splashNext_ % SPLASH_N + 1
    p.on, p.x, p.y, p.t, p.s = true, x, y, 0, s or 1
end

local function UpdateFx(dt)
    for i = 1, WAKE_N do
        local w = World.wake[i]
        if w.on then
            w.t = w.t + dt
            if w.t >= w.life then w.on = false end
        end
    end
    for i = 1, SPLASH_N do
        local p = World.splash[i]
        if p.on then
            p.t = p.t + dt
            if p.t >= p.life then p.on = false end
        end
    end
end

function World.Init()
    print("[World] Init (2D top-down)")
    World.time = 0
    World.mode = "ocean"
    local r = World.raft
    r.x, r.y, r.vx, r.vy, r.speed, r.face, r.throwFace = 0, 0, 0, 0, 0, math.pi * 0.5, nil
    World.cam.x, World.cam.y = 0, 0
    World.camMeters = World.TargetCamMeters()
    lastVehicleTier_ = State.data.raft.vehicle or 1
    local h = World.hook
    h.state, h.t, h.slot, h.cooldown, h.k = "idle", 0, nil, 0, 0
    World.marker.slot, World.marker.inRange = nil, false
    World.boostType = nil
    BuildObstacles()
    InitFx()
    InitDebris()
    Shark.Init()
    Fishing.Cancel()
    World.islandDist = math.sqrt(Dist2(0, 0, Config.World.island.x, Config.World.island.y))
    print("[World] debris=" .. #World.debris .. " obstacles=" .. #obstacles_)
end

function World.HandPos()
    local r = World.raft
    local cx, cy = World.GetCharLocalPos()
    return r.x + cx + math.cos(r.face) * 0.25, r.y + cy + math.sin(r.face) * 0.25
end

function World.TrySalvage()
    local h = World.hook
    if h.state ~= "idle" or h.cooldown > 0 or Fishing.IsActive() then return false, "busy" end
    local slot = NearestSlot(SalvageRange())
    if not slot then return false, "far" end
    slot.pulled = true
    h.slot = slot
    h.state = "throw"
    h.t = 0
    local hx, hy = World.HandPos()
    h.x, h.y, h.h = hx, hy, 1.0
    World.raft.throwFace = math.atan(slot.y - hy, slot.x - hx)
    print("[World] salvage start: " .. slot.type)
    if World.onThrow then World.onThrow() end
    return true
end

function World.GetSeaZone()
    local d = math.sqrt(World.raft.x * World.raft.x + World.raft.y * World.raft.y)
    if d >= 240 then return "far" end
    if d >= 110 then return "mid" end
    return "near"
end

function World.NearReef()
    for _, rk in ipairs(Config.World.rocks) do
        if Dist2(World.raft.x, World.raft.y, rk.x, rk.y) <= 10 * 10 then return true end
    end
    return false
end

function World.NearIsland()
    local isls = Config.World.islands or { Config.World.island }
    local dist = Config.World.reachDist + HullExtra()
    for _, I in ipairs(isls) do
        if Dist2(World.raft.x, World.raft.y, I.x, I.y) <= (dist ^ 2) then
            return I
        end
    end
    return nil
end

function World.NearWreck()
    local dist = 5.5 + HullExtra()
    for i, w in ipairs(Config.World.wrecks) do
        if Dist2(World.raft.x, World.raft.y, w.x, w.y) <= (dist * dist) then
            return i, w
        end
    end
    return nil
end

function World.NearMerchant()
    if not State.data.merchant.active then return false end
    local dist = 8.0 + HullExtra()
    return Dist2(World.raft.x, World.raft.y, World.merchantPos.x, World.merchantPos.y) <= (dist * dist)
end

function World.GetActiveFacility()
    local best, bestPri = nil, 0
    for _, f in pairs(State.data.raft.facilities) do
        local pri = 0
        if f.state == "ready" then pri = 3
        elseif (f.id == "planter" or f.id == "greenhouse") and (not f.crop or not f.watered) then pri = 2
        elseif f.id == "purifier" or f.id == "grill" or f.id == "smelter" or f.id == "loom" or f.id == "bed" or f.id == "anchor" or f.id == "stew_pot" then
            pri = 1
        end
        if pri > bestPri then best, bestPri = f, pri end
    end
    return best
end

function World.StartFishing()
    if World.mode ~= "ocean" or World.hook.state ~= "idle" then return false, "busy" end
    local r = World.raft
    local fx = r.x + math.cos(r.face) * 2.8
    local fy = r.y + math.sin(r.face) * 2.8
    local ok, reason = Fishing.Start(fx, fy, World.GetSeaZone(), World.NearReef())
    if ok then
        SpawnSplash(fx, fy, 0.8)
        if World.onThrow then World.onThrow() end
    end
    return ok, reason
end

function World.EnterIsland(id)
    World.mode = "island"
    Island.Enter(id)
    World.cam.x, World.cam.y = Island.player.x, Island.player.y
end

function World.LeaveIsland()
    World.mode = "ocean"
    World.cam.x, World.cam.y = World.raft.x, World.raft.y
end

function World.EnterDive(wreckIdx, force)
    local ok, reason = Dive.Start(wreckIdx, force)
    if not ok then return false, reason end
    World.mode = "dive"
    World.cam.x = math.max(-6.0, math.min(6.0, Dive.diver.x))
    World.cam.y = math.max(-11.8, math.min(-2.8, Dive.diver.y - 1.2))
    return true
end

function World.LeaveDive(reason)
    if Dive.active then Dive.Finish(reason or "manual") end
    World.mode = "ocean"
    World.cam.x, World.cam.y = World.raft.x, World.raft.y
end

-- 主按钮动作（海洋打捞 / 岛上采集 / 水下射叉与物理交互，绝不与设施按键混切）
function World.GetPrimaryAction()
    if World.mode == "dive" then
        local t = Dive.NearestTreasure()
        if t then
            if t.kind == "clam" then
                local open = Dive.IsClamOpen(t)
                return "dive_interact", open and "采珠" or "闭合", open and "dive_clam" or "dive_clam_closed", open
            elseif t.kind == "crate" then
                return "dive_interact", "撬箱", "dive_crate", true
            elseif t.kind == "chest" then
                return "dive_interact", "撬锁", "dive_chest", true
            else
                return "dive_interact", "挖瓶", "dive_bottle", true
            end
        end
        return "dive_harpoon", "射叉", "dive_harpoon", (Dive.FindAimFish() ~= nil)
    end
    if World.mode == "island" then
        local ready = Island.NearestNode() ~= nil
        return "gather", "采集", "gather", ready
    end
    return "salvage", "打捞", "hand", World.HasTargetInRange()
end

-- 独立场景交互按钮动作（仅管外部邂逅与转场：上浮/返航/赶鲨/商人/登岛/潜水；竹筏设施改由直接点击开启）
function World.GetInteractAction()
    if World.mode == "dive" then
        return "surface", "上浮", "sail", (Dive.diver.y >= -3.6 or Dive.TotalHaulCount() >= 6)
    end
    if World.mode == "island" then
        return "leave_island", "返航", "sail", Island.NearDock()
    end
    if Shark.IsThreat() then return "shark", "赶鲨", "spear", true end
    if World.NearMerchant() then return "merchant", "交易", "merchant", true end
    local isl = World.NearIsland()
    if isl and (State.data.level >= 2 or State.data.quest >= 10) then
        return "island", "登岛", "island", true
    end
    local wk = World.NearWreck()
    if wk and State.data.level >= 3 then
        return "dive", "潜水", "dive", true
    end
    return nil
end

function World.GetContextAction()
    local ik, il = World.GetInteractAction()
    if ik then return ik, il end
    local pk, pl = World.GetPrimaryAction()
    return pk, pl
end

local function UpdateHook(dt)
    local h = World.hook
    if h.cooldown > 0 then h.cooldown = h.cooldown - dt end
    if h.state == "idle" then return end
    local S = Config.Salvage
    local slot = h.slot
    local hx, hy = World.HandPos()
    h.t = h.t + dt
    if h.state == "throw" then
        local k = math.min(1, h.t / S.throwTime)
        h.k = k
        h.x = hx + (slot.x - hx) * k
        h.y = hy + (slot.y - hy) * k
        h.h = 1.0 * (1 - k) + 4 * k * (1 - k) * 1.4
        if k >= 1 then
            h.state, h.t, h.h = "pull", 0, 0
            SpawnSplash(slot.x, slot.y, 1.0)
            if World.onSplash then World.onSplash(slot.x, slot.y) end
        end
    elseif h.state == "pull" then
        local k = math.min(1, h.t / S.pullTime)
        h.k = k
        local e = k * k
        local r = World.raft
        if not slot.ox then slot.ox, slot.oy = slot.x, slot.y end
        local ex, ey = r.x + (slot.ox - r.x) * 0.22, r.y + (slot.oy - r.y) * 0.22
        slot.x = slot.ox + (ex - slot.ox) * e
        slot.y = slot.oy + (ey - slot.oy) * e
        slot.scale = 1 - 0.45 * e
        h.x, h.y, h.h = slot.x, slot.y, 0.25 * e
        if k >= 1 then
            local t = slot.type
            local sx, sy = World.ToUI(slot.x, slot.y, 0.3)
            SpawnSplash(slot.x, slot.y, 0.6)
            local cd = S.cooldown * (State.GetEffects().hungry and 1.4 or 1.0)
            h.state, h.slot, h.cooldown = "idle", nil, cd
            World.raft.throwFace = nil
            slot.active = false
            if World.onSalvaged then World.onSalvaged(t, sx, sy) end
            RespawnSlot(slot)
        end
    end
end

local function UpdateRaft(dt, mx, my)
    local R = Config.Raft
    local r = World.raft
    local eff = State.GetEffects()
    local maxSpd = Build.GetSpeedBonus() * (eff.thirsty and 0.75 or 1.0)
    local anchored = Build.HasAnchor()
    local len = math.sqrt(mx * mx + my * my)
    if len > 1 then mx, my, len = mx / len, my / len, 1 end
    if anchored then mx, my, len = 0, 0, 0 end
    local tvx, tvy = mx * maxSpd, my * maxSpd
    local rate = (len > 0.01) and (R.accel / R.maxSpeed * 2) or (R.drag / R.maxSpeed * 2)
    local k = math.min(1, rate * dt)
    r.vx = r.vx + (tvx - r.vx) * k
    r.vy = r.vy + (tvy - r.vy) * k
    r.x = r.x + r.vx * dt
    r.y = r.y + r.vy * dt
    -- 风暴侧风推船（下锚可稳住船身）
    if eff.storm and not anchored then
        r.x = r.x + 0.85 * dt
        r.y = r.y - 0.35 * dt
    end
    for i = 1, #obstacles_ do
        local o = obstacles_[i]
        local minD = o.r + R.radius
        local dx, dy = r.x - o.x, r.y - o.y
        local d2 = dx * dx + dy * dy
        if d2 < minD * minD and d2 > 1e-6 then
            local d = math.sqrt(d2)
            local nx, ny = dx / d, dy / d
            r.x, r.y = o.x + nx * minD, o.y + ny * minD
            local vn = r.vx * nx + r.vy * ny
            if vn < 0 then r.vx, r.vy = r.vx - vn * nx, r.vy - vn * ny end
        end
    end
    r.speed = math.sqrt(r.vx * r.vx + r.vy * r.vy)
    if (State.data.raft.vehicle or 1) >= 4 and (State.data.raft.fuel or 0) > 0 and r.speed > 0.3 then
        State.data.raft.fuel = math.max(0, State.data.raft.fuel - dt)
    end
    local target = r.throwFace
    if not target and r.speed > 0.3 then target = math.atan(r.vy, r.vx) end
    if target then r.face = AngleLerp(r.face, target, math.min(1, R.turnRate * dt)) end
    if r.speed > 0.5 then
        wakeTimer_ = wakeTimer_ - dt
        if wakeTimer_ <= 0 then
            wakeTimer_ = 0.09
            local nx, ny = -r.vx / r.speed, -r.vy / r.speed
            local side = (rand() < 0.5) and -1 or 1
            local px, py = -ny * side, nx * side
            SpawnWake(r.x + nx * 1.9 + px * (0.6 + rand() * 0.9), r.y + ny * 1.9 + py * (0.6 + rand() * 0.9),
                0.7 + r.speed * 0.15)
        end
    end
    local I = Config.World.island
    World.islandDist = math.sqrt(Dist2(r.x, r.y, I.x, I.y))
    -- 商人小船停靠位置随船体半径自适应偏移，避免穿入巨轮船身
    local minMerchantDist = World.HullRadius() + 2.6
    if not State.data.merchant.active then
        World.merchantPos.x = r.x + minMerchantDist
        World.merchantPos.y = r.y - 2.6
    else
        local mdx = World.merchantPos.x - r.x
        local mdy = World.merchantPos.y - r.y
        if (mdx * mdx + mdy * mdy) < (minMerchantDist * minMerchantDist) then
            World.merchantPos.x = r.x + minMerchantDist
            World.merchantPos.y = r.y - 2.6
        end
    end
end

local function UpdateIslandWalk(dt, mx, my)
    local p = Island.player
    local spd = 4.0
    local len = math.sqrt(mx * mx + my * my)
    if len > 1 then mx, my = mx / len, my / len end
    p.x = p.x + mx * spd * dt
    p.y = p.y + my * spd * dt
    for _, ob in ipairs(Island.GetObstacles()) do
        local minD = ob.r + 0.42
        local dx, dy = p.x - ob.x, p.y - ob.y
        local d2 = dx * dx + dy * dy
        if d2 < minD * minD and d2 > 1e-6 then
            local d = math.sqrt(d2)
            p.x = ob.x + (dx / d) * minD
            p.y = ob.y + (dy / d) * minD
        end
    end
    p.x, p.y = Island.ClampPlayer(p.x, p.y)
    if len > 0.1 then p.face = math.atan(my, mx) end
end

local function UpdateDebris(dt)
    local D = Config.Debris
    local raft = World.raft
    local despawn = D.despawn + HullExtra()
    local despawn2 = despawn * despawn
    local stormMul = (State.data.dayNight.weather == "storm") and 1.6 or 1.0
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active and not s.pulled then
            s.age = s.age + dt
            s.x = s.x + D.current.x * stormMul * dt
            s.y = s.y + D.current.y * stormMul * dt
            s.rot = s.rot + s.spin * dt
            if Dist2(s.x, s.y, raft.x, raft.y) > despawn2 or InsideObstacle(s.x, s.y, -0.4) then
                RespawnSlot(s)
            end
        end
    end
end

local function UpdateMarker(dt)
    local m = World.marker
    m.t = m.t + dt
    local slot = nil
    if World.hook.state == "idle" then slot = NearestSlot(Config.Salvage.markerRange + HullExtra()) end
    m.slot = slot
    if slot then
        local r = World.raft
        m.inRange = Dist2(slot.x, slot.y, r.x, r.y) <= SalvageRange() ^ 2
    else
        m.inRange = false
    end
end

local function UpdateCamera(dt)
    if World.mode == "dive" then
        local d = Dive.diver
        local tx = math.max(-6.2, math.min(6.2, d.x))
        local ty = math.max(-11.8, math.min(-2.5, d.y - 0.8))
        local k = math.min(1, 7 * dt)
        World.cam.x = World.cam.x + (tx - World.cam.x) * k
        World.cam.y = World.cam.y + (ty - World.cam.y) * k
        return
    end
    if World.mode == "island" then
        local tx, ty = Island.player.x, Island.player.y
        local k = math.min(1, 7 * dt)
        World.cam.x = World.cam.x + (tx - World.cam.x) * k
        World.cam.y = World.cam.y + (ty - World.cam.y) * k
        return
    end
    local V = Config.View
    local r = World.raft
    local maxS = Config.Raft.maxSpeed
    local tx = r.x + r.vx / maxS * V.lookAhead
    local ty = r.y + r.vy / maxS * V.lookAhead
    local k = math.min(1, V.follow * dt)
    World.cam.x = World.cam.x + (tx - World.cam.x) * k
    World.cam.y = World.cam.y + (ty - World.cam.y) * k
end

function World.Update(dt, mx, my, playing)
    World.time = World.time + dt
    local vNow = (State.data and State.data.raft and State.data.raft.vehicle) or 1
    local tgtCam = World.TargetCamMeters()
    if vNow ~= lastVehicleTier_ then
        lastVehicleTier_ = vNow
        World.camMeters = tgtCam
    else
        World.camMeters = World.camMeters + (tgtCam - World.camMeters) * math.min(1, 6 * dt)
    end
    if World.mode == "dive" then
        if playing then
            local ended = Dive.Update(dt, mx or 0, my or 0)
            if ended then
                World.mode = "ocean"
                World.cam.x, World.cam.y = World.raft.x, World.raft.y
                return
            end
        end
        UpdateCamera(dt)
        return
    end
    if World.mode == "island" then
        UpdateIslandWalk(dt, mx or 0, my or 0)
        UpdateCamera(dt)
        return
    end
    UpdateRaft(dt, mx or 0, my or 0)
    UpdateDebris(dt)
    UpdateHook(dt)
    UpdateMarker(dt)
    UpdateFx(dt)
    UpdateCamera(dt)
    if playing then
        DayNight.Update(dt)
        Fishing.Update(dt)
        Facilities.Update(dt, os.time())
        Shark.Update(dt, World.raft.x, World.raft.y)
        Island.UpdateCatAndMerchant(dt)
    end
end

function World.SetView(x, y, w, h)
    local v = World.view
    v.x, v.y, v.w, v.h = x, y, w, h
    local meters = World.mode == "ocean" and (World.camMeters or World.TargetCamMeters()) or Config.View.metersAcross
    v.ppm = math.max(1, math.floor(math.max(1, math.min(w, h)) / meters + 0.5))
end

function World.ToScreen(wx, wy, h)
    local v = World.view
    local ppm = v.ppm
    local floor = math.floor
    local sx = v.x + floor(v.w * 0.5) + floor(wx * ppm + 0.5) - floor(World.cam.x * ppm + 0.5)
    local sy = v.y + floor(v.h * Config.View.focusY) - floor(wy * ppm + 0.5) + floor(World.cam.y * ppm + 0.5)
        - floor((h or 0) * ppm * Config.View.heightK + 0.5)
    return sx, sy
end

World.ui = { ox = 0, oy = 0, s = 1 }

function World.ToUI(wx, wy, h)
    local sx, sy = World.ToScreen(wx, wy, h)
    local u = World.ui
    return u.ox + sx * u.s, u.oy + sy * u.s
end

function World.UIToWorld(ux, uy)
    local u = World.ui
    local v = World.view
    local s = (u.s and u.s > 0) and u.s or 1
    local sx = (ux - (u.ox or 0)) / s
    local sy = (uy - (u.oy or 0)) / s
    local ppm = (v.ppm and v.ppm > 0) and v.ppm or 29
    local wx = World.cam.x + (sx - v.x - v.w * 0.5) / ppm
    local wy = World.cam.y - (sy - v.y - v.h * Config.View.focusY) / ppm
    return wx, wy
end

function World.PickFacilityAtUI(ux, uy)
    if World.mode ~= "ocean" then return nil end
    local wx, wy = World.UIToWorld(ux, uy)
    local r = World.raft
    local lx, ly = wx - r.x, wy - r.y
    local g = Config.Raft.gridSize
    local maxR2 = (g * 0.85) ^ 2
    local curD = State.ActiveDeck()
    local best, bestD = nil, maxR2
    for _, f in pairs(State.data.raft.facilities) do
        if (f.deck or 1) == curD then
            local fx, fy = Build.GridToLocal(f.gx, f.gy)
            -- 设施贴图视觉重心在格心略偏上（~0.16m），兼顾脚底与顶部的点选
            local dx, dy = lx - fx, ly - (fy + g * 0.16)
            local d2 = dx * dx + dy * dy
            if d2 < bestD then best, bestD = f, d2 end
        end
    end
    return best
end

function World.PickGridAtUI(ux, uy)
    local wx, wy = World.UIToWorld(ux, uy)
    local r = World.raft
    local g = Config.Raft.gridSize
    local gx = math.floor((wx - r.x) / g + 0.5)
    local gy = math.floor((wy - r.y) / g + 0.5)
    local rx, ry = Build.DeckBounds(State.ActiveDeck())
    gx = math.max(-rx, math.min(rx, gx))
    gy = math.max(-ry, math.min(ry, gy))
    return gx, gy
end

function World.PickMerchantAtUI(ux, uy)
    if World.mode ~= "ocean" or not State.data.merchant.active then return false end
    local wx, wy = World.UIToWorld(ux, uy)
    return Dist2(wx, wy, World.merchantPos.x, World.merchantPos.y) <= (1.9 * 1.9)
end

function World.VisibleBounds(margin)
    local v = World.view
    margin = margin or 0
    local left = World.cam.x - (v.w * 0.5) / v.ppm - margin
    local right = World.cam.x + (v.w * 0.5) / v.ppm + margin
    local top = World.cam.y + (v.h * Config.View.focusY) / v.ppm + margin
    local bottom = World.cam.y - (v.h * (1 - Config.View.focusY)) / v.ppm - margin
    return left, right, bottom, top
end

function World.HasTargetInRange()
    return World.marker.inRange == true and World.hook.state == "idle"
end

function World.IsBusy()
    return World.hook.state ~= "idle"
end

function World.EnsureDebrisType(t)
    World.boostType = t
    local r = World.raft
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active and s.type == t and Dist2(s.x, s.y, r.x, r.y) < 16 * 16 then return end
    end
    local far, farD = nil, -1
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active and not s.pulled then
            local d = Dist2(s.x, s.y, r.x, r.y)
            if d > farD then far, farD = s, d end
        end
    end
    if far then RespawnSlot(far, t, 12, 15) end
end

function World.ClearBoost()
    World.boostType = nil
end

return World
