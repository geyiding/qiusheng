-- ============================================================================
-- Game/Icons.lua · NanoVG 程序化图标库（无外部贴图，统一画风）
-- 用法：Icons.Draw(vg, kind, x, y, w, h, alpha)
--   kind 见文件末尾 DRAW 表；x/y/w/h 为绘制框（基准像素），图标在框内居中、按短边缩放。
-- 画风：圆润、粗描边（深色外轮廓）、两段式渐变高光——与 HUD 的“深海玻璃 + 金色点缀”一致。
-- 正式美术资源到位后，可在 DRAW 表里按 kind 换成 nvgImagePattern 贴图，调用方无需改动。
-- ============================================================================

local Icons = {}

local ROUND = NVG_ROUND or 1
local CW = NVG_CW or 2
local CCW = NVG_CCW or 1
local PI = math.pi

local function C(r, g, b, a) return nvgRGBA(r, g, b, a or 255) end

local OUTLINE = { 18, 40, 66 }

local function fillStroke(vg, fill, sw, stroke)
    nvgFillColor(vg, fill)
    nvgFill(vg)
    if sw and sw > 0 then
        nvgStrokeColor(vg, stroke or C(OUTLINE[1], OUTLINE[2], OUTLINE[3], 230))
        nvgStrokeWidth(vg, sw)
        nvgStroke(vg)
    end
end

local function vgrad(vg, x, y, h, c1, c2)
    return nvgLinearGradient(vg, x, y, x, y + h, c1, c2)
end

-- ---------------------------------------------------------------------------
-- 生存属性
-- ---------------------------------------------------------------------------
local function heart(vg, cx, cy, s)
    local w = s * 0.46
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy + s * 0.36)
    nvgBezierTo(vg, cx - w * 1.25, cy - s * 0.02, cx - w * 0.9, cy - s * 0.46, cx, cy - s * 0.18)
    nvgBezierTo(vg, cx + w * 0.9, cy - s * 0.46, cx + w * 1.25, cy - s * 0.02, cx, cy + s * 0.36)
    nvgClosePath(vg)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.4, s * 0.8, C(255, 128, 140), C(222, 44, 70)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(110, 16, 34, 220)); nvgStrokeWidth(vg, s * 0.07); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx - s * 0.17, cy - s * 0.12, s * 0.08, s * 0.05)
    nvgFillColor(vg, C(255, 255, 255, 170)); nvgFill(vg)
end

local function drop(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - s * 0.44)
    nvgBezierTo(vg, cx + s * 0.08, cy - s * 0.26, cx + s * 0.34, cy - s * 0.04, cx + s * 0.32, cy + s * 0.14)
    nvgArc(vg, cx, cy + s * 0.12, s * 0.32, 0, PI, CW)
    nvgBezierTo(vg, cx - s * 0.34, cy - s * 0.04, cx - s * 0.08, cy - s * 0.26, cx, cy - s * 0.44)
    nvgClosePath(vg)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.44, s * 0.88, C(140, 214, 255), C(28, 110, 220)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(10, 50, 110, 220)); nvgStrokeWidth(vg, s * 0.07); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx - s * 0.12, cy + s * 0.08, s * 0.06, s * 0.1)
    nvgFillColor(vg, C(255, 255, 255, 170)); nvgFill(vg)
end

local function food(vg, cx, cy, s)
    -- 鸡腿：肉 + 骨头
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, -PI / 4)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -s * 0.06, s * 0.05, s * 0.12, s * 0.32, s * 0.05)
    fillStroke(vg, C(250, 240, 224), s * 0.06)
    nvgBeginPath(vg)
    nvgCircle(vg, -s * 0.07, s * 0.38, s * 0.07)
    nvgCircle(vg, s * 0.07, s * 0.38, s * 0.07)
    fillStroke(vg, C(250, 240, 224), s * 0.05)
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, -s * 0.1, s * 0.24, s * 0.27)
    nvgFillPaint(vg, vgrad(vg, 0, -s * 0.37, s * 0.54, C(255, 176, 70), C(206, 100, 26)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(110, 50, 10, 220)); nvgStrokeWidth(vg, s * 0.07); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, -s * 0.08, -s * 0.2, s * 0.07, s * 0.05)
    nvgFillColor(vg, C(255, 236, 190, 190)); nvgFill(vg)
    nvgRestore(vg)
end

-- ---------------------------------------------------------------------------
-- 资源 / 物品
-- ---------------------------------------------------------------------------
local function wood(vg, cx, cy, s)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, -0.35)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -s * 0.4, -s * 0.17, s * 0.62, s * 0.34, s * 0.08)
    nvgFillPaint(vg, vgrad(vg, 0, -s * 0.17, s * 0.34, C(196, 132, 70), C(132, 80, 36)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(70, 38, 14, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, s * 0.22, 0, s * 0.14, s * 0.17)
    fillStroke(vg, C(240, 200, 140), s * 0.06, C(70, 38, 14, 230))
    nvgBeginPath(vg)
    nvgEllipse(vg, s * 0.22, 0, s * 0.07, s * 0.09)
    nvgStrokeColor(vg, C(176, 118, 60)); nvgStrokeWidth(vg, s * 0.035); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -s * 0.3, -s * 0.05); nvgLineTo(vg, -s * 0.05, -s * 0.05)
    nvgStrokeColor(vg, C(110, 64, 26, 200)); nvgStrokeWidth(vg, s * 0.03); nvgStroke(vg)
    nvgRestore(vg)
end

local function scrap(vg, cx, cy, s)
    nvgBeginPath(vg)
    for i = 0, 5 do
        local a = PI / 6 + i * PI / 3
        local r = s * (i % 2 == 0 and 0.4 or 0.34)
        local x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        if i == 0 then nvgMoveTo(vg, x, y) else nvgLineTo(vg, x, y) end
    end
    nvgClosePath(vg)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.4, s * 0.8, C(206, 218, 230), C(112, 128, 146)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(40, 52, 66, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.16, cy - s * 0.12, s * 0.045)
    nvgCircle(vg, cx + s * 0.16, cy + s * 0.12, s * 0.045)
    nvgCircle(vg, cx + s * 0.14, cy - s * 0.14, s * 0.045)
    nvgFillColor(vg, C(70, 84, 100)); nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.22, cy + s * 0.08); nvgLineTo(vg, cx - s * 0.02, cy + s * 0.2)
    nvgStrokeColor(vg, C(255, 255, 255, 150)); nvgStrokeWidth(vg, s * 0.04); nvgStroke(vg)
end

local function coin(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.42)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.42, s * 0.84, C(255, 232, 120), C(230, 150, 20)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(120, 70, 0, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.28)
    nvgStrokeColor(vg, C(196, 118, 10, 230)); nvgStrokeWidth(vg, s * 0.05); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - s * 0.15); nvgLineTo(vg, cx + s * 0.11, cy)
    nvgLineTo(vg, cx, cy + s * 0.15); nvgLineTo(vg, cx - s * 0.11, cy)
    nvgClosePath(vg)
    nvgFillColor(vg, C(255, 248, 200)); nvgFill(vg)
end

local function leaf(vg, cx, cy, s)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, -0.6)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -s * 0.44)
    nvgBezierTo(vg, s * 0.3, -s * 0.2, s * 0.26, s * 0.22, 0, s * 0.42)
    nvgBezierTo(vg, -s * 0.26, s * 0.22, -s * 0.3, -s * 0.2, 0, -s * 0.44)
    nvgClosePath(vg)
    nvgFillPaint(vg, vgrad(vg, 0, -s * 0.44, s * 0.86, C(130, 220, 110), C(40, 140, 60)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(16, 70, 30, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0, -s * 0.36); nvgLineTo(vg, 0, s * 0.4)
    for i = -2, 2 do
        local y = i * s * 0.13
        nvgMoveTo(vg, 0, y); nvgLineTo(vg, -s * 0.16, y - s * 0.08)
        nvgMoveTo(vg, 0, y); nvgLineTo(vg, s * 0.16, y - s * 0.08)
    end
    nvgStrokeColor(vg, C(20, 96, 40, 200)); nvgStrokeWidth(vg, s * 0.035); nvgStroke(vg)
    nvgRestore(vg)
end

local function coconut(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy + s * 0.04, s * 0.36)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx - s * 0.12, cy - s * 0.1, s * 0.05, s * 0.42, C(176, 120, 70), C(96, 58, 28)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(50, 26, 8, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.09, cy - s * 0.06, s * 0.045)
    nvgCircle(vg, cx + s * 0.09, cy - s * 0.06, s * 0.045)
    nvgCircle(vg, cx, cy + s * 0.07, s * 0.045)
    nvgFillColor(vg, C(56, 30, 12)); nvgFill(vg)
    -- 小叶子
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx + s * 0.1, cy - s * 0.3)
    nvgBezierTo(vg, cx + s * 0.3, cy - s * 0.5, cx + s * 0.44, cy - s * 0.36, cx + s * 0.4, cy - s * 0.3)
    nvgBezierTo(vg, cx + s * 0.3, cy - s * 0.24, cx + s * 0.2, cy - s * 0.26, cx + s * 0.1, cy - s * 0.3)
    fillStroke(vg, C(90, 190, 90), s * 0.04, C(20, 80, 30, 230))
end

-- ---------------------------------------------------------------------------
-- 按钮图标（白色主体 + 深色描边）
-- ---------------------------------------------------------------------------
local WHITE = { 255, 255, 255 }

local function whiteFill(vg, s)
    fillStroke(vg, C(WHITE[1], WHITE[2], WHITE[3]), s * 0.05, C(20, 50, 84, 200))
end

local function gear(vg, cx, cy, s)
    nvgBeginPath(vg)
    local teeth = 8
    for i = 0, teeth * 2 - 1 do
        local a = i * PI / teeth
        local r = (i % 2 == 0) and s * 0.42 or s * 0.32
        local a1, a2 = a - PI / teeth * 0.42, a + PI / teeth * 0.42
        local x1, y1 = cx + math.cos(a1) * r, cy + math.sin(a1) * r
        local x2, y2 = cx + math.cos(a2) * r, cy + math.sin(a2) * r
        if i == 0 then nvgMoveTo(vg, x1, y1) else nvgLineTo(vg, x1, y1) end
        nvgLineTo(vg, x2, y2)
    end
    nvgClosePath(vg)
    nvgFillColor(vg, C(250, 252, 255)); nvgFill(vg)
    nvgStrokeColor(vg, C(30, 60, 96, 200)); nvgStrokeWidth(vg, s * 0.05); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.14)
    nvgFillColor(vg, C(44, 92, 140)); nvgFill(vg)
end

local function bag(vg, cx, cy, s)
    -- 背包：主体 + 翻盖 + 提手 + 口袋
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.12, cy - s * 0.3)
    nvgBezierTo(vg, cx - s * 0.12, cy - s * 0.46, cx + s * 0.12, cy - s * 0.46, cx + s * 0.12, cy - s * 0.3)
    nvgStrokeColor(vg, C(255, 255, 255)); nvgStrokeWidth(vg, s * 0.07); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.32, cy - s * 0.3, s * 0.64, s * 0.68, s * 0.18)
    whiteFill(vg, s)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.32, cy - s * 0.3, s * 0.64, s * 0.26, s * 0.14)
    fillStroke(vg, C(220, 234, 248), s * 0.04, C(20, 50, 84, 160))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.18, cy + s * 0.06, s * 0.36, s * 0.2, s * 0.06)
    nvgStrokeColor(vg, C(60, 100, 140)); nvgStrokeWidth(vg, s * 0.045); nvgStroke(vg)
end

local function hammer(vg, cx, cy, s)
    -- 锤子 + 锯（建造）
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, PI / 4)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -s * 0.05, -s * 0.12, s * 0.1, s * 0.56, s * 0.04)
    whiteFill(vg, s)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -s * 0.26, -s * 0.36, s * 0.52, s * 0.22, s * 0.05)
    whiteFill(vg, s)
    nvgRestore(vg)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, -PI / 4)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -s * 0.05, -s * 0.42)
    nvgLineTo(vg, s * 0.09, -s * 0.42)
    nvgLineTo(vg, s * 0.09, s * 0.16)
    nvgLineTo(vg, -s * 0.05, s * 0.24)
    nvgClosePath(vg)
    whiteFill(vg, s)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -s * 0.07, s * 0.2, s * 0.14, s * 0.22, s * 0.05)
    whiteFill(vg, s)
    nvgRestore(vg)
end

local function hand(vg, cx, cy, s)
    -- 张开的手（打捞）
    local fw = s * 0.12
    local tops = { { -0.21, -0.18 }, { -0.07, -0.30 }, { 0.07, -0.30 }, { 0.21, -0.20 } }
    for _, f in ipairs(tops) do
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx + s * f[1] - fw / 2, cy + s * f[2] - s * 0.14, fw, s * 0.46, fw / 2)
        whiteFill(vg, s)
    end
    nvgSave(vg)
    nvgTranslate(vg, cx - s * 0.26, cy + s * 0.12)
    nvgRotate(vg, -0.7)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -fw / 2, -s * 0.22, fw, s * 0.3, fw / 2)
    whiteFill(vg, s)
    nvgRestore(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.28, cy - s * 0.02, s * 0.56, s * 0.42, s * 0.16)
    whiteFill(vg, s)
end

local function alert(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.44)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.44, s * 0.88, C(255, 226, 120), C(236, 156, 24)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(255, 255, 255, 220)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.06, cy - s * 0.27, s * 0.12, s * 0.32, s * 0.05)
    nvgCircle(vg, cx, cy + s * 0.18, s * 0.07)
    nvgFillColor(vg, C(255, 255, 255)); nvgFill(vg)
end

local function diamond(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - s * 0.4); nvgLineTo(vg, cx + s * 0.3, cy)
    nvgLineTo(vg, cx, cy + s * 0.4); nvgLineTo(vg, cx - s * 0.3, cy)
    nvgClosePath(vg)
    nvgFillColor(vg, C(255, 210, 90)); nvgFill(vg)
end

local function check(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.44)
    nvgFillColor(vg, C(72, 200, 96)); nvgFill(vg)
    nvgStrokeColor(vg, C(255, 255, 255, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.2, cy); nvgLineTo(vg, cx - s * 0.04, cy + s * 0.16); nvgLineTo(vg, cx + s * 0.22, cy - s * 0.14)
    nvgLineCap(vg, ROUND); nvgLineJoin(vg, ROUND)
    nvgStrokeColor(vg, C(255, 255, 255)); nvgStrokeWidth(vg, s * 0.1); nvgStroke(vg)
end

local function lock(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - s * 0.06, s * 0.17, PI, 0, CW)
    nvgStrokeColor(vg, C(220, 228, 240)); nvgStrokeWidth(vg, s * 0.09); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.27, cy - s * 0.08, s * 0.54, s * 0.44, s * 0.08)
    fillStroke(vg, C(236, 242, 250), s * 0.05, C(30, 50, 80, 220))
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy + s * 0.12, s * 0.06)
    nvgFillColor(vg, C(50, 70, 100)); nvgFill(vg)
end

local function close(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.22, cy - s * 0.22); nvgLineTo(vg, cx + s * 0.22, cy + s * 0.22)
    nvgMoveTo(vg, cx + s * 0.22, cy - s * 0.22); nvgLineTo(vg, cx - s * 0.22, cy + s * 0.22)
    nvgLineCap(vg, ROUND)
    nvgStrokeColor(vg, C(255, 255, 255)); nvgStrokeWidth(vg, s * 0.12); nvgStroke(vg)
end

-- ---------------------------------------------------------------------------
-- 建造配方图标（彩色，和物品图标同一画风）
-- ---------------------------------------------------------------------------
local function foundation(vg, cx, cy, s)
    for i = 0, 3 do
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx - s * 0.4, cy - s * 0.36 + i * s * 0.19, s * 0.8, s * 0.16, s * 0.07)
        nvgFillPaint(vg, vgrad(vg, 0, cy - s * 0.36 + i * s * 0.19, s * 0.16, C(240, 204, 140), C(190, 140, 70)))
        nvgFill(vg)
        nvgStrokeColor(vg, C(90, 56, 20, 230)); nvgStrokeWidth(vg, s * 0.04); nvgStroke(vg)
    end
    nvgBeginPath(vg)
    nvgRect(vg, cx - s * 0.24, cy - s * 0.4, s * 0.08, s * 0.8)
    nvgRect(vg, cx + s * 0.16, cy - s * 0.4, s * 0.08, s * 0.8)
    nvgFillColor(vg, C(120, 80, 40, 220)); nvgFill(vg)
end

local function chest(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.4, cy - s * 0.12, s * 0.8, s * 0.44, s * 0.05)
    nvgFillPaint(vg, vgrad(vg, 0, cy - s * 0.12, s * 0.44, C(206, 140, 74), C(140, 86, 40)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(70, 38, 14, 230)); nvgStrokeWidth(vg, s * 0.05); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.4, cy - s * 0.12)
    nvgBezierTo(vg, cx - s * 0.4, cy - s * 0.42, cx + s * 0.4, cy - s * 0.42, cx + s * 0.4, cy - s * 0.12)
    nvgClosePath(vg)
    fillStroke(vg, C(226, 160, 90), s * 0.05, C(70, 38, 14, 230))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.07, cy - s * 0.18, s * 0.14, s * 0.18, s * 0.03)
    fillStroke(vg, C(255, 210, 90), s * 0.03, C(110, 70, 10))
end

local function purifier(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.36, cy - s * 0.06)
    nvgLineTo(vg, cx + s * 0.36, cy - s * 0.06)
    nvgLineTo(vg, cx + s * 0.28, cy + s * 0.36)
    nvgLineTo(vg, cx - s * 0.28, cy + s * 0.36)
    nvgClosePath(vg)
    nvgFillPaint(vg, vgrad(vg, 0, cy - s * 0.06, s * 0.42, C(190, 204, 220), C(110, 124, 142)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(36, 48, 64, 230)); nvgStrokeWidth(vg, s * 0.05); nvgStroke(vg)
    drop(vg, cx, cy - s * 0.24, s * 0.42)
end

local function grill(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.26, cy + s * 0.1); nvgLineTo(vg, cx - s * 0.34, cy + s * 0.4)
    nvgMoveTo(vg, cx + s * 0.26, cy + s * 0.1); nvgLineTo(vg, cx + s * 0.34, cy + s * 0.4)
    nvgStrokeColor(vg, C(80, 90, 104)); nvgStrokeWidth(vg, s * 0.07); nvgStroke(vg)
    -- 火焰
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - s * 0.42)
    nvgBezierTo(vg, cx + s * 0.22, cy - s * 0.2, cx + s * 0.18, cy - s * 0.02, cx, cy - s * 0.0)
    nvgBezierTo(vg, cx - s * 0.18, cy - s * 0.02, cx - s * 0.22, cy - s * 0.2, cx, cy - s * 0.42)
    nvgFillPaint(vg, vgrad(vg, 0, cy - s * 0.42, s * 0.42, C(255, 220, 90), C(255, 110, 30)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.38, cy + s * 0.0, s * 0.76, s * 0.12, s * 0.05)
    fillStroke(vg, C(120, 132, 148), s * 0.04, C(36, 48, 64, 230))
end

local function planter(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.38, cy + s * 0.02, s * 0.76, s * 0.34, s * 0.06)
    nvgFillPaint(vg, vgrad(vg, 0, cy + s * 0.02, s * 0.34, C(206, 140, 74), C(140, 86, 40)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(70, 38, 14, 230)); nvgStrokeWidth(vg, s * 0.05); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgRect(vg, cx - s * 0.32, cy + s * 0.02, s * 0.64, s * 0.07)
    nvgFillColor(vg, C(96, 64, 40)); nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy + s * 0.04); nvgLineTo(vg, cx, cy - s * 0.2)
    nvgStrokeColor(vg, C(40, 130, 50)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx - s * 0.13, cy - s * 0.24, s * 0.14, s * 0.08)
    nvgEllipse(vg, cx + s * 0.13, cy - s * 0.3, s * 0.14, s * 0.08)
    fillStroke(vg, C(110, 210, 90), s * 0.035, C(20, 80, 30, 220))
end

local function sail(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.12, cy - s * 0.44); nvgLineTo(vg, cx - s * 0.12, cy + s * 0.34)
    nvgStrokeColor(vg, C(150, 100, 50)); nvgStrokeWidth(vg, s * 0.07); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.06, cy - s * 0.38)
    nvgBezierTo(vg, cx + s * 0.34, cy - s * 0.2, cx + s * 0.38, cy + s * 0.1, cx + s * 0.3, cy + s * 0.22)
    nvgLineTo(vg, cx - s * 0.06, cy + s * 0.22)
    nvgClosePath(vg)
    fillStroke(vg, C(250, 246, 236), s * 0.045, C(60, 70, 90, 220))
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.38, cy + s * 0.34)
    nvgQuadTo(vg, cx, cy + s * 0.46, cx + s * 0.38, cy + s * 0.34)
    nvgStrokeColor(vg, C(80, 170, 240)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
end

-- ---------------------------------------------------------------------------
-- 设置
-- ---------------------------------------------------------------------------
local NOTE_HEADS = { { -0.27, 0.24 }, { 0.19, 0.16 } }

local function note(vg, cx, cy, s)
    -- 双八分音符
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.16, cy + s * 0.22)
    nvgLineTo(vg, cx - s * 0.16, cy - s * 0.3)
    nvgLineTo(vg, cx + s * 0.3, cy - s * 0.4)
    nvgLineTo(vg, cx + s * 0.3, cy + s * 0.14)
    nvgStrokeColor(vg, C(OUTLINE[1], OUTLINE[2], OUTLINE[3], 230))
    nvgStrokeWidth(vg, s * 0.16)
    nvgLineJoin(vg, ROUND)
    nvgStroke(vg)
    nvgStrokeColor(vg, C(255, 214, 96))
    nvgStrokeWidth(vg, s * 0.08)
    nvgStroke(vg)
    for _, k in ipairs(NOTE_HEADS) do
        nvgBeginPath(vg)
        nvgEllipse(vg, cx + s * k[1], cy + s * k[2], s * 0.14, s * 0.11)
        fillStroke(vg, C(255, 214, 96), s * 0.05)
    end
end

local function speaker(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.38, cy - s * 0.12)
    nvgLineTo(vg, cx - s * 0.18, cy - s * 0.12)
    nvgLineTo(vg, cx + s * 0.06, cy - s * 0.34)
    nvgLineTo(vg, cx + s * 0.06, cy + s * 0.34)
    nvgLineTo(vg, cx - s * 0.18, cy + s * 0.12)
    nvgLineTo(vg, cx - s * 0.38, cy + s * 0.12)
    nvgClosePath(vg)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.34, s * 0.68, C(150, 220, 255), C(60, 140, 220)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(OUTLINE[1], OUTLINE[2], OUTLINE[3], 230))
    nvgStrokeWidth(vg, s * 0.05)
    nvgStroke(vg)
    nvgLineCap(vg, ROUND)
    for i = 1, 2 do
        nvgBeginPath(vg)
        nvgArc(vg, cx + s * 0.06, cy, s * (0.14 + i * 0.12), -PI * 0.3, PI * 0.3, CW)
        nvgStrokeColor(vg, C(255, 255, 255, 230))
        nvgStrokeWidth(vg, s * 0.07)
        nvgStroke(vg)
    end
end

-- 主角头像（与 WorldRender 里的草帽少女同一套造型/配色）
local function heroine(vg, cx, cy, s)
    local P = require("Game/Config").Palette
    local function F(c, a) nvgFillColor(vg, C(c[1], c[2], c[3], a or 255)) nvgFill(vg) end
    -- 背景：海天渐变圆
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.5)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, cy - s * 0.5, cx, cy + s * 0.5,
        C(150, 220, 246, 255), C(P.seaBase[1], P.seaBase[2], P.seaBase[3], 255)))
    nvgFill(vg)
    local u = s * 0.05
    local hx, hy = cx, cy + s * 0.02
    -- 肩 + 水手领
    nvgBeginPath(vg)
    nvgEllipse(vg, hx, hy + 7.4 * u, 5.4 * u, 2.6 * u)
    F(P.shirt)
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 3.0 * u, hy + 5.2 * u)
    nvgLineTo(vg, hx + 3.0 * u, hy + 5.2 * u)
    nvgLineTo(vg, hx, hy + 8.4 * u)
    nvgClosePath(vg)
    F(P.navy)
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 1.0 * u, hy + 6.4 * u)
    nvgLineTo(vg, hx + 1.0 * u, hy + 6.4 * u)
    nvgLineTo(vg, hx, hy + 8.2 * u)
    nvgClosePath(vg)
    F(P.scarf)
    -- 头发（后）
    nvgBeginPath(vg)
    nvgEllipse(vg, hx, hy - 0.4 * u, 5.6 * u, 6.0 * u)
    nvgRoundedRect(vg, hx - 5.4 * u, hy - 0.4 * u, 10.8 * u, 5.4 * u, 2.2 * u)
    F(P.hair)
    -- 脸
    nvgBeginPath(vg)
    nvgEllipse(vg, hx, hy + 0.6 * u, 4.4 * u, 4.3 * u)
    F(P.skin)
    -- 刘海
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 4.8 * u, hy + 0.8 * u)
    nvgQuadTo(vg, hx - 4.6 * u, hy - 4.4 * u, hx, hy - 4.4 * u)
    nvgQuadTo(vg, hx + 4.6 * u, hy - 4.4 * u, hx + 4.8 * u, hy + 0.8 * u)
    nvgLineTo(vg, hx + 3.4 * u, hy - 1.2 * u)
    nvgLineTo(vg, hx + 2.0 * u, hy - 0.4 * u)
    nvgLineTo(vg, hx + 0.8 * u, hy - 1.6 * u)
    nvgLineTo(vg, hx - 0.6 * u, hy - 0.6 * u)
    nvgLineTo(vg, hx - 2.0 * u, hy - 1.5 * u)
    nvgLineTo(vg, hx - 3.4 * u, hy - 0.5 * u)
    nvgClosePath(vg)
    F(P.hair)
    -- 眼睛 + 高光 + 腮红 + 嘴
    nvgBeginPath(vg)
    nvgEllipse(vg, hx - 1.7 * u, hy + 1.2 * u, 0.75 * u, 1.05 * u)
    nvgEllipse(vg, hx + 1.7 * u, hy + 1.2 * u, 0.75 * u, 1.05 * u)
    F(P.eye)
    nvgBeginPath(vg)
    nvgCircle(vg, hx - 1.95 * u, hy + 0.8 * u, 0.3 * u)
    nvgCircle(vg, hx + 1.45 * u, hy + 0.8 * u, 0.3 * u)
    F(P.foam)
    nvgBeginPath(vg)
    nvgEllipse(vg, hx - 3.0 * u, hy + 2.8 * u, 0.9 * u, 0.45 * u)
    nvgEllipse(vg, hx + 3.0 * u, hy + 2.8 * u, 0.9 * u, 0.45 * u)
    F(P.blush, 150)
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 0.6 * u, hy + 3.3 * u)
    nvgQuadTo(vg, hx, hy + 3.9 * u, hx + 0.6 * u, hy + 3.3 * u)
    nvgStrokeColor(vg, C(P.eye[1], P.eye[2], P.eye[3], 220))
    nvgStrokeWidth(vg, math.max(1, 0.35 * u))
    nvgStroke(vg)
    -- 草帽
    local by = hy - 3.6 * u
    nvgBeginPath(vg)
    nvgEllipse(vg, hx, by + 0.4 * u, 8.6 * u, 2.6 * u)
    F(P.hatShade)
    nvgBeginPath(vg)
    nvgEllipse(vg, hx, by, 8.6 * u, 2.4 * u)
    F(P.hat)
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 4.4 * u, by)
    nvgQuadTo(vg, hx - 4.4 * u, by - 4.6 * u, hx, by - 4.6 * u)
    nvgQuadTo(vg, hx + 4.4 * u, by - 4.6 * u, hx + 4.4 * u, by)
    nvgQuadTo(vg, hx, by + 1.2 * u, hx - 4.4 * u, by)
    F(P.hat)
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 4.4 * u, by - 0.3 * u)
    nvgQuadTo(vg, hx, by + 1.0 * u, hx + 4.4 * u, by - 0.3 * u)
    nvgLineTo(vg, hx + 4.3 * u, by - 1.5 * u)
    nvgQuadTo(vg, hx, by - 0.2 * u, hx - 4.3 * u, by - 1.5 * u)
    nvgClosePath(vg)
    F(P.hatBand)
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 3.0 * u, by - 2.8 * u)
    nvgQuadTo(vg, hx - 2.2 * u, by - 4.0 * u, hx - 0.4 * u, by - 4.1 * u)
    nvgStrokeColor(vg, C(255, 255, 255, 150))
    nvgStrokeWidth(vg, math.max(1, 0.6 * u))
    nvgStroke(vg)
end

local DRAW = {
    heart = heart, drop = drop, food = food,
    wood = wood, scrap = scrap, coin = coin, leaf = leaf, coconut = coconut,
    gear = gear, bag = bag, hammer = hammer, hand = hand,
    alert = alert, diamond = diamond, check = check, lock = lock, close = close,
    foundation = foundation, chest = chest, purifier = purifier, grill = grill, planter = planter, sail = sail,
    note = note, speaker = speaker, heroine = heroine,
}
Icons.KINDS = DRAW

--- 绘制图标；kind 不存在时画一个占位圆点，不抛错（运行期兜底）
function Icons.Draw(vg, kind, x, y, w, h, alpha)
    local fn = DRAW[kind]
    local s = math.min(w, h)
    if s <= 0 then return end
    local cx, cy = x + w * 0.5, y + h * 0.5
    nvgSave(vg)
    if alpha and alpha < 1 then nvgGlobalAlpha(vg, math.max(0, alpha)) end
    if fn then
        fn(vg, cx, cy, s)
    else
        nvgBeginPath(vg)
        nvgCircle(vg, cx, cy, s * 0.3)
        nvgFillColor(vg, nvgRGBA(255, 0, 255, 200))
        nvgFill(vg)
    end
    nvgRestore(vg)
end

return Icons
