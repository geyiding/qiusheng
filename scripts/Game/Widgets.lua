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
    self.flash_ = 0
    self.warn_ = false
    self.clock_ = 0
end

function StatBar:SetValue(v)
    v = Clamp01(v or 0)
    if self.target_ and v > self.target_ + 0.02 then self.flash_ = 1 end
    self.target_ = v
    self.warn_ = v < 0.25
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
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + 1, y + 1, fw, h - 2, max(1, r - 1))
        nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y, x, y + h,
            nvgRGBA(c1[1], c1[2], c1[3], 255), nvgRGBA(c2[1], c2[2], c2[3], 255)))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + 3, y + 2, max(0, fw - 4), max(1, h * 0.26), r * 0.5)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 105))
        nvgFill(nvg)
    end
    if self.flash_ > 0 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 2, y - 2, w + 4, h + 4, r + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 248, 200, floor(210 * self.flash_)))
        nvgStrokeWidth(nvg, 2)
        nvgStroke(nvg)
    elseif self.warn_ then
        local pulse = 0.45 + 0.55 * math.sin(self.clock_ * 6)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 1, y - 1, w + 2, h + 2, r + 1)
        nvgStrokeColor(nvg, nvgRGBA(255, 76, 72, floor(220 * pulse)))
        nvgStrokeWidth(nvg, 1.8)
        nvgStroke(nvg)
    end
    -- 暖木/黄铜边框
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, nvgRGBA(226, 184, 122, 220))
    nvgStrokeWidth(nvg, 1.3)
    nvgStroke(nvg)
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
end

local function EaseInOut(k) return k * k * (3 - 2 * k) end

function FxLayer:Render(nvg)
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

return W
