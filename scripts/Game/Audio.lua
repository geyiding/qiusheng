-- ============================================================================
-- Game/Audio.lua · BGM + 音效（同名音效 60ms 节流，4 路音源轮转）
-- 首次用户点击（标题页“开始漂流”）后才启动 BGM，符合移动端音频解锁规则。
-- ============================================================================

local Prefs = require("Game/Prefs")

local Audio = {}

local SFX = {
    click   = "audio/sfx_click.wav",
    throw   = "audio/sfx_throw.wav",
    splash  = "audio/sfx_splash.wav",
    pickup  = "audio/sfx_pickup.wav",
    quest   = "audio/sfx_quest.wav",
    bite    = "audio/sfx_bite.wav",
    build   = "audio/sfx_build.wav",
    shark   = "audio/sfx_shark.wav",
    hit     = "audio/sfx_hit.wav",
    harvest = "audio/sfx_harvest.wav",
    levelup = "audio/sfx_levelup.wav",
}
local BGM = "audio/bgm_ocean.wav"
local THROTTLE = 0.06
local POOL = 4

local node_, bgmSrc_
local sfxSrc_ = {}
local sounds_ = {}
local lastPlay_ = {}
local next_ = 1
local clock_ = 0
local ready_ = false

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

function Audio.Update(dt)
    clock_ = clock_ + dt
end

return Audio
