-- ============================================================================
-- 海上求生 · Demo 入口（2D 俯视 · 美术定调版）
-- 竖屏 (portrait) 配置见 .project/project.json -> taptap_publish.screen_orientation
--
-- 模块分工（详见 docs/策划方案.md §9 技术架构）：
--   Game/Config       全部数值、调色板、文案（数据驱动）
--   Game/State        玩家数据 + 任务 + 事件总线（纯 Lua）
--   Game/World        2D 海面世界逻辑：木筏、漂流物、打捞、镜头（纯 Lua）
--   Game/WorldRender  像素画绘制世界（画在 PixelCanvas 低分辨率画布上，位于 HUD 之下）
--   Game/PixelCanvas  低分辨率渲染目标 + 整数倍最近邻上屏（像素画的“像素感”来源）
--   Game/Sprites      手点像素精灵（主角、小猫、海鸥…）
--   Game/Hud          HUD / 弹窗 / 标题页
--   Game/Widgets      自定义控件：属性条、摇杆、圆按钮、特效层
--   Game/Icons        程序化图标
--   Game/Audio        BGM + 音效；Game/Prefs 音乐/音效偏好
-- ============================================================================

local UI = require("urhox-libs/UI")
local Config = require("Game/Config")
local State = require("Game/State")
local World = require("Game/World")
local WorldRender = require("Game/WorldRender")
local Hud = require("Game/Hud")
local Audio = require("Game/Audio")
local Prefs = require("Game/Prefs")
local PixelCanvas = require("Game/PixelCanvas")

local scene_ = nil
local canvas_ = nil
local guideTimer_ = 0

-- ---------------------------------------------------------------------------
-- 任务 → 世界引导（例如“食用椰子”时保证附近漂来椰子；“驶向小岛”时显示方向指示）
-- ---------------------------------------------------------------------------
local function ApplyQuestGuide()
    local q = Config.Quests[State.data.quest]
    if not q then return end
    if q.type == "use" and q.item == "coconut" and State.Count("coconut") <= 0 then
        World.EnsureDebrisType("coconut")
    elseif q.type ~= "use" then
        World.ClearBoost()
    end
    WorldRender.showIslandHint = (q.type == "reach" or q.type == "none")
end

function Start()
    print("=== [海上求生] Start ===")
    pcall(function() graphics.windowTitle = "海上求生" end)
    pcall(function() engine.pauseMinimized = true end)
    math.randomseed(os.time())

    Prefs.Load()

    -- 场景只用于挂音源（世界由 NanoVG 画在像素画布上；画布自带一个只显示画面的正交视口）
    scene_ = Scene()
    Audio.Init(scene_)

    UI.Init({
        theme = "default-dark",
        fonts = {
            { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf", bold = "Fonts/MiSans-Bold.ttf" } },
        },
        scale = UI.Scale.DEFAULT,
    })
    print("[main] UI ready, screen=" .. graphics:GetWidth() .. "x" .. graphics:GetHeight() .. " dpr=" .. tostring(graphics:GetDPR()))

    -- 像素画布：失败（如渲染目标不可用）时 WorldView 退回到 UI 上下文里放大绘制，玩法不受影响
    local ok, c = pcall(PixelCanvas.New)
    if ok and c then
        canvas_ = c
        WorldRender.canvas = c
        SubscribeToEvent(c.low, "NanoVGRender", "HandleWorldDraw")
        SubscribeToEvent(c.screen, "NanoVGRender", "HandleWorldPresent")
    else
        print("[main] PixelCanvas unavailable, fallback to UI draw: " .. tostring(c))
    end

    World.Init()
    World.onThrow = function() Audio.Play("throw") end
    World.onSplash = function() Audio.Play("splash") end
    World.onSalvaged = function(t, sx, sy) Hud.OnSalvaged(t, sx, sy) end

    Hud.Init({
        onSalvage = function()
            if State.data.dead then return false, "busy" end
            return World.TrySalvage()
        end,
    }, WorldRender.View({}))

    State.On("quest", function() ApplyQuestGuide() end)
    ApplyQuestGuide()

    SubscribeToEvent("Update", "HandleUpdate")
    print("=== [海上求生] Start complete ===")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    if dt > 0.05 then dt = 0.05 end   -- 切后台回来等长帧：钳制，避免穿模/瞬间饿死

    local blocking = Hud.IsBlocking() or State.data.dead
    local mx, my = 0, 0
    if not blocking then mx, my = Hud.GetMove() end
    World.Update(dt, mx, my)
    State.SetIslandDist(World.islandDist)
    if not blocking then State.Tick(dt) end

    Hud.SetSalvageReady(World.HasTargetInRange() and not blocking)

    guideTimer_ = guideTimer_ + dt
    if guideTimer_ > 4 then
        guideTimer_ = 0
        ApplyQuestGuide()
    end

    Audio.Update(dt)
    Hud.Update(dt)
end

--- 像素画布：先在低分辨率渲染目标上画世界
function HandleWorldDraw()
    local c = canvas_
    if not c then return end
    c:Begin()
    WorldRender.DrawWorld(c.low, c.width, c.height)
    c:Finish()
end

--- 像素画布上屏（画面由全屏四边形最近邻采样显示）
function HandleWorldPresent()
    if canvas_ then canvas_:Present() end
end

function Stop()
    if canvas_ then
        canvas_:Dispose()
        canvas_ = nil
        WorldRender.canvas = nil
    end
    UI.Shutdown()
end
