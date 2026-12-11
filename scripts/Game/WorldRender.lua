-- ============================================================================
-- Game/WorldRender.lua · 2D 俯视海面的 NanoVG 绘制（斜俯视 2.5D 风格）
--
-- 投影规则（全游戏统一，后续换成美术图片时也按此对齐）：
--   · 地面/水面物体：纯俯视，1 米 = ppm 像素（竖屏约 39px）
--   · 有高度的部分：屏幕上移 高度 × heightK × ppm（桅杆、木箱侧面、角色、椰子树）
--   · 光源固定在左上方：阴影一律落在右下方（+0.12~0.3 米）
-- 绘制顺序：海底色 → 深浅色块 → 岛屿 → 浪花/闪光 → 礁石/沉船 → 尾迹/水花
--          → 漂流物 → 木筏（含桅帆、角色）→ 绳钩 → 金色标记 → 云影 → 海鸥 → 暗角 → 屏幕外指示
--
-- 程序化矢量美术仅用于定调；正式美术替换方案见策划方案 §8.6。
-- ============================================================================

local UI = require("urhox-libs/UI")
local Config = require("Game/Config")
local World = require("Game/World")

local WR = {}

local P = Config.Palette
local sin, cos, floor, min, max, pi = math.sin, math.cos, math.floor, math.min, math.max, math.pi

local ROUND = NVG_ROUND or 1
local ALIGN_CENTER = NVG_ALIGN_CENTER or 2
local ALIGN_MIDDLE = NVG_ALIGN_MIDDLE or 16

-- 常量色 / 常量表（Render 内不新建表）
local COL_ROCK_HI   = { 196, 202, 210 }
local COL_BARREL_HI = { 200, 136, 76 }
local COL_NUT_EDGE  = { 70, 44, 22 }
local COL_NUT_EYE   = { 60, 36, 18 }
local COL_EYE       = { 40, 30, 50 }
local COL_BLUSH     = { 255, 150, 160 }
local COL_PATCH     = { 226, 210, 176 }
local COL_HOOK      = { 210, 220, 230 }
local COL_GULL_TIP  = { 120, 130, 140 }
local CRATE_CORNERS = { { -1, 0 }, { 1, 0 }, { -1, 1 }, { 1, 1 } }
local BARREL_HOOPS  = { -0.3, 0.3 }
local RAFT_BEAMS    = { -0.33, 0.33 }
local COCONUT_PTS   = { { -0.16, 0.06 }, { 0.17, 0.1 }, { 0.0, -0.17 } }

WR.showIslandHint = false     -- 由 main 根据任务进度打开
WR.drawCount = 0              -- 调试：每帧绘制的物件数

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

local function IFloor(v) return floor(v) end

local function OnScreen(sx, sy, r)
    local v = World.view
    return sx + r > v.x and sx - r < v.x + v.w and sy + r > v.y and sy - r < v.y + v.h
end

--- 不规则圆形（礁石、沙滩、草地）：seed 决定形状，n 个点
local function Blob(vg, cx, cy, rx, ry, seed, n, wobble)
    n = n or 10
    wobble = wobble or 0.18
    nvgBeginPath(vg)
    for i = 0, n - 1 do
        local a = i / n * pi * 2
        local k = 1 + (Hash(seed, i, 5) - 0.5) * 2 * wobble
        local x, y = cx + cos(a) * rx * k, cy + sin(a) * ry * k
        if i == 0 then nvgMoveTo(vg, x, y) else nvgLineTo(vg, x, y) end
    end
    nvgClosePath(vg)
end

-- ---------------------------------------------------------------------------
-- 1. 海面
-- ---------------------------------------------------------------------------
local function DrawOcean(vg, v)
    local ppm = v.ppm
    -- 底色：阳光中心亮、四周深
    nvgBeginPath(vg)
    nvgRect(vg, v.x, v.y, v.w, v.h)
    local cx, cy = v.x + v.w * 0.5, v.y + v.h * 0.48
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, min(v.w, v.h) * 0.12, max(v.w, v.h) * 0.72,
        C(P.seaLight), C(P.seaMid)))
    nvgFill(vg)
    -- 上方远海略深（与概念图一致的纵深感）
    nvgBeginPath(vg)
    nvgRect(vg, v.x, v.y, v.w, v.h * 0.42)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, v.y, 0, v.y + v.h * 0.42, C(P.seaDeep, 110), C(P.seaDeep, 0)))
    nvgFill(vg)

    -- 深浅色块（世界坐标，随移动滚动 → 有“在航行”的感觉）
    local cell = Config.World.depthCell
    local x0, x1, y0, y1 = World.VisibleBounds(cell)
    for ix = IFloor(x0 / cell), IFloor(x1 / cell) do
        for iy = IFloor(y0 / cell), IFloor(y1 / cell) do
            local h1 = Hash(ix, iy, 1)
            if h1 < 0.75 then
                local wx = (ix + Hash(ix, iy, 2)) * cell
                local wy = (iy + Hash(ix, iy, 3)) * cell
                local r = (0.35 + 0.4 * Hash(ix, iy, 4)) * cell * ppm
                local sx, sy = World.ToScreen(wx, wy)
                if OnScreen(sx, sy, r) then
                    local dark = h1 < 0.42
                    local col = dark and P.seaDeep or P.seaGlow
                    nvgBeginPath(vg)
                    nvgCircle(vg, sx, sy, r)
                    nvgFillPaint(vg, nvgRadialGradient(vg, sx, sy, r * 0.1, r, C(col, dark and 70 or 60), C(col, 0)))
                    nvgFill(vg)
                end
            end
        end
    end
end

-- 浪花短弧 + 阳光闪烁（世界网格，随洋流缓慢漂移）
local function DrawWaves(vg, v, t)
    local ppm = v.ppm
    local cell = Config.World.waveCell
    local cur = Config.Debris.current
    local dx, dy = cur.x * t * 0.6, cur.y * t * 0.6
    local x0, x1, y0, y1 = World.VisibleBounds(1)
    nvgLineCap(vg, ROUND)
    nvgStrokeWidth(vg, max(1.5, ppm * 0.055))
    for ix = IFloor((x0 - dx) / cell), IFloor((x1 - dx) / cell) do
        for iy = IFloor((y0 - dy) / cell), IFloor((y1 - dy) / cell) do
            if Hash(ix, iy, 7) < 0.5 then
                local s = sin(t * 1.25 + Hash(ix, iy, 8) * 6.283)
                if s > 0.05 then
                    local wx = (ix + Hash(ix, iy, 9)) * cell + dx
                    local wy = (iy + Hash(ix, iy, 10)) * cell + dy
                    local sx, sy = World.ToScreen(wx, wy)
                    local w = (0.28 + 0.3 * Hash(ix, iy, 11)) * ppm * (0.75 + 0.25 * s)
                    nvgBeginPath(vg)
                    nvgMoveTo(vg, sx - w, sy + w * 0.18)
                    nvgQuadTo(vg, sx - w * 0.3, sy - w * 0.32, sx + w * 0.15, sy)
                    nvgQuadTo(vg, sx + w * 0.5, sy + w * 0.2, sx + w, sy - w * 0.05)
                    nvgStrokeColor(vg, C(P.foam, 120 * s * s))
                    nvgStroke(vg)
                end
            end
        end
    end
    -- 阳光闪点：四角星，瞬间亮起
    local sc = 2.3
    for ix = IFloor(x0 / sc), IFloor(x1 / sc) do
        for iy = IFloor(y0 / sc), IFloor(y1 / sc) do
            if Hash(ix, iy, 12) < 0.3 then
                local s = sin(t * 2.1 + Hash(ix, iy, 13) * 6.283)
                if s > 0.82 then
                    local k = (s - 0.82) / 0.18
                    local sx, sy = World.ToScreen((ix + Hash(ix, iy, 14)) * sc, (iy + Hash(ix, iy, 15)) * sc)
                    local r = ppm * 0.16 * (0.5 + k)
                    nvgBeginPath(vg)
                    nvgMoveTo(vg, sx, sy - r)
                    nvgQuadTo(vg, sx, sy, sx + r, sy)
                    nvgQuadTo(vg, sx, sy, sx, sy + r)
                    nvgQuadTo(vg, sx, sy, sx - r, sy)
                    nvgQuadTo(vg, sx, sy, sx, sy - r)
                    nvgFillColor(vg, C(P.foam, 230 * k))
                    nvgFill(vg)
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 2. 布景：小岛 / 礁石 / 沉船
-- ---------------------------------------------------------------------------
local function DrawPalm(vg, bx, by, hpx, lean, ppm, t, idx)
    local seed = idx * 1.7       -- 角度相位（浮点）；idx 用于哈希（整数）
    -- 树影（右下方）
    nvgBeginPath(vg)
    nvgEllipse(vg, bx + hpx * 0.45 + lean * 0.5, by + hpx * 0.18, ppm * 1.3, ppm * 0.6)
    nvgFillColor(vg, C(P.shadow, 45))
    nvgFill(vg)
    -- 树干：弯曲向上
    local tx, ty = bx + lean, by - hpx
    nvgBeginPath(vg)
    nvgMoveTo(vg, bx, by)
    nvgQuadTo(vg, bx + lean * 0.1, by - hpx * 0.6, tx, ty)
    nvgLineCap(vg, ROUND)
    nvgStrokeColor(vg, C(P.palmTrunk))
    nvgStrokeWidth(vg, ppm * 0.26)
    nvgStroke(vg)
    nvgStrokeColor(vg, C(P.bambooDark, 160))
    nvgStrokeWidth(vg, ppm * 0.08)
    nvgStroke(vg)
    -- 树冠：俯视放射状叶片
    local sway = sin(t * 1.1 + seed) * 0.06
    for i = 0, 6 do
        local a = i / 7 * pi * 2 + seed + sway
        local len = ppm * (1.35 + 0.25 * Hash(idx, i, 3))
        local ex, ey = tx + cos(a) * len, ty + sin(a) * len * 0.8 + ppm * 0.25
        local nx, ny = -sin(a) * ppm * 0.32, cos(a) * ppm * 0.32
        local mx, my = tx + cos(a) * len * 0.5, ty + sin(a) * len * 0.4 - ppm * 0.15
        nvgBeginPath(vg)
        nvgMoveTo(vg, tx, ty)
        nvgQuadTo(vg, mx + nx, my + ny, ex, ey)
        nvgQuadTo(vg, mx - nx, my - ny, tx, ty)
        nvgFillColor(vg, C((i % 2 == 0) and P.palmLeaf or P.palmLeafDark))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgMoveTo(vg, tx, ty)
        nvgQuadTo(vg, mx, my, ex, ey)
        nvgStrokeColor(vg, C(P.palmLeafDark, 200))
        nvgStrokeWidth(vg, 1.2)
        nvgStroke(vg)
    end
    for i = 0, 2 do
        local a = i * 2.1 + seed
        nvgBeginPath(vg)
        nvgCircle(vg, tx + cos(a) * ppm * 0.16, ty + sin(a) * ppm * 0.12 + ppm * 0.08, ppm * 0.14)
        nvgFillColor(vg, C(P.coconut))
        nvgFill(vg)
    end
end

local PALMS = {   -- 相对岛心（米）：x, y, 高度, 倾斜（米）；按 y 从北到南排好，南边的后画
    { 1.0, 3.6, 3.8, 0.4 }, { -3.5, 2.0, 3.4, -0.6 }, { 3.8, 0.8, 3.0, 0.9 }, { 0.2, 0.6, 4.2, 0.2 },
    { -1.2, -1.2, 3.6, -0.3 }, { -4.6, -2.2, 2.8, -0.8 }, { 2.2, -3.0, 3.1, 0.7 },
}

local function DrawIsland(vg, v, t)
    local I = Config.World.island
    local ppm = v.ppm
    local sx, sy = World.ToScreen(I.x, I.y)
    local R = I.radius * ppm
    if not OnScreen(sx, sy, R * 2.2) then return end
    -- 浅滩：青绿渐变
    nvgBeginPath(vg)
    nvgCircle(vg, sx, sy, R * 2.0)
    nvgFillPaint(vg, nvgRadialGradient(vg, sx, sy, R * 0.9, R * 2.0, C(P.shallow, 230), C(P.shallow, 0)))
    nvgFill(vg)
    -- 拍岸白浪（呼吸）
    local k = 1.12 + sin(t * 1.4) * 0.03
    Blob(vg, sx, sy, R * k, R * 0.92 * k, 31, 18, 0.1)
    nvgStrokeColor(vg, C(P.foam, 200))
    nvgStrokeWidth(vg, max(2, ppm * 0.12))
    nvgStroke(vg)
    -- 沙滩
    Blob(vg, sx, sy, R * 1.05, R * 0.88, 31, 18, 0.1)
    nvgFillColor(vg, C(P.sandDark))
    nvgFill(vg)
    Blob(vg, sx - ppm * 0.15, sy - ppm * 0.2, R * 0.98, R * 0.8, 31, 18, 0.1)
    nvgFillColor(vg, C(P.sand))
    nvgFill(vg)
    -- 草地
    Blob(vg, sx - ppm * 0.4, sy - ppm * 0.6, R * 0.66, R * 0.52, 47, 14, 0.16)
    nvgFillPaint(vg, nvgLinearGradient(vg, sx, sy - R * 0.6, sx, sy + R * 0.4, C(P.grass), C(P.grassDark)))
    nvgFill(vg)
    -- 岸边礁石
    for i = 0, 3 do
        local a = 0.6 + i * 1.5
        local rx, ry = sx + cos(a) * R * 0.95, sy + sin(a) * R * 0.8
        Blob(vg, rx, ry + ppm * 0.15, ppm * 0.7, ppm * 0.45, 60 + i, 8, 0.2)
        nvgFillColor(vg, C(P.rockDark))
        nvgFill(vg)
        Blob(vg, rx, ry, ppm * 0.65, ppm * 0.4, 60 + i, 8, 0.2)
        nvgFillColor(vg, C(P.rock))
        nvgFill(vg)
    end
    -- 椰子树（按 y 从北到南绘制，南边的盖住北边的）
    for i = 1, #PALMS do
        local p = PALMS[i]
        local bx, by = World.ToScreen(I.x + p[1], I.y + p[2])
        DrawPalm(vg, bx, by, p[3] * ppm * Config.View.heightK, p[4] * ppm, ppm, t, i)
    end
end

local function DrawRock(vg, rk, ppm, t, idx)
    local sx, sy = World.ToScreen(rk.x, rk.y)
    local r = rk.s * ppm
    if not OnScreen(sx, sy, r * 2) then return end
    local f = 1.3 + sin(t * 1.6 + idx) * 0.05
    nvgBeginPath(vg)
    nvgEllipse(vg, sx, sy + r * 0.1, r * f * 1.1, r * f * 0.85)
    nvgFillColor(vg, C(P.foam, 70))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.foam, 170))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
    local hk = r * 0.35
    Blob(vg, sx + r * 0.08, sy + r * 0.12, r * 1.0, r * 0.75, 70 + idx, 9, 0.2)
    nvgFillColor(vg, C(P.rockDark))
    nvgFill(vg)
    Blob(vg, sx, sy - hk, r * 0.92, r * 0.68, 70 + idx, 9, 0.2)
    nvgFillPaint(vg, nvgLinearGradient(vg, sx - r, sy - hk - r, sx + r, sy - hk + r, C(COL_ROCK_HI), C(P.rock)))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, sx - r * 0.3, sy - hk - r * 0.25, r * 0.28, r * 0.12)
    nvgFillColor(vg, C(P.foam, 90))
    nvgFill(vg)
end

local function DrawWreck(vg, w, ppm, t, idx)
    local sx, sy = World.ToScreen(w.x, w.y)
    local L, W = 3.4 * w.s * ppm, 1.4 * w.s * ppm
    if not OnScreen(sx, sy, L) then return end
    nvgSave(vg)
    nvgTranslate(vg, sx, sy)
    nvgRotate(vg, w.rot * pi / 180)
    -- 浪圈
    nvgBeginPath(vg)
    nvgEllipse(vg, 0, 0, L * 0.62, W * 0.85)
    nvgFillColor(vg, C(P.foam, 60))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.foam, 150 + 40 * sin(t * 1.5 + idx)))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
    -- 船壳
    local function Hull(scale)
        nvgBeginPath(vg)
        nvgMoveTo(vg, -L * 0.5 * scale, -W * 0.42 * scale)
        nvgLineTo(vg, L * 0.18 * scale, -W * 0.5 * scale)
        nvgQuadTo(vg, L * 0.5 * scale, -W * 0.2 * scale, L * 0.52 * scale, 0)
        nvgQuadTo(vg, L * 0.5 * scale, W * 0.2 * scale, L * 0.18 * scale, W * 0.5 * scale)
        nvgLineTo(vg, -L * 0.5 * scale, W * 0.42 * scale)
        -- 断裂的船尾（锯齿）
        nvgLineTo(vg, -L * 0.44 * scale, W * 0.15 * scale)
        nvgLineTo(vg, -L * 0.53 * scale, 0)
        nvgLineTo(vg, -L * 0.43 * scale, -W * 0.2 * scale)
        nvgClosePath(vg)
    end
    Hull(1.0)
    nvgFillColor(vg, C(P.wreckDark))
    nvgFill(vg)
    Hull(0.86)
    nvgFillColor(vg, C(P.wreck))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.wreckDark, 200))
    nvgStrokeWidth(vg, 1.2)
    for i = -2, 2 do
        nvgBeginPath(vg)
        nvgMoveTo(vg, -L * 0.4, i * W * 0.15)
        nvgLineTo(vg, L * 0.3, i * W * 0.15)
        nvgStroke(vg)
    end
    -- 船尾没入水中
    nvgBeginPath(vg)
    nvgRect(vg, -L * 0.56, -W * 0.6, L * 0.5, W * 1.2)
    nvgFillPaint(vg, nvgLinearGradient(vg, -L * 0.56, 0, -L * 0.1, 0, C(P.seaMid, 220), C(P.seaMid, 0)))
    nvgFill(vg)
    -- 折断的桅杆
    nvgBeginPath(vg)
    nvgMoveTo(vg, L * 0.05, -W * 0.05)
    nvgLineTo(vg, L * 0.55, W * 0.75)
    nvgLineCap(vg, ROUND)
    nvgStrokeColor(vg, C(P.wreckDark))
    nvgStrokeWidth(vg, ppm * 0.14)
    nvgStroke(vg)
    nvgRestore(vg)
end

-- ---------------------------------------------------------------------------
-- 3. 尾迹 / 水花
-- ---------------------------------------------------------------------------
local function DrawWakeAndSplash(vg, ppm)
    for i = 1, #World.wake do
        local w = World.wake[i]
        if w.on then
            local k = w.t / w.life
            local sx, sy = World.ToScreen(w.x, w.y)
            local r = (0.22 + 0.5 * k) * w.s * ppm
            nvgBeginPath(vg)
            nvgEllipse(vg, sx, sy, r, r * 0.75)
            nvgFillColor(vg, C(P.foam, 150 * (1 - k)))
            nvgFill(vg)
        end
    end
    for i = 1, #World.splash do
        local p = World.splash[i]
        if p.on then
            local k = p.t / p.life
            local sx, sy = World.ToScreen(p.x, p.y)
            local r = (0.3 + 1.1 * k) * p.s * ppm
            nvgBeginPath(vg)
            nvgCircle(vg, sx, sy, r)
            nvgStrokeColor(vg, C(P.foam, 230 * (1 - k)))
            nvgStrokeWidth(vg, 1 + 3 * (1 - k))
            nvgStroke(vg)
            -- 溅起的水珠
            local hgt = 4 * k * (1 - k) * 0.7 * ppm * Config.View.heightK
            for j = 0, 5 do
                local a = j / 6 * pi * 2 + 0.4
                local d = r * 0.8
                nvgBeginPath(vg)
                nvgCircle(vg, sx + cos(a) * d, sy + sin(a) * d * 0.8 - hgt, max(1, ppm * 0.07 * (1 - k)))
                nvgFillColor(vg, C(P.foam, 255 * (1 - k)))
                nvgFill(vg)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 4. 漂流物
-- ---------------------------------------------------------------------------
local function Board(vg, ox, oy, len, wid, ang, light)
    nvgSave(vg)
    nvgTranslate(vg, ox, oy)
    nvgRotate(vg, ang)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -len / 2, -wid / 2, len, wid, wid * 0.2)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, -wid / 2, 0, wid / 2,
        C(light and P.bambooLight or P.crateLight), C(P.crateDark)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.crateDark, 220))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -len * 0.42, -wid * 0.12)
    nvgLineTo(vg, len * 0.3, -wid * 0.12)
    nvgMoveTo(vg, -len * 0.2, wid * 0.16)
    nvgLineTo(vg, len * 0.44, wid * 0.16)
    nvgStrokeColor(vg, C(P.crateDark, 110))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, -len * 0.44, 0, max(1, wid * 0.08))
    nvgCircle(vg, len * 0.44, 0, max(1, wid * 0.08))
    nvgFillColor(vg, C(P.metal))
    nvgFill(vg)
    nvgRestore(vg)
end

--- 2.5D 方盒：cx,cy = 地面中心；wx/wy 占地像素；hz 高度像素
local function Box(vg, cx, cy, wx, wy, hz, top, side, dark)
    nvgBeginPath(vg)
    nvgRect(vg, cx - wx / 2, cy + wy / 2 - hz, wx, hz)
    nvgFillColor(vg, C(side))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, cx - wx / 2, cy - wy / 2 - hz, wx, wy)
    nvgFillColor(vg, C(top))
    nvgFill(vg)
    nvgStrokeColor(vg, C(dark))
    nvgStrokeWidth(vg, 1.2)
    nvgBeginPath(vg)
    nvgRect(vg, cx - wx / 2, cy - wy / 2 - hz, wx, wy + hz)
    nvgMoveTo(vg, cx - wx / 2, cy + wy / 2 - hz)
    nvgLineTo(vg, cx + wx / 2, cy + wy / 2 - hz)
    nvgStroke(vg)
end

local function DrawCrate(vg, ppm, bob)
    local S = 0.74 * ppm
    local hz = S * 0.45 + bob
    Box(vg, 0, 0, S, S * 0.9, hz, P.crateLight, P.crate, P.crateDark)
    local top = -S * 0.45 - hz
    -- 顶面木板缝 + 十字绑带
    nvgStrokeColor(vg, C(P.crateDark, 160))
    nvgStrokeWidth(vg, 1)
    nvgBeginPath(vg)
    for i = 1, 2 do
        local y = top + S * 0.9 * i / 3
        nvgMoveTo(vg, -S / 2, y)
        nvgLineTo(vg, S / 2, y)
    end
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, -S / 2, top)
    nvgLineTo(vg, S / 2, top + S * 0.9)
    nvgMoveTo(vg, S / 2, top)
    nvgLineTo(vg, -S / 2, top + S * 0.9)
    nvgStrokeColor(vg, C(P.rope, 230))
    nvgStrokeWidth(vg, max(1.5, S * 0.07))
    nvgStroke(vg)
    -- 金属包角
    nvgFillColor(vg, C(P.metal))
    for _, cxy in ipairs(CRATE_CORNERS) do
        nvgBeginPath(vg)
        nvgRect(vg, cxy[1] * S / 2 - (cxy[1] > 0 and S * 0.14 or 0), top + cxy[2] * (S * 0.9 - S * 0.14), S * 0.14, S * 0.14)
        nvgFill(vg)
    end
end

local function DrawBarrel(vg, ppm)
    local L, W = 0.95 * ppm, 0.6 * ppm
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -L / 2, -W / 2, L, W, W * 0.35)
    nvgFillPaint(vg, nvgLinearGradient(vg, 0, -W / 2, 0, W / 2, C(COL_BARREL_HI), C(P.crateDark)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.crateDark))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    -- 铁箍
    nvgStrokeColor(vg, C(P.metal))
    nvgStrokeWidth(vg, max(1.5, ppm * 0.06))
    for _, f in ipairs(BARREL_HOOPS) do
        nvgBeginPath(vg)
        nvgMoveTo(vg, L * f, -W / 2 + 1)
        nvgQuadTo(vg, L * f + W * 0.08, 0, L * f, W / 2 - 1)
        nvgStroke(vg)
    end
    -- 桶底
    nvgBeginPath(vg)
    nvgEllipse(vg, L / 2 - W * 0.08, 0, W * 0.16, W * 0.46)
    nvgFillColor(vg, C(P.crateLight))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.metal))
    nvgStrokeWidth(vg, 1.5)
    nvgStroke(vg)
    -- 高光
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -L * 0.42, -W * 0.36, L * 0.7, W * 0.12, W * 0.06)
    nvgFillColor(vg, C(P.foam, 70))
    nvgFill(vg)
end

local function DrawCoconuts(vg, ppm)
    local r = 0.22 * ppm
    local pts = COCONUT_PTS
    for i = 1, 3 do
        local x, y = pts[i][1] * ppm, pts[i][2] * ppm
        nvgBeginPath(vg)
        nvgCircle(vg, x, y, r)
        nvgFillPaint(vg, nvgRadialGradient(vg, x - r * 0.35, y - r * 0.35, r * 0.1, r * 1.1, C(P.coconutLight), C(P.coconut)))
        nvgFill(vg)
        nvgStrokeColor(vg, C(COL_NUT_EDGE))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)
    end
    -- 椰子“三个眼”
    nvgFillColor(vg, C(COL_NUT_EYE))
    for j = 0, 2 do
        nvgBeginPath(vg)
        nvgCircle(vg, cos(j * 2.09) * r * 0.25, -0.17 * ppm + sin(j * 2.09) * r * 0.25, max(1, r * 0.1))
        nvgFill(vg)
    end
    -- 叶子
    nvgBeginPath(vg)
    nvgMoveTo(vg, 0.1 * ppm, -0.3 * ppm)
    nvgQuadTo(vg, 0.45 * ppm, -0.5 * ppm, 0.6 * ppm, -0.2 * ppm)
    nvgQuadTo(vg, 0.35 * ppm, -0.22 * ppm, 0.1 * ppm, -0.3 * ppm)
    nvgFillColor(vg, C(P.leafGreen))
    nvgFill(vg)
end

local function DrawLeaves(vg, ppm)
    local L = 1.3 * ppm
    nvgLineCap(vg, ROUND)
    for i = 0, 6 do
        local f = -0.42 + i * 0.13
        local x = f * L
        for s = -1, 1, 2 do
            local len = ppm * (0.5 - math.abs(f) * 0.35)
            nvgBeginPath(vg)
            nvgMoveTo(vg, x, 0)
            nvgQuadTo(vg, x + len * 0.3, s * len * 0.5, x + len * 0.55, s * len)
            nvgQuadTo(vg, x + len * 0.15, s * len * 0.6, x, 0)
            nvgFillColor(vg, C((i % 2 == 0) and P.leafGreen or P.palmLeaf))
            nvgFill(vg)
        end
    end
    nvgBeginPath(vg)
    nvgMoveTo(vg, -L * 0.55, 0)
    nvgQuadTo(vg, 0, -ppm * 0.08, L * 0.5, ppm * 0.02)
    nvgStrokeColor(vg, C(P.palmTrunk))
    nvgStrokeWidth(vg, max(1.5, ppm * 0.06))
    nvgStroke(vg)
end

local FLOAT_R = { plank = 0.9, crate = 0.6, barrel = 0.65, coconut = 0.45, leaves = 0.8 }

local function DrawDebris(vg, ppm, t)
    for i = 1, #World.debris do
        local s = World.debris[i]
        if s.active then
            local sx, sy = World.ToScreen(s.x, s.y)
            local fr = (FLOAT_R[s.type] or 0.7) * ppm * s.scale
            if OnScreen(sx, sy, fr * 2) then
                WR.drawCount = WR.drawCount + 1
                local bob = sin(t * 1.7 + s.phase) * ppm * 0.03
                -- 水下阴影 + 扩散的涟漪
                nvgBeginPath(vg)
                nvgEllipse(vg, sx + ppm * 0.14, sy + ppm * 0.16, fr, fr * 0.8)
                nvgFillColor(vg, C(P.shadow, 55))
                nvgFill(vg)
                local k = (t * 0.55 + s.phase / 6.283) % 1
                nvgBeginPath(vg)
                nvgEllipse(vg, sx, sy, fr * (1.0 + 0.6 * k), fr * (0.85 + 0.5 * k))
                nvgStrokeColor(vg, C(P.foam, 140 * (1 - k)))
                nvgStrokeWidth(vg, 1.5)
                nvgStroke(vg)
                nvgBeginPath(vg)
                nvgEllipse(vg, sx, sy, fr * 0.92, fr * 0.75)
                nvgStrokeColor(vg, C(P.foam, 170))
                nvgStrokeWidth(vg, 2)
                nvgStroke(vg)
                nvgSave(vg)
                nvgTranslate(vg, sx, sy + bob)
                nvgScale(vg, s.scale, s.scale)
                local tp = s.type
                if tp == "crate" then
                    nvgRotate(vg, sin(t * 1.2 + s.phase) * 0.05)
                    DrawCrate(vg, ppm, bob * 0.5)
                elseif tp == "plank" then
                    nvgRotate(vg, s.rot)
                    Board(vg, 0, 0, 1.5 * ppm, 0.3 * ppm, 0, false)
                    Board(vg, 0.12 * ppm, 0.24 * ppm, 1.05 * ppm, 0.27 * ppm, -0.38, true)
                elseif tp == "barrel" then
                    nvgRotate(vg, s.rot)
                    DrawBarrel(vg, ppm)
                elseif tp == "coconut" then
                    nvgRotate(vg, s.rot * 0.5)
                    DrawCoconuts(vg, ppm)
                else
                    nvgRotate(vg, s.rot)
                    DrawLeaves(vg, ppm)
                end
                nvgRestore(vg)
            end
        end
    end
end

-- ---------------------------------------------------------------------------
-- 5. 木筏 + 桅帆 + 角色
-- ---------------------------------------------------------------------------
local function DrawSail(vg, mx, my, ppm, hk, t)
    -- 桅杆
    nvgLineCap(vg, ROUND)
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx, my)
    nvgLineTo(vg, mx, my - 2.75 * hk)
    nvgStrokeColor(vg, C(P.bambooDark))
    nvgStrokeWidth(vg, max(3, ppm * 0.11))
    nvgStroke(vg)
    -- 帆：顶部挂在横杆，右缘被风鼓起，下摆破损飘动
    local top, bot = my - 2.5 * hk, my - 0.85 * hk
    local W = 1.55 * ppm
    local fl = sin(t * 3.1) * ppm * 0.04
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx, top)
    nvgLineTo(vg, mx + W, top - ppm * 0.05)
    nvgQuadTo(vg, mx + W + ppm * 0.28 + fl, (top + bot) * 0.5, mx + W * 0.92, bot + fl)
    -- 破损下摆（锯齿）
    local n = 6
    for i = 1, n do
        local f = 1 - i / n
        local x = mx + W * 0.92 * f
        local y = bot + ((i % 2 == 0) and -ppm * 0.1 or ppm * 0.08) + sin(t * 3.4 + i) * ppm * 0.03
        nvgLineTo(vg, x, y)
    end
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg, mx, top, mx + W, bot, C(P.sail), C(P.sailShade)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.sailShade))
    nvgStrokeWidth(vg, 1.2)
    nvgStroke(vg)
    -- 补丁 + 破洞
    nvgBeginPath(vg)
    nvgRect(vg, mx + W * 0.55, top + (bot - top) * 0.28, W * 0.22, (bot - top) * 0.22)
    nvgFillColor(vg, C(COL_PATCH))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.rope, 140))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, mx + W * 0.28, top + (bot - top) * 0.62, ppm * 0.09, ppm * 0.06)
    nvgFillColor(vg, C(P.seaMid, 200))
    nvgFill(vg)
    -- 横杆 + 拉绳
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx - ppm * 0.1, top + 1)
    nvgLineTo(vg, mx + W + ppm * 0.12, top - ppm * 0.06)
    nvgStrokeColor(vg, C(P.bambooDark))
    nvgStrokeWidth(vg, max(2, ppm * 0.07))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx + W + ppm * 0.1, top - ppm * 0.05)
    nvgLineTo(vg, mx + W * 1.05, my + ppm * 0.9)
    nvgMoveTo(vg, mx, my - 2.75 * hk)
    nvgLineTo(vg, mx - ppm * 0.55, my + ppm * 0.4)
    nvgStrokeColor(vg, C(P.rope, 200))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    -- 桅顶小旗
    local fy = my - 2.75 * hk
    nvgBeginPath(vg)
    nvgMoveTo(vg, mx, fy)
    nvgQuadTo(vg, mx + ppm * 0.25, fy + ppm * 0.05 + sin(t * 5) * 2, mx + ppm * 0.45, fy + ppm * 0.02)
    nvgLineTo(vg, mx, fy + ppm * 0.2)
    nvgFillColor(vg, C(P.robeAccent))
    nvgFill(vg)
end

local function DrawCharacter(vg, cx, cy, ppm, hk, t)
    local r = World.raft
    local fx, fy = cos(r.face), sin(r.face)
    local facingAway = fy > 0.35
    local hook = World.hook
    -- 脚下阴影
    nvgBeginPath(vg)
    nvgEllipse(vg, cx + ppm * 0.06, cy + ppm * 0.04, ppm * 0.36, ppm * 0.2)
    nvgFillColor(vg, C(P.shadow, 70))
    nvgFill(vg)
    local headY = cy - 1.36 * hk
    local hr = 0.3 * ppm
    local sway = sin(t * 2.3) * ppm * 0.05
    -- 长发（背后）：面朝镜头时先画，在身体后面
    local function BackHair()
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - hr * 0.95, headY)
        nvgQuadTo(vg, cx - hr * 1.15 - fx * ppm * 0.1, cy - 0.7 * hk, cx - hr * 0.6 - fx * ppm * 0.15 + sway, cy - 0.55 * hk)
        nvgLineTo(vg, cx + hr * 0.6 - fx * ppm * 0.15 + sway, cy - 0.55 * hk)
        nvgQuadTo(vg, cx + hr * 1.15 - fx * ppm * 0.1, cy - 0.7 * hk, cx + hr * 0.95, headY)
        nvgClosePath(vg)
        nvgFillColor(vg, C(P.hair))
        nvgFill(vg)
    end
    if not facingAway then BackHair() end
    -- 飘带（腰带尾端，随风飘向身后）
    local bx, by = cx - fx * ppm * 0.1, cy - 0.72 * hk
    for k = -1, 1, 2 do
        nvgBeginPath(vg)
        nvgMoveTo(vg, bx, by)
        local ex = bx - fx * ppm * 0.55 + k * ppm * 0.1 + sin(t * 3 + k) * ppm * 0.06
        local ey = by + ppm * 0.25 + fy * ppm * 0.2
        nvgQuadTo(vg, (bx + ex) * 0.5 + k * ppm * 0.1, (by + ey) * 0.5 - ppm * 0.08, ex, ey)
        nvgStrokeColor(vg, C(P.robeAccent))
        nvgStrokeWidth(vg, max(2, ppm * 0.07))
        nvgLineCap(vg, ROUND)
        nvgStroke(vg)
    end
    -- 裙摆
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - ppm * 0.17, cy - 0.78 * hk)
    nvgLineTo(vg, cx + ppm * 0.17, cy - 0.78 * hk)
    nvgLineTo(vg, cx + ppm * 0.33, cy - ppm * 0.02)
    nvgQuadTo(vg, cx, cy + ppm * 0.1 + sin(t * 2) * 1.5, cx - ppm * 0.33, cy - ppm * 0.02)
    nvgClosePath(vg)
    nvgFillPaint(vg, nvgLinearGradient(vg, cx, cy - 0.8 * hk, cx, cy, C(P.robe), C(P.robeShade)))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.robeShade))
    nvgStrokeWidth(vg, 1)
    nvgStroke(vg)
    -- 上衣 + 腰带
    nvgBeginPath(vg)
    nvgRoundedRect(vg, cx - ppm * 0.18, cy - 1.12 * hk, ppm * 0.36, 0.38 * hk, ppm * 0.08)
    nvgFillColor(vg, C(P.robe))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgRect(vg, cx - ppm * 0.19, cy - 0.84 * hk, ppm * 0.38, ppm * 0.08)
    nvgFillColor(vg, C(P.robeAccent))
    nvgFill(vg)
    -- 手臂：抛钩时右臂抬起指向目标
    local shY = cy - 1.06 * hk
    local lhx, lhy = cx - ppm * 0.26, cy - 0.66 * hk
    local rhx, rhy = cx + ppm * 0.26, cy - 0.66 * hk
    if hook.state == "throw" then
        local up = 1 - hook.k
        rhx, rhy = cx + ppm * 0.2 + fx * ppm * 0.3, shY - (0.35 * up + 0.05) * hk * 2.2 - fy * ppm * 0.15
    elseif hook.state == "pull" then
        rhx, rhy = cx + fx * ppm * 0.38, shY - fy * ppm * 0.2 + ppm * 0.05
        lhx, lhy = cx + fx * ppm * 0.3 - ppm * 0.1, shY - fy * ppm * 0.15 + ppm * 0.1
    end
    nvgLineCap(vg, ROUND)
    nvgStrokeColor(vg, C(P.robe))
    nvgStrokeWidth(vg, max(2.5, ppm * 0.11))
    nvgBeginPath(vg)
    nvgMoveTo(vg, cx - ppm * 0.17, shY)
    nvgLineTo(vg, lhx, lhy)
    nvgMoveTo(vg, cx + ppm * 0.17, shY)
    nvgLineTo(vg, rhx, rhy)
    nvgStroke(vg)
    nvgFillColor(vg, C(P.skin))
    nvgBeginPath(vg)
    nvgCircle(vg, lhx, lhy, ppm * 0.06)
    nvgCircle(vg, rhx, rhy, ppm * 0.06)
    nvgFill(vg)
    WR.handX, WR.handY = rhx, rhy
    -- 头
    nvgBeginPath(vg)
    nvgCircle(vg, cx, headY, hr)
    nvgFillColor(vg, C(P.skin))
    nvgFill(vg)
    if facingAway then
        -- 背面：整头黑发 + 高光弧
        nvgBeginPath(vg)
        nvgCircle(vg, cx, headY - hr * 0.04, hr * 1.06)
        nvgFillColor(vg, C(P.hair))
        nvgFill(vg)
        BackHair()
    else
        -- 正/侧面：刘海 + 眼睛 + 腮红
        local ex = fx * hr * 0.32
        nvgFillColor(vg, C(COL_EYE))
        for k = -1, 1, 2 do
            nvgBeginPath(vg)
            nvgEllipse(vg, cx + ex + k * hr * 0.36, headY + hr * 0.12, hr * 0.1, hr * 0.15)
            nvgFill(vg)
        end
        nvgFillColor(vg, C(P.foam))
        for k = -1, 1, 2 do
            nvgBeginPath(vg)
            nvgCircle(vg, cx + ex + k * hr * 0.36 + hr * 0.03, headY + hr * 0.07, hr * 0.04)
            nvgFill(vg)
        end
        nvgFillColor(vg, C(COL_BLUSH, 120))
        for k = -1, 1, 2 do
            nvgBeginPath(vg)
            nvgEllipse(vg, cx + ex + k * hr * 0.5, headY + hr * 0.36, hr * 0.14, hr * 0.07)
            nvgFill(vg)
        end
        -- 刘海：上半圆 + 锯齿
        nvgBeginPath(vg)
        nvgMoveTo(vg, cx - hr * 1.05, headY + hr * 0.15)
        nvgArc(vg, cx, headY, hr * 1.05, pi * 1.0, pi * 2.0, NVG_CW or 2)
        nvgLineTo(vg, cx + hr * 1.05, headY + hr * 0.15)
        local steps = 6
        for i = 1, steps do
            local x = cx + hr * 1.05 - (2.1 * hr) * i / steps + ex * 0.4
            local y = headY + ((i % 2 == 1) and -hr * 0.12 or -hr * 0.32)
            nvgLineTo(vg, x, y)
        end
        nvgClosePath(vg)
        nvgFillColor(vg, C(P.hair))
        nvgFill(vg)
    end
    -- 发顶高光
    nvgBeginPath(vg)
    nvgArc(vg, cx, headY, hr * 0.8, pi * 1.15, pi * 1.55, NVG_CW or 2)
    nvgStrokeColor(vg, C(P.hairHi, 200))
    nvgStrokeWidth(vg, max(1.5, hr * 0.14))
    nvgStroke(vg)
    -- 高马尾（向身后甩动）
    local px, py = cx - fx * hr * 0.6, headY - hr * 0.75
    local tipX = px - fx * ppm * 0.55 + sway * 1.5
    local tipY = py + ppm * 0.15 + fy * ppm * 0.1 + sin(t * 2.0) * ppm * 0.04
    nvgBeginPath(vg)
    nvgMoveTo(vg, px - hr * 0.2, py)
    nvgQuadTo(vg, (px + tipX) * 0.5, py - ppm * 0.2, tipX, tipY)
    nvgQuadTo(vg, (px + tipX) * 0.5 + hr * 0.1, py, px + hr * 0.2, py)
    nvgClosePath(vg)
    nvgFillColor(vg, C(P.hair))
    nvgFill(vg)
    -- 紫色发饰
    nvgBeginPath(vg)
    nvgCircle(vg, px, py, hr * 0.22)
    nvgFillColor(vg, C(P.robeAccent))
    nvgFill(vg)
end

local function DrawRaft(vg, ppm, t)
    local R = Config.Raft
    local r = World.raft
    local hk = Config.View.heightK * ppm
    local sx, sy = World.ToScreen(r.x, r.y)
    local n = R.logCount
    local lw = R.logWidth * ppm
    local W = n * lw
    local L = R.logLength * ppm
    nvgSave(vg)
    nvgTranslate(vg, sx, sy)
    nvgRotate(vg, sin(t * 0.9) * R.rockAmp * pi / 180)
    local b = 1 + sin(t * 1.4) * R.bobAmp
    nvgScale(vg, b, b)
    -- 阴影 + 泡沫边
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -W / 2 + ppm * 0.22, -L / 2 + ppm * 0.3, W, L, lw * 0.5)
    nvgFillColor(vg, C(P.shadow, 75))
    nvgFill(vg)
    local fo = ppm * (0.22 + sin(t * 2.0) * 0.03 + r.speed * 0.04)
    nvgBeginPath(vg)
    nvgRoundedRect(vg, -W / 2 - fo, -L / 2 - fo, W + fo * 2, L + fo * 2, lw)
    nvgFillColor(vg, C(P.foam, 55))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.foam, 170))
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)
    -- 竹子
    for i = 0, n - 1 do
        local x = -W / 2 + i * lw
        local var = ((i * 37) % 5 - 2) * 0.06 * ppm
        local y0 = -L / 2 - var
        local len = L + var * 0.6
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + 0.5, y0, lw - 1, len, lw * 0.45)
        nvgFillPaint(vg, nvgLinearGradient(vg, x, 0, x + lw, 0,
            C((i % 4 == 2) and P.bamboo or P.bambooLight), C(P.bambooDark)))
        nvgFill(vg)
        nvgStrokeColor(vg, C(P.bambooDark, 200))
        nvgStrokeWidth(vg, 1)
        nvgStroke(vg)
        -- 竹节
        nvgBeginPath(vg)
        for j = 1, 3 do
            local yy = y0 + len * (j / 4 + ((i * 13 + j * 7) % 5 - 2) * 0.025)
            nvgMoveTo(vg, x + 1.5, yy)
            nvgLineTo(vg, x + lw - 1.5, yy)
        end
        nvgStrokeColor(vg, C(P.bambooDark, 170))
        nvgStrokeWidth(vg, max(1, ppm * 0.035))
        nvgStroke(vg)
        -- 高光
        nvgBeginPath(vg)
        nvgRoundedRect(vg, x + lw * 0.2, y0 + lw * 0.3, lw * 0.18, len - lw * 0.6, lw * 0.09)
        nvgFillColor(vg, C(P.foam, 70))
        nvgFill(vg)
    end
    -- 横梁 + 绑绳
    for _, f in ipairs(RAFT_BEAMS) do
        local yy = L * f
        nvgBeginPath(vg)
        nvgRoundedRect(vg, -W / 2 - ppm * 0.12, yy - ppm * 0.08, W + ppm * 0.24, ppm * 0.16, ppm * 0.08)
        nvgFillPaint(vg, nvgLinearGradient(vg, 0, yy - ppm * 0.08, 0, yy + ppm * 0.08, C(P.bamboo), C(P.bambooDark)))
        nvgFill(vg)
        nvgFillColor(vg, C(P.rope))
        for i = 0, n - 1, 2 do
            local x = -W / 2 + i * lw + lw * 0.5
            nvgBeginPath(vg)
            nvgRect(vg, x - ppm * 0.05, yy - ppm * 0.12, ppm * 0.1, ppm * 0.24)
            nvgFill(vg)
        end
    end
    -- 甲板物件（由北向南）：绳卷 → 桅帆 → 角色 → 木箱
    local cxr, cyr = 0.95 * ppm, -1.1 * ppm
    for k = 0, 2 do
        nvgBeginPath(vg)
        nvgCircle(vg, cxr, cyr, ppm * (0.24 - k * 0.06))
        nvgStrokeColor(vg, C(k == 1 and P.bambooDark or P.rope))
        nvgStrokeWidth(vg, max(2, ppm * 0.06))
        nvgStroke(vg)
    end
    DrawSail(vg, -0.65 * ppm, -1.0 * ppm, ppm, hk, t)
    DrawCharacter(vg, World.CHAR_X * ppm, -World.CHAR_Y * ppm, ppm, hk, t)
    Box(vg, -0.95 * ppm, 1.0 * ppm, 0.62 * ppm, 0.55 * ppm, 0.42 * hk, P.crateLight, P.crate, P.crateDark)
    nvgRestore(vg)
    -- 手的屏幕坐标（绳子起点）：考虑缩放/摇晃的误差很小，直接平移
    if WR.handX then WR.handX, WR.handY = WR.handX + sx, WR.handY + sy end
end

-- ---------------------------------------------------------------------------
-- 6. 绳钩 + 金色目标标记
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
    nvgStrokeColor(vg, C(P.rope))
    nvgStrokeWidth(vg, max(1.5, ppm * 0.045))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgArc(vg, bx, by + ppm * 0.08, ppm * 0.12, 0.2, pi - 0.2, NVG_CW or 2)
    nvgStrokeColor(vg, C(P.metal))
    nvgStrokeWidth(vg, max(2, ppm * 0.06))
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgCircle(vg, bx, by, ppm * 0.07)
    nvgFillColor(vg, C(COL_HOOK))
    nvgFill(vg)
end

local function DrawMarker(vg, ppm, hk)
    local m = World.marker
    local slot = m.slot
    if not slot then return end
    local sx, sy = World.ToScreen(slot.x, slot.y)
    local t = m.t
    local on = m.inRange
    local base = on and 255 or 150
    local rr = (FLOAT_R[slot.type] or 0.7) * ppm + ppm * 0.35
    local p = 1 + sin(t * 3.2) * 0.05
    -- 外发光
    nvgBeginPath(vg)
    nvgEllipse(vg, sx, sy, rr * p, rr * p * 0.82)
    nvgStrokeColor(vg, C(P.gold, base * 0.35))
    nvgStrokeWidth(vg, 9)
    nvgStroke(vg)
    nvgStrokeColor(vg, C(P.gold, base))
    nvgStrokeWidth(vg, 3)
    nvgStroke(vg)
    -- 扩散环
    local k = (t * 0.8) % 1
    nvgBeginPath(vg)
    nvgEllipse(vg, sx, sy, rr * (1 + 0.55 * k), rr * 0.82 * (1 + 0.55 * k))
    nvgStrokeColor(vg, C(P.gold, base * 0.7 * (1 - k)))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
    -- 下指箭头（白底金边，上下浮动）
    local ay = sy - (1.55 + sin(t * 3.0) * 0.15) * hk - rr * 0.3
    local s = ppm * 0.36
    nvgBeginPath(vg)
    nvgMoveTo(vg, sx - s * 0.45, ay - s * 1.1)
    nvgLineTo(vg, sx + s * 0.45, ay - s * 1.1)
    nvgLineTo(vg, sx + s * 0.45, ay - s * 0.35)
    nvgLineTo(vg, sx + s, ay - s * 0.35)
    nvgLineTo(vg, sx, ay + s * 0.6)
    nvgLineTo(vg, sx - s, ay - s * 0.35)
    nvgLineTo(vg, sx - s * 0.45, ay - s * 0.35)
    nvgClosePath(vg)
    nvgFillColor(vg, C(P.foam, on and 255 or 200))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.goldDeep, base))
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)
end

-- ---------------------------------------------------------------------------
-- 7. 氛围：云影 / 海鸥 / 暗角
-- ---------------------------------------------------------------------------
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
        local r = 5.5 * c[3] * ppm
        if OnScreen(sx, sy, r * 1.6) then
            for j = 0, 2 do
                local ox, oy = (j - 1) * r * 0.55, (j == 1) and -r * 0.2 or r * 0.1
                local rr = r * ((j == 1) and 0.85 or 0.65)
                nvgBeginPath(vg)
                nvgCircle(vg, sx + ox, sy + oy, rr)
                nvgFillPaint(vg, nvgRadialGradient(vg, sx + ox, sy + oy, rr * 0.2, rr, C(P.cloudShadow, 34), C(P.cloudShadow, 0)))
                nvgFill(vg)
            end
        end
    end
end

local function DrawGulls(vg, ppm, hk, t)
    local r = World.raft
    for i = 0, 1 do
        local a = t * (0.22 + i * 0.07) + i * 2.4
        local wx = r.x + cos(a) * (6 + i * 2)
        local wy = r.y + sin(a) * (8 + i * 1.5) + 2
        local heading = a + pi * 0.5
        -- 影子
        local gx, gy = World.ToScreen(wx, wy)
        local sx, sy = gx + ppm * 1.2, gy + ppm * 1.4
        local flap = sin(t * 7 + i * 3) * 0.35
        local span = ppm * 0.55
        for pass = 1, 2 do
            local x, y, col, wdt
            if pass == 1 then
                x, y, col, wdt = sx, sy, C(P.shadow, 50), max(2, ppm * 0.08)
            else
                x, y, col, wdt = gx, gy - 6.0 * hk, C(P.foam), max(2, ppm * 0.08)
            end
            nvgSave(vg)
            nvgTranslate(vg, x, y)
            nvgRotate(vg, -heading + pi * 0.5)
            nvgBeginPath(vg)
            nvgMoveTo(vg, -span, -span * flap)
            nvgQuadTo(vg, -span * 0.45, -span * (0.35 + flap * 0.5), 0, 0)
            nvgQuadTo(vg, span * 0.45, -span * (0.35 + flap * 0.5), span, -span * flap)
            nvgLineCap(vg, ROUND)
            nvgStrokeColor(vg, col)
            nvgStrokeWidth(vg, wdt)
            nvgStroke(vg)
            if pass == 2 then
                nvgBeginPath(vg)
                nvgCircle(vg, -span, -span * flap, wdt * 0.5)
                nvgCircle(vg, span, -span * flap, wdt * 0.5)
                nvgFillColor(vg, C(COL_GULL_TIP))
                nvgFill(vg)
            end
            nvgRestore(vg)
        end
    end
end

local function DrawVignette(vg, v)
    nvgBeginPath(vg)
    nvgRect(vg, v.x, v.y, v.w, v.h)
    local cx, cy = v.x + v.w * 0.5, v.y + v.h * 0.5
    local m = max(v.w, v.h)
    nvgFillPaint(vg, nvgRadialGradient(vg, cx, cy, m * 0.42, m * 0.78, C(P.shadow, 0), C(P.shadow, 85)))
    nvgFill(vg)
end

-- ---------------------------------------------------------------------------
-- 8. 屏幕外指示：小岛方向 + 距离
-- ---------------------------------------------------------------------------
local function DrawIslandHint(vg, v, ppm, t)
    if not WR.showIslandHint then return end
    local I = Config.World.island
    local ix, iy = World.ToScreen(I.x, I.y)
    if OnScreen(ix, iy, -I.radius * ppm * 0.5) then return end
    local rx, ry = World.ToScreen(World.raft.x, World.raft.y)
    local dx, dy = ix - rx, iy - ry
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then return end
    dx, dy = dx / len, dy / len
    -- 夹在安全矩形内（避开顶部 HUD 与底部按钮）
    local left, right = v.x + 34, v.x + v.w - 34
    local top, bottom = v.y + v.h * 0.24, v.y + v.h * 0.72
    local tMax = 1e9
    if dx > 0 then tMax = min(tMax, (right - rx) / dx) elseif dx < 0 then tMax = min(tMax, (left - rx) / dx) end
    if dy > 0 then tMax = min(tMax, (bottom - ry) / dy) elseif dy < 0 then tMax = min(tMax, (top - ry) / dy) end
    local px, py = rx + dx * tMax, ry + dy * tMax
    local pulse = 1 + sin(t * 4) * 0.06
    local R = 19 * pulse
    -- 指向箭头
    local ax, ay = px + dx * (R + 9), py + dy * (R + 9)
    local nx, ny = -dy, dx
    nvgBeginPath(vg)
    nvgMoveTo(vg, ax, ay)
    nvgLineTo(vg, px + dx * R + nx * 8, py + dy * R + ny * 8)
    nvgLineTo(vg, px + dx * R - nx * 8, py + dy * R - ny * 8)
    nvgClosePath(vg)
    nvgFillColor(vg, C(P.gold))
    nvgFill(vg)
    -- 圆形徽标：小岛剪影
    nvgBeginPath(vg)
    nvgCircle(vg, px, py, R)
    nvgFillColor(vg, nvgRGBA(12, 36, 66, 200))
    nvgFill(vg)
    nvgStrokeColor(vg, C(P.gold))
    nvgStrokeWidth(vg, 2.5)
    nvgStroke(vg)
    nvgBeginPath(vg)
    nvgEllipse(vg, px, py + R * 0.35, R * 0.62, R * 0.22)
    nvgFillColor(vg, C(P.sand))
    nvgFill(vg)
    nvgBeginPath(vg)
    nvgMoveTo(vg, px, py + R * 0.3)
    nvgQuadTo(vg, px + R * 0.1, py - R * 0.1, px - R * 0.05, py - R * 0.4)
    nvgStrokeColor(vg, C(P.palmTrunk))
    nvgStrokeWidth(vg, 2)
    nvgStroke(vg)
    for k = -1, 1, 2 do
        nvgBeginPath(vg)
        nvgMoveTo(vg, px - R * 0.05, py - R * 0.4)
        nvgQuadTo(vg, px + k * R * 0.3, py - R * 0.65, px + k * R * 0.55, py - R * 0.25)
        nvgStrokeColor(vg, C(P.leafGreen))
        nvgStrokeWidth(vg, 3)
        nvgStroke(vg)
    end
    -- 距离文字
    local dist = math.max(0, floor(World.islandDist - Config.World.reachDist + 0.5))
    local face = (UI.Theme and UI.Theme.FontFace) and UI.Theme.FontFace("sans", "bold") or "sans"
    nvgFontFace(vg, face)
    nvgFontSize(vg, 13)
    nvgTextAlign(vg, ALIGN_CENTER + ALIGN_MIDDLE)
    local ty = py + R + 12
    if dy > 0.5 then ty = py - R - 12 end
    nvgFillColor(vg, nvgRGBA(8, 30, 56, 220))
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
    DrawIsland(vg, v, t)
    DrawWaves(vg, v, t)
    for i, rk in ipairs(Config.World.rocks) do DrawRock(vg, rk, ppm, t, i) end
    for i, w in ipairs(Config.World.wrecks) do DrawWreck(vg, w, ppm, t, i) end
    DrawWakeAndSplash(vg, ppm)
    DrawDebris(vg, ppm, t)
    DrawRaft(vg, ppm, t)
    DrawHook(vg, ppm)
    DrawMarker(vg, ppm, hk)
    DrawCloudShadows(vg, ppm, t)
    DrawGulls(vg, ppm, hk, t)
    DrawVignette(vg, v)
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
