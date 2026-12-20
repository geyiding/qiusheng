-- ============================================================================
-- Game/Widgets.lua · 美化后自定义 NanoVG 控件（零分配渲染）
--   Icon        像素图标
--   StatBar     木框黄铜铆钉属性条（平滑过渡 + 恢复闪光 + 低值红警）
--   Joystick    航海罗盘麻绳浮动摇杆
--   RoundButton 雕花木框/鎏金圆按钮（呼吸光 + 按压缩放）
--   TensionBar  钓鱼拉扯张力条
--   FxLayer     全屏特效层：资源飞入、飘字（对象池）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Icons = require("Game/Icons")
local UIKit = require("Game/UIKit")
local Config = require("Game/Config")

local W = {}

local ALIGN_CENTER = NVG_ALIGN_CENTER or 2
local ALIGN_MIDDLE = NVG_ALIGN_MIDDLE or 16
local floor, min, max = math.floor, math.min, math.max

local function Clamp01(v)
    if v < 0 then return 0 elseif v > 1 then return 1 end
    return v
end

-- ---------------------------------------------------------------------------
-- Icon
-- ---------------------------------------------------------------------------
local Icon = UI.Widget:Extend("SeaIcon")

function Icon:Init(props)
    props = props or {}
    if props.size then
        props.width = props.width or props.size
        props.height = props.height or props.size
    end
    props.pointerEvents = props.pointerEvents or "none"
    props.flexShrink = props.flexShrink or 0
    UI.Widget.Init(self, props)
    self.kind_ = props.kind
    self.alpha_ = props.alpha or 1
end

function Icon:SetKind(kind)
    self.kind_ = kind
end

function Icon:SetIconAlpha(a)
    self.alpha_ = a
end

function Icon:Render(nvg)
    local l = self:GetAbsoluteLayout()
    Icons.Draw(nvg, self.kind_, l.x, l.y, l.w, l.h, self.alpha_)
end

W.Icon = Icon

-- ---------------------------------------------------------------------------
-- StatBar：木框槽 + 渐变液柱 + 顶部高光 + 低值红色脉冲
-- ---------------------------------------------------------------------------
local StatBar = UI.Widget:Extend("SeaStatBar")

function StatBar:Init(props)
    props = props or {}
    props.width = props.width or Config.UI.barWidth
    props.height = props.height or Config.UI.barHeight
    props.pointerEvents = "none"
    props.flexShrink = 0
    UI.Widget.Init(self, props)
    self.target_ = Clamp01(props.initial or 1)
    self.shown_ = self.target_
    self.c1_ = props.color or { 255, 255, 255, 255 }
    self.c2_ = props.color2 or self.c1_
    self.warnThresh_ = props.warnThresh or 0.35
    self.critThresh_ = props.critThresh or 0.25
    self.flash_ = 0
    self.warn_ = false
    self.crit_ = false
    self.draining_ = false
    self.clock_ = 0
end

function StatBar:SetValue(v)
    v = Clamp01(v or 0)
    if self.target_ and v > self.target_ + 0.02 then self.flash_ = 1 end
    self.target_ = v
    self.warn_ = v <= self.warnThresh_
    self.crit_ = v <= self.critThresh_
end

function StatBar:SetDraining(on)
    self.draining_ = on == true
end

function StatBar:Step(dt)
    self.clock_ = self.clock_ + dt
    local d = self.target_ - self.shown_
    if math.abs(d) < 0.001 then
        self.shown_ = self.target_
    else
        self.shown_ = self.shown_ + d * min(1, dt * 6)
    end
    if self.flash_ > 0 then self.flash_ = max(0, self.flash_ - dt * 2.5) end
end

function StatBar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h
    local r = h * 0.5
    -- 深木凹槽底
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, nvgRGBA(58, 34, 18, 235))
    nvgFill(nvg)
    local fw = max(0, (w - 2) * self.shown_)
    if fw > 1 then
        local c1, c2 = self.c1_, self.c2_
        if self.crit_ then
            local cp = 0.5 + 0.5 * math.sin(self.clock_ * 8.5)
            c1 = { floor(c1[1] + (255 - c1[1]) * cp * 0.65), floor(c1[2] * (1 - cp * 0.35)), floor(c1[3] * (1 - cp * 0.35)) }
            c2 = { floor(c2[1] + (245 - c2[1]) * cp * 0.55), floor(c2[2] * (1 - cp * 0.45)), floor(c2[3] * (1 - cp * 0.45)) }
        end
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + 1, y + 1, fw, h - 2, max(1, r - 1))
        nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y, x, y + h,
            nvgRGBA(c1[1], c1[2], c1[3], 255), nvgRGBA(c2[1], c2[2], c2[3], 255)))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + 3, y + 2, max(0, fw - 4), max(1, h * 0.26), r * 0.5)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 105))
        nvgFill(nvg)
        if self.draining_ and fw > 3 then
            local dp = 0.45 + 0.55 * (0.5 + 0.5 * math.sin(self.clock_ * 9.0))
            nvgBeginPath(nvg)
            nvgRect(nvg, x + 1 + fw - 3, y + 1, 3, h - 2)
            nvgFillColor(nvg, nvgRGBA(255, 232, 224, floor(240 * dp)))
            nvgFill(nvg)
        end
    end
    -- 暖木/黄铜边框（先画底框，再叠红警描边，确保告警始终置顶）
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, nvgRGBA(226, 184, 122, 220))
    nvgStrokeWidth(nvg, 1.3)
    nvgStroke(nvg)
    if self.flash_ > 0 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 2, y - 2, w + 4, h + 4, r + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 248, 200, floor(210 * self.flash_)))
        nvgStrokeWidth(nvg, 2)
        nvgStroke(nvg)
    elseif self.crit_ then
        local pulse = 0.5 + 0.5 * math.sin(self.clock_ * 8.5)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 2, y - 2, w + 4, h + 4, r + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 68, 62, floor(80 + 70 * pulse)))
        nvgStrokeWidth(nvg, 1.6)
        nvgStroke(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 0.5, y - 0.5, w + 1, h + 1, r + 0.5)
        nvgStrokeColor(nvg, nvgRGBA(255, 62, 58, floor(140 + 115 * pulse)))
        nvgStrokeWidth(nvg, 2.4)
        nvgStroke(nvg)
    elseif self.warn_ then
        local pulse = 0.5 + 0.5 * math.sin(self.clock_ * 5.5)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 0.5, y - 0.5, w + 1, h + 1, r + 0.5)
        nvgStrokeColor(nvg, nvgRGBA(255, 138, 62, floor(120 + 100 * pulse)))
        nvgStrokeWidth(nvg, 2.0)
        nvgStroke(nvg)
    end
end

W.StatBar = StatBar

-- ---------------------------------------------------------------------------
-- Joystick：航海罗盘麻绳浮动摇杆
-- ---------------------------------------------------------------------------
local Joystick = UI.Widget:Extend("SeaJoystick")

function Joystick:Init(props)
    props = props or {}
    props.pointerEvents = "auto"
    props.onPointerDown = function(e, w) w:HandleDown(e) end
    props.onPointerMove = function(e, w) w:HandleMove(e) end
    props.onPointerUp = function(e, w) w:HandleUp(e) end
    UI.Widget.Init(self, props)
    self.baseR_ = props.baseRadius or Config.UI.joystickBase
    self.knobR_ = props.knobRadius or Config.UI.joystickKnob
    self.vx_, self.vy_ = 0, 0
    self.active_ = false
    self.pid_ = nil
    self.bx_, self.by_ = 0, 0
    self.kx_, self.ky_ = 0, 0
    self.fade_ = 0
    self.enabledInput_ = true
    local jw = self
    local ok = pcall(function()
        UI.Input.On("PointerMove", function(e) jw:HandleMove(e) end)
        UI.Input.On("PointerUp", function(e) jw:HandleUp(e) end)
    end)
    if not ok then print("[Joystick] global pointer listeners unavailable") end
end

function Joystick:DefaultCenter()
    local l = self:GetAbsoluteLayout()
    return l.x + 22 + self.baseR_, l.y + l.h - 22 - self.baseR_
end

function Joystick:HandleDown(e)
    if not self.enabledInput_ or self.active_ then return end
    local l = self:GetAbsoluteLayout()
    self.active_ = true
    self.pid_ = e and e.pointerId or 0
    local ex, ey = (e and e.x) or 0, (e and e.y) or 0
    local r = self.baseR_
    self.bx_ = max(l.x + r + 4, min(l.x + l.w - r - 4, ex))
    self.by_ = max(l.y + r + 4, min(l.y + l.h - r - 4, ey))
    self:HandleMove(e)
end

function Joystick:HandleMove(e)
    if not self.active_ or not e then return end
    if self.pid_ ~= nil and e.pointerId ~= nil and e.pointerId ~= self.pid_ then return end
    local dx, dy = (e.x or self.bx_) - self.bx_, (e.y or self.by_) - self.by_
    local len = math.sqrt(dx * dx + dy * dy)
    local maxLen = self.baseR_
    if len > maxLen then
        dx, dy = dx / len * maxLen, dy / len * maxLen
        len = maxLen
    end
    self.kx_, self.ky_ = dx, dy
    local dead = 0.12
    local n = len / maxLen
    if n < dead then
        self.vx_, self.vy_ = 0, 0
    else
        local k = (n - dead) / (1 - dead) / max(n, 1e-4)
        self.vx_, self.vy_ = dx / maxLen * k, dy / maxLen * k
    end
end

function Joystick:HandleUp(e)
    if not self.active_ then return end
    if e and self.pid_ ~= nil and e.pointerId ~= nil and e.pointerId ~= self.pid_ then return end
    self.active_ = false
    self.pid_ = nil
    self.vx_, self.vy_, self.kx_, self.ky_ = 0, 0, 0, 0
end

function Joystick:GetVector()
    return self.vx_ or 0, self.vy_ or 0
end

function Joystick:SetInputEnabled(on)
    self.enabledInput_ = on
    if not on then self:HandleUp(nil) end
end

function Joystick:Step(dt)
    local t = self.active_ and 1 or 0
    self.fade_ = self.fade_ + (t - self.fade_) * min(1, dt * 10)
end

function Joystick:Render(nvg)
    local cx, cy
    if self.active_ then cx, cy = self.bx_, self.by_ else cx, cy = self:DefaultCenter() end
    local r = self.baseR_
    local f = self.fade_
    local baseA = 0.72 + 0.25 * f
    if not UIKit.Draw(nvg, "compass_base", cx - r, cy - r, r * 2, r * 2, baseA) then
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, r)
        nvgFillColor(nvg, nvgRGBA(136, 88, 50, floor(150 + 70 * f)))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(226, 184, 114, floor(170 + 75 * f)))
        nvgStrokeWidth(nvg, 3)
        nvgStroke(nvg)
    end
    -- 木质黄铜摇杆头
    local kx, ky = cx + self.kx_, cy + self.ky_
    local kr = self.knobR_
    nvgBeginPath(nvg)
    nvgCircle(nvg, kx, ky + 3, kr)
    nvgFillColor(nvg, nvgRGBA(36, 20, 8, 90))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, kx, ky, kr)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, kx, ky - kr, kx, ky + kr,
        nvgRGBA(248, 212, 134, 245), nvgRGBA(186, 122, 54, 245)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(58, 38, 46, 255))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, kx, ky, kr * 0.55)
    nvgStrokeColor(nvg, nvgRGBA(255, 242, 198, 170))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
end

W.Joystick = Joystick

-- ---------------------------------------------------------------------------
-- RoundButton：雕花暖木/鎏金圆形动作按钮
-- ---------------------------------------------------------------------------
local RoundButton = UI.Widget:Extend("SeaRoundButton")

function RoundButton:Init(props)
    props = props or {}
    local size = props.size or Config.UI.smallBtn
    props.width = size
    props.height = size
    props.flexShrink = 0
    props.transition = props.transition or "scale 0.1s easeOut"
    props.onPointerDown = function(e, w) w:SetStyle({ scale = 0.92 }) end
    props.onPointerUp = function(e, w) w:SetStyle({ scale = 1.0 }) end
    props.onPointerLeave = function(e, w) w:SetStyle({ scale = 1.0 }) end
    UI.Widget.Init(self, props)
    self.kind_ = props.kind
    self.big_ = props.big == true
    self.glow_ = 0
    self.glowTarget_ = 0
    self.time_ = 0
    self.dim_ = false
    self.redDot_ = props.redDot == true
    self.showRedDot_ = false
end

function RoundButton:SetKind(kind)
    self.kind_ = kind
end

function RoundButton:SetGlow(on)
    self.glowTarget_ = on and 1 or 0
end

function RoundButton:SetDim(on)
    self.dim_ = on
end

function RoundButton:SetRedDot(on)
    self.showRedDot_ = on == true
end

function RoundButton:Step(dt)
    self.time_ = self.time_ + dt
    self.glow_ = self.glow_ + (self.glowTarget_ - self.glow_) * min(1, dt * 6)
end

function RoundButton:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.5
    local r = min(l.w, l.h) * 0.5
    if self.glow_ > 0.01 then
        local pulse = 0.55 + 0.45 * math.sin(self.time_ * 4.2)
        local gr = r * (1.16 + 0.08 * pulse)
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, gr + r * 0.25)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.86, gr + r * 0.25,
            nvgRGBA(255, 214, 96, floor(190 * self.glow_ * pulse)), nvgRGBA(255, 214, 96, 0)))
        nvgFill(nvg)
    end
    local preset = self.big_ and "round_gold" or "round_wood"
    if not UIKit.Draw(nvg, preset, l.x, l.y, l.w, l.h, self.dim_ and 0.65 or 1) then
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy + 2, r)
        nvgFillColor(nvg, nvgRGBA(36, 18, 8, 90)); nvgFill(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
        nvgFillColor(nvg, self.big_ and nvgRGBA(246, 174, 52, 245) or nvgRGBA(158, 104, 60, 240))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(232, 188, 98, 255)); nvgStrokeWidth(nvg, 2.5); nvgStroke(nvg)
    end
    local s = r * (self.big_ and 1.12 or 1.06)
    Icons.Draw(nvg, self.kind_, cx - s * 0.5, cy - s * 0.5, s, s, self.dim_ and 0.55 or 1)
    if self.showRedDot_ then
        local rx, ry = l.x + l.w - 4, l.y + 4
        nvgBeginPath(nvg); nvgCircle(nvg, rx, ry, 6.5)
        nvgFillColor(nvg, nvgRGBA(236, 56, 48, 255)); nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(255, 250, 238, 255)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
    end
end

W.RoundButton = RoundButton

-- ---------------------------------------------------------------------------
-- TensionBar：钓鱼水平拉扯张力条（木框 + 绿安全区 + 鱼位 + 进度条）
-- ---------------------------------------------------------------------------
local TensionBar = UI.Widget:Extend("SeaTensionBar")

function TensionBar:Init(props)
    props = props or {}
    props.width = props.width or 270
    props.height = props.height or 52
    props.pointerEvents = "none"
    props.flexShrink = 0
    UI.Widget.Init(self, props)
    self.fishX_ = 0.5
    self.zoneX_ = 0.5
    self.zoneW_ = 0.35
    self.prog_ = 0.3
end

function TensionBar:SetStateValues(fishX, zoneX, zoneW, prog)
    self.fishX_ = Clamp01(fishX or 0.5)
    self.zoneX_ = Clamp01(zoneX or 0.5)
    self.zoneW_ = Clamp01(zoneW or 0.35)
    self.prog_ = Clamp01(prog or 0)
end

function TensionBar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h
    UIKit.Nine(nvg, "hud_pill", x, y, w, 30, 1)
    local tx, ty, tw, th = x + 14, y + 7, max(20, w - 28), 16
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, tx, ty, tw, th, 6)
    nvgFillColor(nvg, nvgRGBA(24, 58, 92, 230))
    nvgFill(nvg)
    -- 绿色安全区
    local zw = tw * self.zoneW_
    local zx = max(tx, min(tx + tw - zw, tx + tw * self.zoneX_ - zw * 0.5))
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, zx, ty + 1, zw, th - 2, 5)
    nvgFillColor(nvg, nvgRGBA(92, 206, 112, 220))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(230, 255, 220, 220))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)
    -- 鱼标
    local fx = tx + tw * self.fishX_
    Icons.Draw(nvg, "fish_sardine", fx - 10, ty - 2, 20, 20, 1)
    -- 下方捕获进度细条
    local py = y + 36
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, tx, py, tw, 10, 5)
    nvgFillColor(nvg, nvgRGBA(58, 34, 18, 220))
    nvgFill(nvg)
    if self.prog_ > 0.01 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, tx + 1, py + 1, (tw - 2) * self.prog_, 8, 4)
        nvgFillColor(nvg, nvgRGBA(255, 206, 84, 255))
        nvgFill(nvg)
    end
end

W.TensionBar = TensionBar

-- ---------------------------------------------------------------------------
-- FxLayer：资源飞入 + 飘字（对象池，零分配）
-- ---------------------------------------------------------------------------
local FxLayer = UI.Widget:Extend("SeaFxLayer")

local FLY_SLOTS = 12
local TEXT_SLOTS = 10
local CONFETTI_SLOTS = 96
local CONFETTI_PAL = {
    { 255, 118, 178 }, { 255, 214, 92 }, { 92, 232, 168 },
    { 94, 210, 255 },  { 196, 134, 255 }, { 255, 164, 88 },
}

function FxLayer:Init(props)
    props = props or {}
    props.position = "absolute"
    props.left, props.top = 0, 0
    props.width, props.height = "100%", "100%"
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
    self.fly_ = {}
    for i = 1, FLY_SLOTS do
        self.fly_[i] = { on = false, kind = "", x0 = 0, y0 = 0, x1 = 0, y1 = 0, t = 0, dur = 1, delay = 0, onArrive = nil, arg = nil }
    end
    self.texts_ = {}
    for i = 1, TEXT_SLOTS do
        self.texts_[i] = { on = false, str = "", x = 0, y = 0, t = 0, dur = 1, r = 255, g = 255, b = 255, size = 20 }
    end
    self.confetti_ = {}
    self.confNext_ = 1
    for i = 1, CONFETTI_SLOTS do
        self.confetti_[i] = { on = false, kind = "rect", x = 0, y = 0, vx = 0, vy = 0, t = 0, dur = 1, w = 5, h = 8, rot = 0, vr = 0, r = 255, g = 214, b = 92 }
    end
    self.dangerLevel_ = 0
    self.dangerKind_ = "hp"
    self.dangerClock_ = 0
    self.damageFlash_ = 0
end

function FxLayer:SetDanger(level, kind)
    self.dangerLevel_ = Clamp01(level or 0)
    self.dangerKind_ = kind or "hp"
end

function FxLayer:GetDanger()
    return self.dangerLevel_, self.dangerKind_
end

function FxLayer:FlashDamage(strength)
    self.damageFlash_ = max(self.damageFlash_ or 0, Clamp01(strength or 0.8))
end

function FxLayer:SpawnConfetti(x, y, count)
    local n = min(count or 36, CONFETTI_SLOTS)
    for _ = 1, n do
        local p = self.confetti_[self.confNext_]
        self.confNext_ = (self.confNext_ % CONFETTI_SLOTS) + 1
        local a = math.random() * math.pi * 2
        local sp = 85 + math.random() * 195
        local c = CONFETTI_PAL[math.random(1, #CONFETTI_PAL)]
        p.on, p.kind = true, "rect"
        p.x, p.y = x, y
        p.vx, p.vy = math.cos(a) * sp, math.sin(a) * sp - 110
        p.t, p.dur = 0, 1.0 + math.random() * 0.85
        p.w, p.h = 4 + math.random() * 4, 6 + math.random() * 5
        p.rot, p.vr = math.random() * math.pi * 2, (math.random() - 0.5) * 10
        p.r, p.g, p.b = c[1], c[2], c[3]
    end
end

function FxLayer:SpawnFirework(x, y)
    local c = CONFETTI_PAL[math.random(1, #CONFETTI_PAL)]
    for i = 1, 20 do
        local p = self.confetti_[self.confNext_]
        self.confNext_ = (self.confNext_ % CONFETTI_SLOTS) + 1
        local a = (i / 20) * math.pi * 2 + (math.random() - 0.5) * 0.14
        local sp = 95 + math.random() * 85
        p.on, p.kind = true, "spark"
        p.x, p.y = x, y
        p.vx, p.vy = math.cos(a) * sp, math.sin(a) * sp
        p.t, p.dur = 0, 0.55 + math.random() * 0.35
        p.w, p.h = 3.2, 3.2
        p.rot, p.vr = 0, 0
        p.r, p.g, p.b = c[1], c[2], c[3]
    end
end

function FxLayer:SpawnFly(kind, x0, y0, x1, y1, delay, onArrive, arg)
    for i = 1, FLY_SLOTS do
        local p = self.fly_[i]
        if not p.on then
            p.on, p.kind, p.x0, p.y0, p.x1, p.y1 = true, kind, x0, y0, x1, y1
            p.t, p.dur, p.delay, p.onArrive, p.arg = 0, 0.7, delay or 0, onArrive, arg
            return true
        end
    end
    if onArrive then onArrive(arg) end
    return false
end

function FxLayer:SpawnText(str, x, y, color, size)
    for i = 1, TEXT_SLOTS do
        local p = self.texts_[i]
        if not p.on then
            p.on, p.str, p.x, p.y, p.t, p.dur = true, str, x, y, 0, 1.1
            local c = color or Config.UIColor.text
            p.r, p.g, p.b = c[1], c[2], c[3]
            p.size = size or 22
            return
        end
    end
end

function FxLayer:Step(dt)
    self.dangerClock_ = self.dangerClock_ + dt
    if self.damageFlash_ > 0 then
        self.damageFlash_ = max(0, self.damageFlash_ - dt * 1.9)
    end
    for i = 1, FLY_SLOTS do
        local p = self.fly_[i]
        if p.on then
            if p.delay > 0 then
                p.delay = p.delay - dt
            else
                p.t = p.t + dt
                if p.t >= p.dur then
                    p.on = false
                    local cb, arg = p.onArrive, p.arg
                    p.onArrive, p.arg = nil, nil
                    if cb then cb(arg) end
                end
            end
        end
    end
    for i = 1, TEXT_SLOTS do
        local p = self.texts_[i]
        if p.on then
            p.t = p.t + dt
            if p.t >= p.dur then p.on = false end
        end
    end
    for i = 1, CONFETTI_SLOTS do
        local p = self.confetti_[i]
        if p.on then
            p.t = p.t + dt
            if p.t >= p.dur then
                p.on = false
            else
                local g = (p.kind == "spark") and 140 or 260
                p.vy = p.vy + g * dt
                p.vx = p.vx * (1 - min(0.9, dt * 1.6))
                p.x = p.x + p.vx * dt
                p.y = p.y + p.vy * dt
                p.rot = p.rot + p.vr * dt
            end
        end
    end
end

local function EaseInOut(k) return k * k * (3 - 2 * k) end

function FxLayer:Render(nvg)
    if (self.dangerLevel_ or 0) > 0.01 or (self.damageFlash_ or 0) > 0.01 then
        local l = self:GetAbsoluteLayout()
        local sw, sh = l.w or 390, l.h or 844
        local dk = self.dangerKind_
        local r, g, b = 224, 30, 38
        if dk == "hot" then r, g, b = 238, 92, 28
        elseif dk == "cold" then r, g, b = 56, 168, 240
        elseif dk == "sick" then r, g, b = 116, 198, 46 end
        local alphaK
        if self.dangerLevel_ >= 0.85 then
            local ph = (self.dangerClock_ * 1.35) % 1
            local beat = (ph < 0.16) and math.sin(ph / 0.16 * math.pi)
                or ((ph >= 0.24 and ph < 0.40) and (0.72 * math.sin((ph - 0.24) / 0.16 * math.pi)) or 0)
            alphaK = 0.42 + 0.58 * beat
        else
            alphaK = 0.45 + 0.35 * (0.5 + 0.5 * math.sin(self.dangerClock_ * 3.8))
        end
        local maxA = min(185, floor(self.dangerLevel_ * 155 * alphaK + self.damageFlash_ * 130))
        if maxA > 2 then
            local inset = floor(min(sw, sh) * (0.075 + 0.035 * self.dangerLevel_))
            local feather = floor(min(sw, sh) * (0.14 + 0.08 * self.dangerLevel_))
            nvgBeginPath(nvg)
            nvgRect(nvg, 0, 0, sw, sh)
            nvgFillPaint(nvg, nvgBoxGradient(nvg, inset, inset, sw - inset * 2, sh - inset * 2, 28, feather,
                nvgRGBA(r, g, b, 0), nvgRGBA(r, g, b, maxA)))
            nvgFill(nvg)
        end
    end
    for i = 1, CONFETTI_SLOTS do
        local p = self.confetti_[i]
        if p.on then
            local a = floor(max(0, 1 - p.t / p.dur) * 245)
            if p.kind == "spark" then
                nvgBeginPath(nvg)
                nvgCircle(nvg, p.x, p.y, p.w * max(0.3, 1 - p.t / p.dur))
                nvgFillColor(nvg, nvgRGBA(p.r, p.g, p.b, a))
                nvgFill(nvg)
            else
                nvgSave(nvg)
                nvgTranslate(nvg, p.x, p.y)
                nvgRotate(nvg, p.rot)
                nvgBeginPath(nvg)
                nvgRect(nvg, -p.w * 0.5, -p.h * 0.5, p.w, p.h)
                nvgFillColor(nvg, nvgRGBA(p.r, p.g, p.b, a))
                nvgFill(nvg)
                nvgRestore(nvg)
            end
        end
    end
    for i = 1, FLY_SLOTS do
        local p = self.fly_[i]
        if p.on and p.delay <= 0 then
            local k = min(1, p.t / p.dur)
            local e = EaseInOut(k)
            local x = p.x0 + (p.x1 - p.x0) * e
            local y = p.y0 + (p.y1 - p.y0) * e - math.sin(k * math.pi) * 70
            local s = 40 * (1.25 - 0.5 * k)
            Icons.Draw(nvg, p.kind, x - s / 2, y - s / 2, s, s, 1)
        end
    end
    local face = UI.Theme.FontFace and UI.Theme.FontFace("sans", "bold") or "sans"
    nvgFontFace(nvg, face)
    nvgTextAlign(nvg, ALIGN_CENTER + ALIGN_MIDDLE)
    for i = 1, TEXT_SLOTS do
        local p = self.texts_[i]
        if p.on then
            local k = p.t / p.dur
            local a = k < 0.7 and 255 or floor(255 * (1 - (k - 0.7) / 0.3))
            local pop = k < 0.15 and (0.6 + k / 0.15 * 0.5) or (1.1 - min(0.1, (k - 0.15)))
            local y = p.y - 46 * k
            nvgFontSize(nvg, p.size * pop)
            nvgFillColor(nvg, nvgRGBA(58, 34, 18, floor(a * 0.92)))
            nvgText(nvg, p.x + 1.5, y + 2, p.str)
            nvgFillColor(nvg, nvgRGBA(p.r, p.g, p.b, a))
            nvgText(nvg, p.x, y, p.str)
        end
    end
end

W.FxLayer = FxLayer

-- ---------------------------------------------------------------------------
-- TempMeter：冷热平衡渐变标尺（15°C ~ 35°C 安全绿区 + 滑针）
-- ---------------------------------------------------------------------------
local TempMeter = UI.Widget:Extend("TempMeterWidget")

function TempMeter:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or 14
    props.pointerEvents = "none"
    props.flexShrink = 0
    UI.Widget.Init(self, props)
    self.temp_ = props.temp or 24
end

function TempMeter:SetTemp(t)
    self.temp_ = t or 24
end

function TempMeter:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = floor(l.x + 0.5), floor(l.y + 0.5), floor(l.w + 0.5), floor(l.h + 0.5)
    if w <= 8 or h <= 4 then return end
    local r = floor(h * 0.5)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, nvgRGBA(84, 52, 28, 220))
    nvgFill(nvg)
    local ix, iy, iw, ih = x + 2, y + 2, w - 4, h - 4
    local wCold = floor(iw * 0.25)
    local wSafe = floor(iw * 0.50)
    local wHot = iw - wCold - wSafe
    nvgBeginPath(nvg)
    nvgRect(nvg, ix, iy, wCold, ih)
    nvgFillColor(nvg, nvgRGBA(92, 178, 244, 240))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRect(nvg, ix + wCold, iy, wSafe, ih)
    nvgFillColor(nvg, nvgRGBA(98, 202, 122, 240))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgRect(nvg, ix + wCold + wSafe, iy, wHot, ih)
    nvgFillColor(nvg, nvgRGBA(244, 118, 66, 240))
    nvgFill(nvg)
    -- 滑针：映射 5°C .. 45°C -> 0 .. 1
    local k = Clamp01(((self.temp_ or 24) - 5) / 40)
    local nx = floor(ix + k * iw)
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, nx - 2, y - 1, 4, h + 2, 2)
    nvgFillColor(nvg, nvgRGBA(255, 252, 240, 255))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(58, 34, 18, 235))
    nvgStrokeWidth(nvg, 1.2)
    nvgStroke(nvg)
end

W.TempMeter = TempMeter

-- ---------------------------------------------------------------------------
-- SeaMap：羊皮纸大洋海图控件（迷雾、航迹、海域圈、3岛、沉船、藏宝X、插旗）
-- ---------------------------------------------------------------------------
local World = nil
local State = nil
local SeaMap = UI.Widget:Extend("SeaMapWidget")

function SeaMap:Init(props)
    props = props or {}
    props.width = props.width or "100%"
    props.height = props.height or 240
    props.flexShrink = 0
    UI.Widget.Init(self, props)
    self.zoom_ = 1.0
    self.panX_ = 0
    self.panY_ = 0
    self.selectedLh_ = nil
    self.pinMode_ = false
    self.onTapWorld_ = props.onTapWorld
    self.onSelectLh_ = props.onSelectLh
    local baseClick = props.onClick
    self.onClick = function(_, e)
        if baseClick then baseClick(self, e) end
        if e and e.x and e.y then
            local l = self:GetAbsoluteLayout()
            local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.5
            local scale = (min(l.w, l.h) / 560) * (self.zoom_ or 1.0)
            World = World or require("Game/World")
            State = State or require("Game/State")
            local rx = (World.raft and World.raft.x or 0) + (self.panX_ or 0)
            local ry = (World.raft and World.raft.y or 0) + (self.panY_ or 0)
            local wx = rx + (e.x - cx) / max(0.02, scale)
            local wy = ry - (e.y - cy) / max(0.02, scale)
            if not self.pinMode_ then
                local hitR = 26 / max(0.08, self.zoom_ or 1.0)
                local litMap = (State and State.data and State.data.world and State.data.world.lighthouses) or {}
                for _, lh in ipairs(Config.World.lighthouses or {}) do
                    if litMap[lh.id] and ((wx - lh.x) ^ 2 + (wy - lh.y) ^ 2) <= hitR * hitR then
                        self.selectedLh_ = lh
                        if self.onSelectLh_ then self.onSelectLh_(lh) end
                        return
                    end
                end
            end
            if self.onTapWorld_ then
                self.onTapWorld_(wx, wy)
            end
        end
    end
end

function SeaMap:SetZoom(z)
    self.zoom_ = max(0.22, min(2.0, z or 1.0))
end

function SeaMap:GetZoom()
    return self.zoom_ or 1.0
end

function SeaMap:ResetPan()
    self.panX_, self.panY_ = 0, 0
end

function SeaMap:PanBy(dx, dy)
    self.panX_ = max(-1100, min(1100, (self.panX_ or 0) + (dx or 0)))
    self.panY_ = max(-1100, min(1100, (self.panY_ or 0) + (dy or 0)))
end

function SeaMap:GetSelectedLighthouse()
    return self.selectedLh_
end

function SeaMap:SetSelectedLighthouse(lh)
    self.selectedLh_ = lh
end

function SeaMap:SetPinMode(on)
    self.pinMode_ = on == true
end

function SeaMap:IsPinMode()
    return self.pinMode_ == true
end

function SeaMap:Render(nvg)
    World = World or require("Game/World")
    State = State or require("Game/State")
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = floor(l.x + 0.5), floor(l.y + 0.5), floor(l.w + 0.5), floor(l.h + 0.5)
    if w <= 20 or h <= 20 then return end

    nvgSave(nvg)
    nvgScissor(nvg, x, y, w, h)

    if not UIKit.Draw(nvg, "sea_map_parchment", x, y, w, h, 1) then
        nvgBeginPath(nvg)
        nvgRect(nvg, x, y, w, h)
        nvgFillColor(nvg, nvgRGBA(244, 231, 198, 255))
        nvgFill(nvg)
    end

    local d = State.data or {}
    local raftX = (World.raft and World.raft.x) or 0
    local raftY = (World.raft and World.raft.y) or 0
    local rx = raftX + (self.panX_ or 0)
    local ry = raftY + (self.panY_ or 0)
    local cx, cy = x + w * 0.5, y + h * 0.5
    local zoom = self.zoom_ or 1.0
    local scale = (min(w, h) / 560) * zoom
    local function MPos(wx, wy)
        return cx + (wx - rx) * scale, cy - (wy - ry) * scale
    end

    -- 1. 六大生态海域微色片与同心界限（内海 340m / 大世界外环 1200m）
    local zones = (Config.World and Config.World.zones) or {}
    local biomeDiscs = {
        { id = "kelp",        wx = -460, wy = -340, r = 320, a = 32 },
        { id = "deep",        wx = 500,  wy = 140,  r = 360, a = 28 },
        { id = "volcano",     wx = 780,  wy = -580, r = 300, a = 36 },
        { id = "glacier",     wx = -700, wy = 640,  r = 300, a = 34 },
        { id = "storm_grave", wx = 100,  wy = 880,  r = 310, a = 34 },
    }
    for _, bd in ipairs(biomeDiscs) do
        local zc = zones[bd.id] and zones[bd.id].color
        if zc then
            local bx, by = MPos(bd.wx, bd.wy)
            nvgBeginPath(nvg)
            nvgCircle(nvg, bx, by, bd.r * scale)
            nvgFillColor(nvg, nvgRGBA(zc[1], zc[2], zc[3], bd.a))
            nvgFill(nvg)
        end
    end

    local ox, oy = MPos(0, 0)
    for _, zr in ipairs({ 340, 1200 }) do
        nvgBeginPath(nvg)
        nvgCircle(nvg, ox, oy, zr * scale)
        nvgStrokeColor(nvg, nvgRGBA(116, 82, 48, zr == 1200 and 120 or 90))
        nvgStrokeWidth(nvg, zr == 1200 and 1.5 or 1.1)
        nvgStroke(nvg)
    end

    -- 2. 六条洋流高速航道
    for _, cur in ipairs((Config.World and Config.World.currents) or {}) do
        local x1, y1 = MPos(cur.x1, cur.y1)
        local x2, y2 = MPos(cur.x2, cur.y2)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, x1, y1)
        nvgLineTo(nvg, x2, y2)
        nvgStrokeColor(nvg, nvgRGBA(48, 152, 196, 135))
        nvgStrokeWidth(nvg, 2.0)
        nvgStroke(nvg)
        local dx, dy = x2 - x1, y2 - y1
        local len = math.sqrt(dx * dx + dy * dy)
        if len > 10 then
            local ux, uy = dx / len, dy / len
            local mx, my = (x1 + x2) * 0.5, (y1 + y2) * 0.5
            nvgBeginPath(nvg)
            nvgMoveTo(nvg, mx + ux * 5, my + uy * 5)
            nvgLineTo(nvg, mx - ux * 4 - uy * 3.5, my - uy * 4 + ux * 3.5)
            nvgLineTo(nvg, mx - ux * 4 + uy * 3.5, my - uy * 4 - ux * 3.5)
            nvgClosePath(nvg)
            nvgFillColor(nvg, nvgRGBA(48, 152, 196, 175))
            nvgFill(nvg)
        end
    end

    -- 3. 自适应未探索暗金迷雾遮罩（32m chunk 网格，缩小时 stride=2 合批）
    local chunks = d.visitedChunks or {}
    local stride = (zoom < 0.45) and 2 or 1
    local step = 32 * stride
    local cpx = step * scale
    local minC = max(-40, floor((rx - (w * 0.5) / scale) / 32) - 1)
    local maxC = min(40, floor((rx + (w * 0.5) / scale) / 32) + 1)
    local minR = max(-40, floor((ry - (h * 0.5) / scale) / 32) - 1)
    local maxR = min(40, floor((ry + (h * 0.5) / scale) / 32) + 1)
    if stride == 2 then
        minC = floor(minC / 2) * 2
        minR = floor(minR / 2) * 2
    end
    nvgBeginPath(nvg)
    for gx = minC, maxC, stride do
        for gy = minR, maxR, stride do
            local seen
            if stride == 1 then
                seen = chunks[gx .. "," .. gy]
            else
                seen = chunks[gx .. "," .. gy]
                    or chunks[(gx + 1) .. "," .. gy]
                    or chunks[gx .. "," .. (gy + 1)]
                    or chunks[(gx + 1) .. "," .. (gy + 1)]
            end
            if not seen then
                local sx = cx + (gx * 32 - 16 - rx) * scale
                local sy = cy - (gy * 32 + step - 16 - ry) * scale
                local x1, y1 = max(x + 2, sx), max(y + 2, sy)
                local x2, y2 = min(x + w - 2, sx + cpx + 0.5), min(y + h - 2, sy + cpx + 0.5)
                if x2 > x1 and y2 > y1 then
                    nvgRect(nvg, x1, y1, x2 - x1, y2 - y1)
                end
            end
        end
    end
    nvgFillColor(nvg, nvgRGBA(168, 138, 92, 118))
    nvgFill(nvg)

    -- 4. 航行轨迹面包屑
    local trail = d.world and d.world.trail
    if trail and #trail >= 2 then
        nvgBeginPath(nvg)
        for i = 1, #trail do
            local px, py = MPos(trail[i][1], trail[i][2])
            if i == 1 then nvgMoveTo(nvg, px, py) else nvgLineTo(nvg, px, py) end
        end
        nvgStrokeColor(nvg, nvgRGBA(126, 76, 40, 185))
        nvgStrokeWidth(nvg, 1.8)
        nvgStroke(nvg)
    end

    -- 5. 原点木锚灯塔
    Icons.Draw(nvg, "anchor", ox - 7, oy - 7, 14, 14)

    -- 6. 沉船（12 处）
    local wkSz = (zoom < 0.45) and 12 or 14
    for _, wk in ipairs(Config.World.wrecks or {}) do
        local wx, wy = MPos(wk.x, wk.y)
        local wcx = floor(wk.x / 32 + 0.5)
        local wcy = floor(wk.y / 32 + 0.5)
        if chunks[wcx .. "," .. wcy] or ((wk.x - raftX)^2 + (wk.y - raftY)^2 <= 120 * 120) then
            Icons.Draw(nvg, "map_wreck", wx - wkSz * 0.5, wy - wkSz * 0.5, wkSz, wkSz)
        end
    end

    -- 7. 六座远洋灯塔
    local litMap = (d.world and d.world.lighthouses) or {}
    local lhSz = (zoom < 0.45) and 14 or 18
    for _, lh in ipairs(Config.World.lighthouses or {}) do
        local lx, ly = MPos(lh.x, lh.y)
        local key = litMap[lh.id] and "sea_lighthouse_on" or "sea_lighthouse_off"
        if not UIKit.Draw(nvg, key, lx - lhSz * 0.5, ly - lhSz * 0.5, lhSz, lhSz, 1) then
            Icons.Draw(nvg, "anchor", lx - 7, ly - 7, 14, 14)
        end
        if self.selectedLh_ and self.selectedLh_.id == lh.id then
            nvgBeginPath(nvg)
            nvgCircle(nvg, lx, ly, lhSz * 0.65)
            nvgStrokeColor(nvg, nvgRGBA(246, 206, 78, 240))
            nvgStrokeWidth(nvg, 2.0)
            nvgStroke(nvg)
        end
    end

    -- 8. 活体远海奇遇（蓝鲸群与幽灵船）
    local whale = World.encounters and World.encounters.whale
    if whale then
        local wcx, wcy = floor(whale.x / 32 + 0.5), floor(whale.y / 32 + 0.5)
        if whale.spotted or chunks[wcx .. "," .. wcy] then
            local wx, wy = MPos(whale.x, whale.y)
            UIKit.Draw(nvg, "sea_whale", wx - 9, wy - 9, 18, 18, 1)
        end
    end
    local ghost = World.encounters and World.encounters.ghost
    if ghost then
        local gcx, gcy = floor(ghost.x / 32 + 0.5), floor(ghost.y / 32 + 0.5)
        if chunks[gcx .. "," .. gcy] or ((ghost.x - raftX)^2 + (ghost.y - raftY)^2 <= 260 * 260) then
            local gx, gy = MPos(ghost.x, ghost.y)
            UIKit.Draw(nvg, "sea_ghost_ship", gx - 9, gy - 9, 18, 18, 1)
        end
    end

    -- 9. 9 座海岛（已发现绘像素岛缩略图，未知绘问号徽章）
    local face = UI.Theme.FontFace and UI.Theme.FontFace("sans", "bold") or "sans"
    nvgFontFace(nvg, face)
    nvgFontSize(nvg, zoom < 0.45 and 8.5 or 10)
    nvgTextAlign(nvg, ALIGN_CENTER + ALIGN_MIDDLE)
    local disc = (d.island and d.island.discovered) or {}
    local iconSz = (zoom < 0.45) and 20 or 26
    for _, I in ipairs(Config.World.islands or {}) do
        local ix, iy = MPos(I.x, I.y)
        if disc[I.id] then
            if not UIKit.Draw(nvg, I.sprite or "island_ocean_palm", ix - iconSz * 0.5, iy - iconSz * 0.5, iconSz, iconSz, 1) then
                Icons.Draw(nvg, "island", ix - 10, iy - 10, 20, 20)
            end
            nvgFillColor(nvg, nvgRGBA(74, 46, 28, 240))
            nvgText(nvg, ix, iy + iconSz * 0.5 + 7, I.name)
        else
            nvgBeginPath(nvg)
            nvgCircle(nvg, ix, iy, zoom < 0.45 and 7 or 9)
            nvgFillColor(nvg, nvgRGBA(146, 102, 58, 190))
            nvgFill(nvg)
            nvgFillColor(nvg, nvgRGBA(252, 244, 218, 245))
            nvgText(nvg, ix, iy, "?")
        end
    end

    -- 10. 无线电信标探测目标
    local rt = d.world and d.world.radioTarget
    if rt then
        local rtx, rty = MPos(rt.x, rt.y)
        local pulse = 10 + math.sin((World.t or 0) * 5) * 3
        nvgBeginPath(nvg)
        nvgCircle(nvg, rtx, rty, pulse)
        nvgStrokeColor(nvg, nvgRGBA(76, 224, 244, 235))
        nvgStrokeWidth(nvg, 1.8)
        nvgStroke(nvg)
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, rtx - 6, rty)
        nvgLineTo(nvg, rtx + 6, rty)
        nvgMoveTo(nvg, rtx, rty - 6)
        nvgLineTo(nvg, rtx, rty + 6)
        nvgStrokeColor(nvg, nvgRGBA(255, 228, 92, 245))
        nvgStrokeWidth(nvg, 1.4)
        nvgStroke(nvg)
    end

    -- 11. 漂流瓶藏宝 X 点与自定义红旗
    for _, tr in ipairs((d.world and d.world.treasures) or {}) do
        if not tr.found then
            local tx, ty = MPos(tr.x, tr.y)
            Icons.Draw(nvg, "map_x", tx - 9, ty - 9, 18, 18)
        end
    end
    for _, pin in ipairs((d.world and d.world.customPins) or {}) do
        local px, py = MPos(pin.x, pin.y)
        Icons.Draw(nvg, "map_pin", px - 8, py - 14, 16, 16)
    end

    -- 12. 玩家木筏方向箭头（跟随平移并钳制至可视边距）
    local px, py = MPos(raftX, raftY)
    px = max(x + 12, min(x + w - 12, px))
    py = max(y + 12, min(y + h - 12, py))
    local ang = -(World.raft and World.raft.face or 0)
    local cs, sn = math.cos(ang), math.sin(ang)
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, px + cs * 9, py + sn * 9)
    nvgLineTo(nvg, px - cs * 6 - sn * 5.5, py - sn * 6 + cs * 5.5)
    nvgLineTo(nvg, px - cs * 6 + sn * 5.5, py - sn * 6 - cs * 5.5)
    nvgClosePath(nvg)
    nvgFillColor(nvg, nvgRGBA(224, 68, 56, 255))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(255, 246, 214, 245))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)

    -- 外框线
    nvgBeginPath(nvg)
    nvgRect(nvg, x + 0.5, y + 0.5, w - 1, h - 1)
    nvgStrokeColor(nvg, nvgRGBA(122, 78, 42, 220))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
    nvgRestore(nvg)
end

W.SeaMap = SeaMap

-- ---------------------------------------------------------------------------
-- StatusBadge · 头像下方身体异常状态像素小徽章（零圆角、不裁剪、支持呼吸描边）
-- ---------------------------------------------------------------------------
local StatusBadge = UI.Widget:Extend("SeaStatusBadge")

function StatusBadge:Init(props)
    props = props or {}
    props.width = props.width or 58
    props.height = props.height or 22
    props.flexShrink = props.flexShrink or 0
    UI.Widget.Init(self, props)
    self.kind_ = props.kind or "compass"
    self.label_ = props.label or ""
    self.color_ = props.color or { 196, 86, 56 }
    self.urgent_ = props.urgent == true
    self.pulseT_ = 0
end

function StatusBadge:SetBadge(kind, label, color, urgent)
    self.kind_ = kind or "compass"
    self.label_ = label or ""
    self.color_ = color or { 196, 86, 56 }
    self.urgent_ = urgent == true
end

function StatusBadge:Step(dt)
    self.pulseT_ = self.pulseT_ + (dt or 0)
end

function StatusBadge:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = floor(l.x + 0.5), floor(l.y + 0.5), floor(l.w + 0.5), floor(l.h + 0.5)
    if w <= 10 or h <= 10 then return end
    local c = self.color_ or { 196, 86, 56 }
    local pulse = self.urgent_ and (0.5 + 0.5 * math.sin(self.pulseT_ * 7.5)) or 0

    -- 外框（告警时鲜红/亮金呼吸边框）
    nvgBeginPath(nvg)
    nvgRect(nvg, x, y, w, h)
    if self.urgent_ then
        nvgFillColor(nvg, nvgRGBA(min(255, floor(170 + 85 * pulse)), min(255, floor(46 + 130 * pulse)), 40, 250))
    else
        nvgFillColor(nvg, nvgRGBA(58, 34, 18, 245))
    end
    nvgFill(nvg)

    -- 内部底填充（告警时高亮饱和，不再发暗发闷）
    local br, bg, bb
    if self.urgent_ then
        br = min(255, floor(c[1] * 0.76 + 32))
        bg = min(255, floor(c[2] * 0.62 + 18))
        bb = min(255, floor(c[3] * 0.62 + 18))
    else
        br = floor(c[1] * 0.36 + 34)
        bg = floor(c[2] * 0.36 + 24)
        bb = floor(c[3] * 0.36 + 20)
    end
    nvgBeginPath(nvg)
    nvgRect(nvg, x + (self.urgent_ and 2 or 1), y + (self.urgent_ and 2 or 1), w - (self.urgent_ and 4 or 2), h - (self.urgent_ and 4 or 2))
    nvgFillColor(nvg, nvgRGBA(br, bg, bb, self.urgent_ and 246 or 238))
    nvgFill(nvg)

    -- 顶部高光色条
    nvgBeginPath(nvg)
    nvgRect(nvg, x + 2, y + 2, w - 4, 2)
    nvgFillColor(nvg, nvgRGBA(min(255, c[1] + 40), min(255, c[2] + 40), min(255, c[3] + 40), 225))
    nvgFill(nvg)

    if self.urgent_ then
        nvgBeginPath(nvg)
        nvgCircle(nvg, x + w - 4, y + 4, 2.6)
        nvgFillColor(nvg, nvgRGBA(255, 246, 172, floor(150 + 105 * pulse)))
        nvgFill(nvg)
    end

    Icons.Draw(nvg, self.kind_, x + 4, y + floor((h - 14) * 0.5), 14, 14)

    local face = (UI.Theme and UI.Theme.FontFace) and UI.Theme.FontFace("sans", "bold") or "sans"
    nvgFontFace(nvg, face)
    nvgFontSize(nvg, 11)
    nvgTextAlign(nvg, ALIGN_CENTER + ALIGN_MIDDLE)
    local tx = x + 20 + floor((w - 22) * 0.5)
    local ty = y + floor(h * 0.5)
    nvgFillColor(nvg, nvgRGBA(32, 18, 12, 245))
    nvgText(nvg, tx + 1, ty + 1, self.label_)
    nvgFillColor(nvg, nvgRGBA(255, 249, 235, 255))
    nvgText(nvg, tx, ty, self.label_)
end

W.StatusBadge = StatusBadge

return W
