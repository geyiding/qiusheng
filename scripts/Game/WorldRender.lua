-- ============================================================================
-- Game/WorldRender.lua · 2D 俯视海面的 NanoVG 绘制
--
-- 美术方向：清透扁平插画 · 治愈系（策划方案 §8 为准）
--   · 形体：圆润几何形，三色上色（底色 / 左上亮面 / 右下暗面），同色系深一档描边，不用纯黑
--   · 水面：扁平分层的蓝 + 缓慢漂移的白色波纹线；所有浮在水上的东西都有一圈白色浪花边
--   · 光影：光源固定左上，硬边投影落在右下（深海蓝 + 低 Alpha），不做模糊
--   · 生命感：水下鱼群 / 海龟剪影、海鸥、云影、筏上的小猫伙伴
--
-- 投影规则（全游戏统一）：
--   · 地面/水面：纯俯视，1 米 = ppm 像素（竖屏约 39px）
--   · 有高度的部分：屏幕上移 高度 × heightK × ppm（桅杆、木箱侧面、角色、椰子树）
-- 绘制顺序：海面 → 深浅色块 → 水下生物 → 小岛 → 波纹/闪光 → 礁石/沉船 → 尾迹/水花
--          → 漂流物 → 木筏（甲板物件按 y 排序）→ 绳钩 → 目标标记 → 海鸥 → 云影 → 光照/暗角 → 屏幕外指示
--
-- 全部为程序化矢量绘制：无贴图依赖、任意分辨率清晰、颜色与动画都可参数化。
-- 新增物件时请复用本文件的 Foam / Shadow 工具函数与 Config.Palette，保持统一画风。
-- ============================================================================

local UI = require("urhox-libs/UI")
local Config = require("Game/Config")
local World = require("Game/World")

local WR = {}

local P = Config.Palette
local sin, cos, floor, min, max, pi, sqrt = math.sin, math.cos, math.floor, math.min, math.max, math.pi, math.sqrt

local ROUND = NVG_ROUND or 1
local CW = NVG_CW or 2
local ALIGN_CENTER = NVG_ALIGN_CENTER or 2
local ALIGN_MIDDLE = NVG_ALIGN_MIDDLE or 16

WR.showIslandHint = false     -- 由 main 根据任务进度打开
WR.drawCount = 0              -- 调试：每帧绘制的物件数

-- 浮在水面上的物体“半径”（米）：目标标记共用
local FLOAT_R = { plank = 0.8, crate = 0.55, barrel = 0.55, coconut = 0.42, leaves = 0.7 }

-- ---------------------------------------------------------------------------
-- 工具
-- ---------------------------------------------------------------------------
local function A(a)
    a = floor(a + 0.5)
    if a < 0 then return 0 elseif a > 255 then return 255 end
    return a
end

local function C(c, a)
    return nvgRGBA(c[1], c[2], c[3], A(a or 255))
end

--- 确定性哈希 → [0,1]，按网格坐标生成不闪烁的随机布景
local function Hash(ix, iy, k)
    ix, iy, k = floor(ix), floor(iy), floor(k)
    local n = (ix * 374761393 + iy * 668265263 + k * 1274126177) & 0xffffffff
    n = ((n ~ (n >> 13)) * 1274126177) & 0xffffffff
    n = n ~ (n >> 16)
    return (n & 0xffff) / 65535
end

local function OnScreen(sx, sy, r)
    local v = World.view
    return sx + r > v.x and sx - r < v.x + v.w and sy + r > v.y and sy - r < v.y + v.h
end

local function Fill(vg, c, a)
    nvgFillColor(vg, C(c, a))
    nvgFill(vg)
end

local function Stroke(vg, c, w, a)
    nvgStrokeColor(vg, C(c, a))
    nvgStrokeWidth(vg, w)
    nvgStroke(vg)
end

--- 圆润的不规则闭合形（岛屿、礁石、浪花）：n 个控制点，二次曲线过中点 → 平滑
--- wob: 起伏幅度（0~0.3）；ripple/t: 随时间轻微蠕动（浪花用）
local BLOB_X, BLOB_Y = {}, {}
local function SmoothBlob(vg, cx, cy, rx, ry, seed, n, wob, t, ripple)
    n = n or 12
    for i = 1, n do
        local a = (i - 1) / n * pi * 2
        local k = 1 + (Hash(i, seed, 7) - 0.5) * 2 * (wob or 0.15)
        if ripple and ripple > 0 then k = k + sin(t * 1.6 + i * 1.9 + seed) * ripple end
        BLOB_X[i] = cx + cos(a) * rx * k
        BLOB_Y[i] = cy + sin(a) * ry * k
    end
    nvgBeginPath(vg)
    nvgMoveTo(vg, (BLOB_X[n] + BLOB_X[1]) * 0.5, (BLOB_Y[n] + BLOB_Y[1]) * 0.5)
    for i = 1, n do
        local j = i % n + 1
        nvgQuadTo(vg, BLOB_X[i], BLOB_Y[i], (BLOB_X[i] + BLOB_X[j]) * 0.5, (BLOB_Y[i] + BLOB_Y[j]) * 0.5)
    end
    nvgClosePath(vg)
end

--- 浮在水面的胶囊形物体的“浪花边 + 外扩涟漪”（在已平移旋转的局部坐标里调用）
local function FoamCapsule(vg, hw, hh, ppm, t, phase, alpha)
    alpha = alpha or 235
    local pad = ppm * 0.08
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -hw - pad, -hh - pad, (hw + pad) * 2, (hh + pad) * 2, min(hw, hh) + pad)
    Fill(vg, P.foam, alpha)
    local k = (t * 0.55 + phase) % 1
    local e = pad + ppm * (0.08 + 0.32 * k)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -hw - e, -hh - e, (hw + e) * 2, (hh + e) * 2, min(hw, hh) + e)
    Stroke(vg, P.foam, max(1, ppm * 0.035), 150 * (1 - k) * alpha / 235)
end

--- 硬边投影（胶囊）：向右下偏移
local function ShadowCapsule(vg, hw, hh, ppm, off)
    off = off or 0.14
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -hw + ppm * off, -hh + ppm * off, hw * 2, hh * 2, min(hw, hh))
    Fill(vg, P.shadow, 70)
end

-- ---------------------------------------------------------------------------
-- 1. 海面：底色 + 深浅色块
-- ---------------------------------------------------------------------------
local DEPTH_CELL = Config.World.depthCell

local function DrawOcean(vg, v)
    nvgBeginPath(vg)
    nvgRect(vg, v.x, v.y, v.w, v.h)
    nvgFillPaint(vg, nvgLinearGradient(vg, v.x, v.y, v.x, v.y + v.h, C(P.seaTop), C(P.seaBase)))
    nvgFill(vg)

    local ppm = v.ppm
    local l, r, b, tp = World.VisibleBounds(8)
    for ix = floor(l / DEPTH_CELL), floor(r / DEPTH_CELL) do
        for iy = floor(b / DEPTH_CELL), floor(tp / DEPTH_CELL) do
            local h = Hash(ix, iy, 11)
            local wx = (ix + 0.2 + Hash(ix, iy, 12) * 0.6) * DEPTH_CELL
            local wy = (iy + 0.2 + Hash(ix, iy, 13) * 0.6) * DEPTH_CELL
            local sx, sy = World.ToScreen(wx, wy)
            local rad = (4 + Hash(ix, iy, 14) * 5) * ppm
            if OnScreen(sx, sy, rad) then
                local col, a = nil, 0
                if h < 0.5 then col, a = P.seaDeep, 90 + h * 60
                elseif h > 0.78 then col, a = P.seaLight, 70 end
                if col then
                    nvgBeginPath(vg)
                    nvgEllipse(vg, sx, sy, rad, rad * 0.78)
                    nvgFillPaint(vg, nvgRadialGradient(vg, sx, sy, rad * 0.15, rad, C(col, a), C(col, 0)))
                    nvgFill(vg)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 2. 水下生物剪影：鱼群 + 海龟（深色半透明，在水面波纹之下）
-- ---------------------------------------------------------------------------
local FISH_CELL, TURTLE_CELL = 16, 36
local FISH_OFF = { { 0, 0 }, { -0.5, 0.35 }, { -0.55, -0.3 }, { -1.0, 0.05 }, { -1.1, 0.55 }, { -0.35, -0.7 } }

local function Fish(vg, x, y, ang, len, t, ph, a)
    nvgSave(vg)
    nvgTranslate(vg, x, y)
    nvgRotate(vg, ang)
    local w = sin(t * 9 + ph) * 0.25
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, 0, len * 0.5, len * 0.2)
    nvgMoveTo(vg, -len * 0.42, 0)
    nvgLineTo(vg, -len * 0.78, -len * (0.2 + w * 0.3))
    nvgLineTo(vg, -len * 0.72, len * (0.2 - w * 0.3))
    nvgClosePath(vg)
    Fill(vg, P.under, a)
    nvgRestore(vg)
end

local function Turtle(vg, x, y, ang, s, t, a)
    nvgSave(vg)
    nvgTranslate(vg, x, y)
    nvgRotate(vg, ang)
    local f = sin(t * 2.2) * 0.35
    nvgBeginPath(vg)
    for i = -1, 1, 2 do
        nvgSave(vg)
        nvgTranslate(vg, s * 0.22, i * s * 0.28)
        nvgRotate(vg, i * (0.5 + f))
        nvgEllipse(vg, 0, i * s * 0.12, s * 0.12, s * 0.26)
        nvgRestore(vg)
        nvgSave(vg)
        nvgTranslate(vg, -s * 0.3, i * s * 0.22)
        nvgRotate(vg, i * (0.4 - f))
        nvgEllipse(vg, 0, i * s * 0.07, s * 0.07, s * 0.14)
        nvgRestore(vg)
    end
    nvgEllipse(vg, s * 0.52, 0, s * 0.14, s * 0.11)
    Fill(vg, P.under, a * 0.85)
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, 0, s * 0.42, s * 0.33)
    Fill(vg, P.under, a)
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, 0, s * 0.2, s * 0.16)
    Stroke(vg, P.seaBase, max(1, s * 0.03), a * 0.7)
    nvgRestore(vg)
end

local function DrawSeaLife(vg, ppm, t)
    local l, r, b, tp = World.VisibleBounds(4)
    for ix = floor(l / FISH_CELL), floor(r / FISH_CELL) do
        for iy = floor(b / FISH_CELL), floor(tp / FISH_CELL) do
            if Hash(ix, iy, 21) < 0.6 then
                local cx = (ix + 0.5) * FISH_CELL
                local cy = (iy + 0.5) * FISH_CELL
                local dir = Hash(ix, iy, 22) < 0.5 and 1 or -1
                local rad = 3 + Hash(ix, iy, 23) * 2.5
                local a = t * 0.16 * dir + Hash(ix, iy, 24) * 6.28
                local wx, wy = cx + cos(a) * rad, cy + sin(a) * rad * 0.7
                local sx, sy = World.ToScreen(wx, wy)
                if OnScreen(sx, sy, ppm * 2) then
                    -- 屏幕方向：世界切线 (−sin, cos·0.7)·dir，屏幕 y 取反
                    local tx, ty = -sin(a) * dir, cos(a) * 0.7 * dir
                    local ang = math.atan(-ty, tx)
                    local ca, sa = cos(ang), sin(ang)
                    local n = 4 + floor(Hash(ix, iy, 25) * 3)
                    for i = 1, n do
                        local o = FISH_OFF[i]
                        local ox, oy = o[1] * ppm * 0.8, o[2] * ppm * 0.8
                        local wig = sin(t * 2 + i * 1.3) * ppm * 0.06
                        Fish(vg, sx + ox * ca - oy * sa + wig, sy + ox * sa + oy * ca, ang, ppm * 0.42, t, i * 1.7, 78)
                    end
                end
            end
        end
    end
    for ix = floor(l / TURTLE_CELL), floor(r / TURTLE_CELL) do
        for iy = floor(b / TURTLE_CELL), floor(tp / TURTLE_CELL) do
            if Hash(ix, iy, 31) < 0.55 then
                local cx = (ix + 0.5) * TURTLE_CELL
                local cy = (iy + 0.5) * TURTLE_CELL
                local a = t * 0.05 + Hash(ix, iy, 32) * 6.28
                local wx, wy = cx + cos(a) * 7, cy + sin(a) * 5
                local sx, sy = World.ToScreen(wx, wy)
                if OnScreen(sx, sy, ppm * 2) then
                    local ang = math.atan(-(cos(a) * 5), -sin(a) * 7)
                    Turtle(vg, sx, sy, ang, ppm * 1.3, t + ix, 92)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 3. 水面波纹线 + 闪光（缓慢随洋流漂移、淡入淡出）
-- ---------------------------------------------------------------------------
local WAVE_CELL = Config.World.waveCell

local function Sparkle(vg, x, y, s, c, a)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x, y - s)
    nvgQuadTo(vg, x, y, x + s, y)
    nvgQuadTo(vg, x, y, x, y + s)
    nvgQuadTo(vg, x, y, x - s, y)
    nvgQuadTo(vg, x, y, x, y - s)
    Fill(vg, c, a)
end

local function DrawWaterMarks(vg, ppm, t)
    local cur = Config.Debris.current
    local dx, dy = cur.x * t * 0.6, cur.y * t * 0.6
    local l, r, b, tp = World.VisibleBounds(2)
    l, r, b, tp = l - dx, r - dx, b - dy, tp - dy
    nvgLineCap(vg, ROUND)
    for ix = floor(l / WAVE_CELL), floor(r / WAVE_CELL) do
        for iy = floor(b / WAVE_CELL), floor(tp / WAVE_CELL) do
            local h = Hash(ix, iy, 3)
            if h < 0.6 then
                local wx = (ix + 0.15 + Hash(ix, iy, 4) * 0.7) * WAVE_CELL + dx
                local wy = (iy + 0.15 + Hash(ix, iy, 5) * 0.7) * WAVE_CELL + dy
                local sx, sy = World.ToScreen(wx, wy)
                local life = sin(t * 0.7 + h * 40)
                if life > 0 then
                    local a = life * life * (h < 0.2 and 190 or 130)
                    local w = ppm * (0.3 + Hash(ix, iy, 6) * 0.3) * (0.8 + life * 0.2)
                    local hh = ppm * 0.11
                    nvgBeginPath(vg)
                    nvgMoveTo(vg, sx - w, sy)
                    nvgQuadTo(vg, sx - w * 0.5, sy - hh, sx, sy)
                    if h < 0.3 then nvgQuadTo(vg, sx + w * 0.5, sy - hh, sx + w, sy) end
                    Stroke(vg, P.seaLine, max(1.4, ppm * 0.055), a)
                end
            elseif h > 0.95 then
                local wx = (ix + 0.5) * WAVE_CELL + dx
                local wy = (iy + 0.5) * WAVE_CELL + dy
                local sx, sy = World.ToScreen(wx, wy)
                local tw = sin(t * 2.4 + h * 90)
                if tw > 0.3 then Sparkle(vg, sx, sy, ppm * 0.16 * tw, P.foam, 230 * tw) end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 4. 小岛（浅滩 → 浪花 → 湿沙 → 干沙 → 草地 → 椰子树）
-- ---------------------------------------------------------------------------
local PALMS = {
    { -0.30, 0.22, 3.4, 0.55 }, { 0.10, 0.40, 3.9, -0.35 }, { 0.36, 0.10, 3.0, 0.9 },
    { -0.05, -0.05, 3.6, -0.6 }, { -0.46, -0.18, 2.8, 1.2 }, { 0.28, -0.30, 3.2, 0.3 },
}
table.sort(PALMS, function(a, b) return a[2] > b[2] end)   -- 北 → 南

local CORALS = 14

local function Palm(vg, bx, by, H, lean, ppm, hk, t, idx)
    local sway = sin(t * 1.1 + idx * 1.7) * 0.05
    local tx = bx + (lean * 0.55 + sway * 2) * ppm
    local ty = by - H * hk
    -- 地面投影（落在右下）
    nvgBeginPath(vg)
    nvgEllipse(vg, tx + ppm * 1.2, by + ppm * 0.5, ppm * 1.25, ppm * 0.75)
    Fill(vg, P.shadow, 45)
    -- 树干：渐细的弧线 + 节纹
    local mx, my = bx + lean * 0.05 * ppm, by - H * hk * 0.5
    nvgBeginPath(vg)
    nvgMoveTo(vg, bx - ppm * 0.14, by)
    nvgQuadTo(vg, mx - ppm * 0.1, my, tx - ppm * 0.07, ty)
    nvgLineTo(vg, tx + ppm * 0.07, ty)
    nvgQuadTo(vg, mx + ppm * 0.1, my, bx + ppm * 0.14, by)
    nvgClosePath(vg)
    Fill(vg, P.palmTrunk)
    Stroke(vg, P.palmTrunkDark, max(1, ppm * 0.03))
    nvgBeginPath(vg)
    for k = 1, 5 do
        local f = k / 6
        local x = bx + (tx - bx) * f * f + (mx - bx) * 2 * f * (1 - f)
        local y = by + (ty - by) * f
        nvgMoveTo(vg, x - ppm * 0.1, y)
        nvgLineTo(vg, x + ppm * 0.1, y + ppm * 0.03)
    end
    Stroke(vg, P.palmTrunkDark, max(1, ppm * 0.03))
    -- 叶冠：7 片两色羽叶
    for k = 0, 6 do
        local a = k / 7 * pi * 2 + idx * 0.7 + sway
        local L = ppm * (1.45 + ((k * 3 + idx) % 3) * 0.12)
        local ex, ey = tx + cos(a) * L, ty + sin(a) * L * 0.72 + ppm * 0.25
        local nx, ny = -sin(a), cos(a) * 0.72
        local wdt = ppm * 0.32
        local mx2, my2 = (tx + ex) * 0.5, (ty + ey) * 0.5 - ppm * 0.18
        nvgBeginPath(vg)
        nvgMoveTo(vg, tx, ty)
        nvgQuadTo(vg, mx2 + nx * wdt, my2 + ny * wdt, ex, ey)
        nvgQuadTo(vg, mx2, my2, tx, ty)
        Fill(vg, P.palmLeaf)
        nvgBeginPath(vg)
        nvgMoveTo(vg, tx, ty)
        nvgQuadTo(vg, mx2 - nx * wdt, my2 - ny * wdt, ex, ey)
        nvgQuadTo(vg, mx2, my2, tx, ty)
        Fill(vg, P.palmLeafDark)
        nvgBeginPath(vg)
        nvgMoveTo(vg, tx, ty)
        nvgQuadTo(vg, mx2, my2, ex, ey)
        Stroke(vg, P.palmLeafDark, max(1, ppm * 0.03))
    end
    nvgBeginPath(vg)
    nvgCircle(vg, tx - ppm * 0.1, ty + ppm * 0.12, ppm * 0.12)
    nvgCircle(vg, tx + ppm * 0.12, ty + ppm * 0.1, ppm * 0.12)
    nvgCircle(vg, tx, ty + ppm * 0.26, ppm * 0.11)
    Fill(vg, P.coconut)
end

local function Starfish(vg, x, y, s, rot, c)
    nvgBeginPath(vg)
    for i = 0, 9 do
        local a = rot + i / 10 * pi * 2 - pi * 0.5
        local rr = (i % 2 == 0) and s or s * 0.42
        if i == 0 then nvgMoveTo(vg, x + cos(a) * rr, y + sin(a) * rr)
        else nvgLineTo(vg, x + cos(a) * rr, y + sin(a) * rr) end
    end
    nvgClosePath(vg)
    Fill(vg, c)
end

local function DrawIsland(vg, ppm, hk, t)
    local I = Config.World.island
    local cx, cy = World.ToScreen(I.x, I.y)
    local R = I.radius * ppm
    if not OnScreen(cx, cy, R * 1.8) then return end
    WR.drawCount = WR.drawCount + 1
    -- 浅滩：三层由外到内
    SmoothBlob(vg, cx, cy, R * 1.62, R * 1.5, 5, 14, 0.08)
    Fill(vg, P.shallow, 70)
    SmoothBlob(vg, cx, cy, R * 1.4, R * 1.3, 6, 14, 0.1)
    Fill(vg, P.shallow, 150)
    SmoothBlob(vg, cx, cy, R * 1.18, R * 1.1, 7, 14, 0.1)
    Fill(vg, P.shallowHi, 220)
    -- 浅滩里的珊瑚 / 小石
    for i = 1, CORALS do
        local a = i / CORALS * pi * 2 + Hash(i, 3, 41) * 0.4
        local d = R * (1.11 + Hash(i, 4, 41) * 0.05)
        local x, y = cx + cos(a) * d, cy + sin(a) * d * 0.93
        local s = ppm * (0.12 + Hash(i, 5, 41) * 0.1)
        local c = (i % 2 == 0) and P.coral2 or P.coral
        nvgBeginPath(vg)
        nvgCircle(vg, x, y, s)
        nvgCircle(vg, x + s * 1.3, y + s * 0.4, s * 0.75)
        nvgCircle(vg, x - s * 0.7, y + s * 1.0, s * 0.6)
        Fill(vg, c, 210)
    end
    -- 拍岸浪花（随时间蠕动）→ 湿沙 → 干沙
    SmoothBlob(vg, cx, cy, R * 1.06, R * 0.99, 8, 16, 0.1, t, 0.012)
    Fill(vg, P.foam, 245)
    SmoothBlob(vg, cx, cy, R * 1.0, R * 0.93, 8, 16, 0.1)
    Fill(vg, P.sandWet)
    SmoothBlob(vg, cx - R * 0.02, cy - R * 0.03, R * 0.93, R * 0.86, 8, 16, 0.1)
    Fill(vg, P.sand)
    -- 草地
    SmoothBlob(vg, cx - R * 0.04, cy - R * 0.06, R * 0.64, R * 0.58, 9, 12, 0.14)
    Fill(vg, P.grassDark)
    SmoothBlob(vg, cx - R * 0.06, cy - R * 0.1, R * 0.6, R * 0.53, 9, 12, 0.14)
    Fill(vg, P.grass)
    for i = 1, 5 do
        local a = i * 1.3
        SmoothBlob(vg, cx + cos(a) * R * 0.32, cy + sin(a) * R * 0.26, R * 0.12, R * 0.08, 20 + i, 8, 0.2)
        Fill(vg, P.grassHi, 200)
    end
    -- 沙滩小物：海星、贝壳
    Starfish(vg, cx + R * 0.72, cy + R * 0.38, ppm * 0.28, 0.3, P.coral)
    Starfish(vg, cx - R * 0.66, cy + R * 0.5, ppm * 0.22, 1.1, P.coral2)
    nvgBeginPath(vg)
    nvgCircle(vg, cx + R * 0.15, cy + R * 0.82, ppm * 0.12)
    nvgCircle(vg, cx - R * 0.3, cy + R * 0.78, ppm * 0.09)
    Fill(vg, P.foam, 230)
    for i = 1, #PALMS do
        local p = PALMS[i]
        Palm(vg, cx + p[1] * R, cy - p[2] * R, p[3], p[4], ppm, hk, t, i)
    end
end

-- ---------------------------------------------------------------------------
-- 5. 礁石 / 沉船
-- ---------------------------------------------------------------------------
local function DrawRock(vg, rk, ppm, hk, t, idx)
    local sx, sy = World.ToScreen(rk.x, rk.y)
    local R = rk.s * ppm
    if not OnScreen(sx, sy, R * 2.2) then return end
    WR.drawCount = WR.drawCount + 1
    SmoothBlob(vg, sx + ppm * 0.25, sy + ppm * 0.25, R * 1.05, R * 0.85, idx, 9, 0.18)
    Fill(vg, P.shadow, 70)
    SmoothBlob(vg, sx, sy - R * 0.08, R * 1.1, R * 0.92, idx + 9, 7, 0.22, t, 0.02)
    Fill(vg, P.foam, 240)
    local k = (t * 0.4 + idx * 0.3) % 1
    SmoothBlob(vg, sx, sy - R * 0.08, R * (1.2 + 0.45 * k), R * (1.0 + 0.4 * k), idx + 9, 7, 0.22)
    Stroke(vg, P.foam, max(1, ppm * 0.04), 150 * (1 - k))
    -- 石体：暗面 → 底色 → 亮面（左上）
    local top = sy - R * 0.45
    SmoothBlob(vg, sx, sy - R * 0.12, R, R * 0.8, idx + 9, 7, 0.22)
    Fill(vg, P.rockDark)
    SmoothBlob(vg, sx - R * 0.06, top + R * 0.15, R * 0.9, R * 0.62, idx + 9, 7, 0.22)
    Fill(vg, P.rock)
    SmoothBlob(vg, sx - R * 0.28, top, R * 0.5, R * 0.34, idx + 12, 6, 0.2)
    Fill(vg, P.rockHi)
end

local function Hull(vg, L, Wd, scale)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -L * scale, -Wd * 0.8 * scale)
    nvgLineTo(vg, L * 0.45 * scale, -Wd * scale)
    nvgQuadTo(vg, L * 1.05 * scale, -Wd * 0.4 * scale, L * 1.1 * scale, 0)
    nvgQuadTo(vg, L * 1.05 * scale, Wd * 0.4 * scale, L * 0.45 * scale, Wd * scale)
    nvgLineTo(vg, -L * scale, Wd * 0.8 * scale)
    nvgClosePath(vg)
end

local function DrawWreck(vg, w, ppm, hk, t, idx)
    local sx, sy = World.ToScreen(w.x, w.y)
    local s = w.s * ppm
    if not OnScreen(sx, sy, s * 3) then return end
    WR.drawCount = WR.drawCount + 1
    nvgSave(vg)
    nvgTranslate(vg, sx, sy)
    nvgRotate(vg, -math.rad(w.rot))
    local L, Wd = s * 1.7, s * 0.62
    nvgBeginPath(vg)
    nvgEllipse(vg, s * 0.2, s * 0.22, L * 1.02, Wd * 1.05)
    Fill(vg, P.shadow, 70)
    SmoothBlob(vg, 0, 0, L * 1.08, Wd * 1.25, idx + 30, 14, 0.08, t, 0.015)
    Fill(vg, P.foam, 235)
    local k = (t * 0.45 + idx * 0.5) % 1
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, 0, L * (1.15 + 0.25 * k), Wd * (1.35 + 0.4 * k))
    Stroke(vg, P.foam, max(1, ppm * 0.04), 140 * (1 - k))
    Hull(vg, L, Wd, 1)
    Fill(vg, P.woodDark)
    Hull(vg, L, Wd, 0.8)
    Fill(vg, P.wood)
    nvgBeginPath(vg)
    for i = -2, 2 do
        nvgMoveTo(vg, -L * 0.78, i * Wd * 0.26)
        nvgLineTo(vg, L * 0.6, i * Wd * 0.26)
    end
    Stroke(vg, P.woodDark, max(1, ppm * 0.03), 160)
    -- 沉没的半边：被海水盖住
    nvgBeginPath(vg)
    nvgMoveTo(vg, -L * 1.05, -Wd * 0.2)
    nvgQuadTo(vg, -L * 0.3, Wd * 0.4, L * 0.2, Wd * 1.1)
    nvgLineTo(vg, -L * 1.05, Wd * 1.1)
    nvgClosePath(vg)
    Fill(vg, P.seaBase, 190)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -L * 1.0, -Wd * 0.15)
    nvgQuadTo(vg, -L * 0.3, Wd * 0.45, L * 0.18, Wd * 1.05)
    Stroke(vg, P.foam, max(1.5, ppm * 0.06), 230)
    -- 断桅
    nvgBeginPath(vg)
    nvgCircle(vg, L * 0.1, -Wd * 0.1, s * 0.13)
    Fill(vg, P.woodDark)
    nvgBeginPath(vg)
    nvgMoveTo(vg, L * 0.1, -Wd * 0.1)
    nvgLineTo(vg, L * 0.75, -Wd * 1.1)
    Stroke(vg, P.wood, max(2, s * 0.12))
    nvgRestore(vg)
end

-- ---------------------------------------------------------------------------
-- 6. 尾迹 / 水花
-- ---------------------------------------------------------------------------
local function DrawWakeAndSplash(vg, ppm)
    for i = 1, #World.wake do
        local w = World.wake[i]
        if w.on then
            local k = w.t / w.life
            local sx, sy = World.ToScreen(w.x, w.y)
            local r = (0.16 + 0.42 * k) * w.s * ppm
            nvgBeginPath(vg)
            nvgEllipse(vg, sx, sy, r, r * 0.7)
            Fill(vg, P.foam, 210 * (1 - k))
        end
    end
    for i = 1, #World.splash do
        local p = World.splash[i]
        if p.on then
            local k = p.t / p.life
            local sx, sy = World.ToScreen(p.x, p.y)
            local r = (0.3 + 1.0 * k) * p.s * ppm
            nvgBeginPath(vg)
            nvgEllipse(vg, sx, sy, r, r * 0.8)
            Stroke(vg, P.foam, 1 + 3 * (1 - k), 235 * (1 - k))
            local hgt = 4 * k * (1 - k) * 0.7 * ppm * Config.View.heightK
            nvgBeginPath(vg)
            for j = 0, 5 do
                local a = j / 6 * pi * 2 + 0.4
                nvgCircle(vg, sx + cos(a) * r * 0.75, sy + sin(a) * r * 0.6 - hgt, max(1, ppm * 0.07 * (1 - k)))
            end
            Fill(vg, P.foam, 255 * (1 - k))
        end
    end
end

-- ---------------------------------------------------------------------------
-- 7. 漂流物（局部坐标，单位像素，原点 = 物体中心）
-- ---------------------------------------------------------------------------
local function Board(vg, len, wid, ppm)
    local hw, hh = len * 0.5, wid * 0.5
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -hw, -hh, len, wid, wid * 0.22)
    Fill(vg, P.wood)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -hw, -hh, len, wid * 0.42, wid * 0.2)
    Fill(vg, P.woodHi)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -hw, -hh, len, wid, wid * 0.22)
    Stroke(vg, P.woodDark, max(1, ppm * 0.03))
    nvgBeginPath(vg)
    nvgMoveTo(vg, -hw * 0.7, hh * 0.25)
    nvgQuadTo(vg, -hw * 0.1, hh * 0.05, hw * 0.35, hh * 0.3)
    nvgMoveTo(vg, -hw * 0.2, -hh * 0.35)
    nvgLineTo(vg, hw * 0.6, -hh * 0.3)
    Stroke(vg, P.woodDark, max(1, ppm * 0.022), 150)
    nvgBeginPath(vg)
    nvgCircle(vg, -hw + wid * 0.4, 0, wid * 0.08)
    nvgCircle(vg, hw - wid * 0.4, 0, wid * 0.08)
    Fill(vg, P.metal)
end

local function DrawPlank(vg, ppm, t, ph)
    local len1, w1 = 1.35 * ppm, 0.28 * ppm
    ShadowCapsule(vg, len1 * 0.5, w1 * 0.5, ppm)
    FoamCapsule(vg, len1 * 0.5, w1 * 0.5, ppm, t, ph)
    nvgSave(vg)
    nvgTranslate(vg, ppm * 0.12, ppm * 0.2)
    nvgRotate(vg, -0.42)
    ShadowCapsule(vg, 0.48 * ppm, 0.13 * ppm, ppm)
    FoamCapsule(vg, 0.48 * ppm, 0.13 * ppm, ppm, t, ph + 0.5)
    nvgRestore(vg)
    Board(vg, len1, w1, ppm)
    nvgSave(vg)
    nvgTranslate(vg, ppm * 0.12, ppm * 0.2)
    nvgRotate(vg, -0.42)
    Board(vg, 0.96 * ppm, 0.26 * ppm, ppm)
    nvgRestore(vg)
end

local function DrawCrate(vg, ppm, hk, t, ph)
    local s = 0.74 * ppm
    local h = 0.26 * hk
    local half = s * 0.5
    ShadowCapsule(vg, half, half * 0.9, ppm, 0.18)
    FoamCapsule(vg, half, half * 0.88, ppm, t, ph)
    -- 正面（南侧）
    nvgBeginPath(vg)
    nvgRect(vg, -half, half * 0.6 - h, s, h + half * 0.25)
    Fill(vg, P.woodDark)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -half, half * 0.6 - h * 0.35)
    nvgLineTo(vg, half, half * 0.6 - h * 0.35)
    Stroke(vg, P.wood, max(1, ppm * 0.03), 160)
    -- 顶面
    local ty = -half - h * 0.6
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -half, ty, s, s * 0.95, s * 0.06)
    Fill(vg, P.wood)
    nvgBeginPath(vg)
    nvgRect(vg, -half, ty, s, s * 0.3)
    Fill(vg, P.woodHi)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -half, ty + s * 0.32)
    nvgLineTo(vg, half, ty + s * 0.32)
    nvgMoveTo(vg, -half, ty + s * 0.63)
    nvgLineTo(vg, half, ty + s * 0.63)
    Stroke(vg, P.woodDark, max(1, ppm * 0.03), 170)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -half + s * 0.08, ty + s * 0.86)
    nvgLineTo(vg, half - s * 0.08, ty + s * 0.1)
    Stroke(vg, P.woodDark, max(2, ppm * 0.07))
    nvgBeginPath(vg)
    local c = s * 0.13
    nvgRect(vg, -half, ty, c, c)
    nvgRect(vg, half - c, ty, c, c)
    nvgRect(vg, -half, ty + s * 0.95 - c, c, c)
    nvgRect(vg, half - c, ty + s * 0.95 - c, c, c)
    Fill(vg, P.metal)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -half, ty, s, s * 0.95, s * 0.06)
    Stroke(vg, P.woodDark, max(1, ppm * 0.035))
end

local HOOPS = { -0.27, 0.27 }

local function DrawBarrel(vg, ppm, t, ph)
    local L, R = 0.92 * ppm, 0.29 * ppm
    ShadowCapsule(vg, L * 0.5, R, ppm)
    FoamCapsule(vg, L * 0.5, R, ppm, t, ph)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -L * 0.5, -R, L, R * 2, R * 0.5)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, -R, 0, R, C(P.woodHi), C(P.woodDark)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -L * 0.45, -R * 0.35)
    nvgLineTo(vg, L * 0.45, -R * 0.35)
    nvgMoveTo(vg, -L * 0.45, R * 0.35)
    nvgLineTo(vg, L * 0.45, R * 0.35)
    Stroke(vg, P.woodDark, max(1, ppm * 0.025), 150)
    for i = 1, #HOOPS do
        local x = HOOPS[i]
        nvgBeginPath(vg)
        nvgRect(vg, x * L - ppm * 0.04, -R, ppm * 0.08, R * 2)
        Fill(vg, P.metal)
        nvgBeginPath(vg)
        nvgRect(vg, x * L - ppm * 0.04, -R, ppm * 0.08, R * 0.5)
        Fill(vg, P.metalHi)
    end
    nvgBeginPath(vg)
    nvgEllipse(vg, L * 0.5, 0, R * 0.32, R * 0.95)
    Fill(vg, P.woodHi)
    nvgBeginPath(vg)
    nvgEllipse(vg, L * 0.5, 0, R * 0.18, R * 0.6)
    Stroke(vg, P.woodDark, max(1, ppm * 0.025), 160)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -L * 0.5, -R, L, R * 2, R * 0.5)
    Stroke(vg, P.woodDark, max(1, ppm * 0.035))
end

local NUTS = { { -0.18, 0.06, 0.17, true }, { 0.17, 0.1, 0.16, false }, { 0.0, -0.17, 0.15, false } }

local function DrawCoconuts(vg, ppm, t, ph)
    for i = 1, #NUTS do
        local n = NUTS[i]
        local x, y, r = n[1] * ppm, n[2] * ppm, n[3] * ppm
        nvgBeginPath(vg)
        nvgCircle(vg, x + ppm * 0.1, y + ppm * 0.1, r)
        Fill(vg, P.shadow, 70)
        nvgBeginPath(vg)
        nvgCircle(vg, x, y, r + ppm * 0.07)
        Fill(vg, P.foam, 235)
    end
    local k = (t * 0.55 + ph) % 1
    nvgBeginPath(vg)
    nvgCircle(vg, 0, 0, ppm * (0.42 + 0.3 * k))
    Stroke(vg, P.foam, max(1, ppm * 0.035), 140 * (1 - k))
    for i = 1, #NUTS do
        local n = NUTS[i]
        local x, y, r = n[1] * ppm, n[2] * ppm, n[3] * ppm
        nvgBeginPath(vg)
        nvgCircle(vg, x, y, r)
        Fill(vg, n[4] and P.husk or P.coconut)
        nvgBeginPath(vg)
        nvgCircle(vg, x - r * 0.3, y - r * 0.3, r * 0.45)
        Fill(vg, n[4] and P.leafGreen or P.coconutHi, 200)
        nvgBeginPath(vg)
        nvgCircle(vg, x, y, r)
        Stroke(vg, P.woodDark, max(1, ppm * 0.03))
        if not n[4] then
            nvgBeginPath(vg)
            nvgCircle(vg, x + r * 0.25, y + r * 0.1, r * 0.12)
            nvgCircle(vg, x + r * 0.5, y + r * 0.3, r * 0.12)
            nvgCircle(vg, x + r * 0.2, y + r * 0.45, r * 0.12)
            Fill(vg, P.woodDark)
        end
    end
end

local function DrawLeaves(vg, ppm, t, ph)
    local L = 1.25 * ppm
    ShadowCapsule(vg, L * 0.5, ppm * 0.2, ppm, 0.1)
    FoamCapsule(vg, L * 0.5, ppm * 0.22, ppm, t, ph, 170)
    for side = -1, 1, 2 do
        nvgBeginPath(vg)
        for i = 0, 6 do
            local x = -L * 0.45 + i * L * 0.14
            local len = ppm * (0.36 - math.abs(i - 3) * 0.05)
            nvgMoveTo(vg, x - ppm * 0.05, 0)
            nvgQuadTo(vg, x + ppm * 0.02, side * len * 0.6, x + ppm * 0.16, side * len)
            nvgQuadTo(vg, x + ppm * 0.1, side * len * 0.3, x + ppm * 0.07, 0)
        end
        Fill(vg, side < 0 and P.leafGreen or P.leafDark)
    end
    nvgBeginPath(vg)
    nvgMoveTo(vg, -L * 0.55, 0)
    nvgLineTo(vg, L * 0.5, 0)
    Stroke(vg, P.palmTrunk, max(1.5, ppm * 0.05))
end

local function DrawDebris(vg, ppm, hk, t)
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active then
            local sx, sy = World.ToScreen(s.x, s.y)
            local fr = (FLOAT_R[s.type] or 0.7) * ppm * s.scale
            if OnScreen(sx, sy, fr * 2) then
                WR.drawCount = WR.drawCount + 1
                local bob = sin(t * 1.7 + s.phase) * ppm * 0.03
                local ph = s.phase / 6.283
                nvgSave(vg)
                nvgTranslate(vg, sx, sy + bob)
                nvgScale(vg, s.scale, s.scale)
                local tp = s.type
                if tp == "crate" then
                    nvgRotate(vg, sin(t * 1.2 + s.phase) * 0.05)
                    DrawCrate(vg, ppm, hk, t, ph)
                elseif tp == "plank" then
                    nvgRotate(vg, s.rot)
                    DrawPlank(vg, ppm, t, ph)
                elseif tp == "barrel" then
                    nvgRotate(vg, s.rot)
                    DrawBarrel(vg, ppm, t, ph)
                elseif tp == "coconut" then
                    nvgRotate(vg, s.rot * 0.5)
                    DrawCoconuts(vg, ppm, t, ph)
                else
                    nvgRotate(vg, s.rot)
                    DrawLeaves(vg, ppm, t, ph)
                end
                nvgRestore(vg)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 8. 主角：草帽水手服少女（Q 版 2.5 头身，单位 u = ppm × 0.075，原点 = 脚底）
--    view = "front"（3/4 正面，脸朝 dir）| "back"（背面）；pose = idle / throw / pull
-- ---------------------------------------------------------------------------
local function Limb(vg, x1, y1, x2, y2, w, c)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1, y1)
    nvgLineTo(vg, x2, y2)
    nvgLineCap(vg, ROUND)
    Stroke(vg, c, w)
end

local function DrawHeroine(vg, x, y, ppm, t, view, dir, pose, k)
    local u = ppm * 0.088
    local breathe = sin(t * 2.2) * 0.12 * u
    nvgBeginPath(vg)
    nvgEllipse(vg, x + u * 0.8, y + u * 0.3, u * 3.4, u * 1.2)
    Fill(vg, P.shadow, 70)

    nvgSave(vg)
    nvgTranslate(vg, x, y)
    if dir < 0 then nvgScale(vg, -1, 1) end

    local wind = sin(t * 1.8) * 0.5 * u
    local bsx, bsy, fsx, fsy = -2.1 * u, -6.9 * u + breathe, 2.1 * u, -6.9 * u + breathe
    local bhx, bhy = -2.5 * u, -4.3 * u
    local fhx, fhy = 2.6 * u, -4.3 * u + sin(t * 2.2 + 1) * 0.15 * u
    if pose == "throw" then
        local e = min(1, k * 1.4)
        fhx, fhy = (4.2 + 0.6 * e) * u, (-11.2 + 4.2 * e) * u
        bhx, bhy = -3.0 * u, -5.0 * u
    elseif pose == "pull" then
        local tug = sin(t * 16) * 0.35 * u
        fhx, fhy = 3.9 * u + tug, -5.6 * u
        bhx, bhy = 3.0 * u + tug, -5.1 * u
    end

    -- 马尾（身后，随风飘）
    if view == "front" then
        nvgBeginPath(vg)
        nvgMoveTo(vg, -1.6 * u, -11.6 * u)
        nvgQuadTo(vg, -5.2 * u + wind, -10.4 * u, -4.4 * u + wind * 1.6, -6.2 * u)
        nvgQuadTo(vg, -3.4 * u + wind, -8.6 * u, -1.0 * u, -9.2 * u)
        nvgClosePath(vg)
        Fill(vg, P.hair)
        Limb(vg, bsx, bsy, bhx, bhy, u * 1.05, P.skinShade)
    end
    -- 腿 + 鞋
    Limb(vg, -0.9 * u, -3.0 * u, -0.95 * u, -0.6 * u, u * 1.15, P.skin)
    Limb(vg, 0.9 * u, -3.0 * u, 1.0 * u, -0.6 * u, u * 1.15, P.skinShade)
    nvgBeginPath(vg)
    nvgEllipse(vg, -0.8 * u, -0.35 * u, u * 0.85, u * 0.5)
    nvgEllipse(vg, 1.25 * u, -0.35 * u, u * 0.85, u * 0.5)
    Fill(vg, P.navyDark)
    -- 短裤（海军蓝）
    nvgBeginPath(vg)
    nvgMoveTo(vg, -2.0 * u, -4.8 * u + breathe)
    nvgLineTo(vg, 2.0 * u, -4.8 * u + breathe)
    nvgLineTo(vg, 2.4 * u, -2.6 * u)
    nvgLineTo(vg, -2.4 * u, -2.6 * u)
    nvgClosePath(vg)
    Fill(vg, P.navy)
    Stroke(vg, P.navyDark, max(1, u * 0.3))
    -- 上衣（白，右侧暗面）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -2.2 * u, -7.4 * u + breathe, 4.4 * u, 3.0 * u, 1.1 * u)
    Fill(vg, P.shirt)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, 0.8 * u, -7.4 * u + breathe, 1.4 * u, 3.0 * u, 0.7 * u)
    Fill(vg, P.shirtShade)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -2.2 * u, -7.4 * u + breathe, 4.4 * u, 3.0 * u, 1.1 * u)
    Stroke(vg, P.shirtShade, max(1, u * 0.3))
    if view == "front" then
        -- 水手领 + 红领巾
        nvgBeginPath(vg)
        nvgMoveTo(vg, -1.7 * u, -7.3 * u + breathe)
        nvgLineTo(vg, 1.9 * u, -7.3 * u + breathe)
        nvgLineTo(vg, 0.3 * u, -5.4 * u + breathe)
        nvgClosePath(vg)
        Fill(vg, P.navy)
        nvgBeginPath(vg)
        nvgMoveTo(vg, -0.4 * u, -6.2 * u + breathe)
        nvgLineTo(vg, 1.0 * u, -6.2 * u + breathe)
        nvgLineTo(vg, 0.3 * u, -4.9 * u + breathe)
        nvgClosePath(vg)
        Fill(vg, P.scarf)
    else
        -- 背面方形水手领
        nvgBeginPath(vg)
        nvgRoundedRect(vg, -1.9 * u, -7.4 * u + breathe, 3.8 * u, 1.9 * u, 0.4 * u)
        Fill(vg, P.navy)
        nvgBeginPath(vg)
        nvgMoveTo(vg, -1.6 * u, -5.85 * u + breathe)
        nvgLineTo(vg, 1.6 * u, -5.85 * u + breathe)
        Stroke(vg, P.shirt, max(1, u * 0.3))
        Limb(vg, bsx, bsy, bhx, bhy, u * 1.05, P.skin)
    end
    -- 前手臂（短袖）
    Limb(vg, fsx, fsy, fhx, fhy, u * 1.05, P.skin)
    nvgBeginPath(vg)
    nvgCircle(vg, fsx, fsy + 0.2 * u, u * 0.95)
    Fill(vg, P.shirt)
    Stroke(vg, P.shirtShade, max(1, u * 0.25))

    -- 头
    local hx, hy = 0.3 * u, -10.3 * u + breathe
    nvgBeginPath(vg)
    nvgCircle(vg, hx - 0.5 * u, hy - 0.3 * u, 3.5 * u)
    Fill(vg, P.hair)
    if view == "front" then
        nvgBeginPath(vg)
        nvgEllipse(vg, hx + 0.65 * u, hy + 0.35 * u, 2.85 * u, 2.75 * u)
        Fill(vg, P.skin)
        -- 刘海
        nvgBeginPath(vg)
        nvgMoveTo(vg, hx - 2.4 * u, hy + 0.4 * u)
        nvgQuadTo(vg, hx - 1.6 * u, hy - 3.6 * u, hx + 1.4 * u, hy - 3.0 * u)
        nvgQuadTo(vg, hx + 3.4 * u, hy - 2.4 * u, hx + 3.5 * u, hy + 0.2 * u)
        nvgLineTo(vg, hx + 2.6 * u, hy - 1.0 * u)
        nvgLineTo(vg, hx + 1.9 * u, hy - 0.4 * u)
        nvgLineTo(vg, hx + 1.0 * u, hy - 1.3 * u)
        nvgLineTo(vg, hx + 0.2 * u, hy - 0.5 * u)
        nvgLineTo(vg, hx - 0.8 * u, hy - 1.2 * u)
        nvgClosePath(vg)
        Fill(vg, P.hair)
        -- 鬓发
        nvgBeginPath(vg)
        nvgMoveTo(vg, hx + 3.2 * u, hy - 0.6 * u)
        nvgQuadTo(vg, hx + 3.9 * u, hy + 1.4 * u, hx + 3.2 * u, hy + 2.6 * u)
        nvgLineTo(vg, hx + 2.8 * u, hy + 0.6 * u)
        nvgClosePath(vg)
        Fill(vg, P.hair)
        -- 眼睛（约每 4 秒眨一次）
        if (t % 4.2) < 0.12 then
            nvgBeginPath(vg)
            nvgMoveTo(vg, hx + 0.0 * u, hy + 0.6 * u)
            nvgLineTo(vg, hx + 0.9 * u, hy + 0.6 * u)
            nvgMoveTo(vg, hx + 2.0 * u, hy + 0.6 * u)
            nvgLineTo(vg, hx + 2.8 * u, hy + 0.6 * u)
            Stroke(vg, P.eye, max(1, u * 0.35))
        else
            nvgBeginPath(vg)
            nvgEllipse(vg, hx + 0.45 * u, hy + 0.55 * u, u * 0.5, u * 0.75)
            nvgEllipse(vg, hx + 2.4 * u, hy + 0.55 * u, u * 0.45, u * 0.72)
            Fill(vg, P.eye)
            nvgBeginPath(vg)
            nvgCircle(vg, hx + 0.3 * u, hy + 0.25 * u, u * 0.2)
            nvgCircle(vg, hx + 2.25 * u, hy + 0.25 * u, u * 0.18)
            Fill(vg, P.foam)
        end
        -- 腮红 + 嘴
        nvgBeginPath(vg)
        nvgEllipse(vg, hx - 0.4 * u, hy + 1.6 * u, u * 0.6, u * 0.32)
        nvgEllipse(vg, hx + 3.0 * u, hy + 1.6 * u, u * 0.5, u * 0.3)
        Fill(vg, P.blush, 150)
        nvgBeginPath(vg)
        nvgMoveTo(vg, hx + 1.1 * u, hy + 1.9 * u)
        nvgQuadTo(vg, hx + 1.45 * u, hy + 2.25 * u, hx + 1.8 * u, hy + 1.9 * u)
        Stroke(vg, P.eye, max(1, u * 0.25), 200)
    else
        -- 背面：长发 + 马尾
        nvgBeginPath(vg)
        nvgMoveTo(vg, hx - 2.2 * u, hy + 0.5 * u)
        nvgQuadTo(vg, hx - 0.5 * u + wind, hy + 5.5 * u, hx + 0.2 * u + wind, hy + 4.8 * u)
        nvgQuadTo(vg, hx + 1.2 * u, hy + 3.0 * u, hx + 1.4 * u, hy + 0.5 * u)
        nvgClosePath(vg)
        Fill(vg, P.hair)
        nvgBeginPath(vg)
        nvgMoveTo(vg, hx - 1.6 * u, hy - 1.0 * u)
        nvgQuadTo(vg, hx - 1.0 * u, hy + 1.2 * u, hx - 0.6 * u + wind * 0.5, hy + 3.4 * u)
        Stroke(vg, P.hairHi, max(1, u * 0.35), 200)
    end
    -- 草帽：帽檐（下沿暗面）→ 帽顶 → 红丝带
    local bx, by = hx - 0.2 * u, hy - 2.3 * u
    nvgBeginPath(vg)
    nvgEllipse(vg, bx, by + 0.25 * u, 5.0 * u, 1.9 * u)
    Fill(vg, P.hatShade)
    nvgBeginPath(vg)
    nvgEllipse(vg, bx, by, 5.0 * u, 1.8 * u)
    Fill(vg, P.hat)
    nvgBeginPath(vg)
    nvgEllipse(vg, bx, by, 3.9 * u, 1.3 * u)
    Stroke(vg, P.hatShade, max(1, u * 0.22), 160)
    nvgBeginPath(vg)
    nvgEllipse(vg, bx, by, 5.0 * u, 1.8 * u)
    Stroke(vg, P.hatShade, max(1, u * 0.3))
    nvgBeginPath(vg)
    nvgMoveTo(vg, bx - 2.6 * u, by)
    nvgQuadTo(vg, bx - 2.6 * u, by - 3.0 * u, bx, by - 3.0 * u)
    nvgQuadTo(vg, bx + 2.6 * u, by - 3.0 * u, bx + 2.6 * u, by)
    nvgQuadTo(vg, bx, by + 0.9 * u, bx - 2.6 * u, by)
    Fill(vg, P.hat)
    nvgBeginPath(vg)
    nvgMoveTo(vg, bx - 1.9 * u, by - 1.6 * u)
    nvgQuadTo(vg, bx - 1.5 * u, by - 2.6 * u, bx - 0.2 * u, by - 2.7 * u)
    Stroke(vg, P.foam, max(1, u * 0.4), 150)
    nvgBeginPath(vg)
    nvgMoveTo(vg, bx - 2.6 * u, by - 0.2 * u)
    nvgQuadTo(vg, bx, by + 0.75 * u, bx + 2.6 * u, by - 0.2 * u)
    nvgLineTo(vg, bx + 2.6 * u, by - 1.0 * u)
    nvgQuadTo(vg, bx, by - 0.1 * u, bx - 2.6 * u, by - 1.0 * u)
    nvgClosePath(vg)
    Fill(vg, P.hatBand)
    -- 丝带尾巴（飘向身后）
    nvgBeginPath(vg)
    nvgMoveTo(vg, bx - 2.4 * u, by - 0.5 * u)
    nvgQuadTo(vg, bx - 4.0 * u + wind, by + 0.2 * u, bx - 4.6 * u + wind * 1.4, by + 1.4 * u)
    nvgLineTo(vg, bx - 3.6 * u + wind, by + 1.0 * u)
    nvgQuadTo(vg, bx - 3.2 * u, by + 0.2 * u, bx - 2.2 * u, by + 0.1 * u)
    nvgClosePath(vg)
    Fill(vg, P.hatBand)

    nvgRestore(vg)
    return x + fhx * dir, y + fhy
end

-- ---------------------------------------------------------------------------
-- 9. 伙伴小猫（橘猫，大部分时间在打盹，偶尔抬头看看）
-- ---------------------------------------------------------------------------
local function DrawCat(vg, x, y, ppm, t)
    local u = ppm * 0.085
    local awake = (t % 11) > 8.2
    local br = 1 + sin(t * (awake and 3 or 1.8)) * 0.035
    nvgBeginPath(vg)
    nvgEllipse(vg, x + u * 0.8, y + u * 0.2, u * 3.8, u * 1.5)
    Fill(vg, P.shadow, 65)
    nvgSave(vg)
    nvgTranslate(vg, x, y)
    -- 尾巴：绕在身前，尾尖摆动
    local sw = sin(t * 1.4) * 0.8 * u
    nvgBeginPath(vg)
    nvgMoveTo(vg, -2.6 * u, -1.0 * u)
    nvgQuadTo(vg, -3.6 * u, 0.8 * u, -0.6 * u, 0.6 * u)
    nvgQuadTo(vg, 1.0 * u + sw, 0.5 * u, 1.8 * u + sw, -0.2 * u)
    nvgLineCap(vg, ROUND)
    Stroke(vg, P.cat, u * 1.1)
    nvgBeginPath(vg)
    nvgCircle(vg, 1.8 * u + sw, -0.2 * u, u * 0.55)
    Fill(vg, P.catLight)
    -- 身体
    nvgBeginPath(vg)
    nvgEllipse(vg, -0.4 * u, -1.6 * u, 3.0 * u, 1.85 * u * br)
    Fill(vg, P.cat)
    nvgBeginPath(vg)
    nvgEllipse(vg, 0.2 * u, -0.9 * u, 1.9 * u, 0.9 * u)
    Fill(vg, P.catLight)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -2.0 * u, -2.9 * u)
    nvgQuadTo(vg, -1.6 * u, -2.0 * u, -2.1 * u, -1.2 * u)
    nvgMoveTo(vg, -0.9 * u, -3.3 * u)
    nvgQuadTo(vg, -0.5 * u, -2.4 * u, -0.9 * u, -1.6 * u)
    nvgMoveTo(vg, 0.3 * u, -3.3 * u)
    nvgQuadTo(vg, 0.6 * u, -2.6 * u, 0.4 * u, -2.0 * u)
    Stroke(vg, P.catStripe, max(1, u * 0.45))
    nvgBeginPath(vg)
    nvgEllipse(vg, -0.4 * u, -1.6 * u, 3.0 * u, 1.85 * u * br)
    Stroke(vg, P.catStripe, max(1, u * 0.3))
    -- 头（醒着时抬高一点）
    local hx, hy = 2.3 * u, (awake and -3.2 or -2.4) * u
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 1.4 * u, hy - 0.7 * u)
    nvgLineTo(vg, hx - 1.1 * u, hy - 2.4 * u)
    nvgLineTo(vg, hx - 0.1 * u, hy - 1.3 * u)
    nvgMoveTo(vg, hx + 0.3 * u, hy - 1.3 * u)
    nvgLineTo(vg, hx + 1.3 * u, hy - 2.3 * u)
    nvgLineTo(vg, hx + 1.5 * u, hy - 0.6 * u)
    Fill(vg, P.cat)
    nvgBeginPath(vg)
    nvgCircle(vg, hx, hy, 1.6 * u)
    Fill(vg, P.cat)
    Stroke(vg, P.catStripe, max(1, u * 0.3))
    nvgBeginPath(vg)
    nvgEllipse(vg, hx + 0.1 * u, hy + 0.7 * u, u * 0.9, u * 0.6)
    Fill(vg, P.catLight)
    nvgBeginPath(vg)
    nvgMoveTo(vg, hx - 1.05 * u, hy - 1.5 * u)
    nvgLineTo(vg, hx - 0.95 * u, hy - 2.0 * u)
    nvgLineTo(vg, hx - 0.5 * u, hy - 1.4 * u)
    Fill(vg, P.catNose)
    if awake then
        nvgBeginPath(vg)
        nvgCircle(vg, hx - 0.6 * u, hy - 0.1 * u, u * 0.3)
        nvgCircle(vg, hx + 0.7 * u, hy - 0.1 * u, u * 0.3)
        Fill(vg, P.eye)
    else
        nvgBeginPath(vg)
        nvgMoveTo(vg, hx - 1.0 * u, hy)
        nvgQuadTo(vg, hx - 0.6 * u, hy + 0.35 * u, hx - 0.2 * u, hy)
        nvgMoveTo(vg, hx + 0.3 * u, hy)
        nvgQuadTo(vg, hx + 0.7 * u, hy + 0.35 * u, hx + 1.1 * u, hy)
        Stroke(vg, P.eye, max(1, u * 0.28))
        -- 打盹的 z
        local zk = (t * 0.5) % 1
        local zx, zy = hx + (1.6 + zk * 1.2) * u, hy - (2.0 + zk * 2.4) * u
        local zs = u * (0.45 + zk * 0.35)
        nvgBeginPath(vg)
        nvgMoveTo(vg, zx - zs, zy - zs)
        nvgLineTo(vg, zx + zs, zy - zs)
        nvgLineTo(vg, zx - zs, zy + zs)
        nvgLineTo(vg, zx + zs, zy + zs)
        Stroke(vg, P.foam, max(1, u * 0.3), 230 * (1 - zk))
    end
    nvgBeginPath(vg)
    nvgCircle(vg, hx + 0.1 * u, hy + 0.45 * u, u * 0.22)
    Fill(vg, P.catNose)
    nvgRestore(vg)
end

-- ---------------------------------------------------------------------------
-- 10. 木筏 + 甲板物件（桅帆、木箱、水桶、绳卷、小猫、主角）
-- ---------------------------------------------------------------------------
local LOG_VAR = { 0.04, -0.06, 0.02, 0.07, -0.03, 0.05, -0.07, 0.01, -0.04, 0.06, -0.02 }
local BEAMS = { -0.3, 0.32 }

local function DrawSail(vg, mx, my, ppm, hk, t)
    -- mx,my = 桅杆底部（局部像素，甲板面）
    local top = my - 2.5 * hk
    local yardY = my - 2.2 * hk
    local footY = my - 1.05 * hk
    nvgBeginPath(vg)
    nvgRoundedRect(vg, mx - ppm * 0.055, top, ppm * 0.11, my - top, ppm * 0.05)
    Fill(vg, P.wood)
    nvgBeginPath(vg)
    nvgRect(vg, mx + ppm * 0.01, top, ppm * 0.04, my - top)
    Fill(vg, P.woodDark, 200)
    -- 帆（鼓风，随风轻摆）
    local w = ppm * 1.25
    local billow = ppm * (0.28 + sin(t * 1.3) * 0.06)
    local x0, x1 = mx - w * 0.55, mx + w * 0.45
    nvgBeginPath(vg)
    nvgMoveTo(vg, x0, yardY)
    nvgLineTo(vg, x1, yardY)
    nvgQuadTo(vg, x1 + billow * 0.5, (yardY + footY) * 0.5, x1 - ppm * 0.05, footY)
    nvgQuadTo(vg, mx, footY + billow * 0.6, x0 + ppm * 0.05, footY)
    nvgQuadTo(vg, x0 + billow * 0.3, (yardY + footY) * 0.5, x0, yardY)
    nvgClosePath(vg)
    Fill(vg, P.canvas)
    Stroke(vg, P.canvasShade, max(1, ppm * 0.035))
    nvgBeginPath(vg)
    nvgMoveTo(vg, x1 - w * 0.28, yardY)
    nvgLineTo(vg, x1, yardY)
    nvgQuadTo(vg, x1 + billow * 0.5, (yardY + footY) * 0.5, x1 - ppm * 0.05, footY)
    nvgQuadTo(vg, x1 - w * 0.2, footY + billow * 0.45, x1 - w * 0.3, footY + billow * 0.35)
    nvgClosePath(vg)
    Fill(vg, P.canvasShade, 200)
    local sy1 = yardY + (footY - yardY) * 0.42
    nvgBeginPath(vg)
    nvgMoveTo(vg, x0 + billow * 0.18, sy1)
    nvgQuadTo(vg, mx, sy1 + billow * 0.3, x1 + billow * 0.35, sy1)
    nvgLineTo(vg, x1 + billow * 0.38, sy1 + ppm * 0.16)
    nvgQuadTo(vg, mx, sy1 + ppm * 0.16 + billow * 0.32, x0 + billow * 0.2, sy1 + ppm * 0.16)
    nvgClosePath(vg)
    Fill(vg, P.stripe)
    nvgBeginPath(vg)
    nvgRect(vg, mx - w * 0.38, yardY + ppm * 0.14, ppm * 0.22, ppm * 0.18)
    Fill(vg, P.canvasShade)
    Stroke(vg, P.ropeDark, max(1, ppm * 0.02), 160)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x0 - ppm * 0.08, yardY - ppm * 0.05, (x1 - x0) + ppm * 0.16, ppm * 0.1, ppm * 0.05)
    Fill(vg, P.woodDark)
    -- 顶部小旗（指示风向）
    local f = sin(t * 5) * ppm * 0.05
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx, top)
    nvgQuadTo(vg, mx + ppm * 0.25, top + f, mx + ppm * 0.5, top + ppm * 0.08 - f)
    nvgLineTo(vg, mx, top + ppm * 0.22)
    nvgClosePath(vg)
    Fill(vg, P.stripe)
end

local function DrawDeckCrate(vg, x, y, ppm, hk)
    local s, h = 0.6 * ppm, 0.3 * hk
    local half = s * 0.5
    nvgBeginPath(vg)
    nvgRect(vg, x - half + ppm * 0.12, y - half + ppm * 0.14, s, s)
    Fill(vg, P.shadow, 60)
    nvgBeginPath(vg)
    nvgRect(vg, x - half, y + half - h, s, h)
    Fill(vg, P.woodDark)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x - half, y + half - h * 0.5)
    nvgLineTo(vg, x + half, y + half - h * 0.5)
    Stroke(vg, P.wood, max(1, ppm * 0.03), 170)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - half, y - half - h, s, s, s * 0.05)
    Fill(vg, P.wood)
    nvgBeginPath(vg)
    nvgRect(vg, x - half, y - half - h, s, s * 0.32)
    Fill(vg, P.woodHi)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x - half, y - half - h + s * 0.34)
    nvgLineTo(vg, x + half, y - half - h + s * 0.34)
    nvgMoveTo(vg, x - half, y - half - h + s * 0.67)
    nvgLineTo(vg, x + half, y - half - h + s * 0.67)
    Stroke(vg, P.woodDark, max(1, ppm * 0.03), 170)
    nvgBeginPath(vg)
    nvgMoveTo(vg, x + s * 0.12, y - half - h)
    nvgLineTo(vg, x + s * 0.12, y + half)
    Stroke(vg, P.rope, max(2, ppm * 0.06))
    nvgBeginPath(vg)
    nvgRoundedRect(vg, x - half, y - half - h, s, s + h, s * 0.05)
    Stroke(vg, P.woodDark, max(1, ppm * 0.035))
end

local function DrawBucket(vg, x, y, ppm, hk, t)
    local r, h = 0.21 * ppm, 0.3 * hk
    nvgBeginPath(vg)
    nvgEllipse(vg, x + ppm * 0.12, y + ppm * 0.1, r, r * 0.8)
    Fill(vg, P.shadow, 60)
    nvgBeginPath(vg)
    nvgRect(vg, x - r, y - h, r * 2, h)
    nvgEllipse(vg, x, y, r, r * 0.45)
    nvgFillPaint(vg, nvgLinearGradient(vg, x - r, 0, x + r, 0, C(P.woodHi), C(P.woodDark)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, x - r, y - h * 0.55, r * 2, ppm * 0.05)
    Fill(vg, P.metal)
    nvgBeginPath(vg)
    nvgEllipse(vg, x, y - h, r, r * 0.45)
    Fill(vg, P.woodDark)
    nvgBeginPath(vg)
    nvgEllipse(vg, x, y - h + r * 0.06, r * 0.82, r * 0.34)
    Fill(vg, P.seaLight)
    nvgBeginPath(vg)
    nvgEllipse(vg, x - r * 0.25, y - h, r * 0.25, r * 0.08)
    Fill(vg, P.foam, 200 + 40 * sin(t * 3))
end

local function DrawRopeCoil(vg, x, y, ppm)
    nvgBeginPath(vg)
    nvgEllipse(vg, x + ppm * 0.08, y + ppm * 0.08, ppm * 0.27, ppm * 0.22)
    Fill(vg, P.shadow, 55)
    for k = 0, 2 do
        nvgBeginPath(vg)
        nvgEllipse(vg, x, y - k * ppm * 0.03, ppm * (0.24 - k * 0.06), ppm * (0.19 - k * 0.05))
        Stroke(vg, (k == 1) and P.ropeDark or P.rope, max(2, ppm * 0.07))
    end
end

local function DrawRaft(vg, ppm, hk, t)
    local R = Config.Raft
    local r = World.raft
    local sx, sy = World.ToScreen(r.x, r.y)
    local n = R.logCount
    local lw = R.logWidth * ppm
    local W = n * lw
    local L = R.logLength * ppm
    local deck = 0.12 * hk
    local bob = sin(t * 1.4) * ppm * 0.03
    -- 投影 + 浪花边 + 外扩涟漪（不随摇晃）
    nvgBeginPath(vg)
    nvgRoundedRect(vg, sx - W / 2 + ppm * 0.25, sy - L / 2 + ppm * 0.3, W, L, lw * 0.5)
    Fill(vg, P.shadow, 75)
    local fo = ppm * (0.1 + sin(t * 2.0) * 0.015 + r.speed * 0.03)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, sx - W / 2 - fo, sy - L / 2 - fo, W + fo * 2, L + fo * 2, lw * 0.7)
    Fill(vg, P.foam, 240)
    for j = 0, 1 do
        local k = (t * 0.35 + j * 0.5) % 1
        local e = fo + ppm * (0.1 + 0.55 * k)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, sx - W / 2 - e, sy - L / 2 - e, W + e * 2, L + e * 2, lw * 0.7 + e)
        Stroke(vg, P.foam, max(1, ppm * 0.04), 150 * (1 - k))
    end

    nvgSave(vg)
    nvgTranslate(vg, sx, sy + bob)
    nvgRotate(vg, sin(t * 0.9) * R.rockAmp * pi / 180)
    -- 竹子：先画南端截面（露出厚度），再画竹身
    for i = 0, n - 1 do
        local x = -W / 2 + i * lw + lw * 0.5
        local v = LOG_VAR[i % #LOG_VAR + 1] * ppm
        local y1 = L / 2 + v
        nvgBeginPath(vg)
        nvgEllipse(vg, x, y1 - deck * 0.3, lw * 0.47, lw * 0.36)
        Fill(vg, P.bambooDark)
        nvgBeginPath(vg)
        nvgEllipse(vg, x, y1 - deck * 0.3, lw * 0.3, lw * 0.22)
        Fill(vg, P.bambooHi)
    end
    for i = 0, n - 1 do
        local x = -W / 2 + i * lw
        local v = LOG_VAR[i % #LOG_VAR + 1] * ppm
        local y0, y1 = -L / 2 - v * 0.6 - deck, L / 2 + v - deck
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + 0.6, y0, lw - 1.2, y1 - y0, lw * 0.45)
        Fill(vg, (i % 3 == 1) and P.bambooHi or P.bamboo)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + lw * 0.62, y0 + lw * 0.2, lw * 0.32, y1 - y0 - lw * 0.4, lw * 0.16)
        Fill(vg, P.bambooDark, 150)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + lw * 0.18, y0 + lw * 0.3, lw * 0.16, y1 - y0 - lw * 0.6, lw * 0.08)
        Fill(vg, P.foam, 110)
        nvgBeginPath(vg)
        for j = 1, 3 do
            local yy = y0 + (y1 - y0) * (j / 4 + ((i * 13 + j * 7) % 5 - 2) * 0.03)
            nvgMoveTo(vg, x + 1.2, yy)
            nvgLineTo(vg, x + lw - 1.2, yy)
        end
        Stroke(vg, P.bambooNode, max(1.2, ppm * 0.045))
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + 0.6, y0, lw - 1.2, y1 - y0, lw * 0.45)
        Stroke(vg, P.bambooDark, max(1, ppm * 0.03))
    end
    -- 横梁 + 绑绳
    for b = 1, #BEAMS do
        local yy = L * BEAMS[b] - deck
        nvgBeginPath(vg)
        nvgRoundedRect(vg, -W / 2 - ppm * 0.14, yy - ppm * 0.085, W + ppm * 0.28, ppm * 0.17, ppm * 0.085)
        Fill(vg, P.wood)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, -W / 2 - ppm * 0.14, yy - ppm * 0.085, W + ppm * 0.28, ppm * 0.06, ppm * 0.03)
        Fill(vg, P.woodHi)
        nvgBeginPath(vg)
        nvgRoundedRect(vg, -W / 2 - ppm * 0.14, yy - ppm * 0.085, W + ppm * 0.28, ppm * 0.17, ppm * 0.085)
        Stroke(vg, P.woodDark, max(1, ppm * 0.03))
        nvgBeginPath(vg)
        for i = 0, n - 1, 2 do
            local x = -W / 2 + i * lw + lw * 0.5
            nvgMoveTo(vg, x - ppm * 0.07, yy - ppm * 0.12)
            nvgLineTo(vg, x + ppm * 0.07, yy + ppm * 0.12)
            nvgMoveTo(vg, x + ppm * 0.07, yy - ppm * 0.12)
            nvgLineTo(vg, x - ppm * 0.07, yy + ppm * 0.12)
        end
        nvgLineCap(vg, ROUND)
        Stroke(vg, P.rope, max(1.5, ppm * 0.055))
    end

    -- 甲板物件按 y 从北到南（局部像素：北 = 负 y）
    DrawSail(vg, -0.95 * ppm, -1.15 * ppm - deck, ppm, hk, t)
    DrawDeckCrate(vg, 1.0 * ppm, -1.0 * ppm - deck, ppm, hk)
    DrawBucket(vg, -1.05 * ppm, -0.05 * ppm - deck, ppm, hk, t)

    -- 主角朝向：移动/抛钩时跟随 face，北向显示背面；站立时 3/4 正面
    local h = World.hook
    local pose = (h.state == "throw") and "throw" or ((h.state == "pull") and "pull" or "idle")
    local moving = r.speed > 0.3 or r.throwFace ~= nil
    local fx, fy = cos(r.face), sin(r.face)
    local view = (moving and fy > 0.55) and "back" or "front"
    local dir = (fx < -0.05) and -1 or 1
    local hx, hy = DrawHeroine(vg, World.CHAR_X * ppm, -World.CHAR_Y * ppm - deck, ppm, t, view, dir, pose, h.k or 0)

    DrawCat(vg, -0.72 * ppm, 1.02 * ppm - deck, ppm, t)
    DrawRopeCoil(vg, 1.08 * ppm, 1.22 * ppm - deck, ppm)
    nvgRestore(vg)
    -- 手的屏幕坐标（绳子起点）：忽略 1.6° 摇晃的误差
    WR.handX, WR.handY = hx + sx, hy + sy + bob
end

-- ---------------------------------------------------------------------------
-- 11. 绳钩 + 目标标记
-- ---------------------------------------------------------------------------
local function DrawHook(vg, ppm)
    local h = World.hook
    if h.state == "idle" or not WR.handX then return end
    local ax, ay = WR.handX, WR.handY
    local bx, by = World.ToScreen(h.x, h.y, h.h)
    local sag = (h.state == "throw") and ppm * 0.3 or ppm * 0.1 * (1 - h.k)
    nvgBeginPath(vg)
    nvgMoveTo(vg, ax, ay)
    nvgQuadTo(vg, (ax + bx) * 0.5, (ay + by) * 0.5 + sag, bx, by)
    nvgLineCap(vg, ROUND)
    Stroke(vg, P.ropeDark, max(2, ppm * 0.06))
    Stroke(vg, P.rope, max(1, ppm * 0.03))
    nvgBeginPath(vg)
    nvgArc(vg, bx, by + ppm * 0.08, ppm * 0.12, 0.2, pi - 0.2, CW)
    Stroke(vg, P.metal, max(2, ppm * 0.06))
    nvgBeginPath(vg)
    nvgCircle(vg, bx, by, ppm * 0.07)
    Fill(vg, P.metalHi)
end

local function DrawMarker(vg, ppm, hk)
    local m = World.marker
    local slot = m.slot
    if not slot then return end
    local sx, sy = World.ToScreen(slot.x, slot.y)
    local t = m.t
    local on = m.inRange
    local base = on and 255 or 150
    local rr = (FLOAT_R[slot.type] or 0.7) * ppm + ppm * 0.38
    local p = 1 + sin(t * 3.2) * 0.04
    -- 虚线圆环（缓慢旋转）
    local segs = 14
    nvgBeginPath(vg)
    for i = 0, segs - 1 do
        local a0 = i / segs * pi * 2 + t * 0.6
        local a1 = a0 + pi * 2 / segs * 0.55
        nvgMoveTo(vg, sx + cos(a0) * rr * p, sy + sin(a0) * rr * p * 0.84)
        nvgLineTo(vg, sx + cos(a1) * rr * p, sy + sin(a1) * rr * p * 0.84)
    end
    nvgLineCap(vg, ROUND)
    Stroke(vg, P.gold, on and 4 or 3, base)
    local k = (t * 0.8) % 1
    nvgBeginPath(vg)
    nvgEllipse(vg, sx, sy, rr * (1 + 0.45 * k), rr * 0.84 * (1 + 0.45 * k))
    Stroke(vg, P.gold, 2, base * 0.7 * (1 - k))
    -- 下指箭头（白底金边，上下浮动）
    local ay = sy - (1.55 + sin(t * 3.0) * 0.15) * hk - rr * 0.3
    local s = ppm * 0.34
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx - s * 0.42, ay - s * 1.05)
    nvgLineTo(vg, sx + s * 0.42, ay - s * 1.05)
    nvgLineTo(vg, sx + s * 0.42, ay - s * 0.35)
    nvgLineTo(vg, sx + s * 0.95, ay - s * 0.35)
    nvgLineTo(vg, sx, ay + s * 0.6)
    nvgLineTo(vg, sx - s * 0.95, ay - s * 0.35)
    nvgLineTo(vg, sx - s * 0.42, ay - s * 0.35)
    nvgClosePath(vg)
    nvgLineJoin(vg, ROUND)
    Stroke(vg, P.goldDeep, 5, base)
    Fill(vg, P.foam, on and 255 or 210)
end

-- ---------------------------------------------------------------------------
-- 12. 氛围：海鸥 / 云影 / 阳光 / 暗角
-- ---------------------------------------------------------------------------
local function DrawGulls(vg, ppm, hk, t)
    local r = World.raft
    for i = 0, 1 do
        local a = t * (0.22 + i * 0.07) + i * 2.4
        local wx = r.x + cos(a) * (6 + i * 2)
        local wy = r.y + sin(a) * (8 + i * 1.5) + 2
        local heading = a + pi * 0.5
        local gx, gy = World.ToScreen(wx, wy)
        local flap = sin(t * 7 + i * 3) * 0.35
        local span = ppm * 0.55
        for pass = 1, 2 do
            local x, y
            if pass == 1 then x, y = gx + ppm * 1.4, gy + ppm * 1.6 else x, y = gx, gy - 6.0 * hk end
            nvgSave(vg)
            nvgTranslate(vg, x, y)
            nvgRotate(vg, -heading + pi * 0.5)
            nvgBeginPath(vg)
            nvgMoveTo(vg, -span, -span * flap)
            nvgQuadTo(vg, -span * 0.45, -span * (0.4 + flap * 0.5), 0, 0)
            nvgQuadTo(vg, span * 0.45, -span * (0.4 + flap * 0.5), span, -span * flap)
            nvgQuadTo(vg, span * 0.45, -span * (0.15 + flap * 0.5), 0, span * 0.18)
            nvgQuadTo(vg, -span * 0.45, -span * (0.15 + flap * 0.5), -span, -span * flap)
            if pass == 1 then
                Fill(vg, P.shadow, 50)
            else
                Fill(vg, P.foam)
                nvgBeginPath(vg)
                nvgCircle(vg, 0, -span * 0.05, span * 0.16)
                Fill(vg, P.foam)
                nvgBeginPath(vg)
                nvgMoveTo(vg, -span * 0.04, -span * 0.2)
                nvgLineTo(vg, 0, -span * 0.38)
                nvgLineTo(vg, span * 0.04, -span * 0.2)
                Fill(vg, P.goldDeep)
            end
            nvgRestore(vg)
        end
    end
end

local CLOUDS = { { 0, 0, 1.0 }, { 21, 17, 1.3 }, { -14, 30, 0.9 } }
local CLOUD_TILE = 48

local function DrawCloudShadows(vg, ppm, t)
    local cam = World.cam
    for i = 1, #CLOUDS do
        local c = CLOUDS[i]
        local wx = c[1] + t * 0.45
        local wy = c[2] - t * 0.16
        wx = cam.x + ((wx - cam.x + CLOUD_TILE * 0.5) % CLOUD_TILE) - CLOUD_TILE * 0.5
        wy = cam.y + ((wy - cam.y + CLOUD_TILE * 0.5) % CLOUD_TILE) - CLOUD_TILE * 0.5
        local sx, sy = World.ToScreen(wx, wy)
        local r = 4.5 * c[3] * ppm
        if OnScreen(sx, sy, r * 2) then
            for j = 0, 1 do
                local ox, oy, rr = j * r * 0.55, -j * r * 0.25, r * (1.2 - j * 0.35)
                nvgBeginPath(vg)
                nvgEllipse(vg, sx + ox, sy + oy, rr, rr * 0.7)
                nvgFillPaint(vg, nvgRadialGradient(vg, sx + ox, sy + oy, rr * 0.2, rr,
                    C(P.cloudShadow, 30), C(P.cloudShadow, 0)))
                nvgFill(vg)
            end
        end
    end
end

local function DrawLight(vg, v)
    -- 左上暖色阳光 + 四角淡淡的蓝色暗角
    nvgBeginPath(vg)
    nvgRect(vg, v.x, v.y, v.w, v.h)
    nvgFillPaint(vg, nvgRadialGradient(vg, v.x, v.y, 0, max(v.w, v.h) * 0.75,
        nvgRGBA(255, 244, 214, 46), nvgRGBA(255, 244, 214, 0)))
    nvgFill(vg)
    local cx, cy = v.x + v.w * 0.5, v.y + v.h * 0.52
    local m = max(v.w, v.h)
    nvgBeginPath(vg)
    nvgRect(vg, v.x, v.y, v.w, v.h)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, m * 0.45, m * 0.8, C(P.shadow, 0), C(P.shadow, 60)))
    nvgFill(vg)
end

-- ---------------------------------------------------------------------------
-- 13. 屏幕外指示：小岛方向 + 距离（徽标整体保持在安全区内）
-- ---------------------------------------------------------------------------
local function DrawIslandHint(vg, v, ppm, t)
    if not WR.showIslandHint then return end
    local I = Config.World.island
    local ix, iy = World.ToScreen(I.x, I.y)
    if OnScreen(ix, iy, -I.radius * ppm * 0.5) then return end
    local rx, ry = World.ToScreen(World.raft.x, World.raft.y)
    local dx, dy = ix - rx, iy - ry
    local len = sqrt(dx * dx + dy * dy)
    if len < 1 then return end
    dx, dy = dx / len, dy / len
    local pulse = 1 + sin(t * 4) * 0.06
    local R = 19 * pulse
    local m = 22 + R
    local left, right = v.x + m, v.x + v.w - m
    local top, bottom = v.y + v.h * 0.24, v.y + v.h * 0.72
    local tMax = 1e9
    if dx > 0 then tMax = min(tMax, (right - rx) / dx) elseif dx < 0 then tMax = min(tMax, (left - rx) / dx) end
    if dy > 0 then tMax = min(tMax, (bottom - ry) / dy) elseif dy < 0 then tMax = min(tMax, (top - ry) / dy) end
    local px, py = rx + dx * tMax, ry + dy * tMax
    local ax, ay = px + dx * (R + 9), py + dy * (R + 9)
    local nx, ny = -dy, dx
    nvgBeginPath(vg)
    nvgMoveTo(vg, ax, ay)
    nvgLineTo(vg, px + dx * R + nx * 8, py + dy * R + ny * 8)
    nvgLineTo(vg, px + dx * R - nx * 8, py + dy * R - ny * 8)
    nvgClosePath(vg)
    Fill(vg, P.gold)
    nvgBeginPath(vg)
    nvgCircle(vg, px, py, R)
    Fill(vg, P.shallowHi)
    Stroke(vg, P.foam, 3)
    nvgBeginPath(vg)
    nvgEllipse(vg, px, py + R * 0.38, R * 0.7, R * 0.26)
    Fill(vg, P.sand)
    nvgBeginPath(vg)
    nvgMoveTo(vg, px - R * 0.05, py + R * 0.35)
    nvgQuadTo(vg, px + R * 0.1, py - R * 0.1, px - R * 0.05, py - R * 0.4)
    Stroke(vg, P.palmTrunk, 2.5)
    for k = -1, 1, 2 do
        nvgBeginPath(vg)
        nvgMoveTo(vg, px - R * 0.05, py - R * 0.4)
        nvgQuadTo(vg, px + k * R * 0.3, py - R * 0.7, px + k * R * 0.58, py - R * 0.25)
        Stroke(vg, P.palmLeafDark, 3.5)
    end
    nvgBeginPath(vg)
    nvgCircle(vg, px, py, R)
    Stroke(vg, P.goldDeep, 1.5, 200)
    local dist = max(0, floor(World.islandDist - Config.World.reachDist + 0.5))
    local face = (UI.Theme and UI.Theme.FontFace) and UI.Theme.FontFace("sans", "bold") or "sans"
    nvgFontFace(vg, face)
    nvgFontSize(vg, 13)
    nvgTextAlign(vg, ALIGN_CENTER + ALIGN_MIDDLE)
    local ty = py + R + 12
    if dy > 0.5 then ty = py - R - 12 end
    nvgFillColor(vg, nvgRGBA(8, 40, 80, 220))
    nvgText(vg, px + 1, ty + 1.5, dist .. "m")
    nvgFillColor(vg, C(P.foam))
    nvgText(vg, px, ty, dist .. "m")
end

-- ---------------------------------------------------------------------------
-- 总入口
-- ---------------------------------------------------------------------------
function WR.Draw(vg, l)
    World.SetView(l.x, l.y, l.w, l.h)
    local v = World.view
    local ppm = v.ppm
    local hk = Config.View.heightK * ppm
    local t = World.time
    WR.drawCount = 0
    WR.handX, WR.handY = nil, nil
    nvgSave(vg)
    nvgScissor(vg, l.x, l.y, l.w, l.h)
    DrawOcean(vg, v)
    DrawSeaLife(vg, ppm, t)
    DrawIsland(vg, ppm, hk, t)
    DrawWaterMarks(vg, ppm, t)
    for i, rk in ipairs(Config.World.rocks) do DrawRock(vg, rk, ppm, hk, t, i) end
    for i, w in ipairs(Config.World.wrecks) do DrawWreck(vg, w, ppm, hk, t, i) end
    DrawWakeAndSplash(vg, ppm)
    DrawDebris(vg, ppm, hk, t)
    DrawRaft(vg, ppm, hk, t)
    DrawHook(vg, ppm)
    DrawMarker(vg, ppm, hk)
    DrawGulls(vg, ppm, hk, t)
    DrawCloudShadows(vg, ppm, t)
    DrawLight(vg, v)
    DrawIslandHint(vg, v, ppm, t)
    nvgRestore(vg)
end

-- ---------------------------------------------------------------------------
-- 全屏世界视图控件（放在 UI 根节点第一个子节点，位于 HUD 之下）
-- ---------------------------------------------------------------------------
local WorldView = UI.Widget:Extend("SeaWorldView")

function WorldView:Init(props)
    props = props or {}
    props.position = "absolute"
    props.left, props.top = 0, 0
    props.width, props.height = "100%", "100%"
    props.pointerEvents = "none"
    UI.Widget.Init(self, props)
end

function WorldView:Render(nvg)
    WR.Draw(nvg, self:GetAbsoluteLayout())
end

WR.View = WorldView

return WR
