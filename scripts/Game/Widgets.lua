-- ============================================================================
-- Game/Widgets.lua · 自定义 NanoVG 控件（只建一次，状态变化只改字段）
--   Icon        程序化图标
--   StatBar     生存属性条（数值平滑过渡）
--   Joystick    浮动摇杆（左下热区内任意位置按下即出现）
--   RoundButton 圆形动作按钮（按压缩放 + 可呼吸发光）
--   FxLayer     全屏特效层：资源飞入、飘字（对象池，零分配）
-- 渲染约定：Render(nvg) 内只读字段、不创建控件/表；动画状态在 Step(dt) 中推进。
-- ============================================================================

local UI = require("urhox-libs/UI")
local Icons = require("Game/Icons")
local Config = require("Game/Config")

local W = {}

local ALIGN_CENTER = NVG_ALIGN_CENTER or 2
local ALIGN_MIDDLE = NVG_ALIGN_MIDDLE or 16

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
-- StatBar：圆角槽 + 渐变填充 + 顶部高光；SetValue 设目标，Step 平滑逼近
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
end

function StatBar:SetValue(v)
    v = Clamp01(v or 0)
    if self.target_ and v > self.target_ + 0.02 then self.flash_ = 1 end   -- 回复时闪一下（静音也能看懂）
    self.target_ = v
end

function StatBar:Step(dt)
    local d = self.target_ - self.shown_
    if math.abs(d) < 0.001 then
        self.shown_ = self.target_
    else
        self.shown_ = self.shown_ + d * math.min(1, dt * 6)
    end
    if self.flash_ > 0 then self.flash_ = math.max(0, self.flash_ - dt * 2.5) end
end

function StatBar:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h
    local r = h * 0.5
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgFillColor(nvg, nvgRGBA(6, 22, 42, 200))
    nvgFill(nvg)
    local fw = math.max(0, (w - 2) * self.shown_)
    if fw > 1 then
        local c1, c2 = self.c1_, self.c2_
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + 1, y + 1, fw, h - 2, r - 1)
        nvgFillPaint(nvg, nvgLinearGradient(nvg, x, y, x, y + h,
            nvgRGBA(c1[1], c1[2], c1[3], 255), nvgRGBA(c2[1], c2[2], c2[3], 255)))
        nvgFill(nvg)
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x + 3, y + 2, math.max(0, fw - 4), math.max(1, h * 0.28), r * 0.5)
        nvgFillColor(nvg, nvgRGBA(255, 255, 255, 90))
        nvgFill(nvg)
    end
    if self.flash_ > 0 then
        nvgBeginPath(nvg)
        nvgRoundedRect(nvg, x - 2, y - 2, w + 4, h + 4, r + 2)
        nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, math.floor(200 * self.flash_)))
        nvgStrokeWidth(nvg, 2)
        nvgStroke(nvg)
    end
    nvgBeginPath(nvg)
    nvgRoundedRect(nvg, x, y, w, h, r)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 120))
    nvgStrokeWidth(nvg, 1)
    nvgStroke(nvg)
end

W.StatBar = StatBar

-- ---------------------------------------------------------------------------
-- Joystick：浮动摇杆。输出 vx/vy ∈ [-1,1]（屏幕坐标：右正、下正）
-- 指针跟踪同时挂控件事件与全局 UI.Input 监听，手指滑出热区也不会丢失。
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
    self.bx_, self.by_ = 0, 0      -- 按下时的底座中心（绝对坐标）
    self.kx_, self.ky_ = 0, 0      -- 摇杆头偏移
    self.fade_ = 0                -- 激活高亮
    self.enabledInput_ = true
    local jw = self
    local ok = pcall(function()
        UI.Input.On("PointerMove", function(e) jw:HandleMove(e) end)
        UI.Input.On("PointerUp", function(e) jw:HandleUp(e) end)
    end)
    if not ok then print("[Joystick] global pointer listeners unavailable, using widget events only") end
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
    -- 底座落在手指处，但不贴出热区边缘
    local r = self.baseR_
    self.bx_ = math.max(l.x + r + 4, math.min(l.x + l.w - r - 4, ex))
    self.by_ = math.max(l.y + r + 4, math.min(l.y + l.h - r - 4, ey))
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
        local k = (n - dead) / (1 - dead) / math.max(n, 1e-4)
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

--- 当前输出（屏幕坐标：右正、下正）
function Joystick:GetVector()
    return self.vx_ or 0, self.vy_ or 0
end

function Joystick:SetInputEnabled(on)
    self.enabledInput_ = on
    if not on then self:HandleUp(nil) end
end

function Joystick:Step(dt)
    local t = self.active_ and 1 or 0
    self.fade_ = self.fade_ + (t - self.fade_) * math.min(1, dt * 10)
end

local function Arrow(nvg, cx, cy, ang, size, a)
    local ca, sa = math.cos(ang), math.sin(ang)
    local function P(px, py) return cx + px * ca - py * sa, cy + px * sa + py * ca end
    nvgBeginPath(nvg)
    local x1, y1 = P(size, 0)
    local x2, y2 = P(-size * 0.4, -size * 0.75)
    local x3, y3 = P(-size * 0.4, size * 0.75)
    nvgMoveTo(nvg, x1, y1); nvgLineTo(nvg, x2, y2); nvgLineTo(nvg, x3, y3)
    nvgClosePath(nvg)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, a))
    nvgFill(nvg)
end

function Joystick:Render(nvg)
    local cx, cy
    if self.active_ then cx, cy = self.bx_, self.by_ else cx, cy = self:DefaultCenter() end
    local r = self.baseR_
    local f = self.fade_
    -- 底座：半透明深海玻璃 + 细白边
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.2, r,
        nvgRGBA(20, 60, 100, math.floor(70 + 50 * f)), nvgRGBA(10, 36, 66, math.floor(120 + 50 * f))))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, math.floor(110 + 90 * f)))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r * 0.62)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 50))
    nvgStrokeWidth(nvg, 1.5)
    nvgStroke(nvg)
    local aa = math.floor(140 + 80 * f)
    local ar = r * 0.82
    Arrow(nvg, cx + ar, cy, 0, 7, aa)
    Arrow(nvg, cx - ar, cy, math.pi, 7, aa)
    Arrow(nvg, cx, cy - ar, -math.pi / 2, 7, aa)
    Arrow(nvg, cx, cy + ar, math.pi / 2, 7, aa)
    -- 摇杆头
    local kx, ky = cx + self.kx_, cy + self.ky_
    local kr = self.knobR_
    nvgBeginPath(nvg)
    nvgCircle(nvg, kx, ky + 3, kr)
    nvgFillColor(nvg, nvgRGBA(0, 20, 40, 70))
    nvgFill(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, kx, ky, kr)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, kx, ky - kr, kx, ky + kr,
        nvgRGBA(255, 255, 255, 235), nvgRGBA(196, 220, 240, 235)))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 255))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
end

W.Joystick = Joystick

-- ---------------------------------------------------------------------------
-- RoundButton：圆形动作按钮。glow ∈ [0,1] 控制外圈呼吸光（就绪状态提示）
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
end

function RoundButton:SetGlow(on)
    self.glowTarget_ = on and 1 or 0
end

function RoundButton:SetDim(on)
    self.dim_ = on
end

function RoundButton:Step(dt)
    self.time_ = self.time_ + dt
    self.glow_ = self.glow_ + (self.glowTarget_ - self.glow_) * math.min(1, dt * 6)
end

function RoundButton:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.5
    local r = math.min(l.w, l.h) * 0.5
    if self.glow_ > 0.01 then
        local pulse = 0.55 + 0.45 * math.sin(self.time_ * 4.2)
        local gr = r * (1.18 + 0.08 * pulse)
        nvgBeginPath(nvg)
        nvgCircle(nvg, cx, cy, gr + r * 0.25)
        nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.9, gr + r * 0.25,
            nvgRGBA(255, 214, 96, math.floor(170 * self.glow_ * pulse)), nvgRGBA(255, 214, 96, 0)))
        nvgFill(nvg)
    end
    -- 阴影
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy + 3, r)
    nvgFillColor(nvg, nvgRGBA(0, 16, 36, 80))
    nvgFill(nvg)
    -- 本体：深海玻璃渐变
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    local top = self.big_ and nvgRGBA(46, 104, 160, 225) or nvgRGBA(40, 92, 144, 210)
    local bot = self.big_ and nvgRGBA(14, 46, 86, 235) or nvgRGBA(12, 40, 74, 220)
    nvgFillPaint(nvg, nvgLinearGradient(nvg, cx, cy - r, cx, cy + r, top, bot))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, self.glow_ > 0.5 and 255 or 190))
    nvgStrokeWidth(nvg, self.big_ and 3 or 2)
    nvgStroke(nvg)
    -- 内圈高光
    nvgBeginPath(nvg)
    nvgArc(nvg, cx, cy, r * 0.84, math.pi * 1.1, math.pi * 1.9, NVG_CW or 2)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 70))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
    local s = r * (self.big_ and 1.12 or 1.05)
    Icons.Draw(nvg, self.kind_, cx - s * 0.5, cy - s * 0.5, s, s, self.dim_ and 0.55 or 1)
end

W.RoundButton = RoundButton

-- ---------------------------------------------------------------------------
-- FxLayer：资源飞入 + 飘字。预分配固定数量粒子槽，绝不在帧内新建表。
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

--- 物品从 (x0,y0) 飞到 (x1,y1)，抵达时回调 onArrive(arg)
function FxLayer:SpawnFly(kind, x0, y0, x1, y1, delay, onArrive, arg)
    for i = 1, FLY_SLOTS do
        local p = self.fly_[i]
        if not p.on then
            p.on, p.kind, p.x0, p.y0, p.x1, p.y1 = true, kind, x0, y0, x1, y1
            p.t, p.dur, p.delay, p.onArrive, p.arg = 0, 0.7, delay or 0, onArrive, arg
            return true
        end
    end
    if onArrive then onArrive(arg) end   -- 槽满：直接结算，不丢奖励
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
            local k = math.min(1, p.t / p.dur)
            local e = EaseInOut(k)
            local x = p.x0 + (p.x1 - p.x0) * e
            local y = p.y0 + (p.y1 - p.y0) * e - math.sin(k * math.pi) * 70   -- 抛物线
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
            local a = k < 0.7 and 255 or math.floor(255 * (1 - (k - 0.7) / 0.3))
            local pop = k < 0.15 and (0.6 + k / 0.15 * 0.5) or (1.1 - math.min(0.1, (k - 0.15)))
            local y = p.y - 46 * k
            nvgFontSize(nvg, p.size * pop)
            nvgFillColor(nvg, nvgRGBA(8, 30, 56, math.floor(a * 0.9)))
            nvgText(nvg, p.x + 1.5, y + 2, p.str)
            nvgFillColor(nvg, nvgRGBA(p.r, p.g, p.b, a))
            nvgText(nvg, p.x, y, p.str)
        end
    end
end

W.FxLayer = FxLayer

return W
