-- ============================================================================
-- 海上求生 · 像素海面与三维登岛场景入口
-- ============================================================================

local UI = require("urhox-libs/UI")
local Config = require("Game/Config")
local State = require("Game/State")
local World = require("Game/World")
local WorldRender = require("Game/WorldRender")
local Hud = require("Game/Hud")
local Audio = require("Game/Audio")
local DayNight = require("Game/DayNight")
local Prefs = require("Game/Prefs")
local PixelCanvas = require("Game/PixelCanvas")
local Save = require("Game/Save")
local AdService = require("Game/AdService")
local Island = require("Game/Island")
local PalmScene = require("Game/PalmScene")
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


function Start()
    print("=== [海上求生] Start ===")
    pcall(function() graphics.windowTitle = "海上求生" end)
    pcall(function() engine.pauseMinimized = true end)
    math.randomseed(os.time())

    Prefs.Load()

    scene_ = Scene()
    Audio.Init(scene_)

    local boldPath = "Fonts/MiSans-Bold.ttf"
    local checked, available = pcall(function() return cache:Exists(boldPath) end)
    if not checked or not available then boldPath = "Fonts/MiSans-Regular.ttf" end
    UI.Init({
        theme = "default-dark",
        fonts = {
            { family = "sans", weights = { normal = "Fonts/MiSans-Regular.ttf", bold = boldPath } },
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
    State.On("level", function() Audio.Play("levelup", 0.78); Save.SaveLocal() end)
    State.On("build", function() Audio.Play("build", 0.72); Save.SaveLocal() end)
    State.On("thunder", function() Audio.Play("thunder", 0.78) end)
    State.On("equip", function() Audio.Play("equip", 0.72) end)
    State.On("sharkBite", function() Audio.Play("shark_bite",.78) end)
    State.On("whirlpool", function() Audio.Play("whirlpool",.64) end)
    State.On("useTelescope", function()
        Audio.Play("map", 0.72)
        local ok, isl = World.UseTelescope()
        if ok then
            Hud.Toast(isl and ("望远镜发现：" .. isl.name) or "望远镜已照亮周边海域", "info")
        end
    end)
    State.On("useBottle", function()
        Audio.Play("map", 0.72)
        local spot = World.SpawnBottleTreasure()
        if spot then
            Hud.Toast(string.format("海图标注藏宝点 (%d, %d)", spot.x, spot.y), "info")
        end
    end)
    State.On("catRescue", function()
        Audio.Play("cat", 0.80)
        WorldRender.TriggerCatBubble("coconut")
        Hud.Toast("橘子叼来椰子与烤鱼急救！", "ok")
    end)
    State.On("catFeed", function()
        Audio.Play("cat", 0.55)
        WorldRender.TriggerCatBubble("fish_cooked")
    end)
    State.On("merchantAid", function()
        Audio.Play("merchant_bell", 0.78)
        Hud.Toast("老海叔飘来急用补给护你脱险！", "ok")
    end)
    State.On("rawSick", function()
        Audio.Play("deny", 0.72)
        Hud.Toast("生食略伤胃，点左上状态看解法", "warn")
    end)
    State.On("towHome", function()
        Audio.Play("splash", 0.70)
        Hud.Toast("拖船已把竹筏护送回原点海湾", "ok")
    end)
    State.On("treasureFound", function(coin)
        Audio.Play("coin", 0.82)
        Hud.Toast("挖出海底秘宝！金币 +" .. tostring(coin or 0), "ok")
    end)
    State.On("zoneChanged", function(biome)
        local z = Config.World and Config.World.zones and Config.World.zones[biome]
        if z then Hud.Toast("进入：" .. z.name, "info") end
    end)
    State.On("useRadioBeacon", function()
        Audio.Play("map", 0.78)
        local ok, tgt = World.UseRadioBeacon()
        if ok and tgt then
            Hud.Toast("电台锁定：" .. tgt.name, "ok")
        else
            Hud.Toast("群岛已全数探明！", "info")
        end
    end)
    State.On("radioLock", function(tgt)
        Audio.Play("map", 0.72)
    end)
    State.On("lighthouseLit", function(lh)
        Audio.Play("lighthouse", 0.85)
        WorldRender.TriggerHealVfx()
        Hud.Toast("点亮：" .. (lh and lh.name or "古灯塔"), "ok")
    end)
    State.On("warp", function(lh)
        Audio.Play("warp", 0.85)
        Hud.Toast("已跃迁至 " .. (lh and lh.name or "灯塔"), "ok")
    end)
    State.On("whaleSpot", function(kind)
        Audio.Play("whale", 0.82)
        Hud.Toast(kind == "collect" and "拾取深海龙涎香！" or "远处蓝鲸群正游过！", "ok")
    end)
    State.On("geyserHarvest", function()
        Audio.Play("lava", 0.78)
        Hud.Toast("采集黑曜石与硫磺！", "ok")
    end)
    State.On("icebergMine", function(qty)
        Audio.Play("ice_crack", 0.78)
        Hud.Toast("凿下极光冰晶×" .. tostring(qty or 2), "ok")
    end)
    State.On("ghostTrade", function(out)
        Audio.Play("ghost_bell", 0.80)
        Hud.Toast(out == "ghost_lantern" and "换得幽灵提灯！" or "换得深渊古印！", "ok")
    end)
    State.On("krakenRepel", function(done)
        Audio.Play(done and "levelup" or "hit", 0.85)
        Hud.Toast(done and "击退海妖夺得深渊宝印！" or "重创海妖触手！", done and "ok" or "info")
    end)
    State.On("landmarkInteract", function(kind)
        local msg = "触发群岛奇观互动！"
        if kind == "coral_altar" then msg = "珊瑚祈福：海钓爆率提升！"
        elseif kind == "mangrove_vault" then msg = "三图腾共鸣！开启沼泽秘藏"
        elseif kind == "windmill" then msg = "风车磨出香甜点心！"
        elseif kind == "bazaar_tavern" then msg = "酒馆热餐：状态全满！"
        elseif kind == "bazaar_dock" then msg = "船坞修整：甲板复原并开图"
        elseif kind == "hotspring" then msg = "地热温泉：回血驱寒解反胃"
        elseif kind == "obsidian_forge" then msg = "炽阳锻炉铸出珍宝！"
        elseif kind == "forge_need" then msg = "锻炉需黑曜矿石×2"
        elseif kind == "cryo_tower" then msg = "供暖塔重启！冰库解封"
        elseif kind == "ruins_vault" then msg = "三石柱激活！神殿宝箱开启" end
        Audio.Play((kind == "obsidian_forge") and "forge" or "heal", 0.80)
        WorldRender.TriggerHealVfx()
        Hud.Toast(msg, "ok")
    end)
    State.On("openBazaarShop", function()
        Audio.Play("merchant_bell", 0.78)
        if Hud.OpenMerchant then Hud.OpenMerchant() end
    end)
    State.On("merchantSpawn", function()
        World.AnchorMerchantNearRaft(true)
    end)
    State.On("dayPhase", function(day)
        if day % Config.Merchant.intervalDay == 0 and not State.data.merchant.active then
            if Island.TryDailyMerchant() then
                Audio.Play("merchant_bell", 0.78)
                Hud.Toast("海上商人小船靠过来了！", "info")
            end
        end
    end)

    State.On("fieldWin",function(index,first,held)
        local info=require("Game/Vintage").flavors[index]
        Audio.Play(first and "vault" or "rare",.69)
        Hud.ShowCardReveal({tier=first and 3 or 2,stars=first and 4 or 3,
            name=info.plant.." ×2",ribbon=first and "发现新种源" or "奇遇收获",
            note=info.event.." · "..Config.Items[info.gift].name..(held and "已寄存" or " ×1"),
            drawArt=function(vg,x,y,w,h) require("Game/UIKit").Draw(vg,"bloom"..index,x,y,w,h,1) end})
    end)
    State.On("islandLoot", function(items,source,tier)
        require("Game/FindFX").show(items,source,tier,Hud.ShowCardReveal)
    end)
    State.On("palmSave", function() Save.SaveLocal() end)
    State.On("palmNotice", function(message, sound)
        Audio.Play(sound, .76)
        Hud.Toast(message, sound == "hit" and "warning" or "success")
    end)
    ApplyQuestGuide()
    State.On("reset", function()
        PalmScene.close(canvas_)
        local isl=State.data.island
        local id=isl.active3d or (isl.palm and isl.palm.position and "near_1")
        World.Init()
        if id and Island.Supports3D(id) then
            World.EnterIsland(id, true)
        end
    end)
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
        if World.mode == "island" and State.playing and not blocking then
            Island.Update(dt)
        end
        State.SetIslandDist(World.islandDist)
        if not blocking then State.Tick(dt) end
    end

    if State.playing and not blocking then require("Game/Vintage").update(dt) end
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
    Audio.SyncWeather(State.data.dayNight.weather, World.mode, dt, State.playing and not blocking)
    local room=Hud.AudioRoom()
    local location=room or (World.mode=="island" and Island.activeId or World.mode)
    Audio.SyncScene(dt,location,State.playing and (room~=nil or not blocking),room~=nil,DayNight.GetPhase()=="night")
    Audio.Update(dt)
    Hud.Update(dt)
    if World.OnPalm() and renderer and Quaternion then PalmScene.update(World.cam)
    else PalmScene.close(canvas_) end
end

function HandleWorldDraw()
    local c = canvas_
    if not c or PalmScene.scene then return end
    c:Begin()
    WorldRender.DrawWorld(c.low, c.width, c.height)
    c:Finish()
end

function HandleWorldPresent()
    if canvas_ then canvas_:Present() end
end

function Stop()
    if State.playing then Save.SaveLocal() end
    PalmScene.close(canvas_)
    if canvas_ then
        canvas_:Dispose()
        canvas_ = nil
        WorldRender.canvas = nil
    end
    UI.Shutdown()
end
