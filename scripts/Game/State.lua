-- ============================================================================
-- Game/State.lua · 玩家数据、背包容量、状态效果、任务系统、事件总线（纯 Lua）
-- ============================================================================

local Config = require("Game/Config")
local Prefs = require("Game/Prefs")

local State = {}

local SAVE_VERSION = 2
State.SAVE_VERSION = SAVE_VERSION

local listeners_ = {}

function State.On(evt, fn)
    local l = listeners_[evt]
    if not l then
        l = {}
        listeners_[evt] = l
    end
    l[#l + 1] = fn
end

function State.Emit(evt, ...)
    local l = listeners_[evt]
    if not l then return end
    for i = 1, #l do l[i](...) end
end

local function DefaultTiles()
    local tiles = {}
    for gx = -1, 1 do
        for gy = -1, 1 do
            tiles[gx .. "," .. gy] = { gx = gx, gy = gy, hp = Config.Raft.tileMaxHp, maxHp = Config.Raft.tileMaxHp }
        end
    end
    return tiles
end

local BAG_EXEMPT = {
    claw_part=true,tusk_part=true,venom_part=true,jelly_part=true,magma_part=true,frost_part=true,thunder_part=true,star_part=true,
    reef_gem = true, anchor_medal = true,
    coin = true,
    deep_pearl = true,
    steam_core = true,
    coral_alloy = true,
    royal_compass = true,
    chart_piece = true,
    message_note = true,
    obsidian = true,
    ice_crystal = true,
    ambergris = true,
    abyssal_relic = true,
    sunstone = true,
    lighthouse_lens = true,
    relic_glass_float = true,
    relic_sextant = true,
    relic_spyglass = true,
    relic_anchor_seal = true,
    relic_nautilus_cup = true,
    relic_night_pearl = true,
    relic_coral_crown = true,
    relic_dragon_astrolabe = true,
    relic_sapphire_chalice = true,
    relic_gold_galleon = true,
}

local function FreshData()
    return {
        saveVersion = SAVE_VERSION,
        savedAt = 0,
        saveSeq = 0,
        hp = Config.Survival.max,
        water = Config.Survival.max,
        food = Config.Survival.max,
        temp = 24.0,
        wet = 0,
        sickTimer = 0,
        level = 1,
        xp = 0,
        quest = 1,
        questFinished = false,
        salvaged = 0,
        used = 0,
        dead = false,
        inv = {
            wood = 2,
            cup_empty = 1,
            hook = 1,
        },
        equip = {
            head = nil,
            body = nil,
            charm = nil,
        },
        overflow = {},
        questStats = {
            built = {},
            crafted = {},
            fish = 0,
            planted = 0,
            gathered = 0,
            harvested = 0,
            repelShark = 0,
            orders = 0,
            cooked = 0,
            sickCured = 0,
            lighthouses = 0,
            biomes = {},
            islandsVisited = {},
            puzzlesDone = 0,
        },
        raft = {
            tiles = DefaultTiles(),
            facilities = {},
            vehicle = 1,
            activeDeck = 1,
            anchored = false,
            fuel = 0,
            rescueCount = 0,
        },
        world = {
            raftX = 0,
            raftY = 0,
            homeBeacon = true,
            customPins = {},
            revealedAreas = {},
            treasures = {},
            trail = {},
            lighthouses = {},
            puzzles = {},
            windAngle = 0.6,
            radioTarget = nil,
            bazaarBuffUntil = 0,
            coralBuffUntil = 0,
            krakenRepels = 0,
        },
        blueprints = {
            armory=true, smithy=true, arms_hall=true, ammo_bench=true,
            aquarium = true, museum = true, brewery=true, botany=true, cellar=true,
            foundation = true, chest = true, purifier = true, grill = true,
            planter = true, sail = true, workbench = true, net = true, anchor = true,
            bed = true, rain_catcher = true, lantern = true, shark_fence = true,
            smelter = true, loom = true, stew_pot = true, coop = false,
            beehive = false, greenhouse = false, sprinkler = false, hammock = true, parasol = true,
        },
        codex = { fish = {}, crops = {}, relics = {} },
        dayNight = { day = 1, time = 0.2, weather = "sunny" },
        cat = { name = Config.Cat.defaultName, mood = 10, affinity = 1, lastPetAt = 0, rescueCdUntil = 0, alert = false },
        island = { nodes = {}, resetAt = 0, byId = {}, discovered = { near_1 = true } },
        wrecks = { cooldowns = {} },
        merchant = { active = false, timer = 0, stock = {}, lastSpawnDay = 0 },
        orders = { slots = {}, nextRefreshAt = 0 },
        buffs = { doubleSalvageUntil = 0, satiatedUntil = 0, xpBoostUntil = 0, rescueShieldUntil = 0 },
        adLimits = { day = 1, utcDay = os.date("!%Y-%m-%d"), revive = 0, doubleSalvage = 0, ripenCrop = 0, refreshShop = 0 },
        milestones = { raft = 0, fish = 0, voyage = 0, trade = 0 },
        tutorial = { step = 1, active = true, seenFirst = {} },
        guideDismissed = false,
        statusGuideDismissed = false,
        redeemedCodes = {},
        visitedChunks = {},
    }
end

State.data = FreshData()
State.playing = false
State.godMode = false
State.islandDist = 999

function State.Reset()
    State.data = FreshData()
    State.playing = false
    State.godMode = false
    State.islandDist = 999
    State.Emit("reset")
    State.Emit("stats")
    State.Emit("quest")
    State.Emit("inv")
    State.Emit("raft")
end

-- ---------------------------------------------------------------------------
-- 背包容量、计数与工具等级
-- ---------------------------------------------------------------------------
function State.Count(id)
    return State.data.inv[id] or 0
end

function State.TileCount()
    local n = 0
    for _ in pairs(State.data.raft.tiles) do n = n + 1 end
    return n
end

function State.VehicleDef(vTier)
    local t = vTier or (State.data and State.data.raft and State.data.raft.vehicle) or 1
    local maxV = #Config.Vehicles
    if t < 1 then t = 1 elseif t > maxV then t = maxV end
    return Config.Vehicles[t]
end

function State.MaxDecks()
    return (State.VehicleDef().decks) or 1
end

function State.ActiveDeck()
    local md = State.MaxDecks()
    local cur = (State.data and State.data.raft and State.data.raft.activeDeck) or md
    if cur < 1 then cur = 1 elseif cur > md then cur = md end
    return cur
end

function State.SetActiveDeck(d)
    local md = State.MaxDecks()
    local nd = math.max(1, math.min(md, math.floor(d or 1)))
    if State.data.raft.activeDeck ~= nd then
        State.data.raft.activeDeck = nd
        State.Emit("raft")
    end
    return nd
end

function State.EnsureVesselHullTiles(vTier)
    vTier = vTier or (State.data.raft.vehicle or 1)
    if vTier < 6 then return end
    local rx = 2
    local ry = (vTier >= 7) and 3 or 2
    for gy = -ry, ry do
        for gx = -rx, rx do
            local key = gx .. "," .. gy
            if not State.data.raft.tiles[key] then
                State.data.raft.tiles[key] = {
                    gx = gx, gy = gy,
                    hp = Config.Raft.tileMaxHp,
                    maxHp = Config.Raft.tileMaxHp,
                }
            end
        end
    end
end

function State.FacilityCount(kind)
    local n = 0
    for _, f in pairs(State.data.raft.facilities) do
        if f.id == kind then n = n + 1 end
    end
    return n
end

function State.Capacity()
    return Config.Survival.baseSlots + State.FacilityCount("chest") * Config.Survival.chestSlots
end

function State.UsedSlots()
    local d = State.data.inv
    local used = 0
    for id, count in pairs(d) do
        if count and count > 0 and id ~= "coin" and not (Config.Items[id] and Config.Items[id].weaponPart) then
            local def = Config.Items[id]
            local st = (def and def.stack) or 99
            used = used + math.ceil(count / st)
        end
    end
    return used
end

function State.HookLevel()
    if State.Count("hook_3") > 0 then return 3 end
    if State.Count("hook_2") > 0 then return 2 end
    return 1
end

function State.RodLevel()
    if State.Count("rod_4") > 0 then return 4 end
    if State.Count("rod_3") > 0 then return 3 end
    if State.Count("rod_2") > 0 then return 2 end
    if State.Count("rod") > 0 then return 1 end
    return 0
end

function State.CanAdd(id, n)
    if (n or 1) <= 0 then return true end
    if BAG_EXEMPT[id] or State.Count(id) > 0 then return true end
    if State.UsedSlots() < State.Capacity() then return true end
    local ov = State.data.overflow or {}
    for _, slot in ipairs(ov) do
        if slot.id == id then return true end
    end
    return #ov < (Config.Survival.overflowCap or 12)
end

-- Reserve room for a whole find before consuming the world object. Mirrors
-- AddItem's existing stack and overflow rules, including exempt items.
function State.CanStoreBatch(items)
    local used, extra = State.UsedSlots(), #(State.data.overflow or {})
    local stored, staged = {}, {}
    for _, slot in ipairs(State.data.overflow or {}) do staged[slot.id] = true end
    for _, it in ipairs(items) do
        local id, n = it[1], it[2]
        local cur = stored[id] or State.Count(id)
        if cur > 0 or BAG_EXEMPT[id] or used < State.Capacity() then
            local stack = Config.Items[id].stack or 99
            if id ~= "coin" and not Config.Items[id].weaponPart then used = used + math.ceil((cur+n)/stack) - math.ceil(cur/stack) end
            stored[id] = cur+n
        elseif not staged[id] then
            extra = extra+1
            staged[id] = true
            if extra > (Config.Survival.overflowCap or 12) then return false end
        end
    end
    return true
end

function State.PushOverflow(id, n)
    if not id or (n or 0) <= 0 then return 0 end
    State.data.overflow = State.data.overflow or {}
    local ov = State.data.overflow
    for _, slot in ipairs(ov) do
        if slot.id == id then
            slot.n = (slot.n or 0) + n
            State.Emit("overflow", id, n)
            return n
        end
    end
    local cap = Config.Survival.overflowCap or 12
    if #ov >= cap then
        State.Emit("bagFull", id)
        return 0
    end
    ov[#ov + 1] = { id = id, n = n }
    State.Emit("overflow", id, n)
    return n
end

function State.ClaimOverflow(idx)
    local ov = State.data.overflow or {}
    local slot = ov[idx]
    if not slot or (slot.n or 0) <= 0 then return false, "empty" end
    local id, n = slot.id, slot.n
    if (not BAG_EXEMPT[id]) and State.Count(id) == 0 and State.UsedSlots() >= State.Capacity() then
        return false, "full"
    end
    table.remove(ov, idx)
    State.AddItem(id, n, true)
    State.Emit("overflow")
    return true, id, n
end

function State.DiscardItem(id, qty)
    if not id or id == "coin" then return false, "locked" end
    local cur = State.Count(id)
    if cur <= 0 then return false, "empty" end
    if id == "hook" and cur <= 1 then return false, "keep_hook" end
    local drop = math.min(cur - ((id == "hook") and 1 or 0), math.max(1, qty or cur))
    if drop <= 0 then return false, "keep_hook" end
    State.AddItem(id, -drop)
    return true, drop
end

function State.GetEquipBonuses()
    local eq = State.data.equip or {}
    local sum = { hotMit = 0, coldMit = 0, wetMit = 0, sickMit = 0, oxBonus = 0, heatShield = 0, speedBonus = 0, iceBonus = 0, abyssSight = false, nightSafe = false }
    for _, slot in ipairs({ "head", "body", "charm" }) do
        local id = eq[slot]
        local def = id and Config.Items[id]
        local st = def and def.stats
        if st then
            for k, v in pairs(st) do
                if type(v) == "number" then
                    sum[k] = (sum[k] or 0) + v
                elseif v then
                    sum[k] = v
                end
            end
        end
    end
    sum.hotMit = math.min(0.90, sum.hotMit)
    sum.coldMit = math.min(0.90, sum.coldMit)
    sum.wetMit = math.min(0.90, sum.wetMit)
    sum.sickMit = math.min(0.75, sum.sickMit)
    return sum
end

function State.BiomeAt(wx, wy)
    wx, wy = wx or 0, wy or 0
    local d = math.sqrt(wx * wx + wy * wy)
    if d <= 340 then return "calm" end
    if wy > 640 and wx > -320 and wx < 540 then return "storm_grave" end
    if wx <= 80 and wy <= 140 then return "kelp" end
    if wx > 260 and wy <= -220 and d > 480 then return "volcano" end
    if wx <= -200 and wy > 140 then return "glacier" end
    return "deep"
end

function State.GetSeason()
    local dn = State.data and State.data.dayNight or {}
    local seasons = Config.Seasons or {}
    if #seasons == 0 then
        return { id = 1, name = "晴季", full = "风和晴季", tempMod = 0, rainBoost = 0, fishMult = 1.0 }
    end
    local idx = dn.seasonOverride or ((math.floor(((dn.day or 1) - 1) / 5) % #seasons) + 1)
    idx = math.max(1, math.min(#seasons, idx))
    return seasons[idx]
end

function State.EquipItem(id)
    local def = Config.Items[id]
    if not def or not def.slot then return false, "invalid" end
    if State.Count(id) <= 0 then return false, "empty" end
    local d = State.data
    d.equip = d.equip or {}
    local slot = def.slot
    local old = d.equip[slot]
    d.inv[id] = d.inv[id] - 1
    if old and old ~= "" then
        State.AddItem(old, 1, true)
    end
    d.equip[slot] = id
    State.Emit("inv", id, -1, d.inv[id])
    State.Emit("equip", slot, id, old)
    State.Emit("stats")
    return true, slot
end

function State.UnequipSlot(slot)
    local d = State.data
    if not d.equip or not d.equip[slot] then return false, "empty" end
    local old = d.equip[slot]
    d.equip[slot] = nil
    State.AddItem(old, 1, true)
    State.Emit("equip", slot, nil, old)
    State.Emit("stats")
    return true, old
end

function State.AddItem(id, n, forceBypass)
    n = n or 1
    local d = State.data.inv
    local prev = d[id] or 0
    if n > 0 and prev == 0 and (not BAG_EXEMPT[id]) and (not forceBypass) then
        if State.UsedSlots() >= State.Capacity() then
            local pushed = State.PushOverflow(id, n)
            if pushed > 0 then
                State.Emit("inv", id, 0, d[id] or 0)
                State.CheckQuest()
                return pushed, true
            end
            return 0, false
        end
    end
    local nextVal = math.max(0, prev + n)
    d[id] = nextVal
    State.Emit("inv", id, n, d[id])
    State.CheckQuest()
    return d[id], true
end

function State.HasCost(cost)
    if not cost then return true end
    for _, c in ipairs(cost) do
        if State.Count(c[1]) < c[2] then return false end
    end
    return true
end

function State.SpendCost(cost)
    if not State.HasCost(cost) then return false end
    for _, c in ipairs(cost) do
        State.AddItem(c[1], -c[2])
    end
    return true
end

-- ---------------------------------------------------------------------------
-- 使用食物 / 饮品 / 装备 / 功能道具
-- ---------------------------------------------------------------------------
function State.UseItem(id)
    local def = Config.Items[id]
    if not def or State.Count(id) <= 0 then return false, "empty" end
    if def.slot then
        return State.EquipItem(id)
    end
    if not def.use then return false, "empty" end
    local d = State.data
    local mx = Config.Survival.max
    local u = def.use

    if u.action == "telescope" then
        State.Emit("useTelescope")
        return true, "telescope"
    elseif u.action == "radio_beacon" then
        State.Emit("useRadioBeacon")
        return true, "radio_beacon"
    elseif u.action == "message_note" then
        d.inv[id] = d.inv[id] - 1
        State.Emit("inv", id, -1, d.inv[id])
        State.Emit("useBottle")
        return true, "message_note"
    end

    local canHeal = (u.hp or 0) > 0 and d.hp < mx
    local canWater = (u.water or 0) > 0 and d.water < mx
    local canFood = (u.food or 0) > 0 and d.food < mx
    local canCure = (u.sick or 0) < 0 and (d.sickTimer or 0) > 0
    local canCool = (u.cool or 0) > 0 and (d.temp or 24) > 25
    local canWarm = (u.warm or 0) > 0 and (d.temp or 24) < 23
    local canFuel = (u.fuel or 0) > 0 and (d.raft.vehicle or 1) >= 4
    if not canHeal and not canWater and not canFood and not canCure and not canCool and not canWarm and not canFuel and not u.satiated and not u.xpBoost then
        return false, "full"
    end

    d.inv[id] = d.inv[id] - 1
    d.water = math.min(mx, d.water + (u.water or 0))
    d.food = math.min(mx, d.food + (u.food or 0))
    if (u.hp or 0) < 0 then
        d.hp = math.max(10, d.hp + u.hp)
    else
        d.hp = math.min(mx, d.hp + (u.hp or 0))
    end
    if u.cool and u.cool > 0 then
        d.temp = math.max(22, (d.temp or 24) - u.cool)
    end
    if u.warm and u.warm > 0 then
        d.temp = math.min(26, (d.temp or 24) + u.warm)
    end
    if u.wet and u.wet < 0 then
        d.wet = math.max(0, (d.wet or 0) + u.wet)
    end
    if u.fuel and u.fuel > 0 then
        d.raft.fuel = math.min(300, (d.raft.fuel or 0) + u.fuel)
        State.Emit("raft")
    end
    if u.sick then
        if u.sick < 0 then
            local before = d.sickTimer or 0
            d.sickTimer = math.max(0, before + u.sick)
            if before > 0 and d.sickTimer <= 0 then
                State.RecordStat("sick_cured", id, 1)
            end
        elseif u.sick > 0 and not State.godMode then
            d.sickTimer = math.max(d.sickTimer or 0, u.sick)
        end
    end
    if def.rawRisk and def.rawRisk > 0 and not State.godMode and (d.dayNight.day >= 2 or (d.quest or 1) >= 5) then
        local eq = State.GetEquipBonuses()
        local chance = def.rawRisk * (1 - (eq.sickMit or 0))
        if math.random() < chance then
            d.sickTimer = math.max(d.sickTimer or 0, 28)
            State.Emit("rawSick", id)
        end
    end
    if u.satiated then d.buffs.satiatedUntil = os.time() + u.satiated end
    if u.xpBoost then d.buffs.xpBoostUntil = os.time() + u.xpBoost end
    if id == "cup_freshwater" or id == "cup_seawater" then
        State.AddItem("cup_empty", 1, true)
    end
    State.Emit("inv", id, -1, d.inv[id])
    State.Emit("stats")
    local q = Config.Quests[d.quest]
    if q and q.type == "use" and q.item == id then
        d.used = d.used + 1
    end
    State.CheckQuest()
    return true
end

-- ---------------------------------------------------------------------------
-- 打捞结算与奖励（支持双倍打捞激励加成）
-- ---------------------------------------------------------------------------
function State.IsDoubleSalvage()
    return (State.data.buffs.doubleSalvageUntil or 0) > os.time()
end

function State.OnSalvaged(debrisType)
    local def = Config.DebrisTypes[debrisType]
    if not def then return {} end
    local d = State.data
    local q = Config.Quests[d.quest]
    if q and q.type == "salvage" then
        d.salvaged = d.salvaged + 1
    end
    State.AddXP(Config.Level.xpPerSalvage)
    local mult = State.IsDoubleSalvage() and 2 or 1
    local out = {}
    for _, l in ipairs(def.loot) do
        local qty = l[2] * mult
        State.AddItem(l[1], qty)
        out[#out + 1] = { l[1], qty }
    end
    if def.bpChance and math.random() < def.bpChance then
        for _, b in ipairs(Config.Builds) do
            if not d.blueprints[b.id] then
                d.blueprints[b.id] = true
                State.Emit("toast", "解锁图纸：" .. b.name)
                break
            end
        end
    end
    State.CheckQuest()
    return out
end

function State.XPNeed(level)
    local need = Config.Level.need
    return need[math.min(level, #need)]
end

function State.GetDrainReasons(eff)
    local d = State.data
    eff = eff or State.GetEffects()
    local reasons = {}
    if (d.water or 0) <= 0 then reasons[#reasons + 1] = "脱水" end
    if (d.food or 0) <= 0 then reasons[#reasons + 1] = "挨饿" end
    if eff.hot then reasons[#reasons + 1] = "过热" end
    if eff.cold then reasons[#reasons + 1] = "过冷" end
    if eff.sick then reasons[#reasons + 1] = "生病" end
    return reasons
end

function State.GetEffects()
    local d = State.data
    local S = Config.Survival
    local eff = {}
    eff.thirsty = d.water < (S.thirstThresh or 25)
    eff.hungry = d.food < (S.hungerThresh or 25)
    eff.satiated = (d.water > 80 and d.food > 80) or ((d.buffs.satiatedUntil or 0) > os.time())
    eff.raining = d.dayNight.weather == "rain"
    eff.storm = d.dayNight.weather == "storm"
    local t = d.dayNight.time or 0.2
    local isNight = t >= Config.DayNight.duskEnd and t < Config.DayNight.nightEnd
    local eq = State.GetEquipBonuses()
    eff.darkNight = isNight and State.FacilityCount("lantern") == 0 and not eq.nightSafe
    eff.temp = d.temp or 24
    eff.wet = d.wet or 0
    eff.lowHp = (d.hp or S.max) <= (S.hpLowThresh or 30)
    eff.midHp = (d.hp or S.max) <= 50 and not eff.lowHp
    eff.hot = eff.temp >= (S.tempNeutralMax or 35)
    eff.cold = eff.temp <= (S.tempNeutralMin or 15)
    eff.soaked = eff.wet >= (S.wetThresh or 60)
    eff.sick = (d.sickTimer or 0) > 0
    eff.draining = ((d.water or 0) <= 0) or ((d.food or 0) <= 0) or eff.hot or eff.cold or eff.sick
    eff.casual = Prefs.data.casualMode == true
    eff.protected = (d.buffs.rescueShieldUntil or 0) > os.time()
    eff.comfortMit = math.min(0.36, math.floor(State.GetComfort() / 25) * 0.06)
    return eff
end

function State.GetActiveStatuses(eff)
    eff = eff or State.GetEffects()
    local list = {}
    if eff.lowHp then list[#list + 1] = "lowHp" end
    if eff.sick then list[#list + 1] = "sick" end
    if eff.thirsty then list[#list + 1] = "thirsty" end
    if eff.hungry then list[#list + 1] = "hungry" end
    if eff.hot then list[#list + 1] = "hot" end
    if eff.cold then list[#list + 1] = "cold" end
    if eff.soaked then list[#list + 1] = "wet" end
    return list
end

function State.AddFuel()
    local d = State.data
    if (d.raft.vehicle or 1) < 4 then return false, "tier" end
    if State.Count("wood") < 3 then return false, "lack" end
    State.AddItem("wood", -3)
    d.raft.fuel = math.min(300, (d.raft.fuel or 0) + 120)
    State.Emit("raft")
    return true, d.raft.fuel
end

function State.AddXP(n)
    local d = State.data
    local eff = State.GetEffects()
    local mult = 1.0
    if eff.satiated then mult = mult + 0.1 end
    if (d.buffs.xpBoostUntil or 0) > os.time() then mult = mult + 0.2 end
    d.xp = d.xp + math.floor(n * mult + 0.5)
    local leveled = false
    while d.xp >= State.XPNeed(d.level) do
        d.xp = d.xp - State.XPNeed(d.level)
        d.level = d.level + 1
        leveled = true
    end
    for _, b in ipairs(Config.Builds) do
        if b.level <= d.level and not d.blueprints[b.id] then
            d.blueprints[b.id] = true
        end
    end
    if leveled then State.Emit("level", d.level) end
end

-- ---------------------------------------------------------------------------
-- 统计记录（建造 / 制作 / 钓鱼 / 种田 / 采集 / 鲨鱼 / 订单）
-- ---------------------------------------------------------------------------
function State.RecordStat(kind, key, delta)
    local st = State.data.questStats
    delta = delta or 1
    if kind == "build" then
        st.built[key] = (st.built[key] or 0) + delta
    elseif kind == "craft" then
        st.crafted[key] = (st.crafted[key] or 0) + delta
    elseif kind == "fish" then
        st.fish = (st.fish or 0) + delta
    elseif kind == "plant" then
        st.planted = (st.planted or 0) + delta
    elseif kind == "gather" then
        st.gathered = (st.gathered or 0) + delta
    elseif kind == "harvest" then
        st.harvested = (st.harvested or 0) + delta
    elseif kind == "repel_shark" then
        st.repelShark = (st.repelShark or 0) + delta
    elseif kind == "order" then
        st.orders = (st.orders or 0) + delta
    elseif kind == "cook" then
        st.cooked = (st.cooked or 0) + delta
    elseif kind == "sick_cured" then
        st.sickCured = (st.sickCured or 0) + delta
    elseif kind == "lighthouse" then
        st.lighthouses = (st.lighthouses or 0) + delta
    elseif kind == "biome" then
        st.biomes = st.biomes or {}
        if key then st.biomes[key] = true end
    elseif kind == "island_visit" then
        st.islandsVisited = st.islandsVisited or {}
        if key then st.islandsVisited[key] = true end
    elseif kind == "puzzle" then
        st.puzzlesDone = (st.puzzlesDone or 0) + delta
    end
    State.CheckQuest()
end

-- ---------------------------------------------------------------------------
-- 任务进度与跳转
-- ---------------------------------------------------------------------------
function State.QuestProgress()
    local d = State.data
    local q = Config.Quests[d.quest]
    if not q then return 0, 0 end
    local st = d.questStats
    if q.type == "salvage" then return math.min(d.salvaged, q.count), q.count end
    if q.type == "item" then return math.min(State.Count(q.item), q.count), q.count end
    if q.type == "use" then return math.min(d.used, q.count), q.count end
    if q.type == "build" then
        local cur = math.max(st.built[q.target] or 0, State.FacilityCount(q.target))
        if q.target == "foundation" then cur = math.max(cur, State.TileCount() - 9) end
        return math.min(cur, q.count), q.count
    end
    if q.type == "craft" then return math.min(st.crafted[q.target] or 0, q.count), q.count end
    if q.type == "fish" then return math.min(st.fish or 0, q.count), q.count end
    if q.type == "plant" then return math.min(st.planted or 0, q.count), q.count end
    if q.type == "gather" then return math.min(st.gathered or 0, q.count), q.count end
    if q.type == "harvest" then return math.min(st.harvested or 0, q.count), q.count end
    if q.type == "repel_shark" then return math.min(st.repelShark or 0, q.count), q.count end
    if q.type == "raft_size" then return math.min(State.TileCount(), q.count), q.count end
    if q.type == "vehicle" then return math.min(d.raft.vehicle or 1, q.count), q.count end
    if q.type == "order" then return math.min(st.orders or 0, q.count), q.count end
    if q.type == "codex_fish" then return math.min(State.CodexFishCount(), q.count), q.count end
    if q.type == "comfort" then return math.min(State.GetComfort(), q.count), q.count end
    if q.type == "lighthouse" then
        local cnt = 0
        for _, v in pairs((d.world and d.world.lighthouses) or {}) do if v then cnt = cnt + 1 end end
        cnt = math.max(cnt, st.lighthouses or 0)
        return math.min(cnt, q.count), q.count
    end
    if q.type == "biome" then
        local visited = (st.biomes and st.biomes[q.target]) or (State.BiomeAt(d.world and d.world.raftX or 0, d.world and d.world.raftY or 0) == q.target)
        return visited and 1 or 0, 1
    end
    if q.type == "reach" then
        return (State.islandDist <= Config.World.reachDist) and 1 or 0, 1
    end
    return 0, 0
end

function State.GetComfort()
    local counts = {}
    local c = 0
    for _, f in pairs(State.data.raft.facilities) do
        local bonus = 0
        for _, b in ipairs(Config.Builds) do
            if b.id == f.id then
                bonus = b.comfort or 0
                break
            end
        end
        if bonus > 0 then
            local k = (counts[f.id] or 0) + 1
            counts[f.id] = k
            local mul = (k == 1) and 1.0 or ((k == 2) and 0.5 or 0.25)
            c = c + math.max(1, math.floor(bonus * mul + 0.5))
        end
    end
    return c
end

function State.CodexFishCount()
    local n = 0
    for _, got in pairs(State.data.codex.fish or {}) do
        if got then n = n + 1 end
    end
    return n
end

function State.RecordRelic(id)
    if not id then return false end
    State.data.codex = State.data.codex or { fish = {}, crops = {}, relics = {} }
    State.data.codex.relics = State.data.codex.relics or {}
    local isNew = not State.data.codex.relics[id]
    State.data.codex.relics[id] = true
    return isNew
end

function State.CodexRelicCount()
    local n = 0
    for _, got in pairs((State.data.codex and State.data.codex.relics) or {}) do
        if got then n = n + 1 end
    end
    return n
end

function State.RollRelic(bonusRare)
    local pool = Config.RelicPool or {}
    if #pool == 0 then return nil end
    local total = 0
    for _, r in ipairs(pool) do
        local w = r.w or 1
        if bonusRare and (r.rarity or 2) >= 4 then w = w * 2.2 end
        total = total + w
    end
    local roll = math.random() * total
    for _, r in ipairs(pool) do
        local w = r.w or 1
        if bonusRare and (r.rarity or 2) >= 4 then w = w * 2.2 end
        roll = roll - w
        if roll <= 0 then return r.id end
    end
    return pool[1].id
end

local function MilestoneStatValue(stat)
    local d = State.data
    if stat == "raft_size" then return State.TileCount() end
    if stat == "codex_fish" then return State.CodexFishCount() end
    if stat == "vehicle" then return d.raft.vehicle or 1 end
    if stat == "order" then return (d.questStats and d.questStats.orders) or 0 end
    return 0
end

function State.MilestoneStatus(trackId)
    local tr
    for _, m in ipairs(Config.Milestones or {}) do
        if m.id == trackId then tr = m; break end
    end
    if not tr then return 0, nil, 0, false end
    local ms = State.data.milestones or {}
    local claimed = ms[trackId] or 0
    local nxt = tr.tiers[claimed + 1]
    local cur = MilestoneStatValue(tr.stat)
    local canClaim = nxt ~= nil and cur >= nxt.target
    return claimed, nxt, cur, canClaim
end

function State.ClaimMilestone(trackId)
    local claimed, nxt, _, canClaim = State.MilestoneStatus(trackId)
    if not canClaim or not nxt then return false end
    State.data.milestones = State.data.milestones or {}
    State.data.milestones[trackId] = claimed + 1
    if (nxt.coin or 0) > 0 then State.AddItem("coin", nxt.coin) end
    if (nxt.xp or 0) > 0 then State.AddXP(nxt.xp) end
    State.Emit("quest")
    return true, nxt
end

function State.QuestText()
    local q = Config.Quests[State.data.quest]
    if not q then return "" end
    if q.type == "none" then return q.desc end
    if q.type == "reach" then
        local m = math.max(0, math.floor(State.islandDist - Config.World.reachDist + 0.5))
        return string.format("%s (%dm)", q.desc, m)
    end
    local p, n = State.QuestProgress()
    return string.format("%s (%d/%d)", q.desc, p, n)
end

local function GrantQuestReward(q)
    if not q or not q.reward then return end
    if q.reward.xp then State.AddXP(q.reward.xp) end
    if q.reward.items then
        for _, it in ipairs(q.reward.items) do State.AddItem(it[1], it[2]) end
    end
    if q.reward.blueprints then
        for _, bp in ipairs(q.reward.blueprints) do
            State.data.blueprints[bp] = true
        end
    end
end

function State.CheckQuest()
    local d = State.data
    if d.questFinished then return end
    local q = Config.Quests[d.quest]
    if not q or q.type == "none" then return end
    local p, n = State.QuestProgress()
    State.Emit("quest", d.quest, q, p)
    if n > 0 and p >= n then
        d.questFinished = true
        GrantQuestReward(q)
        State.Emit("questDone", d.quest, q)
        if d.quest == 7 then
            State.Emit("stageClear", "新手引导")
        end
    end
end

function State.NextQuest()
    local d = State.data
    if d.quest < #Config.Quests then
        d.quest = d.quest + 1
        d.salvaged = 0
        d.used = 0
    end
    d.questFinished = false
    local q = Config.Quests[d.quest]
    local p = State.QuestProgress()
    State.Emit("quest", d.quest, q, p)
    State.CheckQuest()
end

-- ---------------------------------------------------------------------------
-- 生存属性衰减、冷热潮湿、与四大保底机制
-- ---------------------------------------------------------------------------
function State.EnsureAdLimitsDay()
    local al = State.data.adLimits
    if not al then return end
    local curDay = (State.data.dayNight and State.data.dayNight.day) or 1
    local curUtc = os.date("!%Y-%m-%d")
    if al.day ~= curDay or (al.utcDay and al.utcDay ~= curUtc) then
        al.day = curDay
        al.utcDay = curUtc
        al.revive = 0
        al.doubleSalvage = 0
        al.ripenCrop = 0
        al.refreshShop = 0
    end
end

local lastCatFeedAt_ = 0

local function ConsumeSafeByNeed(need)
    local d = State.data
    local ok = false
    if need == "water" then
        for _, id in ipairs({ "herbal_tea", "cup_freshwater", "coconut", "watermelon" }) do
            if (d.inv[id] or 0) > 0 then
                ok = State.UseItem(id)
                break
            end
        end
    elseif need == "food" then
        for _, id in ipairs({ "dish_fish_soup", "dish_veggie_stew", "dish_crab_feast", "fish_cooked", "potato_baked", "coconut", "honey" }) do
            if (d.inv[id] or 0) > 0 then
                ok = State.UseItem(id)
                break
            end
        end
        if not ok then
            for id, cnt in pairs(d.inv) do
                local def = cnt > 0 and Config.Items[id]
                if def and def.use and (def.use.food or 0) > 0 and not def.rawRisk then
                    ok = State.UseItem(id)
                    break
                end
            end
        end
    end
    if ok then
        local now = os.time()
        if (now - lastCatFeedAt_) >= 15 then
            lastCatFeedAt_ = now
            State.Emit("catFeed", need)
        end
    end
    return ok
end

local function MarkFirstStatus(kind)
    local tut = State.data.tutorial
    if not tut then return end
    tut.seenFirst = tut.seenFirst or {}
    if not tut.seenFirst[kind] then
        tut.seenFirst[kind] = true
        State.Emit("firstStatus", kind)
    end
end

function State.Tick(dt)
    if not State.playing then return end
    local d = State.data
    if d.dead then return end
    State.EnsureAdLimitsDay()
    if State.godMode then
        d.hp, d.water, d.food = Config.Survival.max, Config.Survival.max, Config.Survival.max
        d.temp, d.wet, d.sickTimer = 24.0, 0, 0
        State.Emit("stats")
        return
    end

    local S = Config.Survival
    local eq = State.GetEquipBonuses()
    local tod = (d.dayNight and d.dayNight.time) or 0.2
    local wx = (d.dayNight and d.dayNight.weather) or "sunny"
    local hasWarmStation = (State.FacilityCount("grill") + State.FacilityCount("smelter") + State.FacilityCount("lantern") + State.FacilityCount("stew_pot")) > 0
    local hasShade = (State.FacilityCount("parasol") > 0) or ((d.raft.vehicle or 1) >= 4)

    -- 新手第 1 天前 4 个引导步骤：先掌握淡水果腹与凉茶，不触发极端冷热与中毒（防死局）
    local newbieSafe = (d.dayNight.day or 1) <= 1 and (d.quest or 1) <= 4
    if newbieSafe then
        d.temp = 24.0
        d.wet = math.min(d.wet or 0, 35)
        d.sickTimer = 0
    else
        -- 潮湿度更新
        local wetGain = 0
        if wx == "rain" then wetGain = 2.8 elseif wx == "storm" then wetGain = 5.0 end
        if wetGain > 0 then
            if hasShade then wetGain = wetGain * 0.35 end
            wetGain = wetGain * (1 - (eq.wetMit or 0))
            d.wet = math.min(100, (d.wet or 0) + wetGain * dt)
        else
            local dryRate = hasWarmStation and 6.5 or 3.8
            d.wet = math.max(0, (d.wet or 0) - dryRate * dt)
        end

        -- 体温/环境温估算（结合海域生物群落 + 四季轮换）
        local wxPos = (d.world and d.world.raftX) or 0
        local wyPos = (d.world and d.world.raftY) or 0
        local bId = State.BiomeAt(wxPos, wyPos)
        local zDef = Config.World and Config.World.zones and Config.World.zones[bId]
        local sDef = State.GetSeason()
        local baseT = 24 + ((zDef and zDef.tempMod) or 0) + ((sDef and sDef.tempMod) or 0)
        if wetGain > 0 and zDef and zDef.wetMult then
            d.wet = math.min(100, (d.wet or 0) + wetGain * math.max(0, (zDef.wetMult - 1.0)) * dt)
        end
        local sunDelta = 0
        if tod >= 0.30 and tod <= 0.60 then
            local factor = (wx == "sunny") and 1.0 or ((wx == "cloudy") and 0.45 or 0.1)
            sunDelta = 13.5 * factor
            if hasShade then sunDelta = sunDelta - 6.0 end
        elseif tod >= Config.DayNight.duskEnd or tod < 0.08 then
            sunDelta = -10.5
        elseif tod >= 0.08 and tod < 0.18 then
            sunDelta = -4.0
        end
        local wxDelta = (wx == "rain" and -4.0) or (wx == "storm" and -7.5) or 0
        local wetDelta = ((d.wet or 0) >= 55) and -4.0 or 0
        local fireDelta = hasWarmStation and (tod >= Config.DayNight.duskEnd and 8.5 or 2.5) or 0
        local targetT = baseT + sunDelta + wxDelta + wetDelta + fireDelta
        if targetT > 26 then
            targetT = 26 + (targetT - 26) * (1 - (eq.hotMit or 0))
        elseif targetT < 22 then
            targetT = 22 - (22 - targetT) * (1 - (eq.coldMit or 0))
        end
        d.temp = (d.temp or 24) + (targetT - (d.temp or 24)) * math.min(1, dt * 0.16)
    end

    if (d.sickTimer or 0) > 0 then
        d.sickTimer = math.max(0, d.sickTimer - dt * (1 + (eq.sickMit or 0)))
    end

    local eff = State.GetEffects()
    if eff.hot then MarkFirstStatus("hot") end
    if eff.cold then MarkFirstStatus("cold") end
    if eff.soaked then MarkFirstStatus("wet") end
    if eff.sick then MarkFirstStatus("sick") end

    local baseK = (eff.casual and 0.5 or 1.0)
        * (eff.protected and 0.5 or 1.0)
        * (1 - (eff.comfortMit or 0))
        * (eff.satiated and 0.65 or 1.0)
    local waterK = (eff.raining and (baseK * 0.6) or baseK) * (eff.hot and 1.35 or 1.0)
    local foodK = baseK * (eff.cold and 1.25 or 1.0)
    d.water = math.max(0, d.water - S.waterDecay * waterK * dt)
    d.food = math.max(0, d.food - S.foodDecay * foodK * dt)

    -- 保底 #1：橘猫自动投喂分类水/粮 + 急救包裹
    local now = os.time()
    if d.water < 16 then ConsumeSafeByNeed("water") end
    if d.food < 16 then ConsumeSafeByNeed("food") end
    if (d.water < 12 or d.food < 12) and now >= ((d.cat and d.cat.rescueCdUntil) or 0) then
        d.cat = d.cat or {}
        d.cat.rescueCdUntil = now + 240
        State.AddItem("cup_freshwater", 1, true)
        State.AddItem("fish_cooked", 1, true)
        State.Emit("catRescue")
    end

    -- 扣血或回血（轻松版海上饥荒保底 #2：自然消耗最低降到 20HP，不会因饿渴冷热直接致死）
    local passiveDrain = 0
    if d.water <= 0 or d.food <= 0 then
        passiveDrain = passiveDrain + (S.starveDamage or 1.4) * (eff.casual and 0.5 or 1.0)
    end
    if eff.hot or eff.cold then passiveDrain = passiveDrain + 0.45 end
    if eff.sick then passiveDrain = passiveDrain + 0.40 end

    if passiveDrain > 0 then
        if d.hp > 20 then
            d.hp = math.max(20, d.hp - passiveDrain * dt)
        end
        if d.hp <= 22 and now >= ((d.cat and d.cat.rescueCdUntil) or 0) then
            d.cat = d.cat or {}
            d.cat.rescueCdUntil = now + 300
            d.raft.rescueCount = (d.raft.rescueCount or 0) + 1
            d.water = math.max(d.water, 38)
            d.food = math.max(d.food, 38)
            d.hp = math.max(d.hp, 38)
            d.buffs.rescueShieldUntil = now + 75
            State.Emit("merchantAid")
        end
    elseif d.water > 60 and d.food > 60 and not eff.sick and not eff.hot and not eff.cold then
        d.hp = math.min(S.max, d.hp + (S.regen or 0.32) * dt)
    end
    State.Emit("stats")
    if d.hp <= 0 then
        d.dead = true
        State.Emit("dead")
    end
end

function State.Revive(full)
    local d = State.data
    local mx = Config.Survival.max
    local dropped = 0
    d.buffs.rescueShieldUntil = os.time() + 90
    if full then
        d.hp, d.water, d.food = mx, mx, mx
        d.buffs.satiatedUntil = os.time() + 600
    else
        d.hp, d.water, d.food = mx * 0.65, mx * 0.65, mx * 0.65
        local budget = 3
        for _, id in ipairs({ "wood", "scrap" }) do
            if budget <= 0 then break end
            local have = d.inv[id] or 0
            if have > 0 then
                local lose = math.min(budget, have)
                d.inv[id] = have - lose
                budget = budget - lose
                dropped = dropped + lose
                State.Emit("inv", id, -lose, d.inv[id])
            end
        end
    end
    d.dead = false
    State.Emit("stats")
    return dropped
end

function State.SetIslandDist(dist)
    local old = State.islandDist
    State.islandDist = dist
    local q = Config.Quests[State.data.quest]
    if q and q.type == "reach" and math.floor(old) ~= math.floor(dist) then
        State.CheckQuest()
    end
end

-- ---------------------------------------------------------------------------
-- 序列化 / 反序列化（用于双端存档）
-- ---------------------------------------------------------------------------
function State.Serialize()
    return State.data
end

function State.Deserialize(tbl)
    if type(tbl) ~= "table" then return false end
    local fresh = FreshData()
    local function Merge(dst, src)
        for k, v in pairs(src) do
            if type(v) == "table" and type(dst[k]) == "table" and v[1] == nil then
                Merge(dst[k], v)
            else
                dst[k] = v
            end
        end
    end
    Merge(fresh, tbl)
    -- P0 修复：避免死亡存档或 1.3s questFinished 自动保存窗永久卡死，补齐新结构
    if fresh.dead then
        fresh.dead = false
        fresh.hp = math.max(35, fresh.hp or 35)
        fresh.water = math.max(40, fresh.water or 40)
        fresh.food = math.max(40, fresh.food or 40)
    end
    if fresh.questFinished then
        if (fresh.quest or 1) < #Config.Quests then
            fresh.quest = (fresh.quest or 1) + 1
            fresh.salvaged = 0
            fresh.used = 0
        end
        fresh.questFinished = false
    end
    fresh.equip = fresh.equip or { head = nil, body = nil, charm = nil }
    fresh.overflow = fresh.overflow or {}
    fresh.world = fresh.world or { raftX = 0, raftY = 0, homeBeacon = true, customPins = {}, revealedAreas = {}, treasures = {}, trail = {}, lighthouses = {}, puzzles = {}, windAngle = 0.6 }
    fresh.world.customPins = fresh.world.customPins or {}
    fresh.world.revealedAreas = fresh.world.revealedAreas or {}
    fresh.world.treasures = fresh.world.treasures or {}
    fresh.world.trail = fresh.world.trail or {}
    fresh.world.lighthouses = fresh.world.lighthouses or {}
    fresh.world.puzzles = fresh.world.puzzles or {}
    fresh.world.windAngle = fresh.world.windAngle or 0.6
    fresh.questStats.biomes = fresh.questStats.biomes or {}
    fresh.questStats.islandsVisited = fresh.questStats.islandsVisited or {}
    fresh.tutorial = fresh.tutorial or { step = 1, active = true, seenFirst = {} }
    fresh.tutorial.seenFirst = fresh.tutorial.seenFirst or {}
    fresh.codex = fresh.codex or { fish = {}, crops = {}, relics = {} }
    fresh.codex.fish = fresh.codex.fish or {}
    fresh.codex.crops = fresh.codex.crops or {}
    fresh.codex.relics = fresh.codex.relics or {}
    fresh.temp = fresh.temp or 24.0
    fresh.wet = fresh.wet or 0
    fresh.sickTimer = fresh.sickTimer or 0
    -- 保证初始 3x3 地基至少有 1 格存活，并收敛载具阶数与激活甲板层
    local count = 0
    for _ in pairs(fresh.raft.tiles) do count = count + 1 end
    if count == 0 then fresh.raft.tiles = DefaultTiles() end
    fresh.island.byId = fresh.island.byId or {}
    local maxV = #Config.Vehicles
    fresh.raft.vehicle = math.max(1, math.min(maxV, math.floor(fresh.raft.vehicle or 1)))
    local vDef = Config.Vehicles[fresh.raft.vehicle]
    local maxD = (vDef and vDef.decks) or 1
    local rawDeck = type(tbl.raft) == "table" and tbl.raft.activeDeck or nil
    fresh.raft.activeDeck = math.max(1, math.min(maxD, math.floor((rawDeck ~= nil and rawDeck) or maxD)))
    State.data = fresh
    State.EnsureAdLimitsDay()
    State.Emit("reset")
    State.Emit("stats")
    State.Emit("quest")
    State.Emit("inv")
    State.Emit("raft")
    return true
end

return State
