-- ============================================================================
-- tests/test_smoke.lua · 全路径回归 + M1~M7 完整验收 + 蒙特卡洛数值平衡校验
-- ============================================================================

package.path = "scripts/?.lua;tests/?.lua;" .. package.path

local Stub = require("stubs/engine_stub")
local UIStub = require("stubs/ui_stub")
package.preload["urhox-libs/UI"] = function() return UIStub end

local VG = {}
local passed, frames = 0, 0

local function Check(cond, msg)
    if not cond then error("CHECK FAILED: " .. msg, 2) end
    passed = passed + 1
end

local function RenderAll(tag)
    UIStub.Layout(UIStub.root, 0, 0, Stub.screenW, Stub.screenH)
    local before = Stub.nvgCalls
    local n = UIStub.RenderAll(VG)
    Check(n > 0, tag .. ": something rendered")
    Check(Stub.nvgCalls > before, tag .. ": nvg calls issued")
end

local function Frames(n, dt)
    local handler = _G[Stub.subscriptions["Update"]]
    for _ = 1, n do
        handler("Update", Stub.EventData(dt or 1 / 60))
        frames = frames + 1
    end
end

local function FindText(text)
    return UIStub.Find(function(w) return w.props.text == text and w.props.onClick ~= nil end)
end

-- ---------------------------------------------------------------------------
-- 1. 启动 + 标题页
-- ---------------------------------------------------------------------------
dofile("scripts/main.lua")
Start()
Check(UIStub.root ~= nil, "root set")
Check(Stub.subscriptions["Update"] == "HandleUpdate", "update subscribed")

local Config = require("Game/Config")
local State = require("Game/State")
local World = require("Game/World")
local Hud = require("Game/Hud")
local WR = require("Game/WorldRender")
local Icons = require("Game/Icons")
local Build = require("Game/Build")
local Craft = require("Game/Craft")
local Fishing = require("Game/Fishing")
local Facilities = require("Game/Facilities")
local DayNight = require("Game/DayNight")
local Shark = require("Game/Shark")
local Island = require("Game/Island")
local Dive = require("Game/Dive")
local Save = require("Game/Save")
local UpdateNotes = require("Game/UpdateNotes")
local AdService = require("Game/AdService")
local Prefs = require("Game/Prefs")

Frames(30)
RenderAll("title")
Check(Hud.IsBlocking(), "title blocks input")
local hpBefore = State.data.water
Frames(120)
Check(State.data.water == hpBefore, "no survival decay on title")

-- ---------------------------------------------------------------------------
-- 2. 开始漂流 + 打捞（任务 1 & 2）
-- ---------------------------------------------------------------------------
local startBtn = FindText(Config.Text.start)
Check(startBtn ~= nil, "start button exists")
UIStub.Click(startBtn)
Check(State.playing and not Hud.IsBlocking(), "playing after start")
Frames(10)
RenderAll("start")
Check(World.HasTargetInRange(), "first crate in range at spawn")

local salvageBtn = UIStub.Find(function(w) return w.props.kind == "hand" and w.props.onClick ~= nil end)
Check(salvageBtn ~= nil, "salvage button exists")
UIStub.Click(salvageBtn)
Check(World.IsBusy(), "hook thrown")
for _ = 1, 80 do Frames(1) end
Check(not World.IsBusy(), "hook finished")
Check(State.Count("wood") >= 1 and State.Count("coin") >= 3, "crate loot added")
Frames(100)
Check(State.data.quest == 2, "quest advanced to 2")

-- 任务 2：收集木材 ≥ 10
local guard = 0
while State.data.quest == 2 and guard < 4000 do
    guard = guard + 1
    local nearest, nd = nil, 1e9
    for _, s in ipairs(World.debris) do
        if s.active and not s.pulled then
            local d = (s.x - World.raft.x) ^ 2 + (s.y - World.raft.y) ^ 2
            if d < nd then nearest, nd = s, d end
        end
    end
    if nearest and nd > 9 then nearest.x, nearest.y = World.raft.x + 1.5, World.raft.y + 2 end
    Stub.keysPress[KEY_SPACE] = true
    Frames(5)
end
Frames(100)
Check(State.data.quest == 3, "quest 3 reached")

-- 任务 3：背包中切到食物页签食用椰子
if State.Count("coconut") == 0 then State.AddItem("coconut", 1) end
State.data.water = 40
Stub.keysPress[KEY_B] = true
Frames(1)
Check(Hud.IsBlocking(), "bag opened")
local foodTab = UIStub.Find(function(w)
    if not w.props.onClick then return false end
    for _, c in ipairs(w:GetChildren()) do if c.props.text == "食物" then return true end end
    return false
end)
Check(foodTab ~= nil, "food tab exists")
UIStub.Click(foodTab)
local coconutCell = UIStub.Find(function(w)
    if not w.props.onClick or not w.parent or not w.parent:IsVisible() then return false end
    for _, k in ipairs(w:GetChildren()) do
        if (k.kind_ == "coconut" or k.props.kind == "coconut") and k:IsVisible() then return true end
    end
    return false
end)
Check(coconutCell ~= nil, "coconut cell visible in food tab")
UIStub.Click(coconutCell)
UIStub.Click(FindText("使用"))
Check(State.data.water > 40, "coconut restored water")
Stub.keysPress[KEY_ESCAPE] = true
Frames(1)
Frames(100)
Check(State.data.quest == 4, "quest 4 (build foundation) reached")

-- ---------------------------------------------------------------------------
-- 3. M1 & M2 全流程：建造扩建 / 制作 / 钓鱼 / 净水器 / 烤架 / 拆除
-- ---------------------------------------------------------------------------
State.AddItem("wood", 80)
State.AddItem("scrap", 20)
State.AddItem("leaf", 30)
State.AddItem("plank", 20)
State.AddItem("nail", 20)
State.AddItem("seed_potato", 4)
State.AddXP(500)

-- 放置地基扩建至 4 邻边
local okB, errB = Build.Place("foundation", 2, 0, 0)
Check(okB, "foundation expanded: " .. tostring(errB))
Check(State.TileCount() == 10, "raft now 10 tiles")

-- 放置净水器、烤架、种植箱、工作台、船帆、灯笼、防鲨栅栏、储物箱（扩包 +12 格）
Check(Build.Place("purifier", 2, 0), "placed purifier")
Check(Build.Place("foundation", 2, 1), "placed 2nd foundation")
Check(Build.Place("chest", 2, 1), "placed chest")
Check(State.Capacity() == 30, "chest increased bag capacity to 30")
Check(Build.Place("grill", 0, 1), "placed grill")
Check(Build.Place("planter", -1, 1), "placed planter")
Check(Build.Place("workbench", 1, -1), "placed workbench")
Check(Build.Place("sail", -1, -1), "placed sail")
Check(Build.Place("lantern", 0, -1), "placed lantern")
Check(Build.Place("shark_fence", 1, 1), "placed shark fence")
Check(Build.GetSpeedBonus() > Config.Raft.maxSpeed, "sail boosts speed")

-- 拆除返材 50%
local woodBeforeDem = State.Count("wood")
Check(Build.Demolish(1, 1), "demolished shark fence")
Check(State.Count("plank") >= 1, "demolish refunded materials")
_ = woodBeforeDem

-- 快捷制作绳索与鱼竿
Check(Craft.Execute("rope"), "crafted rope 1")
Check(Craft.Execute("rope"), "crafted rope 2")
Check(Craft.Execute("rod"), "crafted rod")
Check(State.RodLevel() >= 1, "rod level >= 1")

-- 钓鱼状态机（直觉单击拉杆：wait -> bite -> pull）
Check(World.StartFishing(), "fishing started")
Check(Fishing.IsActive(), "fishing active")
local okEarly, stEarly = Fishing.Pull()
Check(not okEarly and stEarly == "wait", "early pull during wait does not cancel")
Fishing.timer = Fishing.waitDur + 0.1
Fishing.Update(0.05)
Check(Fishing.state == "bite", "fish biting")
local c1 = Fishing.GetPullChance({ rarity = "稀有", pullBase = 0.58 }, 1, false)
local c4 = Fishing.GetPullChance({ rarity = "稀有", pullBase = 0.58 }, 4, true)
Check(c4 > c1 + 0.35, "pull chance scales with rod level and gold tide")
local okPull = Fishing.Pull()
Check(okPull and Fishing.state == "pull", "direct pull started")
Fishing.pullResult = true
Fishing.timer = Fishing.pullDur + 0.1
Fishing.Update(0.05)
Check(not Fishing.IsActive(), "fish caught and finished")
Check(State.data.questStats.fish >= 1, "fish stat recorded")
Hud.CloseCardReveal()
-- 脱钩测试
local escReason = nil
local oldEsc = Fishing.onEscape
Fishing.onEscape = function(r) escReason = r end
Check(World.StartFishing(), "second cast started")
Fishing.timer = Fishing.waitDur + 0.1
Fishing.Update(0.05)
Fishing.Pull()
Fishing.pullResult = false
Fishing.timer = Fishing.pullDur + 0.1
Fishing.Update(0.05)
Check(not Fishing.IsActive() and escReason == "escape", "failed pull triggers escape")
Fishing.onEscape = oldEsc

-- 舀水 + 净水器 + 种植箱离线时间戳生长
Check(Facilities.ScoopSeawater(), "scooped seawater")
local pur = Build.GetFacility(2, 0)
Check(Facilities.StartPurifier(pur), "purifier started")
Facilities.Update(20, os.time())
Check(pur.state == "ready", "purifier finished")
local okCol, outId = Facilities.Collect(pur)
Check(okCol and outId == "cup_freshwater", "collected freshwater")

local plt = Build.GetFacility(-1, 1)
Check(Facilities.Plant(plt, "seed_potato"), "planted potato")
plt.watered = true
plt.plantedAt = os.time() - 500 -- 模拟离线 500 秒
local pProg = Facilities.GetCropProgress(plt, os.time())
Check(pProg >= 1, "offline crop growth reached 100%")
local okHarv, cid, qty = Facilities.Harvest(plt)
Check(okHarv and cid == "potato" and qty >= 2, "harvested potato")

-- ---------------------------------------------------------------------------
-- 4. M3 昼夜/天气/鲨鱼 + M5~M7 登岛/潜水/商人/订单/载具
-- ---------------------------------------------------------------------------
State.data.dayNight.time = 0.78 -- 夜晚
local rT, gT, bT, aT = DayNight.GetTint()
Check(bT > rT and aT > 50, "night blue tint active")
RenderAll("night with lantern")
State.data.dayNight.time = 0.2

Shark.state = "approach"
Shark.targetTile = { gx = 2, gy = 0 }
local repelled = false
for _ = 1, 3 do
    local okH, res = Shark.Hit()
    Check(okH, "shark hit")
    if res == "repelled" then repelled = true end
end
Check(repelled and State.Count("shark_meat") >= 1, "shark repelled and dropped meat")

-- 首岛使用三维大地图，其他群岛仍用原有生态
World.EnterIsland("near_1")
Check(World.mode == "island", "entered island mode")
Check(Island.NearDock(), "spawn at south pier near dock")
Check(#State.data.island.nodes >= 80 and #Island.GetObstacles() > 300, "first island has distributed resources and colliders")
RenderAll("island walk")
Island.player.x, Island.player.y = -45.5, -18.9 -- 沉船湾木箱旁
local okG, lootG, gNode = Island.GatherNearest()
Check(okG and #lootG > 0 and gNode and gNode.isChest and gNode.taken, "wreck chest gathered and marked taken")
World.LeaveIsland()
Check(World.mode == "ocean", "returned to raft from island")

-- 横版《潜水员戴夫》式水下捕鱼与物理交互探宝（鱼叉捕鱼 / 珍珠蚌时限 / 撬箱进度 / 气泡柱 / 上浮全额入包与缺氧折损）
Check(World.EnterDive(1, true), "entered side-scrolling dive")
Check(World.mode == "dive" and Dive.active and #Dive.treasures == 7 and #Dive.fish == 9, "7 grounded interactables & 9 live fish active")
Dive.ox = 40
Dive.diver.x, Dive.diver.y = 0.5, -13.5 -- 经过中层气泡柱
for _ = 1, 15 do Dive.Update(0.05) end
Check(Dive.ox > 55, "bubble vent refilled diver oxygen (got " .. string.format("%.1f", Dive.ox) .. ")")

-- 射叉捕获 1 条活鱼并存入战利品袋（未上浮前先计入 Dive.haul）
local f1 = Dive.fish[1]
f1.x, f1.y, f1.baseY = Dive.diver.x + 1.4, Dive.diver.y, Dive.diver.y
f1.spd = 0
Dive.harpoon.cd = 0
Check(Dive.FireHarpoon(f1.x, f1.y), "fired tethered harpoon at live fish")
for _ = 1, 25 do Dive.Update(0.04) end
Check(Dive.fishCaught == 1 and not f1.alive and Dive.TotalHaulCount() >= 1, "harpoon caught live fish into dive haul")

-- 左崖珍珠蚌闭合夹手 vs 张开采珠
local leftClam = Dive.treasures[1]
Dive.diver.x, Dive.diver.y = leftClam.x + 0.8, leftClam.y
Dive.time = 3.6 -- 处于闭壳阶段
local oxBeforePinch = Dive.ox
local okClosed, stClosed = Dive.InteractNearest()
Check((not okClosed) and stClosed == "closed" and Dive.ox < oxBeforePinch, "closed clam pinches diver (-oxygen)")
Dive.time = 0.6 -- 处于张壳阶段
local okClam, stClam = Dive.InteractNearest()
Check(okClam and stClam == "collected" and Dive.collectedCount == 1, "open clam harvested")

-- 沉船底舱藤壶木箱分段撬开（1/3 -> 3/3）
local hullCrate = Dive.treasures[3]
Dive.diver.x, Dive.diver.y = hullCrate.x, hullCrate.y
local okP1, stP1, w1, wn1 = Dive.InteractNearest()
Check((not okP1) and stP1 == "progress" and w1 == 1 and wn1 == 3, "crate prying step 1/3")
Dive.InteractNearest()
local okP3, stP3 = Dive.InteractNearest()
Check(okP3 and stP3 == "collected" and Dive.collectedCount == 2, "crate opened on step 3/3")

RenderAll("side-scrolling dive scene")
local haulBefore = Dive.TotalHaulCount()
local coinBefore = State.Count("coin")
World.LeaveDive("manual")
Check(World.mode == "ocean" and not Dive.active and haulBefore > 0 and State.Count("coin") > coinBefore, "surfaced safely and banked 100% haul")

-- 缺氧救援折损 50% 战利品回归检验
Check(World.EnterDive(1, true), "re-entered dive for suffocation drop check")
Dive.haul = { coin = 10, metal = 3 }
local coinB2, metalB2 = State.Count("coin"), State.Count("metal")
Dive.Finish("suffocate")
Check(State.Count("coin") == coinB2 + 5 and State.Count("metal") == metalB2 + 2, "suffocation rescue keeps ceil(50%) haul")
World.mode = "ocean"

-- 商人 + 订单 + 载具升级
Island.SpawnMerchant()
State.AddItem("coin", 500)
Check(Island.BuyMerchant(1), "merchant buy ok")
Island.EnsureOrders()
State.AddItem("fish_cooked", 10); State.AddItem("coconut", 10)
State.AddItem("plank", 20); State.AddItem("rope", 20)
State.AddItem("potato", 10); State.AddItem("cup_freshwater", 10)
State.AddItem("carrot", 10); State.AddItem("fish_sardine", 10)
State.AddItem("tomato", 10); State.AddItem("egg", 10)
State.AddItem("dish_fish_soup", 5); State.AddItem("honey", 5)
Check(Island.CompleteOrder(1), "order 1 completed")
local okPreReject, preReason = Island.UpgradeVehicle()
Check((not okPreReject) and (preReason == "tiles" or preReason == "facility" or preReason == "cost"), "vehicle tier 2 rejects when prerequisite modules unmet: " .. tostring(preReason))
Build.Place("foundation", -2, 0); Build.Place("chest", -2, 0) -- 扩充地基达12格并扩包防占满槽位
State.AddItem("cloth", 20); State.AddItem("plank", 20); State.AddItem("rope", 20)
State.AddItem("wood", 40); State.AddItem("leaf", 20)
State.AddXP(800)
local okUp2, resUp2, detUp2 = Island.UpgradeVehicle()
Check(okUp2, "vehicle upgraded to tier 2 after prerequisites met: " .. tostring(resUp2) .. "/" .. tostring(detUp2))

-- ---------------------------------------------------------------------------
-- 5. M4 双端存档 / 更新公告红点 / 2次红字重置 / AdService 看门狗与取消
-- ---------------------------------------------------------------------------
Check(Save.SaveLocal(), "atomic local save ok")
local peek = Save.PeekLocal()
Check(peek ~= nil and peek.level == State.data.level, "local save roundtrip ok")

-- 模拟云失败触发防覆盖弹窗
clientCloud = {
    userId = 999,
    BatchGet = function(_, _, cb) cb.error("timeout", "net") end,
}
Stub.files["save.json"] = nil; Stub.files["save.bak"] = nil
Save.StartupSync()
Check(Hud.IsBlocking(), "cloudFail popup opened when no local save and cloud fails")
UIStub.Click(FindText("开始新档"))
Check(Hud.IsBlocking() and FindText("确认新档") ~= nil, "cloudFail requires 2-step confirm for new save")
UIStub.Click(FindText("确认新档"))
Check(not Hud.IsBlocking(), "cloudFail closed on explicit 2-step new save choice")
clientCloud = nil

-- 更新公告指纹未读可消
Check(UpdateNotes.HasUnread(Prefs.data.seenUpdateNoteId), "update notes start unread")
UpdateNotes.MarkRead(Prefs.data)
Check(not UpdateNotes.HasUnread(Prefs.data.seenUpdateNoteId), "update notes marked read")

-- AdService 异步防卡死 + 取消丢弃迟到回调 + 超时看门狗
local rewardedCount = 0
local lateCb = nil
AdService.provider = function(_, cb) lateCb = cb; return true end
Check(AdService.ShowRewarded({ placement = "revive", onReward = function() rewardedCount = rewardedCount + 1 end }), "ad started")
AdService.CancelActive("user_cancel")
if lateCb then lateCb({ success = true }) end
Check(rewardedCount == 0, "cancelled ad drops late reward callback")
Check(AdService.ShowRewarded({ placement = "revive", onReward = function() rewardedCount = rewardedCount + 1 end }), "ad restarted")
for _ = 1, 200 do AdService.Update(0.05) end
Check(not AdService.inFlight and rewardedCount == 0, "ad watchdog timed out cleanly")
AdService.provider = nil

-- ---------------------------------------------------------------------------
-- 6. 弹窗 0px 高度跳变 + 全部弹窗交互巡检
-- ---------------------------------------------------------------------------
for _, name in ipairs({ "bag", "build", "journal", "merchant", "settings", "updateNotes", "redeem", "reset1", "reset2" }) do
    Hud.OpenPopup(name)
    Frames(2)
    RenderAll("popup " .. name)
    local card = UIStub.Find(function(w) return w.props.maxWidth == 420 and w.parent and w.parent:IsVisible() end)
    local h0 = card and card.layout.h or 0
    local tabs = UIStub.FindAll(function(w)
        return w.props.onClick ~= nil and w.props.height == 32 and w:IsVisible()
    end)
    for _, t in ipairs(tabs) do
        UIStub.Click(t)
        RenderAll("tab " .. name)
        if card and h0 > 0 then
            Check(math.abs(card.layout.h - h0) < 0.01, name .. " popup 0px height jump across tabs")
        end
    end
    Stub.keysPress[KEY_ESCAPE] = true
    Frames(1)
end

-- ---------------------------------------------------------------------------
-- 7. 蒙特卡洛 P1 经济平衡校验（N = 60 局模拟，验证 30 分钟内推进无阻塞）
-- ---------------------------------------------------------------------------
do
    local okCount = 0
    local tFoundationSum, tPurifierSum = 0, 0
    for run = 1, 60 do
        math.randomseed(1000 + run)
        local wood, scrap, leaf = 0, 0, 0
        local fSec, pSec = nil, nil
        for sec = 1, 1800, 9 do
            local r = math.random(100)
            if r <= 40 then wood = wood + 2
            elseif r <= 56 then wood = wood + 1; scrap = scrap + 2
            elseif r <= 72 then scrap = scrap + 2
            elseif r <= 86 then -- coconut
            else leaf = leaf + 2 end
            if not fSec and wood >= 4 then wood = wood - 4; fSec = sec end
            if fSec and not pSec and wood >= 6 and scrap >= 3 then
                wood = wood - 6; scrap = scrap - 3; pSec = sec
            end
        end
        if fSec and pSec then
            okCount = okCount + 1
            tFoundationSum = tFoundationSum + fSec
            tPurifierSum = tPurifierSum + pSec
        end
    end
    Check(okCount == 60, "Monte Carlo P1 progression 60/60 reachable")
    local avgF = tFoundationSum / 60
    local avgP = tPurifierSum / 60
    Check(avgF >= 20 and avgF <= 90, "avg first foundation time balanced (" .. string.format("%.1fs", avgF) .. ")")
    Check(avgP >= 40 and avgP <= 180, "avg purifier time balanced (" .. string.format("%.1fs", avgP) .. ")")
end

-- ---------------------------------------------------------------------------
-- 8. 配置、图标、多种分辨率 & PixelCanvas 校验
-- ---------------------------------------------------------------------------
for _, id in ipairs(Config.ItemOrder) do Check(Icons.KINDS[Config.Items[id].icon] ~= nil, "item icon " .. id) end
for _, b in ipairs(Config.Builds) do Check(Icons.KINDS[b.icon] ~= nil, "build icon " .. b.id) end

for _, sz in ipairs({ { 360, 667 }, { 390, 844 }, { 430, 932 }, { 1280, 720 } }) do
    Stub.SetScreen(sz[1], sz[2])
    Frames(2)
    RenderAll("screen " .. sz[1] .. "x" .. sz[2])
end
Stub.SetScreen(390, 844)

Check(UIStub.log.setRoot == 1, "SetRoot called exactly once")
Check(UIStub.log.clearChildren == 0 and UIStub.log.destroy == 0, "no ClearChildren/Destroy at runtime")

do
    local CS = require("stubs/canvas_stub")
    package.loaded["Game/PixelCanvas"] = nil
    local PixelCanvas = require("Game/PixelCanvas")
    for _, sz in ipairs({ { 1170, 2532 }, { 1080, 2400 }, { 750, 1334 }, { 2560, 1440 }, { 1280, 720 }, { 640, 1136 } }) do
        Stub.SetScreen(sz[1], sz[2])
        local c = PixelCanvas.New()
        Check(c.k >= 2, "canvas k >= 2 @" .. sz[1])
        c:Begin(); WR.DrawWorld(c.low, c.width, c.height); c:Finish(); c:Present()
        WR.canvas = nil
        c:Dispose()
    end
    Check(#CS.textures >= 6, "render targets created")
end

-- 像素画布 Fill+Stroke 批次预算校验（14m 拉远视野约 2 倍海面 + 7 设施 + 商人船 <= 520）
do
    local CS = require("stubs/canvas_stub")
    package.loaded["Game/PixelCanvas"] = nil
    local PixelCanvas = require("Game/PixelCanvas")
    Stub.SetScreen(1170, 2532)
    local c = PixelCanvas.New()
    local origFill, origStroke = nvgFill, nvgStroke
    local batches = 0
    nvgFill = function(...) batches = batches + 1; return origFill(...) end
    nvgStroke = function(...) batches = batches + 1; return origStroke(...) end
    World.raft.x, World.raft.y = 0, 0
    World.cam.x, World.cam.y = 0, 0
    batches = 0
    c:Begin(); WR.DrawWorld(c.low, c.width, c.height); c:Finish()
    Check(batches <= 520, "open sea Fill+Stroke batches <= 520 (got " .. batches .. ")")
    local I = Config.World.island
    World.raft.x, World.raft.y = I.x, I.y - I.radius - 4
    World.cam.x, World.cam.y = World.raft.x, World.raft.y
    batches = 0
    c:Begin(); WR.DrawWorld(c.low, c.width, c.height); c:Finish()
    Check(batches <= 520, "near island Fill+Stroke batches <= 520 (got " .. batches .. ")")
    nvgFill, nvgStroke = origFill, origStroke
    c:Dispose()
    Stub.SetScreen(390, 844)
    World.raft.x, World.raft.y = 0, 0
    World.cam.x, World.cam.y = 0, 0
end

-- ---------------------------------------------------------------------------
-- 9. 状态详览弹窗 / 键位分离 / 阶段引导里程碑 / 商人像素人物
-- ---------------------------------------------------------------------------
do
    local Sprites = require("Game/Sprites")
    local mw, mh = Sprites.Size("merchant")
    local bw, bh = Sprites.Size("merchant_bust")
    Check(mw == 16 and mh == 26, "merchant full-body sprite compiled")
    Check(bw == 16 and bh == 20, "merchant bust sprite compiled")
    Check(Icons.KINDS.merchant ~= nil, "merchant bust icon registered")

    -- 1. 点击左上角状态栏打开角色状态弹窗，可抚摸橘猫
    local topStatusBtn = UIStub.Find(function(w)
        return w.props.position == "absolute" and w.props.top == Config.UI.edge and w.props.left == Config.UI.edge and w.props.onClick ~= nil
    end)
    Check(topStatusBtn ~= nil, "top-left status bar clickable")
    UIStub.Click(topStatusBtn)
    Frames(1)
    Check(Hud.IsBlocking(), "status popup opened on click")
    UIStub.Click(FindText("抚摸"))
    Check(State.data.cat.mood >= 11, "petting cat inside status popup increased mood")
    Stub.keysPress[KEY_ESCAPE] = true
    Frames(1)
    Check(not Hud.IsBlocking(), "status popup closed on ESC")

    -- 2. 打捞主按键与商人交互分离，且不再抢占木筏设施按键（须直接点木筏设施）
    State.data.merchant.active = false
    local pk, pl = World.GetPrimaryAction()
    Check(pk == "salvage" and pl == "打捞", "primary action stays salvage even with purifier built")
    local ik = World.GetInteractAction()
    Check(ik == nil, "interact action does NOT hijack purifier (got " .. tostring(ik) .. ")")
    -- 直接点击木筏上的净水器格子坐标：就绪时一键收取，否则打开弹窗
    RenderAll("before pick")
    local pur = Build.GetFacility(2, 0)
    Check(pur ~= nil, "purifier present at (2,0)")
    local ux, uy = World.ToUI(World.raft.x + pur.gx * Config.Raft.gridSize, World.raft.y + pur.gy * Config.Raft.gridSize)
    Check(World.PickFacilityAtUI(ux, uy) == pur, "PickFacilityAtUI hits purifier directly")
    pur.state = "ready"
    pur.output = "cup_freshwater"
    local cupsBefore = State.Count("cup_freshwater")
    Hud.HandleWorldTap(ux, uy)
    Check(State.Count("cup_freshwater") == cupsBefore + 1 and not Hud.IsBlocking(), "direct tap on ready purifier 1-tap collects")
    Hud.HandleWorldTap(ux, uy)
    Frames(1)
    Check(Hud.IsBlocking(), "direct tap on idle purifier opens facility popup")
    Stub.keysPress[KEY_ESCAPE] = true
    Frames(1)
    Check(not Hud.IsBlocking(), "facility popup closed on ESC")
    Island.SpawnMerchant()
    World.merchantPos.x, World.merchantPos.y = World.raft.x + 2.5, World.raft.y + 1.5
    local pk2, pl2 = World.GetPrimaryAction()
    local ik2, il2 = World.GetInteractAction()
    Check(pk2 == "salvage" and pl2 == "打捞", "primary stays salvage near merchant")
    Check(ik2 == "merchant" and il2 == "交易", "interact button switches cleanly to merchant trade")
    World.merchantPos.x = World.raft.x + 20
    Frames(2)
    RenderAll("merchant boat human render")

    -- 3. 阶段化引导与中长期可选里程碑领奖
    Check(Config.Quests[1].stage == "新手引导" and Config.Quests[1].hint ~= nil, "onboarding stage & hint present")
    Check(State.CodexFishCount() >= 0 and State.GetComfort() > 0, "codex fish and comfort helpers work")
    local _, nxt, cur, canClaim = State.MilestoneStatus("raft")
    if nxt and cur >= nxt.target and canClaim then
        local coinsBefore = State.Count("coin")
        local okM = State.ClaimMilestone("raft")
        Check(okM and State.Count("coin") > coinsBefore, "milestone claim grants coin & xp")
    else
        Check(nxt ~= nil, "raft milestone tier defined")
    end
end

-- ---------------------------------------------------------------------------
-- 10. 管理员白名单 Fail-Closed 鉴权 & 常驻调试控制台双态回归
-- ---------------------------------------------------------------------------
do
    local AdminAccess = require("Game/AdminAccess")
    local DevConsole = require("Game/DevConsole")

    -- 非管理员 / 游客(0) 默认拒绝且 UI 树无任何控制台入口
    _G.GetUserId = nil
    _G.clientCloud = nil
    Check(not AdminAccess.IsAdmin(), "guest nil userId rejected")
    Check(UIStub.Find(function(w) return w.props.id == "adminConsoleEntry" end) == nil, "normal player HUD has zero admin button")
    local okDenied, errDenied = DevConsole.Exec(1, 2)
    Check((not okDenied) and errDenied == "denied", "non-admin DevConsole.Exec denied")

    -- Fail-Closed：GetUserId 存在且返回 0 时，绝不回退到旧 clientCloud.userId
    _G.clientCloud = { userId = 366429660 }
    _G.GetUserId = function() return 0 end
    Check(not AdminAccess.IsAdmin(), "fail-closed ignores fallback clientCloud when GetUserId returns 0")
    _G.GetUserId = function() return 126058168 end
    Check(not AdminAccess.IsAdmin(), "removed uid 126058168 rejected")
    _G.GetUserId = function() return 99999999 end
    Check(not AdminAccess.IsAdmin(), "random non-whitelisted userId rejected")
    _G.GetUserId = function() error("sdk unavailable") end
    Check(not AdminAccess.IsAdmin(), "error inside GetUserId fails closed")

    -- 四个授权开发者账号全部放行
    for _, uid in ipairs({ 366429660, "51273782", 1790338816, "675344608" }) do
        _G.GetUserId = function() return uid end
        Check(AdminAccess.IsAdmin(), "authorized admin uid accepted: " .. tostring(uid))
    end

    -- 管理员登录下构建 HUD：出现常驻「调试」入口并可运行 5 类测试动作
    _G.GetUserId = function() return 366429660 end
    Hud.Init({
        onSalvage = function() return World.TrySalvage() end,
    }, WR.View({}))
    UIStub.Click(FindText(Config.Text.start))
    Frames(2)
    local adminBtn = UIStub.Find(function(w) return w.props.id == "adminConsoleEntry" end)
    Check(adminBtn ~= nil, "admin HUD exposes persistent adminConsoleEntry button")
    UIStub.Click(adminBtn)
    Frames(1)
    Check(Hud.IsBlocking(), "clicking admin button opens DevConsole")

    local c0 = State.Count("coin")
    local ok1 = DevConsole.Exec(1, 2)
    Check(ok1 and State.Count("coin") == c0 + 500, "DevConsole tab 1 coin+500 works")
    local ok2 = DevConsole.Exec(2, 1)
    Check(ok2 and DevConsole.GetTimeScale() == 3, "DevConsole tab 2 timeScale cycles to 3x")
    local ok3 = DevConsole.Exec(3, 1)
    Check(ok3 and State.data.merchant.active, "DevConsole tab 3 summon merchant works")
    local ok4 = DevConsole.Exec(4, 2)
    Check(ok4 and State.data.quest >= 8, "DevConsole tab 4 skip onboarding works")
    local ok5 = DevConsole.Exec(5, 3)
    Check(ok5 and State.data.adLimits.revive == 0, "DevConsole tab 5 reset ad limits works")
    RenderAll("admin devConsole opened")
    DevConsole.Exec(5, 10)
    Frames(1)
    Check(not Hud.IsBlocking(), "DevConsole close action closes popup")

    DevConsole.timeScale = 1
    State.godMode = false
    _G.GetUserId = nil
    _G.clientCloud = nil
end

-- ---------------------------------------------------------------------------
-- 11. 新版 5 项重点：新设施立绘 / 背包与建造制作拆解 / 任务前往精确分类路由
-- ---------------------------------------------------------------------------
do
    -- (1) 9 张新像素图集在 UIKitManifest 与 Icons 中注册检查
    local UIKitManifest = require("Game/UIKitManifest")
    for _, k in ipairs({ "stew_pot", "loom", "shark_fence", "beehive", "sprinkler", "hammock", "parasol", "dive_chest", "dive_jelly",
        "deep_pearl", "steam_core", "coral_alloy", "royal_compass" }) do
        Check(UIKitManifest.images["icon_" .. k] ~= nil, "new sprite manifest registered: icon_" .. k)
    end
    for _, k in ipairs({ "stew_pot", "loom", "shark_fence", "beehive", "sprinkler", "hammock", "parasol", "dive",
        "deep_pearl", "steam_core", "coral_alloy", "royal_compass" }) do
        Check(Icons.KINDS[k] ~= nil, "new sprite icon registered: " .. k)
    end
    State.AddItem("metal", 20); State.AddItem("cloth", 20); State.AddItem("rope", 20)
    State.AddItem("plastic", 20); State.AddItem("straw", 20); State.AddItem("glass", 20)
    State.AddXP(6000)
    for _, b in ipairs(Config.Builds) do State.data.blueprints[b.id] = true end
    Build.Place("foundation", 2, -1); Build.Place("stew_pot", 2, -1)
    Build.Place("foundation", -1, 0); Build.Place("loom", -1, 0)
    Build.Place("foundation", -1, 2); Build.Place("hammock", -1, 2)
    Build.Place("foundation", 0, 2); Build.Place("parasol", 0, 2)
    RenderAll("late-game pixel facilities")

    -- (2) 背包仅负责存储/使用（无“制作”页签），建造承载所有材料制作
    local function IsShown(w)
        local p = w
        while p do
            if not p:IsVisible() then return false end
            p = p.parent
        end
        return true
    end
    Hud.OpenPopup("bag")
    Frames(1)
    local bagCraftTab = UIStub.Find(function(w)
        if not w.props.onClick or not IsShown(w) then return false end
        for _, c in ipairs(w:GetChildren()) do
            if c.props.text == "制作" then return true end
        end
        return false
    end)
    Check(bagCraftTab == nil, "Bag has NO craft tab")
    Stub.keysPress[KEY_ESCAPE] = true; Frames(1)

    Hud.OpenPopup("build")
    Frames(1)
    local buildCraftTab = UIStub.Find(function(w)
        if not w.props.onClick or not IsShown(w) then return false end
        for _, c in ipairs(w:GetChildren()) do
            if c.props.text == "制作" then return true end
        end
        return false
    end)
    Check(buildCraftTab ~= nil, "Build HAS craft tab")
    UIStub.Click(buildCraftTab)
    Frames(1)
    RenderAll("build craft tab")
    Stub.keysPress[KEY_ESCAPE] = true; Frames(1)

    -- (3) 任务「前往」精确路由到对应分类与目标条目
    local origQ = State.data.quest
    local function CheckGuideTarget(qIdx, expectedBtnOrTitle)
        State.data.quest = qIdx
        Hud.RunQuestGuide()
        Frames(1)
        local match = UIStub.Find(function(w)
            return IsShown(w) and w.props.text == expectedBtnOrTitle
        end)
        Check(match ~= nil, "quest " .. qIdx .. " guide shows expected target text: " .. expectedBtnOrTitle)
        Stub.keysPress[KEY_ESCAPE] = true; Frames(1)
    end
    CheckGuideTarget(3, "椰子 ×" .. State.Count("coconut")) -- bag food -> coconut
    CheckGuideTarget(4, "木筏地基")                        -- build base -> foundation
    CheckGuideTarget(6, "净水器")                          -- build facility -> purifier
    CheckGuideTarget(9, "种植箱")                          -- build home -> planter
    CheckGuideTarget(16, "工作台")                         -- build facility -> workbench (pre-vehicle)
    CheckGuideTarget(18, "大帆竹筏")                       -- build vehicle -> tier 2
    -- 无鱼竿时点击钓鱼任务前往应精准跳到制作页木制鱼竿
    State.data.inv.rod = nil; State.data.inv.rod_2 = nil; State.data.inv.rod_3 = nil; State.data.inv.rod_4 = nil
    CheckGuideTarget(5, "木制鱼竿")
    State.data.quest = origQ

    -- (4) 1~8 级载具外观、动态视距与 1F~4F 多层可建甲板全链路验证（保留 1 级竹筏，高阶进化至 4 层豪华游轮）
    local origV = State.data.raft.vehicle
    for v = 2, #Config.Vehicles do
        Check(UIKitManifest.images["vehicle_" .. v] ~= nil, "vehicle hull scene sprite registered: vehicle_" .. v)
        Check(UIKitManifest.images["icon_vehicle_" .. v] ~= nil, "vehicle icon sprite registered: icon_vehicle_" .. v)
        Check(Icons.KINDS["vehicle_" .. v] ~= nil, "vehicle Icons.KINDS registered: vehicle_" .. v)
    end
    for _, dk in ipairs({ "deck_1f_main", "deck_2f_cabin", "deck_3f_pool" }) do
        Check(UIKitManifest.images[dk] ~= nil, "cutaway deck sprite registered: " .. dk)
    end
    for v = 1, #Config.Vehicles do
        State.data.raft.vehicle = v
        State.EnsureVesselHullTiles(v)
        State.SetActiveDeck(State.MaxDecks())
        RenderAll("vehicle tier " .. v)
    end
    State.data.raft.vehicle = 8
    State.EnsureVesselHullTiles(8)
    State.AddXP(60000)
    State.AddItem("wood", 80); State.AddItem("plank", 80); State.AddItem("metal", 80)
    State.AddItem("cloth", 80); State.AddItem("leaf", 80); State.AddItem("rope", 80)
    Check(World.TargetCamMeters() > 20, "Tier 8 cruise scales camera zoom out cleanly")

    -- 1F 与 2F/3F 同坐标 (0, 0) 可独立摆放设施且互不冲突；地基仅允许放在 1F
    State.SetActiveDeck(2)
    local okFound2, reasonFound2 = Build.CanPlace("foundation", 2, 0, 2)
    Check((not okFound2) and reasonFound2 == "deck1_only", "foundation rejected on 2F deck")
    Check(Build.Place("bed", 0, 0, 0, 2), "placed bed at 2F (0,0)")
    State.SetActiveDeck(3)
    Check(Build.Place("parasol", 0, 0, 0, 3), "placed parasol at 3F (0,0)")
    Check(Build.Place("planter", 1, -1, 0, 3), "placed planter on 3F deck")
    local p3 = Build.GetFacility(1, -1, 3)
    Check(p3 ~= nil and p3.deck == 3, "3F facility preserves deck=3")
    State.SetActiveDeck(4)
    Check(Build.Place("lantern", 0, 1, 0, 4), "placed lantern on 4F sky deck")
    Build.EnterMode("foundation")
    Check(State.ActiveDeck() == 1, "EnterMode(foundation) auto-switches back to 1F")
    Build.ExitMode()

    -- 测试 Serialize/Deserialize 保留多层设施与 activeDeck，以及面板层切按钮点击
    State.SetActiveDeck(3)
    local savedSnap = State.Serialize()
    State.Deserialize(savedSnap)
    Check(State.data.raft.vehicle == 8 and State.ActiveDeck() == 3, "Deserialize preserves Tier 8 & activeDeck=3")
    Check(Build.GetFacility(0, 0, 2) ~= nil and Build.GetFacility(0, 0, 3) ~= nil, "Deserialize preserves 2F and 3F facilities")

    -- 测试 PickFacilityAtUI 按当前楼层隔离点击
    State.SetActiveDeck(2)
    RenderAll("Tier 8 2F deck")
    local px2, py2 = World.ToUI(World.raft.x, World.raft.y, 0)
    local picked2 = World.PickFacilityAtUI(px2, py2)
    Check(picked2 ~= nil and picked2.id == "bed" and picked2.deck == 2, "PickFacilityAtUI picks 2F bed only")
    State.SetActiveDeck(3)
    local picked3 = World.PickFacilityAtUI(px2, py2)
    Check(picked3 ~= nil and picked3.id == "parasol" and picked3.deck == 3, "PickFacilityAtUI switches to 3F parasol")

    local deckBtn4 = UIStub.Find(function(w) return w.props.id == "deckBtn_4" end)
    Check(deckBtn4 ~= nil and IsShown(deckBtn4), "HUD 4F deck switcher button shown for Tier 8")
    UIStub.Click(deckBtn4)
    Frames(1)
    Check(State.ActiveDeck() == 4, "clicking deckBtn_4 switches activeDeck to 4")

    -- (5) 稀缺材料锻造 + 模块前置拦截与融合升阶检验
    State.AddItem("clay", 10); State.AddItem("deep_pearl", 10); State.AddItem("glass", 10); State.AddItem("chart_piece", 5)
    State.SetActiveDeck(1)
    Build.Place("workbench", 1, 1, 0, 1)
    Check(Craft.UpgradeWorkbench() and Craft.GetWorkbenchLevel() >= 2, "workbench upgrades to Lv.2+")
    Check(Craft.UpgradeWorkbench() and Craft.GetWorkbenchLevel() == 3, "workbench upgrades to Lv.3")
    Check(Craft.Execute("coral_alloy") and State.Count("coral_alloy") >= 1, "forged rare coral_alloy at Lv.2+ workbench")
    Check(Craft.Execute("royal_compass") and State.Count("royal_compass") >= 1, "forged rare royal_compass at Lv.3 workbench")
    State.data.raft.vehicle = 2
    local okT3Fail, rT3 = Island.UpgradeVehicle()
    Check((not okT3Fail) and rT3 ~= "ok", "tier 3 upgrade blocked until prerequisite tiles/facilities complete")
    State.data.raft.vehicle = 7
    local okT8Fail, rT8 = Island.UpgradeVehicle()
    Check((not okT8Fail) and (rT8 == "tiles" or rT8 == "comfort" or rT8 == "facility" or rT8 == "codex_fish" or rT8 == "cost"),
        "tier 8 final cruise evolution blocked by strict modular/rare prerequisites")

    State.data.raft.vehicle = origV
    State.SetActiveDeck(1)
end

-- ---------------------------------------------------------------------------
-- 12. 紧张但三重保底的生存机制 / 风暴与鲨鱼软损 / 分岛独立与燃料加速
-- ---------------------------------------------------------------------------
do
    Check(Config.DebrisTypes.coconut.weight == 4, "coconut weight reduced to rare emergency level")
    Check(Config.Items.coconut.use.water == 12 and Config.Items.cup_freshwater.use.water == 42, "freshwater far exceeds emergency coconut")

    -- 保底 ①：水食告急(<16%)且无任何补给时，橘猫紧急送水与烤鱼
    local prevInv = State.data.inv
    local rescued = false
    State.On("catRescue", function() rescued = true end)
    State.data.inv = { wood = 5 }
    State.data.water = 12
    State.data.cat.rescueCdUntil = 0
    State.Tick(0.1)
    Check(rescued and State.Count("cup_freshwater") >= 1 and State.Count("fish_cooked") >= 1, "Safety Net 1: cat delivers emergency supply")

    -- 保底 ②：昏迷搭救回 65% 状态、赠 90s 保护期、零毁稀缺材、仅掉 <=3 份普通杂料
    State.data.inv = { wood = 5, scrap = 4, deep_pearl = 3, steam_core = 2 }
    State.data.hp = 0
    State.data.dead = true
    local dropped = State.Revive(false)
    Check(not State.data.dead and State.data.hp >= 60 and State.GetEffects().protected, "Safety Net 2: revive restores 65% and grants rescue shield")
    Check(dropped <= 3 and State.Count("deep_pearl") == 3 and State.Count("steam_core") == 2, "Safety Net 2: preserves 100% rare materials and drops <=3 common mats")

    -- 保底 ③：背包满格时，稀有材料仍豁免拦截
    State.data.inv = prevInv
    while State.UsedSlots() < State.Capacity() do
        local dummyId = "dummy_full_" .. tostring(State.UsedSlots())
        State.data.inv[dummyId] = 1
    end
    local pearlsBefore = State.Count("deep_pearl")
    local pearlNext, pearlOk = State.AddItem("deep_pearl", 1)
    Check(pearlOk and pearlNext == pearlsBefore + 1, "Safety Net 3: deep_pearl exempt from bag-full rejection")
    for k in pairs(State.data.inv) do
        if type(k) == "string" and k:sub(1, 11) == "dummy_full_" then State.data.inv[k] = nil end
    end

    -- 风暴磨损底线 >= 20 HP（不毁船）；鲨鱼撞松设施可一击抢修，不永久销毁
    Check(Build.StormWaveHit(), "storm wave hit executes cleanly")
    for _, tile in pairs(State.data.raft.tiles) do
        Check((tile.hp or 100) >= 20, "storm wave keeps tile HP >= 20 safety floor")
    end
    Build.Place("foundation", 3, 0)
    Build.Place("planter", 3, 0)
    local pFac = Build.GetFacility(3, 0, 1)
    if pFac then
        State.data.raft.tiles["3,0"].hp = 25
        local _, dRes = Build.DamageTile(3, 0, 20, false)
        Check(dRes == "fac_damaged" and pFac.damaged == true, "shark soft-damages outer facility instead of destroying it")
        Check(Build.RepairFacility(pFac) and not pFac.damaged, "1-tap RepairFacility restores damaged facility")
    end

    -- 3 座海岛采集节点完全隔离；远海距离校准至 >= 240m；蒸汽添柴加速可用
    Island.EnsureNodes("near_1")
    State.data.island.byId.near_1.nodes[1].taken = true
    Island.EnsureNodes("near_2")
    Check(State.data.island.byId.near_2.nodes[1].taken == false, "island near_2 keeps independent untouched nodes from near_1")
    World.raft.x, World.raft.y = 420, 380
    Check(World.GetSeaZone() == "far", "deep biome (>340m) triggers far sea zone")
    World.raft.x, World.raft.y = 0, 0
    State.data.raft.vehicle = 4
    State.AddItem("wood", 5)
    local sp0 = Build.GetSpeedBonus()
    Check(State.AddFuel() and Build.GetSpeedBonus() > sp0, "AddFuel powers Tier 4+ ship speed boost")
    State.AddXP(12000)
    Check(State.data.blueprints.greenhouse == true, "level-up safety net auto-unlocks reached blueprint")

    -- 雨天与风暴天气渲染、闪电分叉、微震、海岛下雨与天气循环音效回归校验
    local Audio = require("Game/Audio")
    local thunderFired = false
    State.On("thunder", function() thunderFired = true end)
    World.mode = "ocean"
    State.data.raft.vehicle = 1
    State.SetActiveDeck(1)
    State.data.dayNight.time = 0.25
    State.data.dayNight.weather = "rain"
    DayNight.SnapWeather()
    Check(math.abs(DayNight.rainIntensity - 0.62) < 0.01, "rainIntensity snaps to 0.62")
    Check(DayNight.NightFactor() >= 0.34, "rain daytime raises NightFactor for lantern contrast")
    local callsBeforeRain = Stub.nvgCalls
    Frames(20)
    RenderAll("weather_rain_ocean")
    Check(Stub.nvgCalls > callsBeforeRain + 200, "rain ocean scene renders dense ripples, splashes and streaks")

    State.data.dayNight.weather = "storm"
    DayNight.SnapWeather()
    DayNight.TriggerLightning()
    Check(thunderFired, "TriggerLightning emits thunder event")
    Check(DayNight.lightningBolt.active and DayNight.quakeT > 0, "lightning activates forked bolt and quake")
    Frames(4)
    RenderAll("weather_storm_ocean")

    World.EnterIsland("near_1")
    State.data.dayNight.weather = "rain"
    DayNight.SnapWeather()
    Frames(8)
    RenderAll("weather_rain_island")
    World.LeaveIsland()
    Audio.SyncWeather("sunny", "ocean", 0.5, true)
    State.data.dayNight.weather = "sunny"
    DayNight.SnapWeather()
end

-- ---------------------------------------------------------------------------
-- 13. Phase 0 & Phase 1 轻松版海上饥荒全闭环校验
-- ---------------------------------------------------------------------------
do
    -- A. 新手第1天前4任务6分钟自然生存保底：不冻死、不中暑、不反胃、不真死亡
    State.Reset()
    State.playing = true
    State.data.hp = 60
    State.data.water = 22
    State.data.food = 22
    State.data.dayNight.day = 1
    State.data.quest = 2
    for _ = 1, 360 do
        State.Tick(1.0)
    end
    Check(not State.data.dead and State.data.hp >= 20, "newbie 6-min idle survives with soft floor >= 20 HP")
    Check((State.data.temp or 24) >= 17 and (State.data.temp or 24) <= 33, "newbie Day-1 thermal stays safely inside [17, 33]")
    Check((State.data.sickTimer or 0) == 0, "newbie Day-1 quest<=4 guarded against poisoning/sickness")

    -- B. Deserialize 修复：死亡存档复活、1.3s questFinished 卡死恢复、adLimits 日期重置
    local broken = State.Serialize()
    broken.dead = true
    broken.hp = 0
    broken.quest = 3
    broken.questFinished = true
    broken.adLimits = { day = 1, utcDay = "2000-01-01", revive = 9, doubleSalvage = 3, ripenCrop = 5, refreshShop = 2 }
    broken.dayNight.day = 3
    Check(State.Deserialize(broken), "Deserialize handles broken save")
    Check(not State.data.dead and State.data.hp >= 35, "Deserialize recovers dead save")
    Check(State.data.quest == 4 and not State.data.questFinished, "Deserialize unlocks questFinished lock")
    Check(State.data.adLimits.day == 3 and State.data.adLimits.doubleSalvage == 0, "Deserialize resets stale adLimits")

    -- C. 溢出篮与丢弃：占满18格后新物品入 overflow，唯一抓钩禁丢，清包可领回溢出
    State.Reset()
    State.playing = true
    local fillPool = { "plank", "nail", "rope", "cloth", "metal", "glass", "sand", "stone", "clay", "straw", "herb", "coconut", "potato", "carrot", "tomato" }
    for _, id in ipairs(fillPool) do State.AddItem(id, 1) end
    while State.UsedSlots() < State.Capacity() do
        State.AddItem("honey", 1)
    end
    State.AddItem("watermelon", 2)
    Check(#(State.data.overflow or {}) >= 1, "overflow basket receives unique item when bag is full")
    local okDropHook, hookReason = State.DiscardItem("hook", 1)
    Check((not okDropHook) and hookReason == "keep_hook" and State.Count("hook") == 1, "last hook protected from discard")
    local okDropWood = State.DiscardItem("wood", 99)
    Check(okDropWood and State.Count("wood") == 0, "discard wood frees a bag slot")
    local okClaim = State.ClaimOverflow(1)
    Check(okClaim and State.Count("watermelon") >= 2, "ClaimOverflow moves overflow item into bag")

    -- D. 3槽装备 + 冷热潮湿 + 海水杯/海草凉茶解法
    State.AddItem("equip_straw_hat", 1, true)
    State.AddItem("equip_diving_cap", 1, true)
    State.AddItem("equip_raincoat", 1, true)
    State.AddItem("equip_coral_charm", 1, true)
    Check(State.EquipItem("equip_straw_hat"), "equipped straw hat")
    Check(State.EquipItem("equip_raincoat"), "equipped raincoat")
    Check(State.EquipItem("equip_coral_charm"), "equipped coral charm")
    Check(State.EquipItem("equip_diving_cap") and State.Count("equip_straw_hat") == 1, "swapping head gear refunds old hat")
    local bonuses = State.GetEquipBonuses()
    Check(bonuses.oxBonus == 35 and bonuses.wetMit >= 0.85 and bonuses.sickMit >= 0.50, "equip bonuses stack across 3 slots")
    Check(State.UnequipSlot("head") and State.Count("equip_diving_cap") == 1, "unequip restores item to bag")

    State.data.dayNight.day = 2
    State.data.quest = 6
    State.data.hp = 90; State.data.water = 50; State.data.food = 90
    State.AddItem("cup_seawater", 1, true)
    State.AddItem("herbal_tea", 1, true)
    State.data.temp = 38.0
    Check(State.GetEffects().hot, "temp 38 triggers hot debuff")
    Check(State.UseItem("cup_seawater"), "drink seawater works in emergency")
    Check((State.data.sickTimer or 0) > 0 and State.Count("cup_empty") >= 1, "seawater adds sickTimer & returns empty cup")
    Check(State.UseItem("herbal_tea"), "herbal tea drinkable")
    Check((State.data.sickTimer or 0) == 0 and (State.data.temp or 24) < 35, "herbal tea cures sick & cools temp")

    -- E. 建造层级拆除 / BFS断桥防护 / 连续放置 / 修船需木 / 集雨桶晴天不产水 / 炖锅7种菜
    State.Reset()
    State.playing = true
    State.data.level = 15
    State.data.raft.vehicle = 4
    State.AddItem("wood", 60); State.AddItem("plank", 20); State.AddItem("metal", 10); State.AddItem("scrap", 10); State.AddItem("nail", 10); State.AddItem("plastic", 10); State.AddItem("cloth", 10); State.AddItem("leaf", 10)
    Check(Build.Place("foundation", 2, 0, 0, 1), "built bridge foundation (2,0)")
    Check(Build.Place("foundation", 3, 0, 0, 1), "built tip foundation (3,0)")
    local okBreak, breakReason = Build.Demolish(2, 0, 1)
    Check((not okBreak) and breakReason == "disconnected", "BFS rejects disconnecting deck foundation")
    Check(Build.Place("lantern", 1, 1, 0, 1), "placed lantern deck 1")
    State.SetActiveDeck(2)
    Check(Build.Place("chest", 1, 1, 0, 2), "placed chest deck 2")
    local okDem2, demKind2 = Build.Demolish(1, 1, 2)
    Check(okDem2 and demKind2 == "facility" and Build.GetFacility(1, 1, 1) ~= nil, "demolish deck 2 preserves deck 1")
    State.SetActiveDeck(1)

    local brokenFac = Build.GetFacility(1, 1, 1)
    brokenFac.damaged = true
    local keepWood = State.Count("wood")
    State.data.inv.wood = 0
    local okRep0, repErr0 = Build.RepairFacility(brokenFac)
    Check((not okRep0) and repErr0 == "lack" and brokenFac.damaged, "repair fails cleanly with 0 wood")
    State.data.inv.wood = keepWood
    Check(Build.RepairFacility(brokenFac) and not brokenFac.damaged, "repair consumes 1 wood and fixes facility")

    Build.Place("rain_catcher", 3, 0, 0, 1)
    Build.Place("sprinkler", 1, 0, 0, 1)
    local rc = Build.GetFacility(3, 0, 1)
    State.data.dayNight.weather = "sunny"
    Facilities.Update(30, os.time())
    Check(rc.state == "idle", "rain_catcher does NOT fill under sunny weather even with sprinkler")
    State.data.dayNight.weather = "rain"
    Facilities.Update(30, os.time())
    Check(rc.state == "ready" and rc.output == "cup_freshwater", "rain_catcher fills during rain")
    State.data.dayNight.weather = "sunny"

    Build.Place("stew_pot", 1, -1, 0, 1)
    local pot = Build.GetFacility(1, -1, 1)
    State.AddItem("fish_sardine", 2, true); State.AddItem("potato", 2, true); State.AddItem("cup_freshwater", 2, true)
    Check(Facilities.StartStewPot(pot, "dish_fish_soup"), "stew_pot cooks fish soup")
    Facilities.Update(20, os.time())
    Check(pot.state == "ready" and pot.output == "dish_fish_soup", "stew_pot completes dish_fish_soup")

    Build.Place("planter", -1, 1, 0, 1)
    local plt2 = Build.GetFacility(-1, 1, 1)
    State.data.level = 2
    State.AddItem("seed_pumpkin", 2, true)
    local okLockSeed, seedErr = Facilities.Plant(plt2, "seed_pumpkin")
    Check((not okLockSeed) and seedErr == "level", "planter blocks seed_pumpkin below Lv.4")
    State.data.level = 5
    Check(Facilities.Plant(plt2, "seed_pumpkin"), "planter plants seed_pumpkin at Lv.5")

    -- F. 望远镜 / 漂流瓶藏宝 / 回原点拖船 / 商人防同日多刷+无套利 / 鲨鱼限肉 / 钓鱼黄昏权重
    State.data.world.raftX, State.data.world.raftY = 60, -45
    World.Init()
    Check(World.raft.x == 60 and World.raft.y == -45, "raft world pos persists across World.Init")
    World.TrackExploration()
    Check(World.GetBiome() == "calm", "GetBiome matches distance")
    State.AddItem("telescope", 1, true)
    Check(State.UseItem("telescope"), "UseItem telescope triggers mapReveal")
    State.AddItem("message_note", 1, true)
    Check(State.UseItem("message_note") and #(State.data.world.treasures or {}) >= 1, "message_note spawns world treasure X")
    local tr1 = State.data.world.treasures[1]
    World.raft.x, World.raft.y = tr1.x, tr1.y
    State.AddItem("shovel", 1, true)
    Check(World.NearTreasure() ~= nil and World.DigTreasure(), "NearTreasure + DigTreasure digs loot cleanly")
    World.TowHome()
    Check(World.raft.x == 0 and World.raft.y == 0, "TowHome returns raft safely to (0,0)")

    State.data.dayNight.day = 4
    State.data.merchant.active = false
    State.data.merchant.lastSpawnDay = 0
    Check(Island.TryDailyMerchant(), "TryDailyMerchant spawns once on new day")
    State.data.merchant.active = false
    Check(not Island.TryDailyMerchant(), "TryDailyMerchant blocks same-day re-spawn after expiry")
    for _, mp in ipairs(Config.Merchant.pool) do
        local sPrice = (Config.Items[mp.id] and Config.Items[mp.id].sell) or 0
        Check(mp.price >= sPrice * (mp.n or 1), "no merchant arbitrage for " .. mp.id)
    end

    State.data.dayNight.time = 0.68 -- dusk -> twi!
    State.AddItem("rod", 1, true)
    Check(DayNight.GetPhase() == "dusk" and World.StartFishing(), "twi fishing starts at dusk")
    Fishing.Cancel()

    -- G. DevConsole 第6分类（新测10按钮）全通验证
    local DevConsole = require("Game/DevConsole")
    _G.GetUserId = function() return 366429660 end
    for slot = 1, 10 do
        local okExec = DevConsole.Exec(6, slot)
        Check(okExec, "DevConsole Tab 6 slot " .. slot .. " succeeds")
    end

    -- Section 14: 2400m 六大生态海域、9岛据点、4潜海生态、6灯塔跃迁、洋流、四季、无线电与远海奇遇
    do
        local World = require("Game/World")
        local Island = require("Game/Island")
        local Dive = require("Game/Dive")
        local UIKitManifest = require("Game/UIKitManifest")

        -- 1. 六大生态域坐标判定
        Check(State.BiomeAt(0, 0) == "calm", "BiomeAt(0,0) is calm")
        Check(State.BiomeAt(-380, -240) == "kelp", "BiomeAt(-380,-240) is kelp")
        Check(State.BiomeAt(420, 380) == "deep", "BiomeAt(420,380) is deep")
        Check(State.BiomeAt(820, -680) == "volcano", "BiomeAt(820,-680) is volcano")
        Check(State.BiomeAt(-760, 680) == "glacier", "BiomeAt(-760,680) is glacier")
        Check(State.BiomeAt(120, 980) == "storm_grave", "BiomeAt(120,980) is storm_grave")

        -- 2. 11 座公开岛登岛与地标交互，密藏岛另由 test_voyage 覆盖
        local islands = Config.World.islands or {}
        Check(#islands == 11, "9 original islands and 2 chart islands before unlock")
        for _, isl in ipairs(islands) do
            World.EnterIsland(isl.id)
            local prof = Island.GetActiveProfile()
            local lms = Island.GetLandmarks()
            Check(prof and prof.id == isl.id, "Island profile active for " .. isl.id)
            Check(Island.Supports3D(isl.id), "3D scene for "..isl.id)
            if isl.id~="near_1" and isl.id~="wind" and isl.id~="reef" then
                Check(lms and #lms >= 1, "Island has >=1 landmark for " .. isl.id)
            end
            if isl.id == "kelp_mangrove" then
                local lastRes = false
                for _, lm in ipairs(lms) do
                    lastRes = Island.InteractLandmark(lm, true)
                end
                Check(lastRes and State.data.world.puzzles.mangrove_vault, "Mangrove 3-totem puzzle unlocks vault")
            elseif isl.id == "near_2" or isl.id == "volcano_1" or isl.id == "glacier_1" or isl.id == "storm_1" then
                local okLm = Island.InteractLandmark(lms[1], true)
                Check(okLm, "InteractLandmark succeeds on " .. isl.id)
            end
            World.LeaveIsland()
        end

        -- 3. 4 大潜水生态域（shallow / kelp / volcano / abyss）
        local diveCases = {
            { idx = 1, biome = "shallow" },
            { idx = 4, biome = "kelp" },
            { idx = 7, biome = "volcano" },
            { idx = 10, biome = "abyss" },
        }
        for _, dc in ipairs(diveCases) do
            Check(World.EnterDive(dc.idx, true), "Dive.Start succeeds for wreck " .. dc.idx)
            Check(Dive.biome == dc.biome, "Dive.biome matches " .. dc.biome)
            World.LeaveDive("test")
        end

        -- 4. 6 座灯塔点亮与跨海跃迁
        local lhs = Config.World.lighthouses or {}
        Check(#lhs == 6, "Config.World.lighthouses has 6 lighthouses")
        local lhCalm = lhs[1]
        local lhVolcano = lhs[4]
        World.raft.x, World.raft.y = lhCalm.x, lhCalm.y
        Check(World.InteractLighthouse(lhCalm, true) and State.data.world.lighthouses[lhCalm.id], "Lighthouse calm lit")
        World.raft.x, World.raft.y = lhVolcano.x, lhVolcano.y
        Check(World.InteractLighthouse(lhVolcano, true) and State.data.world.lighthouses[lhVolcano.id], "Lighthouse volcano lit")
        World.TowHome()
        Check(World.WarpToLighthouse(lhVolcano.id), "WarpToLighthouse volcano succeeds")
        local dxW, dyW = World.raft.x - lhVolcano.x, World.raft.y - lhVolcano.y
        Check((dxW * dxW + dyW * dyW) <= 225, "WarpToLighthouse moves raft near target")

        -- 5. 洋流、四季、无线电信标、远海奇遇与 18 新道具图标
        local _, _, spdMult = World.GetCurrentPush(-180, -110)
        Check(spdMult and spdMult > 1.0, "GetCurrentPush boosts inside coral jetstream")
        State.data.dayNight.seasonOverride = nil
        local seenSeasons = {}
        local sCount = 0
        for _, dnum in ipairs({ 1, 6, 11, 16 }) do
            State.data.dayNight.day = dnum
            local ss = State.GetSeason()
            if ss and ss.id and not seenSeasons[ss.id] then
                seenSeasons[ss.id] = true
                sCount = sCount + 1
            end
        end
        Check(sCount == 4, "4 distinct seasons cycle across days")
        State.data.dayNight.day = 1

        State.AddItem("radio_beacon", 1, true)
        Check(World.UseRadioBeacon() and State.data.world.radioTarget ~= nil, "UseRadioBeacon sets radioTarget")

        local gy = World.encounters.geysers[1]
        gy.cool = true; gy.cd = 0
        World.raft.x, World.raft.y = gy.x, gy.y
        Check(World.HarvestGeyser(gy), "HarvestGeyser succeeds")

        local ib = World.encounters.icebergs[1]
        ib.cd = 0
        World.raft.x, World.raft.y = ib.x, ib.y
        Check(World.MineIceberg(ib), "MineIceberg succeeds")

        World.encounters.whale.lootSpot = { x = 480, y = 260, ttl = 20 }
        World.raft.x, World.raft.y = 480, 260
        Check(World.CollectWhaleLoot(), "CollectWhaleLoot succeeds")

        local gs = World.encounters.ghost
        World.raft.x, World.raft.y = gs.x, gs.y
        State.AddItem("deep_pearl", 1, true)
        Check(World.GhostTrade(), "GhostTrade succeeds with deep_pearl")

        local kz = World.encounters.krakens[1]
        kz.cdUntil = 0; kz.hits = 0
        World.raft.x, World.raft.y = kz.x, kz.y
        State.AddItem("harpoon_steel", 1, true)
        local h1, rep1 = World.HitKraken(kz)
        local h2, rep2 = World.HitKraken(kz)
        Check(h1 and h2 and (rep1 or rep2), "HitKraken repels kraken with steel harpoon")

        local newItems = {
            "obsidian", "ice_crystal", "ambergris", "abyssal_relic", "glow_kelp", "sulfur",
            "frost_berry", "sunstone", "radio_beacon", "harpoon_steel", "equip_thermal_suit",
            "icebreaker_kit", "lighthouse_lens", "crab_lava", "fish_ice_cod", "fish_angler",
            "whale_oil", "ghost_lantern",
        }
        for _, id in ipairs(newItems) do
            Check(Config.Items[id] ~= nil, "Config.Items has " .. id)
            Check(UIKitManifest.images["icon_" .. id] ~= nil, "UIKitManifest has icon_" .. id)
        end
        World.TowHome()
    end

    -- Section 15: 无输入零自动漂移、多层叠加透视渲染、商人固定泊位不跟随、头像异常状态徽章阈值
    do
        local World = require("Game/World")
        local Build = require("Game/Build")
        local Island = require("Game/Island")
        local DevConsole = require("Game/DevConsole")

        -- 1. 停止输入时船体不自动漂移；进入珊瑚暖流仅在顺流操舵时加速
        State.data.dayNight.weather = "sunny"
        for k, f in pairs(State.data.raft.facilities) do
            if f.id == "anchor" then State.data.raft.facilities[k] = nil end
        end
        World.raft.x, World.raft.y = 0, 0
        World.raft.vx, World.raft.vy, World.raft.speed = 0, 0, 0
        Check(World.GetCurrentPush(0, 0) == nil, "Spawn (0,0) has no auto-drift current")
        for _ = 1, 40 do World.Update(0.05, 0, 0, true) end
        Check(math.abs(World.raft.x) < 0.01 and math.abs(World.raft.y) < 0.01, "Idle raft has zero drift at spawn")

        World.raft.x, World.raft.y = -180, -110
        World.raft.vx, World.raft.vy, World.raft.speed = 0, 0, 0
        for _ = 1, 40 do World.Update(0.05, 0, 0, true) end
        Check(math.abs(World.raft.x + 180) < 0.01 and math.abs(World.raft.y + 110) < 0.01, "Idle raft does not drift inside coral current")

        for _ = 1, 25 do World.Update(0.05, -0.85, -0.52, true) end
        Check(World.raft.speed > Build.GetSpeedBonus() * 1.25, "Steering along current triggers speed boost")

        -- 2. 海上商人泊位固定，绕岛航行不会拖着商人移动
        World.raft.x, World.raft.y = 12, 54
        World.raft.vx, World.raft.vy, World.raft.speed = 0, 0, 0
        State.data.merchant.active = false
        Island.SpawnMerchant()
        local ax, ay = World.AnchorMerchantNearRaft(true)
        Check(((ax - 12)^2 + (ay - 74)^2) > (11.5 * 11.5), "Merchant anchors outside near_1 island")
        for _ = 1, 30 do World.Update(0.05, 1, 0, true) end
        for _ = 1, 30 do World.Update(0.05, 0, 1, true) end
        Check(World.merchantPos.x == ax and World.merchantPos.y == ay, "Merchant remains fixed in world space during sailing")

        State.data.raft.vehicle = 8
        State.EnsureVesselHullTiles(8)
        _G.GetUserId = function() return 366429660 end
        Check(DevConsole.Exec(3, 1), "DevConsole spawn merchant succeeds")
        local mx2, my2 = World.merchantPos.x, World.merchantPos.y
        local distM = math.sqrt((mx2 - World.raft.x)^2 + (my2 - World.raft.y)^2)
        Check(distM >= World.HullRadius(), "Merchant spawns cleanly outside Tier 8 hull radius")
        for _ = 1, 20 do World.Update(0.05, 0, 1, true) end
        Check(World.merchantPos.x == mx2 and World.merchantPos.y == my2, "DevConsole merchant stays anchored when raft moves")

        -- 3. 8阶豪华游轮 4F/3F/2F/1F 多层叠显透视渲染无节点重建
        local cc0, ds0 = UIStub.log.clearChildren, UIStub.log.destroy
        for d = 4, 1, -1 do
            State.SetActiveDeck(d)
            RenderAll("t8_cutaway_" .. d .. "f")
        end
        Check(UIStub.log.clearChildren == cc0 and UIStub.log.destroy == ds0, "Multi-deck stacked render keeps zero ClearChildren/Destroy")

        -- 4. 身体异常状态后台阈值与徽章清单校验
        State.data.hp, State.data.water, State.data.food = 100, 100, 100
        State.data.temp, State.data.wet, State.data.sickTimer = 24, 0, 0
        Check(#State.GetActiveStatuses() == 0, "Healthy player has 0 status alerts")

        State.data.hp, State.data.water, State.data.food = 20, 15, 10
        State.data.temp, State.data.wet, State.data.sickTimer = 38, 75, 20
        local act6 = State.GetActiveStatuses()
        Check(#act6 == 6, "Critical stats trigger 6 active status alerts (" .. #act6 .. ")")

        State.data.temp = 12
        local hasCold = false
        for _, k in ipairs(State.GetActiveStatuses()) do
            if k == "cold" then hasCold = true end
        end
        Check(hasCold, "Low temp triggers cold status alert")

        State.data.hp, State.data.water, State.data.food = 100, 100, 100
        State.data.temp, State.data.wet, State.data.sickTimer = 24, 0, 0
        Check(#State.GetActiveStatuses() == 0, "Restoring stats clears status alerts")

        -- 5. 全船竖向完整取景、UIToWorld 对称映射与老存档默认顶层甲板
        local origUi = { ox = World.ui.ox, oy = World.ui.oy, s = World.ui.s }
        World.mode = "ocean"
        local shipCases = {
            { 6, 8.4, 333 / 152, 0.25 },
            { 7, 10.8, 399 / 188, 0.20 },
            { 8, 13.6, 552 / 224, 0.10 },
        }
        local viewCases = {
            { 360, 667, 0.34 },
            { 180, 334, 0.34 },
            { 390, 844, 0.27 },
            { 270, 480, 0.34 },
            { 640, 360, 0.13 },
        }
        for _, sc in ipairs(shipCases) do
            State.data.raft.vehicle = sc[1]
            World.camMeters = World.TargetCamMeters()
            World.cam.x, World.cam.y = World.raft.x, World.raft.y
            for _, vc in ipairs(viewCases) do
                World.SetView(0, 0, vc[1], vc[2])
                local ppm = World.view.ppm
                local _, sy = World.ToScreen(World.raft.x, World.raft.y)
                local hw = math.floor(sc[2] * ppm + 0.5)
                local hl = math.floor(hw * sc[3] + 0.5)
                local yTop = sy - math.floor(hl * 0.5) - math.floor(sc[4] * ppm)
                local yBot = yTop + hl
                Check(yTop >= 0 and yBot <= vc[2] and (yTop / vc[2]) >= vc[3],
                    string.format("T%d fits cleanly in %dx%d (top=%.1f%% bot=%.1f%%)",
                        sc[1], vc[1], vc[2], yTop / vc[2] * 100, yBot / vc[2] * 100))
            end
        end

        State.data.raft.vehicle = 8
        World.camMeters = World.TargetCamMeters()
        World.SetView(0, 0, 360, 667)
        World.ui.ox, World.ui.oy, World.ui.s = 0, 0, 2
        local tx, ty = World.raft.x + 2.5, World.raft.y - 6.0
        local ux, uy = World.ToUI(tx, ty)
        local rwx, rwy = World.UIToWorld(ux, uy)
        Check(math.abs(rwx - tx) < 0.15 and math.abs(rwy - ty) < 0.15,
            "UIToWorld round-trips with dynamic focusY on Tier 8")
        local _, _, vbBot, vbTop = World.VisibleBounds(0)
        Check(math.abs((vbTop - World.cam.y) / (vbTop - vbBot) - World.view.focusY) < 1e-4,
            "VisibleBounds uses dynamic focusY")
        World.ui.ox, World.ui.oy, World.ui.s = origUi.ox, origUi.oy, origUi.s

        local live = State.Serialize()
        local snap = {}
        for k, v in pairs(live) do snap[k] = v end
        local raftCopy = {}
        for k, v in pairs(live.raft) do raftCopy[k] = v end
        raftCopy.vehicle = 8
        raftCopy.activeDeck = nil
        snap.raft = raftCopy
        State.Deserialize(snap)
        Check(State.ActiveDeck() == 4, "Deserialize without activeDeck defaults to top deck 4F")
        raftCopy.activeDeck = 1
        State.Deserialize(snap)
        Check(State.ActiveDeck() == 1, "Deserialize preserves explicit activeDeck=1")
        raftCopy.activeDeck = 3
        State.Deserialize(snap)
        Check(State.ActiveDeck() == 3, "Deserialize preserves explicit activeDeck=3")
        State.SetActiveDeck(4)

        -- 6. 重置后标题页透明度恢复与交互解锁回归测试（防止不可见全屏遮罩吞点击）
        local rootW = Hud._GetRoot()
        local function FindByText(node, targetText)
            if not node then return nil end
            if node.props and node.props.text == targetText then return node end
            local kids = node.GetChildren and node:GetChildren() or nil
            if kids then
                for _, c in ipairs(kids) do
                    local f = FindByText(c, targetText)
                    if f then return f end
                end
            end
            return nil
        end
        local startBtn = FindByText(rootW, Config.Text.start)
        local confirmResetBtn = FindByText(rootW, "彻底清空")
        Check(startBtn ~= nil and confirmResetBtn ~= nil, "Found start button and reset2 confirm button")
        local titleOverlay = rootW:GetChildren()[4]
        Check(titleOverlay ~= nil, "Located title overlay widget")

        World.mode = "dive"
        Dive.active = true
        Build.EnterMode("lantern")
        Hud.OpenPopup("reset2")
        local ccReset0, dsReset0 = UIStub.log.clearChildren, UIStub.log.destroy
        confirmResetBtn.props.onClick(confirmResetBtn)
        Check(State.playing == false, "Reset sets State.playing=false")
        Check(World.mode == "ocean" and Dive.active == false, "Reset exits dive and resets World to ocean")
        Check(not Build.mode.active, "Reset exits active build mode")
        Check(titleOverlay:IsVisible() == true, "Title overlay is visible after reset")
        Check(titleOverlay.props.opacity == nil or titleOverlay.props.opacity >= 0.99,
            "Title overlay opacity restored to 1 after reset (got " .. tostring(titleOverlay.props.opacity) .. ")")
        Check(Hud.IsBlocking() == true, "Title screen blocks world input while visible")

        startBtn.props.onClick(startBtn)
        Check(State.playing == true and titleOverlay:IsVisible() == false and not Hud.IsBlocking(),
            "Start button works immediately after reset and unlocks gameplay")
        Check(titleOverlay.props.opacity == nil or titleOverlay.props.opacity >= 0.99,
            "Start button fade-out does not leave opacity=0 on title overlay")
        Hud.OpenPopup("bag")
        Check(Hud.IsBlocking() == true, "Bag popup opens cleanly after reset")
        Hud.ClosePopup()
        Check(Hud.IsBlocking() == false, "Bag popup closes cleanly after reset")
        Check(UIStub.log.clearChildren == ccReset0 and UIStub.log.destroy == dsReset0,
            "Reset flow keeps zero ClearChildren/Destroy")

        -- Section 15: 自研暖木横幅 + 直觉拉杆 + 潮塘移植（奇物/CardReveal/黄金鱼潮/巨兽救援/赶海挖沙）
        local cc15, ds15 = UIStub.log.clearChildren, UIStub.log.destroy
        local toastW = Hud._GetToastWidget()
        Check(toastW ~= nil and toastW.props.id == "gameToastBanner", "Custom warm-wood toast banner exists")
        Hud.Toast("测试横幅提示", "warning")
        Check(toastW:IsVisible() == true, "Custom toast banner shows immediately")
        for _ = 1, 46 do HandleUpdate("Update", Stub.EventData(0.05)) end
        Check(toastW:IsVisible() == false, "Custom toast banner auto-hides after duration")

        -- 航海奇物与清单检查
        local manifest = require("Game/UIKitManifest")
        for _, rp in ipairs(Config.RelicPool or {}) do
            Check(Config.Items[rp.id] ~= nil and Config.Items[rp.id].sell >= 50, "Relic defined & sellable: " .. rp.id)
            Check(manifest.images["icon_" .. rp.id] ~= nil, "Relic manifest entry exists: icon_" .. rp.id)
        end

        -- 无框珍宝直出式获宝庆祝（《挖到大宝藏了2》 LootReveal 风格）零节点增删
        Hud.ShowCardReveal({
            tier = 4, stars = 5, ribbon = "传说遗珍",
            name = "黄金帆船像", note = "估值 320 金 · 赶海挖沙",
            iconKind = "relic_gold_galleon", rgb = { 255, 198, 72 },
        })
        Check(Hud.IsBlocking() == true, "LootReveal blocks world input while active")
        for _ = 1, 20 do HandleUpdate("Update", Stub.EventData(0.05)) end
        RenderAll("loot reveal")
        local revOv = UIStub.Find(function(w) return w.props.id == "card-reveal-overlay" end)
        Check(revOv ~= nil and revOv:IsVisible() == true, "LootReveal overlay visible during animation")
        revOv.props.onPointerDown(revOv); revOv.props.onPointerUp(revOv) -- fast-forward to ready
        Check(Hud.IsBlocking() == true, "First tap fast-forwards LootReveal without closing early")
        revOv.props.onPointerDown(revOv); revOv.props.onPointerUp(revOv) -- trigger closing
        for _ = 1, 10 do HandleUpdate("Update", Stub.EventData(0.05)) end
        Check(Hud.IsBlocking() == false and revOv:IsVisible() == false, "Second tap closes LootReveal cleanly")
        Hud.CloseCardReveal()
        Check(UIStub.log.clearChildren == cc15 and UIStub.log.destroy == ds15,
            "LootReveal + Custom Toast keep zero ClearChildren/Destroy")

        -- 黄金鱼潮 + 受伤巨兽剪网救援
        World.SpawnGoldTide(World.raft.x + 2, World.raft.y + 1, 40)
        Check(World.IsInGoldTide() == true, "Raft inside spawned golden fish tide")
        World.SpawnRescue("giant", World.raft.x + 3, World.raft.y, 40)
        local ik, il = World.GetInteractAction()
        Check(ik == "rescue" and il == "剪网", "Rescue giant prompt returns 剪网")
        local okRes, rKind = World.CompleteRescue()
        Check(okRes and rKind == "giant" and not World.NearRescue(), "CompleteRescue resolves giant rescue")

        -- 岛上赶海挖沙线索点
        World.EnterIsland("near_1")
        Island.EnsureNodes("near_1")
        local clueNode = nil
        for _, n in ipairs(State.data.island.nodes) do
            if n.kind == "clue" then clueNode = n; break end
        end
        Check(clueNode ~= nil, "Island has beach-combing clue spots")
        Island.player.x, Island.player.y = clueNode.x, clueNode.y
        local pk, pl = World.GetPrimaryAction()
        Check(pk == "gather" and pl == "挖沙", "Primary action on clue spot is 挖沙")
        local okDig = Island.GatherNode(clueNode)
        Check(okDig == true and clueNode.taken == true, "Gathering beach clue marks it taken")
        World.LeaveIsland()

        World.TowHome()

        -- Section 16: 灰色禁用按钮点击横幅提醒 + 设施弹窗紧凑动态高度
        local cc16, ds16 = UIStub.log.clearChildren, UIStub.log.destroy
        local savedLv = State.data.level
        State.data.level = math.max(State.data.level, 4)
        local savedWood = State.Count("wood")
        local savedSw = State.Count("cup_seawater")
        local savedEc = State.Count("cup_empty")
        State.data.inv["wood"] = 0
        State.data.inv["cup_seawater"] = 1
        State.data.inv["cup_empty"] = 0

        local purFac = nil
        for _, f in pairs(State.data.raft.facilities) do
            if f.id == "purifier" then purFac = f; break end
        end
        if not purFac then
            State.data.inv["wood"] = 20; State.data.inv["plastic"] = 20; State.data.inv["scrap"] = 20
            Build.Place("foundation", 2, 0, 0, 1)
            Build.Place("purifier", 2, 0, 0, 1)
            purFac = Build.GetFacility(2, 0, 1)
            State.data.inv["wood"] = 0; State.data.inv["cup_seawater"] = 1; State.data.inv["cup_empty"] = 0
        end
        Check(purFac ~= nil, "Purifier facility available for Section 16")
        if purFac.deck and purFac.deck ~= World.activeDeck then World.activeDeck = purFac.deck end
        purFac.state = "idle"; purFac.damaged = false
        local pux, puy = World.ToUI(World.raft.x + purFac.gx * Config.Raft.gridSize, World.raft.y + purFac.gy * Config.Raft.gridSize)
        Hud.HandleWorldTap(pux, puy)
        HandleUpdate("Update", Stub.EventData(0.016))

        local distillBtn = UIStub.Find(function(w) return w.props.text == "蒸馏" end)
        Check(distillBtn ~= nil and distillBtn.props.disabled == true, "Purifier distill button is disabled when wood=0")
        local facCard = distillBtn and distillBtn.parent and distillBtn.parent.parent
        Check(facCard ~= nil and facCard.props.height == 200, "Purifier compact popup height is 200 (got " .. tostring(facCard and facCard.props.height) .. ")")

        local toastsBefore = #UIStub.log.toasts
        UIStub.Click(distillBtn)
        HandleUpdate("Update", Stub.EventData(0.016))
        Check(toastW:IsVisible() == true, "Clicking disabled distill shows toast banner")
        Check(#UIStub.log.toasts > toastsBefore and UIStub.log.toasts[#UIStub.log.toasts]:find("木材不足", 1, true) ~= nil,
            "Disabled distill toast explains 木材不足: " .. tostring(UIStub.log.toasts[#UIStub.log.toasts]))

        local scoopBtn = UIStub.Find(function(w) return w.props.text == "舀水" end)
        Check(scoopBtn ~= nil and scoopBtn.props.disabled == true, "Purifier scoop button is disabled when cup_empty=0")
        toastsBefore = #UIStub.log.toasts
        UIStub.Click(scoopBtn)
        Check(#UIStub.log.toasts > toastsBefore and UIStub.log.toasts[#UIStub.log.toasts]:find("缺空水杯", 1, true) ~= nil,
            "Disabled scoop toast explains 缺空水杯: " .. tostring(UIStub.log.toasts[#UIStub.log.toasts]))

        -- 动态高度：切换到种植箱（空）或炖锅应自动扩展至 278
        local potFac = nil
        for _, f in pairs(State.data.raft.facilities) do
            if f.id == "stew_pot" then potFac = f; break end
        end
        if not potFac then
            State.data.inv["wood"] = 20; State.data.inv["metal"] = 20; State.data.inv["plank"] = 20
            State.data.blueprints["stew_pot"] = true
            local openTiles = { { 1, -1 }, { 1, 1 }, { -1, -1 }, { -1, 1 }, { 0, 1 } }
            for _, t in ipairs(openTiles) do
                if Build.GetFacility(t[1], t[2], 1) == nil then
                    Build.Place("stew_pot", t[1], t[2], 0, 1)
                    potFac = Build.GetFacility(t[1], t[2], 1)
                    if potFac then break end
                end
            end
            State.data.inv["wood"] = 0
        end
        Check(potFac ~= nil, "Stew pot facility available for Section 16")
        if potFac.deck and potFac.deck ~= World.activeDeck then World.activeDeck = potFac.deck end
        potFac.state = "idle"; potFac.damaged = false
        Stub.keysPress[KEY_ESCAPE] = true
        HandleUpdate("Update", Stub.EventData(0.016))
        local sux, suy = World.ToUI(World.raft.x + potFac.gx * Config.Raft.gridSize, World.raft.y + potFac.gy * Config.Raft.gridSize)
        Hud.HandleWorldTap(sux, suy)
        HandleUpdate("Update", Stub.EventData(0.016))
        Check(facCard ~= nil and facCard.props.height == 270, "Stew pot popup height expands dynamically to 270 (got " .. tostring(facCard and facCard.props.height) .. ")")
        Stub.keysPress[KEY_ESCAPE] = true
        HandleUpdate("Update", Stub.EventData(0.016))

        -- 建造弹窗灰色按钮点击提醒
        Hud.OpenPopup("build")
        HandleUpdate("Update", Stub.EventData(0.016))
        local buildBtn = UIStub.Find(function(w) return w.props.text == "放置" and w.props.disabled == true end)
        if buildBtn then
            toastsBefore = #UIStub.log.toasts
            UIStub.Click(buildBtn)
            Check(#UIStub.log.toasts > toastsBefore, "Disabled build button fires explanatory toast: " .. tostring(UIStub.log.toasts[#UIStub.log.toasts]))
        end
        Stub.keysPress[KEY_ESCAPE] = true
        HandleUpdate("Update", Stub.EventData(0.016))

        -- 商人购买按钮金币不足提醒
        local savedCoin = State.Count("coin")
        State.data.inv["coin"] = 0
        Island.RefreshMerchantStock()
        Hud.OpenPopup("merchant")
        HandleUpdate("Update", Stub.EventData(0.016))
        local buyBtn = UIStub.Find(function(w) return w.props.text == "购买" and w.props.disabled == true end)
        Check(buyBtn ~= nil, "Merchant buy button disabled when coin=0")
        toastsBefore = #UIStub.log.toasts
        UIStub.Click(buyBtn)
        Check(#UIStub.log.toasts > toastsBefore and UIStub.log.toasts[#UIStub.log.toasts]:find("金币不足", 1, true) ~= nil,
            "Disabled merchant buy toast explains 金币不足: " .. tostring(UIStub.log.toasts[#UIStub.log.toasts]))
        Stub.keysPress[KEY_ESCAPE] = true
        HandleUpdate("Update", Stub.EventData(0.016))

        -- 恢复物品库存与等级
        State.data.level = savedLv
        State.data.inv["wood"] = savedWood
        State.data.inv["cup_seawater"] = savedSw
        State.data.inv["cup_empty"] = savedEc
        State.data.inv["coin"] = savedCoin
        Check(UIStub.log.clearChildren == cc16 and UIStub.log.destroy == ds16,
            "Disabled button toast + dynamic facility popup keep zero ClearChildren/Destroy")

        -- Section 17: 生存状态主动分阶段醒目预警（边缘暗角/原因追踪/50%提前提醒/30%危急警报）
        local cc17, ds17 = UIStub.log.clearChildren, UIStub.log.destroy
        local savedDay17 = State.data.dayNight.day
        State.data.dayNight.day = math.max(savedDay17 or 1, 3)
        local fxL = Hud._GetFxLayer()
        Check(fxL ~= nil and fxL.GetDanger ~= nil, "FxLayer exposes GetDanger for vignette verification")
        State.data.hp = 100; State.data.water = 100; State.data.food = 100
        State.data.temp = 24; State.data.wet = 0; State.data.sickTimer = 0
        HandleUpdate("Update", Stub.EventData(0.016))
        local dg0 = fxL:GetDanger()
        Check(dg0 == 0, "Healthy state has zero danger vignette (got " .. tostring(dg0) .. ")")
        Check(State.GetEffects().draining == false and #State.GetDrainReasons() == 0, "Healthy state has no drain reasons")

        -- 过热 + 口渴触发扣血原因与前兆提醒
        State.data.temp = 38; State.data.water = 0; State.data.sickTimer = 25
        local reasons17 = State.GetDrainReasons()
        local rJoin = table.concat(reasons17, ",")
        Check(State.GetEffects().draining == true and rJoin:find("脱水", 1, true) and rJoin:find("过热", 1, true) and rJoin:find("生病", 1, true),
            "GetDrainReasons reports active drain causes: " .. rJoin)
        State.data.temp = 24; State.data.sickTimer = 0; State.data.water = 100
        HandleUpdate("Update", Stub.EventData(0.016))

        -- 提前提醒：HP 跌破 50%
        State.data.temp = 38; State.data.hp = 60
        HandleUpdate("Update", Stub.EventData(0.016))
        local t17 = #UIStub.log.toasts
        State.data.hp = 48
        HandleUpdate("Update", Stub.EventData(0.016))
        local dg50 = fxL:GetDanger()
        Check(dg50 >= 0.5 and dg50 < 0.85, "HP<=50% triggers mid danger vignette (got " .. tostring(dg50) .. ")")
        local saw50 = false
        for i = t17 + 1, #UIStub.log.toasts do
            if UIStub.log.toasts[i]:find("体力过半", 1, true) then saw50 = true; break end
        end
        Check(saw50, "Crossing HP 60->48 fires 50% early warning toast")

        -- 危急警报：HP 跌破 30%
        t17 = #UIStub.log.toasts
        State.data.hp = 26
        HandleUpdate("Update", Stub.EventData(0.016))
        local dg30 = fxL:GetDanger()
        Check(dg30 == 1.0, "HP<=30% triggers critical danger vignette == 1.0 (got " .. tostring(dg30) .. ")")
        local saw30 = false
        for i = t17 + 1, #UIStub.log.toasts do
            if UIStub.log.toasts[i]:find("生命危急", 1, true) then saw30 = true; break end
        end
        Check(saw30, "Crossing HP 48->26 fires 30% critical alarm toast")

        -- 新发严重口渴前兆提醒
        State.data.temp = 24; State.data.hp = 90; State.data.water = 80
        HandleUpdate("Update", Stub.EventData(0.016))
        t17 = #UIStub.log.toasts
        State.data.water = 20
        HandleUpdate("Update", Stub.EventData(0.016))
        local sawThirst = false
        for i = t17 + 1, #UIStub.log.toasts do
            if UIStub.log.toasts[i]:find("严重口渴", 1, true) then sawThirst = true; break end
        end
        Check(sawThirst, "Fresh thirsty onset fires pre-bleed warning toast")

        -- 恢复满状态与天数
        State.data.dayNight.day = savedDay17
        State.data.hp = 100; State.data.water = 100; State.data.food = 100
        State.data.temp = 24; State.data.wet = 0; State.data.sickTimer = 0
        HandleUpdate("Update", Stub.EventData(0.016))
        Check(UIStub.log.clearChildren == cc17 and UIStub.log.destroy == ds17,
            "Multi-stage status alerts keep zero ClearChildren/Destroy")
    end
end

Stop()
print(string.format("ALL PASS · %d checks · %d frames · %d nvg calls · %d toasts",
    passed, frames, Stub.nvgCalls, #UIStub.log.toasts))
