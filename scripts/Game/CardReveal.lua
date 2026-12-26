-- ============================================================================
-- Game/CardReveal.lua · 无框珍宝直出式获宝庆祝（移植自《挖到大宝藏了2》/ LootReveal）
-- 风格特征：
--   · 零卡牌框、零属性框、零重复文字标签，全部信息精简为一目了然的 4 层焦点：
--     1) 物品本色双层旋转放射光束 + 压暗深幕 + 环绕光点 + 礼花/金币/星芒粒子
--     2) 超大无框浮动立绘（OutBack 弹跳升起 + 底座光影 + 表面扫光）
--     3) 一条燕尾缎带（品级短词，4字仅出现1次）+ 物品名（1次）+ 5星金评级 + 1行精简短注
--     4) 底部脉冲「点击继续」提示（任意点击快进/收起，零运行时节点增删）
-- ============================================================================

local UI = require("urhox-libs/UI")
local Icons = require("Game/Icons")
local UIKit = require("Game/UIKit")
local POLAR_TIMING = { intro = 1.68, ready = 2.28 }

local CardReveal = {}
CardReveal.__index = CardReveal

local min, max, floor, sin, cos, abs, PI =
    math.min, math.max, math.floor, math.sin, math.cos, math.abs, math.pi
local rnd = math.random

local TIMING = {
    { intro = 0.45, ready = 0.70 },
    { intro = 0.60, ready = 0.90 },
    { intro = 0.80, ready = 1.20 },
    { intro = 1.35, ready = 1.95 },
}

local TIER_DEF = {
    { name = "凡品", label = "获得物品", rays = 6,  c = { 214, 206, 186 }, glow = { 255, 245, 220 } },
    { name = "良品", label = "获得佳品", rays = 10, c = { 82, 212, 154 },  glow = { 150, 255, 205 } },
    { name = "珍品", label = "珍品现世", rays = 14, c = { 176, 128, 255 }, glow = { 205, 168, 255 } },
    { name = "绝品", label = "传说遗珍", rays = 18, c = { 255, 198, 80 },  glow = { 255, 232, 154 } },
}

local INK = { 24, 16, 11 }
local CLOSE_DUR = 0.28
local MAX_PARTS = 96

local function clamp(v, lo, hi)
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

local function lerp(a, b, u) return a + (b - a) * u end

local function outCubic(u)
    u = 1.0 - clamp(u, 0.0, 1.0)
    return 1.0 - u * u * u
end

local function outBack(u, s)
    s = s or 1.70158
    u = clamp(u, 0.0, 1.0) - 1.0
    return u * u * ((s + 1.0) * u + s) + 1.0
end

local function seg(t, t0, t1)
    return clamp((t - t0) / max(1e-4, t1 - t0), 0.0, 1.0)
end

local function rr(a, b) return a + (b - a) * rnd() end

local function mixRgb(c1, c2, u)
    return { lerp(c1[1], c2[1], u), lerp(c1[2], c2[2], u), lerp(c1[3], c2[3], u) }
end

local function ci(v)
    local n = floor((tonumber(v) or 0) + 0.5)
    if n < 0 then return 0 elseif n > 255 then return 255 end
    return n
end

local function rgba(c, a)
    return nvgRGBA(ci(c[1]), ci(c[2]), ci(c[3]), ci(a == nil and 255 or a))
end

local function normalizeRgb(rgb, fallback)
    if type(rgb) ~= "table" or not rgb[1] or not rgb[2] or not rgb[3] then
        return { fallback[1], fallback[2], fallback[3] }
    end
    local r, g, b = tonumber(rgb[1]) or 255, tonumber(rgb[2]) or 255, tonumber(rgb[3]) or 255
    if r <= 1.05 and g <= 1.05 and b <= 1.05 then
        r, g, b = r * 255, g * 255, b * 255
    end
    local out = { clamp(r, 0, 255), clamp(g, 0, 255), clamp(b, 0, 255) }
    local luma = out[1] * 0.299 + out[2] * 0.587 + out[3] * 0.114
    if luma < 80 then out = mixRgb(out, { 255, 255, 255 }, 0.18) end
    return out
end

-- ---------------------------------------------------------------------------
-- 字体与描边文字辅助（兼容真机 NanoVG 与无头单测/QA 渲染桩）
-- ---------------------------------------------------------------------------
local function applyFont(vg, size, bold)
    local face = "sans"
    if UI.Theme and UI.Theme.FontFace then
        local ok, f = pcall(UI.Theme.FontFace, "sans", bold and "bold" or "normal")
        if ok and f then face = f end
    end
    nvgFontFace(vg, face)
    nvgFontSize(vg, max(8, size))
end

local function measureWidth(vg, s, size, bold)
    if not s or s == "" then return 0 end
    applyFont(vg, size, bold)
    local boundsFn = rawget(_G, "nvgTextBounds")
    if boundsFn then
        local ok, res = pcall(boundsFn, vg, 0, 0, s)
        if ok and type(res) == "number" and res > 0 then return res end
    end
    local w = 0
    for _, c in utf8.codes(s) do
        w = w + ((c > 255) and size * 1.05 or size * 0.58)
    end
    return w
end

local function drawOutlineText(vg, cx, y, s, maxW, size, col, bold, outlinePx, alpha255)
    if not s or s == "" or (alpha255 or 0) <= 1 then return end
    local useSize = size
    if maxW and maxW > 0 then
        local mw = measureWidth(vg, s, size, bold)
        if mw > maxW and mw > 1 then
            useSize = max(10, floor(size * (maxW / mw) * 10) * 0.1)
        end
    end
    applyFont(vg, useSize, bold)
    nvgTextAlign(vg, (rawget(_G, "NVG_ALIGN_CENTER") or 2) + (rawget(_G, "NVG_ALIGN_MIDDLE") or 16))
    local o = outlinePx or max(1.2, useSize * 0.085)
    local oa = ci(alpha255 * 0.92)
    nvgFillColor(vg, nvgRGBA(20, 14, 10, oa))
    for i = 0, 7 do
        local ang = i * PI * 0.25
        nvgText(vg, cx + cos(ang) * o, y + sin(ang) * o, s)
    end
    nvgFillColor(vg, rgba(col, alpha255))
    nvgText(vg, cx, y, s)
end

-- ---------------------------------------------------------------------------
-- 矢量绘图原语（光晕 / 星芒 / 五角星 / 双层放射光束 / 燕尾缎带）
-- ---------------------------------------------------------------------------
local function drawGlow(vg, x, y, r, c, a)
    if r <= 0.5 or (a or 0) <= 1 then return end
    nvgBeginPath(vg)
    nvgCircle(vg, x, y, r)
    nvgFillPaint(vg, nvgRadialGradient(vg, x, y, 0, r, rgba(c, a), rgba(c, 0)))
    nvgFill(vg)
end

local function drawStar4(vg, x, y, r, c, a, rot)
    if r <= 0.5 or a <= 1 then return end
    nvgSave(vg)
    nvgTranslate(vg, x, y)
    nvgRotate(vg, rot or 0)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -r)
    nvgQuadTo(vg, r * 0.16, -r * 0.16, r, 0)
    nvgQuadTo(vg, r * 0.16, r * 0.16, 0, r)
    nvgQuadTo(vg, -r * 0.16, r * 0.16, -r, 0)
    nvgQuadTo(vg, -r * 0.16, -r * 0.16, 0, -r)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(c, a))
    nvgFill(vg)
    nvgRestore(vg)
end

local function drawStar5Poly(vg, x, y, r, fill, a)
    nvgBeginPath(vg)
    for i = 0, 9 do
        local ang = -PI * 0.5 + i * PI * 0.2
        local rr0 = (i % 2 == 0) and r or (r * 0.45)
        local px, py = x + cos(ang) * rr0, y + sin(ang) * rr0
        if i == 0 then nvgMoveTo(vg, px, py) else nvgLineTo(vg, px, py) end
    end
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(fill, a))
    nvgFill(vg)
end

local function drawStar5(vg, x, y, r, fill, a)
    drawStar5Poly(vg, x, y, r + max(1.5, r * 0.16), INK, a)
    drawStar5Poly(vg, x, y, r, fill, a)
end

local function drawRays(vg, cx, cy, r0, r1, count, rot, width, c, a)
    if count <= 0 or a <= 1 then return end
    for i = 0, count - 1 do
        local ang = rot + i * PI * 2 / count
        local tipX, tipY = cx + cos(ang) * r1, cy + sin(ang) * r1
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx + cos(ang - width * 0.30) * r0, cy + sin(ang - width * 0.30) * r0)
        nvgLineTo(vg, cx + cos(ang - width) * r1, cy + sin(ang - width) * r1)
        nvgLineTo(vg, cx + cos(ang + width) * r1, cy + sin(ang + width) * r1)
        nvgLineTo(vg, cx + cos(ang + width * 0.30) * r0, cy + sin(ang + width * 0.30) * r0)
        nvgClosePath(vg)
        nvgFillPaint(vg, nvgLinearGradient(vg, cx + cos(ang) * r0, cy + sin(ang) * r0, tipX, tipY, rgba(c, a), rgba(c, 0)))
        nvgFill(vg)
    end
end

local function drawRibbon(vg, rw, rh, col, alphaMul)
    local a = ci(255 * alphaMul)
    local hw, hh = rw * 0.5, rh * 0.5
    local pad = 2.4

    -- 外描边深墨底
    nvgBeginPath(vg)
    nvgMoveTo(vg, -hw - rh * 0.62 - pad, -rh * 0.30 - pad)
    nvgLineTo(vg, -hw, -hh - pad)
    nvgLineTo(vg, hw, -hh - pad)
    nvgLineTo(vg, hw + rh * 0.62 + pad, -rh * 0.30 - pad)
    nvgLineTo(vg, hw + rh * 0.25 + pad * 0.4, 0)
    nvgLineTo(vg, hw + rh * 0.62 + pad, hh + pad)
    nvgLineTo(vg, hw, hh + pad)
    nvgLineTo(vg, -hw, hh + pad)
    nvgLineTo(vg, -hw - rh * 0.62 - pad, hh + pad)
    nvgLineTo(vg, -hw - rh * 0.25 - pad * 0.4, 0)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(INK, a))
    nvgFill(vg)

    -- 燕尾暗侧
    nvgBeginPath(vg)
    nvgMoveTo(vg, -hw - rh * 0.58, -rh * 0.28)
    nvgLineTo(vg, -hw - rh * 0.24, 0)
    nvgLineTo(vg, -hw - rh * 0.58, hh)
    nvgLineTo(vg, -hw + 2, hh)
    nvgLineTo(vg, -hw + 2, -hh)
    nvgClosePath(vg)
    nvgMoveTo(vg, hw + rh * 0.58, -rh * 0.28)
    nvgLineTo(vg, hw + rh * 0.24, 0)
    nvgLineTo(vg, hw + rh * 0.58, hh)
    nvgLineTo(vg, hw - 2, hh)
    nvgLineTo(vg, hw - 2, -hh)
    nvgClosePath(vg)
    nvgFillColor(vg, rgba(mixRgb(col, { 0, 0, 0 }, 0.44), a))
    nvgFill(vg)

    -- 渐变缎带主体
    local bev = min(5, hh * 0.24)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -hw + bev, -hh)
    nvgLineTo(vg, hw - bev, -hh)
    nvgLineTo(vg, hw, -hh + bev)
    nvgLineTo(vg, hw, hh - bev)
    nvgLineTo(vg, hw - bev, hh)
    nvgLineTo(vg, -hw + bev, hh)
    nvgLineTo(vg, -hw, hh - bev)
    nvgLineTo(vg, -hw, -hh + bev)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, -hh, 0, hh,
        rgba(mixRgb(col, { 255, 255, 255 }, 0.28), a),
        rgba(mixRgb(col, { 0, 0, 0 }, 0.28), a)))
    nvgFill(vg)

    -- 上下金边细线
    local gCol = mixRgb(col, { 255, 240, 188 }, 0.65)
    nvgBeginPath(vg)
    nvgRect(vg, -hw + bev + 2, -hh + 1.5, rw - (bev + 2) * 2, 1.5)
    nvgRect(vg, -hw + bev + 2, hh - 3.0, rw - (bev + 2) * 2, 1.5)
    nvgFillColor(vg, rgba(gCol, ci(195 * alphaMul)))
    nvgFill(vg)
end

-- ---------------------------------------------------------------------------
-- 轻量粒子 / 震屏 / 扩散环
-- ---------------------------------------------------------------------------
local function newFx()
    return { parts = {}, rings = {}, shakeAmp = 0, shakeT = 0, shakeDur = 0, time = 0 }
end

local function fxAdd(fx, o)
    if #fx.parts >= MAX_PARTS then return end
    o.t = 0
    o.life = o.life or 1.0
    o.vx = o.vx or 0
    o.vy = o.vy or 0
    o.g = o.g or 0
    o.drag = o.drag or 0
    o.rot = o.rot or 0
    o.vr = o.vr or 0
    o.size = o.size or 6
    fx.parts[#fx.parts + 1] = o
end

local function fxBurst(fx, x, y, n, base)
    for _ = 1, n do
        local a = rr(base.a0 or 0, base.a1 or PI * 2)
        local sp = rr(base.s0 or 80, base.s1 or 260)
        local o = {
            kind = base.kind,
            add = base.add,
            alpha = base.alpha,
            g = base.g,
            drag = base.drag,
            floor = base.floor,
            fadeIn = base.fadeIn,
            x = x + rr(-(base.jx or 0), base.jx or 0),
            y = y + rr(-(base.jy or 0), base.jy or 0),
            vx = cos(a) * sp,
            vy = sin(a) * sp,
            life = rr(base.l0 or 0.5, base.l1 or 1.1),
            size = rr(base.z0 or 4, base.z1 or 9),
            rot = rr(0, 6.28),
            vr = rr(-(base.spin or 6), base.spin or 6),
            color = base.colors and base.colors[rnd(#base.colors)] or base.color,
        }
        fxAdd(fx, o)
    end
end

local function fxRing(fx, x, y, r0, r1, color, life, width)
    fx.rings[#fx.rings + 1] = {
        x = x, y = y, r0 = r0, r1 = r1,
        color = color, t = 0, life = life or 0.6, w = width or 8,
    }
end

local function fxShake(fx, amp, dur)
    if amp > fx.shakeAmp then fx.shakeAmp = amp end
    dur = dur or 0.35
    fx.shakeT = max(fx.shakeT, dur)
    fx.shakeDur = max(fx.shakeDur or 0, dur)
end

local function fxUpdate(fx, dt)
    fx.time = fx.time + dt
    for i = #fx.parts, 1, -1 do
        local p = fx.parts[i]
        p.vy = p.vy + p.g * dt
        local k = 1.0 / (1.0 + p.drag * dt)
        p.vx = p.vx * k
        p.vy = p.vy * k
        p.x = p.x + p.vx * dt
        p.y = p.y + p.vy * dt
        p.rot = p.rot + p.vr * dt
        if p.floor and p.y > p.floor then
            p.y = p.floor
            p.vy = -p.vy * 0.35
            p.vx = p.vx * 0.6
        end
        p.t = p.t + dt
        if p.t >= p.life then table.remove(fx.parts, i) end
    end
    for i = #fx.rings, 1, -1 do
        local r = fx.rings[i]
        r.t = r.t + dt
        if r.t >= r.life then table.remove(fx.rings, i) end
    end
    if fx.shakeT > 0 then
        fx.shakeT = max(0, fx.shakeT - dt)
        if fx.shakeT <= 0 then fx.shakeAmp = 0; fx.shakeDur = 0 end
    end
end

local function fxDraw(vg, fx, alphaMul)
    for _, r in ipairs(fx.rings) do
        local u = outCubic(r.t / r.life)
        local rad = lerp(r.r0, r.r1, u)
        nvgBeginPath(vg)
        nvgCircle(vg, r.x, r.y, max(0, rad))
        nvgStrokeColor(vg, rgba(r.color, 225 * (1.0 - r.t / r.life) * alphaMul))
        nvgStrokeWidth(vg, max(0.5, r.w * (1.0 - u * 0.7)))
        nvgStroke(vg)
    end
    for _, p in ipairs(fx.parts) do
        local u = p.t / p.life
        local fade = p.fadeIn and clamp(p.t / p.fadeIn, 0, 1) or 1
        local a = (p.alpha or 255) * fade * (1.0 - u) * alphaMul
        local c = p.color or { 255, 230, 160 }
        local s = p.size * 1.45
        local kind = p.kind or "dot"
        if kind == "star" then
            local tw = 0.6 + 0.4 * sin(p.t * 18 + p.size)
            drawGlow(vg, p.x, p.y, s * 1.7, c, a * 0.45)
            drawStar4(vg, p.x, p.y, s * tw, mixRgb(c, { 255, 255, 255 }, 0.55), a, p.rot * 0.2)
        elseif kind == "confetti" then
            nvgSave(vg)
            nvgTranslate(vg, p.x, p.y)
            nvgRotate(vg, p.rot)
            local ch = s * 0.55 * abs(cos(p.rot * 2)) + 2.0
            nvgBeginPath(vg)
            nvgRect(vg, -s * 0.5, -ch * 0.5, s, ch)
            nvgFillColor(vg, rgba(c, a))
            nvgFill(vg)
            nvgRestore(vg)
        elseif kind == "coin" then
            local wv = abs(cos(p.rot)) * s + s * 0.16
            nvgBeginPath(vg)
            nvgEllipse(vg, p.x, p.y, wv + 1.5, s + 1.5)
            nvgFillColor(vg, rgba({ 110, 66, 16 }, a))
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgEllipse(vg, p.x, p.y, wv, s)
            nvgFillColor(vg, rgba({ 246, 196, 84 }, a))
            nvgFill(vg)
            nvgBeginPath(vg)
            nvgRect(vg, p.x - wv * 0.25, p.y - s * 0.25, wv * 0.5, s * 0.5)
            nvgFillColor(vg, rgba({ 120, 74, 20 }, a * 0.8))
            nvgFill(vg)
        else
            drawGlow(vg, p.x, p.y, s * 2.0, c, a * 0.5)
            nvgBeginPath(vg)
            nvgCircle(vg, p.x, p.y, s * 0.5)
            nvgFillColor(vg, rgba(mixRgb(c, { 255, 255, 255 }, 0.5), a))
            nvgFill(vg)
        end
    end
end

-- ---------------------------------------------------------------------------
-- 实例状态机（单全屏面板，零子节点增删）
-- ---------------------------------------------------------------------------
function CardReveal.New(rootPanel, opts)
    opts = opts or {}
    local self = setmetatable({
        root = rootPanel,
        opts = opts,
        active = false,
        entry = nil,
        queue = {},
        t = 0,
        tier = 4,
        col = { 255, 198, 80 },
        glow = { 255, 232, 154 },
        fx = newFx(),
        spawned = {},
        dustAcc = 0,
        closing = nil,
        downArmed = false,
    }, CardReveal)

    local overlay = UI.Panel({
        id = "card-reveal-overlay",
        position = "absolute",
        left = 0, top = 0, width = "100%", height = "100%",
        zIndex = opts.zIndex or 180,
        visible = false,
        pointerEvents = "auto",
        onPointerDown = function() self.downArmed = true end,
        onPointerUp = function()
            if self.downArmed then
                self.downArmed = false
                self.pointerTapped = true
                self:Tap()
            end
        end,
        onClick = function()
            if not self.pointerTapped then self:Tap() end
            self.pointerTapped = false
        end,
    })
    overlay.Render = function(panel, vg) self:Render(panel, vg) end
    self.overlay = overlay
    if rootPanel then rootPanel:AddChild(overlay) end
    return self
end

local function startEntry(self, item)
    local info = item and item.info or {}
    self.entry = item
    self.active = true
    self.t = 0
    self.closing = nil
    self.downArmed = false
    self.pointerTapped = false
    self.spawned = {}
    self.dustAcc = 0
    self.fx = newFx()
    self.tier = clamp(floor(tonumber(info.tier) or 3), 1, 4)
    local td = TIER_DEF[self.tier]
    self.timing = info.polar and POLAR_TIMING or TIMING[self.tier]
    self.col = normalizeRgb(info.rgb or info.color, td.c)
    self.glow = info.glow and normalizeRgb(info.glow, td.glow) or mixRgb(self.col, { 255, 252, 236 }, 0.38)
    if self.overlay then self.overlay:SetVisible(true) end
end

function CardReveal:Busy()
    return self.active or #self.queue > 0
end

function CardReveal:Push(info, onClose)
    if type(info) ~= "table" then return end
    local item = { info = info, onClose = onClose or info.onClose }
    if self.active and not self.closing then
        self.queue[#self.queue + 1] = item
        return
    end
    startEntry(self, item)
end

function CardReveal:Tap()
    if not self.active then return true end
    local tm = self.timing
    if self.t < tm.ready then
        self.t = tm.ready
        return false
    end
    if not self.closing then
        self.closing = 0
    end
    return true
end

function CardReveal:Collect()
    self:Tap()
end

function CardReveal:Clear()
    self.active = false
    self.closing = nil
    self.entry = nil
    self.downArmed = false
    self.queue = {}
    self.spawned = {}
    self.fx = newFx()
    if self.overlay then self.overlay:SetVisible(false) end
end

local function once(self, key, t0, fn)
    if self.t >= t0 and not self.spawned[key] then
        self.spawned[key] = true
        fn()
    end
end

local function spawnTimed(self)
    local tier = self.tier
    local tm = self.timing
    local col = self.col
    local glow = self.glow

    if tier == 4 then
        once(self, "boom", 0.55, function()
            fxShake(self.fx, 26, 0.48)
            fxBurst(self.fx, 0, 0, 34, {
                kind = "confetti",
                colors = { col, glow, { 255, 214, 96 }, { 255, 246, 224 } },
                s0 = 520, s1 = 1280,
                a0 = -PI * 0.95, a1 = -PI * 0.05,
                g = 1250, l0 = 1.5, l1 = 2.4,
                z0 = 11, z1 = 19, spin = 10, drag = 0.8,
            })
            fxBurst(self.fx, 0, 0, 18, {
                kind = "coin",
                s0 = 480, s1 = 1140,
                a0 = -PI * 0.90, a1 = -PI * 0.10,
                g = 2250, l0 = 1.3, l1 = 1.9,
                z0 = 11, z1 = 17, spin = 15, floor = 780,
            })
            fxRing(self.fx, 0, 0, 88, 860, glow, 0.78, 18)
        end)
    elseif tier == 3 then
        once(self, "ring3", tm.intro * 0.65, function()
            fxShake(self.fx, 12, 0.28)
            fxRing(self.fx, 0, 0, 70, 620, glow, 0.58, 12)
        end)
    end

    once(self, "sparkle", tm.intro * 0.80, function()
        fxBurst(self.fx, 0, 0, 8 + tier * 5, {
            kind = "star", add = true, color = glow,
            s0 = 120, s1 = 220 + tier * 105,
            l0 = 0.60, l1 = 1.20,
            z0 = 8, z1 = 12 + tier * 3, drag = 2.0,
        })
    end)

    if tier >= 3 and self.t > tm.intro then
        self.dustAcc = self.dustAcc + 1
        if self.dustAcc % 6 == 0 then
            fxAdd(self.fx, {
                kind = "star", add = true, color = glow,
                x = (rnd() - 0.5) * 900, y = -620,
                vy = 130 + rnd() * 90, vx = (rnd() - 0.5) * 40,
                life = 2.8, size = 6 + rnd() * 6, fadeIn = 0.3,
            })
        end
    end
end

function CardReveal:Update(dt)
    if not self.active then return end
    dt = min(dt or 0, 0.05)
    self.t = self.t + dt
    spawnTimed(self)
    fxUpdate(self.fx, dt)
    if self.closing then
        self.closing = self.closing + dt
        if self.closing >= CLOSE_DUR then
            local closed = self.entry
            self.active = false
            self.closing = nil
            self.entry = nil
            if closed and closed.onClose then pcall(closed.onClose, closed.info) end
            if #self.queue > 0 then
                startEntry(self, table.remove(self.queue, 1))
            elseif self.overlay then
                self.overlay:SetVisible(false)
            end
        end
    end
end

-- Only the research case uses this prelude. No inventory mutation here.
local function polarIntro(vg, cx, cy, unit, t)
    local fade = 1-seg(t,.97,1.24)
    if fade <= 0 then return end
    local breakAt = .55
    local k = seg(t,breakAt,1.21)
    local size = unit*.59*outBack(seg(t,0,.32),1.25)
    local shake = sin(t*87)*unit*.012*seg(t,.26,.5)*(1-seg(t,.55,.61))
    local y = cy+unit*(.12*k+.18*k*k)
    local opening = seg(t,.54,.61)
    local w = size*(1-.2*k)
    if w>1 then
        UIKit.Draw(vg,"polar_case",cx+shake-w/2,y-w/2,w,w,(1-opening)*fade)
        if opening>0 then UIKit.Draw(vg,"polar_open",cx-w/2,y-w*.55,w,w,opening*fade) end
    end
    if k>0 then
        drawGlow(vg,cx,cy,unit*.48,{151,238,255},220*(1-k)^2)
        for i=1,8 do
            local a=i*PI*.25+.18
            local r=unit*(.15+(.37+.06*(i%3))*outCubic(k))
            local s=unit*(.11+.022*(i%3))*(1-.54*k)
            nvgSave(vg)
            nvgTranslate(vg,cx+cos(a)*r,cy+sin(a)*r*.76+unit*.26*k*k)
            nvgRotate(vg,a+k*(i%2==0 and 3 or -3))
            UIKit.Draw(vg,"ice_splinters",-s/2,-s/2,s,s,(1-k)*fade)
            nvgRestore(vg)
        end
    end
    drawOutlineText(vg,cx,cy+unit*.37,"冰封科考箱",unit*.8,unit*.064,{209,249,255},true,2,255*seg(t,.08,.29)*(1-seg(t,.64,.88)))
end

function CardReveal:Render(panel, vg)
    if not self.active or not self.entry then return end
    local l = panel:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h
    if w <= 10 or h <= 10 then return end

    local info = self.entry.info or {}
    local tier = self.tier
    local t = self.t
    local tm = self.timing
    local td = TIER_DEF[tier] or TIER_DEF[3]
    local col = self.col
    local glow = self.glow
    local closeK = self.closing and clamp(1.0 - self.closing / CLOSE_DUR, 0.0, 1.0) or 1.0
    local unit = min(w, h * 0.60)
    local cx = x + w * 0.5
    local cy = y + h * 0.37

    local shx, shy = 0, 0
    if self.fx.shakeT > 0 then
        local sk = self.fx.shakeAmp * (self.fx.shakeT / max(0.01, self.fx.shakeDur or 0.35))
        shx = sin(self.fx.time * 71) * sk * unit / 1000
        shy = cos(self.fx.time * 59) * sk * 0.7 * unit / 1000
    end

    nvgSave(vg)
    nvgGlobalAlpha(vg, closeK)
    nvgTranslate(vg, shx, shy)

    -- 1. 深邃压暗背景 + 物品本色径向气氛光晕
    local dim = outCubic(seg(t, 0, 0.30)) * (tier >= 3 and 232 or 218)
    nvgBeginPath(vg)
    nvgRect(vg, x - 40, y - 40, w + 80, h + 80)
    nvgFillColor(vg, nvgRGBA(8, 10, 16, ci(dim)))
    nvgFill(vg)
    drawGlow(vg, cx, cy, unit * 0.92, col, 96 * seg(t, 0.08, 0.45) * closeK)

    -- 2. 绝品开场金白全屏闪
    if tier == 4 then
        local fl = seg(t, 0.50, 0.62)
        if fl > 0 and fl < 1 then
            nvgBeginPath(vg)
            nvgRect(vg, x - 40, y - 40, w + 80, h + 80)
            nvgFillColor(vg, rgba(mixRgb(glow, { 255, 250, 232 }, 0.7), 235 * (1.0 - fl) * closeK))
            nvgFill(vg)
        end
    end

    -- 3. 双层旋转放射光束（叠加态安全降级）
    local rayK = outCubic(seg(t, 0.12, tm.intro))
    if rayK > 0.01 then
        local gco = rawget(_G, "nvgGlobalCompositeOperation")
        local lighter = rawget(_G, "NVG_LIGHTER")
        if gco and lighter then
            nvgSave(vg)
            gco(vg, lighter)
            drawRays(vg, cx, cy, unit * 0.11, unit * (0.58 + 0.52 * rayK), td.rays, t * 0.25, 0.085, glow, (70 + tier * 10) * rayK * closeK)
            if tier >= 4 then
                drawRays(vg, cx, cy, unit * 0.10, unit * 1.18 * rayK, 9, -t * 0.16, 0.05, { 255, 250, 228 }, 78 * rayK * closeK)
            end
            nvgRestore(vg)
        else
            drawRays(vg, cx, cy, unit * 0.11, unit * (0.58 + 0.52 * rayK), td.rays, t * 0.25, 0.085, glow, (62 + tier * 8) * rayK * closeK)
            if tier >= 4 then
                drawRays(vg, cx, cy, unit * 0.10, unit * 1.12 * rayK, 9, -t * 0.16, 0.048, { 255, 250, 228 }, 54 * rayK * closeK)
            end
        end
    end
    drawGlow(vg, cx, cy, unit * (0.38 + 0.05 * sin(t * 3.0)), glow, (140 + tier * 10) * seg(t, 0.08, 0.38) * closeK)

    -- 4. 高阶环绕宝石光点
    if tier >= 3 then
        local ok = seg(t, 0.26, tm.intro)
        if ok > 0.01 then
            for i = 0, 11 do
                local a = t * (1.2 + (i % 3) * 0.3) + i * PI / 6
                local rr0 = unit * (0.36 + 0.05 * sin(t * 2.0 + i))
                drawGlow(vg, cx + cos(a) * rr0, cy + sin(a) * rr0 * 0.48, 9, glow, 200 * ok * closeK)
            end
        end
    end

    -- 5. 无框超大珍品立绘（OutBack 弹跳升起 + 轻微悬浮 + 底座光影）
    if info.polar then polarIntro(vg,cx,cy,unit,t) end
    local rise = outBack(seg(t, info.polar and .89 or tier == 4 and 0.42 or 0.08, tm.intro), 1.6)
    local size = unit * (0.46 + 0.04 * tier)
    local iy = cy + (1.0 - rise) * h * 0.28 + sin(t * 2.2) * 5
    local sc = 0.60 + 0.40 * rise
    local drawSz = size * sc

    nvgSave(vg)
    if info.polar then
        iy=cy+(1-rise)*unit*.15+sin(t*2.2)*5
        drawSz=size*(.13+.87*rise)
        nvgGlobalAlpha(vg,closeK*seg(t,.89,1.14))
    end
    nvgBeginPath(vg)
    nvgEllipse(vg, cx, iy + drawSz * 0.50, drawSz * 0.52, drawSz * 0.12)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, iy + drawSz * 0.50, 2, drawSz * 0.52,
        rgba(glow, 170 * closeK), rgba(glow, 0)))
    nvgFill(vg)
    if info.iconKind then
        Icons.Draw(vg, info.iconKind, cx - drawSz * 0.5, iy - drawSz * 0.5, drawSz, drawSz, closeK)
    elseif info.drawArt then
        info.drawArt(vg, cx - drawSz * 0.5, iy - drawSz * 0.5, drawSz, drawSz, t)
    end
    nvgRestore(vg)

    -- 6. 表面扫光
    local sweep = seg(t, tm.intro - 0.10, tm.intro + 0.48)
    if sweep > 0 and sweep < 1 then
        drawGlow(vg, cx - size * 0.6 + sweep * size * 1.2, iy - size * 0.1, size * 0.22, { 255, 255, 240 }, 95 * sin(sweep * PI) * closeK)
    end

    -- 7. 礼花 / 弹跳金币 / 星尘 / 扩张光环
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgScale(vg, unit / 1000, unit / 1000)
    fxDraw(vg, self.fx, closeK)
    nvgRestore(vg)

    -- 8. 燕尾缎带（1 次）+ 名称（1 次）+ 5 星金评级 + 1 行精简短注
    local tk = outBack(seg(t, tm.intro * 0.68, tm.intro + 0.24), 2.0)
    local rw = unit * (tier == 4 and 0.68 or 0.58)
    local rh = unit * 0.13
    local promptY = y + h - 54
    local by = min(promptY - rh * 3.45, cy + size * 0.68)
    if tk > 0.01 then
        local ribbonTxt = info.ribbon or info.header or td.label
        local titleAlpha = ci(255 * clamp(tk, 0, 1) * closeK)
        nvgSave(vg)
        nvgTranslate(vg, cx, by)
        nvgScale(vg, tk, tk)
        drawRibbon(vg, rw, rh, col, closeK)
        drawOutlineText(vg, 0, 0, ribbonTxt, rw - 16, rh * 0.56, { 255, 250, 236, 255 }, true, max(1.2, rh * 0.06), titleAlpha)
        nvgRestore(vg)

        local na = seg(t, tm.intro, tm.intro + 0.28)
        local nAlpha = ci(255 * na * closeK)
        if nAlpha > 2 then
            local nameRgb = mixRgb(col, { 255, 252, 245 }, 0.68)
            drawOutlineText(vg, cx, by + rh * 1.28, info.name or "", w - 48, unit * 0.09, nameRgb, true, max(1.6, unit * 0.008), nAlpha)

            local stars = clamp(floor(tonumber(info.stars) or tier), 1, 5)
            local sr = unit * 0.036
            local starY = by + rh * 2.18
            for i = 1, stars do
                local sk = outBack(seg(t, tm.intro + 0.08 + i * 0.07, tm.intro + 0.26 + i * 0.07), 2.8)
                if sk > 0.01 then
                    local sx = cx + (i - (stars + 1) * 0.5) * sr * 2.65
                    drawGlow(vg, sx, starY, sr * 2.0 * sk, glow, 92 * na * closeK)
                    drawStar5(vg, sx, starY, sr * sk, { 255, 214, 96 }, 255 * na * closeK)
                end
            end

            local noteTxt = info.note or info.statLore or ""
            if noteTxt ~= "" then
                drawOutlineText(vg, cx, by + rh * 3.00, noteTxt, w - 56, max(12, unit * 0.046), { 232, 224, 206, 255 }, false, 1.1, nAlpha)
            end
        end
    end

    -- 9. 底部脉冲继续提示
    if t >= tm.ready then
        local pulse = ci((188 + 67 * sin(t * 4.0)) * closeK)
        drawOutlineText(vg, cx, promptY, "点击继续", w - 60, max(13, unit * 0.044), { 248, 240, 220, 255 }, true, 1.5, pulse)
    end

    nvgRestore(vg)
end

return CardReveal
