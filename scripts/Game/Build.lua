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

function Build.Key(gx, gy, deck)
    local d = deck or 1
    if d <= 1 then return gx .. "," .. gy end
    return "d" .. d .. ":" .. gx .. "," .. gy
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
    return State.data.raft.tiles[Build.Key(gx, gy, 1)] ~= nil
end

function Build.DeckBounds(deck, vTier)
    local d = deck or State.ActiveDeck()
    local v = vTier or (State.data.raft.vehicle or 1)
    if d <= 1 then
        local r = Build.MaxRadius()
        return r, r
    elseif d == 2 then
        if v >= 7 then return 3, 4 end
        if v >= 6 then return 2, 3 end
        return 2, 2
    elseif d == 3 then
        if v >= 8 then return 3, 3 end
        return 2, 3
    else
        return 2, 3
    end
end

function Build.HasDeckTile(gx, gy, deck)
    local d = deck or State.ActiveDeck()
    if d <= 1 then return Build.HasTile(gx, gy) end
    if d > State.MaxDecks() then return false end
    local rx, ry = Build.DeckBounds(d)
    return math.abs(gx) <= rx and math.abs(gy) <= ry
end

function Build.GetFacility(gx, gy, deck)
    return State.data.raft.facilities[Build.Key(gx, gy, deck or State.ActiveDeck())]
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

function Build.CanPlace(buildId, gx, gy, deck)
    local def = Build.FindDef(buildId)
    if not def then return false, "invalid" end
    local d = State.data
    if d.level < def.level then return false, "level" end
    if not d.blueprints[def.id] then return false, "blueprint" end
    if not State.HasCost(def.cost) then return false, "cost" end

    local dk = deck or State.ActiveDeck()
    if dk > State.MaxDecks() then return false, "bounds" end

    if buildId == "foundation" then
        if dk > 1 then return false, "deck1_only" end
        local r = Build.MaxRadius()
        if math.abs(gx) > r or math.abs(gy) > r then return false, "bounds" end
        if Build.HasTile(gx, gy) then return false, "occupied" end
        if not Build.IsAdjacentToRaft(gx, gy) then return false, "detached" end
        return true
    end

    if def.edgeOnly then
        if dk > 1 then return false, "deck1_only" end
        local r = Build.MaxRadius()
        if math.abs(gx) > r or math.abs(gy) > r then return false, "bounds" end
        if not Build.HasTile(gx, gy) then return false, "no_tile" end
        if Build.GetFacility(gx, gy, 1) ~= nil then return false, "occupied" end
        if not Build.IsEdgeTile(gx, gy) then return false, "need_edge" end
        return true
    end

    local rx, ry = Build.DeckBounds(dk)
    if math.abs(gx) > rx or math.abs(gy) > ry then return false, "bounds" end
    if not Build.HasDeckTile(gx, gy, dk) then return false, "no_tile" end
    if Build.GetFacility(gx, gy, dk) ~= nil then return false, "occupied" end
    return true
end

function Build.Place(buildId, gx, gy, rot, deck)
    local dk = deck or State.ActiveDeck()
    local ok, reason = Build.CanPlace(buildId, gx, gy, dk)
    if not ok then return false, reason end
    local def = Build.FindDef(buildId)
    if not State.SpendCost(def.cost) then return false, "cost" end

    local key = Build.Key(gx, gy, (buildId == "foundation") and 1 or dk)
    if buildId == "foundation" then
        State.data.raft.tiles[key] = {
            gx = gx, gy = gy,
            hp = Config.Raft.tileMaxHp,
            maxHp = Config.Raft.tileMaxHp,
        }
    else
        State.data.raft.facilities[key] = {
            id = buildId,
            deck = dk,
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
    State.Emit("build", buildId, gx, gy, dk)
    return true
end

local function IsFoundationConnectedAfterRemoval(gx, gy)
    local removeKey = Build.Key(gx, gy, 1)
    local tiles = State.data.raft.tiles
    local total = 0
    for k in pairs(tiles) do
        if k ~= removeKey then total = total + 1 end
    end
    if total == 0 then return false end
    local startKey = Build.Key(0, 0, 1)
    if removeKey == startKey or not tiles[startKey] then return false end
    local q = { { 0, 0 } }
    local seen = { [startKey] = true }
    local head, reached = 1, 0
    while head <= #q do
        local cur = q[head]; head = head + 1
        reached = reached + 1
        for _, d in ipairs(DIRS) do
            local nx, ny = cur[1] + d[1], cur[2] + d[2]
            local nk = Build.Key(nx, ny, 1)
            if nk ~= removeKey and tiles[nk] and not seen[nk] then
                seen[nk] = true
                q[#q + 1] = { nx, ny }
            end
        end
    end
    return reached == total
end

function Build.Demolish(gx, gy, deck)
    local dk = deck or State.ActiveDeck()
    local key = Build.Key(gx, gy, dk)
    local fac = State.data.raft.facilities[key]
    if fac then
        if fac.job then return false,"busy" end
        if fac.exhibits and #fac.exhibits>0 then return false,"exhibits" end
        if fac.output or fac.pendingCatch or fac.state=="working" or fac.state=="ready" then return false,"busy" end
        local def = Build.FindDef(fac.id)
        local refund={}
        for _,c in ipairs(def and def.cost or {}) do
            refund[#refund+1]={c[1],math.max(1,math.floor(c[2]*.5))}
        end
        if not State.CanStoreBatch(refund) then return false,"full" end
        for _,c in ipairs(refund) do State.AddItem(c[1],c[2]) end
        State.data.raft.facilities[key] = nil
        State.Emit("raft")
        return true, "facility"
    end
    if dk <= 1 and Build.HasTile(gx, gy) and not Build.IsCoreTile(gx, gy) then
        if State.data.raft.facilities[Build.Key(gx, gy, 1)] then
            return false, "has_facility"
        end
        if not IsFoundationConnectedAfterRemoval(gx, gy) then
            return false, "disconnected"
        end
        if not State.CanAdd("wood",2) then return false,"full" end
        State.data.raft.tiles[Build.Key(gx, gy, 1)] = nil
        State.AddItem("wood", 2)
        State.Emit("raft")
        return true, "foundation"
    end
    return false, "protected"
end

function Build.EnterMode(buildId)
    local def = Build.FindDef(buildId)
    if not def then return false end
    if (buildId == "foundation" or def.edgeOnly) and State.ActiveDeck() > 1 then
        State.SetActiveDeck(1)
    end
    Build.mode.active = true
    Build.mode.buildId = buildId
    Build.mode.rot = 0
    local dk = State.ActiveDeck()
    local rx, ry = Build.DeckBounds(dk)
    for gy = -ry, ry do
        for gx = -rx, rx do
            local ok = Build.CanPlace(buildId, gx, gy, dk)
            if ok then
                Build.mode.gx, Build.mode.gy = gx, gy
                return true
            end
        end
    end
    Build.mode.gx, Build.mode.gy = 0, math.min(ry, 2)
    return true
end

function Build.MoveCursor(dx, dy)
    if not Build.mode.active then return end
    local rx, ry = Build.DeckBounds(State.ActiveDeck())
    Build.mode.gx = math.max(-rx, math.min(rx, Build.mode.gx + dx))
    Build.mode.gy = math.max(-ry, math.min(ry, Build.mode.gy + dy))
end

function Build.Rotate()
    Build.mode.rot = (Build.mode.rot + 1) % 4
end

function Build.Confirm()
    if not Build.mode.active then return false, "inactive", false end
    local bid = Build.mode.buildId
    local ok, reason = Build.Place(bid, Build.mode.gx, Build.mode.gy, Build.mode.rot)
    if not ok then
        return false, reason, false
    end
    local def = Build.FindDef(bid)
    local dk = State.ActiveDeck()
    if def and State.HasCost(def.cost) then
        local rx, ry = Build.DeckBounds(dk)
        for gy = -ry, ry do
            for gx = -rx, rx do
                if Build.CanPlace(bid, gx, gy, dk) then
                    Build.mode.gx, Build.mode.gy = gx, gy
                    return true, reason, true
                end
            end
        end
    end
    Build.ExitMode()
    return true, reason, false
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
    if (State.data.raft.vehicle or 1) >= 4 and (State.data.raft.fuel or 0) > 0 then
        base = base + 1.6
    end
    local eq = State.GetEquipBonuses and State.GetEquipBonuses()
    if eq and (eq.speedBonus or 0) > 0 then
        base = base * (1 + eq.speedBonus)
    end
    return base
end

function Build.HasAnchor()
    return State.FacilityCount("anchor") > 0 and State.data.raft.anchored == true
end

function Build.GetComfort()
    return State.GetComfort()
end

--- 鲨鱼 AI 专用：优先找外圈空地基；若无则挑外圈未受损功能块（跳过有防鲨栅栏相邻的格）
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

function Build.FindOuterTargetTile()
    local empty = Build.FindOuterEmptyTile()
    if empty then return empty end
    local fallback = nil
    for key, tile in pairs(State.data.raft.tiles) do
        if Build.IsEdgeTile(tile.gx, tile.gy) then
            local fenced = false
            for _, d in ipairs(DIRS) do
                local nf = State.data.raft.facilities[Build.Key(tile.gx + d[1], tile.gy + d[2], 1)]
                if nf and nf.id == "shark_fence" then fenced = true; break end
            end
            if not fenced then
                local fac = State.data.raft.facilities[key]
                if (not fac) or (not fac.damaged) then
                    if not Build.IsCoreTile(tile.gx, tile.gy) then return tile end
                    fallback = fallback or tile
                end
            end
        end
    end
    return fallback
end

function Build.DamageTile(gx, gy, dmg, fromStorm)
    local key = Build.Key(gx, gy, 1)
    local tile = State.data.raft.tiles[key]
    if not tile then return false end
    -- 周围若有防鲨栅栏则免疫鲨鱼撕咬（不挡风暴海浪拍击）
    if not fromStorm then
        for _, d in ipairs(DIRS) do
            local f = State.data.raft.facilities[Build.Key(gx + d[1], gy + d[2], 1)]
            if f and f.id == "shark_fence" then return false, "fenced" end
        end
    end
    local v = State.data.raft.vehicle or 1
    local armor = (v >= 6 and 0.35) or (v >= 4 and 0.55) or 1.0
    local realDmg = math.max(1, math.floor((dmg or 10) * armor + 0.5))

    if fromStorm then
        tile.hp = math.max(20, (tile.hp or Config.Raft.tileMaxHp) - realDmg)
        return true, "storm_worn"
    end

    local fac = State.data.raft.facilities[key]
    if fac then
        tile.hp = math.max(20, (tile.hp or Config.Raft.tileMaxHp) - realDmg)
        if tile.hp <= 20 and not fac.damaged then
            fac.damaged = true
            State.Emit("facilityDamaged", fac)
            return true, "fac_damaged"
        end
        return true, "damaged"
    end

    tile.hp = math.max(0, (tile.hp or Config.Raft.tileMaxHp) - realDmg)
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

function Build.RepairFacility(fac)
    if not fac then return false, "invalid" end
    if State.Count("wood") < 1 then return false, "lack" end
    State.AddItem("wood", -1)
    fac.damaged = false
    local tile = State.data.raft.tiles[Build.Key(fac.gx, fac.gy, 1)]
    if tile then tile.hp = tile.maxHp or Config.Raft.tileMaxHp end
    State.Emit("raft")
    return true
end

function Build.StormWaveHit()
    local outer = {}
    for _, tile in pairs(State.data.raft.tiles) do
        if Build.IsEdgeTile(tile.gx, tile.gy) then
            outer[#outer + 1] = tile
        end
    end
    if #outer == 0 then return false end
    local pick = outer[math.random(#outer)]
    return Build.DamageTile(pick.gx, pick.gy, 12, true)
end

function Build.HealTiles(dt)
    local rate = 4 * (dt or 0)
    if rate <= 0 then return end
    for _, tile in pairs(State.data.raft.tiles) do
        local mx = tile.maxHp or Config.Raft.tileMaxHp
        if (tile.hp or mx) < mx then
            tile.hp = math.min(mx, (tile.hp or mx) + rate)
        end
    end
end

return Build
