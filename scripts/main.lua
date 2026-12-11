-- ============================================================================
-- 海上求生 · 入口（2D 俯视像素海面 + 像素航海暖木风 UI）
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
local Save = require("Game/Save")
local AdService = require("Game/AdService")
local Island = require("Game/Island")
local AdminAccess = require("Game/AdminAccess")
local DevConsole = require("Game/DevConsole")

local scene_ = nil
local canvas_ = nil
local guideTimer_ = 0

local function ApplyQuestGuide()
    local q = Config.Quests[State.data.quest]
    if not q then return end
    if q.type == "use" and q.item == "coconut" and State.Count("coconut") <= 0 then
        World.EnsureDebrisType("coconut")
    elseif q.type ~= "use" then
        World.ClearBoost()
    end
    WorldRender.showIslandHint = (q.type == "reach" or q.type == "none" or (State.data.quest >= 10))
end

_G.__UI_DEBUG_POPUP = "status"  -- DEBUG-ONLY
_G.__FAKE_UID = "675344608"  -- DEBUG-ONLY 模拟登录

function Start()
    print("=== [海上求生] Start ===")
    pcall(function() graphics.windowTitle = "海上求生" end)
    pcall(function() engine.pauseMinimized = true end)
    math.randomseed(os.time())

    Prefs.Load()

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
    State.On("questDone", function() Save.SaveLocal() end)
    State.On("level", function() Save.SaveLocal() end)
    State.On("build", function() Save.SaveLocal() end)
    State.On("dayPhase", function(day)
        if day % Config.Merchant.intervalDay == 0 and not State.data.merchant.active then
            Island.SpawnMerchant()
            Hud.Toast("海上商人小船靠过来了！", "info")
        end
    end)

    ApplyQuestGuide()
    Save.StartupSync()

    SubscribeToEvent("Update", "HandleUpdate")
    print("=== [海上求生] Start complete ===")
end

function HandleUpdate(eventType, eventData)
    local dt = eventData["TimeStep"]:GetFloat()
    if dt > 0.05 then dt = 0.05 end

    local blocking = Hud.IsBlocking() or State.data.dead
    local mx, my = 0, 0
    if not blocking then mx, my = Hud.GetMove() end
    local steps = (AdminAccess.IsAdmin() and not blocking) and DevConsole.GetTimeScale() or 1
    for _ = 1, steps do
        World.Update(dt, mx, my, State.playing and not blocking)
        State.SetIslandDist(World.islandDist)
        if not blocking then State.Tick(dt) end
    end

    local _, _, _, primaryReady = World.GetPrimaryAction()
    local glow = (not blocking) and primaryReady
    Hud.SetSalvageReady(glow)

    guideTimer_ = guideTimer_ + dt
    if guideTimer_ > 4 then
        guideTimer_ = 0
        ApplyQuestGuide()
    end

    AdService.Update(dt)
    Save.Update(dt, State.playing and not blocking)
    Audio.Update(dt)
    Hud.Update(dt)
end

function HandleWorldDraw()
    local c = canvas_
    if not c then return end
    c:Begin()
    WorldRender.DrawWorld(c.low, c.width, c.height)
    c:Finish()
end

function HandleWorldPresent()
    if canvas_ then canvas_:Present() end
end

function Stop()
    if State.playing then Save.SaveLocal() end
    if canvas_ then
        canvas_:Dispose()
        canvas_ = nil
        WorldRender.canvas = nil
    end
    UI.Shutdown()
end
