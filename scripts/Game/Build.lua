-- ============================================================================
-- Game/Build.lua · M2 木筏网格建造系统（放置、旋转、拆除返材、属性加成）
-- 网格坐标 (gx, gy)：开局为 -1..1 × -1..1（1 格 = Config.Raft.gridSize = 1.1m）
-- ============================================================================

local Config = require("Game/Config")
local State = require("Game/State")

local Build = {}

Build.mode = {
    active = false,
    buildId = nil,
    gx = 0,
    gy = 0,
    rot = 0,
}

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

function Build.Key(gx, gy)
    return gx .. "," .. gy
end

function Build.FindDef(id)
    for _, b in ipairs(Config.Builds) do
        if b.id == id then return b end
    end
    return nil
end

function Build.GridToLocal(gx, gy)
    local s = Config.Raft.gridSize
    return gx * s, gy * s
end

function Build.HasTile(gx, gy)
    return State.data.raft.tiles[Build.Key(gx, gy)] ~= nil
end

function Build.GetFacility(gx, gy)
    return State.data.raft.facilities[Build.Key(gx, gy)]
end

function Build.IsCoreTile(gx, gy)
    return math.abs(gx) <= 1 and math.abs(gy) <= 1
end

function Build.IsAdjacentToRaft(gx, gy)
    for _, d in ipairs(DIRS) do
        if Build.HasTile(gx + d[1], gy + d[2]) then return true end
    end
    return false
end

function Build.IsEdgeTile(gx, gy)
    if not Build.HasTile(gx, gy) then return false end
    for _, d in ipairs(DIRS) do
        if not Build.HasTile(gx + d[1], gy + d[2]) then return true end
    end
    return false
end

function Build.MaxRadius()
    local v = Config.Vehicles[State.data.raft.vehicle or 1]
    return (v and v.maxR) or 2
end

function Build.CanPlace(buildId, gx, gy)
    local def = Build.FindDef(buildId)
    if not def then return false, "invalid" end
    local d = State.data
    if d.level < def.level then return false, "level" end
    if not d.blueprints[def.id] then return false, "blueprint" end
    if not State.HasCost(def.cost) then return false, "cost" end

    local r = Build.MaxRadius()
    if math.abs(gx) > r or math.abs(gy) > r then return false, "bounds" end

    if buildId == "foundation" then
        if Build.HasTile(gx, gy) then return false, "occupied" end
        if not Build.IsAdjacentToRaft(gx, gy) then return false, "detached" end
        return true
    end

    if not Build.HasTile(gx, gy) then return false, "no_tile" end
    if Build.GetFacility(gx, gy) ~= nil then return false, "occupied" end
    if def.edgeOnly and not Build.IsEdgeTile(gx, gy) then return false, "need_edge" end
    return true
end

function Build.Place(buildId, gx, gy, rot)
    local ok, reason = Build.CanPlace(buildId, gx, gy)
    if not ok then return false, reason end
    local def = Build.FindDef(buildId)
    if not State.SpendCost(def.cost) then return false, "cost" end

    local key = Build.Key(gx, gy)
    if buildId == "foundation" then
        State.data.raft.tiles[key] = {
            gx = gx, gy = gy,
            hp = Config.Raft.tileMaxHp,
            maxHp = Config.Raft.tileMaxHp,
        }
    else
        State.data.raft.facilities[key] = {
            id = buildId,
            gx = gx,
            gy = gy,
            rot = rot or 0,
            level = 1,
            state = "idle",
            timer = 0,
            duration = 0,
            input = nil,
            output = nil,
            crop = nil,
            plantedAt = 0,
            watered = false,
            harvestsLeft = 0,
        }
    end
    State.AddXP(def.xp or 15)
    State.RecordStat("build", buildId, 1)
    State.Emit("raft")
    State.Emit("build", buildId, gx, gy)
    return true
end

function Build.Demolish(gx, gy)
    local key = Build.Key(gx, gy)
    local fac = State.data.raft.facilities[key]
    if fac then
        local def = Build.FindDef(fac.id)
        if def and def.cost then
            for _, c in ipairs(def.cost) do
                State.AddItem(c[1], math.max(1, math.floor(c[2] * 0.5)))
            end
        end
        State.data.raft.facilities[key] = nil
        State.Emit("raft")
        return true, "facility"
    end
    if Build.HasTile(gx, gy) and not Build.IsCoreTile(gx, gy) then
        State.data.raft.tiles[key] = nil
        State.AddItem("wood", 2)
        State.Emit("raft")
        return true, "foundation"
    end
    return false, "protected"
end

function Build.EnterMode(buildId)
    local def = Build.FindDef(buildId)
    if not def then return false end
    Build.mode.active = true
    Build.mode.buildId = buildId
    Build.mode.rot = 0
    -- 自动寻找第一个合法位置作为默认预览点
    local r = Build.MaxRadius()
    for gy = -r, r do
        for gx = -r, r do
            local ok = Build.CanPlace(buildId, gx, gy)
            if ok then
                Build.mode.gx, Build.mode.gy = gx, gy
                return true
            end
        end
    end
    Build.mode.gx, Build.mode.gy = 0, 2
    return true
end

function Build.MoveCursor(dx, dy)
    if not Build.mode.active then return end
    local r = Build.MaxRadius()
    Build.mode.gx = math.max(-r, math.min(r, Build.mode.gx + dx))
    Build.mode.gy = math.max(-r, math.min(r, Build.mode.gy + dy))
end

function Build.Rotate()
    Build.mode.rot = (Build.mode.rot + 1) % 4
end

function Build.Confirm()
    if not Build.mode.active then return false, "inactive" end
    local ok, reason = Build.Place(Build.mode.buildId, Build.mode.gx, Build.mode.gy, Build.mode.rot)
    if ok then Build.ExitMode() end
    return ok, reason
end

function Build.ExitMode()
    Build.mode.active = false
    Build.mode.buildId = nil
end

-- ---------------------------------------------------------------------------
-- 设施加成查询
-- ---------------------------------------------------------------------------
function Build.GetSpeedBonus()
    local v = Config.Vehicles[State.data.raft.vehicle or 1]
    local base = (v and v.speed) or Config.Raft.maxSpeed
    local sails = State.FacilityCount("sail")
    if sails > 0 then
        local bonus = (v and v.sailBonus) or 0.4
        base = base * (1 + math.min(bonus * 1.4, bonus * sails))
    end
    if State.data.raft.vehicle == 4 and (State.data.raft.fuel or 0) > 0 then
        base = base + 1.6
    end
    return base
end

function Build.HasAnchor()
    return State.FacilityCount("anchor") > 0 and State.data.raft.anchored == true
end

function Build.GetComfort()
    local total = 0
    for _, f in pairs(State.data.raft.facilities) do
        local def = Build.FindDef(f.id)
        if def and def.comfort then total = total + def.comfort end
    end
    return total
end

--- 鲨鱼 AI 专用：找一个最外圈且无设施/无防鲨栅栏的扩展地基（优先非核心格）
function Build.FindOuterEmptyTile()
    local fallback = nil
    for key, tile in pairs(State.data.raft.tiles) do
        if Build.IsEdgeTile(tile.gx, tile.gy) then
            local fac = State.data.raft.facilities[key]
            if not fac then
                if not Build.IsCoreTile(tile.gx, tile.gy) then
                    return tile
                end
                fallback = fallback or tile
            end
        end
    end
    return fallback
end

function Build.DamageTile(gx, gy, dmg)
    local key = Build.Key(gx, gy)
    local tile = State.data.raft.tiles[key]
    if not tile then return false end
    -- 周围若有防鲨栅栏则免疫
    for _, d in ipairs(DIRS) do
        local f = State.data.raft.facilities[Build.Key(gx + d[1], gy + d[2])]
        if f and f.id == "shark_fence" then return false, "fenced" end
    end
    tile.hp = math.max(0, (tile.hp or 100) - dmg)
    if tile.hp <= 0 and not Build.IsCoreTile(gx, gy) then
        State.data.raft.tiles[key] = nil
        State.AddItem("wood", 1)
        State.Emit("raft")
        return true, "destroyed"
    elseif tile.hp <= 0 then
        tile.hp = 10
    end
    return true, "damaged"
end

return Build
