-- ============================================================================
-- Game/WorldRender.lua · 2D 俯视海面 · 高密度像素画
--
-- 美术方向（策划方案 §8 为准）：
--   · 世界画在低分辨率像素画布上（Game/PixelCanvas：手机约 300 像素宽，整数倍最近邻放大，无抗锯齿）
--   · 单位 = 画布像素；所有坐标取整，形体靠“1px 描边 → 底色 → 亮面 / 暗面 → 1px 细节”逐层叠出
--   · 光源左上，投影落右下；描边统一 Palette.outline（深梅棕，不用纯黑）
--   · 水面：底色 + 深浅水斑（柔光）+ 像素浪尖（亮一行 + 暗一行，有生命周期）+ 十字闪光
--   · 浮在水上的东西：右下投影 + 闪烁的白沫像素 + 外扩水纹；吃水部分盖一层海色
--   · 角色 / 小猫 / 海鸥 / 箭头：Game/Sprites 手点像素精灵
--   · 同色同透明度的小块按桶合并成一条路径一次 Fill（rbAdd / rbFlush）
--
-- 投影规则（全游戏统一）：
--   · 地面/水面：纯俯视，1 米 = ppm 画布像素（整数，竖屏约 29）
--   · 有高度的部分：上移 高度 × heightK × ppm（桅杆、木箱侧面、角色、椰子树）
-- 绘制顺序：海面 → 水斑 → 水下生物 → 小岛 → 浪尖/闪光 → 礁石/沉船 → 尾迹/水花
--          → 漂流物 → 木筏（甲板物件按 y 排序）→ 绳钩 → 目标标记 → 海鸥 → 云影 → 光照/暗角 → 小岛方向徽标
-- 文字（小岛距离）不进像素画布，由 WorldView 在 UI 层叠加，保持清晰。
-- ============================================================================

local UI = require("urhox-libs/UI")
local UIKit = require("Game/UIKit")
local Icons = require("Game/Icons")
local Config = require("Game/Config")
local State = require("Game/State")
local World = require("Game/World")
local Sprites = require("Game/Sprites")
local Build = require("Game/Build")
local DayNight = require("Game/DayNight")
local Fishing = require("Game/Fishing")
local Facilities = require("Game/Facilities")
local Shark = require("Game/Shark")
local Island = require("Game/Island")
local EventView=require("Game/EncounterView")
local Events=require("Game/Encounters")
local Voyage = require("Game/Voyage")
local PalmUI = require("Game/PalmUI")
local Dive = require("Game/Dive")

local WR = {}

local P = Config.Palette
local sin, cos, floor, min, max, pi, sqrt, abs = math.sin, math.cos, math.floor, math.min, math.max, math.pi, math.sqrt, math.abs
local TAU = pi * 2

local ALIGN_CENTER = NVG_ALIGN_CENTER or 2
local ALIGN_MIDDLE = NVG_ALIGN_MIDDLE or 16

WR.showIslandHint = false     -- 由 main 根据任务进度打开
WR.drawCount = 0              -- 调试：每帧绘制的漂流物数
WR.canvas = nil               -- main 创建 PixelCanvas 成功后赋值；为 nil 时 WorldView 自己缩放绘制（兜底/测试）
WR.hint = nil                 -- 小岛徽标位置（画布像素），供 UI 层画距离文字
WR.onTap = nil                -- 世界点击回调（点选木筏设施 / 建造点位 / 商人 / 岛屿 / 宝藏）
WR.tapPulse = { gx = nil, gy = nil, t = 0 }
WR.healVfxUntil = 0
WR.catBubble = { kind = nil, untilT = 0 }

function WR.TriggerHealVfx()
    WR.healVfxUntil = (t_ or 0) + 1.9
end

function WR.TriggerCatBubble(kind)
    WR.catBubble.kind = kind or "heart"
    WR.catBubble.untilT = (t_ or 0) + 4.0
end

local function DrawPixelBubble(vg, cx, y, kind, urgent, nowT)
    local bw, bh = urgent and 25 or 22, urgent and 18 or 16
    local tt = nowT or 0
    local bob = urgent and floor(sin(tt * 7.5) * 2.5 + 0.5) or 0
    local bx, by = floor(cx - bw * 0.5), floor(y - bh + bob)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, bx, by, bw, bh, 5)
    if urgent then
        local ap = 0.5 + 0.5 * sin(tt * 9.0)
        nvgFillColor(vg, nvgRGBA(255, 234, 232, 246))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(242, 46, 48, floor(185 + 70 * ap)))
        nvgStrokeWidth(vg, 2.0)
        nvgStroke(vg)
        Icons.Draw(vg, kind, bx + floor((bw - 14) * 0.5), by + 2, 14, 14)
    else
        nvgFillColor(vg, nvgRGBA(252, 242, 212, 238))
        nvgFill(vg)
        nvgStrokeColor(vg, nvgRGBA(94, 58, 34, 220))
        nvgStrokeWidth(vg, 1.2)
        nvgStroke(vg)
        Icons.Draw(vg, kind, bx + 4, by + 2, 13, 13)
    end
end

function WR.SetTapPulse(gx, gy)
    WR.tapPulse.gx = gx
    WR.tapPulse.gy = gy
    WR.tapPulse.t = 0.45
end

-- 浮在水面上的物体“半径”（米）：白沫圈 / 目标标记共用
local FLOAT_R = {
    plank = 0.8, crate = 0.5, barrel = 0.42, coconut = 0.42, leaves = 0.7,
    bottle = 0.36, message = 0.38, supply = 0.55, seeds = 0.40,
}

-- 每帧状态
local cw_, ch_, ppm_, hk_, t_ = 0, 0, 29, 22, 0

-- ---------------------------------------------------------------------------
-- 工具
-- ---------------------------------------------------------------------------
local function A(a)
    a = floor(a + 0.5)
    if a < 0 then return 0 elseif a > 255 then return 255 end
    return a
end

local function RGBA(c, a)
    return nvgRGBA(c[1], c[2], c[3], A(a or 255))
end

local function Mix(a, b, k)
    return { floor(a[1] + (b[1] - a[1]) * k + 0.5), floor(a[2] + (b[2] - a[2]) * k + 0.5), floor(a[3] + (b[3] - a[3]) * k + 0.5) }
end

-- 派生色（加载时算好，绘制期不产生垃圾）
local OLD_WOOD = Mix(P.wood, P.rock, 0.45)
local OLD_WOOD_HI = Mix(P.woodHi, P.rockHi, 0.4)
local OLD_WOOD_DARK = Mix(P.woodDark, P.rockDeep, 0.4)
local WATER_IN = Mix(P.sea, P.seaDeep, 0.3)
local STRIPE_DARK = Mix(P.stripe, P.outline, 0.3)

--- 确定性哈希 → [0,1]，按网格坐标生成不闪烁的随机布景
local function Hash(ix, iy, k)
    ix, iy, k = floor(ix), floor(iy), floor(k)
    local n = (ix * 374761393 + iy * 668265263 + k * 1274126177) & 0xffffffff
    n = ((n ~ (n >> 13)) * 1274126177) & 0xffffffff
    n = n ~ (n >> 16)
    return (n & 0xffff) / 65535
end

local function OnScreen(sx, sy, r)
    return sx > -r and sx < cw_ + r and sy > -r and sy < ch_ + r
end

local function Rect(vg, x, y, w, h, c, a)
    nvgBeginPath(vg)
    nvgRect(vg, floor(x), floor(y), floor(w), floor(h))
    nvgFillColor(vg, RGBA(c, a))
    nvgFill(vg)
end

local function Ell(vg, x, y, rx, ry, c, a)
    nvgBeginPath(vg)
    nvgEllipse(vg, x, y, max(0.5, rx), max(0.5, ry))
    nvgFillColor(vg, RGBA(c, a))
    nvgFill(vg)
end

--- 柔光圆斑（径向渐变，中心 a0 → 半径 r 处透明）
local function Glow(vg, x, y, r0, r, c, a0)
    nvgBeginPath(vg)
    nvgRect(vg, floor(x - r), floor(y - r), floor(r * 2), floor(r * 2))
    nvgFillPaint(vg, nvgRadialGradient(vg, x, y, r0, r, RGBA(c, a0), RGBA(c, 0)))
    nvgFill(vg)
end

local function StrokeEll(vg, x, y, rx, ry, c, a)
    nvgBeginPath(vg)
    nvgEllipse(vg, x, y, max(0.5, rx), max(0.5, ry))
    nvgStrokeColor(vg, RGBA(c, a))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
end

-- ---------------------------------------------------------------------------
-- 分桶批量矩形：同一桶（同色同透明度）的小方块合成一条路径，一次 Fill；数组每帧复用
-- ---------------------------------------------------------------------------
local RB_N, RB_D = {}, {}
local function rbReset(k)
    for i = 1, k do RB_N[i] = 0; RB_D[i] = RB_D[i] or {} end
end
local function rbAdd(i, x, y, w, h)
    local n = RB_N[i] + 4
    local d = RB_D[i]
    d[n - 3], d[n - 2], d[n - 1], d[n] = floor(x), floor(y), w, h
    RB_N[i] = n
end
local function rbFlush(vg, k, colors)
    for i = 1, k do
        local n = RB_N[i]
        if n > 0 and colors[i] then
            local d = RB_D[i]
            nvgBeginPath(vg)
            for j = 1, n, 4 do nvgRect(vg, d[j], d[j + 1], d[j + 2], d[j + 3]) end
            nvgFillColor(vg, colors[i])
            nvgFill(vg)
        end
    end
end

--- 不规则多边形（半径表 × scale，单位已是像素）；单位向量预先算好
local UNIT = {}
local function Unit(n)
    local u = UNIT[n]
    if not u then
        u = {}
        for i = 1, n do
            local a = (i - 1) / n * TAU
            u[i * 2 - 1], u[i * 2] = cos(a), sin(a)
        end
        UNIT[n] = u
    end
    return u
end

--- 屏幕外的顶点每 8 个只留 1 个（多边形仍闭合，只是屏幕外变粗糙），大岛也不会顶点爆炸
local function PolyPath(vg, cx, cy, radii, scale, ox, oy)
    local n = #radii
    local u = Unit(n)
    nvgBeginPath(vg)
    for i = 1, n do
        local r = radii[i] * scale
        local x, y = floor(cx + ox + u[i * 2 - 1] * r + 0.5), floor(cy + oy + u[i * 2] * r + 0.5)
        if i == 1 then
            nvgMoveTo(vg, x, y)
        elseif i % 8 == 0 or OnScreen(x, y, 24) then
            nvgLineTo(vg, x, y)
        end
    end
    nvgClosePath(vg)
end

local function Poly(vg, cx, cy, radii, scale, ox, oy, c, a)
    PolyPath(vg, cx, cy, radii, scale, ox, oy)
    nvgFillColor(vg, RGBA(c, a))
    nvgFill(vg)
end

--- 沿不规则岸线一圈拍岸白沫（一节节向外推开）+ 紧贴岸线的常驻白边
local function Surf(vg, cx, cy, radii, scale, alpha, seed, push, spacing)
    local n = #radii
    rbReset(2)
    -- 每 3 像素岸线一节；屏幕外的跳过
    local steps = max(24, floor(TAU * radii[1] * scale / (spacing or 3)))
    for i = 1, steps do
        local f = (i - 1) / steps
        local a = f * TAU
        local idx = floor(f * n) + 1
        local r = radii[idx] * scale
        local ca, sa = cos(a), sin(a)
        local ex, ey = cx + ca * r, cy + sa * r
        if OnScreen(ex, ey, 12) then
            local p = (t_ * 0.55 + Hash(i, seed, 7)) % 1
            local d = r + 1 + p * (push or 4)
            rbAdd(p < 0.45 and 1 or 2, cx + ca * d, cy + sa * d, (p < 0.5) and 2 or 1, 1)
            rbAdd(1, cx + ca * (r + 0.6), cy + sa * (r + 0.6), 1, 1)
        end
    end
    rbFlush(vg, 2, { RGBA(P.foam, alpha), RGBA(P.foam, alpha * 0.45) })
end

--- 生成平滑的不规则半径表（单位：米）：大起伏（平滑）+ 小锯齿（逐点），避免“正多边形”感
local function MakeRadii(n, base, var, seed, jag)
    local raw = {}
    local lobes = 7
    for i = 1, lobes do raw[i] = Hash(i, seed, 3) end
    local out = {}
    for i = 1, n do
        local f = (i - 1) / n * lobes
        local i0 = floor(f)
        local k = f - i0
        k = k * k * (3 - 2 * k)
        local a, b = raw[i0 % lobes + 1], raw[(i0 + 1) % lobes + 1]
        local v = a + (b - a) * k
        out[i] = base * (1 - var * 0.5 + var * v) * (1 + (jag or 0.03) * (Hash(i, seed, 4) - 0.5))
    end
    return out
end

local function Scaled(radii, k)
    local out = {}
    for i = 1, #radii do out[i] = radii[i] * k end
    return out
end

-- ---------------------------------------------------------------------------
-- 天气联动辅助（晴天严格保持 0，雨/风暴共享风向与海况节奏）
-- ---------------------------------------------------------------------------
local function WeatherRainK()
    local rk = DayNight.rainIntensity
    if rk and rk > 0.001 then return min(1, rk) end
    local w = State.data and State.data.dayNight and State.data.dayNight.weather
    if w == "storm" then return 1.0 end
    if w == "rain" then return 0.62 end
    return 0
end

local function WeatherStormK()
    local sk = DayNight.stormIntensity
    if sk and sk > 0.001 then return min(1, sk) end
    local w = State.data and State.data.dayNight and State.data.dayNight.weather
    return (w == "storm") and 1.0 or 0
end

local function RainVelocity(stormK)
    if stormK > 0.05 then
        local g = 1.0 + 0.30 * sin(t_ * 1.25) + 0.16 * sin(t_ * 3.1 + 0.7)
        local gust = 1.0 + (g - 1.0) * stormK
        local vx = 92 + (255 * gust - 92) * stormK
        local vy = 520 + (720 * (0.92 + 0.12 * gust) - 520) * stormK
        return vx, vy
    end
    return 92 + sin(t_ * 0.9) * 16, 520
end

local function RaftBob()
    local rk, sk = WeatherRainK(), WeatherStormK()
    if rk <= 0.005 then
        return floor(sin(t_ * 1.4) * 1.2 + 0.5)
    elseif sk > 0.2 then
        local base = floor(sin(t_ * 2.0) * 1.6 + 0.5)
        local rough = floor(sin(t_ * 2.9) * 2.4 + cos(t_ * 4.7) * 0.9 + 0.5)
        return floor(base + (rough - base) * sk + 0.5)
    end
    return floor(sin(t_ * 1.4 + 0.4 * rk) * (1.2 + 0.4 * rk) + 0.5)
end

-- ===========================================================================
-- 1. 海面：底色 + 远处压暗 + 深浅水斑
-- ===========================================================================
local DEPTH_CELL = Config.World.depthCell

local function DrawOcean(vg)
    local bId = World.GetBiome and World.GetBiome() or "calm"
    local zDef = Config.World and Config.World.zones and Config.World.zones[bId]
    local cSea = (zDef and zDef.sea) or P.sea
    local cDeep = (zDef and zDef.seaDeep) or P.seaDeep
    local cLight = (zDef and zDef.seaLight) or P.seaLight

    Rect(vg, 0, 0, cw_, ch_, cSea)
    -- 远处（画面上方）略深，拉开纵深
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, cw_, floor(ch_ * 0.45))
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, ch_ * 0.45, RGBA(cDeep, 118), RGBA(cDeep, 0)))
    nvgFill(vg)
    local cell = DEPTH_CELL * 0.6
    local l, r, b, tp = World.VisibleBounds(cell)
    for gx = floor(l / cell), floor(r / cell) do
        for gy = floor(b / cell), floor(tp / cell) do
            local h1, h2, h3 = Hash(gx, gy, 1), Hash(gx, gy, 2), Hash(gx, gy, 3)
            local sx, sy = World.ToScreen((gx + h1) * cell, (gy + h2) * cell)
            local rr = (2.0 + h3 * 2.6) * ppm_
            local br = 0.8 + 0.2 * sin(t_ * 0.25 + h1 * 9)
            if h3 < 0.55 then
                Glow(vg, sx, sy, rr * 0.15, rr, cDeep, 96 * br)
            else
                Glow(vg, sx, sy, rr * 0.1, rr, cLight, 70 * br)
            end
        end
    end
    -- 极光海区/寒潮极光季：夜空水面折射梦幻极光带
    if DayNight.IsAurora and DayNight.IsAurora() then
        for i = 1, 3 do
            local ay = floor(ch_ * (0.06 + i * 0.055) + sin(t_ * 0.8 + i) * 6)
            local ax = floor(cw_ * 0.5 + cos(t_ * 0.4 + i * 1.3) * cw_ * 0.18)
            local colA = (i % 2 == 1) and { 72, 238, 178 } or { 156, 116, 244 }
            Glow(vg, ax, ay, cw_ * 0.12, cw_ * 0.52, colA, 46)
        end
    end
    -- 生态微粒（火山火星 / 冰原飘雪 / 迷雾海孢，全合批 O(1) DrawCall）
    if bId == "volcano" or bId == "glacier" or bId == "kelp" then
        rbReset(2)
        for i = 1, 14 do
            local px = floor(((Hash(i, 91, 1) * cw_ + t_ * (bId == "glacier" and 18 or 12) * (i % 2 == 0 and 1 or -0.6)) % cw_))
            local dirY = (bId == "volcano") and -22 or 18
            local py = floor(((Hash(i, 92, 2) * ch_ + t_ * dirY) % ch_))
            rbAdd((i % 2) + 1, px, py, (bId == "glacier") and 2 or 1, 2)
        end
        if bId == "volcano" then
            rbFlush(vg, 2, { nvgRGBA(255, 142, 48, 210), nvgRGBA(255, 224, 96, 220) })
        elseif bId == "glacier" then
            rbFlush(vg, 2, { nvgRGBA(236, 248, 255, 215), nvgRGBA(168, 228, 255, 185) })
        else
            rbFlush(vg, 2, { nvgRGBA(118, 238, 188, 145), nvgRGBA(178, 255, 212, 110) })
        end
    end
    local rainK = WeatherRainK()
    if rainK > 0.005 then
        local stormK = WeatherStormK()
        Rect(vg, 0, 0, cw_, ch_, { 14, 48, 88 }, floor(42 * rainK + 38 * stormK))
    end
end

local function DrawCurrents(vg)
    rbReset(1)
    local l, r, b, tp = World.VisibleBounds(24)
    for idx, c in ipairs(Config.World.currents or {}) do
        local minX, maxX = min(c.x1, c.x2) - c.width, max(c.x1, c.x2) + c.width
        local minY, maxY = min(c.y1, c.y2) - c.width, max(c.y1, c.y2) + c.width
        if not (maxX < l or minX > r or maxY < b or minY > tp) then
            local vx, vy = c.x2 - c.x1, c.y2 - c.y1
            local segLen = sqrt(vx * vx + vy * vy)
            local steps = max(2, floor(segLen / 18))
            local shift = (t_ * 0.45) % 1
            for s = 0, steps - 1 do
                local u = (s + shift) / steps
                local wx = c.x1 + vx * u
                local wy = c.y1 + vy * u
                if wx >= l and wx <= r and wy >= b and wy <= tp then
                    local sx, sy = World.ToScreen(wx, wy)
                    if OnScreen(sx, sy, 28) then
                        rbAdd(1, sx - 5, sy - 1, 10, 2)
                        rbAdd(1, sx - 2, sy - 4, 4, 2)
                    end
                end
            end
        end
    end
    rbFlush(vg, 1, { nvgRGBA(184, 244, 255, 155) })
end

local function DrawLighthousesAndEncounters(vg)
    local d = State.data and State.data.world or {}
    local litMap = d.lighthouses or {}
    for _, lh in ipairs(Config.World.lighthouses or {}) do
        local sx, sy = World.ToScreen(lh.x, lh.y)
        if OnScreen(sx, sy, 90) then
            local isLit = litMap[lh.id] == true
            local sz = floor(3.6 * ppm_ + 0.5)
            if isLit then
                Glow(vg, sx, sy - floor(sz * 0.25), sz * 0.25, sz * 1.15, { 255, 224, 118 }, 155)
            end
            UIKit.Draw(vg, isLit and "sea_lighthouse_on" or "sea_lighthouse_off", sx - floor(sz * 0.5), sy - floor(sz * 0.6), sz, sz, 1)
        end
    end
    local enc = World.encounters or {}
    for _, wp in ipairs(enc.whirlpools or {}) do
        local sx, sy = World.ToScreen(wp.x, wp.y)
        if OnScreen(sx, sy, 90) then
            local sz = floor(3.4 * ppm_ + 0.5)
            UIKit.Draw(vg, "sea_whirlpool", sx - floor(sz * 0.5), sy - floor(sz * 0.5), sz, sz, 0.92)
            UIKit.DrawSpriteFrame(vg, "vfx_whirl", sx - floor(sz * 0.45), sy - floor(sz * 0.35), floor(sz * 0.9), floor(sz * 0.6), t_, 0.65)
        end
    end
    for _, gy in ipairs(enc.geysers or {}) do
        local sx, sy = World.ToScreen(gy.x, gy.y)
        if OnScreen(sx, sy, 80) then
            local sz = floor(2.8 * ppm_ + 0.5)
            UIKit.Draw(vg, "sea_geyser", sx - floor(sz * 0.5), sy - floor(sz * 0.5), sz, sz, 1)
            if gy.erupt then
                UIKit.DrawSpriteFrame(vg, "vfx_lava", sx - floor(sz * 0.45), sy - floor(sz * 0.9), floor(sz * 0.9), floor(sz * 1.1), t_, 0.92)
            elseif gy.cool and (gy.cd or 0) <= 0 then
                StrokeEll(vg, sx, sy, sz * 0.48, sz * 0.32, P.gold, 210)
            end
        end
    end
    for _, ib in ipairs(enc.icebergs or {}) do
        local sx, sy = World.ToScreen(ib.x, ib.y)
        if OnScreen(sx, sy, 85) then
            local sz = floor(3.0 * ppm_ + 0.5)
            UIKit.Draw(vg, "sea_iceberg", sx - floor(sz * 0.5), sy - floor(sz * 0.52), sz, sz, (ib.cd or 0) > 0 and 0.65 or 1)
        end
    end
    if enc.whale then
        local w = enc.whale
        local sx, sy = World.ToScreen(w.x, w.y)
        if OnScreen(sx, sy, 95) then
            local sz = floor(3.6 * ppm_ + 0.5)
            UIKit.Draw(vg, "sea_whale", sx - floor(sz * 0.5), sy - floor(sz * 0.5), sz, sz, 1)
        end
        if w.lootSpot then
            local lx, ly = World.ToScreen(w.lootSpot.x, w.lootSpot.y)
            if OnScreen(lx, ly, 45) then
                StrokeEll(vg, lx, ly, 12, 8, P.gold, 220)
                Icons.Draw(vg, "ambergris", lx - 10, ly - 10, 20, 20)
            end
        end
    end
    if enc.ghost then
        local sx, sy = World.ToScreen(enc.ghost.x, enc.ghost.y)
        if OnScreen(sx, sy, 95) then
            local sz = floor(3.4 * ppm_ + 0.5)
            Glow(vg, sx, sy, sz * 0.2, sz * 0.9, { 92, 242, 218 }, 125)
            UIKit.Draw(vg, "sea_ghost_ship", sx - floor(sz * 0.5), sy - floor(sz * 0.55), sz, sz, 0.95)
        end
    end
    for _, kz in ipairs(enc.krakens or {}) do
        if (World.time or 0) >= (kz.cdUntil or 0) then
            local sx, sy = World.ToScreen(kz.x, kz.y)
            if OnScreen(sx, sy, 95) then
                local sz = floor(3.8 * ppm_ + 0.5)
                StrokeEll(vg, sx, sy, sz * 0.52, sz * 0.36, { 236, 72, 76 }, 185)
                UIKit.Draw(vg, "sea_kraken", sx - floor(sz * 0.5), sy - floor(sz * 0.55), sz, sz, 1)
            end
        end
    end
    -- 黄金鱼潮（来自《潮塘模拟器》）：金色光晕 + 旋转鱼影 + 沸腾涟漪
    local gt = enc.goldTide
    if gt and gt.active then
        local sx, sy = World.ToScreen(gt.x, gt.y)
        local rad = floor((gt.r or 9.5) * ppm_ + 0.5)
        if OnScreen(sx, sy, rad + 20) then
            Glow(vg, sx, sy, rad * 0.28, rad * 0.92, { 255, 218, 86 }, 115)
            local p1 = (t_ * 0.65) % 1
            StrokeEll(vg, sx, sy, rad * (0.55 + p1 * 0.42), rad * (0.34 + p1 * 0.26), { 255, 232, 128 }, floor(185 * (1 - p1 * 0.65)))
            StrokeEll(vg, sx, sy, rad * 0.72, rad * 0.46, { 255, 206, 68 }, 165)
            nvgBeginPath(vg)
            for i = 0, 5 do
                local a = t_ * 1.45 + i * (TAU / 6)
                local fx = sx + cos(a) * rad * 0.46
                local fy = sy + sin(a) * rad * 0.30
                local tx, ty = -sin(a), cos(a) * 0.65
                nvgMoveTo(vg, fx + tx * 6, fy + ty * 6)
                nvgLineTo(vg, fx - tx * 5 - ty * 3, fy - ty * 5 + tx * 3)
                nvgLineTo(vg, fx - tx * 5 + ty * 3, fy - ty * 5 - tx * 3)
                nvgClosePath(vg)
            end
            nvgFillColor(vg, nvgRGBA(255, 230, 118, 225))
            nvgFill(vg)
        end
    end
    -- 受伤巨兽剪网 / 遇险水手救援（来自《潮塘模拟器》）
    local rs = enc.rescue
    if rs and rs.active then
        local sx, sy = World.ToScreen(rs.x, rs.y)
        if OnScreen(sx, sy, 85) then
            local pulse = 0.5 + 0.5 * sin(t_ * 5.0)
            StrokeEll(vg, sx, sy, 26 + pulse * 10, 16 + pulse * 6, { 255, 138, 62 }, floor(215 - pulse * 75))
            if rs.kind == "giant" then
                local wob = sin(t_ * 4.2) * 2
                Ell(vg, sx, sy + wob, 22, 11, { 26, 56, 86 }, 215)
                Ell(vg, sx - 6, sy + wob - 1, 14, 7, { 52, 98, 136 }, 185)
                nvgBeginPath(vg)
                nvgMoveTo(vg, sx + 18, sy + wob); nvgLineTo(vg, sx + 30, sy + wob - 9); nvgLineTo(vg, sx + 30, sy + wob + 9)
                nvgClosePath(vg)
                nvgFillColor(vg, nvgRGBA(28, 60, 92, 215)); nvgFill(vg)
                -- 缠绕的废弃渔网
                nvgBeginPath(vg)
                nvgMoveTo(vg, sx - 16, sy + wob - 7); nvgLineTo(vg, sx + 10, sy + wob + 7)
                nvgMoveTo(vg, sx - 10, sy + wob + 8); nvgLineTo(vg, sx + 14, sy + wob - 7)
                nvgMoveTo(vg, sx - 4, sy + wob - 9); nvgLineTo(vg, sx + 2, sy + wob + 9)
                nvgStrokeColor(vg, nvgRGBA(218, 206, 178, 225))
                nvgStrokeWidth(vg, 1.5)
                nvgStroke(vg)
            else
                -- 遇险小救生筏 + 招手船员 + SOS 橙焰
                Rect(vg, sx - 10, sy - 6, 20, 12, P.outline)
                Rect(vg, sx - 9, sy - 5, 18, 10, P.wood)
                Rect(vg, sx - 2, sy - 10, 4, 6, P.stripe)
                Rect(vg, sx - 2, sy - 14, 4, 4, { 246, 210, 172 })
                local fy = sy - 18 - (t_ * 14 % 14)
                Ell(vg, sx + 6, fy, 3, 3, { 255, 112, 54 }, 235)
            end
        end
    end
end

-- ===========================================================================
-- 2. 水下生物：小鱼群 / 海龟（深色剪影，像素小块）
-- ===========================================================================
local FISH_CELL, TURTLE_CELL = 14, 34
local FISH_OFF = { { 0, 0 }, { -6, 3 }, { -7, -3 }, { -12, 1 }, { -13, 5 }, { -4, -6 }, { -15, -4 } }

local function DrawSeaLife(vg)
    rbReset(2)
    local l, r, b, tp = World.VisibleBounds(4)
    for gx = floor(l / FISH_CELL), floor(r / FISH_CELL) do
        for gy = floor(b / FISH_CELL), floor(tp / FISH_CELL) do
            if Hash(gx, gy, 21) < 0.55 then
                local h1, h2 = Hash(gx, gy, 22), Hash(gx, gy, 23)
                local dir = (h2 < 0.5) and 1 or -1
                local ang = t_ * (0.10 + h1 * 0.06) * dir + h1 * TAU
                local cx = (gx + 0.5) * FISH_CELL + cos(ang) * 3.2
                local cy = (gy + 0.5) * FISH_CELL + sin(ang) * 3.2
                local sx, sy = World.ToScreen(cx, cy)
                -- 游动方向（屏幕坐标，y 向下）
                local vx, vy = -sin(ang) * dir, -cos(ang) * dir
                local hx = (vx >= 0) and 1 or -1
                for i = 1, #FISH_OFF do
                    local o = FISH_OFF[i]
                    local wig = floor(sin(t_ * 5 + i * 1.7) + 0.5)
                    local fx = sx + floor(o[1] * vx - o[2] * vy + 0.5)
                    local fy = sy + floor(o[1] * vy + o[2] * vx + 0.5)
                    rbAdd(1, fx - 1, fy, 3, 1)
                    rbAdd(2, fx - 2 * hx, fy + wig, 1, 1)
                end
            end
        end
    end
    rbFlush(vg, 2, { RGBA(P.under, 120), RGBA(P.under, 90) })
    -- 海龟：慢慢游过（每 34 米一格，四成概率）
    for gx = floor(l / TURTLE_CELL), floor(r / TURTLE_CELL) do
        for gy = floor(b / TURTLE_CELL), floor(tp / TURTLE_CELL) do
            if Hash(gx, gy, 31) < 0.4 then
                local h1 = Hash(gx, gy, 32)
                local ang = t_ * 0.05 + h1 * TAU
                local cx = (gx + 0.5) * TURTLE_CELL + cos(ang) * 5
                local cy = (gy + 0.5) * TURTLE_CELL + sin(ang) * 5
                local sx, sy = World.ToScreen(cx, cy)
                if OnScreen(sx, sy, 20) then
                    local hd = (-sin(ang) >= 0) and 1 or -1
                    local flap = floor(sin(t_ * 2.2 + h1 * 9) * 1.5 + 0.5)
                    local c = P.under
                    Ell(vg, sx, sy, 6, 5, c, 120)
                    Rect(vg, sx + hd * 6 - ((hd < 0) and 2 or 0), sy - 1, 3, 3, c, 120)
                    Rect(vg, sx + hd * 2 - 1, sy - 7 - flap, 3, 2, c, 100)
                    Rect(vg, sx + hd * 2 - 1, sy + 5 + flap, 3, 2, c, 100)
                    Rect(vg, sx - hd * 5 - 1, sy - 5 + flap, 2, 2, c, 100)
                    Rect(vg, sx - hd * 5 - 1, sy + 3 - flap, 2, 2, c, 100)
                    Rect(vg, sx - 2, sy - 2, 2, 1, P.seaLight, 70)
                end
            end
        end
    end
    -- 水下蝠鲼剪影（移植自《潮塘模拟器》 · 严格凸三角零畸变低批次）
    local MANTA_CELL = 44
    for gx = floor(l / MANTA_CELL), floor(r / MANTA_CELL) do
        for gy = floor(b / MANTA_CELL), floor(tp / MANTA_CELL) do
            if Hash(gx, gy, 47) < 0.36 then
                local h1 = Hash(gx, gy, 48)
                local ang = t_ * 0.08 + h1 * TAU
                local cx = (gx + 0.5) * MANTA_CELL + cos(ang) * 7
                local cy = (gy + 0.5) * MANTA_CELL + sin(ang) * 6
                local sx, sy = World.ToScreen(cx, cy)
                if OnScreen(sx, sy, 28) then
                    local dx, dy = -sin(ang), -cos(ang)
                    local px, py = -dy, dx
                    local flap = 11 + sin(t_ * 2.8 + h1 * 6) * 3.0
                    nvgBeginPath(vg)
                    nvgMoveTo(vg, sx + dx * 10, sy + dy * 10)
                    nvgLineTo(vg, sx + px * flap, sy + py * flap)
                    nvgLineTo(vg, sx - dx * 9, sy - dy * 9)
                    nvgClosePath(vg)
                    nvgMoveTo(vg, sx + dx * 10, sy + dy * 10)
                    nvgLineTo(vg, sx - px * flap, sy - py * flap)
                    nvgLineTo(vg, sx - dx * 9, sy - dy * 9)
                    nvgClosePath(vg)
                    nvgFillColor(vg, RGBA(P.under, 108))
                    nvgFill(vg)
                end
            end
        end
    end
end

-- ===========================================================================
-- 3. 小岛：浅滩 → 珊瑚 → 拍岸浪 → 湿沙 / 干沙 → 草地 → 椰子树
-- ===========================================================================
local ISL = Config.World.island
local ISL_SAND = MakeRadii(160, ISL.radius, 0.3, 11, 0.02)
local ISL_SHALLOW = Scaled(MakeRadii(140, ISL.radius, 0.25, 12, 0.015), 1.32)
local ISL_GRASS = MakeRadii(120, ISL.radius * 0.6, 0.4, 13, 0.05)
-- 椰子树（相对岛心，米）：dx, dy, 高度, 倾斜
local PALMS = { { -2.4, 2.6, 3.6, -0.25 }, { 1.6, 3.4, 4.2, 0.2 }, { 3.6, -0.4, 3.2, 0.35 }, { -3.4, -1.6, 3.0, -0.35 }, { 0.2, -2.8, 3.8, 0.1 } }
table.sort(PALMS, function(a, b) return a[2] > b[2] end)   -- 北 → 南

local function Palm(vg, bx, by, H, lean, idx)
    local hgt = floor(H * hk_)
    local tx, ty = bx + floor(lean * hgt * 0.6), by - hgt
    -- 投影（落在右下的沙地上）
    nvgBeginPath(vg)
    nvgMoveTo(vg, bx, by)
    nvgLineTo(vg, bx + floor(hgt * 0.55), by + floor(hgt * 0.3))
    nvgStrokeColor(vg, RGBA(P.outline, 45))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)
    Ell(vg, bx + floor(hgt * 0.6), by + floor(hgt * 0.32), 0.9 * ppm_, 0.45 * ppm_, P.outline, 45)
    -- 树干：逐行扫描的弯曲树干（描边 → 树皮 → 右侧暗面 → 每 3 行一道环纹）
    rbReset(4)
    for i = 0, hgt, 3 do
        local k = i / max(1, hgt)
        local x = floor(bx + (tx - bx) * k * k + 0.5)
        local y = by - i - 2
        local w = (k < 0.15) and 3 or 2
        rbAdd(1, x - w, y, w * 2 + 1, 3)
        rbAdd(2, x - w + 1, y, w * 2 - 1, 3)
        rbAdd(3, x + w - 1, y, 1, 3)
        rbAdd(4, x - w + 1, y + 2, w * 2 - 1, 1)
    end
    rbFlush(vg, 4, { RGBA(P.outline), RGBA(P.palmTrunk), RGBA(P.palmTrunkDark), RGBA(P.palmTrunkDark, 200) })
    -- 树冠：8 片羽叶，每片沿弧线逐点画（暗层垫底 → 叶身 → 亮脊）+ 两侧小叶片
    local sway = sin(t_ * 1.2 + idx) * 1.5
    rbReset(4)
    for j = 0, 9 do
        local a = j / 10 * TAU + idx * 0.7
        local len = (1.0 + 0.35 * Hash(j, idx, 41)) * ppm_
        local ca, sa = cos(a), sin(a)
        local ex, ey = tx + ca * len + sway * (ca > 0 and 1 or -1) * 0.5, ty + sa * len * 0.55 + len * 0.35
        local mx, my = tx + ca * len * 0.55, ty + sa * len * 0.3 - len * 0.12
        local steps = floor(len * 0.36)
        for q = 0, steps do
            local k = q / steps
            local u = 1 - k
            local x = u * u * tx + 2 * u * k * mx + k * k * ex
            local y = u * u * ty + 2 * u * k * my + k * k * ey
            local w = (k < 0.45) and 3 or ((k < 0.8) and 2 or 1)
            rbAdd(1, x - 1, y + 1, w + 1, w + 1)
            rbAdd(2, x - 1, y, w, w + 1)
            if k < 0.8 then rbAdd(3, x - 1, y, 1, 1) end
            -- 小叶片：从叶脉两侧向下垂
            if q % 2 == 1 and k > 0.12 and k < 0.9 then
                local l = floor(4 * (1 - k) + 1)
                rbAdd(4, x - 2, y + 1, 1, l)
                rbAdd(4, x + w, y + 1, 1, l)
            end
        end
    end
    rbFlush(vg, 4, { RGBA(P.palmLeafDark), RGBA(P.palmLeaf), RGBA(P.palmLeafHi), RGBA(P.palmLeafDark, 230) })
    -- 椰子
    Rect(vg, tx - 3, ty, 3, 3, P.outline)
    Rect(vg, tx, ty + 1, 3, 3, P.outline)
    Rect(vg, tx - 2, ty + 1, 2, 2, P.coconut)
    Rect(vg, tx + 1, ty + 2, 2, 2, P.coconut)
    Rect(vg, tx - 2, ty + 1, 1, 1, P.coconutHi)
end

--- 世界坐标点是否在小岛陆地上（浪尖 / 泡沫不画在沙滩上）
local ISL_R2 = (ISL.radius * 1.12) ^ 2
local function OnIsland(wx, wy)
    local dx, dy = wx - ISL.x, wy - ISL.y
    return dx * dx + dy * dy < ISL_R2
end

local function DrawIsland(vg)
    local isls = Config.World.islands or { ISL }
    for _, I in ipairs(isls) do
        local sx, sy = World.ToScreen(I.x, I.y)
        local R = (I.radius or 10) * ppm_
        if OnScreen(sx, sy, R * 1.9) then
            Glow(vg, sx, sy, R * 0.85, R * 1.65, P.shallow, 160 + floor(25 * sin(t_ * 2.0)))
            local sz = floor(R * 2.45 + 0.5)
            local drawn = I.sprite and UIKit.Draw(vg, I.sprite, sx - floor(sz * 0.5), sy - floor(sz * 0.52), sz, sz, 1)
            if not drawn then
                Poly(vg, sx, sy, ISL_SHALLOW, ppm_, 0, 0, P.shallow, 210)
                Poly(vg, sx, sy, ISL_SAND, ppm_, 0, 0, P.sand)
                Poly(vg, sx, sy, ISL_GRASS, ppm_, 0, 0, P.grass)
            end
        end
    end
    local trs = State.data and State.data.world and State.data.world.treasures
    if trs then
        for _, tr in ipairs(trs) do
            if not tr.found then
                local tx, ty = World.ToScreen(tr.x, tr.y)
                if OnScreen(tx, ty, 36) then
                    local pulse = 1 + 0.16 * sin(t_ * 4.5)
                    StrokeEll(vg, tx, ty, 11 * pulse, 7 * pulse, P.gold, 215)
                    Icons.Draw(vg, "map_x", tx - 11, ty - 11, 22, 22)
                end
            end
        end
    end
end

-- ===========================================================================
-- 4. 浪尖（亮一行 + 下方暗一行，出现 → 拉长 → 消失）+ 十字波光
-- ===========================================================================
local WAVE_CELL = Config.World.waveCell

local function DrawWaterMarks(vg)
    local rainK, stormK = WeatherRainK(), WeatherStormK()
    rbReset(6)
    local l, r, b, tp = World.VisibleBounds(1)
    local wc = WAVE_CELL
    local drift = t_ * 3.2 * (1 + 0.55 * rainK + 1.15 * stormK)
    local wThresh = 0.62 + 0.10 * rainK + 0.12 * stormK
    local lenMul = 1.0 + 0.38 * stormK
    for gx = floor(l / wc), floor(r / wc) do
        for gy = floor(b / wc), floor(tp / wc) do
            local h1 = Hash(gx, gy, 61)
            if h1 < wThresh then
                local h2, h3, h4 = Hash(gx, gy, 62), Hash(gx, gy, 63), Hash(gx, gy, 64)
                local phase = (t_ * (0.20 + 0.08 * rainK + h4 * 0.16) + h3) % 1
                if phase < 0.72 then
                    local a = sin(pi * phase / 0.72)
                    local len = floor((3 + h4 * 6) * lenMul * (0.55 + 0.45 * a) + 0.5)
                    local wx, wy = (gx + h2 * 0.8) * wc, (gy + h3 * 0.8) * wc
                    if OnIsland(wx, wy) then goto continue end
                    local sx, sy = World.ToScreen(wx, wy)
                    local x = sx + floor(sin(t_ * 0.5 + h1 * 6) * 1.5 + (drift + h3 * 40) % 6)
                    local bk = (a > 0.72) and 3 or ((a > 0.38) and 2 or 1)
                    rbAdd(bk, x, sy, len, 1)
                    if len > 2 then rbAdd(bk + 3, x + 1, sy + 1, len - 1, 1) end
                end
            end
            ::continue::
        end
    end
    rbFlush(vg, 6, {
        RGBA(P.crest, 60), RGBA(P.crest, 120), RGBA(P.crest, 190),
        RGBA(P.seaDeep, 70), RGBA(P.seaDeep, 120), RGBA(P.seaDeep, 170),
    })
    -- 十字波光（雨/风暴天压暗消退，避免阴雨天出现阳光闪烁）
    if rainK < 0.45 then
        local spMul = 1 - rainK * 2.1
        rbReset(2)
        local gc = wc * 1.6
        for gx = floor(l / gc), floor(r / gc) do
            for gy = floor(b / gc), floor(tp / gc) do
                if Hash(gx, gy, 71) < 0.36 then
                    local s = (t_ * 0.55 + Hash(gx, gy, 72)) % 1
                    if s < 0.2 then
                        local k = sin(pi * s / 0.2)
                        local wx, wy = (gx + Hash(gx, gy, 73)) * gc, (gy + Hash(gx, gy, 74)) * gc
                        if OnIsland(wx, wy) then k = -1 end
                        local x, y = World.ToScreen(wx, wy)
                        if k >= 0 then
                            rbAdd(2, x, y, 1, 1)
                            rbAdd(1, x - 1, y, 1, 1); rbAdd(1, x + 1, y, 1, 1)
                            rbAdd(1, x, y - 1, 1, 1); rbAdd(1, x, y + 1, 1, 1)
                            if k > 0.65 then rbAdd(1, x - 2, y, 1, 1); rbAdd(1, x + 2, y, 1, 1) end
                        end
                    end
                end
            end
        end
        rbFlush(vg, 2, { RGBA(P.sparkleWarm, floor(150 * spMul)), RGBA(P.sparkle, floor(245 * spMul)) })
    end
    -- 随洋流漂动的碎泡沫（风暴天拉长风卷碎沫）
    rbReset(1)
    local fc = 1.7
    local cur = Config.Debris.current
    local cMul = 1 + 0.6 * stormK
    local ox, oy = (cur.x * cMul * t_) % fc, (cur.y * cMul * t_) % fc
    local fThresh = 0.3 + 0.18 * stormK
    for gx = floor((l - ox) / fc), floor((r - ox) / fc) do
        for gy = floor((b - oy) / fc), floor((tp - oy) / fc) do
            if Hash(gx, gy, 75) < fThresh then
                local wx, wy = (gx + Hash(gx, gy, 76)) * fc + ox, (gy + Hash(gx, gy, 77)) * fc + oy
                if not OnIsland(wx, wy) then
                    local x, y = World.ToScreen(wx, wy)
                    local wLen = (Hash(gx, gy, 78) < 0.4) and (2 + floor(2 * stormK)) or (1 + floor(stormK))
                    rbAdd(1, x, y, wLen, 1)
                end
            end
        end
    end
    rbFlush(vg, 1, { RGBA(P.crest, 80 + floor(45 * stormK)) })
end

-- ===========================================================================
-- 5. 礁石（2.5D：水下底座 + 抬高的岩顶）/ 沉船
-- ===========================================================================
local ROCK_RADII = {}
for i, rk in ipairs(Config.World.rocks) do ROCK_RADII[i] = MakeRadii(14, 1.0 * rk.s, 0.55, 80 + i, 0.18) end

local function DrawRock(vg, rk, idx)
    local sx, sy = World.ToScreen(rk.x, rk.y)
    local R = rk.s * ppm_
    if not OnScreen(sx, sy, R * 2) then return end
    local radii = ROCK_RADII[idx]
    local lift = max(2, floor(0.5 * rk.s * hk_))
    -- 水下投影 + 浅色水下底座 + 拍岸白沫
    Poly(vg, sx, sy, radii, ppm_ * 1.12, 3, 4, P.shadow, 110)
    Poly(vg, sx, sy, radii, ppm_ * 1.3, 0, 1, P.seaLight, 90)
    Surf(vg, sx, sy, radii, ppm_, 230, idx * 7, 4)
    -- 岩壁（南面露出）→ 岩顶三层
    Poly(vg, sx, sy, radii, ppm_, 0, 1, P.outline)
    Poly(vg, sx, sy, radii, ppm_, 0, 0, P.rockDeep)
    Poly(vg, sx, sy - lift, radii, ppm_, 0, -1, P.outline)
    Poly(vg, sx, sy - lift, radii, ppm_ * 0.96, 0, 0, P.rockDark)
    Poly(vg, sx, sy - lift, radii, ppm_ * 0.82, -1, -2, P.rock)
    Poly(vg, sx, sy - lift, radii, ppm_ * 0.48, -3, -4, P.rockHi, 210)
    -- 岩缝 / 吃水线海藻 / 藤壶
    rbReset(4)
    for i = 1, 10 do
        local a = Hash(i, idx, 81) * TAU
        local d = (0.25 + Hash(i, idx, 82) * 0.55) * R
        local x, y = sx + cos(a) * d, sy - lift + sin(a) * d
        rbAdd((i % 2 == 0) and 1 or 2, x, y, 2, 1)
    end
    for i = 1, 8 do
        local a = (0.1 + Hash(i, idx, 83) * 0.8) * pi
        local d = radii[floor(a / TAU * #radii) % #radii + 1] * ppm_
        local x, y = sx + cos(a) * d, sy + sin(a) * d * 0.98
        rbAdd(3, x - 1, y - 1, 2, 2)
        if i % 3 == 0 then rbAdd(4, x, y - 2, 1, 1) end
    end
    rbFlush(vg, 4, { RGBA(P.rockDeep, 220), RGBA(P.rockHi, 200), RGBA(P.weedDark), RGBA(P.foam) })
    -- 裂缝（折线）+ 岩顶青苔
    rbReset(3)
    for i = 1, 3 do
        local a = Hash(i, idx, 84) * TAU
        local x, y = sx + cos(a) * R * 0.2, sy - lift + sin(a) * R * 0.2
        local dx = (Hash(i, idx, 85) < 0.5) and 1 or -1
        for j = 0, floor(R * 0.35) do
            rbAdd(1, x + j * dx, y + floor(j * 0.6) + ((j % 3 == 0) and 1 or 0), 1, 1)
        end
    end
    for i = 1, 5 do
        local a = (1.05 + Hash(i, idx, 86) * 0.7) * pi
        local d = Hash(i, idx, 87) * R * 0.45
        local x, y = sx - 2 + cos(a) * d, sy - lift - 2 + sin(a) * d
        rbAdd(2, x, y, 3, 2)
        rbAdd(3, x + 1, y - 1, 2, 1)
    end
    rbFlush(vg, 3, { RGBA(P.rockDeep, 230), RGBA(P.weed), RGBA(P.grassHi, 200) })
end

--- 船壳路径：船头朝 +x 的尖头多边形
local function HullPath(vg, L, W, inset)
    local hl, hw = L * 0.5 - inset, W * 0.5 - inset
    nvgBeginPath(vg)
    nvgMoveTo(vg, -hl, -hw + 2)
    nvgLineTo(vg, -hl + 2, -hw)
    nvgLineTo(vg, hl * 0.35, -hw)
    nvgLineTo(vg, hl, 0)
    nvgLineTo(vg, hl * 0.35, hw)
    nvgLineTo(vg, -hl + 2, hw)
    nvgLineTo(vg, -hl, hw - 2)
    nvgClosePath(vg)
end

local function DrawWreck(vg, w, idx)
    local sx, sy = World.ToScreen(w.x, w.y)
    local L, Wd = floor(3.6 * w.s * ppm_), floor(1.3 * w.s * ppm_)
    if not OnScreen(sx, sy, L) then return end
    local rot = (w.rot or 0) * pi / 180
    -- 外扩水纹
    for j = 0, 1 do
        local k = (t_ * 0.3 + j * 0.5 + idx * 0.3) % 1
        nvgSave(vg)
        nvgTranslate(vg, sx, sy)
        nvgRotate(vg, rot)
        HullPath(vg, L, Wd, -3 - k * 7)
        nvgStrokeColor(vg, RGBA(P.foam, 140 * (1 - k)))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)
        nvgRestore(vg)
    end
    nvgSave(vg)
    nvgTranslate(vg, sx + 3, sy + 4)
    nvgRotate(vg, rot)
    HullPath(vg, L, Wd, -1)
    nvgFillColor(vg, RGBA(P.shadow, 110))
    nvgFill(vg)
    nvgRestore(vg)
    nvgSave(vg)
    nvgTranslate(vg, sx, sy)
    nvgRotate(vg, rot)
    HullPath(vg, L, Wd, -1); nvgFillColor(vg, RGBA(P.outline)); nvgFill(vg)
    HullPath(vg, L, Wd, 0); nvgFillColor(vg, RGBA(OLD_WOOD_DARK)); nvgFill(vg)
    HullPath(vg, L, Wd, 2); nvgFillColor(vg, RGBA(OLD_WOOD)); nvgFill(vg)
    HullPath(vg, L, Wd, 4); nvgFillColor(vg, RGBA(OLD_WOOD_DARK)); nvgFill(vg)
    -- 甲板木条（缺几块）
    local hl, hw = floor(L * 0.5) - 5, floor(Wd * 0.5) - 4
    rbReset(3)
    for y = -hw, hw - 2, 3 do
        local gap = floor(Hash(y, idx, 91) * L * 0.45)
        rbAdd(1, -hl + 2, y, gap, 2)
        rbAdd(2, -hl + 2, y, gap, 1)
        local rest = floor(L * 0.62) - gap - 6
        if rest > 0 then
            rbAdd(1, -hl + gap + 6, y, rest, 2)
            rbAdd(2, -hl + gap + 6, y, rest, 1)
        end
    end
    -- 断桅残桩
    rbAdd(3, floor(L * 0.08) - 2, -2, 5, 5)
    rbFlush(vg, 3, { RGBA(OLD_WOOD), RGBA(OLD_WOOD_HI), RGBA(P.outline) })
    Rect(vg, floor(L * 0.08) - 1, -1, 3, 3, OLD_WOOD_HI)
    -- 倒在甲板上的桅杆
    nvgBeginPath(vg)
    nvgMoveTo(vg, L * 0.08, 0)
    nvgLineTo(vg, -L * 0.3, hw + 4)
    nvgStrokeColor(vg, RGBA(P.outline))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, L * 0.08, 0)
    nvgLineTo(vg, -L * 0.3, hw + 4)
    nvgStrokeColor(vg, RGBA(OLD_WOOD_HI))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    -- 破洞
    Ell(vg, floor(L * 0.22), -floor(hw * 0.3), 4, 3, P.outline)
    Ell(vg, floor(L * 0.22), -floor(hw * 0.3) + 1, 3, 2, WATER_IN)
    -- 船尾没入水中：盖一层海色 + 吃水线白沫
    nvgBeginPath(vg)
    nvgRect(vg, floor(-L * 0.5) - 2, floor(-Wd * 0.5) - 2, floor(L * 0.3), Wd + 4)
    nvgFillColor(vg, RGBA(P.sea, 175))
    nvgFill(vg)
    rbReset(1)
    local wx = floor(-L * 0.2)
    for y = -floor(Wd * 0.5) - 1, floor(Wd * 0.5), 2 do
        local p = (t_ * 0.8 + Hash(y, idx, 92)) % 1
        rbAdd(1, wx - 1 - floor(p * 3), y, (p < 0.5) and 2 or 1, 1)
    end
    rbFlush(vg, 1, { RGBA(P.foam, 210) })
    nvgRestore(vg)
end

-- ===========================================================================
-- 6. 尾迹 / 水花
-- ===========================================================================
local function DrawWakeAndSplash(vg)
    rbReset(3)
    for i = 1, #World.wake do
        local w = World.wake[i]
        if w.on then
            local k = w.t / w.life
            local sx, sy = World.ToScreen(w.x, w.y)
            local r = (0.15 + 0.5 * k) * w.s * ppm_
            local bk = (k < 0.35) and 1 or ((k < 0.7) and 2 or 3)
            for j = 0, 4 do
                local a = j * 1.3 + i
                rbAdd(bk, sx + cos(a) * r, sy + sin(a) * r * 0.6, (j % 2 == 0) and 2 or 1, 1)
            end
        end
    end
    rbFlush(vg, 3, { RGBA(P.foam, 230), RGBA(P.foam, 150), RGBA(P.foam, 70) })
    for i = 1, #World.splash do
        local p = World.splash[i]
        if p.on then
            local k = p.t / p.life
            local sx, sy = World.ToScreen(p.x, p.y)
            local r = (0.3 + 1.0 * k) * p.s * ppm_
            StrokeEll(vg, sx, sy, r, r * 0.7, P.foam, 230 * (1 - k))
            local hgt = 4 * k * (1 - k) * 0.7 * hk_
            rbReset(1)
            for j = 0, 7 do
                local a = j / 8 * TAU + 0.4
                local s = (k < 0.5) and 2 or 1
                rbAdd(1, sx + cos(a) * r * 0.7, sy + sin(a) * r * 0.5 - hgt * (0.6 + 0.4 * (j % 2)), s, s)
            end
            rbFlush(vg, 1, { RGBA(P.foam, 255 * (1 - k)) })
        end
    end
end

-- ===========================================================================
-- 7. 漂流物（局部坐标，原点 = 物体中心）
-- ===========================================================================
local function Board(vg, len, wid, c, hi, dk, seed)
    local hl, hw = floor(len / 2), floor(wid / 2)
    Rect(vg, -hl - 1, -hw - 1, len + 2, wid + 2, P.outline)
    Rect(vg, -hl, -hw, len, wid, c)
    Rect(vg, -hl, -hw, len, 1, hi)
    Rect(vg, -hl, -hw + wid - 1, len, 1, dk)
    -- 木纹 + 钉子 + 断口
    Rect(vg, -hl + 3, -hw + 2, floor(len * 0.35), 1, dk, 170)
    Rect(vg, floor(len * 0.05), -hw + wid - 3, floor(len * 0.3), 1, dk, 170)
    Rect(vg, -hl + 2, -hw + 1, 1, 1, P.metalDark)
    Rect(vg, hl - 3, -hw + wid - 2, 1, 1, P.metalDark)
    if seed > 0.5 then
        Rect(vg, hl - 2, -hw - 1, 3, 2, P.outline)
        Rect(vg, hl - 1, -hw + 1, 2, 1, P.outline)
    end
end

local function DrawPlank(vg, ph)
    Board(vg, floor(1.5 * ppm_), max(5, floor(0.3 * ppm_)), P.wood, P.woodHi, P.woodDark, ph)
    nvgSave(vg)
    nvgRotate(vg, 0.5)
    nvgTranslate(vg, 2, -1)
    Board(vg, floor(0.85 * ppm_), max(4, floor(0.24 * ppm_)), OLD_WOOD, OLD_WOOD_HI, OLD_WOOD_DARK, 1 - ph)
    nvgRestore(vg)
end

local function DrawCrate(vg)
    local s = floor(0.62 * ppm_)
    local fh = max(4, floor(0.3 * hk_))
    local x0, y0 = -floor(s / 2), -floor(s / 2) - fh
    Rect(vg, x0 - 1, y0 - 1, s + 2, s + fh + 2, P.outline)
    -- 正面（暗）
    Rect(vg, x0, y0 + s, s, fh, P.woodDark)
    for x = x0 + 4, x0 + s - 2, 5 do Rect(vg, x, y0 + s, 1, fh, P.outline, 120) end
    Rect(vg, x0, y0 + s, s, 1, P.outline)
    -- 顶面：木板 + 亮边 + 铁角
    Rect(vg, x0, y0, s, s, P.wood)
    for y = y0 + 4, y0 + s - 2, 4 do Rect(vg, x0, y, s, 1, P.woodDark) end
    Rect(vg, x0, y0, s, 1, P.woodHi)
    Rect(vg, x0, y0, 1, s, P.woodHi)
    Rect(vg, x0 + s - 1, y0, 1, s, P.woodDark)
    rbReset(1)
    rbAdd(1, x0, y0, 2, 2); rbAdd(1, x0 + s - 2, y0, 2, 2)
    rbAdd(1, x0, y0 + s - 2, 2, 2); rbAdd(1, x0 + s - 2, y0 + s - 2, 2, 2)
    rbFlush(vg, 1, { RGBA(P.metal) })
    Rect(vg, x0, y0, 1, 1, P.metalHi)
    -- 绑绳
    local rx = x0 + floor(s * 0.62)
    Rect(vg, rx, y0, 2, s + fh, P.rope)
    Rect(vg, rx + 1, y0, 1, s + fh, P.ropeDark)
    -- 吃水：正面下沿没入水中
    Rect(vg, x0 - 1, y0 + s + fh - 2, s + 2, 3, P.sea, 170)
end

local function DrawBarrel(vg)
    local rr = max(5, floor(0.32 * ppm_))
    local fh = max(5, floor(0.42 * hk_))
    local ry = max(3, floor(rr * 0.55))
    -- 桶身（正面）
    Ell(vg, 0, 0, rr + 1, ry + 1, P.outline)
    Ell(vg, 0, 0, rr, ry, P.woodDark)
    Rect(vg, -rr - 1, -fh, rr * 2 + 2, fh + 1, P.outline)
    Rect(vg, -rr, -fh, rr * 2, fh, P.wood)
    Rect(vg, -rr, -fh, 2, fh, P.woodHi)
    Rect(vg, rr - 3, -fh, 3, fh, P.woodDark)
    for x = -rr + 4, rr - 4, 4 do Rect(vg, x, -fh, 1, fh, P.woodDark, 140) end
    Rect(vg, -rr, -fh + 2, rr * 2, 1, P.metalDark)
    Rect(vg, -rr, -fh + 3, rr * 2, 1, P.metal)
    Rect(vg, -rr, -3, rr * 2, 1, P.metalDark)
    -- 桶盖（顶面）
    Ell(vg, 0, -fh, rr + 1, ry + 1, P.outline)
    Ell(vg, 0, -fh, rr, ry, P.metalDark)
    Ell(vg, 0, -fh, rr - 1, ry - 1, P.woodHi)
    Rect(vg, -rr + 2, -fh - 1, rr * 2 - 4, 1, P.wood)
    Rect(vg, -rr + 3, -fh + 1, rr * 2 - 6, 1, P.wood)
    Rect(vg, 2, -fh - 1, 2, 1, P.outline)
    -- 吃水
    Rect(vg, -rr - 1, -2, rr * 2 + 2, ry + 3, P.sea, 160)
end

local NUTS = { { -0.18, 0.04, true }, { 0.17, 0.1, false }, { 0.0, -0.17, false } }

local function DrawCoconuts(vg)
    local r = max(3, floor(0.16 * ppm_))
    for i = 1, #NUTS do
        local n = NUTS[i]
        local x, y = floor(n[1] * ppm_), floor(n[2] * ppm_)
        local body = n[3] and P.husk or P.coconut
        local hi = n[3] and P.huskHi or P.coconutHi
        Ell(vg, x, y, r + 1, r + 1, P.outline)
        Ell(vg, x, y, r, r, body)
        Rect(vg, x + 1, y + r - 2, r - 1, 1, P.outline, 90)
        Rect(vg, x - r + 1, y - r + 1, 2, 2, hi)
        Rect(vg, x - r + 1, y - r + 1, 1, 1, P.foam, 160)
        if not n[3] then
            Rect(vg, x - 1, y - 1, 1, 1, P.outline)
            Rect(vg, x + 1, y - 1, 1, 1, P.outline)
        end
    end
end

local function DrawLeaves(vg)
    local len = floor(1.3 * ppm_)
    local hl = floor(len / 2)
    local step = max(3, floor(len / 10))
    for pass = 1, 2 do
        local o = (pass == 1) and 1 or 0
        nvgBeginPath(vg)
        for j = 0, 8 do
            local x = -hl + 3 + j * step
            local l = 7 - abs(j - 4)
            for side = -1, 1, 2 do
                nvgMoveTo(vg, x + o, o)
                nvgLineTo(vg, x - 3 + o, side * l + o)
                nvgLineTo(vg, x - 1 + o, side * l + o)
                nvgLineTo(vg, x + 2 + o, side + o)
                nvgClosePath(vg)
            end
        end
        nvgFillColor(vg, RGBA((pass == 1) and P.leafDark or P.leafGreen))
        nvgFill(vg)
    end
    Rect(vg, -hl, -1, len, 2, P.outline)
    Rect(vg, -hl, -1, len, 1, P.palmTrunk)
end

local function DrawDebris(vg)
    -- 第一遍：所有漂流物的投影 / 白沫（都在水面，统一合批）
    rbReset(3)
    local shown = 0
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active then
            local sx, sy = World.ToScreen(s.x, s.y)
            local fr = (FLOAT_R[s.type] or 0.7) * ppm_ * s.scale
            if OnScreen(sx, sy, fr * 2) then
                local n = max(10, floor(fr * 1.1))
                for j = 0, n - 1 do
                    local a = j / n * TAU
                    local fl = (t_ * 2.2 + Hash(j, i, 101) * 4) % 1
                    if fl < 0.75 then
                        rbAdd((fl < 0.3) and 1 or 2, sx + cos(a) * (fr + 1), sy + sin(a) * (fr * 0.7 + 1), (j % 3 == 0) and 2 or 1, 1)
                    end
                end
                rbAdd(3, sx - fr * 0.6 + 3, sy + fr * 0.35, floor(fr * 1.4), 3)
            end
        end
    end
    rbFlush(vg, 3, { RGBA(P.foam, 230), RGBA(P.foam, 120), RGBA(P.shadow, 70) })
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active then
            local sx, sy = World.ToScreen(s.x, s.y)
            local fr = (FLOAT_R[s.type] or 0.7) * ppm_ * s.scale
            if OnScreen(sx, sy, fr * 2) then
                shown = shown + 1
                -- 外扩水纹：断续像素点
                local k = (t_ * 0.45 + s.phase) % 1
                local rr = fr + 3 + k * 7
                local m = max(12, floor(rr * 0.9))
                nvgBeginPath(vg)
                for j = 0, m - 1, 2 do
                    local a = j / m * TAU + s.phase
                    nvgRect(vg, floor(sx + cos(a) * rr), floor(sy + sin(a) * rr * 0.7), 1, 1)
                end
                nvgFillColor(vg, RGBA(P.foam, 130 * (1 - k)))
                nvgFill(vg)
                local bob = floor(sin(t_ * 1.7 + s.phase) * 1.2 + 0.5)
                local ph = s.phase / TAU
                nvgSave(vg)
                nvgTranslate(vg, sx, sy + bob)
                if s.scale < 0.999 then nvgScale(vg, s.scale, s.scale) end
                local tp = s.type
                if tp == "crate" then
                    DrawCrate(vg)
                elseif tp == "plank" then
                    nvgRotate(vg, s.rot)
                    DrawPlank(vg, ph)
                elseif tp == "barrel" then
                    DrawBarrel(vg)
                elseif tp == "coconut" then
                    DrawCoconuts(vg)
                elseif tp == "bottle" or tp == "message" then
                    local c = (tp == "message") and P.gold or P.glass
                    Rect(vg, -4, -3, 8, 5, P.outline)
                    Rect(vg, -3, -2, 6, 3, c)
                    Rect(vg, 3, -1, 2, 2, P.wood)
                    if tp == "message" and floor(t_ * 4) % 2 == 0 then
                        Rect(vg, -1, -2, 2, 1, P.foam)
                    end
                elseif tp == "supply" then
                    DrawCrate(vg)
                    Rect(vg, -4, -6, 8, 2, P.stripe)
                elseif tp == "seeds" then
                    Ell(vg, 0, 0, 5, 4, P.outline)
                    Ell(vg, 0, 0, 4, 3, P.canvasShade)
                    Rect(vg, -1, -4, 3, 2, P.leafGreen)
                else
                    nvgRotate(vg, s.rot)
                    DrawLeaves(vg)
                end
                nvgRestore(vg)
            end
        end
    end
    WR.drawCount = shown
end

-- ===========================================================================
-- 8. 主角 / 小猫（像素精灵 + 按姿势叠加手臂）
-- ===========================================================================
--- 返回绳子起点（手）的画布坐标
local function DrawHeroine(vg, cx, by, view, dir, pose)
    local flip = dir < 0
    -- 脚下投影
    Rect(vg, cx - 6, by - 1, 14, 2, P.bambooSide, 120)
    local bw, bh = Sprites.Size("girl_front")
    local x0, y0 = cx - floor(bw / 2), by - bh
    -- 呼吸：站立时每 2 秒整体下沉 1px（脚不动 → 只把上半身往下压一行，用整体下移近似）
    local breathe = (pose == "idle" and (t_ * 0.8) % 2 < 1) and 1 or 0
    local body = (view == "back") and "girl_back" or "girl_front"
    Sprites.Draw(vg, body, x0, y0 + breathe, flip)
    y0 = y0 + breathe
    -- 帽带飘带（帽子右后方）
    local rb = ((t_ * 3) % 2 < 1) and "ribbon_a" or "ribbon_b"
    if flip then
        Sprites.Draw(vg, rb, x0 - 2, y0 + 6, true)
    else
        Sprites.Draw(vg, rb, x0 + bw - 2, y0 + 6, false)
    end
    -- 手臂：左右各一，抛钩时朝向一侧举起
    local lx, rx = x0 - 1, x0 + bw - 3
    local hx, hy
    if pose == "throw" then
        if flip then
            Sprites.Draw(vg, "arm_up", lx, y0 + 11, false)
            Sprites.Draw(vg, "arm_down", rx, y0 + 16, true)
            hx, hy = lx + 2, y0 + 12
        else
            Sprites.Draw(vg, "arm_down", lx, y0 + 16, false)
            Sprites.Draw(vg, "arm_up", rx, y0 + 11, true)
            hx, hy = rx + 2, y0 + 12
        end
    elseif pose == "pull" then
        local tug = ((t_ * 8) % 2 < 1) and 1 or 0
        Sprites.Draw(vg, "arm_pull", lx, y0 + 16 + tug, false)
        Sprites.Draw(vg, "arm_pull", rx - 2, y0 + 16 + tug, true)
        hx, hy = flip and (lx + 4) or (rx + 1), y0 + 19 + tug
    else
        Sprites.Draw(vg, "arm_down", lx, y0 + 16, false)
        Sprites.Draw(vg, "arm_down", rx, y0 + 16, true)
        hx, hy = rx + 2, y0 + 21
    end

    -- 角色冷热/不适/回血 Pixelfx 动画特效 + 低血脚底红圈 + 优先告警气泡
    local eff = State.GetEffects()
    if eff.lowHp then
        local rp = 0.5 + 0.5 * sin(t_ * 8.0)
        nvgBeginPath(vg)
        nvgCircle(vg, cx, by - 1, 11)
        nvgStrokeColor(vg, nvgRGBA(244, 48, 52, floor(110 + 110 * rp)))
        nvgStrokeWidth(vg, 1.8)
        nvgStroke(vg)
    end
    if eff.hot then
        UIKit.DrawSpriteFrame(vg, "vfx_hot", t_, cx - 22, y0 - 4, 44, 48, 0.85)
    elseif eff.cold then
        UIKit.DrawSpriteFrame(vg, "vfx_cold", t_, cx - 22, y0 - 2, 44, 40, 0.85)
    elseif eff.sick then
        UIKit.DrawSpriteFrame(vg, "vfx_sick", t_, cx - 22, y0 - 2, 44, 40, 0.85)
    end
    if eff.lowHp then
        DrawPixelBubble(vg, cx, y0 - 11, "heart", true, t_)
    elseif eff.sick then
        DrawPixelBubble(vg, cx, y0 - 11, "status_sick", true, t_)
    elseif eff.thirsty then
        DrawPixelBubble(vg, cx, y0 - 11, "drop", true, t_)
    elseif eff.hungry then
        DrawPixelBubble(vg, cx, y0 - 11, "food", true, t_)
    elseif eff.hot then
        DrawPixelBubble(vg, cx, y0 - 11, "status_hot", true, t_)
    elseif eff.cold then
        DrawPixelBubble(vg, cx, y0 - 11, "status_cold", true, t_)
    elseif eff.soaked then
        DrawPixelBubble(vg, cx, y0 - 6, "status_wet", false, t_)
    end
    if (WR.healVfxUntil or 0) > t_ then
        local elapsed = 1.9 - (WR.healVfxUntil - t_)
        UIKit.DrawSpriteFrame(vg, "vfx_heal", elapsed, cx - 24, y0 - 16, 48, 62, 0.95)
    end
    return hx, hy
end

local function DrawCat(vg, cx, by)
    Rect(vg, cx - 6, by - 1, 14, 2, P.bambooSide, 110)
    -- 尾巴：在身后左右轻摆
    local sw = floor(sin(t_ * 1.6) * 2 + 0.5)
    local tx, ty = cx + 5, by - 3
    rbReset(3)
    rbAdd(1, tx, ty - 1, 4, 4)
    rbAdd(1, tx + 2, ty - 5, 3, 5)
    rbAdd(1, tx + 2 + sw, ty - 8, 3, 4)
    rbAdd(2, tx + 1, ty, 3, 2)
    rbAdd(2, tx + 3, ty - 4, 1, 4)
    rbAdd(2, tx + 3 + sw, ty - 7, 1, 3)
    rbAdd(3, tx + 3, ty - 2, 1, 1)
    rbAdd(3, tx + 3 + sw, ty - 6, 1, 1)
    rbFlush(vg, 3, { RGBA(P.outline), RGBA(P.cat), RGBA(P.catStripe) })
    local blink = ((t_ * 0.35) % 1) < 0.05
    Sprites.DrawFeet(vg, blink and "cat_blink" or "cat", cx, by, false)
    -- 打盹的 z 或猫咪警戒/投喂像素气泡
    if State.data and State.data.cat and State.data.cat.alert then
        DrawPixelBubble(vg, cx, by - 19, "spear")
    elseif (WR.catBubble.untilT or 0) > t_ and WR.catBubble.kind then
        DrawPixelBubble(vg, cx, by - 19, WR.catBubble.kind)
    else
        local zk = (t_ * 0.4) % 1
        if zk < 0.8 then
            local zx, zy = cx - 5 - floor(zk * 4), by - 16 - floor(zk * 10)
            local a = 230 * (1 - zk / 0.8)
            rbReset(1)
            rbAdd(1, zx, zy, 3, 1)
            rbAdd(1, zx + 1, zy + 1, 1, 1)
            rbAdd(1, zx, zy + 2, 3, 1)
            rbFlush(vg, 1, { RGBA(P.foam, a) })
        end
    end
end

-- ===========================================================================
-- 9. 木筏：竹排 + 横梁绑绳 + 帆 + 甲板物件
-- ===========================================================================
local LOG_VAR = { 1, -2, 0, 2, -1, 1, -2, 0, 2, -1, 1 }
local NODE_F = { 0.2, 0.47, 0.76 }

local function DrawSail(vg, mx, my)
    local H = floor(2.5 * hk_)
    local top = my - H
    local sw = floor(1.05 * ppm_)
    local sh = floor(1.4 * hk_)
    local sy0 = top + 4
    local wind = 1.6 + sin(t_ * 0.9) * 0.6
    -- 桅杆和帆在甲板上的投影（落右下）
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx + 1, my)
    nvgLineTo(vg, mx + floor(H * 0.5), my + floor(H * 0.32))
    nvgLineTo(vg, mx + floor(H * 0.5) + 3, my + floor(H * 0.32))
    nvgLineTo(vg, mx + 3, my)
    nvgClosePath(vg)
    nvgFillColor(vg, RGBA(P.bambooSide, 110))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx - floor(sw / 2) + 8, my + 2)
    nvgLineTo(vg, mx + floor(sw / 2) + 8, my + 2)
    nvgLineTo(vg, mx + floor(sw / 2) + 20, my + 12)
    nvgLineTo(vg, mx - floor(sw / 2) + 18, my + 12)
    nvgClosePath(vg)
    nvgFillColor(vg, RGBA(P.bambooSide, 70))
    nvgFill(vg)
    -- 桅杆
    Rect(vg, mx - 2, top - 3, 4, H + 3, P.outline)
    Rect(vg, mx - 1, top - 2, 2, H + 1, P.wood)
    Rect(vg, mx - 1, top - 2, 1, H + 1, P.woodHi)
    -- 帆：逐行像素扫描（左亮右暗、两道红条纹、一块补丁、右缘随风鼓起）
    rbReset(6)
    local xl0 = mx - floor(sw / 2)
    local s1, s2 = floor(sh * 0.28), floor(sh * 0.62)
    for row = 0, sh - 1 do
        local k = row / sh
        local bul = floor(sin(k * pi) * wind + 0.5)
        local sway = floor(sin(t_ * 1.3 + k * 2.2) * k * 1.4 + 0.5)
        local xl = xl0 + sway + floor(k * 2)
        local xr = xl0 + sw + sway + bul
        local y = sy0 + row
        rbAdd(1, xl - 1, y, xr - xl + 2, 1)
        local stripe = (row >= s1 and row < s1 + 2) or (row >= s2 and row < s2 + 2)
        rbAdd(stripe and 4 or 2, xl, y, xr - xl, 1)
        rbAdd(stripe and 5 or 3, xr - 3 - bul, y, 3 + bul, 1)
        if not stripe and row > 1 then rbAdd(6, xl, y, 1, 1) end
    end
    local sway = floor(sin(t_ * 1.3 + 2.2) * 1.4 + 0.5)
    rbAdd(1, xl0 + sway + 1, sy0 + sh, sw + 1, 1)
    -- 补丁 + 针脚
    local px, py = xl0 + 5, sy0 + floor(sh * 0.4)
    rbAdd(3, px, py, 6, 5)
    rbAdd(1, px, py, 1, 1); rbAdd(1, px + 2, py, 1, 1); rbAdd(1, px + 4, py, 1, 1)
    rbAdd(1, px, py + 4, 1, 1); rbAdd(1, px + 3, py + 4, 1, 1); rbAdd(1, px + 5, py + 4, 1, 1)
    rbFlush(vg, 6, {
        RGBA(P.outline), RGBA(P.canvas), RGBA(P.canvasShade),
        RGBA(P.stripe), RGBA(STRIPE_DARK), RGBA(P.foam),
    })
    -- 横桁
    Rect(vg, xl0 - 3, sy0 - 3, sw + 7, 4, P.outline)
    Rect(vg, xl0 - 2, sy0 - 2, sw + 5, 2, P.wood)
    Rect(vg, xl0 - 2, sy0 - 2, sw + 5, 1, P.woodHi)
    -- 桅顶小旗
    local fw = floor(sin(t_ * 6) + 0.5)
    Rect(vg, mx + 2, top - 3, 6, 1, P.stripe)
    Rect(vg, mx + 2, top - 2, 5 + fw, 1, P.stripe)
    Rect(vg, mx + 2, top - 1, 3, 1, STRIPE_DARK)
end

local function DrawDeckCrate(vg, x, y)
    local s = floor(0.62 * ppm_)
    local fh = max(4, floor(0.42 * hk_))
    local x0, y0 = x - floor(s / 2), y - floor(s / 2) - fh
    Rect(vg, x0 + 2, y0 + fh + 2, s + 2, s, P.bambooSide, 110)
    Rect(vg, x0 - 1, y0 - 1, s + 2, s + fh + 2, P.outline)
    Rect(vg, x0, y0 + s, s, fh, P.woodDark)
    Rect(vg, x0, y0 + s, s, 1, P.outline)
    Rect(vg, x0 + floor(s / 2), y0 + s, 1, fh, P.outline, 140)
    Rect(vg, x0, y0, s, s, P.wood)
    Rect(vg, x0, y0, s, 1, P.woodHi)
    Rect(vg, x0, y0, 1, s, P.woodHi)
    -- 斜撑（X 形板条）
    rbReset(1)
    for i = 1, s - 2 do
        rbAdd(1, x0 + i, y0 + i, 1, 1)
        rbAdd(1, x0 + s - 1 - i, y0 + i, 1, 1)
    end
    rbFlush(vg, 1, { RGBA(P.woodDark) })
    -- 盖着的帆布小包
    Rect(vg, x0 + 3, y0 - 3, s - 6, 5, P.outline)
    Rect(vg, x0 + 4, y0 - 2, s - 8, 3, P.canvasShade)
    Rect(vg, x0 + 4, y0 - 2, s - 8, 1, P.canvas)
    Rect(vg, x + 1, y0 - 3, 1, 5, P.ropeDark)
end

--- 水桶（接雨 / 净水）
local function DrawBucket(vg, x, y)
    local r = max(4, floor(0.22 * ppm_))
    local fh = max(4, floor(0.3 * hk_))
    local ry = max(2, floor(r * 0.6))
    Ell(vg, x + 3, y + 2, r + 1, ry, P.bambooSide, 110)
    Ell(vg, x, y, r + 1, ry + 1, P.outline)
    Ell(vg, x, y, r, ry, P.woodDark)
    Rect(vg, x - r - 1, y - fh, r * 2 + 2, fh + 1, P.outline)
    Rect(vg, x - r, y - fh, r * 2, fh, P.wood)
    Rect(vg, x - r, y - fh, 1, fh, P.woodHi)
    Rect(vg, x + r - 2, y - fh, 2, fh, P.woodDark)
    Rect(vg, x - r, y - fh + 2, r * 2, 1, P.metalDark)
    Ell(vg, x, y - fh, r + 1, ry + 1, P.outline)
    Ell(vg, x, y - fh, r, ry, P.woodDark)
    Ell(vg, x, y - fh + 1, r - 1, ry - 1, P.seaLight)
    Rect(vg, x - 2, y - fh, 2, 1, P.foam, (sin(t_ * 2) > 0) and 230 or 120)
end

--- 发芽的小花盆（后期种植玩法的伏笔）
local function DrawSprout(vg, x, y)
    Rect(vg, x - 4, y - 5, 9, 6, P.outline)
    Rect(vg, x - 3, y - 4, 7, 4, P.coral)
    Rect(vg, x - 3, y - 1, 7, 1, Mix(P.coral, P.outline, 0.35))
    Rect(vg, x - 3, y - 4, 7, 1, P.coconut)
    local sw = floor(sin(t_ * 1.5) * 0.8 + 0.5)
    Rect(vg, x, y - 9, 1, 5, P.leafDark)
    Rect(vg, x - 3 + sw, y - 10, 3, 2, P.leafGreen)
    Rect(vg, x + 1 + sw, y - 11, 3, 2, P.leafGreen)
    Rect(vg, x + 2 + sw, y - 11, 1, 1, P.grassHi)
end

local function DrawRopeCoil(vg, x, y)
    local r = max(4, floor(0.24 * ppm_))
    local ry = floor(r * 0.7)
    Ell(vg, x + 1, y + 1, r + 1, ry + 1, P.outline)
    Ell(vg, x, y, r, ry, P.rope)
    StrokeEll(vg, x, y, r - 2, ry - 2, P.ropeDark, 255)
    Ell(vg, x, y, 1, 1, P.bambooSide)
    Rect(vg, x - r + 1, y - 1, 2, 1, P.foam, 140)
end

local VEHICLE_SPECS = {
    [2] = { w = 4.0,  aspect = 140 / 73,  yBias = 0.75, wakeR = 1.15 },
    [3] = { w = 4.7,  aspect = 160 / 84,  yBias = 0.65, wakeR = 1.28 },
    [4] = { w = 5.6,  aspect = 168 / 113, yBias = 0.50, wakeR = 1.40 },
    [5] = { w = 6.6,  aspect = 184 / 124, yBias = 0.45, wakeR = 1.55 },
    [6] = { w = 8.4,  aspect = 333 / 152, yBias = 0.25, wakeR = 1.75, catX = -0.80, catY = -4.25 },
    [7] = { w = 10.8, aspect = 399 / 188, yBias = 0.20, wakeR = 2.00, catX = -0.95, catY = -6.45 },
    [8] = { w = 13.6, aspect = 552 / 224, yBias = 0.10, wakeR = 2.30, catX = -1.10, catY = -9.75 },
}

local CUTAWAY_DECK_SPRITES = {
    [1] = "deck_1f_main",
    [2] = "deck_2f_cabin",
    [3] = "deck_3f_pool",
}

local DrawBuiltFacilitiesForDeck

local function GetVesselRect(vTier, sx, sy, bob)
    local sp = VEHICLE_SPECS[vTier]
    local hw = floor(sp.w * ppm_ + 0.5)
    local hl = floor(hw * sp.aspect + 0.5)
    local yTop = sy + bob - floor(hl * 0.5) - floor(sp.yBias * ppm_)
    local xLeft = sx - floor(hw * 0.5)
    return xLeft, yTop, hw, hl
end

local function DrawDeckEffects(vg, d, sx, yTop, hw, hl)
    if d == 3 then
        for sIdx = 0, 4 do
            local gx = sx + floor(sin(t_ * 2.4 + sIdx * 1.9) * hw * 0.10)
            local gy = yTop + floor(hl * (0.28 + (sIdx % 3) * 0.05))
            if floor(t_ * 4 + sIdx) % 2 == 0 then
                Rect(vg, gx, gy, 2, 1, P.foam, 210)
            end
        end
    elseif d == 2 then
        local nightK = DayNight.NightFactor and DayNight.NightFactor() or 0
        local ga = floor(70 + nightK * 95)
        for _, fy in ipairs({ 0.28, 0.48, 0.68 }) do
            Glow(vg, sx - floor(hw * 0.30), yTop + floor(hl * fy), 2, 14, P.gold, ga)
            Glow(vg, sx + floor(hw * 0.30), yTop + floor(hl * fy), 2, 14, P.gold, ga)
        end
    end
end

local function OnRaftOrDeck(wx, wy)
    if World.mode ~= "ocean" then return false end
    local r = World.raft
    local lx, ly = wx - r.x, wy - r.y
    local gs = Config.Raft.gridSize
    local gx, gy = floor(lx / gs + 0.5), floor(ly / gs + 0.5)
    if Build.HasTile(gx, gy) then return true end
    local vTier = math.max(1, math.min(#Config.Vehicles, (State.data and State.data.raft and State.data.raft.vehicle) or 1))
    if vTier >= 2 then
        local sp = VEHICLE_SPECS[vTier]
        if sp then
            local hrX = sp.w * 0.46
            local hrY = sp.w * sp.aspect * 0.46
            local dy = ly - sp.yBias
            if (lx * lx) / (hrX * hrX) + (dy * dy) / (hrY * hrY) <= 1.0 then return true end
        end
    end
    return false
end

local function DrawSteamPlume(vg, sx, topY, seedOff, boosted)
    local hMax = boosted and 30 or 22
    local rBase = boosted and 5.0 or 4.2
    for p = 0, 3 do
        local prog = (t_ * (boosted and 1.1 or 0.85) + p * 0.25 + seedOff) % 1
        local px = sx + sin(t_ * 2.1 + p * 1.7 + seedOff * 5) * (2 + prog * 5)
        local py = topY - floor(prog * hMax)
        local r = max(2, floor(rBase - prog * 1.8))
        Ell(vg, px, py, r, r, P.foam, floor((boosted and 220 or 195) * (1 - prog)))
    end
end

local function DrawUpgradedVessel(vg, vTier, sx, sy, bob)
    local xLeft, yTop, hw, hl = GetVesselRect(vTier, sx, sy, bob)

    -- 随船体比例放大的海面投影、扩散水纹与高阶游轮船尾白浪尾迹
    Ell(vg, sx + 3, sy + 5, floor(hw * 0.46), floor(hl * 0.44), P.shadow, 95)
    rbReset(2)
    for j = 0, 1 do
        local k = (t_ * 0.35 + j * 0.5) % 1
        local ex, ey = hw * 0.48 + 5 + k * 14, hl * 0.45 + 5 + k * 14
        local m = floor((ex + ey) * 0.72)
        local bk = (k < 0.5) and 1 or 2
        for i = 0, m - 1 do
            if Hash(i, j, 121 + vTier) < 0.40 then
                local a = i / m * TAU
                rbAdd(bk, sx + cos(a) * ex, sy + floor(bob * 0.5) + sin(a) * ey, 2, 1)
            end
        end
    end
    rbFlush(vg, 2, { RGBA(P.foam, 120), RGBA(P.foam, 55) })

    if vTier >= 6 then
        local sternY = yTop + floor(hl * 0.96)
        for wi = 0, 5 do
            local prog = (t_ * 0.75 + wi * 0.16) % 1
            local spread = floor(hw * (0.28 + prog * 0.22))
            local wy = sternY + floor(prog * (16 + vTier * 2))
            local a = floor(150 * (1 - prog))
            Ell(vg, sx - floor(spread * 0.38), wy, floor(spread * 0.35), 3 + prog * 3, P.foam, a)
            Ell(vg, sx + floor(spread * 0.38), wy, floor(spread * 0.35), 3 + prog * 3, P.foam, a)
        end
    end

    local maxD = State.MaxDecks()
    local curD = State.ActiveDeck()
    local isCutaway = (maxD >= 2 and curD < maxD and CUTAWAY_DECK_SPRITES[curD] ~= nil)

    nvgGlobalAlpha(vg, 1)
    if isCutaway then
        -- 剖面堆叠渲染：自 1F 逐层向上实景绘制至当前层 curD（下层略向下错位显现船体叠层）
        for d = 1, curD do
            local yOff = (curD - d) * 3
            local sprKey = CUTAWAY_DECK_SPRITES[d] or ("vehicle_" .. vTier)
            local okDeck = UIKit.Draw(vg, sprKey, xLeft, yTop + yOff, hw, hl, 1)
            if not okDeck then
                Rect(vg, xLeft + 4, yTop + yOff + 6, hw - 8, hl - 12, P.outline)
                Rect(vg, xLeft + 5, yTop + yOff + 7, hw - 10, hl - 14, P.wood)
            end
            if d < curD then
                DrawBuiltFacilitiesForDeck(vg, d, 1, yOff, false)
            else
                DrawDeckEffects(vg, curD, sx, yTop, hw, hl)
            end
        end
        if Build.mode.active then
            local rx, ry = Build.DeckBounds(curD)
            for gy = -ry, ry do
                for gx = -rx, rx do
                    local lx, ly = Build.GridToLocal(gx, gy)
                    local px, py = World.ToScreen(World.raft.x + lx, World.raft.y + ly)
                    Rect(vg, px - 1, py + bob - 1, 3, 3, P.gold, 150)
                end
            end
        end
        return
    end

    if maxD >= 2 then
        for d = 1, maxD - 1 do
            DrawBuiltFacilitiesForDeck(vg, d, 1, (maxD - d) * 2, false)
        end
    end
    nvgGlobalAlpha(vg, 1)
    local ok = UIKit.Draw(vg, "vehicle_" .. vTier, xLeft, yTop, hw, hl, 1)
    if not ok then
        Rect(vg, xLeft + 2, yTop + 4, hw - 4, hl - 8, P.outline)
        Rect(vg, xLeft + 3, yTop + 5, hw - 6, hl - 10, (vTier >= 4) and OLD_WOOD or P.wood)
    end

    -- 等级专属活体氛围动效（蒸汽烟囱 / 泳池波光 / 甲板暖灯光晕）
    local steamBoost = (State.data.raft.fuel or 0) > 0
    if vTier == 4 then
        DrawSteamPlume(vg, sx, yTop + floor(hl * 0.10), 0, steamBoost)
        if World.raft.speed > 0.4 then
            for _, side in ipairs({ -1, 1 }) do
                local wx = sx + side * floor(hw * 0.44)
                local wy = sy + bob + floor(sin(t_ * 8 + side) * 2)
                Rect(vg, wx - 2, wy - 3, 4, 6, P.foam, 190)
            end
        end
    elseif vTier == 5 then
        local nightK = DayNight.NightFactor and DayNight.NightFactor() or 0
        local ga = floor(75 + nightK * 110)
        for _, off in ipairs({ { -0.36, -0.10 }, { 0.36, -0.10 }, { -0.38, 0.16 }, { 0.38, 0.16 }, { 0, -0.22 } }) do
            Glow(vg, sx + floor(hw * off[1]), sy + bob + floor(hl * off[2]), 2, 16, P.gold, ga)
        end
    elseif vTier == 6 then
        local nightK = DayNight.NightFactor and DayNight.NightFactor() or 0
        Glow(vg, sx, yTop + floor(hl * 0.56), 3, 22, P.gold, floor(70 + nightK * 100))
    elseif vTier == 7 then
        DrawSteamPlume(vg, sx, yTop + floor(hl * 0.14), 0.1, steamBoost)
        local nightK = DayNight.NightFactor and DayNight.NightFactor() or 0
        local ga = floor(65 + nightK * 105)
        Glow(vg, sx - floor(hw * 0.24), yTop + floor(hl * 0.52), 2, 16, P.gold, ga)
        Glow(vg, sx + floor(hw * 0.24), yTop + floor(hl * 0.52), 2, 16, P.gold, ga)
    elseif vTier == 8 then
        -- 4F 标志性双烟囱实时白烟 + 3F 泳池闪光 + 环廊暖金串灯
        DrawSteamPlume(vg, sx - floor(hw * 0.08), yTop + floor(hl * 0.16), 0.0, steamBoost)
        DrawSteamPlume(vg, sx + floor(hw * 0.08), yTop + floor(hl * 0.16), 0.45, steamBoost)
        for pi = 0, 3 do
            if floor(t_ * 4 + pi) % 2 == 0 then
                local gx = sx + floor(sin(t_ * 2.1 + pi * 1.6) * hw * 0.08)
                local gy = yTop + floor(hl * (0.34 + (pi % 2) * 0.04))
                Rect(vg, gx, gy, 2, 1, P.foam, 220)
            end
        end
        local nightK = DayNight.NightFactor and DayNight.NightFactor() or 0
        local ga = floor(60 + nightK * 115)
        for _, fy in ipairs({ 0.32, 0.50, 0.72 }) do
            Glow(vg, sx - floor(hw * 0.36), yTop + floor(hl * fy), 2, 16, P.gold, ga)
            Glow(vg, sx + floor(hw * 0.36), yTop + floor(hl * fy), 2, 16, P.gold, ga)
        end
    end
end

local function DrawRaft(vg)
    local vTier = math.max(1, math.min(#Config.Vehicles, State.data.raft.vehicle or 1))
    local r = World.raft
    local bob = RaftBob()
    local sx, sy = World.ToScreen(r.x, r.y)
    local side = max(2, floor(0.14 * hk_ + 0.5))

    if vTier == 1 then
        local R = Config.Raft
        local n = R.logCount
        local lw = max(6, floor(R.logWidth * ppm_ + 0.5))
        local W = n * lw
        local L = floor(R.logLength * ppm_ + 0.5)
        local x0 = sx - floor(W / 2)
        local yN, yS = sy - floor(L / 2), sy + floor(L / 2)
        -- 投影
        Rect(vg, x0 + 3, yN + 5, W + 1, L + side, P.shadow, 95)
        -- 外扩水纹（椭圆上断续的像素点，越远越淡）
        rbReset(2)
        local cyR = (yN + yS + side) * 0.5
        for j = 0, 1 do
            local k = (t_ * 0.35 + j * 0.5) % 1
            local ex, ey = W * 0.62 + 6 + k * 16, (L + side) * 0.62 + 6 + k * 16
            local m = floor((ex + ey) * 1.1)
            local bk = (k < 0.5) and 1 or 2
            for i = 0, m - 1 do
                if Hash(i, j, 121) < 0.45 then
                    local a = i / m * TAU
                    rbAdd(bk, sx + cos(a) * ex, cyR + sin(a) * ey, 2, 1)
                end
            end
        end
        rbFlush(vg, 2, { RGBA(P.foam, 110), RGBA(P.foam, 50) })
        rbReset(2)
        local per = 2 * (W + L)
        for i = 0, per - 1, 2 do
            local fl = (t_ * 1.8 + Hash(i, 3, 111) * 3) % 1
            if fl < 0.8 then
                local x, y
                local o = floor(fl * 2)
                if i < W then x, y = x0 + i, yN - 3 - o
                elseif i < W + L then x, y = x0 + W + 2 + o, yN + (i - W)
                elseif i < 2 * W + L then x, y = x0 + W - (i - W - L), yS + side + 2 + o
                else x, y = x0 - 2 - o, yS - (i - 2 * W - L) end
                rbAdd((fl < 0.4) and 1 or 2, x, y + bob, (i % 6 == 0) and 2 or 1, 1)
            end
        end
        rbFlush(vg, 2, { RGBA(P.foam, 235), RGBA(P.foam, 120) })

        sy = sy + bob
        yN, yS = yN + bob, yS + bob
        -- 竹子（分桶：描边 → 侧面 → 截面 → 竹身 → 亮线/暗线 → 竹节）
        rbReset(8)
        for i = 0, n - 1 do
            local x = x0 + i * lw
            local yt = yN - LOG_VAR[i % #LOG_VAR + 1]
            local yb = yS + LOG_VAR[(i + 4) % #LOG_VAR + 1]
            rbAdd(1, x + 1, yt, lw - 1, 1)
            rbAdd(1, x, yt + 1, lw + 1, yb - yt + side)
            rbAdd(2, x + 1, yb, lw - 1, side)                 -- 侧面（厚度）
            rbAdd(3, x + 2, yb, lw - 3, side - 1)             -- 截面亮圈
            rbAdd(2, x + 3, yb, max(1, lw - 5), 1)            -- 截面空心
            rbAdd(4, x + 2, yt + 1, lw - 3, 1)
            rbAdd(4, x + 1, yt + 2, lw - 1, yb - yt - 2)      -- 竹身
            rbAdd(5, x + 2, yt + 2, 1, yb - yt - 3)           -- 左上亮线
            rbAdd(6, x + lw - 2, yt + 2, 1, yb - yt - 3)      -- 右侧暗线
            for j = 1, #NODE_F do
                local f = NODE_F[j] + ((i * 7 + j * 3) % 5 - 2) * 0.025
                local yy = yt + floor((yb - yt) * f)
                rbAdd(7, x + 1, yy, lw - 1, 1)
                rbAdd(8, x + 1, yy + 1, lw - 1, 1)
            end
        end
        rbFlush(vg, 8, {
            RGBA(P.outline), RGBA(P.bambooSide), RGBA(P.bambooHi), RGBA(P.bamboo),
            RGBA(P.bambooHi), RGBA(P.bambooDark), RGBA(P.bambooDark), RGBA(P.bambooHi, 200),
        })
        -- 横梁 + 绑绳
        rbReset(7)
        for _, f in ipairs({ -0.3, 0.3 }) do
            local by = sy + floor(L * f)
            rbAdd(1, x0 - 3, by - 2, W + 7, 6)
            rbAdd(2, x0 - 2, by - 1, W + 5, 1)
            rbAdd(3, x0 - 2, by, W + 5, 2)
            rbAdd(4, x0 - 2, by + 2, W + 5, 1)
            rbAdd(5, x0, by + 4, W + 1, 1)                    -- 梁在竹子上的投影
            for i = 1, n - 1, 2 do
                local x = x0 + i * lw
                rbAdd(1, x - 2, by - 3, 5, 8)
                rbAdd(6, x - 1, by - 2, 3, 6)
                rbAdd(7, x - 1, by - 1, 1, 1)
                rbAdd(7, x, by + 1, 1, 1)
                rbAdd(7, x + 1, by + 3, 1, 1)
            end
        end
        rbFlush(vg, 7, {
            RGBA(P.outline), RGBA(P.woodHi), RGBA(P.wood), RGBA(P.woodDark),
            RGBA(P.bambooSide, 150), RGBA(P.rope), RGBA(P.ropeDark),
        })

        -- 1 级竹筏甲板小件
        local deck = side
        local function PX(mx) return sx + floor(mx * ppm_ + 0.5) end
        local function PY(my) return sy + floor(my * ppm_ + 0.5) - deck end
        DrawSail(vg, PX(-0.95), PY(-1.15))
        DrawDeckCrate(vg, PX(1.0), PY(-1.0))
        DrawSprout(vg, PX(0.1), PY(-1.3))
        DrawBucket(vg, PX(-1.05), PY(-0.05))
    else
        DrawUpgradedVessel(vg, vTier, sx, sy, bob)
        sy = sy + bob
    end

    local deck = side
    local function PX(mx) return sx + floor(mx * ppm_ + 0.5) end
    local function PY(my) return sy + floor(my * ppm_ + 0.5) - deck end
    local h = World.hook
    local pose = (h.state == "throw") and "throw" or ((h.state == "pull") and "pull" or "idle")
    local moving = r.speed > 0.3 or r.throwFace ~= nil
    local fx, fy = cos(r.face), sin(r.face)
    local view = (moving and fy > 0.55) and "back" or "front"
    local dir = (fx < -0.05) and -1 or 1
    local cx, cy = World.GetCharLocalPos()
    local hx, hy = DrawHeroine(vg, PX(cx), PY(-cy), view, dir, pose)
    local sp = VEHICLE_SPECS[vTier]
    if sp and sp.catY and State.ActiveDeck() == State.MaxDecks() then
        DrawCat(vg, PX(sp.catX), PY(-sp.catY))
    else
        DrawCat(vg, PX(-0.72), PY(1.02))
    end
    if vTier == 1 then DrawRopeCoil(vg, PX(1.08), PY(1.22)) end
    WR.handX, WR.handY = hx, hy
end

-- ===========================================================================
-- 9b. 扩建地基（随载具等级自动升级甲板材质与金边围栏）+ 甲板设施 + 建造幽灵网格
-- ===========================================================================
local TILE_PALETTES = {
    [1] = { RGBA(P.outline), RGBA(P.bambooSide), RGBA(P.bamboo),   RGBA(P.bambooDark), RGBA(P.bambooHi), RGBA(P.wood),     RGBA(P.stripe) },
    [2] = { RGBA(P.outline), RGBA(P.woodDark),   RGBA(P.bamboo),   RGBA(P.woodDark),   RGBA(P.woodHi),   RGBA(P.wood),     RGBA(P.stripe) },
    [3] = { RGBA(P.outline), RGBA(P.woodDark),   RGBA(P.wood),     RGBA(P.woodDark),   RGBA(P.woodHi),   RGBA(P.goldDeep), RGBA(P.stripe) },
    [4] = { RGBA(P.outline), RGBA(P.metalDark),  RGBA(OLD_WOOD),   RGBA(OLD_WOOD_DARK),RGBA(OLD_WOOD_HI),RGBA(P.metal),    RGBA(P.stripe) },
    [5] = { RGBA(P.outline), RGBA(P.woodDark),   RGBA(P.goldDeep), RGBA(P.woodDark),   RGBA(P.gold),     RGBA(P.gold),     RGBA(P.stripe) },
    [6] = { RGBA(P.outline), RGBA(P.navyDark),   RGBA(P.woodHi),   RGBA(P.wood),       RGBA(P.canvas),   RGBA(P.gold),     RGBA(P.stripe) },
    [7] = { RGBA(P.outline), RGBA(P.navyDark),   RGBA(P.woodHi),   RGBA(P.wood),       RGBA(P.canvas),   RGBA(P.gold),     RGBA(P.stripe) },
    [8] = { RGBA(P.outline), RGBA(P.navyDark),   RGBA(P.woodHi),   RGBA(P.wood),       RGBA(P.canvas),   RGBA(P.gold),     RGBA(P.stripe) },
}

local function DrawExtraTiles(vg)
    local r = World.raft
    local vTier = math.max(1, math.min(#Config.Vehicles, State.data.raft.vehicle or 1))
    local bob = RaftBob()
    local cell = floor(Config.Raft.gridSize * ppm_ + 0.5)
    local half = floor(cell * 0.5)
    local hasExtra = false
    rbReset(7)
    for _, tile in pairs(State.data.raft.tiles) do
        if not Build.IsCoreTile(tile.gx, tile.gy) then
            hasExtra = true
            local lx, ly = Build.GridToLocal(tile.gx, tile.gy)
            local sx, sy = World.ToScreen(r.x + lx, r.y + ly)
            sy = sy + bob
            local x0, y0 = sx - half, sy - half
            rbAdd(1, x0 - 1, y0 - 1, cell + 2, cell + 4)
            rbAdd(2, x0, y0 + cell, cell, 2)
            rbAdd(3, x0, y0, cell, cell)
            for cx = x0 + 4, x0 + cell - 4, 6 do
                rbAdd(4, cx, y0, 1, cell)
                rbAdd(5, cx + 1, y0, 1, cell)
            end
            rbAdd(6, x0, y0 + 2, cell, 3)
            rbAdd(6, x0, y0 + cell - 5, cell, 3)
            -- 4/5 级豪华船体边缘地基自带外框铆钉/金边护栏与夜灯
            if vTier >= 4 and Build.IsEdgeTile(tile.gx, tile.gy) then
                rbAdd(6, x0, y0, cell, 2)
                rbAdd(6, x0, y0, 2, cell)
                rbAdd(6, x0 + cell - 2, y0, 2, cell)
                if vTier == 5 then
                    rbAdd(5, x0 + 2, y0 + 1, 2, 2)
                end
            end
            if (tile.hp or 100) < 100 then
                local kw = floor((cell - 4) * max(0.1, (tile.hp or 100) / 100))
                rbAdd(7, x0 + 2, y0 + cell - 3, kw, 2)
            end
        end
    end
    if hasExtra then rbFlush(vg, 7, TILE_PALETTES[vTier] or TILE_PALETTES[1]) end
end

local FAC_COLS = {
    RGBA(P.outline), RGBA(P.rockDark), RGBA(P.rock), RGBA(P.flame),
    RGBA(P.wood), RGBA(P.woodHi), RGBA(P.woodDark), RGBA(P.soil), RGBA(P.soilWet),
    RGBA(P.grassHi), RGBA(P.leafGreen), RGBA(P.gold), RGBA(P.metal),
    RGBA(P.canvas), RGBA(P.stripe), RGBA(P.rope), RGBA(P.metalHi),
}

local function AddFacBox(f, sx, sy, s, hs)
    local id = f.id
    if id == "grill" or id == "smelter" or id == "stew_pot" then
        rbAdd(1, sx - hs - 1, sy - hs - 1, s + 2, s + 2)
        rbAdd(2, sx - hs, sy - hs, s, s)
        rbAdd((f.state == "working") and 4 or 3, sx - hs + 2, sy - hs + 2, s - 4, s - 4)
    elseif id == "planter" or id == "greenhouse" then
        rbAdd(1, sx - hs - 1, sy - hs - 1, s + 2, s + 2)
        rbAdd(5, sx - hs, sy - hs, s, s)
        rbAdd(f.watered and 9 or 8, sx - hs + 2, sy - hs + 2, s - 4, s - 4)
        if f.crop then
            local _, st = Facilities.GetCropProgress(f)
            local bi = (st >= 4) and 12 or ((st >= 3) and 10 or 11)
            local sz = st + 1
            rbAdd(bi, sx - sz, sy - sz - 2, sz * 2, sz * 2)
        end
    elseif id == "lantern" then
        rbAdd(1, sx - 2, sy - 10, 4, 10)
        rbAdd(5, sx - 1, sy - 9, 2, 8)
        rbAdd(12, sx - 3, sy - 12, 6, 5)
    elseif id == "workbench" or id == "loom" then
        rbAdd(1, sx - hs - 1, sy - hs, s + 2, s)
        rbAdd(6, sx - hs, sy - hs + 1, s, s - 2)
        rbAdd(13, sx - hs + 2, sy - hs + 3, 4, 3)
    elseif id == "bed" or id == "hammock" then
        rbAdd(1, sx - hs - 1, sy - hs, s + 2, s)
        rbAdd(14, sx - hs, sy - hs + 1, s, s - 2)
        rbAdd(15, sx - hs + 1, sy - hs + 2, s - 2, 4)
    elseif id == "coop" or id == "beehive" then
        rbAdd(1, sx - hs - 1, sy - hs - 2, s + 2, s + 2)
        rbAdd((id == "beehive") and 12 or 5, sx - hs, sy - hs - 1, s, s)
        rbAdd(7, sx - hs - 1, sy - hs - 4, s + 2, 4)
    else
        rbAdd(1, sx - 5, sy - 5, 10, 10)
        rbAdd((id == "parasol") and 15 or 16, sx - 4, sy - 4, 8, 8)
        rbAdd(17, sx - 2, sy - 2, 4, 4)
    end
end

local function DrawFacilitySprite(vg, f, sx, sy)
    local id = f.id
    local s = max(10, floor(0.68 * ppm_))
    local hs = floor(s * 0.5)
    if id == "chest" then
        DrawDeckCrate(vg, sx, sy)
    elseif id == "sail" then
        DrawSail(vg, sx, sy)
    elseif id == "purifier" or id == "rain_catcher" then
        DrawBucket(vg, sx, sy)
        Rect(vg, sx - 5, sy - 11, 10, 2, P.glass)
        if id == "rain_catcher" then Rect(vg, sx - 6, sy - 13, 12, 2, P.metal) end
    else
        if id == "stew_pot" then Ell(vg, sx, sy - 2, 5, 4, P.metalDark) end
        if id == "greenhouse" then Rect(vg, sx - hs, sy - hs - 4, s, 4, P.glass, 165) end
    end
end

local facDrawBuf_ = {}
local function DrawFacilityEffectOverlay(vg, f, sx, sy, s, hs)
    local id = f.id
    if f.state == "working" then
        if id == "grill" or id == "smelter" or id == "stew_pot" then
            local fl = 0.7 + 0.3 * sin(t_ * 14 + f.gx)
            Glow(vg, sx, sy - 4, 2, 16, P.flame, 110 * fl)
            UIKit.DrawSpriteFrame(vg, "vfx_campfire", t_, sx - floor(s * 0.38), sy - floor(s * 0.66), floor(s * 0.76), floor(s * 0.76), 0.90)
        elseif id == "purifier" or id == "rain_catcher" then
            local dy = floor((t_ * 8) % 6)
            Rect(vg, sx - 3, sy - 11 - dy, 2, 2, P.shallowHi, 180)
            Rect(vg, sx + 2, sy - 9 - ((dy + 3) % 6), 2, 2, P.foam, 160)
        end
    end
    if (id == "planter" or id == "greenhouse") and f.crop then
        local prog, st = Facilities.GetCropProgress(f)
        local col = (prog >= 1) and P.gold or ((st >= 3) and P.grassHi or P.leafGreen)
        local sz = st + 1
        Rect(vg, sx - sz - 1, sy - sz - 6, sz * 2 + 2, sz + 2, P.outline)
        Rect(vg, sx - sz, sy - sz - 5, sz * 2, sz, col)
    elseif id == "beehive" then
        for bi = 0, 1 do
            local ang = t_ * 3.8 + bi * pi + f.gx
            local bx = floor(sx + cos(ang) * 9 + 0.5)
            local by = floor(sy - 13 + sin(ang * 2) * 3 + 0.5)
            Rect(vg, bx - 1, by, 3, 2, P.outline)
            Rect(vg, bx, by, 2, 1, P.gold)
        end
    elseif id == "sprinkler" then
        local ang = t_ * 4.5 + f.gx
        for si = 0, 2 do
            local a = ang + si * (TAU / 3)
            local dx = floor(sx + cos(a) * 10 + 0.5)
            local dy = floor(sy - 6 + sin(a) * 5 + 0.5)
            Rect(vg, dx, dy, 2, 2, P.shallowHi, 200)
        end
    end
    if WR.tapPulse.t > 0 and WR.tapPulse.gx == f.gx and WR.tapPulse.gy == f.gy then
        local k = 1 - (WR.tapPulse.t / 0.45)
        StrokeEll(vg, sx, sy, 10 + k * 12, 6 + k * 7, P.gold, 230 * (1 - k))
    end
end

DrawBuiltFacilitiesForDeck = function(vg, targetDeck, alpha, yOff, showStatus)
    local a = alpha or 1
    if a <= 0.01 then return end
    local dyOff = yOff or 0
    local r = World.raft
    local bob = RaftBob()
    local n = 0
    for _, f in pairs(State.data.raft.facilities) do
        if (f.deck or 1) == targetDeck then
            n = n + 1
            facDrawBuf_[n] = f
        end
    end
    if n == 0 then return end
    for i = n + 1, #facDrawBuf_ do facDrawBuf_[i] = nil end
    if n > 1 then
        table.sort(facDrawBuf_, function(fa, fb) return fa.gy > fb.gy end)
    end
    local s = max(10, floor(0.68 * ppm_))
    local hs = floor(s * 0.5)
    local cell = floor(Config.Raft.gridSize * ppm_ + 0.5)
    local spr = max(24, floor(cell * 1.12))

    local drewAnyFallback = false
    rbReset(#FAC_COLS)
    for i = 1, n do
        local f = facDrawBuf_[i]
        local id = f.id
        local lx, ly = Build.GridToLocal(f.gx, f.gy)
        local sx, sy = World.ToScreen(r.x + lx, r.y + ly)
        sy = sy + bob + dyOff
        if id == "sail" then
            if a < 0.99 then nvgSave(vg); nvgGlobalAlpha(vg, a) end
            DrawSail(vg, sx, sy)
            if a < 0.99 then nvgRestore(vg); nvgGlobalAlpha(vg, 1) end
        else
            Ell(vg, sx + 1, sy + 5, floor(cell * 0.34), floor(cell * 0.16), P.outline, floor(70 * a))
            local okTex = UIKit.Draw(vg, "icon_" .. id, sx - spr * 0.5, sy - spr * 0.64, spr, spr, a)
            if not okTex then
                drewAnyFallback = true
                if id ~= "chest" and id ~= "purifier" and id ~= "rain_catcher" then
                    AddFacBox(f, sx, sy, s, hs)
                end
            end
        end
        if showStatus then
            DrawFacilityEffectOverlay(vg, f, sx, sy, s, hs)
            if f.damaged then
                local pb = floor(sin(t_ * 7) * 1.5 + 0.5)
                rbAdd(1, sx - 5, sy - floor(spr * 0.68) - 8 + pb, 10, 10)
                rbAdd((floor(t_ * 4) % 2 == 0) and 15 or 12, sx - 4, sy - floor(spr * 0.68) - 7 + pb, 8, 8)
            elseif f.state == "working" then
                local k = min(1, (f.timer or 0) / max(1, f.duration or 1))
                rbAdd(1, sx - 9, sy - floor(spr * 0.68) - 4, 18, 4)
                rbAdd(12, sx - 8, sy - floor(spr * 0.68) - 3, floor(16 * k), 2)
            elseif f.state == "ready" then
                local pb = floor(sin(t_ * 5) * 1.5 + 0.5)
                rbAdd(1, sx - 4, sy - floor(spr * 0.68) - 7 + pb, 8, 8)
                rbAdd(12, sx - 3, sy - floor(spr * 0.68) - 6 + pb, 6, 6)
            end
        end
    end
    if a < 0.99 then nvgSave(vg); nvgGlobalAlpha(vg, a) end
    rbFlush(vg, #FAC_COLS, FAC_COLS)
    if drewAnyFallback then
        for i = 1, n do
            local f = facDrawBuf_[i]
            if f.id ~= "sail" then
                local lx, ly = Build.GridToLocal(f.gx, f.gy)
                local sx, sy = World.ToScreen(r.x + lx, r.y + ly)
                DrawFacilitySprite(vg, f, sx, sy + bob + dyOff)
            end
        end
    end
    if a < 0.99 then nvgRestore(vg); nvgGlobalAlpha(vg, 1) end
end

local function DrawBuiltFacilities(vg)
    DrawBuiltFacilitiesForDeck(vg, State.ActiveDeck(), 1, 0, true)
end

local function DrawVesselUpperOverlay(vg)
    if World.mode ~= "ocean" then return end
    local vTier = math.max(1, math.min(#Config.Vehicles, State.data.raft.vehicle or 1))
    if vTier < 2 then return end
    local maxD = State.MaxDecks()
    local curD = State.ActiveDeck()
    if maxD < 2 or curD >= maxD then return end
    local r = World.raft
    local bob = RaftBob()
    local sx, sy = World.ToScreen(r.x, r.y)
    local xLeft, yTop, hw, hl = GetVesselRect(vTier, sx, sy, bob)
    local above = curD + 1
    local aboveKey = (above == maxD) and ("vehicle_" .. vTier) or (CUTAWAY_DECK_SPRITES[above] or ("vehicle_" .. vTier))
    -- 紧邻上层以 80% 透明（20% 不透明）覆盖当前层之上，既保留整船庞大体量又无遮挡操作
    UIKit.Draw(vg, aboveKey, xLeft, yTop - 3, hw, hl, 0.20)
    DrawBuiltFacilitiesForDeck(vg, above, 0.20, -3, false)
    if above < maxD then
        local yTopOff = -min(8, (maxD - curD) * 3)
        UIKit.Draw(vg, "vehicle_" .. vTier, xLeft, yTop + yTopOff, hw, hl, 0.10)
        DrawBuiltFacilitiesForDeck(vg, maxD, 0.14, yTopOff, false)
    end
end

local function DrawBuildGhost(vg)
    if not Build.mode.active then return end
    local r = World.raft
    local cell = floor(Config.Raft.gridSize * ppm_ + 0.5)
    local half = floor(cell * 0.5)
    local dk = State.ActiveDeck()
    local rx, ry = Build.DeckBounds(dk)
    for gy = -ry, ry do
        for gx = -rx, rx do
            if Build.CanPlace(Build.mode.buildId, gx, gy, dk) then
                local vlx, vly = Build.GridToLocal(gx, gy)
                local vsx, vsy = World.ToScreen(r.x + vlx, r.y + vly)
                Rect(vg, vsx - half + 2, vsy - half + 2, cell - 4, cell - 4, P.grassHi, 55)
            end
        end
    end
    local lx, ly = Build.GridToLocal(Build.mode.gx, Build.mode.gy)
    local sx, sy = World.ToScreen(r.x + lx, r.y + ly)
    local ok = Build.CanPlace(Build.mode.buildId, Build.mode.gx, Build.mode.gy, dk)
    local col = ok and P.grassHi or P.stripe
    Rect(vg, sx - half, sy - half, cell, cell, col, 115)
    nvgBeginPath(vg)
    nvgRect(vg, sx - half, sy - half, cell, cell)
    nvgStrokeColor(vg, RGBA(col, 240))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
end

local function DrawFishing(vg)
    if not Fishing.IsActive() then return end
    local hx, hy = WR.handX, WR.handY
    if not hx then return end
    local st = Fishing.state
    local bx, by = World.ToScreen(Fishing.bobberX, Fishing.bobberY)
    if st == "pull" then
        local k = min(1, (Fishing.timer or 0) / max(0.05, Fishing.pullDur or 0.38))
        bx = bx + (hx - bx) * k
        by = by + (hy - by) * k - sin(k * math.pi) * 14
    end
    local bob = (st == "bite") and floor(sin(t_ * 22) * 3) or floor(sin(t_ * 3.2))
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx, hy - 8)
    if st == "wait" then
        nvgQuadTo(vg, (hx + bx) * 0.5, (hy + by) * 0.5 + 10, bx, by + bob)
    else
        nvgLineTo(vg, bx, by + bob)
    end
    nvgStrokeColor(vg, (st == "bite") and nvgRGBA(255, 240, 178, 240) or RGBA(P.foam, 210))
    nvgStrokeWidth(vg, (st == "bite") and 1.4 or 1)
    nvgStroke(vg)
    local ring = (t_ * (st == "bite" and 7.5 or 3.5)) % 1
    StrokeEll(vg, bx, by, 5 + ring * (st == "bite" and 14 or 6), 3 + ring * (st == "bite" and 8 or 3.5),
        (st == "bite") and { 255, 224, 96 } or P.foam, floor((st == "bite" and 235 or 160) * (1 - ring * 0.5)))
    if st == "bite" then
        StrokeEll(vg, bx, by, 7, 4, P.foam, 210)
    end
    Rect(vg, bx - 2, by - 3 + bob, 4, 4, P.outline)
    Rect(vg, bx - 1, by - 2 + bob, 2, 2, (st == "bite") and { 255, 224, 96 } or P.stripe)
    if st == "bite" then
        local ey = by - 16 + floor(sin(t_ * 14) * 2)
        Ell(vg, bx, ey + 1, 7, 7, P.outline, 230)
        Ell(vg, bx, ey + 1, 5.5, 5.5, { 246, 176, 48 }, 255)
        Rect(vg, bx - 1, ey - 3, 2, 5, { 58, 28, 12 })
        Rect(vg, bx - 1, ey + 3, 2, 2, { 58, 28, 12 })
    end
end

local function DrawShark(vg)
    if Shark.state == "dormant" then return end
    local sx, sy = World.ToScreen(Shark.x, Shark.y)
    if OnScreen(sx, sy, 24) then
        Ell(vg, sx, sy, 10, 5, P.under, 150)
        -- 背鳍
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx - 3, sy); nvgLineTo(vg, sx, sy - 8); nvgLineTo(vg, sx + 4, sy)
        nvgClosePath(vg)
        nvgFillColor(vg, RGBA(P.outline)); nvgFill(vg)
        nvgBeginPath(vg)
        nvgMoveTo(vg, sx - 2, sy); nvgLineTo(vg, sx, sy - 7); nvgLineTo(vg, sx + 3, sy)
        nvgClosePath(vg)
        nvgFillColor(vg, RGBA(P.sharkFin)); nvgFill(vg)
        StrokeEll(vg, sx, sy, 8, 4, P.foam, 120)
    end
end

local BOAT_COLS = {
    RGBA(P.outline), RGBA(P.woodDark), RGBA(P.wood),
    RGBA(P.woodHi), RGBA(P.stripe), RGBA(P.canvas), RGBA(P.gold),
}

local function DrawMerchantBoat(vg)
    if not State.data.merchant.active then return end
    local sx, sy = World.ToScreen(World.merchantPos.x, World.merchantPos.y)
    if not OnScreen(sx, sy, 48) then return end
    local bob = floor(sin(t_ * 1.5 + 1) * 1.2 + 0.5)
    sy = sy + bob
    -- 水面波纹与投影
    StrokeEll(vg, sx, sy + 2, 25, 12, P.foam, 125)
    Ell(vg, sx + 2, sy + 4, 24, 11, P.shadow, 95)
    -- 木船船身 + 货篷 + 货箱 + 灯笼（一次合批）
    rbReset(7)
    rbAdd(1, sx - 21, sy - 9, 42, 18)
    rbAdd(2, sx - 20, sy - 8, 40, 16)
    rbAdd(3, sx - 18, sy - 6, 36, 12)
    rbAdd(4, sx - 16, sy - 5, 32, 9)
    rbAdd(1, sx - 15, sy - 16, 20, 8)
    rbAdd(5, sx - 14, sy - 15, 18, 6)
    rbAdd(6, sx - 14, sy - 12, 18, 2)
    rbAdd(1, sx + 7, sy - 10, 8, 7)
    rbAdd(3, sx + 8, sy - 9, 6, 5)
    rbAdd(7, sx + 16, sy - 8, 4, 4)
    rbFlush(vg, 7, BOAT_COLS)
    Glow(vg, sx + 18, sy - 6, 2, 16, P.lantern, 145)
    -- 海上商人「老海叔」（面向玩家木筏，挥手致意）
    local flip = World.raft.x < World.merchantPos.x
    local mx, my = sx - 3, sy + 2
    local breathe = (sin(t_ * 2.2) > 0.35) and 1 or 0
    local wave = floor(sin(t_ * 4.5) * 1.5 + 0.5)
    Sprites.DrawFeet(vg, "merchant", mx, my + breathe, flip)
    local armX = flip and (mx - 10) or (mx + 6)
    Sprites.Draw(vg, "merchant_arm_wave", armX, my - 19 + breathe + wave, flip)
    -- 靠近时头顶金色交易气泡提示
    if World.NearMerchant() then
        local bx, by = mx, my - 30 - floor(abs(sin(t_ * 3)) * 2 + 0.5)
        Ell(vg, bx, by, 6, 6, P.outline)
        Ell(vg, bx, by, 5, 5, P.gold)
        Rect(vg, bx - 1, by - 3, 2, 6, P.goldDeep)
    end
end

local RIP_B, RIP_N = { {}, {}, {}, {} }, { 0, 0, 0, 0 }
local function ripReset()
    for i = 1, 4 do RIP_N[i] = 0 end
end
local function ripAdd(i, x, y, rx, ry)
    local n = RIP_N[i] + 4
    local d = RIP_B[i]
    d[n - 3], d[n - 2], d[n - 1], d[n] = floor(x + 0.5), floor(y + 0.5), max(0.6, rx), max(0.6, ry)
    RIP_N[i] = n
end
local function ripFlush(vg, colors)
    nvgStrokeWidth(vg, 1)
    for i = 1, 4 do
        local n = RIP_N[i]
        if n > 0 and colors[i] then
            local d = RIP_B[i]
            nvgBeginPath(vg)
            for j = 1, n, 4 do nvgEllipse(vg, d[j], d[j + 1], d[j + 2], d[j + 3]) end
            nvgStrokeColor(vg, colors[i])
            nvgStroke(vg)
        end
    end
end

local ISL_SPLASH_R2 = (Island.RADIUS * 0.94) ^ 2
local function SkipSeaImpact(wx, wy, inIslandScene)
    if inIslandScene then
        return (wx * wx + wy * wy) < ISL_SPLASH_R2
    end
    return OnIsland(wx, wy) or OnRaftOrDeck(wx, wy)
end

-- ===========================================================================
-- 9c. 世界锁定海面雨点水花与同心双环波纹（紧贴水面，压在漂流物与木筏之下）
-- ===========================================================================
local function DrawRainOceanSurface(vg, inIslandScene)
    local rainK = WeatherRainK()
    if rainK <= 0.01 then return end
    local stormK = WeatherStormK()
    local l, r, b, tp = World.VisibleBounds(2)

    -- 1) 背景细密水面雨点（万点起泡碎水花，pure rbAdd 3 桶合批）
    local pcell = 1.05 - 0.27 * stormK
    local pChance = 0.58 * min(1, rainK / 0.58) + 0.27 * stormK
    rbReset(3)
    for gx = floor(l / pcell), floor(r / pcell) do
        for gy = floor(b / pcell), floor(tp / pcell) do
            if Hash(gx, gy, 400) < pChance then
                local Tp = 0.42 + Hash(gx, gy, 401) * 0.34 - 0.08 * stormK
                local raw = t_ / Tp + Hash(gx, gy, 402)
                local cyc = floor(raw)
                local u = raw - cyc
                if u < 0.54 then
                    local wx = (gx + 0.08 + 0.84 * Hash(gx, gy, cyc * 3 + 403)) * pcell
                    local wy = (gy + 0.08 + 0.84 * Hash(gx, gy, cyc * 3 + 404)) * pcell
                    if not SkipSeaImpact(wx, wy, inIslandScene) then
                        local sx, sy = World.ToScreen(wx, wy)
                        if OnScreen(sx, sy, 12) then
                            local q = u / 0.54
                            if q < 0.38 then
                                local hop = floor(4 * q * (1 - q) * (3 + 2 * stormK) + 0.5)
                                rbAdd(1, sx, sy, (q < 0.2) and 2 or 1, 1)
                                rbAdd(1, sx, sy - 1 - hop, 1, 1)
                            end
                            if q >= 0.22 then
                                local sp = floor(1 + q * (3.5 + 1.5 * stormK))
                                local bk = (q < 0.55) and 2 or 3
                                rbAdd(bk, sx - sp, sy, 1, 1)
                                rbAdd(bk, sx + sp, sy, 1, 1)
                                rbAdd(bk, sx, sy + floor(sp * 0.55), 1, 1)
                            end
                        end
                    end
                end
            end
        end
    end
    rbFlush(vg, 3, {
        RGBA(P.foam, floor(225 * rainK)),
        RGBA(P.crest, floor(170 * rainK)),
        RGBA(P.seaLight, floor(130 * rainK)),
    })

    -- 2) 主击水同心双环波纹 + 像素水冠飞溅（与雨丝落地瞬间精确对位）
    local hcell = 1.42 - 0.34 * stormK
    local hChance = 0.68 * min(1, rainK / 0.58) + 0.24 * stormK
    local uHit = 0.28
    ripReset()
    rbReset(3)
    for gx = floor(l / hcell), floor(r / hcell) do
        for gy = floor(b / hcell), floor(tp / hcell) do
            if Hash(gx, gy, 501) < hChance then
                local hPhase, hT = Hash(gx, gy, 502), Hash(gx, gy, 503)
                local T = (0.72 + hT * 0.52) - stormK * (0.24 + hT * 0.18)
                local raw = t_ / T + hPhase
                local cyc = floor(raw)
                local u = raw - cyc
                if u >= uHit then
                    local wx = (gx + 0.1 + 0.8 * Hash(gx, gy, cyc * 5 + 504)) * hcell
                    local wy = (gy + 0.1 + 0.8 * Hash(gx, gy, cyc * 5 + 505)) * hcell
                    if not SkipSeaImpact(wx, wy, inIslandScene) then
                        local sx, sy = World.ToScreen(wx, wy)
                        if OnScreen(sx, sy, 24) then
                            local rp = (u - uHit) / (1 - uHit)
                            local maxR = (8.5 + 3.5 * Hash(gx, gy, cyc + 506)) * (1 + 0.35 * stormK)
                            local rx = 2.0 + rp * maxR
                            local ry = rx * 0.55
                            if rp < 0.78 then
                                ripAdd(1, sx, sy + 1, rx, ry)
                            end
                            local ob = (rp < 0.28) and 2 or ((rp < 0.66) and 3 or 4)
                            ripAdd(ob, sx, sy, rx, ry)
                            if rp > 0.20 then
                                local rp2 = (rp - 0.20) / 0.80
                                local rx2 = 1.4 + rp2 * (maxR * 0.62)
                                local ib = (rp2 < 0.25) and 2 or ((rp2 < 0.68) and 3 or 4)
                                ripAdd(ib, sx, sy, rx2, rx2 * 0.55)
                            end
                            -- 新鲜波纹弧缘高光，赋予像素水波闪动感
                            if rp < 0.55 then
                                rbAdd(1, sx - rx * 0.65, sy - ry * 0.55, 2, 1)
                                rbAdd(1, sx + rx * 0.65, sy + ry * 0.55, 2, 1)
                            end
                            -- 击水瞬间不对称像素水冠（底座溅杯 + 中柱 + 不对称 V 型水珠）
                            if rp < 0.38 then
                                local sp = rp / 0.38
                                local arc = 4 * sp * (1 - sp)
                                local asym = (Hash(gx, gy, cyc + 508) - 0.5) * 0.45
                                local crownH = (6.0 + 2.8 * Hash(gx, gy, cyc + 507)) * (1 + 0.45 * stormK)
                                local spreadX = 2.5 + sp * (4.8 + 2.6 * stormK)
                                local windBias = stormK * sp * 2.4
                                local dropSz = (sp < 0.36) and 2 or 1
                                if sp < 0.28 then
                                    rbAdd(1, sx - 1, sy - 1, 2, 2)
                                    rbAdd(3, sx - 2, sy, 5, 2)
                                end
                                rbAdd(1, sx, sy - floor(arc * crownH) - 1, dropSz, 2)
                                local lx = sx - spreadX * (1 + asym) + windBias * 0.4
                                local rxD = sx + spreadX * (1 - asym) + windBias
                                local lH = arc * crownH * (0.72 + asym * 0.25)
                                local rH = arc * crownH * (0.72 - asym * 0.25)
                                rbAdd(1, lx, sy - floor(lH), dropSz, dropSz)
                                rbAdd(1, rxD, sy - floor(rH), dropSz, dropSz)
                                if sp > 0.22 then
                                    rbAdd(2, lx - 1.5, sy - floor(lH * 0.52), 1, 1)
                                    rbAdd(2, rxD + 1.5, sy - floor(rH * 0.52), 1, 1)
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    ripFlush(vg, {
        RGBA(P.seaDeep, floor(115 * rainK)),
        RGBA(P.foam, floor(228 * rainK)),
        RGBA(P.crest, floor(175 * rainK)),
        RGBA(P.crest, floor(92 * rainK)),
    })
    rbFlush(vg, 3, {
        RGBA(P.foam, floor(245 * rainK)),
        RGBA(P.crest, floor(205 * rainK)),
        RGBA(P.shallowHi, floor(180 * rainK)),
    })
end

-- ===========================================================================
-- 9d. 船体甲板 / 岛屿陆地弹跳小水花（只在船板与陆地上触发，不画大水环）
-- ===========================================================================
local DECK_WET_COL = { 42, 88, 128 }

local function DrawRainDeckSplashes(vg, inIslandScene)
    local rainK = WeatherRainK()
    if rainK <= 0.01 then return end
    local stormK = WeatherStormK()
    local dcell = 0.85 - 0.20 * stormK
    local chance = 0.60 * min(1, rainK / 0.58) + 0.28 * stormK
    local bob = inIslandScene and 0 or RaftBob()
    local l, r, b, tp = World.VisibleBounds(1.5)
    rbReset(3)
    for gx = floor(l / dcell), floor(r / dcell) do
        for gy = floor(b / dcell), floor(tp / dcell) do
            if Hash(gx, gy, 601) < chance then
                local Tp = 0.44 + Hash(gx, gy, 602) * 0.32
                local raw = t_ / Tp + Hash(gx, gy, 603)
                local cyc = floor(raw)
                local u = raw - cyc
                if u < 0.38 then
                    local wx = (gx + 0.1 + 0.8 * Hash(gx, gy, cyc * 3 + 604)) * dcell
                    local wy = (gy + 0.1 + 0.8 * Hash(gx, gy, cyc * 3 + 605)) * dcell
                    local onGround = inIslandScene and ((wx * wx + wy * wy) < ISL_SPLASH_R2) or OnRaftOrDeck(wx, wy)
                    if onGround then
                        local sx, sy = World.ToScreen(wx, wy)
                        sy = sy + bob
                        if OnScreen(sx, sy, 10) then
                            local sp = u / 0.38
                            local hop = floor(4 * sp * (1 - sp) * (3.6 + 2.2 * stormK) + 0.5)
                            local sprX = floor(1 + sp * 3.2)
                            rbAdd(1, sx - 2, sy, 4, 2)
                            rbAdd(2, sx - 1, sy, 3, 1)
                            rbAdd(3, sx - sprX, sy - 1 - hop, 2, 1)
                            rbAdd(3, sx + sprX - 1, sy - 1 - hop, 2, 1)
                            if sp < 0.45 then rbAdd(3, sx, sy - 2 - hop, 1, 2) end
                        end
                    end
                end
            end
        end
    end
    rbFlush(vg, 3, {
        RGBA(DECK_WET_COL, floor(105 * rainK)),
        RGBA(P.shallowHi, floor(165 * rainK)),
        RGBA(P.foam, floor(242 * rainK)),
    })
end

local RAIN_FAR_COL   = { 176, 224, 248 }
local RAIN_MID_BODY  = { 204, 240, 255 }
local RAIN_NEAR_BODY = { 218, 244, 255 }
local RAIN_TIP_COL   = { 242, 252, 255 }
local STORM_MIST_COL = { 204, 236, 252 }
local BOLT_GLOW_COL  = { 140, 218, 255 }
local BOLT_CORE_COL  = { 255, 255, 255 }
local FLASH_COL      = { 226, 244, 255 }

local function DrawDayNightWeather(vg, inIslandScene)
    local r, g, b, a = DayNight.GetTint()
    if a > 0 then
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, cw_, ch_)
        nvgFillColor(vg, nvgRGBA(A(r), A(g), A(b), A(a)))
        nvgFill(vg)
    end
    local rainK, stormK = WeatherRainK(), WeatherStormK()
    local phase = DayNight.GetPhase()
    if not inIslandScene and World.mode == "ocean" and (phase == "night" or phase == "dusk" or rainK > 0.1) then
        local raft = World.raft
        local curD = State.ActiveDeck()
        local ga = (phase == "night" or phase == "dusk") and 120 or floor((85 + 30 * stormK) * rainK)
        if ga > 8 then
            for _, f in pairs(State.data.raft.facilities) do
                if f.id == "lantern" and (f.deck or 1) == curD then
                    local lx, ly = Build.GridToLocal(f.gx, f.gy)
                    local sx, sy = World.ToScreen(raft.x + lx, raft.y + ly)
                    Glow(vg, sx, sy - 6, 6, 46, P.lantern, ga)
                end
            end
        end
    end
    if rainK > 0.01 then
        local vx, vy = RainVelocity(stormK)
        local spd = sqrt(vx * vx + vy * vy)
        local dx, dy = vx / spd, vy / spd

        -- 0) 风暴高空斜掠风雾气浪（营造狂风压迫感）
        if stormK > 0.2 then
            local mAlpha = floor(22 * stormK * (0.7 + 0.3 * abs(sin(t_ * 1.8))))
            nvgBeginPath(vg)
            for mi = 1, 7 do
                local my = ((Hash(mi, 3, 710) * ch_ + t_ * (95 + mi * 18)) % (ch_ + 80)) - 40
                local mx0 = -40 + ((t_ * (260 + mi * 35) + Hash(mi, 4, 711) * cw_) % (cw_ + 160)) - 80
                nvgMoveTo(vg, mx0, my)
                nvgLineTo(vg, mx0 + dx * 120, my + dy * 120)
            end
            nvgStrokeColor(vg, RGBA(STORM_MIST_COL, mAlpha))
            nvgStrokeWidth(vg, 8)
            nvgStroke(vg)
        end

        -- 1) 远景细密雨帘（紧凑边距 + 高屏内覆盖密度）
        local spanW, spanH = cw_ + 64, ch_ + 64
        local farN = floor(96 * rainK + 42 * stormK + 0.5)
        nvgBeginPath(vg)
        for i = 1, farN do
            local sx = -32 + (Hash(i, 1, 721) * spanW + t_ * vx * 0.68) % spanW
            local sy = -32 + (Hash(i, 2, 722) * spanH + t_ * vy * 0.68) % spanH
            local len = (14 + Hash(i, 3, 723) * 8) * (1 + 0.48 * stormK)
            nvgMoveTo(vg, sx - dx * len, sy - dy * len)
            nvgLineTo(vg, sx, sy)
        end
        nvgStrokeColor(vg, RGBA(RAIN_FAR_COL, floor(96 * rainK + 30 * stormK)))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)

        -- 2) 落点直连高速雨箭（全长底层 + 顺滑叠亮前锋，精确命中水面坐标）
        local hcell = 1.42 - 0.34 * stormK
        local hChance = 0.68 * min(1, rainK / 0.58) + 0.24 * stormK
        local uHit = 0.28
        local l, rB, bB, tpB = World.VisibleBounds(6)
        nvgBeginPath(vg)
        for gx = floor(l / hcell), floor(rB / hcell) do
            for gy = floor(bB / hcell), floor(tpB / hcell) do
                if Hash(gx, gy, 501) < hChance then
                    local hPhase, hT = Hash(gx, gy, 502), Hash(gx, gy, 503)
                    local T = (0.72 + hT * 0.52) - stormK * (0.24 + hT * 0.18)
                    local raw = t_ / T + hPhase
                    local cyc = floor(raw)
                    local u = raw - cyc
                    if u < uHit then
                        local wx = (gx + 0.1 + 0.8 * Hash(gx, gy, cyc * 5 + 504)) * hcell
                        local wy = (gy + 0.1 + 0.8 * Hash(gx, gy, cyc * 5 + 505)) * hcell
                        local sx, sy = World.ToScreen(wx, wy)
                        local remain = (uHit - u) * T
                        local tipX, tipY = sx - vx * remain, sy - vy * remain
                        if OnScreen(tipX, tipY, 44) then
                            local len = (20 + 8 * Hash(gx, gy, cyc + 508)) * (1 + 0.50 * stormK)
                            nvgMoveTo(vg, tipX - dx * len, tipY - dy * len)
                            nvgLineTo(vg, tipX, tipY)
                        end
                    end
                end
            end
        end
        nvgStrokeColor(vg, RGBA(RAIN_MID_BODY, floor(155 * rainK + 42 * stormK)))
        nvgStrokeWidth(vg, 1.2 + 0.35 * stormK)
        nvgStroke(vg)

        nvgBeginPath(vg)
        for gx = floor(l / hcell), floor(rB / hcell) do
            for gy = floor(bB / hcell), floor(tpB / hcell) do
                if Hash(gx, gy, 501) < hChance then
                    local hPhase, hT = Hash(gx, gy, 502), Hash(gx, gy, 503)
                    local T = (0.72 + hT * 0.52) - stormK * (0.24 + hT * 0.18)
                    local raw = t_ / T + hPhase
                    local cyc = floor(raw)
                    local u = raw - cyc
                    if u < uHit then
                        local wx = (gx + 0.1 + 0.8 * Hash(gx, gy, cyc * 5 + 504)) * hcell
                        local wy = (gy + 0.1 + 0.8 * Hash(gx, gy, cyc * 5 + 505)) * hcell
                        local sx, sy = World.ToScreen(wx, wy)
                        local remain = (uHit - u) * T
                        local tipX, tipY = sx - vx * remain, sy - vy * remain
                        if OnScreen(tipX, tipY, 44) then
                            local len = (20 + 8 * Hash(gx, gy, cyc + 508)) * (1 + 0.50 * stormK)
                            nvgMoveTo(vg, tipX - dx * (len * 0.42), tipY - dy * (len * 0.42))
                            nvgLineTo(vg, tipX, tipY)
                        end
                    end
                end
            end
        end
        nvgStrokeColor(vg, RGBA(RAIN_TIP_COL, floor(215 * rainK + 35 * stormK)))
        nvgStrokeWidth(vg, 1.25 + 0.35 * stormK)
        nvgStroke(vg)

        -- 3) 中景主雨丝（全长底层 + 顺滑叠亮前锋，零断层高速疾雨针）
        local midN = floor(86 * rainK + 38 * stormK + 0.5)
        nvgBeginPath(vg)
        for i = 1, midN do
            local sx = -32 + (Hash(i, 1, 731) * spanW + t_ * vx) % spanW
            local sy = -32 + (Hash(i, 2, 732) * spanH + t_ * vy) % spanH
            local len = (22 + Hash(i, 3, 733) * 10) * (1 + 0.45 * stormK)
            nvgMoveTo(vg, sx - dx * len, sy - dy * len)
            nvgLineTo(vg, sx, sy)
        end
        nvgStrokeColor(vg, RGBA(RAIN_MID_BODY, floor(155 * rainK + 42 * stormK)))
        nvgStrokeWidth(vg, 1.2 + 0.35 * stormK)
        nvgStroke(vg)

        nvgBeginPath(vg)
        for i = 1, midN do
            local sx = -32 + (Hash(i, 1, 731) * spanW + t_ * vx) % spanW
            local sy = -32 + (Hash(i, 2, 732) * spanH + t_ * vy) % spanH
            local len = (22 + Hash(i, 3, 733) * 10) * (1 + 0.45 * stormK)
            nvgMoveTo(vg, sx - dx * (len * 0.42), sy - dy * (len * 0.42))
            nvgLineTo(vg, sx, sy)
        end
        nvgStrokeColor(vg, RGBA(RAIN_TIP_COL, floor(215 * rainK + 35 * stormK)))
        nvgStrokeWidth(vg, 1.25 + 0.35 * stormK)
        nvgStroke(vg)

        -- 4) 近景疾雨丝（全长 + 前 38% 纯白锋利尖端）
        local nearN = floor(30 * rainK + 18 * stormK + 0.5)
        nvgBeginPath(vg)
        for i = 1, nearN do
            local sx = -32 + (Hash(i, 1, 741) * spanW + t_ * vx * 1.35) % spanW
            local sy = -32 + (Hash(i, 2, 742) * spanH + t_ * vy * 1.35) % spanH
            local len = (30 + Hash(i, 3, 743) * 12) * (1 + 0.42 * stormK)
            nvgMoveTo(vg, sx - dx * len, sy - dy * len)
            nvgLineTo(vg, sx, sy)
        end
        nvgStrokeColor(vg, RGBA(RAIN_NEAR_BODY, floor(168 * rainK + 45 * stormK)))
        nvgStrokeWidth(vg, 1.45 + 0.45 * stormK)
        nvgStroke(vg)

        nvgBeginPath(vg)
        for i = 1, nearN do
            local sx = -32 + (Hash(i, 1, 741) * spanW + t_ * vx * 1.35) % spanW
            local sy = -32 + (Hash(i, 2, 742) * spanH + t_ * vy * 1.35) % spanH
            local len = (30 + Hash(i, 3, 743) * 12) * (1 + 0.42 * stormK)
            nvgMoveTo(vg, sx - dx * (len * 0.38), sy - dy * (len * 0.38))
            nvgLineTo(vg, sx, sy)
        end
        nvgStrokeColor(vg, RGBA(BOLT_CORE_COL, floor(228 * rainK + 27 * stormK)))
        nvgStrokeWidth(vg, 1.55 + 0.45 * stormK)
        nvgStroke(vg)
    end

    -- 5) 分叉像素闪电（电蓝外晕 + 纯白锋利内核）+ 冷白电闪遮罩
    local bolt = DayNight.lightningBolt
    if bolt and bolt.active then
        local bFade = max(0, 1 - (bolt.life or 0) / max(0.05, bolt.maxLife or 0.24))
        if bFade > 0.02 then
            local bx = (bolt.xNorm or 0.5) * cw_
            local by = -4
            local segs = 10
            local stepY = (ch_ * 0.52) / segs
            for pass = 1, 2 do
                local px, py = bx, by
                nvgBeginPath(vg)
                nvgMoveTo(vg, px, py)
                for s = 1, segs do
                    local nx = px + (Hash(s, bolt.seed or 1, 901) - 0.46) * 26
                    local ny = by + s * stepY
                    nvgLineTo(vg, nx, ny)
                    if s == 3 or s == 6 then
                        local dirB = (s == 3) and -1 or 1
                        local b1x = nx + dirB * (14 + Hash(s, bolt.seed or 1, 902) * 14)
                        local b1y = ny + stepY * 0.85
                        local b2x = b1x + dirB * (8 + Hash(s, bolt.seed or 1, 903) * 10)
                        local b2y = b1y + stepY * 0.75
                        nvgMoveTo(vg, nx, ny)
                        nvgLineTo(vg, b1x, b1y)
                        nvgLineTo(vg, b2x, b2y)
                        nvgMoveTo(vg, nx, ny)
                    end
                    px, py = nx, ny
                end
                if pass == 1 then
                    nvgStrokeColor(vg, RGBA(BOLT_GLOW_COL, floor(155 * bFade)))
                    nvgStrokeWidth(vg, 3.8)
                else
                    nvgStrokeColor(vg, RGBA(BOLT_CORE_COL, floor(255 * bFade)))
                    nvgStrokeWidth(vg, 1.5)
                end
                nvgStroke(vg)
            end
        end
    end
    if DayNight.lightningAlpha > 1 then
        nvgBeginPath(vg); nvgRect(vg, 0, 0, cw_, ch_)
        nvgFillColor(vg, RGBA(FLASH_COL, floor(DayNight.lightningAlpha)))
        nvgFill(vg)
    end
end


-- ===========================================================================
-- 10. 绳钩 + 目标标记
-- ===========================================================================
local function DrawHook(vg)
    local h = World.hook
    if h.state == "idle" or not WR.handX then return end
    local ax, ay = WR.handX, WR.handY
    local bx, by = World.ToScreen(h.x, h.y, h.h)
    local _, wy = World.ToScreen(h.x, h.y)
    local sag = (h.state == "throw") and ppm_ * 0.3 or ppm_ * 0.1 * (1 - h.k)
    local mx, my = (ax + bx) * 0.5, (ay + by) * 0.5 + sag
    local dist = sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
    local n = max(4, floor(dist / 1.2))
    rbReset(2)
    for i = 0, n do
        local k = i / n
        local u = 1 - k
        local x = u * u * ax + 2 * u * k * mx + k * k * bx
        local y = u * u * ay + 2 * u * k * my + k * k * by
        rbAdd(1, x, y, 1, 1)
        -- 绳子落在水面的影子
        if i % 2 == 0 then rbAdd(2, x + 3, y + 4 + (wy - by) * k, 1, 1) end
    end
    rbFlush(vg, 2, { RGBA(P.rope), RGBA(P.shadow, 70) })
    -- 钩子
    Rect(vg, bx - 2, by - 2, 4, 5, P.outline)
    Rect(vg, bx - 1, by - 1, 2, 3, P.metal)
    Rect(vg, bx - 1, by - 1, 1, 1, P.metalHi)
    Rect(vg, bx - 3, by + 2, 6, 2, P.outline)
    Rect(vg, bx - 2, by + 2, 4, 1, P.metal)
end

local function DrawMarker(vg)
    local m = World.marker
    local slot = m.slot
    if not slot then return end
    local sx, sy = World.ToScreen(slot.x, slot.y)
    local t = m.t
    local on = m.inRange
    local base = on and 255 or 150
    local rr = (FLOAT_R[slot.type] or 0.7) * ppm_ + 6
    local n = 28
    local rot = floor(t * 6)
    rbReset(2)
    for i = 0, n - 1 do
        if (i + rot) % 4 ~= 0 then
            local a = i / n * TAU
            local x, y = sx + cos(a) * rr, sy + sin(a) * rr * 0.72
            rbAdd(1, x, y, 2, 1)
            rbAdd(2, x, y + 1, 2, 1)
        end
    end
    rbFlush(vg, 2, { RGBA(P.gold, base), RGBA(P.goldDeep, base) })
    if on then
        local k = (t * 0.8) % 1
        StrokeEll(vg, sx, sy, rr * (1 + 0.4 * k), rr * 0.72 * (1 + 0.4 * k), P.gold, 200 * (1 - k))
    end
    local bob = floor(sin(t * 3.0) * 2 + 0.5)
    local aw = Sprites.Size("arrow")
    Sprites.Draw(vg, "arrow", sx - floor(aw / 2), sy - floor(rr * 0.72) - 16 + bob, false, 1, on and 255 or 200)
end

-- ===========================================================================
-- 11. 氛围：海鸥 / 云影 / 阳光 / 暗角
-- ===========================================================================
local function DrawGulls(vg)
    local r = World.raft
    for i = 0, 1 do
        local a = t_ * (0.22 + i * 0.07) + i * 2.4
        local wx = r.x + cos(a) * (6 + i * 2)
        local wy = r.y + sin(a) * (8 + i * 1.5) + 2
        local gx, gy = World.ToScreen(wx, wy)
        local up = sin(t_ * 7 + i * 3) > 0
        local w, hh = Sprites.Size("gull_up")
        Rect(vg, gx + floor(1.4 * ppm_) - 3, gy + floor(1.6 * ppm_), 7, 2, P.shadow, 60)
        Sprites.Draw(vg, up and "gull_up" or "gull_down", gx - floor(w / 2), gy - floor(6 * hk_) - floor(hh / 2), false)
    end
end

local CLOUDS = { { 0, 0, 1.0 }, { 21, 17, 1.3 }, { -14, 30, 0.9 } }
local CLOUD_TILE = 48

local function DrawCloudShadows(vg)
    local cam = World.cam
    local rainK, stormK = WeatherRainK(), WeatherStormK()
    local spdMul = 1 + 0.9 * rainK + 1.4 * stormK
    local alpha = floor(34 + 22 * rainK + 26 * stormK)
    for i = 1, #CLOUDS do
        local c = CLOUDS[i]
        local wx = c[1] + t_ * 0.45 * spdMul
        local wy = c[2] - t_ * 0.16 * spdMul
        wx = cam.x + ((wx - cam.x + CLOUD_TILE * 0.5) % CLOUD_TILE) - CLOUD_TILE * 0.5
        wy = cam.y + ((wy - cam.y + CLOUD_TILE * 0.5) % CLOUD_TILE) - CLOUD_TILE * 0.5
        local sx, sy = World.ToScreen(wx, wy)
        local r = 4.5 * c[3] * ppm_
        if OnScreen(sx, sy, r * 2) then
            for j = 0, 1 do
                local ox, oy, rr = j * r * 0.55, -j * r * 0.25, r * (1.2 - j * 0.35)
                Glow(vg, sx + ox, sy + oy, rr * 0.2, rr, P.shadow, alpha)
            end
        end
    end
end

local function DrawLight(vg)
    local rainK, stormK = WeatherRainK(), WeatherStormK()
    local sunAlpha = floor(40 * max(0, 1 - rainK * 1.5))
    if sunAlpha > 1 then
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, cw_, ch_)
        nvgFillPaint(vg, nvgRadialGradient(vg, 0, 0, 0, max(cw_, ch_) * 0.75,
            nvgRGBA(255, 240, 200, sunAlpha), nvgRGBA(255, 240, 200, 0)))
        nvgFill(vg)
    end
    local m = max(cw_, ch_)
    local vigAlpha = floor(70 + 28 * rainK + 26 * stormK)
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, cw_, ch_)
    nvgFillPaint(vg, nvgRadialGradient(vg, cw_ * 0.5, ch_ * 0.52, m * 0.45, m * 0.8, RGBA(P.shadow, 0), RGBA(P.shadow, vigAlpha)))
    nvgFill(vg)
end

-- ===========================================================================
-- 12. 屏幕外多目标指南针徽标（最近岛屿/藏宝图钉/Home灯塔）
-- ===========================================================================
WR.hints = {}

local function ProjectEdgeBeacon(tx, ty, offscreenR, colBody, iconKind, prefix)
    local ix, iy = World.ToScreen(tx, ty)
    if OnScreen(ix, iy, -(offscreenR or 12)) then return nil end
    local rx, ry = World.ToScreen(World.raft.x, World.raft.y)
    local dx, dy = ix - rx, iy - ry
    local len = sqrt(dx * dx + dy * dy)
    if len < 1 then return nil end
    dx, dy = dx / len, dy / len
    local R = 9
    local m = 14 + R
    local left, right = m, cw_ - m
    local top, bottom = ch_ * 0.30, ch_ * 0.72
    local tMax = 1e9
    if dx > 0 then tMax = min(tMax, (right - rx) / dx) elseif dx < 0 then tMax = min(tMax, (left - rx) / dx) end
    if dy > 0 then tMax = min(tMax, (bottom - ry) / dy) elseif dy < 0 then tMax = min(tMax, (top - ry) / dy) end
    return {
        px = floor(rx + dx * tMax), py = floor(ry + dy * tMax),
        dx = dx, dy = dy, R = R, col = colBody, icon = iconKind,
        dist = max(0, floor(sqrt((tx - World.raft.x)^2 + (ty - World.raft.y)^2) + 0.5)),
        prefix = prefix or "",
    }
end

local function DrawSingleBeacon(vg, b)
    local px, py, dx, dy, R = b.px, b.py, b.dx, b.dy, b.R
    local pulse = floor(sin(t_ * 4) + 0.5)
    local ax, ay = px + dx * (R + 6 + pulse), py + dy * (R + 6 + pulse)
    local nx, ny = -dy, dx
    nvgBeginPath(vg)
    nvgMoveTo(vg, ax + dx, ay + dy)
    nvgLineTo(vg, px + dx * R + nx * 5.5, py + dy * R + ny * 5.5)
    nvgLineTo(vg, px + dx * R - nx * 5.5, py + dy * R - ny * 5.5)
    nvgClosePath(vg)
    nvgFillColor(vg, RGBA(b.col))
    nvgFill(vg)
    Ell(vg, px, py, R + 2, R + 2, P.outline)
    Ell(vg, px, py, R + 1, R + 1, P.foam)
    Ell(vg, px, py, R - 1, R - 1, b.col)
    if b.icon then
        Icons.Draw(vg, b.icon, px - 6, py - 6, 12, 12)
    end
    return { x = px, y = (dy > 0.5) and (py - R - 8) or (py + R + 8), dist = b.dist, prefix = b.prefix }
end

local function DrawIslandHint(vg)
    WR.hint = nil
    WR.hints = {}
    if World.mode ~= "ocean" then return end
    local list = {}
    local encounter=Events.sea()
    if encounter then return end
    local dest=Voyage.next()
    if dest and (State.data.level>=2 or State.data.island.active3d or Voyage.log().closed) then
        local arrow=ProjectEdgeBeacon(dest.x,dest.y,10*ppm_,P.gold,"island",dest.name.." ")
        if arrow then list[#list+1]=arrow end
    end
    if WR.showIslandHint and not dest then
        local nearI, bestD2 = ISL, 1e12
        for _, I in ipairs(Config.World.islands or { ISL }) do
            local d2 = (I.x - World.raft.x)^2 + (I.y - World.raft.y)^2
            if d2 < bestD2 then bestD2 = d2; nearI = I end
        end
        local b = ProjectEdgeBeacon(nearI.x, nearI.y, (nearI.radius or 9) * ppm_ * 0.5, P.gold, "island", "")
        if b then
            b.dist = max(0, b.dist - Config.World.reachDist)
            list[#list + 1] = b
        end
    end
    local pinTgt = State.data and State.data.world and State.data.world.radioTarget
    if pinTgt then
        pinTgt = { x = pinTgt.x, y = pinTgt.y, prefix = "讯", icon = "radio_beacon" }
    end
    if not pinTgt then
        local gt = World.encounters and World.encounters.goldTide
        local rs = World.encounters and World.encounters.rescue
        if rs and rs.active then
            local dd = (rs.x - World.raft.x) ^ 2 + (rs.y - World.raft.y) ^ 2
            if dd > 14 * 14 then
                pinTgt = { x = rs.x, y = rs.y, prefix = (rs.kind == "giant") and "鲸" or "救", icon = "alert" }
            end
        elseif gt and gt.active then
            local dd = (gt.x - World.raft.x) ^ 2 + (gt.y - World.raft.y) ^ 2
            if dd > 14 * 14 then
                pinTgt = { x = gt.x, y = gt.y, prefix = "潮", icon = "fish_golden" }
            end
        end
    end
    if not pinTgt then
        local trs = State.data and State.data.world and State.data.world.treasures
        if trs then
            for _, tr in ipairs(trs) do
                if not tr.found then pinTgt = { x = tr.x, y = tr.y, prefix = "宝", icon = "map_x" }; break end
            end
        end
    end
    if not pinTgt then
        local pins = State.data and State.data.world and State.data.world.customPins
        if pins and #pins > 0 then
            pinTgt = { x = pins[#pins].x, y = pins[#pins].y, prefix = "标", icon = "map_pin" }
        end
    end
    if not pinTgt then
        local lit = (State.data and State.data.world and State.data.world.lighthouses) or {}
        local bestLh, bd2 = nil, 1e14
        for _, lh in ipairs(Config.World.lighthouses or {}) do
            if not lit[lh.id] then
                local dd = (lh.x - World.raft.x) ^ 2 + (lh.y - World.raft.y) ^ 2
                if dd < bd2 then bd2 = dd; bestLh = lh end
            end
        end
        if bestLh and bd2 > 45 * 45 then
            pinTgt = { x = bestLh.x, y = bestLh.y, prefix = "塔", icon = "lighthouse_lens" }
        end
    end
    if pinTgt then
        local b = ProjectEdgeBeacon(pinTgt.x, pinTgt.y, 14, P.stripe, pinTgt.icon, pinTgt.prefix)
        if b then list[#list + 1] = b end
    end
    if (World.raft.x * World.raft.x + World.raft.y * World.raft.y) > 45 * 45 then
        local b = ProjectEdgeBeacon(0, 0, 14, P.shallow, "anchor", "家")
        if b then list[#list + 1] = b end
    end
    for i, b in ipairs(list) do
        local info = DrawSingleBeacon(vg, b)
        WR.hints[i] = info
        if i == 1 then WR.hint = info end
    end
end

-- 大型可探索海岛多边形半径表（半径 ~11.5m，26m×22m 多区地貌）
local BIG_ISL_R = Island.RADIUS
local BIG_SAND = MakeRadii(140, BIG_ISL_R, 0.24, 211, 0.025)
local BIG_SHALLOW = Scaled(MakeRadii(120, BIG_ISL_R, 0.20, 212, 0.015), 1.32)
local BIG_GRASS = MakeRadii(100, BIG_ISL_R * 0.62, 0.28, 213, 0.04)

local function DrawIslandPathSegment(vg, x1, y1, x2, y2, w)
    local sx1, sy1 = World.ToScreen(x1, y1)
    local sx2, sy2 = World.ToScreen(x2, y2)
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx1, sy1)
    nvgLineTo(vg, sx2, sy2)
    nvgStrokeColor(vg, RGBA(P.sandWet, 190))
    nvgStrokeWidth(vg, w + 4)
    nvgLineCap(vg, NVG_ROUND or 1)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx1, sy1)
    nvgLineTo(vg, sx2, sy2)
    nvgStrokeColor(vg, RGBA(P.sandHi, 210))
    nvgStrokeWidth(vg, w)
    nvgLineCap(vg, NVG_ROUND or 1)
    nvgStroke(vg)
end

local function DrawDockedMiniRaft(vg, wx, wy)
    local sx, sy = World.ToScreen(wx, wy)
    local bob = floor(sin(t_ * 1.4) * 1.2 + 0.5)
    local vTier = math.max(1, math.min(#Config.Vehicles, State.data.raft.vehicle or 1))
    if vTier >= 2 then
        local sp = VEHICLE_SPECS[vTier]
        local dispW = min(5.4, sp.w * 0.65)
        local hw = floor(dispW * ppm_ + 0.5)
        local hl = floor(hw * sp.aspect + 0.5)
        StrokeEll(vg, sx, sy + bob, hw * 0.62, hl * 0.48, P.foam, 130)
        if UIKit.Draw(vg, "vehicle_" .. vTier, sx - floor(hw * 0.5), sy - floor(hl * 0.5) + bob, hw, hl, 1) then
            return
        end
    end
    local W, L = floor(2.4 * ppm_), floor(2.4 * ppm_)
    StrokeEll(vg, sx, sy + bob, W * 0.72, L * 0.56, P.foam, 140)
    Rect(vg, sx - floor(W / 2) + 2, sy - floor(L / 2) + 4 + bob, W, L, P.shadow, 95)
    Rect(vg, sx - floor(W / 2) - 1, sy - floor(L / 2) - 1 + bob, W + 2, L + 2, P.outline)
    Rect(vg, sx - floor(W / 2), sy - floor(L / 2) + bob, W, L, P.bamboo)
    for x = -floor(W / 2) + 4, floor(W / 2) - 4, 5 do
        Rect(vg, sx + x, sy - floor(L / 2) + bob, 1, L, P.bambooDark)
    end
    Rect(vg, sx - floor(W / 2), sy - 6 + bob, W, 3, P.wood)
    Rect(vg, sx - floor(W / 2), sy + 4 + bob, W, 3, P.wood)
end

local function DrawFlipSprite(vg, key, cx, cy, w, h, dir, alpha)
    nvgSave(vg)
    nvgTranslate(vg, cx, cy)
    nvgScale(vg, ((dir or 1) < 0) and -1 or 1, 1)
    local ok = UIKit.Draw(vg, key, -w * 0.5, -h * 0.5, w, h, alpha or 1)
    nvgRestore(vg)
    return ok
end

local function DrawIslandNode(vg, n)
    local nx, ny = World.ToScreen(n.x, n.y)
    if not OnScreen(nx, ny, 64) then return end
    if n.taken then
        -- 采集后保留对应像素残迹（树桩 / 碎岩 / 修剪灌木 / 开盖空箱）
        if n.kind == "palm" then
            local s = max(20, floor(1.6 * ppm_))
            if not UIKit.Draw(vg, "icon_isl_stump", nx - floor(s * 0.5), ny - floor(s * 0.72), s, s, 1) then
                Ell(vg, nx + 2, ny + 2, 7, 4, P.sandWet, 140)
                Rect(vg, nx - 4, ny - 5, 8, 7, P.outline)
                Rect(vg, nx - 3, ny - 4, 6, 5, P.palmTrunkDark)
            end
        elseif n.kind == "rock" then
            local s = max(20, floor(1.8 * ppm_))
            if not UIKit.Draw(vg, "icon_isl_rock_mined", nx - floor(s * 0.5), ny - floor(s * 0.65), s, s, 1) then
                Ell(vg, nx, ny, 5, 3, P.sandWet, 150)
                Rect(vg, nx - 2, ny - 1, 2, 2, P.rockDark, 170)
            end
        elseif n.kind == "bush" then
            local s = max(20, floor(1.8 * ppm_))
            if not UIKit.Draw(vg, "icon_isl_bush_picked", nx - floor(s * 0.5), ny - floor(s * 0.68), s, s, 1) then
                Ell(vg, nx, ny, 6, 4, P.leafDark, 180)
            end
        elseif n.kind == "chest" then
            Rect(vg, nx - 7, ny - 6, 14, 10, P.outline)
            Rect(vg, nx - 6, ny - 5, 12, 8, OLD_WOOD_DARK)
            Rect(vg, nx - 4, ny - 3, 8, 4, P.shadow)
        elseif n.kind == "clue" then
            Ell(vg, nx, ny, 8, 4.5, P.sandWet, 195)
            Ell(vg, nx, ny + 0.5, 5, 2.5, { 72, 54, 38 }, 155)
        else
            Ell(vg, nx, ny, 6, 3, P.sandWet, 150)
        end
        return
    end
    if n.kind == "palm" then
        local sway = sin(t_ * 1.4 + n.id) * 1.2
        local s = max(38, floor(3.7 * ppm_))
        Ell(vg, nx + 2, ny + 2, floor(s * 0.28), floor(s * 0.14), P.shadow, 70)
        if not UIKit.Draw(vg, "icon_isl_palm", floor(nx - s * 0.5 + sway * 0.5), floor(ny - s * 0.86), s, s, 1) then
            Palm(vg, nx, ny, 3.6, ((n.id % 2 == 0) and 0.18 or -0.18), n.id)
        end
    elseif n.kind == "chest" then
        local s = max(24, floor(2.0 * ppm_))
        Ell(vg, nx + 1, ny + 2, floor(s * 0.4), floor(s * 0.2), P.shadow, 85)
        if not UIKit.Draw(vg, "icon_dive_chest", nx - floor(s * 0.5), ny - floor(s * 0.72), s, s, 1) then
            DrawDeckCrate(vg, nx, ny)
        end
        local sp = 140 + floor(sin(t_ * 4 + n.id) * 90)
        Rect(vg, nx - 6, ny - floor(s * 0.65), 2, 2, P.gold, sp)
        Rect(vg, nx + 5, ny - floor(s * 0.5), 2, 2, P.foam, sp)
    elseif n.kind == "rock" then
        local s = max(24, floor(2.2 * ppm_))
        Ell(vg, nx + 1, ny + 2, floor(s * 0.42), floor(s * 0.22), P.shadow, 80)
        if not UIKit.Draw(vg, "icon_isl_rock", nx - floor(s * 0.5), ny - floor(s * 0.72), s, s, 1) then
            Ell(vg, nx, ny, 10, 7, P.rockDark)
        end
    elseif n.kind == "bush" then
        local s = max(24, floor(2.1 * ppm_))
        Ell(vg, nx + 1, ny + 2, floor(s * 0.38), floor(s * 0.2), P.shadow, 75)
        if not UIKit.Draw(vg, "icon_isl_bush", nx - floor(s * 0.5), ny - floor(s * 0.72), s, s, 1) then
            Ell(vg, nx, ny, 8, 7, P.leafDark)
        end
    elseif n.kind == "clue" then
        -- 潮塘式赶海线索点：冒泡气孔 / 隆起沙包 / 蟹洞礁缝
        local pulse = (t_ * 1.4 + n.id * 0.37) % 1
        if n.clueType == "bubble_vent" then
            Ell(vg, nx, ny, 9, 5, P.sandWet, 185)
            Ell(vg, nx, ny, 3.5, 2, { 42, 74, 96 }, 210)
            StrokeEll(vg, nx, ny, 4 + pulse * 8, 2 + pulse * 4, { 184, 240, 255 }, floor(220 * (1 - pulse)))
            local by = ny - 3 - pulse * 10
            Ell(vg, nx + sin(t_ * 6 + n.id) * 2, by, 2.2, 2.2, { 224, 250, 255 }, floor(230 * (1 - pulse * 0.6)))
        elseif n.clueType == "crab_hole" then
            Ell(vg, nx, ny, 10, 5.5, P.sandWet, 190)
            Ell(vg, nx, ny, 5, 3, { 46, 30, 20 }, 225)
            local peek = max(0, sin(t_ * 3.0 + n.id)) * 2.5
            Rect(vg, nx - 4, ny - 2 - peek, 3, 2, { 228, 86, 56 }, 235)
            Rect(vg, nx + 2, ny - 2 - peek, 3, 2, { 228, 86, 56 }, 235)
        else
            Ell(vg, nx, ny + 1, 10, 5.5, P.sandWet, 180)
            Ell(vg, nx, ny - 1, 8, 4.5, P.sandHi, 245)
            Rect(vg, nx - 2, ny - 2, 2, 2, P.gold, floor(140 + 100 * sin(t_ * 4 + n.id)))
            StrokeEll(vg, nx, ny - 1, 9 + pulse * 4, 5 + pulse * 2.5, P.gold, floor(145 * (1 - pulse)))
        end
    else
        local s = max(24, floor(2.2 * ppm_))
        if not UIKit.Draw(vg, "icon_isl_sand", nx - floor(s * 0.5), ny - floor(s * 0.62), s, s, 1) then
            Ell(vg, nx, ny, 10, 6, P.sand)
        end
    end
end

local islRenderList_ = {}
local ISL_SEA_OUTER = { 40, 109, 169 }
local function DrawIslandScene(vg)
    -- 1. 按当前岛屿生态动态选择外海色与 16-bit 像素全岛地形底图
    local prof = Island.GetActiveProfile and Island.GetActiveProfile() or { bgKey = "scene_island_bg", seaColor = ISL_SEA_OUTER, biomeType = "beach" }
    Rect(vg, 0, 0, cw_, ch_, prof.seaColor or ISL_SEA_OUTER)
    DrawWaterMarks(vg)
    local bx0, by0 = World.ToScreen(-14.2, 14.2)
    local bx1, by1 = World.ToScreen(14.2, -14.2)
    local hasBgTex = UIKit.Draw(vg, prof.bgKey or "scene_island_bg", bx0, by0, bx1 - bx0, by1 - by0, 1)
    if not hasBgTex then
        hasBgTex = UIKit.Draw(vg, "scene_island_bg", bx0, by0, bx1 - bx0, by1 - by0, 1)
    end
    if not hasBgTex then
        DrawOcean(vg)
        DrawWaterMarks(vg)
        local cx, cy = World.ToScreen(0, 0)
        local R = BIG_ISL_R * ppm_
        Glow(vg, cx, cy, R * 0.85, R * 1.45, P.shallow, 200)
        Poly(vg, cx, cy, BIG_SHALLOW, ppm_, 0, 0, P.shallow, 215)
        Surf(vg, cx, cy, BIG_SAND, ppm_, 240, 17, 6)
        Poly(vg, cx, cy, BIG_SAND, ppm_, 0, 0, P.sand)
        Poly(vg, cx, cy, BIG_GRASS, ppm_, 0, 0, P.grass)
    end
    DrawRainOceanSurface(vg, true)

    -- 2. 南岸泊船木栈桥 & 停靠在栈桥左侧的竹木筏（避让右下角按键群）
    DrawDockedMiniRaft(vg, -2.5, -9.5)
    do
        local sx, sy = World.ToScreen(0, -8.8)
        local ps = max(42, floor(3.4 * ppm_))
        if not UIKit.Draw(vg, "icon_isl_pier", sx - floor(ps * 0.5), sy - floor(ps * 0.48), ps, ps, 1) then
            local pwW, pwH = floor(2.4 * ppm_), floor(2.8 * ppm_)
            Rect(vg, sx - floor(pwW / 2), sy - floor(pwH / 2), pwW, pwH, P.wood)
        end
        if Island.NearDock() then
            StrokeEll(vg, sx, sy, ps * 0.56, ps * 0.36, P.gold, 210)
        end
    end

    -- 3. 生态专属实景地标互动据点 + Y 排序资源节点 & 玩家角色
    Island.EnsureNodes()
    local p = Island.player
    local count = 0
    for _, n in ipairs(State.data.island.nodes) do
        count = count + 1
        islRenderList_[count] = { y = n.y, kind = "node", node = n }
    end
    for _, lm in ipairs(Island.GetLandmarks and Island.GetLandmarks() or {}) do
        count = count + 1
        islRenderList_[count] = { y = lm.y, kind = "landmark", lm = lm }
    end
    if prof.biomeType == "beach" or prof.biomeType == "lighthouse" then
        for _, pxOff in ipairs({ -1.6, 4.4 }) do
            count = count + 1
            islRenderList_[count] = { y = 8.2, kind = "pillar", x = pxOff }
        end
    end
    count = count + 1
    islRenderList_[count] = { y = p.y, kind = "player" }
    for i = count + 1, #islRenderList_ do islRenderList_[i] = nil end
    table.sort(islRenderList_, function(a, b) return a.y > b.y end)

    local nearLm = Island.NearestLandmark and Island.NearestLandmark()
    for i = 1, count do
        local item = islRenderList_[i]
        if item.kind == "player" then
            local px, py = World.ToScreen(p.x, p.y)
            local view = (math.sin(p.face) > 0.55) and "back" or "front"
            local dir = (math.cos(p.face) < -0.05) and -1 or 1
            DrawHeroine(vg, px, py, view, dir, "idle")
        elseif item.kind == "pillar" then
            local px, py = World.ToScreen(item.x, 8.2)
            local ps = max(26, floor(2.4 * ppm_))
            if not UIKit.Draw(vg, "icon_isl_pillar", px - floor(ps * 0.5), py - floor(ps * 0.8), ps, ps, 1) then
                Rect(vg, px - 5, py - 21, 10, 22, P.rockDark)
            end
        elseif item.kind == "landmark" then
            local lm = item.lm
            local lx, ly = World.ToScreen(lm.x, lm.y)
            local ls = max(46, floor(2.9 * ppm_))
            if lm.done then
                Glow(vg, lx, ly - floor(ls * 0.3), ls * 0.25, ls * 0.72, { 112, 238, 178 }, 155)
            end
            if nearLm and nearLm.id == lm.id then
                StrokeEll(vg, lx, ly + 4, ls * 0.45, ls * 0.28, P.gold, 235)
            end
            Icons.Draw(vg, lm.icon, lx - floor(ls * 0.5), ly - floor(ls * 0.78), ls, ls, 1)
        else
            DrawIslandNode(vg, item.node)
        end
    end
    if Island.lightningRing and Island.lightningRing.active then
        local lr = Island.lightningRing
        local lx, ly = World.ToScreen(lr.x, lr.y)
        local rad = (lr.r or 2.2) * ppm_
        StrokeEll(vg, lx, ly, rad, rad * 0.62, { 128, 224, 255 }, 225)
        UIKit.DrawSpriteFrame(vg, "vfx_lightning", lx - floor(rad * 0.65), ly - floor(rad * 0.9), floor(rad * 1.3), floor(rad * 1.3), t_, 0.9)
    end

    -- 可采集目标金环与浮动小箭头
    local near = Island.NearestNode()
    if near then
        local nx, ny = World.ToScreen(near.x, near.y)
        local k = (t_ * 1.2) % 1
        StrokeEll(vg, nx, ny, 14 + k * 6, 8 + k * 4, P.gold, 230 * (1 - k * 0.5))
        local bob = floor(sin(t_ * 4) * 2 + 0.5)
        local aw = Sprites.Size("arrow")
        Sprites.Draw(vg, "arrow", nx - floor(aw / 2), ny - 26 + bob, false, 1, 255)
    end
    DrawRainDeckSplashes(vg, true)
    DrawLight(vg)
    DrawDayNightWeather(vg, true)
end

-- ===========================================================================
-- 13. 横版像素水下沉船寻宝场景（World.mode == "dive"）
-- ===========================================================================
local function DrawSideShark(vg, sx, sy, dir)
    local flip = (dir or 1) < 0
    local dx = flip and -1 or 1
    Ell(vg, sx, sy + 2, 16, 6, P.outline)
    Ell(vg, sx, sy + 1, 15, 5, P.shark)
    Ell(vg, sx, sy + 3, 11, 3, P.canvasShade)
    -- 尾鳍
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx - 13 * dx, sy)
    nvgLineTo(vg, sx - 21 * dx, sy - 7)
    nvgLineTo(vg, sx - 17 * dx, sy)
    nvgLineTo(vg, sx - 20 * dx, sy + 6)
    nvgClosePath(vg)
    nvgFillColor(vg, RGBA(P.shark)); nvgFill(vg)
    -- 背鳍
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx - 3 * dx, sy - 3)
    nvgLineTo(vg, sx - 6 * dx, sy - 11)
    nvgLineTo(vg, sx + 4 * dx, sy - 3)
    nvgClosePath(vg)
    nvgFillColor(vg, RGBA(P.sharkFin)); nvgFill(vg)
    Rect(vg, sx + 8 * dx, sy - 1, 2, 2, P.outline)
    Rect(vg, sx + 9 * dx, sy - 1, 1, 1, P.foam)
end

local function DrawHeroDiver(vg, sx, sy, face, kickT, invuln)
    if invuln > 0 and Dive.time > 1.2 and floor(invuln * 14) % 2 == 0 then return end
    local flip = (face or 1) < 0
    local dx = flip and -1 or 1
    local kick = floor(sin(kickT or 0) * 3 + 0.5)
    Glow(vg, sx, sy - 2, 2, 16, P.shallowHi, 75)
    -- 脚蹼
    Rect(vg, sx - 13 * dx - (flip and 4 or 0), sy - 2 + kick, 6, 3, P.outline)
    Rect(vg, sx - 12 * dx - (flip and 2 or 0), sy - 1 + kick, 4, 2, P.coral)
    Rect(vg, sx - 11 * dx - (flip and 4 or 0), sy + 2 - kick, 6, 3, P.outline)
    -- 黄色氧气瓶背罐
    Rect(vg, sx - 6 * dx - 2, sy - 7, 7, 4, P.outline)
    Rect(vg, sx - 6 * dx - 1, sy - 6, 5, 2, P.gold)
    -- 水手服潜水身躯
    Rect(vg, sx - 8, sy - 4, 16, 9, P.outline)
    Rect(vg, sx - 7, sy - 3, 14, 7, P.navy)
    Rect(vg, sx - 5, sy - 3, 10, 4, P.shirt)
    Rect(vg, sx + 2 * dx - 1, sy - 3, 3, 3, P.scarf)
    -- 头部 + 黄色护目潜水镜
    Ell(vg, sx + 5 * dx, sy - 6, 6, 6, P.outline)
    Ell(vg, sx + 5 * dx, sy - 6, 5, 5, P.skin)
    Rect(vg, sx + 2 * dx - 2, sy - 11, 8, 3, P.hair)
    Rect(vg, sx + 6 * dx - 2, sy - 8, 6, 4, P.outline)
    Rect(vg, sx + 6 * dx - 1, sy - 7, 4, 2, P.glass)
    Rect(vg, sx + 6 * dx - 1, sy - 9, 4, 1, P.gold)
    -- 划水手臂
    Rect(vg, sx + 4 * dx - 2, sy + 2 + floor(kick * 0.5), 5, 3, P.skinShade)
end

local DIVE_VISUALS = {
    shallow = { bg = "scene_dive_bg",         wreck = "scene_dive_wreck",        top = { 201, 243, 241 }, bot = { 195, 165, 112 } },
    kelp    = { bg = "scene_dive_bg_kelp",    wreck = "scene_dive_wreck_sub",    top = { 198, 242, 228 }, bot = { 164, 152, 98 } },
    volcano = { bg = "scene_dive_bg_volcano", wreck = "scene_dive_wreck_temple", top = { 112, 98, 96 },   bot = { 62, 42, 40 } },
    abyss   = { bg = "scene_dive_bg_abyss",   wreck = "scene_dive_wreck_ghost",  top = { 34, 62, 108 },   bot = { 148, 198, 228 } },
}

local function DrawDiveScene(vg)
    -- 1. 按沉船所属海域动态切换 4 套 16-bit 深海峡谷底图与奇观沉船
    local dVis = DIVE_VISUALS[Dive.biome or "shallow"] or DIVE_VISUALS.shallow
    Rect(vg, 0, 0, cw_, ch_, P.seaFar)
    local bgX0, bgY0 = World.ToScreen(-13.5, 2.6)
    local bgX1, bgY1 = World.ToScreen(13.5, -19.4)
    local _, surfY = World.ToScreen(0, 0)
    if bgY0 > 0 then
        Rect(vg, 0, 0, cw_, math.ceil(bgY0) + 1, dVis.top)
    end
    if bgY1 < ch_ then
        Rect(vg, 0, floor(bgY1) - 1, cw_, ch_ - floor(bgY1) + 2, dVis.bot)
    end
    local hasDiveBg = UIKit.Draw(vg, dVis.bg, bgX0, bgY0, bgX1 - bgX0, bgY1 - bgY0, 1)
    if not hasDiveBg then hasDiveBg = UIKit.Draw(vg, "scene_dive_bg", bgX0, bgY0, bgX1 - bgX0, bgY1 - bgY0, 1) end
    if not hasDiveBg then
        nvgBeginPath(vg)
        nvgRect(vg, 0, 0, cw_, ch_)
        nvgFillPaint(vg, nvgLinearGradient(vg, 0, 0, 0, ch_, RGBA(P.seaMid, 240), RGBA(P.seaFar, 255)))
        nvgFill(vg)
        local _, floorY = World.ToScreen(0, -16.8)
        local fb = max(0, floor(floorY))
        if fb < ch_ then
            Rect(vg, 0, fb, cw_, ch_ - fb + 10, P.sand)
        end
    end

    -- 2. 轻量动态光柱与远景小鱼剪影
    for i = 0, 2 do
        local rx = World.ToScreen(-5.5 + i * 5.2 + sin(t_ * 0.35 + i) * 0.6, 0)
        nvgBeginPath(vg)
        nvgMoveTo(vg, rx - 10, max(-10, surfY))
        nvgLineTo(vg, rx + 10, max(-10, surfY))
        nvgLineTo(vg, rx + 36, ch_)
        nvgLineTo(vg, rx + 2, ch_)
        nvgClosePath(vg)
        nvgFillColor(vg, RGBA(P.shallowHi, 16))
        nvgFill(vg)
    end
    rbReset(1)
    for i = 1, 7 do
        local fx = ((i * 5.3 + t_ * (0.45 + (i % 3) * 0.2)) % 24) - 12
        local fy = -3.4 - (i % 4) * 3.1
        local sx, sy = World.ToScreen(fx, fy)
        if OnScreen(sx, sy, 20) then
            rbAdd(1, sx - 3, sy - 1, 5, 2)
            rbAdd(1, sx - 5, sy, 2, 1)
        end
    end
    rbFlush(vg, 1, { RGBA(P.under, 130) })

    -- 3. 海面座驾底面与悬垂绳梯（按当前载具等级自动缩放底壳与配色）
    do
        local rx, ry = World.ToScreen(0, 0)
        if ry > -40 and ry < ch_ + 40 then
            local vt = math.max(1, math.min(#Config.Vehicles, State.data.raft.vehicle or 1))
            local rw = floor((2.8 + vt * 0.68) * ppm_)
            local hullTop = (vt >= 6 and P.canvas) or (vt >= 4 and P.metalDark) or (vt >= 2 and P.wood) or P.bamboo
            local hullSide = (vt >= 6 and P.navyDark) or (vt == 5 and P.goldDeep) or (vt >= 3 and P.woodDark) or P.bambooSide
            Rect(vg, rx - floor(rw / 2) - 1, ry - 9, rw + 2, 11, P.outline)
            Rect(vg, rx - floor(rw / 2), ry - 8, rw, 8, hullTop)
            Rect(vg, rx - floor(rw / 2), ry - 2, rw, 3, hullSide)
            for rstep = 0, 3 do
                local ly = ry + 3 + rstep * 7
                Rect(vg, rx - 5, ly, 1, 6, P.rope)
                Rect(vg, rx + 4, ly, 1, 6, P.rope)
                Rect(vg, rx - 5, ly + 4, 10, 2, P.wood)
            end
        end
    end

    -- 4. 斜埋海沙的 16-bit 像素古沉船大件
    do
        local wx0, wy0 = World.ToScreen(-6.8, -7.2)
        local wx1, wy1 = World.ToScreen(6.8, -16.2)
        local wkKey = dVis.wreck or "scene_dive_wreck"
        if not UIKit.Draw(vg, wkKey, wx0, wy0, wx1 - wx0, wy1 - wy0, 1) then
            if not UIKit.Draw(vg, "scene_dive_wreck", wx0, wy0, wx1 - wx0, wy1 - wy0, 1) then
                Rect(vg, wx0, wy0, wx1 - wx0, wy1 - wy0, OLD_WOOD_DARK)
            end
        end
    end

    -- 5. 海床像素海带珊瑚丛 & 3 处热泉气泡喷口 + 上升气泡粒子
    do
        local ks = max(24, floor(2.2 * ppm_))
        for _, kx in ipairs({ -9.2, -5.0, -1.0, 4.4, 9.4 }) do
            local sx, sy = World.ToScreen(kx, -16.8)
            if OnScreen(sx, sy, 48) then
                local sway = sin(t_ * 1.8 + kx) * 1.5
                if not UIKit.Draw(vg, "icon_dive_kelp", floor(sx - ks * 0.5 + sway), sy - ks + 4, ks, ks, 1) then
                    Rect(vg, sx - 1, sy - 16, 3, 16, P.weed)
                end
            end
        end
    end
    do
        local vs = max(24, floor(2.0 * ppm_))
        for _, v in ipairs(Dive.vents) do
            local vx, vy = World.ToScreen(v.x, v.y)
            if OnScreen(vx, vy, 36) then
                if not UIKit.Draw(vg, "icon_dive_vent", vx - floor(vs * 0.5), vy - vs + 6, vs, vs, 1) then
                    Ell(vg, vx, vy + 1, 9, 4, P.rockDark)
                end
            end
        end
    end
    rbReset(2)
    for _, b in ipairs(Dive.bubbles) do
        if b.on then
            local bx, by = World.ToScreen(b.x, b.y)
            local sz = (b.r > 1.5) and 3 or 2
            rbAdd(1, bx - floor(sz / 2), by - floor(sz / 2), sz, sz)
            rbAdd(2, bx - floor(sz / 2), by - floor(sz / 2), 1, 1)
        end
    end
    rbFlush(vg, 2, { RGBA(P.shallowHi, 185), RGBA(P.foam, 240) })

    -- 6. 物理贴地/贴岩壁交互物（珍珠蚌张合节律 / 沉船箱与锁箱撬动进度 / 沙埋漂流瓶）
    do
        local ts = max(24, floor(1.75 * ppm_))
        for _, t in ipairs(Dive.treasures) do
            if not t.taken then
                local tx, ty = World.ToScreen(t.x, t.y)
                if OnScreen(tx, ty, 44) then
                    local sxOff = ((t.shake or 0) > 0) and floor(sin(t_ * 55) * 2) or 0
                    local texKey
                    if t.kind == "clam" then
                        local cst = Dive.GetClamState(t)
                        if cst == "open" then
                            texKey = "icon_dive_clam"
                            Glow(vg, tx, ty - 2, 2, 16, P.gold, 100)
                        elseif cst == "warn" then
                            texKey = "icon_dive_clam"
                            sxOff = floor(sin(t_ * 42) * 1.6)
                            Glow(vg, tx, ty - 2, 2, 15, P.coral, 115)
                        else
                            texKey = "icon_dive_clam_closed"
                        end
                    else
                        texKey = (t.kind == "chest" and "icon_dive_chest")
                            or (t.kind == "bottle" and "icon_dive_bottle")
                            or "icon_dive_crate"
                        if t.kind == "chest" then
                            Glow(vg, tx, ty - 2, 2, 14, P.gold, 80)
                        end
                    end
                    if not UIKit.Draw(vg, texKey, tx - floor(ts * 0.5) + sxOff, ty - floor(ts * 0.5), ts, ts, 1) then
                        Rect(vg, tx - 7 + sxOff, ty - 5, 14, 10, P.gold)
                    end
                    -- 撬箱 / 撬锁 / 拨沙分段进度条
                    if (t.work or 0) > 0 and (t.workNeed or 1) > 1 then
                        local pw = 22
                        local pct = min(1, t.work / t.workNeed)
                        Rect(vg, tx - 11, ty - floor(ts * 0.55) - 5, pw, 4, P.outline)
                        Rect(vg, tx - 10, ty - floor(ts * 0.55) - 4, floor((pw - 2) * pct), 2, P.gold)
                    end
                end
            end
        end
    end
    local nearT = Dive.NearestTreasure()
    if nearT then
        local tx, ty = World.ToScreen(nearT.x, nearT.y)
        local k = (t_ * 1.4) % 1
        local ringCol = (nearT.kind == "clam" and not Dive.IsClamOpen(nearT)) and P.coral or P.gold
        StrokeEll(vg, tx, ty, 13 + k * 6, 11 + k * 5, ringCol, 240 * (1 - k * 0.4))
        local bob = floor(sin(t_ * 4.5) * 2 + 0.5)
        local aw = Sprites.Size("arrow")
        Sprites.Draw(vg, "arrow", tx - floor(aw / 2), ty - 24 + bob, false, 1, 255)
    end

    -- 7. 三层游动鱼群（含发光灯笼鱼光晕 & 金枪鱼残血指示）+ 射叉瞄准框
    do
        for _, f in ipairs(Dive.fish) do
            if f.alive then
                local fx, fy = World.ToScreen(f.x, f.y)
                if OnScreen(fx, fy, 44) then
                    local fs = (f.sprite == "dive_fish_tuna") and max(28, floor(2.2 * ppm_)) or max(20, floor(1.55 * ppm_))
                    if f.sprite == "dive_fish_lantern" then
                        Glow(vg, fx + f.dir * floor(fs * 0.25), fy - 2, 2, 14, P.shallowHi, 110)
                    end
                    if not DrawFlipSprite(vg, "icon_" .. f.sprite, fx, fy, fs, fs, f.dir or 1, 1) then
                        Ell(vg, fx, fy, 8, 4, P.gold)
                    end
                    if (f.maxHp or 1) > 1 and (f.hp or 1) < f.maxHp then
                        Rect(vg, fx - 6, fy - floor(fs * 0.45) - 3, 12, 3, P.outline)
                        Rect(vg, fx - 5, fy - floor(fs * 0.45) - 2, floor(10 * (f.hp / f.maxHp)), 1, P.coral)
                    end
                end
            end
        end
        if not nearT and Dive.harpoon.state == "idle" then
            local aim = Dive.FindAimFish()
            if aim then
                local ax, ay = World.ToScreen(aim.x, aim.y)
                local pulse = floor(sin(t_ * 5) * 1.5 + 0.5)
                StrokeEll(vg, ax, ay, 14 + pulse, 10 + pulse, P.shallowHi, 225)
            end
        end
    end

    -- 8. 发光水母、深海鲨鱼（含击晕星环）、双帧游动潜水员与带绳鱼叉
    for _, h in ipairs(Dive.hazards) do
        local hx, hy = World.ToScreen(h.x, h.y)
        if OnScreen(hx, hy, 48) then
            if h.kind == "jelly" then
                local js = max(24, floor(1.9 * ppm_))
                Glow(vg, hx, hy, 3, 20, P.coral, 85)
                if not UIKit.Draw(vg, "icon_dive_jelly", hx - floor(js * 0.5), hy - floor(js * 0.5), js, js, 1) then
                    Ell(vg, hx, hy - 2, 8, 6, P.coral)
                end
            else
                local ss = max(32, floor(3.0 * ppm_))
                local ha = ((h.stun or 0) > 0) and 0.65 or 1.0
                if not DrawFlipSprite(vg, "icon_dive_shark", hx, hy, ss, ss, h.dir or 1, ha) then
                    DrawSideShark(vg, hx, hy, h.dir)
                end
                if (h.stun or 0) > 0 then
                    local stX = floor(sin(t_ * 9) * 8)
                    Rect(vg, hx + stX - 2, hy - 14, 3, 3, P.gold)
                    Rect(vg, hx - stX - 2, hy - 14, 3, 3, P.foam)
                end
            end
        end
    end
    do
        local dv = Dive.diver
        local dx, dy = World.ToScreen(dv.x, dv.y)
        local blinkSkip = (dv.invuln > 0 and Dive.time > 1.2 and floor(dv.invuln * 14) % 2 == 0)
        if not blinkSkip then
            local frameKey = (sin(dv.kickT or 0) >= 0) and "icon_diver_swim_1" or "icon_diver_swim_2"
            local ds = max(26, floor(2.2 * ppm_))
            Glow(vg, dx, dy, 2, 16, P.shallowHi, 70)
            if not DrawFlipSprite(vg, frameKey, dx, dy, ds, ds, dv.face or 1, 1) then
                DrawHeroDiver(vg, dx, dy, dv.face, dv.kickT, dv.invuln)
            end
        end
        local hp = Dive.harpoon
        if hp.state ~= "idle" then
            local hpx, hpy = World.ToScreen(hp.x, hp.y)
            nvgBeginPath(vg)
            nvgMoveTo(vg, dx + (dv.face or 1) * 6, dy)
            nvgLineTo(vg, hpx, hpy)
            nvgStrokeColor(vg, RGBA(P.rope, 235))
            nvgStrokeWidth(vg, 1.5)
            nvgStroke(vg)
            local hs = max(18, floor(1.45 * ppm_))
            nvgSave(vg)
            nvgTranslate(vg, hpx, hpy)
            nvgRotate(vg, math.atan(-hp.dy, hp.dx))
            if not UIKit.Draw(vg, "icon_dive_harpoon", -floor(hs * 0.5), -floor(hs * 0.5), hs, hs, 1) then
                Rect(vg, -6, -1, 12, 2, P.metal)
            end
            nvgRestore(vg)
        end
    end

    -- 8. 顶部海面波浪前景与深海暗角
    if surfY > -16 and surfY < ch_ + 16 then
        rbReset(1)
        for x = 0, cw_, 8 do
            local wy = floor(surfY + sin(t_ * 3.5 + x * 0.15) * 2)
            rbAdd(1, x, wy - 1, 6, 2)
        end
        rbFlush(vg, 1, { RGBA(P.foam, 210) })
    end
    local m = max(cw_, ch_)
    local dx, dy = World.ToScreen(Dive.diver.x, Dive.diver.y)
    local isAbyss = (Dive.biome == "abyss")
    local hasLantern = State.GetEquipBonuses and State.GetEquipBonuses().abyssSight
    local innerR = isAbyss and (hasLantern and m * 0.42 or m * 0.24) or (m * 0.45)
    local outerR = isAbyss and (hasLantern and m * 0.85 or m * 0.62) or (m * 0.85)
    local darkA = isAbyss and (hasLantern and 105 or 165) or 75
    nvgBeginPath(vg)
    nvgRect(vg, 0, 0, cw_, ch_)
    nvgFillPaint(vg, nvgRadialGradient(vg, isAbyss and dx or (cw_ * 0.5), isAbyss and dy or (ch_ * 0.5), innerR, outerR, RGBA(P.shadow, 0), RGBA(P.shadow, darkA)))
    nvgFill(vg)
end

local fxBursts_, fxPillars_, fxFishes_ = {}, {}, {}
local fxBurstNext_, fxPillarNext_, fxFishNext_ = 1, 1, 1
local MAX_BURSTS, MAX_PILLARS, MAX_FISH_ARC = 16, 4, 4
for i = 1, MAX_BURSTS do fxBursts_[i] = { on = false, kind = "water", x = 0, y = 0, t = 0, life = 0.65, s = 1 } end
for i = 1, MAX_PILLARS do fxPillars_[i] = { on = false, x = 0, y = 0, t = 0, life = 1.15, rarity = 1 } end
for i = 1, MAX_FISH_ARC do fxFishes_[i] = { on = false, x0 = 0, y0 = 0, x1 = 0, y1 = 0, t = 0, life = 0.68, icon = "fish_sardine", rarity = 1 } end

function WR.SpawnWaterBurst(wx, wy, s)
    local b = fxBursts_[fxBurstNext_]
    fxBurstNext_ = (fxBurstNext_ % MAX_BURSTS) + 1
    b.on, b.kind, b.x, b.y, b.t, b.life, b.s = true, "water", wx, wy, 0, 0.58, s or 1
end

function WR.SpawnMudBurst(wx, wy, s)
    local b = fxBursts_[fxBurstNext_]
    fxBurstNext_ = (fxBurstNext_ % MAX_BURSTS) + 1
    b.on, b.kind, b.x, b.y, b.t, b.life, b.s = true, "mud", wx, wy, 0, 0.62, s or 1
end

function WR.SpawnPillar(wx, wy, rarity)
    if (rarity or 1) < 2 then return end
    local p = fxPillars_[fxPillarNext_]
    fxPillarNext_ = (fxPillarNext_ % MAX_PILLARS) + 1
    p.on, p.x, p.y, p.t, p.life, p.rarity = true, wx, wy, 0, 1.15, rarity or 2
end

function WR.SpawnFlyingFish(wx, wy, iconKind, rarity)
    local f = fxFishes_[fxFishNext_]
    fxFishNext_ = (fxFishNext_ % MAX_FISH_ARC) + 1
    local tx, ty = World.raft.x, World.raft.y
    if World.mode == "island" then tx, ty = Island.player.x, Island.player.y end
    f.on, f.x0, f.y0, f.x1, f.y1 = true, wx, wy, tx, ty
    f.t, f.life, f.icon, f.rarity = 0, 0.66, iconKind or "fish_sardine", rarity or 1
end

local function StepAndDrawWorldFx(vg, dt)
    for i = 1, MAX_BURSTS do
        local b = fxBursts_[i]
        if b.on then
            b.t = b.t + dt
            if b.t >= b.life then
                b.on = false
            else
                local k = b.t / b.life
                local sx, sy = World.ToScreen(b.x, b.y)
                local col = (b.kind == "mud") and { 196, 152, 92 } or { 216, 246, 255 }
                StrokeEll(vg, sx, sy, (6 + k * 18) * b.s, (3 + k * 10) * b.s, col, floor(220 * (1 - k)))
                for j = 1, 6 do
                    local a = j * (TAU / 6) + 0.3
                    local d = (4 + k * 18) * b.s
                    local px = sx + cos(a) * d
                    local py = sy + sin(a) * d * 0.55 - sin(k * math.pi) * 14 * b.s
                    Rect(vg, px - 1.5, py - 1.5, 3, 3, col, floor(235 * (1 - k)))
                end
            end
        end
    end
    for i = 1, MAX_PILLARS do
        local p = fxPillars_[i]
        if p.on then
            p.t = p.t + dt
            if p.t >= p.life then
                p.on = false
            else
                local k = p.t / p.life
                local a = sin(k * math.pi)
                local sx, sy = World.ToScreen(p.x, p.y)
                local col = (p.rarity >= 4) and { 255, 212, 72 } or ((p.rarity >= 3) and { 192, 128, 255 } or { 86, 232, 198 })
                local bw = 12 + a * 10
                nvgBeginPath(vg)
                nvgRect(vg, sx - bw * 0.5, sy - 110, bw, 114)
                nvgFillPaint(vg, nvgLinearGradient(vg, sx, sy - 110, sx, sy, RGBA(col, 0), RGBA(col, floor(155 * a))))
                nvgFill(vg)
            end
        end
    end
    for i = 1, MAX_FISH_ARC do
        local f = fxFishes_[i]
        if f.on then
            f.t = f.t + dt
            if f.t >= f.life then
                f.on = false
            else
                local k = f.t / f.life
                local wx = f.x0 + (f.x1 - f.x0) * k
                local wy = f.y0 + (f.y1 - f.y0) * k
                local sx, sy = World.ToScreen(wx, wy)
                sy = sy - sin(k * math.pi) * 38
                Icons.Draw(vg, f.icon, sx - 12, sy - 12, 24, 24, 1)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 总入口：在像素画布上画整个世界（w×h 画布像素，原点 0,0）
-- ---------------------------------------------------------------------------
function WR.DrawWorld(vg, w, h)
    World.SetView(0, 0, w, h)
    cw_, ch_ = w, h
    ppm_ = World.view.ppm
    hk_ = Config.View.heightK * ppm_
    t_ = World.time
    WR.handX, WR.handY = nil, nil
    if WR.tapPulse.t > 0 then
        WR.tapPulse.t = max(0, WR.tapPulse.t - 0.016)
    end
    if World.mode == "dive" then
        DrawDiveScene(vg)
        return
    end
    local qt, qa = DayNight.quakeT or 0, DayNight.quakeAmp or 0
    local shx, shy = 0, 0
    if qt > 0 and qa > 0 then
        local decay = min(1, qt / 0.25)
        shx = floor(sin(t_ * 78) * qa * decay + 0.5)
        shy = floor(cos(t_ * 64 + 1.1) * qa * 0.8 * decay + 0.5)
    end
    nvgSave(vg)
    if shx ~= 0 or shy ~= 0 then nvgTranslate(vg, shx, shy) end
    if World.mode == "island" then
        DrawIslandScene(vg)
        StepAndDrawWorldFx(vg, 0.016)
        nvgRestore(vg)
        return
    end
    DrawOcean(vg)
    DrawCurrents(vg)
    DrawSeaLife(vg)
    DrawIsland(vg)
    DrawLighthousesAndEncounters(vg)
    DrawWaterMarks(vg)
    for i, rk in ipairs(Config.World.rocks) do DrawRock(vg, rk, i) end
    for i, wk in ipairs(Config.World.wrecks) do DrawWreck(vg, wk, i) end
    DrawWakeAndSplash(vg)
    DrawRainOceanSurface(vg, false)
    DrawDebris(vg)
    EventView.ocean(vg,World,ppm_)
    DrawExtraTiles(vg)
    DrawRaft(vg)
    DrawBuiltFacilities(vg)
    DrawVesselUpperOverlay(vg)
    DrawBuildGhost(vg)
    DrawShark(vg)
    DrawMerchantBoat(vg)
    DrawRainDeckSplashes(vg, false)
    DrawFishing(vg)
    DrawHook(vg)
    StepAndDrawWorldFx(vg, 0.016)
    DrawMarker(vg)
    DrawGulls(vg)
    DrawCloudShadows(vg)
    DrawLight(vg)
    DrawDayNightWeather(vg, false)
    nvgRestore(vg)
    DrawIslandHint(vg)
end

--- UI 层叠加（清晰文字）：小岛 / 宝藏 / 回航距离
function WR.DrawOverlay(vg)
    if World.mode ~= "ocean" then return end
    local list = (WR.hints and #WR.hints > 0) and WR.hints or (WR.hint and { WR.hint } or nil)
    if not list then return end
    local u = World.ui
    local face = (UI.Theme and UI.Theme.FontFace) and UI.Theme.FontFace("sans", "bold") or "sans"
    nvgFontFace(vg, face)
    nvgFontSize(vg, 12)
    nvgTextAlign(vg, ALIGN_CENTER + ALIGN_MIDDLE)
    local maxW = (cw_ or 180) * (u.s or 2)
    local prevX, prevY = -999, -999
    for _, hint in ipairs(list) do
        local x = max(u.ox + 34, min(u.ox + maxW - 34, u.ox + (hint.x + 0.5) * u.s))
        local y = u.oy + hint.y * u.s
        if math.abs(y - prevY) < 14 and math.abs(x - prevX) < 52 then
            y = prevY + 15
        end
        prevX, prevY = x, y
        local txt = (hint.prefix or "") .. hint.dist .. "m"
        nvgFillColor(vg, RGBA(P.outline, 230))
        nvgText(vg, x + 1, y + 1.5, txt)
        nvgFillColor(vg, RGBA(P.foam))
        nvgText(vg, x, y, txt)
    end
end

--- 画布倍率（与 PixelCanvas.PickK 一致）
local function PickK(physW, physH)
    local target = Config.View.pixelTarget or 300
    return max(2, floor(min(physW, physH) / target + 0.5))
end

--- 兜底：没有像素画布（单测 / 渲染目标不可用）时直接在 UI 上下文里放大绘制
function WR.Draw(vg, l)
    local physW = (graphics and graphics:GetWidth()) or l.w
    local physH = (graphics and graphics:GetHeight()) or l.h
    local k = PickK(physW, physH)
    local s = k * l.w / max(1, physW)
    local w, h = math.ceil(l.w / s), math.ceil(l.h / s)
    World.ui.ox, World.ui.oy, World.ui.s = l.x, l.y, s
    nvgSave(vg)
    nvgScissor(vg, l.x, l.y, l.w, l.h)
    nvgTranslate(vg, l.x, l.y)
    nvgScale(vg, s, s)
    WR.DrawWorld(vg, w, h)
    nvgRestore(vg)
    WR.DrawOverlay(vg)
end

-- ---------------------------------------------------------------------------
-- 全屏世界视图控件（放在 UI 根节点第一个子节点，位于 HUD 之下）
-- 有像素画布时：世界已由画布画好，这里只登记 画布像素 → UI 像素 的映射并叠加文字
-- ---------------------------------------------------------------------------
local WorldView = UI.Widget:Extend("SeaWorldView")

function WorldView:Init(props)
    props = props or {}
    props.position = "absolute"
    props.left, props.top = 0, 0
    props.width, props.height = "100%", "100%"
    props.pointerEvents = "auto"
    props.onClick = function(_, e)
        if WR.onTap and e then
            WR.onTap(e.x or e.clientX, e.y or e.clientY)
        end
    end
    UI.Widget.Init(self, props)
end

function WorldView:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if World.OnPalm() then
        PalmUI.overlay(nvg, l)
        return
    end
    local c = WR.canvas
    if c and c.physW and c.physW > 0 then
        World.ui.ox, World.ui.oy, World.ui.s = l.x, l.y, c.k * l.w / c.physW
        WR.DrawOverlay(nvg)
    else
        WR.Draw(nvg, l)
    end
    EventView.sea(nvg,l,World)
end

WR.View = WorldView

return WR
