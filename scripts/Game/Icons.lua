-- ============================================================================
-- Game/Icons.lua · 像素贴图优先 + NanoVG 兜底图标库
-- 用法：Icons.Draw(vg, kind, x, y, w, h, alpha)
--   1. 若 UIKitManifest 中存在 "icon_" .. kind 像素贴图并加载成功，直接绘制高清像素图；
--   2. 否则回退至 NanoVG 程序化图标，保证单测与任意扩展条目 100% 可绘制。
-- ============================================================================

local UIKit = require("Game/UIKit")
local Sprites = require("Game/Sprites")

local Icons = {}

local CW = NVG_CW or 2
local PI = math.pi

local function C(r, g, b, a) return nvgRGBA(r, g, b, a or 255) end

local OUTLINE = { 58, 38, 46 }

local function fillStroke(vg, fill, sw, stroke)
    nvgFillColor(vg, fill)
    nvgFill(vg)
    if sw and sw > 0 then
        nvgStrokeColor(vg, stroke or C(OUTLINE[1], OUTLINE[2], OUTLINE[3], 235))
        nvgStrokeWidth(vg, sw)
        nvgStroke(vg)
    end
end

local function vgrad(vg, x, y, h, c1, c2)
    return nvgLinearGradient(vg, x, y, x, y + h, c1, c2)
end

-- ---------------------------------------------------------------------------
-- 生存与系统图标（保持清晰辨识）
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
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgRotate(vg, -PI / 4)
    local k = s * 1.18
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -k * 0.08, k * 0.04, k * 0.16, k * 0.34, k * 0.06)
    fillStroke(vg, C(255, 248, 232), k * 0.07)
    nvgBeginPath(vg)
    nvgCircle(vg, -k * 0.08, k * 0.38, k * 0.08)
    nvgCircle(vg, k * 0.08, k * 0.38, k * 0.08)
    fillStroke(vg, C(255, 248, 232), k * 0.06)
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, -k * 0.12, k * 0.27, k * 0.30)
    nvgFillPaint(vg, vgrad(vg, 0, -k * 0.42, k * 0.60, C(255, 206, 86), C(236, 128, 34)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(110, 50, 10, 235)); nvgStrokeWidth(vg, k * 0.07); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, -k * 0.09, -k * 0.22, k * 0.08, k * 0.06)
    nvgFillColor(vg, C(255, 246, 210, 210)); nvgFill(vg)
    nvgRestore(vg)
end

-- ---------------------------------------------------------------------------
-- 通用物品/设施程序化兜底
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
    fillStroke(vg, C(168, 182, 196), s * 0.06, C(40, 52, 66, 230))
end

local function coin(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.42)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.42, s * 0.84, C(255, 232, 120), C(230, 150, 20)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(120, 70, 0, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy, s * 0.25)
    nvgStrokeColor(vg, C(196, 118, 10, 230)); nvgStrokeWidth(vg, s * 0.05); nvgStroke(vg)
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
    fillStroke(vg, C(96, 194, 86), s * 0.06, C(16, 70, 30, 230))
    nvgRestore(vg)
end

local function coconut(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx, cy + s * 0.04, s * 0.36)
    fillStroke(vg, C(142, 92, 52), s * 0.06, C(50, 26, 8, 230))
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.08, cy - s * 0.05, s * 0.045)
    nvgCircle(vg, cx + s * 0.08, cy - s * 0.05, s * 0.045)
    nvgFillColor(vg, C(56, 30, 12)); nvgFill(vg)
end

local function roundBadge(vg, cx, cy, s, c1, c2, sym)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.38, cy - s * 0.38, s * 0.76, s * 0.76, s * 0.16)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.38, s * 0.76, c1, c2))
    nvgFill(vg)
    nvgStrokeColor(vg, C(58, 38, 46, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    if sym == "circle" then
        nvgBeginPath(vg); nvgCircle(vg, cx, cy, s * 0.18)
        nvgFillColor(vg, C(255, 250, 235, 210)); nvgFill(vg)
    elseif sym == "diamond" then
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx, cy - s * 0.22); nvgLineTo(vg, cx + s * 0.22, cy)
        nvgLineTo(vg, cx, cy + s * 0.22); nvgLineTo(vg, cx - s * 0.22, cy)
        nvgClosePath(vg)
        nvgFillColor(vg, C(255, 248, 210, 230)); nvgFill(vg)
    end
end

local function fishShape(vg, cx, cy, s, c1, c2)
    nvgBeginPath(vg)
    nvgEllipse(vg, cx - s * 0.05, cy, s * 0.34, s * 0.2)
    nvgMoveTo(vg, cx + s * 0.24, cy)
    nvgLineTo(vg, cx + s * 0.44, cy - s * 0.18)
    nvgLineTo(vg, cx + s * 0.44, cy + s * 0.18)
    nvgClosePath(vg)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.2, s * 0.4, c1, c2))
    nvgFill(vg)
    nvgStrokeColor(vg, C(58, 38, 46, 230)); nvgStrokeWidth(vg, s * 0.05); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.22, cy - s * 0.04, s * 0.045)
    nvgFillColor(vg, C(58, 38, 46)); nvgFill(vg)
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
    fillStroke(vg, C(250, 242, 224), s * 0.06, C(58, 38, 46, 230))
    nvgBeginPath(vg); nvgCircle(vg, cx, cy, s * 0.14)
    nvgFillColor(vg, C(116, 74, 42)); nvgFill(vg)
end

local function bag(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.32, cy - s * 0.28, s * 0.64, s * 0.66, s * 0.16)
    fillStroke(vg, C(246, 232, 200), s * 0.06, C(58, 38, 46, 230))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.32, cy - s * 0.28, s * 0.64, s * 0.24, s * 0.12)
    fillStroke(vg, C(212, 162, 102), s * 0.05, C(58, 38, 46, 210))
end

local function hammer(vg, cx, cy, s)
    nvgSave(vg); nvgTranslate(vg, cx, cy); nvgRotate(vg, PI / 4)
    nvgBeginPath(vg); nvgRoundedRect(vg, -s * 0.06, -s * 0.12, s * 0.12, s * 0.56, s * 0.04)
    fillStroke(vg, C(244, 218, 174), s * 0.05)
    nvgBeginPath(vg); nvgRoundedRect(vg, -s * 0.26, -s * 0.36, s * 0.52, s * 0.22, s * 0.05)
    fillStroke(vg, C(220, 228, 236), s * 0.05)
    nvgRestore(vg)
end

local function hand(vg, cx, cy, s)
    local fw = s * 0.12
    local tops = { { -0.21, -0.18 }, { -0.07, -0.30 }, { 0.07, -0.30 }, { 0.21, -0.20 } }
    for _, f in ipairs(tops) do
        nvgBeginPath(vg)
        nvgRoundedRect(vg, cx + s * f[1] - fw / 2, cy + s * f[2] - s * 0.14, fw, s * 0.46, fw / 2)
        fillStroke(vg, C(255, 250, 236), s * 0.05)
    end
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.28, cy - s * 0.02, s * 0.56, s * 0.42, s * 0.16)
    fillStroke(vg, C(255, 250, 236), s * 0.05)
end

local function alert(vg, cx, cy, s)
    nvgBeginPath(vg); nvgCircle(vg, cx, cy, s * 0.44)
    nvgFillPaint(vg, vgrad(vg, cx, cy - s * 0.44, s * 0.88, C(255, 226, 120), C(226, 148, 32)))
    nvgFill(vg); nvgStrokeColor(vg, C(78, 44, 16, 230)); nvgStrokeWidth(vg, s * 0.06); nvgStroke(vg)
    nvgBeginPath(vg); nvgRoundedRect(vg, cx - s * 0.06, cy - s * 0.25, s * 0.12, s * 0.3, s * 0.05)
    nvgCircle(vg, cx, cy + s * 0.2, s * 0.065)
    nvgFillColor(vg, C(78, 44, 16)); nvgFill(vg)
end

local function diamond(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx, cy - s * 0.36); nvgLineTo(vg, cx + s * 0.32, cy)
    nvgLineTo(vg, cx, cy + s * 0.36); nvgLineTo(vg, cx - s * 0.32, cy); nvgClosePath(vg)
    fillStroke(vg, C(255, 210, 86), s * 0.06, C(96, 54, 18, 220))
end

local function check(vg, cx, cy, s)
    nvgBeginPath(vg); nvgCircle(vg, cx, cy, s * 0.44)
    fillStroke(vg, C(82, 194, 96), s * 0.05, C(26, 94, 34, 220))
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.2, cy); nvgLineTo(vg, cx - s * 0.04, cy + s * 0.18); nvgLineTo(vg, cx + s * 0.22, cy - s * 0.16)
    nvgStrokeColor(vg, C(255, 255, 255)); nvgStrokeWidth(vg, s * 0.11); nvgStroke(vg)
end

local function closeIcon(vg, cx, cy, s)
    nvgBeginPath(vg)
    local r = s * 0.28
    nvgMoveTo(vg, cx - r, cy - r); nvgLineTo(vg, cx + r, cy + r)
    nvgMoveTo(vg, cx + r, cy - r); nvgLineTo(vg, cx - r, cy + r)
    nvgStrokeColor(vg, C(255, 246, 232)); nvgStrokeWidth(vg, s * 0.14); nvgStroke(vg)
end

local function lockIcon(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgArc(vg, cx, cy - s * 0.06, s * 0.22, PI, 0, CW)
    nvgStrokeColor(vg, C(232, 198, 114)); nvgStrokeWidth(vg, s * 0.09); nvgStroke(vg)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - s * 0.3, cy - s * 0.06, s * 0.6, s * 0.44, s * 0.08)
    fillStroke(vg, C(216, 166, 74), s * 0.06, C(58, 38, 46, 235))
end

local function noteIcon(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgCircle(vg, cx - s * 0.14, cy + s * 0.22, s * 0.13)
    nvgCircle(vg, cx + s * 0.18, cy + s * 0.16, s * 0.13)
    nvgFillColor(vg, C(212, 140, 42)); nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.04, cy + s * 0.22); nvgLineTo(vg, cx - s * 0.04, cy - s * 0.28)
    nvgLineTo(vg, cx + s * 0.28, cy - s * 0.34); nvgLineTo(vg, cx + s * 0.28, cy + s * 0.16)
    nvgStrokeColor(vg, C(212, 140, 42)); nvgStrokeWidth(vg, s * 0.09); nvgStroke(vg)
end

local function speakerIcon(vg, cx, cy, s)
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - s * 0.32, cy - s * 0.14); nvgLineTo(vg, cx - s * 0.12, cy - s * 0.14)
    nvgLineTo(vg, cx + s * 0.12, cy - s * 0.34); nvgLineTo(vg, cx + s * 0.12, cy + s * 0.34)
    nvgLineTo(vg, cx - s * 0.12, cy + s * 0.14); nvgLineTo(vg, cx - s * 0.32, cy + s * 0.14); nvgClosePath(vg)
    fillStroke(vg, C(96, 174, 224), s * 0.05, C(58, 38, 46, 220))
    nvgBeginPath(vg); nvgArc(vg, cx + s * 0.16, cy, s * 0.2, -0.7, 0.7, CW)
    nvgStrokeColor(vg, C(96, 174, 224)); nvgStrokeWidth(vg, s * 0.08); nvgStroke(vg)
end

local function heroine(vg, cx, cy, s)
    local sw, sh = Sprites.Size("girl_bust")
    local scale = s / math.max(sw, sh)
    local dx, dy = cx - sw * scale * 0.5, cy - sh * scale * 0.45
    Sprites.Draw(vg, "girl_bust", dx, dy, false, scale)
end

-- 注册全部 DRAW 兜底表，保证 Config.Items & Config.Builds 100% 命中
local DRAW = {
    heart = heart, drop = drop, food = food,
    wood = wood, scrap = scrap, coin = coin, leaf = leaf, coconut = coconut,
    gear = gear, bag = bag, hammer = hammer, hand = hand,
    alert = alert, diamond = diamond, check = check, close = closeIcon, lock = lockIcon,
    note = noteIcon, speaker = speakerIcon, heroine = heroine,
    cat = function(vg, cx, cy, s)
        local sw, sh = Sprites.Size("cat")
        local sc = s / math.max(sw, sh)
        Sprites.Draw(vg, "cat", cx - sw * sc * 0.5, cy - sh * sc * 0.5, false, sc)
    end,
    compass = function(vg, cx, cy, s) roundBadge(vg, cx, cy, s, C(238, 198, 118), C(172, 116, 48), "diamond") end,
    shark = function(vg, cx, cy, s) fishShape(vg, cx, cy, s, C(98, 128, 160), C(48, 72, 102)) end,
    order = function(vg, cx, cy, s) roundBadge(vg, cx, cy, s, C(244, 226, 180), C(206, 172, 114), "diamond") end,
    merchant = function(vg, cx, cy, s)
        local sw, sh = Sprites.Size("merchant_bust")
        local sc = s / math.max(sw, sh)
        Sprites.Draw(vg, "merchant_bust", cx - sw * sc * 0.5, cy - sh * sc * 0.45, false, sc)
    end,
    island = function(vg, cx, cy, s) roundBadge(vg, cx, cy, s, C(110, 206, 102), C(56, 146, 68), "circle") end,
    dive = function(vg, cx, cy, s) roundBadge(vg, cx, cy, s, C(82, 194, 236), C(26, 112, 178), "circle") end,
    gather = leaf,
}

-- 扩展材料/食物/鱼类/建筑/工具/种子兜底绘制
local ITEM_COLORS = {
    plastic         = { C(132, 208, 244), C(66, 150, 204), "circle" },
    plank           = { C(222, 160, 98),  C(164, 104, 54), "diamond" },
    nail            = { C(196, 208, 220), C(110, 122, 136), "diamond" },
    rope            = { C(236, 206, 146), C(170, 128, 78), "circle" },
    cloth           = { C(246, 236, 212), C(206, 188, 156), "diamond" },
    metal           = { C(212, 226, 238), C(124, 142, 162), "diamond" },
    glass           = { C(184, 238, 255), C(102, 186, 226), "diamond" },
    sand            = { C(250, 226, 166), C(212, 176, 108), "circle" },
    stone           = { C(166, 176, 188), C(102, 112, 126), "circle" },
    clay            = { C(204, 118, 82),  C(146, 72, 46),  "circle" },
    straw           = { C(246, 214, 104), C(198, 152, 46), "diamond" },
    chart_piece     = { C(244, 228, 184), C(198, 166, 108), "diamond" },
    message_note    = { C(162, 222, 236), C(94, 162, 186), "circle" },
    cup_empty       = { C(196, 144, 96),  C(138, 92, 52),  "circle" },
    cup_seawater    = { C(78, 158, 220),  C(34, 104, 168), "circle" },
    cup_freshwater  = { C(116, 214, 255), C(46, 148, 224), "circle" },
    fish_cooked     = { C(244, 176, 78),  C(188, 104, 34), "diamond" },
    shark_meat      = { C(236, 116, 112), C(174, 62, 60),  "diamond" },
    potato          = { C(216, 172, 104), C(158, 112, 54), "circle" },
    potato_baked    = { C(236, 174, 82),  C(176, 108, 36), "circle" },
    carrot          = { C(255, 146, 52),  C(212, 92, 22),  "diamond" },
    tomato          = { C(246, 76, 66),   C(186, 36, 32),  "circle" },
    watermelon      = { C(96, 198, 90),   C(232, 68, 74),  "circle" },
    pumpkin         = { C(246, 148, 46),  C(196, 94, 18),  "circle" },
    strawberry      = { C(246, 76, 92),   C(196, 32, 52),  "circle" },
    berry           = { C(176, 76, 196),  C(112, 36, 138), "circle" },
    egg             = { C(255, 248, 228), C(226, 212, 184), "circle" },
    honey           = { C(255, 204, 64),  C(222, 138, 22), "circle" },
    dish_fish_soup  = { C(255, 196, 112), C(214, 128, 52), "circle" },
    dish_veggie_stew= { C(232, 152, 74),  C(174, 96, 36),  "circle" },
    dish_fruit_juice= { C(255, 144, 126), C(222, 78, 86),  "circle" },
    dish_honey_cake = { C(255, 216, 116), C(214, 144, 48), "circle" },
    hook            = { C(196, 210, 224), C(116, 132, 148), "diamond" },
    hook_2          = { C(156, 206, 246), C(76, 136, 196), "diamond" },
    hook_3          = { C(255, 218, 96),  C(212, 142, 32), "diamond" },
    rod             = { C(216, 166, 96),  C(146, 96, 46),  "diamond" },
    rod_2           = { C(148, 204, 112), C(86, 142, 56),  "diamond" },
    rod_3           = { C(148, 196, 236), C(72, 126, 178), "diamond" },
    rod_4           = { C(255, 210, 86),  C(196, 124, 34), "diamond" },
    spear           = { C(206, 216, 228), C(124, 82, 48),  "diamond" },
    watering_can    = { C(224, 148, 86),  C(166, 92, 42),  "circle" },
    shovel          = { C(196, 206, 218), C(132, 86, 48),  "diamond" },
    telescope       = { C(244, 196, 84),  C(176, 122, 36), "diamond" },
    seed_potato     = { C(206, 174, 118), C(146, 112, 64), "circle" },
    seed_carrot     = { C(244, 164, 78),  C(186, 108, 38), "circle" },
    seed_tomato     = { C(236, 106, 86),  C(176, 56, 46),  "circle" },
    seed_watermelon = { C(112, 196, 102), C(56, 136, 56),  "circle" },
    seed_pumpkin    = { C(244, 164, 62),  C(182, 104, 28), "circle" },
    seed_strawberry = { C(244, 96, 116),  C(182, 48, 68),  "circle" },
    sapling_coconut = { C(118, 202, 92),  C(64, 142, 54),  "circle" },
    foundation      = { C(232, 192, 104), C(164, 116, 52), "diamond" },
    chest           = { C(196, 136, 76),  C(132, 82, 38),  "diamond" },
    purifier        = { C(126, 212, 244), C(52, 144, 196), "circle" },
    grill           = { C(246, 132, 62),  C(156, 68, 32),  "circle" },
    planter         = { C(118, 194, 86),  C(136, 88, 48),  "diamond" },
    sail            = { C(246, 236, 216), C(226, 94, 80),  "diamond" },
    workbench       = { C(196, 134, 76),  C(134, 82, 42),  "diamond" },
    net             = { C(226, 196, 136), C(156, 118, 68), "diamond" },
    anchor          = { C(146, 162, 180), C(86, 98, 114),  "diamond" },
    bed             = { C(244, 224, 186), C(174, 114, 66), "diamond" },
    rain_catcher    = { C(112, 202, 242), C(146, 98, 56),  "circle" },
    lantern         = { C(255, 214, 96),  C(196, 128, 36), "circle" },
    shark_fence     = { C(206, 162, 96),  C(126, 86, 46),  "diamond" },
    smelter         = { C(166, 174, 186), C(244, 124, 46), "circle" },
    loom            = { C(226, 184, 122), C(146, 98, 54),  "diamond" },
    stew_pot        = { C(112, 122, 136), C(244, 138, 62), "circle" },
    coop            = { C(216, 152, 86),  C(146, 88, 42),  "diamond" },
    beehive         = { C(255, 206, 78),  C(196, 132, 34), "circle" },
    greenhouse      = { C(164, 228, 246), C(96, 178, 104), "diamond" },
    sprinkler       = { C(118, 206, 244), C(168, 182, 196), "circle" },
    hammock         = { C(244, 226, 192), C(226, 112, 88), "diamond" },
    parasol         = { C(246, 116, 96),  C(246, 232, 198), "circle" },
}

for k, spec in pairs(ITEM_COLORS) do
    DRAW[k] = function(vg, cx, cy, s) roundBadge(vg, cx, cy, s, spec[1], spec[2], spec[3]) end
end

local FISH_COLORS = {
    fish_sardine  = { C(164, 206, 236), C(86, 136, 182) },
    fish_mackerel = { C(124, 196, 214), C(52, 126, 156) },
    fish_seabream = { C(246, 176, 146), C(206, 108, 86) },
    fish_grouper  = { C(186, 142, 102), C(122, 84, 52) },
    fish_lantern  = { C(96, 146, 226),  C(255, 228, 102) },
    fish_tuna     = { C(86, 126, 196),  C(42, 72, 136) },
    fish_rainbow  = { C(255, 166, 214), C(116, 226, 246) },
}
for k, fc in pairs(FISH_COLORS) do
    DRAW[k] = function(vg, cx, cy, s) fishShape(vg, cx, cy, s, fc[1], fc[2]) end
end

-- 像素贴图别名（复用切图覆盖同类工具/鱼类，保持高清手绘质感）
local TEX_ALIAS = {
    hook_2 = "hook", hook_3 = "hook",
    rod_2 = "rod", rod_3 = "rod", rod_4 = "rod",
    cup_empty = "cup_freshwater", cup_seawater = "cup_freshwater",
    potato_baked = "potato",
    fish_mackerel = "fish_sardine", fish_seabream = "fish_sardine",
    fish_grouper = "fish_sardine", fish_lantern = "fish_sardine",
    fish_tuna = "fish_sardine", fish_rainbow = "fish_sardine",
    seed_potato = "potato", seed_carrot = "carrot", seed_tomato = "tomato",
    seed_watermelon = "watermelon", seed_pumpkin = "potato", seed_strawberry = "strawberry",
    sapling_coconut = "coconut",
    berry = "strawberry",
    fish = "fish_sardine",
    gather = "leaf",
    dish_fish_soup = "fish_cooked",
    dish_fruit_juice = "cup_freshwater",
    dish_honey_cake = "strawberry",
    dish_veggie_stew = "carrot",
    dish_ice_pot = "dish_crab_feast",
    dish_whale_feast = "dish_fish_soup",
    dish_frost_drink = "herbal_tea",
    shark_meat = "fish_cooked",
    pumpkin = "watermelon",
    telescope = "glass",
    dive = "dive_chest",
    dive_o2 = "dive_o2",
    dive_clam = "dive_clam",
    dive_clam_closed = "dive_clam_closed",
    dive_crate = "dive_crate",
    dive_chest = "dive_chest",
    dive_bottle = "dive_bottle",
    dive_harpoon = "dive_harpoon",
    vehicle_2 = "vehicle_2",
    vehicle_3 = "vehicle_3",
    vehicle_4 = "vehicle_4",
    vehicle_5 = "vehicle_5",
    vehicle_6 = "vehicle_6",
    vehicle_7 = "vehicle_7",
    vehicle_8 = "vehicle_8",
    deep_pearl = "deep_pearl",
    steam_core = "steam_core",
    coral_alloy = "coral_alloy",
    royal_compass = "royal_compass",
}

Icons.KINDS = DRAW
for _,kind in ipairs({"armory","smithy","arms_hall","ammo_bench"}) do DRAW[kind]=DRAW.hammer end
for key in pairs(require("Game/UIKitManifest").images) do
    if key:match("^icon_arm_") then DRAW[key:sub(6)]=DRAW.metal end
end
Icons.KINDS.brewery=DRAW.stew_pot
Icons.KINDS.botany=DRAW.greenhouse
Icons.KINDS.cellar=DRAW.chest
Icons.KINDS.aquarium = DRAW.fish_sardine
Icons.KINDS.museum = DRAW.chest
Icons.KINDS.reef_gem = DRAW.diamond
Icons.KINDS.anchor_medal = DRAW.anchor
Icons.KINDS.dive_o2 = Icons.KINDS.dive_o2 or DRAW.chest
Icons.KINDS.dive_clam = Icons.KINDS.dive_clam or DRAW.chest
Icons.KINDS.dive_clam_closed = Icons.KINDS.dive_clam_closed or DRAW.chest
Icons.KINDS.dive_crate = Icons.KINDS.dive_crate or DRAW.chest
Icons.KINDS.dive_chest = Icons.KINDS.dive_chest or DRAW.chest
Icons.KINDS.dive_bottle = Icons.KINDS.dive_bottle or DRAW.chest
Icons.KINDS.dive_harpoon = Icons.KINDS.dive_harpoon or DRAW.spear
Icons.KINDS.vehicle_2 = Icons.KINDS.vehicle_2 or DRAW.sail
Icons.KINDS.vehicle_3 = Icons.KINDS.vehicle_3 or DRAW.sail
Icons.KINDS.vehicle_4 = Icons.KINDS.vehicle_4 or DRAW.sail
Icons.KINDS.vehicle_5 = Icons.KINDS.vehicle_5 or DRAW.sail
Icons.KINDS.vehicle_6 = Icons.KINDS.vehicle_6 or DRAW.sail
Icons.KINDS.vehicle_7 = Icons.KINDS.vehicle_7 or DRAW.sail
Icons.KINDS.vehicle_8 = Icons.KINDS.vehicle_8 or DRAW.sail
Icons.KINDS.deep_pearl = Icons.KINDS.deep_pearl or DRAW.glass
Icons.KINDS.steam_core = Icons.KINDS.steam_core or DRAW.metal
Icons.KINDS.coral_alloy = Icons.KINDS.coral_alloy or DRAW.metal
Icons.KINDS.royal_compass = Icons.KINDS.royal_compass or DRAW.compass
Icons.KINDS.herb = Icons.KINDS.herb or DRAW.leaf
Icons.KINDS.herbal_tea = Icons.KINDS.herbal_tea or DRAW.cup_freshwater
Icons.KINDS.equip_straw_hat = Icons.KINDS.equip_straw_hat or DRAW.cloth
Icons.KINDS.equip_raincoat = Icons.KINDS.equip_raincoat or DRAW.cloth
Icons.KINDS.equip_wool_coat = Icons.KINDS.equip_wool_coat or DRAW.cloth
Icons.KINDS.equip_coral_charm = Icons.KINDS.equip_coral_charm or DRAW.glass
Icons.KINDS.equip_diving_cap = Icons.KINDS.equip_diving_cap or DRAW.metal
Icons.KINDS.seed_pumpkin = Icons.KINDS.seed_pumpkin or DRAW.seed_potato
Icons.KINDS.status_hot = Icons.KINDS.status_hot or DRAW.coin
Icons.KINDS.status_cold = Icons.KINDS.status_cold or DRAW.drop
Icons.KINDS.status_wet = Icons.KINDS.status_wet or DRAW.drop
Icons.KINDS.status_sick = Icons.KINDS.status_sick or DRAW.alert
Icons.KINDS.dish_crab_feast = Icons.KINDS.dish_crab_feast or DRAW.fish_cooked
Icons.KINDS.fish_golden = Icons.KINDS.fish_golden or DRAW.fish_sardine
Icons.KINDS.fish_lobster = Icons.KINDS.fish_lobster or DRAW.fish_sardine
Icons.KINDS.fish_salmon = Icons.KINDS.fish_salmon or DRAW.fish_sardine
Icons.KINDS.map_pin = Icons.KINDS.map_pin or DRAW.compass
Icons.KINDS.map_wreck = Icons.KINDS.map_wreck or DRAW.compass
Icons.KINDS.map_x = Icons.KINDS.map_x or DRAW.compass
Icons.KINDS.prop_lighthouse = Icons.KINDS.prop_lighthouse or DRAW.anchor
Icons.KINDS.prop_coral_altar = Icons.KINDS.prop_coral_altar or DRAW.glass
Icons.KINDS.prop_totem = Icons.KINDS.prop_totem or DRAW.stone
Icons.KINDS.prop_windmill = Icons.KINDS.prop_windmill or DRAW.sail
Icons.KINDS.prop_bazaar_npc = Icons.KINDS.prop_bazaar_npc or DRAW.merchant
Icons.KINDS.prop_obsidian_forge = Icons.KINDS.prop_obsidian_forge or DRAW.smelter
Icons.KINDS.prop_hotspring = Icons.KINDS.prop_hotspring or DRAW.drop
Icons.KINDS.prop_cryo_tower = Icons.KINDS.prop_cryo_tower or DRAW.lantern
Icons.KINDS.prop_storm_pillar = Icons.KINDS.prop_storm_pillar or DRAW.stone
Icons.KINDS.obsidian = Icons.KINDS.obsidian or DRAW.stone
Icons.KINDS.ice_crystal = Icons.KINDS.ice_crystal or DRAW.glass
Icons.KINDS.ambergris = Icons.KINDS.ambergris or DRAW.coin
Icons.KINDS.abyssal_relic = Icons.KINDS.abyssal_relic or DRAW.compass
Icons.KINDS.glow_kelp = Icons.KINDS.glow_kelp or DRAW.leaf
Icons.KINDS.sulfur = Icons.KINDS.sulfur or DRAW.stone
Icons.KINDS.frost_berry = Icons.KINDS.frost_berry or DRAW.strawberry
Icons.KINDS.sunstone = Icons.KINDS.sunstone or DRAW.coin
Icons.KINDS.radio_beacon = Icons.KINDS.radio_beacon or DRAW.compass
Icons.KINDS.harpoon_steel = Icons.KINDS.harpoon_steel or DRAW.spear
Icons.KINDS.equip_thermal_suit = Icons.KINDS.equip_thermal_suit or DRAW.cloth
Icons.KINDS.icebreaker_kit = Icons.KINDS.icebreaker_kit or DRAW.metal
Icons.KINDS.lighthouse_lens = Icons.KINDS.lighthouse_lens or DRAW.glass
Icons.KINDS.crab_lava = Icons.KINDS.crab_lava or DRAW.fish_sardine
Icons.KINDS.fish_ice_cod = Icons.KINDS.fish_ice_cod or DRAW.fish_sardine
Icons.KINDS.fish_angler = Icons.KINDS.fish_angler or DRAW.fish_sardine
Icons.KINDS.whale_oil = Icons.KINDS.whale_oil or DRAW.drop
Icons.KINDS.ghost_lantern = Icons.KINDS.ghost_lantern or DRAW.lantern
Icons.KINDS.dish_ice_pot = Icons.KINDS.fish_cooked
Icons.KINDS.dish_whale_feast = Icons.KINDS.dish_crab_feast
Icons.KINDS.dish_frost_drink = Icons.KINDS.herbal_tea
Icons.KINDS.relic_sextant = Icons.KINDS.relic_sextant or DRAW.compass
Icons.KINDS.relic_spyglass = Icons.KINDS.relic_spyglass or DRAW.compass
Icons.KINDS.relic_glass_float = Icons.KINDS.relic_glass_float or DRAW.glass
Icons.KINDS.relic_anchor_seal = Icons.KINDS.relic_anchor_seal or DRAW.anchor
Icons.KINDS.relic_nautilus_cup = Icons.KINDS.relic_nautilus_cup or DRAW.coin
Icons.KINDS.relic_coral_crown = Icons.KINDS.relic_coral_crown or DRAW.coin
Icons.KINDS.relic_night_pearl = Icons.KINDS.relic_night_pearl or DRAW.glass
Icons.KINDS.relic_dragon_astrolabe = Icons.KINDS.relic_dragon_astrolabe or DRAW.compass
Icons.KINDS.relic_sapphire_chalice = Icons.KINDS.relic_sapphire_chalice or DRAW.coin
Icons.KINDS.relic_gold_galleon = Icons.KINDS.relic_gold_galleon or DRAW.sail

-- Hiking boot and speed lines, using the same palette as the raft HUD.
local bootPixels = {
    "     #######    ",
    "    #yyyyo#     ",
    "    #oooob#     ",
    " ww #robww#     ",
    "   #rrobob#     ",
    "www#robbww#     ",
    "  #broooob##    ",
    "  #brrobbbbo##  ",
    " #bbrrooooyyyo# ",
    " #wwbrrrooooob# ",
    " #bbwwwwwwwwww# ",
    " ###bb########  ",
    "    ##  ##  ##  ",
}
local bootInk = { ["#"]=C(71,34,25), b=C(117,57,39), r=C(199,75,39),
    o=C(232,137,49), y=C(255,211,88), w=C(255,246,204) }
function DRAW.hiking_boot(vg,cx,cy,s)
    local k=s/16
    nvgSave(vg)
    if nvgShapeAntiAlias then nvgShapeAntiAlias(vg,0) end
    for symbol,paint in pairs(bootInk) do
        nvgBeginPath(vg)
        for i,row in ipairs(bootPixels) do
            for j=1,#row do
                if row:sub(j,j)==symbol then nvgRect(vg,cx+(j-9)*k,cy+(i-7.5)*k,k,k) end
            end
        end
        nvgFillColor(vg,paint)
        nvgFill(vg)
    end
    nvgRestore(vg)
end

function Icons.Draw(vg, kind, x, y, w, h, alpha)
    if not kind then return end
    local s = math.min(w, h)
    if s <= 0 then return end
    local a = alpha or 1
    -- 优先查像素切图
    local texKey = "icon_" .. kind
    local dx = x + (w - s) * 0.5
    local dy = y + (h - s) * 0.5
    if UIKit.Draw(vg, texKey, dx, dy, s, s, a) then return end
    local alias = TEX_ALIAS[kind]
    if alias and UIKit.Draw(vg, "icon_" .. alias, dx, dy, s, s, a) then return end

    local fn = DRAW[kind]
    if not fn then return end
    local cx, cy = x + w * 0.5, y + h * 0.5
    if a < 0.999 then
        nvgSave(vg)
        nvgGlobalAlpha(vg, a)
        fn(vg, cx, cy, s)
        nvgRestore(vg)
    else
        fn(vg, cx, cy, s)
    end
end

return Icons
