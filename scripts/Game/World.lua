-- ============================================================================
-- Game/World.lua · 海面、潜水、三维椰林浅滩和其他群岛世界逻辑
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")
local Build = require("Game/Build")
local DayNight = require("Game/DayNight")
local Fishing = require("Game/Fishing")
local Facilities = require("Game/Facilities")
local Shark = require("Game/Shark")
local Island = require("Game/Island")
local Palm = require("Game/PalmExpedition")
local Dive = require("Game/Dive")

local Events=require("Game/Encounters")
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
World.encounters = {
    whirlpools = {},
    geysers = {},
    icebergs = {},
    krakens = {},
    whale = { x = 480, y = 260, ang = 0, lootSpot = nil, lootCd = 16, spotted = false },
    ghost = { x = -60, y = 840, ang = 0 },
}
World.inCurrentName = nil
World.tailwindActive = false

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

function World.ClearWater(x,y,r) return not InsideObstacle(x,y,r) end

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
    Events.paused=false
    local r = World.raft
    local savedW = State.data and State.data.world
    r.x = (savedW and savedW.raftX) or 0
    r.y = (savedW and savedW.raftY) or 0
    r.vx, r.vy, r.speed, r.face, r.throwFace = 0, 0, 0, math.pi * 0.5, nil
    World.cam.x, World.cam.y = r.x, r.y
    World.camMeters = World.TargetCamMeters()
    lastVehicleTier_ = State.data.raft.vehicle or 1
    local h = World.hook
    h.state, h.t, h.slot, h.cooldown, h.k = "idle", 0, nil, 0, 0
    World.marker.slot, World.marker.inRange = nil, false
    World.boostType = nil
    Palm.voyage.sync()
    BuildObstacles()
    InitFx()
    InitDebris()
    Shark.Init()
    Fishing.Cancel()
    local m = State.data and State.data.merchant
    if m and m.active then
        if m.anchorX and m.anchorY then
            World.merchantPos.x, World.merchantPos.y = m.anchorX, m.anchorY
        else
            World.AnchorMerchantNearRaft(true)
        end
    else
        World.merchantPos.x = r.x + World.HullRadius() + 3.4
        World.merchantPos.y = r.y - 2.6
    end
    World.encounters = {
        whirlpools = {},
        geysers = {},
        icebergs = {},
        krakens = {},
        whale = { x = 480, y = 260, ang = 0, lootSpot = nil, lootCd = 16, spotted = false },
        ghost = { x = -60, y = 840, ang = 0 },
        goldTide = { active = false, x = 0, y = 0, r = 9.5, timer = 0, cd = 18, spotted = false },
        rescue = { active = false, kind = "giant", x = 0, y = 0, timer = 0, cd = 32, rescued = false, count = 0 },
    }
    local enc = Config.World.encounters or {}
    for _, wp in ipairs(enc.whirlpools or {}) do
        World.encounters.whirlpools[#World.encounters.whirlpools + 1] = { id = wp.id, x = wp.x, y = wp.y, r = wp.r, lootCd = 0 }
    end
    for _, gy in ipairs(enc.geysers or {}) do
        World.encounters.geysers[#World.encounters.geysers + 1] = { id = gy.id, x = gy.x, y = gy.y, r = gy.r, phase = gy.phase or 0, cd = 0, cool = false, erupt = false }
    end
    for _, ib in ipairs(enc.icebergs or {}) do
        World.encounters.icebergs[#World.encounters.icebergs + 1] = { id = ib.id, x = ib.ax, y = ib.ay, ax = ib.ax, ay = ib.ay, r = ib.r, rx = ib.rx, ry = ib.ry, spd = ib.spd, cd = 0 }
    end
    for _, kz in ipairs(enc.krakenZones or {}) do
        World.encounters.krakens[#World.encounters.krakens + 1] = { id = kz.id, x = kz.x, y = kz.y, r = kz.r, hits = 0, need = 3, cdUntil = 0 }
    end
    World.islandDist = math.sqrt(Dist2(r.x, r.y, Config.World.island.x, Config.World.island.y))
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

function World.GetBiome()
    return State.BiomeAt(World.raft.x, World.raft.y)
end

function World.GetSeaZone()
    local b = World.GetBiome()
    if b == "calm" then return "near"
    elseif b == "kelp" then return "mid"
    elseif b == "deep" then return "far"
    end
    return b
end

local lastBiome_ = nil
local trailLastX_, trailLastY_ = nil, nil

local function RevealChunksNear(wx, wy, chunkSpan)
    local d = State.data
    if not d then return end
    d.visitedChunks = d.visitedChunks or {}
    local cx = math.floor((wx or 0) / 32 + 0.5)
    local cy = math.floor((wy or 0) / 32 + 0.5)
    local sp = chunkSpan or 1
    for ox = -sp, sp do
        for oy = -sp, sp do
            d.visitedChunks[(cx + ox) .. "," .. (cy + oy)] = true
        end
    end
end

function World.TrackExploration()
    local d = State.data
    if not d then return end
    d.visitedChunks = d.visitedChunks or {}
    d.island = d.island or {}
    d.island.discovered = d.island.discovered or { near_1 = true }
    d.world = d.world or { raftX = 0, raftY = 0, homeBeacon = true, customPins = {}, revealedAreas = {}, treasures = {}, trail = {}, lighthouses = {}, puzzles = {} }
    d.world.lighthouses = d.world.lighthouses or {}
    local rx, ry = World.raft.x, World.raft.y
    d.world.raftX = rx
    d.world.raftY = ry

    RevealChunksNear(rx, ry, 1)

    -- 航迹面包屑：每移动 18m 记一点，保留最近 80 点
    d.world.trail = d.world.trail or {}
    if not trailLastX_ then
        local tr = d.world.trail
        if #tr > 0 then
            trailLastX_, trailLastY_ = tr[#tr][1], tr[#tr][2]
        else
            trailLastX_, trailLastY_ = rx, ry
            tr[1] = { math.floor(rx + 0.5), math.floor(ry + 0.5) }
        end
    end
    local dxT, dyT = rx - trailLastX_, ry - trailLastY_
    if (dxT * dxT + dyT * dyT) >= 324 then
        trailLastX_, trailLastY_ = rx, ry
        local tr = d.world.trail
        tr[#tr + 1] = { math.floor(rx + 0.5), math.floor(ry + 0.5) }
        if #tr > 80 then table.remove(tr, 1) end
    end

    -- 自动发现 65m 内岛屿与 70m 内古灯塔
    for _, I in ipairs(Config.World.islands or {}) do
        if not d.island.discovered[I.id] and Dist2(rx, ry, I.x, I.y) <= (65 * 65) then
            d.island.discovered[I.id] = true
            State.Emit("toast", "发现新岛：" .. I.name)
        end
    end
    for _, lh in ipairs(Config.World.lighthouses or {}) do
        if Dist2(rx, ry, lh.x, lh.y) <= (70 * 70) then
            RevealChunksNear(lh.x, lh.y, 1)
        end
    end
    if d.world.radioTarget and Dist2(rx, ry, d.world.radioTarget.x, d.world.radioTarget.y) <= (40 * 40) then
        d.world.radioTarget = nil
    end

    -- 生物群落海域切换提醒 + 任务统计
    local biome = World.GetBiome()
    if d.questStats and d.questStats.biomes and not d.questStats.biomes[biome] then
        State.RecordStat("biome", biome, 1)
    end
    if lastBiome_ and biome ~= lastBiome_ then
        State.Emit("zoneChanged", biome)
    end
    lastBiome_ = biome
end

function World.UseTelescope()
    local d = State.data
    d.visitedChunks = d.visitedChunks or {}
    d.island.discovered = d.island.discovered or {}
    RevealChunksNear(World.raft.x, World.raft.y, 3)
    local revealedIsl = nil
    local bestD2 = 1e12
    for _, I in ipairs(Config.World.islands or {}) do
        if not d.island.discovered[I.id] then
            local dd = Dist2(World.raft.x, World.raft.y, I.x, I.y)
            if dd < bestD2 then bestD2 = dd; revealedIsl = I end
        end
    end
    if revealedIsl then
        d.island.discovered[revealedIsl.id] = true
        RevealChunksNear(revealedIsl.x, revealedIsl.y, 1)
    end
    State.Emit("mapReveal", revealedIsl and revealedIsl.name or nil)
    return true, revealedIsl
end

function World.UseRadioBeacon()
    local d = State.data
    d.world = d.world or {}
    d.world.lighthouses = d.world.lighthouses or {}
    d.island.discovered = d.island.discovered or {}
    local rx, ry = World.raft.x, World.raft.y
    local best, bestD2 = nil, 1e15
    for _, lh in ipairs(Config.World.lighthouses or {}) do
        if not d.world.lighthouses[lh.id] then
            local dd = Dist2(rx, ry, lh.x, lh.y)
            if dd < bestD2 then bestD2 = dd; best = { x = lh.x, y = lh.y, name = lh.name, kind = "lighthouse" } end
        end
    end
    for _, I in ipairs(Config.World.islands or {}) do
        if not d.island.discovered[I.id] then
            local dd = Dist2(rx, ry, I.x, I.y) * 0.85
            if dd < bestD2 then bestD2 = dd; best = { x = I.x, y = I.y, name = I.name, kind = "island" } end
        end
    end
    if not best then
        local allIsl = Config.World.islands or {}
        local pick = allIsl[#allIsl]
        if pick then best = { x = pick.x, y = pick.y, name = pick.name, kind = "island" } end
    end
    if best then
        d.world.radioTarget = best
        RevealChunksNear(best.x, best.y, 1)
        State.Emit("radioLock", best)
        return true, best
    end
    return false
end

function World.AnchorMerchantNearRaft(forceReposition)
    local r = World.raft
    local rx, ry = r.x or 0, r.y or 0
    local m = State.data and State.data.merchant
    if not forceReposition and m and m.active and m.anchorX and m.anchorY then
        World.merchantPos.x, World.merchantPos.y = m.anchorX, m.anchorY
        return m.anchorX, m.anchorY
    end
    local baseDist = World.HullRadius() + 3.4
    local angles = { 0, -0.45, 0.45, -1.0, 1.0, 2.2, -2.2, math.pi }
    local radii = { baseDist, baseDist + 4.5, baseDist + 9.0 }
    local pickX, pickY = rx + baseDist, ry
    local found = false
    for _, rad in ipairs(radii) do
        for _, a in ipairs(angles) do
            local cx = rx + math.cos(a) * rad
            local cy = ry + math.sin(a) * rad
            if not InsideObstacle(cx, cy, 2.2) then
                pickX, pickY = cx, cy
                found = true
                break
            end
        end
        if found then break end
    end
    World.merchantPos.x, World.merchantPos.y = pickX, pickY
    if m then
        m.anchorX, m.anchorY = pickX, pickY
    end
    return pickX, pickY
end

function World.GetCurrentPush(wx, wy)
    for _, c in ipairs(Config.World.currents or {}) do
        local vx, vy = c.x2 - c.x1, c.y2 - c.y1
        local len2 = vx * vx + vy * vy
        if len2 > 1 then
            local t = ((wx - c.x1) * vx + (wy - c.y1) * vy) / len2
            if t >= 0 and t <= 1 then
                local px, py = c.x1 + vx * t, c.y1 + vy * t
                local d2 = Dist2(wx, wy, px, py)
                if d2 <= (c.width * c.width) then
                    local len = math.sqrt(len2)
                    return vx / len, vy / len, c.speedMult or 1.65, c.name
                end
            end
        end
    end
    return nil
end

function World.NearLighthouse(maxDist)
    local r = (maxDist or 16) + HullExtra()
    local r2 = r * r
    for _, lh in ipairs(Config.World.lighthouses or {}) do
        if Dist2(World.raft.x, World.raft.y, lh.x, lh.y) <= r2 then
            return lh
        end
    end
    return nil
end

function World.InteractLighthouse(lh, forceFree)
    lh = lh or World.NearLighthouse()
    if not lh then return false, "far" end
    local d = State.data
    d.world = d.world or {}
    d.world.lighthouses = d.world.lighthouses or {}
    if d.world.lighthouses[lh.id] then
        return true, "already_lit", lh
    end
    if not forceFree and lh.cost and not State.HasCost(lh.cost) then
        return false, "lack", lh
    end
    if not forceFree and lh.cost then
        State.SpendCost(lh.cost)
    end
    d.world.lighthouses[lh.id] = true
    local span = math.max(2, math.floor((lh.revealR or 180) / 32))
    RevealChunksNear(lh.x, lh.y, span)
    for _, I in ipairs(Config.World.islands or {}) do
        if Dist2(lh.x, lh.y, I.x, I.y) <= (lh.revealR * lh.revealR) then
            d.island.discovered[I.id] = true
        end
    end
    State.AddXP(90)
    State.RecordStat("lighthouse", lh.id, 1)
    State.Emit("lighthouseLit", lh)
    return true, "lit", lh
end

function World.WarpToLighthouse(lhId)
    local d = State.data
    if not d or not d.world or not d.world.lighthouses or not d.world.lighthouses[lhId] then
        return false, "unlit"
    end
    local target = nil
    for _, lh in ipairs(Config.World.lighthouses or {}) do
        if lh.id == lhId then target = lh; break end
    end
    if not target then return false, "missing" end
    World.raft.x = target.x + 8
    World.raft.y = target.y - 10
    World.raft.vx, World.raft.vy, World.raft.speed = 0, 0, 0
    World.cam.x, World.cam.y = World.raft.x, World.raft.y
    World.TrackExploration()
    State.Emit("warp", target)
    return true, target
end

function World.NearGeyser()
    local rx, ry = World.raft.x, World.raft.y
    local rad = 14 + HullExtra()
    for _, gy in ipairs(World.encounters.geysers or {}) do
        if gy.cool and (gy.cd or 0) <= 0 and Dist2(rx, ry, gy.x, gy.y) <= (rad * rad) then
            return gy
        end
    end
    return nil
end

function World.HarvestGeyser(gy)
    gy = gy or World.NearGeyser()
    if not gy then return false, "busy" end
    gy.cd = 35
    State.AddItem("obsidian", 1)
    State.AddItem("sulfur", 2)
    if math.random() < 0.35 then State.AddItem("steam_core", 1) end
    State.AddXP(42)
    State.Emit("geyserHarvest", gy)
    return true
end

function World.NearIceberg()
    local rx, ry = World.raft.x, World.raft.y
    local rad = 14 + HullExtra()
    for _, ib in ipairs(World.encounters.icebergs or {}) do
        if (ib.cd or 0) <= 0 and Dist2(rx, ry, ib.x, ib.y) <= (rad * rad) then
            return ib
        end
    end
    return nil
end

function World.MineIceberg(ib)
    ib = ib or World.NearIceberg()
    if not ib then return false, "cd" end
    ib.cd = 35
    local eq = State.GetEquipBonuses and State.GetEquipBonuses() or {}
    local qty = 2 + ((eq.iceBonus or 0) > 0 and 2 or 0)
    State.AddItem("ice_crystal", qty)
    State.AddItem("frost_berry", 1)
    State.AddXP(40)
    State.Emit("icebergMine", qty)
    return true, qty
end

function World.NearWhaleLoot()
    local sp = World.encounters.whale and World.encounters.whale.lootSpot
    if not sp then return nil end
    local rad = 12 + HullExtra()
    if Dist2(World.raft.x, World.raft.y, sp.x, sp.y) <= (rad * rad) then
        return sp
    end
    return nil
end

function World.CollectWhaleLoot()
    local sp = World.NearWhaleLoot()
    if not sp then return false end
    World.encounters.whale.lootSpot = nil
    State.AddItem("ambergris", 1)
    State.AddItem("whale_oil", 1)
    State.AddXP(55)
    State.Emit("whaleSpot", "collect")
    return true
end

function World.NearGhostShip()
    local gs = World.encounters.ghost
    if not gs then return nil end
    local rad = 16 + HullExtra()
    if Dist2(World.raft.x, World.raft.y, gs.x, gs.y) <= (rad * rad) then
        return gs
    end
    return nil
end

function World.GhostTrade()
    if not World.NearGhostShip() then return false, "far" end
    if State.Count("deep_pearl") >= 1 then
        State.AddItem("deep_pearl", -1)
        State.AddItem("ghost_lantern", 1)
        State.AddXP(80)
        State.Emit("ghostTrade", "ghost_lantern")
        return true, "ghost_lantern"
    elseif State.Count("coin") >= 65 then
        State.AddItem("coin", -65)
        State.AddItem("abyssal_relic", 1)
        State.AddXP(65)
        State.Emit("ghostTrade", "abyssal_relic")
        return true, "abyssal_relic"
    end
    return false, "lack"
end

function World.ActiveKraken()
    local now = World.time or 0
    local rx, ry = World.raft.x, World.raft.y
    local rad = 22 + HullExtra()
    for _, kz in ipairs(World.encounters.krakens or {}) do
        if now >= (kz.cdUntil or 0) and Dist2(rx, ry, kz.x, kz.y) <= (rad * rad) then
            return kz
        end
    end
    return nil
end

function World.HitKraken(kz)
    kz = kz or World.ActiveKraken()
    if not kz then return false end
    local dmg = (State.Count("harpoon_steel") > 0 or State.Count("spear") > 0) and 2 or 1
    kz.hits = (kz.hits or 0) + dmg
    if kz.hits >= (kz.need or 3) then
        kz.hits = 0
        kz.cdUntil = (World.time or 0) + 180
        State.AddItem("abyssal_relic", 1)
        State.AddItem("royal_compass", 1)
        State.AddItem("coin", 45)
        State.AddXP(120)
        if State.data and State.data.world then
            State.data.world.krakenRepels = (State.data.world.krakenRepels or 0) + 1
        end
        State.Emit("krakenRepel", true)
        return true, true
    end
    State.Emit("krakenRepel", false)
    return true, false
end

function World.SpawnBottleTreasure()
    local d = State.data
    d.world = d.world or {}
    d.world.treasures = d.world.treasures or {}
    local active = 0
    for _, tr in ipairs(d.world.treasures) do
        if not tr.found then active = active + 1 end
    end
    if active >= 5 then
        for i = #d.world.treasures, 1, -1 do
            if d.world.treasures[i].found then table.remove(d.world.treasures, i) end
        end
    end
    local ang = math.random() * math.pi * 2
    local dist = 34 + math.random() * 44
    local tx = math.floor(World.raft.x + math.cos(ang) * dist + 0.5)
    local ty = math.floor(World.raft.y + math.sin(ang) * dist + 0.5)
    local spot = { x = tx, y = ty, found = false, day = d.dayNight.day or 1 }
    table.insert(d.world.treasures, spot)
    if #d.world.treasures > 6 then table.remove(d.world.treasures, 1) end
    local tcx = math.floor(tx / 32 + 0.5)
    local tcy = math.floor(ty / 32 + 0.5)
    d.visitedChunks[tcx .. "," .. tcy] = true
    State.Emit("treasureSpawn", spot)
    return spot
end

function World.NearTreasure()
    local d = State.data
    local trs = d and d.world and d.world.treasures
    if not trs then return nil end
    local r = 7.5 + HullExtra()
    local r2 = r * r
    for i, tr in ipairs(trs) do
        if not tr.found and Dist2(World.raft.x, World.raft.y, tr.x, tr.y) <= r2 then
            return tr, i
        end
    end
    return nil
end

function World.DigTreasure()
    local tr, idx = World.NearTreasure()
    if not tr then return false, "far" end
    tr.found = true
    local hasShovel = State.Count("shovel") > 0
    local coinGain = hasShovel and math.random(24, 38) or math.random(14, 24)
    State.AddItem("coin", coinGain)
    State.AddItem("deep_pearl", 1)
    if hasShovel then
        State.AddItem("chart_piece", 1)
    end
    if math.random() < 0.6 then
        State.AddItem("seed_pumpkin", 1)
    end
    State.AddXP(45)
    State.Emit("treasureFound", coinGain, hasShovel)
    table.remove(State.data.world.treasures, idx)
    return true, coinGain
end

function World.TowHome()
    local r = World.raft
    r.x, r.y, r.vx, r.vy, r.speed = 0, 0, 0, 0, 0
    World.cam.x, World.cam.y = 0, 0
    if State.data and State.data.world then
        State.data.world.raftX = 0
        State.data.world.raftY = 0
    end
    World.TrackExploration()
    State.Emit("towHome")
    return true
end

function World.ToggleCustomPin(wx, wy)
    local d = State.data
    d.world = d.world or {}
    d.world.customPins = d.world.customPins or {}
    local pins = d.world.customPins
    for i, p in ipairs(pins) do
        if Dist2(p.x, p.y, wx, wy) <= 18 * 18 then
            table.remove(pins, i)
            return false, #pins
        end
    end
    if #pins >= 8 then table.remove(pins, 1) end
    pins[#pins + 1] = { x = math.floor(wx + 0.5), y = math.floor(wy + 0.5) }
    return true, #pins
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

function World.SpawnGoldTide(x, y, dur)
    local gt = World.encounters and World.encounters.goldTide
    if not gt then return false end
    local r = World.raft
    if not x or not y then
        local a = (r.face or 0) + (rand() - 0.5) * 1.4
        local d = 18 + rand() * 14
        x = r.x + math.cos(a) * d
        y = r.y + math.sin(a) * d
    end
    gt.active = true
    gt.x, gt.y = x, y
    gt.r = 9.5
    gt.timer = dur or 55
    gt.cd = 65
    gt.spotted = false
    State.Emit("goldTideSpawn", gt)
    return true
end

function World.IsInGoldTide()
    local gt = World.encounters and World.encounters.goldTide
    if not gt or not gt.active then return false end
    local dist = (gt.r or 9.5) + World.HullRadius()
    return Dist2(World.raft.x, World.raft.y, gt.x, gt.y) <= (dist * dist)
end

function World.SpawnRescue(kind, x, y, dur)
    local rs = World.encounters and World.encounters.rescue
    if not rs then return false end
    local r = World.raft
    if not x or not y then
        local a = (r.face or 0) + (rand() - 0.5) * 2.0
        local d = 22 + rand() * 16
        x = r.x + math.cos(a) * d
        y = r.y + math.sin(a) * d
    end
    if not kind then
        kind = (((rs.count or 0) % 2) == 0) and "giant" or "sailor"
    end
    rs.active = true
    rs.kind = kind
    rs.x, rs.y = x, y
    rs.timer = dur or 75
    rs.cd = 85
    rs.rescued = false
    rs.count = (rs.count or 0) + 1
    State.Emit("rescueSpawn", rs)
    return true
end

function World.NearRescue()
    local rs = World.encounters and World.encounters.rescue
    if not rs or not rs.active then return false end
    local dist = World.HullRadius() + 6.5
    return Dist2(World.raft.x, World.raft.y, rs.x, rs.y) <= (dist * dist)
end

function World.CompleteRescue()
    local rs = World.encounters and World.encounters.rescue
    if not rs or not rs.active then return false end
    local kind = rs.kind or "giant"
    local rx, ry = rs.x, rs.y
    rs.active = false
    rs.rescued = true
    rs.cd = 85

    local rewards = {}
    local coins = (kind == "giant") and 55 or 38
    State.AddItem("coin", coins, true)
    rewards[#rewards + 1] = { "coin", coins }
    if kind == "giant" then
        State.AddItem("ambergris", 1, true)
        State.AddItem("whale_oil", 1, true)
        rewards[#rewards + 1] = { "ambergris", 1 }
        rewards[#rewards + 1] = { "whale_oil", 1 }
    else
        State.AddItem("metal", 2, true)
        State.AddItem("rope", 3, true)
        rewards[#rewards + 1] = { "metal", 2 }
        rewards[#rewards + 1] = { "rope", 3 }
    end
    State.AddXP(kind == "giant" and 60 or 45)
    local relicChance = (kind == "giant") and 0.65 or 0.40
    local relicId, isNewRelic = nil, false
    if State.RollRelic and math.random() < relicChance then
        relicId = State.RollRelic(kind == "giant")
        if relicId then
            State.AddItem(relicId, 1, true)
            isNewRelic = State.RecordRelic and State.RecordRelic(relicId) or false
        end
    end
    State.Emit("rescueDone", kind, rewards, relicId, isNewRelic)
    return true, kind, rewards, relicId, isNewRelic, rx, ry
end

function World.StartFishing()
    if World.mode ~= "ocean" or World.hook.state ~= "idle" then return false, "busy" end
    local r = World.raft
    local fx = r.x + math.cos(r.face) * 2.8
    local fy = r.y + math.sin(r.face) * 2.8
    local ok, reason = Fishing.Start(fx, fy, World.GetSeaZone(), World.NearReef(), { inGoldTide = World.IsInGoldTide() })
    if ok then
        SpawnSplash(fx, fy, 0.8)
        if World.onThrow then World.onThrow() end
    end
    return ok, reason
end

function World.OnPalm()
    return World.mode == "island" and Island.IsPalm()
end

function World.EnterIsland(id, resume)
    if id=="cache" and not Palm.voyage.unlocked() then return false end
    if id and Palm.voyage.log().closed==id then return false end
    World.mode = "island"
    Island.Enter(id, resume)
    World.cam.x, World.cam.y = Island.player.x, Island.player.y
end

function World.LeaveIsland()
    if World.OnPalm() then Palm.leave(); Palm.voyage.sync(); BuildObstacles() end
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
        if Island.IsPalm() then return Palm.primary(Island.NearestNode()) end
        local lm = Island.NearestLandmark and Island.NearestLandmark()
        if lm then
            return "landmark", lm.cta or "互动", lm.icon or "anchor", true
        end
        local near = Island.NearestNode()
        if near and near.kind == "clue" then
            return "gather", "挖沙", "shovel", true
        end
        return "gather", "采集", "gather", (near ~= nil)
    end
    return "salvage", "打捞", "hand", World.HasTargetInRange()
end

-- 独立场景交互按钮动作（仅管外部邂逅与转场：上浮/返航/赶鲨/海妖/灯塔/奇观/商人/登岛/潜水）
function World.GetInteractAction()
    if World.mode == "dive" then
        return "surface", "上浮", "sail", (Dive.diver.y >= -3.6 or Dive.TotalHaulCount() >= 6)
    end
    if World.mode == "island" then
        if Island.IsPalm() and not Island.NearDock() then return "island_map", "岛图", "compass", true end
        return "leave_island", "返航", "sail", Island.NearDock()
    end
    if Shark.IsThreat() then return "shark", "赶鲨", "spear", true end
    if World.ActiveKraken() then return "kraken", "击退", "spear", true end
    if Events.seaAction(World) then return Events.seaAction(World) end
    local lh = World.NearLighthouse()
    if lh and not (State.data.world and State.data.world.lighthouses and State.data.world.lighthouses[lh.id]) then
        return "lighthouse", "点亮", "lighthouse_lens", true
    end
    if World.NearRescue() then
        local rs = World.encounters.rescue
        if rs.kind == "giant" then
            return "rescue", "剪网", "spear", true
        end
        return "rescue", "救援", "rope", true
    end
    if World.NearGhostShip() then return "ghost_ship", "幽灵商", "ghost_lantern", true end
    if World.NearWhaleLoot() then return "whale_loot", "龙涎香", "ambergris", true end
    if World.NearGeyser() then return "geyser", "采硫", "obsidian", true end
    if World.NearIceberg() then return "iceberg", "凿冰", "ice_crystal", true end
    if World.NearMerchant() then return "merchant", "交易", "merchant", true end
    if World.NearTreasure and World.NearTreasure() then
        return "treasure", "挖宝", "shovel", true
    end
    local isl = World.NearIsland()
    if isl and (State.data.level >= 2 or State.data.quest >= 10) then
        if Palm.voyage.log().closed==isl.id then return "closed_island","封港","anchor",false end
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

    -- 顺风风帆 (+20%) 与六大洋流高速带 (x1.65+)
    local sails = State.FacilityCount("sail")
    local tailwind = false
    if sails > 0 and len > 0.1 and DayNight.windAngle then
        local head = math.atan(my, mx)
        local diff = math.abs(((head - DayNight.windAngle + math.pi) % (math.pi * 2)) - math.pi)
        if diff <= math.pi / 3 then
            maxSpd = maxSpd * 1.20
            tailwind = true
        end
    end
    World.tailwindActive = tailwind

    local curDx, curDy, curMul, curName = World.GetCurrentPush(r.x, r.y)
    World.inCurrentName = curName
    local currentBoost = false
    if len > 0.01 and curDx and not anchored then
        local dot = (mx * curDx + my * curDy) / len
        if dot > 0.25 then
            maxSpd = maxSpd * (curMul or 1.65)
            currentBoost = true
        end
    end

    local tvx, tvy = mx * maxSpd, my * maxSpd
    if currentBoost then
        tvx = tvx + curDx * 1.4
        tvy = tvy + curDy * 1.4
    end
    local rate = (len > 0.01) and (R.accel / R.maxSpeed * 2) or (R.drag / R.maxSpeed * 2)
    local k = math.min(1, rate * dt)
    r.vx = r.vx + (tvx - r.vx) * k
    r.vy = r.vy + (tvy - r.vy) * k
    r.x = r.x + r.vx * dt
    r.y = r.y + r.vy * dt
    -- 2400m 世界软半径围栏（1200m 处柔和回弹）
    local maxR = (Config.World and Config.World.worldRadius) or 1200
    local r2 = r.x * r.x + r.y * r.y
    if r2 > maxR * maxR then
        local d = math.sqrt(r2)
        r.x = r.x * (maxR / d)
        r.y = r.y * (maxR / d)
    end
    -- 风暴侧风推船（仅航行中生效，松手与下锚均不自动漂移）
    if eff.storm and len > 0.01 and not anchored then
        r.x = r.x + 0.85 * dt
        r.y = r.y - 0.35 * dt
    end
    for i = 1, #obstacles_ do
        local o = obstacles_[i]
        local minD = o.r + World.HullRadius()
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
    if len <= 0.01 and r.speed < 0.02 then
        r.vx, r.vy, r.speed = 0, 0, 0
    end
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
    if State.data.merchant and not State.data.merchant.active then
        State.data.merchant.anchorX = nil
        State.data.merchant.anchorY = nil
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

local function UpdateEncounters(dt)
    local enc = Config.World and Config.World.encounters or {}
    local t = World.time or 0
    local rx, ry = World.raft.x, World.raft.y
    local anchored = Build.HasAnchor()

    -- 蓝鲸环游 & 定期吐纳龙涎香
    local wr = enc.whaleRoute
    if wr and World.encounters.whale then
        local w = World.encounters.whale
        w.ang = t * (wr.spd or 0.055)
        w.x = wr.cx + math.cos(w.ang) * wr.rx
        w.y = wr.cy + math.sin(w.ang) * wr.ry
        if Dist2(rx, ry, w.x, w.y) <= 45 * 45 and not w.spotted then
            w.spotted = true
            State.Emit("whaleSpot", "sight")
        elseif Dist2(rx, ry, w.x, w.y) > 85 * 85 then
            w.spotted = false
        end
        w.lootCd = (w.lootCd or 16) - dt
        if w.lootCd <= 0 then
            w.lootCd = 24
            w.lootSpot = { x = w.x + (rand() - 0.5) * 8, y = w.y + (rand() - 0.5) * 8 }
        end
    end

    -- 幽灵船巡游
    local gsCfg = enc.ghostShip
    if gsCfg and World.encounters.ghost then
        local g = World.encounters.ghost
        g.ang = t * (gsCfg.spd or 0.075)
        g.x = gsCfg.cx + math.cos(g.ang) * gsCfg.rx
        g.y = gsCfg.cy + math.sin(g.ang) * gsCfg.ry
    end

    -- 浮冰缓缓飘移
    for _, ib in ipairs(World.encounters.icebergs or {}) do
        if (ib.cd or 0) > 0 then ib.cd = math.max(0, ib.cd - dt) end
        local a = t * (ib.spd or 0.1)
        ib.x = ib.ax + math.cos(a) * (ib.rx or 24)
        ib.y = ib.ay + math.sin(a * 0.8) * (ib.ry or 18)
    end

    -- 熔岩间歇泉冷却/喷发节律 (14s 周期: 9..14s 为可采冷却期)
    for _, gy in ipairs(World.encounters.geysers or {}) do
        if (gy.cd or 0) > 0 then gy.cd = math.max(0, gy.cd - dt) end
        local p = (t + (gy.phase or 0)) % 14
        gy.erupt = (p >= 4 and p < 8.5)
        gy.cool = (p >= 8.5)
    end

    -- 漩涡加速外圈与轻柔牵引
    for _, wp in ipairs(World.encounters.whirlpools or {}) do
        if (wp.lootCd or 0) > 0 then wp.lootCd = math.max(0, wp.lootCd - dt) end
        local d2 = Dist2(rx, ry, wp.x, wp.y)
        local rOuter = (wp.r or 14) * 1.75
        if not anchored and d2 < rOuter * rOuter and d2 > 1.0 then
            local d = math.sqrt(d2)
            local tx, ty = -(ry - wp.y) / d, (rx - wp.x) / d
            World.raft.x = World.raft.x + tx * 2.4 * dt
            World.raft.y = World.raft.y + ty * 2.4 * dt
            if d < (wp.r or 14) and (wp.lootCd or 0) <= 0 then
                wp.lootCd = 28
                State.AddItem("glow_kelp", 1)
                State.Emit("whirlpool")
                State.Emit("toast", "漩涡卷起荧光海藻！")
            end
        end
    end

    -- 黄金鱼潮（来自《潮塘模拟器》）：缩短咬钩时间并大幅提高稀有鱼/奇物概率
    local gt = World.encounters.goldTide
    if gt then
        if gt.active then
            gt.timer = (gt.timer or 0) - dt
            if gt.timer <= 0 then
                gt.active = false
                gt.cd = 65
            elseif not gt.spotted and World.IsInGoldTide() then
                gt.spotted = true
                State.Emit("toast", "进入黄金鱼潮！成功率+15%")
            end
        else
            gt.cd = (gt.cd or 18) - dt
            if gt.cd <= 0 and not Events.sea() and (State.playing) and World.mode == "ocean" then
                World.SpawnGoldTide()
            end
        end
    end

    -- 受伤巨兽剪网 / 遇险水手救援（来自《潮塘模拟器》）
    local rs = World.encounters.rescue
    if rs then
        if rs.active then
            rs.timer = (rs.timer or 0) - dt
            if rs.timer <= 0 then
                rs.active = false
                rs.cd = 85
            end
        end
        -- Natural rescues are now staged encounters. Keep explicit rescue
        -- spawns available to existing scripted quests.
        Events.tickSea(World,dt,rs.active or Fishing.IsActive() or Build.mode.active
            or Shark.IsThreat() or World.ActiveKraken() or (gt and gt.active and World.IsInGoldTide()))
    end
end

function World.Update(dt, mx, my, playing)
    World.time = World.time + dt
    local vNow = (State.data and State.data.raft and State.data.raft.vehicle) or 1
    local tgtCam = World.TargetCamMeters()
    if vNow ~= lastVehicleTier_ then
        lastVehicleTier_ = vNow
        World.camMeters = tgtCam
        local m = State.data and State.data.merchant
        if m and m.active then
            local md = World.HullRadius() + 2.6
            if Dist2(World.raft.x, World.raft.y, World.merchantPos.x, World.merchantPos.y) < md * md then
                World.AnchorMerchantNearRaft(true)
            end
        end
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
        if playing then
            if Island.IsPalm() then
                if Palm.voyage.advance(Island.activeId,dt/Config.DayNight.cycleSec) then
                    World.LeaveIsland()
                    State.Emit("palmNotice","风暴封港，已携物资撤回木筏","thunder")
                    State.Emit("palmSave")
                    return
                end
                Palm.walk(Island.player, dt, mx or 0, my or 0)
                DayNight.Update(dt, true)
            else
                UpdateIslandWalk(dt, mx or 0, my or 0)
            end
        end
        UpdateCamera(dt)
        return
    end
    if playing then
        UpdateRaft(dt, mx or 0, my or 0)
        UpdateEncounters(dt)
        World.TrackExploration()
        UpdateDebris(dt)
        UpdateHook(dt)
        UpdateMarker(dt)
    end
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

-- 与 WorldRender.VEHICLE_SPECS 船长（w * aspect）保持同步，用于竖向完整取景钳制
local SHIP_LEN = { [2] = 7.7, [3] = 9.0, [4] = 8.4, [5] = 9.9, [6] = 18.5, [7] = 23.0, [8] = 33.6 }

function World.SetView(x, y, w, h)
    local v = World.view
    v.x, v.y, v.w, v.h = x, y, w, h
    local isOcean = (World.mode == "ocean")
    local meters = isOcean and (World.camMeters or World.TargetCamMeters()) or Config.View.metersAcross
    local ppm = math.max(1, math.floor(math.max(1, math.min(w, h)) / meters + 0.5))
    local focusY = Config.View.focusY
    if isOcean and w > 0 and h > 0 then
        local vTier = (State.data and State.data.raft and State.data.raft.vehicle) or 1
        local shipLen = SHIP_LEN[vTier]
        if shipLen then
            local topFrac, botFrac
            if w > h then
                topFrac, botFrac = 0.14, 0.94
            elseif (h / w) >= 1.95 then
                topFrac, botFrac = 0.28, 0.90
            else
                topFrac, botFrac = 0.35, 0.93
            end
            local safeFrac = botFrac - topFrac
            local maxPpm = math.max(1, math.floor((h * safeFrac) / shipLen))
            local clamped = ppm > maxPpm
            if clamped then ppm = maxPpm end
            if vTier >= 6 or clamped then
                focusY = (topFrac + botFrac) * 0.5
            end
        end
    end
    v.ppm = ppm
    v.focusY = focusY
end

function World.ToScreen(wx, wy, h)
    local v = World.view
    local ppm = v.ppm
    local fy = v.focusY or Config.View.focusY
    local floor = math.floor
    local sx = v.x + floor(v.w * 0.5) + floor(wx * ppm + 0.5) - floor(World.cam.x * ppm + 0.5)
    local sy = v.y + floor(v.h * fy) - floor(wy * ppm + 0.5) + floor(World.cam.y * ppm + 0.5)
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
    local fy = v.focusY or Config.View.focusY
    local wx = World.cam.x + (sx - v.x - v.w * 0.5) / ppm
    local wy = World.cam.y - (sy - v.y - v.h * fy) / ppm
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
    local fy = v.focusY or Config.View.focusY
    margin = margin or 0
    local left = World.cam.x - (v.w * 0.5) / v.ppm - margin
    local right = World.cam.x + (v.w * 0.5) / v.ppm + margin
    local top = World.cam.y + (v.h * fy) / v.ppm + margin
    local bottom = World.cam.y - (v.h * (1 - fy)) / v.ppm - margin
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
