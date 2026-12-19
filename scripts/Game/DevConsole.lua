-- ============================================================================
-- Game/DevConsole.lua · 仅管理员可见的 5 分类测试控制台
-- 严格复用 UIKit 暖木羊皮卷外观，零 ClearChildren / Destroy，支持全功能快测
-- ============================================================================

local UI = require("urhox-libs/UI")
local AdminAccess = require("Game/AdminAccess")
local Config = require("Game/Config")
local State = require("Game/State")
local World = require("Game/World")
local UIKit = require("Game/UIKit")
local Audio = require("Game/Audio")
local Prefs = require("Game/Prefs")
local Build = require("Game/Build")
local Fishing = require("Game/Fishing")
local Facilities = require("Game/Facilities")
local DayNight = require("Game/DayNight")
local Shark = require("Game/Shark")
local Island = require("Game/Island")
local Dive = require("Game/Dive")
local Save = require("Game/Save")

local DevConsole = {
    timeScale = 1,
}

local TABS = { "资源", "时间", "事件", "任务", "系统", "新测" }
local TAB_SLOTS = 10

local ui_ = {
    tabIdx = 1,
    ctx = nil,
    tabBar = nil,
    infoLbl = nil,
    msgLbl = nil,
    slots = {},
    overlay = nil,
    card = nil,
}

function DevConsole.GetTimeScale()
    if not AdminAccess.IsAdmin() then return 1 end
    local s = tonumber(DevConsole.timeScale) or 1
    if s < 1 then return 1 end
    if s > 10 then return 10 end
    return math.floor(s)
end

local function GrantDirect(id, qty)
    local d = State.data
    d.inv[id] = math.max(0, (d.inv[id] or 0) + qty)
    State.Emit("inv", id, qty, d.inv[id])
end

local function EnsureMinimumInv(id, qty)
    local d = State.data
    if (d.inv[id] or 0) < qty then
        d.inv[id] = qty
        State.Emit("inv", id, qty, qty)
    end
end

local function GrantQuestRewardSafe(q)
    if not q or not q.reward then return end
    if q.reward.xp then State.AddXP(q.reward.xp) end
    if q.reward.items then
        for _, it in ipairs(q.reward.items) do GrantDirect(it[1], it[2]) end
    end
    if q.reward.blueprints then
        for _, bp in ipairs(q.reward.blueprints) do
            State.data.blueprints[bp] = true
        end
    end
end

local ALL_RES = {
    "wood", "leaf", "scrap", "rope", "straw", "stone",
    "clay", "sand", "metal", "glass", "cloth", "plastic", "plank", "nail",
}
local RARE_RES = {
    "deep_pearl", "steam_core", "coral_alloy", "royal_compass", "chart_piece",
}

local ACTIONS = {
    -- 1. 资源与成长
    {
        {
            label = "全资源+50",
            variant = "gold",
            fn = function()
                for _, id in ipairs(ALL_RES) do GrantDirect(id, 50) end
                for _, id in ipairs(RARE_RES) do GrantDirect(id, 10) end
                GrantDirect("coin", 50)
                State.CheckQuest()
                return "基础+50 稀缺+10 金币+50"
            end,
        },
        {
            label = "金币+500",
            variant = "gold",
            fn = function()
                GrantDirect("coin", 500)
                return "金币 +500"
            end,
        },
        {
            label = "升级+1",
            variant = "wood",
            fn = function()
                State.AddXP(State.XPNeed(State.data.level))
                return "升至 Lv." .. State.data.level
            end,
        },
        {
            label = "直升10级",
            variant = "wood",
            fn = function()
                local target = (State.data.level < 10) and 10 or math.min(30, State.data.level + 5)
                local guard = 0
                while State.data.level < target and guard < 25 do
                    State.AddXP(State.XPNeed(State.data.level))
                    guard = guard + 1
                end
                return "当前 Lv." .. State.data.level
            end,
        },
        {
            label = "状态全满",
            variant = "wood",
            fn = function()
                local mx = Config.Survival.max
                State.data.hp, State.data.water, State.data.food = mx, mx, mx
                State.data.dead = false
                State.Emit("stats")
                return "生命/水分/饱食已补满"
            end,
        },
        {
            label = function() return State.godMode and "无敌:开" or "无敌:关" end,
            variant = "wood",
            fn = function()
                State.godMode = not State.godMode
                if State.godMode then
                    local mx = Config.Survival.max
                    State.data.hp, State.data.water, State.data.food = mx, mx, mx
                    State.data.dead = false
                    State.Emit("stats")
                end
                return State.godMode and "已开启无敌锁定满状态" or "已关闭无敌模式"
            end,
        },
        {
            label = "顶级工具",
            variant = "wood",
            fn = function()
                for _, id in ipairs({ "hook_3", "rod_4", "spear", "watering_can", "shovel", "telescope" }) do
                    EnsureMinimumInv(id, 1)
                end
                GrantDirect("cup_freshwater", 5)
                GrantDirect("fish_cooked", 5)
                return "全顶级工具与补给已发放"
            end,
        },
        {
            label = "全种子+5",
            variant = "wood",
            fn = function()
                for seedId in pairs(Config.Crops) do GrantDirect(seedId, 5) end
                return "全品类种子已各 +5"
            end,
        },
        {
            label = "解锁全图纸",
            variant = "wood",
            fn = function()
                for _, b in ipairs(Config.Builds) do
                    State.data.blueprints[b.id] = true
                end
                return "全部建筑图纸已解锁"
            end,
        },
        {
            label = "解锁全图鉴",
            variant = "gold",
            fn = function()
                for _, f in ipairs(Config.Fish) do State.data.codex.fish[f.id] = true end
                for _, c in pairs(Config.Crops) do State.data.codex.crops[c.id] = true end
                State.CheckQuest()
                return "海鱼与作物图鉴已全解锁"
            end,
        },
    },
    -- 2. 时间与环境
    {
        {
            label = function() return "倍速:" .. DevConsole.GetTimeScale() .. "x" end,
            variant = "gold",
            fn = function()
                local cur = DevConsole.GetTimeScale()
                DevConsole.timeScale = (cur == 1 and 3) or (cur == 3 and 10) or 1
                return "测试倍速切换为 " .. DevConsole.timeScale .. "x"
            end,
        },
        {
            label = "切到白天",
            variant = "wood",
            fn = function()
                State.data.dayNight.time = 0.20
                State.Emit("dayPhase", State.data.dayNight.day, "day")
                return "时间已切至白天"
            end,
        },
        {
            label = "切到黄昏",
            variant = "wood",
            fn = function()
                State.data.dayNight.time = Config.DayNight.dayEnd + 0.02
                State.Emit("dayPhase", State.data.dayNight.day, "dusk")
                return "时间已切至黄昏"
            end,
        },
        {
            label = "切到夜晚",
            variant = "wood",
            fn = function()
                State.data.dayNight.time = Config.DayNight.duskEnd + 0.05
                State.Emit("dayPhase", State.data.dayNight.day, "night")
                return "时间已切至夜晚"
            end,
        },
        {
            label = "跳下一天",
            variant = "gold",
            fn = function()
                DayNight.SkipNight()
                return "已进入第 " .. (State.data.dayNight.day or 1) .. " 天"
            end,
        },
        {
            label = "天气:晴天",
            variant = "wood",
            fn = function()
                State.data.dayNight.weather = "sunny"
                DayNight.SnapWeather()
                return "天气切换为晴天"
            end,
        },
        {
            label = "天气:下雨",
            variant = "wood",
            fn = function()
                State.data.dayNight.weather = "rain"
                DayNight.SnapWeather()
                return "天气切换为下雨"
            end,
        },
        {
            label = "天气:风暴",
            variant = "wood",
            fn = function()
                State.data.dayNight.weather = "storm"
                DayNight.SnapWeather()
                DayNight.TriggerLightning()
                return "天气切换为雷暴"
            end,
        },
        {
            label = "设施全完成",
            variant = "gold",
            fn = function()
                local n = 0
                for _, f in pairs(State.data.raft.facilities) do
                    if f.state == "working" then
                        f.state = "ready"
                        f.timer = f.duration or 10
                        if f.id == "purifier" then f.output = "cup_freshwater" end
                        n = n + 1
                    elseif (f.id == "planter" or f.id == "greenhouse") and f.crop then
                        Facilities.RipenInstant(f)
                        f.state = "ready"
                        n = n + 1
                    elseif (f.id == "rain_catcher" or f.id == "coop" or f.id == "beehive") and f.state == "idle" then
                        f.state = "ready"
                        f.output = (f.id == "coop" and "egg") or (f.id == "beehive" and "honey") or "cup_freshwater"
                        f.outputCount = 1
                        n = n + 1
                    end
                end
                return "已完成 " .. n .. " 座设施与作物"
            end,
        },
        {
            label = "木筏扩16格",
            variant = "wood",
            fn = function()
                for gy = -2, 2 do
                    for gx = -2, 2 do
                        if State.TileCount() >= 16 then break end
                        local k = Build.Key(gx, gy)
                        if not State.data.raft.tiles[k] then
                            State.data.raft.tiles[k] = {
                                gx = gx, gy = gy,
                                hp = Config.Raft.tileMaxHp, maxHp = Config.Raft.tileMaxHp,
                            }
                        end
                    end
                end
                State.Emit("raft")
                State.CheckQuest()
                return "木筏已扩建至 " .. State.TileCount() .. " 格"
            end,
        },
    },
    -- 3. 事件与传送
    {
        {
            label = "召唤商人",
            variant = "gold",
            fn = function()
                Island.SpawnMerchant()
                World.AnchorMerchantNearRaft(true)
                return "海上商人已停靠附近海域"
            end,
        },
        {
            label = "召唤鲨鱼",
            variant = "red",
            fn = function()
                if State.data.level < Config.Shark.unlockLevel then
                    State.data.level = Config.Shark.unlockLevel
                    State.Emit("level", State.data.level)
                end
                local tile = Build.FindOuterEmptyTile()
                Shark.targetTile = tile
                Shark.state = tile and "approach" or "circle"
                Shark.hits = 0
                Shark.x = World.raft.x + 4.5
                Shark.y = World.raft.y - 4.5
                State.data.cat.alert = tile ~= nil
                if tile then State.Emit("sharkAttack", tile.gx, tile.gy) end
                return tile and "鲨鱼正在接近木筏" or "木筏外围暂无空地基，已置入巡游"
            end,
        },
        {
            label = "击退鲨鱼",
            variant = "wood",
            fn = function()
                Shark.state = "flee"
                Shark.timer = Config.Shark.fleeDuration
                Shark.hits = 0
                Shark.targetTile = nil
                State.data.cat.alert = false
                State.Emit("sharkRepelled")
                return "鲨鱼已驱离"
            end,
        },
        {
            label = "传送近海岛",
            variant = "wood",
            fn = function()
                local isl = (Config.World.islands and Config.World.islands[1]) or Config.World.island
                World.mode = "ocean"
                World.raft.x, World.raft.y = isl.x, isl.y - isl.radius - 2.6
                World.cam.x, World.cam.y = World.raft.x, World.raft.y
                State.SetIslandDist(isl.radius + 2.6)
                return "已传送至 " .. (isl.name or "椰林小岛") .. " 旁"
            end,
        },
        {
            label = "传送沉船点",
            variant = "wood",
            fn = function()
                local w = Config.World.wrecks and Config.World.wrecks[1]
                if not w then return "未配置沉船坐标" end
                World.mode = "ocean"
                World.raft.x, World.raft.y = w.x - 2.4, w.y - 2.4
                World.cam.x, World.cam.y = World.raft.x, World.raft.y
                State.data.wrecks.cooldowns["1"] = 0
                return "已传送至沉船点附近"
            end,
        },
        {
            label = "直接登岛",
            variant = "gold",
            fn = function(ctx)
                Island.Enter("near_1")
                World.mode = "island"
                if ctx.closePopup then ctx.closePopup() end
                return "已登岛，可测试采集与宝箱"
            end,
        },
        {
            label = "返回木筏",
            variant = "wood",
            fn = function()
                World.mode = "ocean"
                World.raft.x, World.raft.y = 0, 0
                World.cam.x, World.cam.y = 0, 0
                return "已返回原点海域木筏"
            end,
        },
        {
            label = "开始潜水",
            variant = "wood",
            fn = function(ctx)
                State.data.wrecks.cooldowns["1"] = 0
                World.EnterDive(1, true)
                if ctx.closePopup then ctx.closePopup() end
                return "已下潜至沉船海域"
            end,
        },
        {
            label = "载具升一级",
            variant = "gold",
            fn = function()
                local cur = State.data.raft.vehicle or 1
                if cur < #Config.Vehicles then
                    local nxt = cur + 1
                    State.data.raft.vehicle = nxt
                    State.EnsureVesselHullTiles(nxt)
                    local vd = Config.Vehicles[nxt]
                    State.data.raft.activeDeck = (vd and vd.decks) or 1
                    State.Emit("raft")
                    State.CheckQuest()
                end
                local v = Config.Vehicles[State.data.raft.vehicle]
                return "当前载具：" .. (v and v.name or "竹筏") .. "（" .. ((v and v.decks) or 1) .. "层）"
            end,
        },
        {
            label = "触发咬钩",
            variant = "wood",
            fn = function(ctx)
                EnsureMinimumInv("rod", 1)
                World.mode = "ocean"
                Fishing.Cancel()
                World.StartFishing()
                Fishing.state = "bite"
                Fishing.timer = 2.0
                if Fishing.onBite then Fishing.onBite() end
                if ctx.closePopup then ctx.closePopup() end
                return "已触发直接咬钩状态"
            end,
        },
    },
    -- 4. 任务与流程
    {
        {
            label = "完成此任务",
            variant = "gold",
            fn = function()
                local q = Config.Quests[State.data.quest]
                if q and not State.data.questFinished then
                    GrantQuestRewardSafe(q)
                end
                State.NextQuest()
                return "已推进至第 " .. State.data.quest .. " 环任务"
            end,
        },
        {
            label = "跳过新手",
            variant = "gold",
            fn = function()
                State.data.quest = math.min(8, #Config.Quests)
                State.data.questFinished = false
                State.data.guideDismissed = true
                State.Emit("quest")
                return "已跳过新手并隐藏底部引导条"
            end,
        },
        {
            label = "跳至中期",
            variant = "wood",
            fn = function()
                State.data.quest = math.min(15, #Config.Quests)
                State.data.questFinished = false
                State.data.guideDismissed = true
                State.Emit("quest")
                return "已切至中期建设阶段"
            end,
        },
        {
            label = "跳至远海",
            variant = "wood",
            fn = function()
                State.data.quest = math.min(21, #Config.Quests)
                State.data.questFinished = false
                State.data.guideDismissed = true
                State.Emit("quest")
                return "已切至远海长线阶段"
            end,
        },
        {
            label = "重置任务",
            variant = "wood",
            fn = function()
                State.data.quest = 1
                State.data.questFinished = false
                State.data.guideDismissed = false
                State.data.salvaged = 0
                State.data.used = 0
                State.Emit("quest")
                return "任务已重置为第 1 环"
            end,
        },
        {
            label = "刷新订单",
            variant = "wood",
            fn = function()
                State.data.orders.nextRefreshAt = 0
                Island.EnsureOrders()
                return "商人订单已立即刷新"
            end,
        },
        {
            label = "完成1订单",
            variant = "wood",
            fn = function()
                State.RecordStat("order", "order", 1)
                GrantDirect("coin", 25)
                return "已完成订单 +1 · 金币 +25"
            end,
        },
        {
            label = "里程碑达标",
            variant = "gold",
            fn = function()
                for gy = -2, 2 do
                    for gx = -2, 2 do
                        if State.TileCount() >= 16 then break end
                        local k = Build.Key(gx, gy)
                        if not State.data.raft.tiles[k] then
                            State.data.raft.tiles[k] = {
                                gx = gx, gy = gy,
                                hp = Config.Raft.tileMaxHp, maxHp = Config.Raft.tileMaxHp,
                            }
                        end
                    end
                end
                for i = 1, 4 do
                    local f = Config.Fish[i]
                    if f then State.data.codex.fish[f.id] = true end
                end
                State.data.raft.vehicle = math.max(State.data.raft.vehicle or 1, 3)
                State.data.questStats.orders = math.max(State.data.questStats.orders or 0, 5)
                State.Emit("raft")
                State.CheckQuest()
                return "四项长期里程碑已预达标"
            end,
        },
        {
            label = "模拟濒死",
            variant = "red",
            fn = function()
                State.godMode = false
                State.data.hp = 8
                State.data.water = 5
                State.data.food = 5
                State.data.dead = false
                State.Emit("stats")
                return "已设为低血饥渴濒死态"
            end,
        },
        {
            label = "触发倒地",
            variant = "red",
            fn = function(ctx)
                State.godMode = false
                State.data.hp = 0
                State.data.dead = true
                if ctx.closePopup then ctx.closePopup() end
                State.Emit("dead")
                return "已触发倒地复活弹窗"
            end,
        },
    },
    -- 5. 存档与边界
    {
        {
            label = "立即存档",
            variant = "gold",
            fn = function()
                Save.ManualSave()
                return "已触发本地+云端保存"
            end,
        },
        {
            label = "模拟云失败",
            variant = "red",
            fn = function(ctx)
                if ctx.closePopup then ctx.closePopup() end
                State.Emit("cloudFail")
                return "已弹出云读取失败弹窗"
            end,
        },
        {
            label = "清广告次数",
            variant = "wood",
            fn = function()
                State.data.adLimits = {
                    day = State.data.dayNight.day or 1,
                    revive = 0, doubleSalvage = 0, ripenCrop = 0, refreshShop = 0,
                }
                return "广告今日已用次数已清零"
            end,
        },
        {
            label = "广告次拉满",
            variant = "wood",
            fn = function()
                State.data.adLimits = {
                    day = State.data.dayNight.day or 1,
                    revive = 99, doubleSalvage = 99, ripenCrop = 99, refreshShop = 99,
                }
                return "各广告位次数已达上限"
            end,
        },
        {
            label = "摸猫刷好感",
            variant = "wood",
            fn = function()
                State.data.cat.lastPetAt = 0
                local _, res = Island.PetCat()
                return "橘猫好感提升：" .. tostring(res)
            end,
        },
        {
            label = "打开状态窗",
            variant = "wood",
            fn = function(ctx)
                if ctx.openPopup then ctx.openPopup("status") end
                return "已打开角色状态窗"
            end,
        },
        {
            label = "测试公告点",
            variant = "wood",
            fn = function(ctx)
                Prefs.Set("seenUpdateNoteId", "")
                if ctx.refreshAll then ctx.refreshAll() end
                return "已重置更新公告未读红点"
            end,
        },
        {
            label = function() return Prefs.data.casualMode and "休闲:开" or "休闲:关" end,
            variant = "wood",
            fn = function()
                Prefs.Set("casualMode", not Prefs.data.casualMode)
                return Prefs.data.casualMode and "已开启休闲模式" or "已切回标准模式"
            end,
        },
        {
            label = "清档重开",
            variant = "red",
            fn = function(ctx)
                DevConsole.timeScale = 1
                State.godMode = false
                Dive.active = false
                Save.ResetAll()
                World.Init()
                DayNight.SnapWeather()
                if ctx.closePopup then ctx.closePopup() end
                return "已直接清空存档并重置世界"
            end,
        },
        {
            label = "关闭控制台",
            variant = "gold",
            fn = function(ctx)
                if ctx.closePopup then ctx.closePopup() end
                return nil
            end,
        },
    },
    -- 6. P1 新机制快测（冷热/潮湿/反胃/海图/藏宝/装备/种子/炖锅/升船）
    {
        {
            label = "模拟中暑",
            variant = "red",
            fn = function()
                State.data.dayNight.day = math.max(2, State.data.dayNight.day or 1)
                State.data.temp = 39.5
                State.Emit("stats")
                return "体温设为 39.5°C（中暑态）"
            end,
        },
        {
            label = "模拟失温",
            variant = "wood",
            fn = function()
                State.data.dayNight.day = math.max(2, State.data.dayNight.day or 1)
                State.data.temp = 10.5
                State.Emit("stats")
                return "体温设为 10.5°C（寒冷态）"
            end,
        },
        {
            label = "模拟潮湿",
            variant = "wood",
            fn = function()
                State.data.dayNight.day = math.max(2, State.data.dayNight.day or 1)
                State.data.wet = 85
                State.Emit("stats")
                return "潮湿度设为 85%（湿冷态）"
            end,
        },
        {
            label = "模拟反胃",
            variant = "red",
            fn = function()
                State.data.sickTimer = 45
                State.Emit("stats")
                return "反胃状态持续 45 秒"
            end,
        },
        {
            label = "全开海图",
            variant = "gold",
            fn = function()
                State.data.island.discovered = State.data.island.discovered or {}
                for _, I in ipairs(Config.World.islands or {}) do
                    State.data.island.discovered[I.id] = true
                end
                State.data.world.lighthouses = State.data.world.lighthouses or {}
                for _, lh in ipairs(Config.World.lighthouses or {}) do
                    State.data.world.lighthouses[lh.id] = true
                end
                World.UseRadioBeacon()
                return "已全开9岛海图并点亮6灯塔"
            end,
        },
        {
            label = "传火山岛",
            variant = "red",
            fn = function(ctx)
                if ctx.closePopup then ctx.closePopup() end
                World.mode = "ocean"
                World.raft.x, World.raft.y = 780, -640
                World.cam.x, World.cam.y = 780, -640
                World.TrackExploration()
                return "已传送至黑曜火山海域"
            end,
        },
        {
            label = "传冰川极光",
            variant = "wood",
            fn = function(ctx)
                if ctx.closePopup then ctx.closePopup() end
                World.mode = "ocean"
                State.data.dayNight.time = 0.82
                World.raft.x, World.raft.y = -720, 640
                World.cam.x, World.cam.y = -720, 640
                World.TrackExploration()
                return "已传送至夜幕极光冰川海"
            end,
        },
        {
            label = "赐全装备",
            variant = "wood",
            fn = function()
                for _, id in ipairs({ "equip_straw_hat", "equip_raincoat", "equip_wool_coat", "equip_diving_cap", "equip_coral_charm", "equip_thermal_suit", "ghost_lantern", "icebreaker_kit", "telescope", "radio_beacon", "harpoon_steel", "shovel" }) do
                    EnsureMinimumInv(id, 1)
                end
                EnsureMinimumInv("herbal_tea", 3)
                EnsureMinimumInv("obsidian", 5)
                EnsureMinimumInv("ice_crystal", 5)
                return "已发齐极地热衣/幽灵灯与电台"
            end,
        },
        {
            label = "轮换四季",
            variant = "wood",
            fn = function()
                local cur = (State.data.dayNight.seasonOverride or 1)
                local nxt = (cur % 4) + 1
                State.data.dayNight.seasonOverride = nxt
                return "切换季节为：" .. (Config.Seasons[nxt] and Config.Seasons[nxt].full or nxt)
            end,
        },
        {
            label = "深渊潜沉船",
            variant = "gold",
            fn = function(ctx)
                if ctx.closePopup then ctx.closePopup() end
                State.data.wrecks.cooldowns["12"] = 0
                World.EnterDive(12, true)
                return "已潜入极渊幽灵旗舰沉船"
            end,
        },
    },
}

local function FormatStatusSummary()
    local uid = AdminAccess.GetCurrentUserId() or "本地"
    local d = State.data
    return string.format("UID:%s · Lv%d · %d金 · D%d · %dx",
        uid, d.level or 1, State.Count("coin"), d.dayNight.day or 1, DevConsole.GetTimeScale())
end

local function RefreshView()
    if ui_.infoLbl then ui_.infoLbl:SetText(FormatStatusSummary()) end
    local list = ACTIONS[ui_.tabIdx] or ACTIONS[1]
    for i = 1, TAB_SLOTS do
        local s = ui_.slots[i]
        local item = list[i]
        if s and item then
            local lbl = type(item.label) == "function" and item.label() or item.label
            local preset = (item.variant == "gold") and "btn_gold"
                or (item.variant == "red") and "btn_red" or "btn_wood"
            s.btn:SetText(lbl)
            s.btn:SetPreset(preset)
        end
    end
end

function DevConsole.Exec(tabIdx, slotIdx)
    if not AdminAccess.IsAdmin() then return false, "denied" end
    local list = ACTIONS[tabIdx]
    local item = list and list[slotIdx]
    if not item or not item.fn then return false, "invalid" end
    local ok, msg = pcall(item.fn, ui_.ctx or {})
    if not ok then
        if ui_.msgLbl then ui_.msgLbl:SetText("执行异常：" .. tostring(msg)) end
        return false, msg
    end
    RefreshView()
    if ui_.ctx and ui_.ctx.refreshAll then pcall(ui_.ctx.refreshAll) end
    if msg and msg ~= "" then
        if ui_.msgLbl then ui_.msgLbl:SetText(msg) end
        if ui_.ctx and ui_.ctx.toast then ui_.ctx.toast(msg, "info") end
    end
    return true, msg
end

function DevConsole.BuildOverlay(ctx)
    if not AdminAccess.IsAdmin() then return nil end
    ui_.ctx = ctx or {}
    ui_.tabIdx = 1

    local uc = Config.UIColor
    local titleLbl = UI.Label({
        text = "调试控制台",
        fontSize = 18,
        fontColor = uc.text,
        fontWeight = "bold",
        textStroke = { width = 2, color = uc.stroke },
        textAlign = "center",
        pointerEvents = "none",
    })
    local ribbon = UI.Panel({
        width = 180, height = 38, flexShrink = 0, alignSelf = "center",
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        children = { UIKit.NineSlice({ preset = "ribbon_title" }), titleLbl },
    })
    local closeBtn = UI.Panel({
        position = "absolute", top = 8, right = 8, width = 34, height = 34,
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        onClick = function(_, e)
            if e and e.StopPropagation then e:StopPropagation() end
            Audio.Play("click")
            if ui_.ctx and ui_.ctx.closePopup then ui_.ctx.closePopup() end
        end,
        children = { UIKit.NineSlice({ preset = "close_btn", fit = true }) },
    })

    ui_.infoLbl = UI.Label({
        text = "",
        fontSize = 10,
        fontColor = uc.ink,
        fontWeight = "bold",
        textAlign = "center",
        whiteSpace = "nowrap",
        width = "100%",
        height = 18,
        overflow = "hidden",
    })
    ui_.msgLbl = UI.Label({
        text = "仅管理员账号可用 · 点击即刻生效",
        fontSize = 11,
        fontColor = uc.inkDim,
        textAlign = "center",
        whiteSpace = "nowrap",
        width = "100%",
        height = 20,
        overflow = "hidden",
    })

    ui_.tabBar = UIKit.TabBar(TABS, function(idx)
        ui_.tabIdx = idx
        ui_.tabBar:SetActive(idx)
        Audio.Play("click")
        RefreshView()
    end, 34)

    ui_.slots = {}
    local rows = {}
    for r = 1, 5 do
        local rowKids = {}
        for c = 1, 2 do
            local slotIdx = (r - 1) * 2 + c
            local btn = UIKit.Button({
                text = "",
                variant = "wood",
                flexGrow = 1,
                flexBasis = 0,
                height = 38,
                fontSize = 13,
                paddingHorizontal = 6,
                onClick = function()
                    Audio.Play("click")
                    DevConsole.Exec(ui_.tabIdx, slotIdx)
                end,
            })
            ui_.slots[slotIdx] = { btn = btn }
            rowKids[#rowKids + 1] = btn
        end
        rows[#rows + 1] = UI.Panel({
            width = "100%", height = 38, flexShrink = 0,
            flexDirection = "row", gap = 8, children = rowKids,
        })
    end
    local gridBox = UI.Panel({
        width = "100%", flexShrink = 0,
        flexDirection = "column", gap = 8, children = rows,
    })

    local card = UI.Panel({
        width = Config.UI.popupWidth, maxWidth = 420, height = 434,
        paddingHorizontal = 22, paddingTop = 18, paddingBottom = 18,
        flexDirection = "column", alignItems = "stretch", gap = 6,
        onClick = function(_, e)
            if e and e.StopPropagation then e:StopPropagation() end
        end,
        children = {
            UIKit.NineSlice({ preset = "panel_bamboo" }),
            ribbon,
            ui_.infoLbl,
            ui_.tabBar,
            UIKit.Divider(),
            gridBox,
            ui_.msgLbl,
            closeBtn,
        },
    })
    local overlay = UI.Panel({
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = uc.overlay,
        flexDirection = "column", alignItems = "center", justifyContent = "center",
        onClick = function()
            if ui_.ctx and ui_.ctx.closePopup then ui_.ctx.closePopup() end
        end,
        children = { card },
    })
    overlay:Hide()
    RefreshView()

    ui_.card = card
    ui_.overlay = overlay
    return {
        name = "devConsole",
        overlay = overlay,
        card = card,
        titleLbl = titleLbl,
        onOpen = RefreshView,
    }
end

return DevConsole
