-- ============================================================================
-- Game/Audio.lua · 海面底声、天气、双层环境声与按需加载的短音效
-- 首次用户点击（标题页“开始漂流”）后才启动 BGM，符合移动端音频解锁规则。
-- ============================================================================

local Prefs = require("Game/Prefs")

local Audio = {}

local SFX = {
    click         = "audio/sfx_click.wav",
    throw         = "audio/sfx_throw.wav",
    splash        = "audio/sfx_splash.wav",
    pickup        = "audio/sfx_pickup.wav",
    quest         = "audio/sfx_quest.wav",
    bite          = "audio/sfx_bite.wav",
    build         = "audio/sfx_build.wav",
    shark         = "audio/sfx_shark.wav",
    hit           = "audio/sfx_hit.wav",
    harvest       = "audio/sfx_harvest.wav",
    levelup       = "audio/sfx_levelup.wav",
    thunder       = "audio/sfx_thunder.wav",
    coin          = "audio/sfx_coin.wav",
    cook          = "audio/sfx_cook.wav",
    reel          = "audio/sfx_reel.wav",
    escape        = "audio/sfx_escape.wav",
    cat           = "audio/sfx_cat.wav",
    merchant_bell = "audio/sfx_merchant_bell.wav",
    bubble        = "audio/sfx_bubble.wav",
    deny          = "audio/sfx_deny.wav",
    equip         = "audio/sfx_equip.wav",
    heal          = "audio/sfx_heal.wav",
    map           = "audio/sfx_map.wav",
    shark_bite    = "audio/sfx_shark_bite.wav",
    dig           = "audio/sfx_dig.wav",
    pry           = "audio/sfx_pry.wav",
    bigwin        = "audio/sfx_bigwin.wav",
    shell_pop     = "audio/sfx_shell_pop.wav",
    upgrade       = "audio/sfx_upgrade.wav",
    order_done    = "audio/sfx_order_done.wav",
    fish_jump     = "audio/sfx_fish_jump.wav",
    rescue        = "audio/sfx_rescue.wav",
}
local function clip(name) return "audio/foley/"..name..".wav" end
for key in ([[
    axe knife spear trident hammer bow crossbow pistol shotgun whip staff crit roll
    flame frost spark venom drain pour seal glass page water pluck feed case soil
    blend miss forge collect rare vault vortex step crunch swamp wood
]]):gmatch("%S+") do SFX[key]=clip(key) end
local aliases={lighthouse="upgrade",whale="rescue",whirlpool="vortex",lava="flame",
    ice_crack="frost",warp="map",ghost_bell="merchant_bell"}
local trim={deny=.32,bigwin=.53,click=.64,cat=.55,merchant_bell=.57,escape=.61,
    shark_bite=1.15,harvest=1.1,build=1.23,hit=.82,coin=.84,order_done=.72}
local gap={crit=.115,hit=.078,collect=.12,rare=.28,vault=.65,coin=.19,
    step=.16,crunch=.16,swamp=.16,wood=.16,deny=.18,shark_bite=.35}
local BGM = "audio/bgm_ocean.wav"
local RAIN_LOOP = "audio/sfx_rain_loop.wav"
local THROTTLE = 0.06
local POOL = 8
local beds={}
local seaGain=.36
-- Two independently fading layers. A shared sample can stay running between
-- locations. Mixing does not consume gameplay RNG.
local scenes={
    near_1={"grove",.29,"sails",.085}, calm_lighthouse={"sails",.32,"gale",.09},
    near_2={"sails",.14,"tank",.17}, kelp_mangrove={"fen",.31,"tank",.095},
    mid_1={"grove",.20,"fen",.19}, deep_bazaar={"sails",.23},
    volcano_1={"magma",.35,"gale",.10}, glacier_1={"gale",.34},
    storm_1={"gale",.32,"sails",.23}, wind={"sails",.29,"grove",.105},
    reef={"tank",.22,"sails",.19}, cache={"gale",.18,"fen",.19},
    dive={"tank",.39}, aquarium={"tank",.32}, museum={"sails",.07},
    botany={"grove",.18}, brewery={"magma",.14,"tank",.16}, cellar={"gale",.066},
}

local node_, bgmSrc_, weatherSrc_
local sfxSrc_ = {}
local sounds_ = {}
local lastPlay_ = {}
local next_ = 1
local clock_ = 0
local ready_ = false
local weatherGain_ = 0
local weatherPlaying_ = false

local function LoadSound(path)
    if sounds_[path] ~= nil then return sounds_[path] or nil end
    local s = cache:GetResource("Sound", path)
    sounds_[path] = s or false
    if not s then print("[Audio] missing sound:", path) end
    return s
end

function Audio.Init(scene)
    ready_,weatherPlaying_,weatherGain_,seaGain=false,false,0,.36
    sfxSrc_,sounds_,lastPlay_,beds={},{},{},{}
    next_,clock_=1,0
    local ok, err = pcall(function()
        node_ = scene:CreateChild("Audio")
        bgmSrc_ = node_:CreateComponent("SoundSource")
        bgmSrc_.soundType = SOUND_MUSIC
        bgmSrc_.gain = seaGain
        for i = 1, POOL do
            local s = node_:CreateComponent("SoundSource")
            s.soundType = SOUND_EFFECT
            s.gain = 0.8
            sfxSrc_[i] = s
        end
        weatherSrc_ = node_:CreateComponent("SoundSource")
        weatherSrc_.soundType = SOUND_EFFECT
        weatherSrc_.gain = 0
        for i=1,2 do
            local src=node_:CreateComponent("SoundSource")
            src.soundType=SOUND_EFFECT
            src.gain=0
            beds[i]={src=src,gain=0}
        end
        LoadSound(SFX.click)
        ready_ = true
    end)
    if not ok then print("[Audio] init failed:", err) end
    Audio.ApplyPrefs()
end

function Audio.ApplyPrefs()
    local ok, err = pcall(function()
        audio:SetMasterGain(SOUND_MUSIC, Prefs.data.music and 1.0 or 0.0)
        audio:SetMasterGain(SOUND_EFFECT, Prefs.data.sfx and 1.0 or 0.0)
        if not Prefs.data.sfx then
            for _,src in ipairs(sfxSrc_) do src:Stop() end
            if weatherPlaying_ then weatherSrc_:Stop() end
            weatherPlaying_,weatherGain_=false,0
            for _,b in ipairs(beds) do
                if b.key then b.src:Stop() end
                b.gain,b.key,b.src.gain=0,nil,0
            end
        end
    end)
    if not ok then print("[Audio] apply prefs failed:", err) end
end

function Audio.StartBgm()
    if not ready_ or not bgmSrc_ then return end
    local s = LoadSound(BGM)
    if not s then return end
    pcall(function()
        s.looped = true
        bgmSrc_:Play(s)
    end)
end

function Audio.Play(name, gain)
    if not ready_ or not Prefs.data.sfx then return end
    name=aliases[name] or name
    local path = SFX[name]
    if not path then return end
    local last = lastPlay_[name]
    if last and clock_ - last < (gap[name] or THROTTLE) then return end
    lastPlay_[name] = clock_
    local s = LoadSound(path)
    if not s then return end
    local src = sfxSrc_[next_]
    next_ = next_ % POOL + 1
    local ok,err=pcall(function()
        src.gain = math.min(1,(gain or .8)*(trim[name] or 1))
        src:Play(s)
    end)
    if not ok then print("[Audio] play failed:",name,err) end
end

local function syncBed(b,key,level,dt)
    local changing=b.key~=key
    local target=changing and 0 or level
    if not changing and b.gain==target then return end
    b.gain=b.gain+(target-b.gain)*math.min(1,dt*(changing and 13 or 5))
    if math.abs(target-b.gain)<.002 then b.gain=target end
    b.src.gain=b.gain
    if changing and b.gain==0 then
        if b.key then b.src:Stop() end
        b.key=key
        if key then
            local s=LoadSound(clip(key))
            if s then s.looped=true;b.src:Play(s) end
        end
    end
end

function Audio.SyncScene(dt,location,active,indoors,night)
    if not ready_ then return end
    local profile=scenes[location]
    local base=not active and .14 or indoors and .055 or location=="dive" and .08 or profile and .16 or .36
    if not active or not Prefs.data.sfx then profile=nil end
    if math.abs(seaGain-base)>.001 then
        seaGain=seaGain+(base-seaGain)*math.min(1,dt*4)
        bgmSrc_.gain=seaGain
    end
    for i,b in ipairs(beds) do
        local key=profile and profile[i*2-1]
        if night and key=="grove" and not indoors and location~="mid_1" then key="fen" end
        syncBed(b,key,profile and profile[i*2] or 0,dt)
    end
end

function Audio.SyncWeather(weather, mode, dt, active)
    if not ready_ or not weatherSrc_ then return end
    local tgt = 0
    if active and Prefs.data.sfx and mode ~= "dive" then
        if weather == "storm" then
            tgt = 0.62
        elseif weather == "rain" then
            tgt = 0.36
        end
    end
    local rate = math.min(1, (dt or 0.016) * 2.5)
    weatherGain_ = weatherGain_ + (tgt - weatherGain_) * rate
    if tgt == 0 and weatherGain_ < 0.005 then weatherGain_ = 0 end

    if weatherGain_ > 0.01 then
        if not weatherPlaying_ then
            local s = LoadSound(RAIN_LOOP)
            if s then
                pcall(function()
                    s.looped = true
                    weatherSrc_.gain = weatherGain_
                    weatherSrc_:Play(s)
                    weatherPlaying_ = true
                end)
            end
        else
            pcall(function() weatherSrc_.gain = weatherGain_ end)
        end
    elseif weatherPlaying_ then
        pcall(function() weatherSrc_:Stop() end)
        weatherPlaying_ = false
    end
end

function Audio.Update(dt)
    clock_ = clock_ + dt
end

return Audio
