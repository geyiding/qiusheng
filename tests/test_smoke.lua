-- ============================================================================
-- tests/test_smoke.lua · 纯 Lua 冒烟测试（无引擎）
-- 运行：lua5.4 tests/test_smoke.lua   或   python3 devtools/run_lua.py tests/test_smoke.lua
-- 覆盖：Start → 标题页 → 开始 → 移动/打捞/任务链全流程 → 全部弹窗 → 极端数值 → 多种屏幕尺寸
--      每个状态都完整执行一次全部控件的 Render(nvg)，NanoVG 桩对 nil/NaN/越界参数立即报错
-- ============================================================================

package.path = "scripts/?.lua;tests/?.lua;" .. package.path

local Stub = require("stubs/engine_stub")
local UIStub = require("stubs/ui_stub")
package.preload["urhox-libs/UI"] = function() return UIStub end

local VG = {}           -- 假的 NanoVG 上下文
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
-- 1. 启动 + 标题页（idle）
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

Frames(30)
RenderAll("title")
Check(Hud.IsBlocking(), "title blocks input")
Check(State.playing == false, "not playing on title")
local hpBefore = State.data.water
Frames(120)
Check(State.data.water == hpBefore, "no survival decay on title")

-- ---------------------------------------------------------------------------
-- 2. 开始游戏
-- ---------------------------------------------------------------------------
local startBtn = FindText(Config.Text.start)
Check(startBtn ~= nil, "start button exists")
UIStub.Click(startBtn)
Check(State.playing, "playing after start")
Check(not Hud.IsBlocking(), "no blocking after start")
Frames(10)
RenderAll("start")

-- 首个木箱在打捞范围内，按钮应发光
Check(World.HasTargetInRange(), "first crate in range at spawn")

-- ---------------------------------------------------------------------------
-- 3. 打捞全流程（任务 1：打捞 1 次）
-- ---------------------------------------------------------------------------
local salvageBtn = UIStub.Find(function(w) return w.props.kind == "hand" and w.props.onClick ~= nil end)
Check(salvageBtn ~= nil, "salvage button exists")
UIStub.Click(salvageBtn)
Check(World.IsBusy(), "hook thrown")
for _ = 1, 80 do
    Frames(1)
    RenderAll("hook")
end
Check(not World.IsBusy(), "hook finished")
Check(State.Count("wood") >= 1 and State.Count("coin") >= 3, "crate loot added")
Frames(100)   -- 任务完成动效 + 切换
Check(State.data.quest == 2, "quest advanced to 2 (got " .. State.data.quest .. ")")

-- ---------------------------------------------------------------------------
-- 4. 移动（摇杆 + 键盘）+ 连续打捞，直到木材 ≥ 10
-- ---------------------------------------------------------------------------
Stub.keysDown[KEY_W] = true
Frames(120)
Check(World.raft.y > 1, "raft moved north with W (y=" .. string.format("%.2f", World.raft.y) .. ")")
Stub.keysDown[KEY_W] = nil
Stub.keysDown[KEY_A] = true
Frames(30)
Stub.keysDown[KEY_A] = nil
RenderAll("moving")

local guard = 0
while State.data.quest == 2 and guard < 4000 do
    guard = guard + 1
    -- 把最近的漂流物拉到身边，模拟玩家主动靠近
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
    if guard % 25 == 0 then RenderAll("salvage loop") end
end
Frames(100)
Check(State.data.quest == 3, "quest 3 reached (wood=" .. State.Count("wood") .. ")")

-- ---------------------------------------------------------------------------
-- 5. 任务 3：食用椰子（背包弹窗）
-- ---------------------------------------------------------------------------
Frames(300)   -- 引导会保证附近漂来椰子
if State.Count("coconut") == 0 then State.AddItem("coconut", 1) end
State.data.water = 40
Stub.keysPress[KEY_B] = true
Frames(1)
Check(Hud.IsBlocking(), "bag popup opened with B")
RenderAll("bag popup")
local coconutCell = UIStub.Find(function(w)
    if not w.props.onClick then return false end
    for _, k in ipairs(w:GetChildren()) do
        if k.props.kind == "coconut" then return true end
    end
    return false
end)
Check(coconutCell ~= nil, "coconut cell exists")
UIStub.Click(coconutCell)
UIStub.Click(FindText("食用"))
Check(State.data.water > 40, "coconut restored water")
RenderAll("bag after eat")
Stub.keysPress[KEY_ESCAPE] = true
Frames(1)
Check(not Hud.IsBlocking(), "bag closed with ESC")
Frames(100)
Check(State.data.quest == 4, "quest 4 (reach island) reached")
Check(WR.showIslandHint, "island hint shown for reach quest")
RenderAll("island hint")

-- ---------------------------------------------------------------------------
-- 6. 任务 4：驶向小岛（直接推近 + 碰撞）
-- ---------------------------------------------------------------------------
local I = Config.World.island
World.raft.x, World.raft.y = I.x, I.y - I.radius - 6
World.cam.x, World.cam.y = World.raft.x, World.raft.y
Stub.keysDown[KEY_W] = true
Frames(180)
Stub.keysDown[KEY_W] = nil
local d = math.sqrt((World.raft.x - I.x) ^ 2 + (World.raft.y - I.y) ^ 2)
Check(d >= I.radius + 1.2 + Config.Raft.radius - 0.01, "raft does not enter island (d=" .. string.format("%.2f", d) .. ")")
RenderAll("near island")
Frames(100)
Check(State.data.quest == 5, "final quest reached")
RenderAll("final")

-- ---------------------------------------------------------------------------
-- 7. 全部弹窗 + 所有可点击控件
-- ---------------------------------------------------------------------------
for _, name in ipairs({ "bag", "build", "settings" }) do
    Hud.OpenPopup(name)
    Frames(2)
    RenderAll("popup " .. name)
    local clickables = UIStub.FindAll(function(w)
        return w.props.onClick ~= nil and rawget(w, "visible") ~= false and w.props.text ~= Config.Text.start
            and w.props.kind ~= "hand" and w.props.text ~= Config.Text.revive
    end)
    for _, w in ipairs(clickables) do
        UIStub.Click(w)
        Frames(1)
    end
    RenderAll("popup clicks " .. name)
    Stub.keysPress[KEY_ESCAPE] = true
    Frames(1)
end
-- Toggle 回调
local toggles = UIStub.FindAll(function(w) return w.props.onChange ~= nil end)
Check(#toggles == 2, "two toggles in settings")
for _, t in ipairs(toggles) do t.props.onChange(t, false); t.props.onChange(t, true) end

-- ---------------------------------------------------------------------------
-- 8. 极端状态：满级/超大数值/长文本/死亡
-- ---------------------------------------------------------------------------
for _, id in ipairs(Config.ItemOrder) do State.data.inv[id] = 999999 end
State.AddXP(100000)
Check(State.data.level > 6, "level beyond table")
for _, id in ipairs(Config.HudResources) do State.AddItem(id, 1) end
State.data.water, State.data.food = 0, 0
State.data.hp = 0.5
Frames(60)
Check(State.data.dead, "player died")
Check(Hud.IsBlocking(), "death popup blocks")
RenderAll("dead")
UIStub.Click(FindText(Config.Text.revive))
Check(not State.data.dead and State.data.hp > 0, "revived")
Frames(10)
RenderAll("revived")

-- 长帧 / 零帧
Frames(3, 0)
Frames(3, 5.0)
RenderAll("dt extremes")

-- 屏幕尺寸
for _, sz in ipairs({ { 320, 480 }, { 1280, 720 }, { 430, 932 }, { 1, 1 } }) do
    Stub.SetScreen(sz[1], sz[2])
    Frames(2)
    RenderAll("screen " .. sz[1] .. "x" .. sz[2])
end
Stub.SetScreen(390, 844)

-- 世界远距离漫游（浪花网格/哈希在负坐标与大坐标下）
World.raft.x, World.raft.y = -5000, 7000
World.cam.x, World.cam.y = -5000, 7000
Frames(30)
RenderAll("far away")
for _, s in ipairs(World.debris) do
    Check(s.x == s.x and s.y == s.y, "debris position finite")
end

-- 全部图标：多尺寸 + 透明度
local kinds = 0
for kind in pairs(Icons.KINDS) do
    Icons.Draw(VG, kind, 0, 0, 64, 64, 1)
    Icons.Draw(VG, kind, 10, 10, 1, 1, 0.5)
    Icons.Draw(VG, kind, 10, 10, 0, 0, 1)
    kinds = kinds + 1
end
Icons.Draw(VG, "no_such_icon", 0, 0, 32, 32, 1)
Check(kinds >= 25, "icon kinds (" .. kinds .. ")")

-- 配置交叉检查
for _, t in ipairs(Config.DebrisOrder) do
    Check(Config.DebrisTypes[t] ~= nil, "debris type " .. t)
    for _, l in ipairs(Config.DebrisTypes[t].loot) do Check(Config.Items[l[1]] ~= nil, "loot item " .. l[1]) end
end
for _, id in ipairs(Config.ItemOrder) do Check(Icons.KINDS[Config.Items[id].icon] ~= nil, "item icon " .. id) end
for _, b in ipairs(Config.Builds) do
    Check(Icons.KINDS[b.icon] ~= nil, "build icon " .. b.id)
    for _, c in ipairs(b.cost) do Check(Config.Items[c[1]] ~= nil, "build cost item " .. c[1]) end
end
for _, q in ipairs(Config.Quests) do
    if q.item then Check(Config.Items[q.item] ~= nil, "quest item " .. q.item) end
end

Check(UIStub.log.setRoot == 1, "SetRoot called exactly once")
Check(UIStub.log.clearChildren == 0 and UIStub.log.destroy == 0, "no ClearChildren/Destroy at runtime")

-- ---------------------------------------------------------------------------
-- 9. 像素画布路径：PixelCanvas（渲染目标桩）→ WR.DrawWorld → Present；多种物理分辨率
-- ---------------------------------------------------------------------------
do
    local CS = require("stubs/canvas_stub")
    package.loaded["Game/PixelCanvas"] = nil
    local PixelCanvas = require("Game/PixelCanvas")
    for _, sz in ipairs({ { 1170, 2532 }, { 1080, 2400 }, { 750, 1334 }, { 2560, 1440 }, { 1280, 720 }, { 640, 1136 } }) do
        Stub.SetScreen(sz[1], sz[2])
        local c = PixelCanvas.New()
        Check(c.k >= 2, "canvas k >= 2 @" .. sz[1])
        Check(c.width * c.k >= sz[1] and (c.width - 1) * c.k < sz[1], "canvas width covers screen @" .. sz[1])
        Check(math.min(c.width, c.height) >= 200 and math.min(c.width, c.height) <= 400, "canvas density 200~400 px @" .. sz[1] .. " (" .. c.width .. "x" .. c.height .. ")")
        for _ = 1, 3 do
            Frames(2)
            c:Begin()
            local before = Stub.nvgCalls
            WR.DrawWorld(c.low, c.width, c.height)
            c:Finish()
            c:Present()
            Check(Stub.nvgCalls > before, "world drawn on canvas @" .. sz[1])
        end
        Check(World.view.ppm == math.floor(math.min(c.width, c.height) / Config.View.metersAcross + 0.5), "integer ppm @" .. sz[1])
        -- 画布像素 → UI 像素：WorldView 有画布时只叠加文字并登记映射
        WR.canvas = c
        UIStub.Layout(UIStub.root, 0, 0, sz[1] / 2, sz[2] / 2)
        UIStub.RenderAll(VG)
        Check(math.abs(World.ui.s - c.k / 2) < 1e-6, "ui mapping scale @" .. sz[1])
        local ux, uy = World.ToUI(World.raft.x, World.raft.y)
        Check(ux > 0 and ux < sz[1] / 2 and uy > 0 and uy < sz[2] / 2, "raft maps inside UI @" .. sz[1])
        WR.canvas = nil
        c:Dispose()
        c:Dispose()   -- 幂等
    end
    -- 小岛方向徽标 → UI 文字
    WR.showIslandHint = true
    local c = PixelCanvas.New()
    WR.canvas = c
    c:Begin(); WR.DrawWorld(c.low, c.width, c.height); c:Finish()
    Check(WR.hint ~= nil and WR.hint.dist >= 0, "island hint computed on canvas")
    UIStub.RenderAll(VG)
    WR.canvas = nil
    c:Dispose()
    Stub.SetScreen(390, 844)
    Check(#CS.textures >= 7, "render targets created")
    package.loaded["Game/PixelCanvas"] = nil
end

-- 像素精灵：全部可画、镜像 / 放大不报错
do
    local Sprites = require("Game/Sprites")
    local n = 0
    for name in pairs(Sprites.DEFS) do
        Sprites.Draw(VG, name, 10, 10, false)
        Sprites.Draw(VG, name, 10, 10, true, 3, 128)
        n = n + 1
    end
    Check(n >= 12, "sprite count " .. n)
    local w, h = Sprites.Size("girl_front")
    Check(w == 16 and h == 28, "girl sprite 16x28")
end

Stop()
print(string.format("ALL PASS · %d checks · %d frames · %d nvg calls · %d toasts",
    passed, frames, Stub.nvgCalls, #UIStub.log.toasts))
