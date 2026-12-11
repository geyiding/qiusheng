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

local World = {}

local rand = math.random

World.time = 0
World.mode = "ocean" -- ocean | island
World.raft = { x = 0, y = 0, vx = 0, vy = 0, speed = 0, face = math.pi * 0.5, throwFace = nil }
World.cam = { x = 0, y = 0 }
World.view = { x = 0, y = 0, w = 390, h = 844, ppm = 39 }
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

local function SalvageRange()
    local S = Config.Salvage
    local r = S.range + (State.HookLevel() - 1) * S.rangePerHook
    local eff = State.GetEffects()
    if eff.darkNight then r = r * 0.8 end
    return r
end

local function PickType()
    local lv = State.data.level or 1
    local total = 0
    for _, t in ipairs(Config.DebrisOrder) do
        local dt = Config.DebrisTypes[t]
        local w = (lv >= 5 and dt.w3) or (lv >= 2 and dt.w2) or dt.weight
        if t == World.boostType then w = w * 4 end
        total = total + w
    end
    local r = rand() * total
    for _, t in ipairs(Config.DebrisOrder) do
        local dt = Config.DebrisTypes[t]
        local w = (lv >= 5 and dt.w3) or (lv >= 2 and dt.w2) or dt.weight
        if t == World.boostType then w = w * 4 end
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
    minD, maxD = minD or D.spawnMin, maxD or D.spawnMax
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
    return r.x + CHAR_X + math.cos(r.face) * 0.25, r.y + CHAR_Y + math.sin(r.face) * 0.25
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
    if d >= 900 then return "far" end
    if d >= 300 then return "mid" end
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
    for _, I in ipairs(isls) do
        if Dist2(World.raft.x, World.raft.y, I.x, I.y) <= (Config.World.reachDist ^ 2) then
            return I
        end
    end
    return nil
end

function World.NearWreck()
    for i, w in ipairs(Config.World.wrecks) do
        if Dist2(World.raft.x, World.raft.y, w.x, w.y) <= (5.5 * 5.5) then
            return i, w
        end
    end
    return nil
end

function World.NearMerchant()
    if not State.data.merchant.active then return false end
    return Dist2(World.raft.x, World.raft.y, World.merchantPos.x, World.merchantPos.y) <= 8 * 8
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
end

function World.LeaveIsland()
    World.mode = "ocean"
end

-- 主按钮动作（始终负责海面打捞 / 岛上采集，不与设备按钮混切）
function World.GetPrimaryAction()
    if World.mode == "island" then
        local ready = Island.NearestNode() ~= nil
        return "gather", "采集", "gather", ready
    end
    return "salvage", "打捞", "hand", World.HasTargetInRange()
end

-- 独立场景交互/设备按钮动作（仅在靠近设施/商人/小岛/沉船/鲨鱼或需返航时显示）
function World.GetInteractAction()
    if World.mode == "island" then
        return "leave_island", "返航", "sail", false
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
    local fac = World.GetActiveFacility()
    if fac then
        if fac.state == "ready" then return "collect", "收取", "chest", true end
        return "facility", "设施", fac.id or "purifier", false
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
            local cd = S.cooldown * (State.GetEffects().hungry and 1.5 or 1.0)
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
    local maxSpd = Build.GetSpeedBonus() * (eff.thirsty and 0.85 or 1.0)
    local len = math.sqrt(mx * mx + my * my)
    if len > 1 then mx, my, len = mx / len, my / len, 1 end
    if Build.HasAnchor() then mx, my, len = 0, 0, 0 end
    local tvx, tvy = mx * maxSpd, my * maxSpd
    local rate = (len > 0.01) and (R.accel / R.maxSpeed * 2) or (R.drag / R.maxSpeed * 2)
    local k = math.min(1, rate * dt)
    r.vx = r.vx + (tvx - r.vx) * k
    r.vy = r.vy + (tvy - r.vy) * k
    r.x = r.x + r.vx * dt
    r.y = r.y + r.vy * dt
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
    -- 商人小船停靠位置随木筏相对偏移更新
    if not State.data.merchant.active then
        World.merchantPos.x = r.x + 5.6
        World.merchantPos.y = r.y - 2.6
    end
end

local function UpdateIslandWalk(dt, mx, my)
    local p = Island.player
    local spd = 3.2
    local len = math.sqrt(mx * mx + my * my)
    if len > 1 then mx, my = mx / len, my / len end
    p.x = p.x + mx * spd * dt
    p.y = p.y + my * spd * dt
    local lim = 7.2
    local d = math.sqrt(p.x * p.x + p.y * p.y)
    if d > lim then p.x, p.y = p.x / d * lim, p.y / d * lim end
    if len > 0.1 then p.face = math.atan(my, mx) end
end

local function UpdateDebris(dt)
    local D = Config.Debris
    local raft = World.raft
    local despawn2 = D.despawn * D.despawn
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active and not s.pulled then
            s.age = s.age + dt
            s.x = s.x + D.current.x * dt
            s.y = s.y + D.current.y * dt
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
    if World.hook.state == "idle" then slot = NearestSlot(Config.Salvage.markerRange) end
    m.slot = slot
    if slot then
        local r = World.raft
        m.inRange = Dist2(slot.x, slot.y, r.x, r.y) <= SalvageRange() ^ 2
    else
        m.inRange = false
    end
end

local function UpdateCamera(dt)
    if World.mode == "island" then
        World.cam.x, World.cam.y = Island.player.x, Island.player.y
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
        Island.UpdateDive(dt)
    end
end

function World.SetView(x, y, w, h)
    local v = World.view
    v.x, v.y, v.w, v.h = x, y, w, h
    local meters = Build.mode.active and Config.View.buildMeters or Config.View.metersAcross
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
