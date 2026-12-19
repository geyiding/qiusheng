-- ============================================================================
-- Game/Audio.lua · BGM + 音效（同名音效 60ms 节流，4 路音源轮转）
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
    lighthouse    = "audio/sfx_upgrade.wav",
    whale         = "audio/sfx_rescue.wav",
    whirlpool     = "audio/sfx_splash.wav",
    lava          = "audio/sfx_cook.wav",
    ice_crack     = "audio/sfx_hit.wav",
    forge         = "audio/sfx_pry.wav",
    warp          = "audio/sfx_map.wav",
    ghost_bell    = "audio/sfx_merchant_bell.wav",
    dig           = "audio/sfx_dig.wav",
    pry           = "audio/sfx_pry.wav",
    bigwin        = "audio/sfx_bigwin.wav",
    shell_pop     = "audio/sfx_shell_pop.wav",
    upgrade       = "audio/sfx_upgrade.wav",
    order_done    = "audio/sfx_order_done.wav",
    fish_jump     = "audio/sfx_fish_jump.wav",
    rescue        = "audio/sfx_rescue.wav",
}
local BGM = "audio/bgm_ocean.wav"
local RAIN_LOOP = "audio/sfx_rain_loop.wav"
local THROTTLE = 0.06
local POOL = 4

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
    local ok, err = pcall(function()
        node_ = scene:CreateChild("Audio")
        bgmSrc_ = node_:CreateComponent("SoundSource")
        bgmSrc_.soundType = SOUND_MUSIC
        bgmSrc_.gain = 0.55
        for i = 1, POOL do
            local s = node_:CreateComponent("SoundSource")
            s.soundType = SOUND_EFFECT
            s.gain = 0.8
            sfxSrc_[i] = s
        end
        weatherSrc_ = node_:CreateComponent("SoundSource")
        weatherSrc_.soundType = SOUND_EFFECT
        weatherSrc_.gain = 0
        LoadSound(RAIN_LOOP)
        for _, p in pairs(SFX) do LoadSound(p) end
        ready_ = true
    end)
    if not ok then print("[Audio] init failed:", err) end
    Audio.ApplyPrefs()
end

function Audio.ApplyPrefs()
    local ok, err = pcall(function()
        audio:SetMasterGain(SOUND_MUSIC, Prefs.data.music and 1.0 or 0.0)
        audio:SetMasterGain(SOUND_EFFECT, Prefs.data.sfx and 1.0 or 0.0)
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
    if not ready_ then return end
    local path = SFX[name]
    if not path then return end
    local last = lastPlay_[name]
    if last and clock_ - last < THROTTLE then return end
    lastPlay_[name] = clock_
    local s = LoadSound(path)
    if not s then return end
    local src = sfxSrc_[next_]
    next_ = next_ % POOL + 1
    pcall(function()
        src.gain = gain or 0.8
        src:Play(s)
    end)
end

function Audio.SyncWeather(weather, mode, dt, active)
    if not ready_ or not weatherSrc_ then return end
    local tgt = 0
    if active and mode ~= "dive" then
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
