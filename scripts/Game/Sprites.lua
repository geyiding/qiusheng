-- ============================================================================
-- Game/Sprites.lua · 手点像素精灵（字符矩阵 → 同色游程 → 按颜色合批绘制）
--
-- 规范（策划方案 §8.3）：
--   · 一个字符 = 1 个画布像素；'.' 透明；图例见 LEGEND，颜色取自 Config.Palette
--   · 1px 描边统一用 'o'（深梅棕，不用纯黑）；光源左上：左上亮、右下暗
--   · 角色原点 = 脚底中心；左右朝向用水平镜像，不另画
--   · 新精灵直接在 DEFS 里加矩阵即可，启动时预编译为游程，绘制时每种颜色只 Fill 一次
-- ============================================================================

local Config = require("Game/Config")

local Sprites = {}

local P = Config.Palette
local floor = math.floor

-- 字符 → 调色板键
local LEGEND = {
    o = "outline",
    H = "hat", I = "hatHi", h = "hatShade", b = "hatBand",
    r = "hair", R = "hairHi",
    s = "skin", S = "skinShade", k = "blush", e = "eye",
    w = "shirt", W = "shirtShade",
    n = "navy", N = "navyDark", c = "scarf", f = "shoe",
    C = "cat", t = "catStripe", L = "catLight", p = "catNose", E = "catEye",
    Y = "gold", y = "goldDeep", F = "foam",
    G = "gull", g = "gullShade", d = "gullTip", B = "beak",
}

local DEFS = {}

-- ---------------------------------------------------------------------------
-- 主角：草帽水手服少女（身体 16×28，不含手臂；手臂按姿势叠加）
-- ---------------------------------------------------------------------------
DEFS.girl_front = {
    "......oooo......",
    "....ooHHHHoo....",
    "...oHIIHHHHHo...",
    "..oHIIHHHHHHho..",
    "..oHHHHHHHHHho..",
    ".obbbbbbbbbbbbo.",
    "oHIHHHHHHHHHHHho",
    "ohHHHHHHHHHHHhho",
    ".oohhhhhhhhhhoo.",
    "..orrRrrrrRrro..",
    "..orrssssssrro..",
    "..orsessssesro..",
    "..orsessssesro..",
    "..orksssssskro..",
    "..orossssssoro..",
    "...ooossssooo...",
    "..onnnwccwnnno..",
    "..ownnwccwnnwo..",
    "..owwnnwwnnwwo..",
    "..owwwwwwwwwWo..",
    "..oWwwwwwwwwWo..",
    "..onnnnnnnnnno..",
    "..onnnnNNnnnNo..",
    "...onno..onNo...",
    "...osso..osSo...",
    "...oSso..oSSo...",
    "...offo..offo...",
    "....oo....oo....",
}

DEFS.girl_back = {
    "......oooo......",
    "....ooHHHHoo....",
    "...oHIIHHHHHo...",
    "..oHIIHHHHHHho..",
    "..oHHHHHHHHHho..",
    ".obbbbbbbbbbbbo.",
    "oHIHHHHHHHHHHHho",
    "ohHHHHHHHHHHHhho",
    ".oohhhhhhhhhhoo.",
    "..orrRrrrrRrro..",
    "..orRrrrrrrRro..",
    "..orrrRrrRrrro..",
    "..orrrrrrrrrro..",
    "..orrrrrrrrrro..",
    "...orrrrrrrro...",
    "...oorrRrrroo...",
    "..onnnnnnnnnno..",
    "..onwwwwwwwwno..",
    "..onwnnnnnnwno..",
    "..onwnnnnnnwNo..",
    "..oWwwwwwwwwWo..",
    "..onnnnnnnnnno..",
    "..onnnnNNnnnNo..",
    "...onno..onNo...",
    "...osso..osSo...",
    "...oSso..oSSo...",
    "...offo..offo...",
    "....oo....oo....",
}

-- HUD 头像：正面上半身（取 girl_front 前 21 行）
DEFS.girl_bust = {}
for i = 1, 21 do DEFS.girl_bust[i] = DEFS.girl_front[i] end

-- 手臂（4 宽，左臂；右臂由镜像得到）。锚点：肩 = 身体第 17 行
DEFS.arm_down = {
    ".oo.",
    "owwo",
    "owWo",
    "osso",
    "osso",
    "oSSo",
    ".oo.",
}
DEFS.arm_up = {        -- 举手抛钩：手在上，肩在下
    ".oo.",
    "osso",
    "oSso",
    "owwo",
    "owwo",
    "owWo",
    ".oo.",
}
DEFS.arm_pull = {      -- 收绳：小臂收向胸前
    ".oo...",
    "owwo..",
    "owWooo",
    ".ossso",
    "..ooo.",
}

-- 帽带飘带（2 帧）
DEFS.ribbon_a = { "obb.", ".obb", "..o." }
DEFS.ribbon_b = { "obbo", ".obo", "...." }

-- ---------------------------------------------------------------------------
-- 橘猫伙伴（13×13 坐姿；眯眼）
-- ---------------------------------------------------------------------------
DEFS.cat = {
    ".oo.......oo.",
    "oCpo.....opCo",
    "oCCCoooooCCCo",
    "oCCtCCtCCtCCo",
    "oCCCCCCCCCCCo",
    "oCEECCCCCEECo",
    "oCLLCCpCCLLCo",
    ".oLLLLLLLLLo.",
    "..oCCLLLCCo..",
    ".oCtCLLLCtCo.",
    "oCCtCLLLCtCCo",
    "oCCCLLoLLCCCo",
    ".ooooo.ooooo.",
}
DEFS.cat_blink = {     -- 耳朵抖一下
    ".o.........o.",
    "oCoo.....ooCo",
    "oCCCoooooCCCo",
    "oCCtCCtCCtCCo",
    "oCCCCCCCCCCCo",
    "oCEECCCCCEECo",
    "oCLLCCpCCLLCo",
    ".oLLLLLLLLLo.",
    "..oCCLLLCCo..",
    ".oCtCLLLCtCo.",
    "oCCtCLLLCtCCo",
    "oCCCLLoLLCCCo",
    ".ooooo.ooooo.",
}

-- ---------------------------------------------------------------------------
-- 海鸥（2 帧，俯视），目标箭头
-- ---------------------------------------------------------------------------
DEFS.gull_up = {
    "d...........d",
    "Gd.........dG",
    ".GG.......GG.",
    ".gGG.....GGg.",
    "..gGGGoGGGg..",
    "....gGGGg....",
    ".....gBg.....",
}
DEFS.gull_down = {
    ".............",
    ".............",
    "..GGGGoGGGG..",
    "dGGGGGGGGGGGd",
    "dgg.gGGGg.ggd",
    "d....gBg....d",
    ".............",
}
DEFS.arrow = {
    "..yyyyy..",
    "..yFFFy..",
    "..yFFFy..",
    "yyyFFFyyy",
    "yFFFFFFFy",
    ".yFFFFFy.",
    "..yFFFy..",
    "...yFy...",
    "....y....",
}

-- ---------------------------------------------------------------------------
-- 海上商人「老海叔」（船长帽 + 白胡须 + 红白条纹衫 + 深蓝马甲 + 挥手）
-- ---------------------------------------------------------------------------
DEFS.merchant = {
    ".....oooooo.....",
    "...oonnYYnnoo...",
    "..onnnYYYYnnno..",
    "..onnnnnnnnnno..",
    ".oNNNNNNNNNNNNo.",
    ".oYYYYYYYYYYYYo.",
    "..orrssssssrrro.",
    "..orssssssssrro.",
    "..orsessssesrro.",
    "..orksssssskSro.",
    "..orowwwwwwoSro.",
    "...oowWWWWwoo...",
    "...oowwwwwwoo...",
    "....oWWWWWWo....",
    "..oonccccccnoo..",
    "..onnnwwwwnnno..",
    "..onnnccccnnno..",
    "..onYnnnnnnYno..",
    "..onnnNNNNnnno..",
    "..onYnnnnnnYno..",
    "...onnnnnnnno...",
    "...onNnnnnNno...",
    "...osso..osSo...",
    "...offo..offo...",
    "...offo..offo...",
    "....oo....oo....",
}

DEFS.merchant_bust = {}
for i = 1, 20 do DEFS.merchant_bust[i] = DEFS.merchant[i] end

DEFS.merchant_arm_wave = {
    ".oo.",
    "osso",
    "oSso",
    "ocwo",
    "onno",
    "onNo",
    ".oo.",
}

-- ---------------------------------------------------------------------------
-- 预编译：每个精灵 → { w, h, byColor = { [key] = { x, y, w, ... } } }
-- ---------------------------------------------------------------------------
local compiled = {}

local function Compile(rows)
    local h = #rows
    local w = 0
    for i = 1, h do if #rows[i] > w then w = #rows[i] end end
    local byKey, order = {}, {}
    for y = 1, h do
        local row = rows[y]
        local x = 1
        while x <= #row do
            local ch = row:sub(x, x)
            if ch ~= "." and ch ~= " " then
                local x2 = x
                while x2 < #row and row:sub(x2 + 1, x2 + 1) == ch do x2 = x2 + 1 end
                local key = LEGEND[ch]
                assert(key and P[key], "Sprites: unknown legend '" .. ch .. "'")
                local runs = byKey[key]
                if not runs then
                    runs = {}
                    byKey[key] = runs
                    order[#order + 1] = key
                end
                runs[#runs + 1] = x - 1
                runs[#runs + 1] = y - 1
                runs[#runs + 1] = x2 - x + 1
                x = x2 + 1
            else
                x = x + 1
            end
        end
    end
    return { w = w, h = h, byKey = byKey, order = order }
end

for name, rows in pairs(DEFS) do compiled[name] = Compile(rows) end

function Sprites.Size(name)
    local s = compiled[name]
    return s.w, s.h
end

--- 左上角 (x, y) 绘制；flip = 水平镜像；scale = 整数放大（UI 头像用）；alpha 0..255
--- tint = 可选 { [paletteKey] = color } 覆盖个别颜色
function Sprites.Draw(vg, name, x, y, flip, scale, alpha, tint)
    local s = compiled[name]
    if not s then return end
    scale = scale or 1
    x, y = floor(x + 0.5), floor(y + 0.5)
    local a = alpha or 255
    local pad = (scale == 1) and 0 or 0.4     -- UI 里非整数放大时防止抗锯齿接缝
    for i = 1, #s.order do
        local key = s.order[i]
        local runs = s.byKey[key]
        local c = (tint and tint[key]) or P[key]
        nvgBeginPath(vg)
        for j = 1, #runs, 3 do
            local rx, ry, rw = runs[j], runs[j + 1], runs[j + 2]
            if flip then rx = s.w - rx - rw end
            nvgRect(vg, x + rx * scale, y + ry * scale, rw * scale + pad, scale + pad)
        end
        nvgFillColor(vg, nvgRGBA(c[1], c[2], c[3], a))
        nvgFill(vg)
    end
end

--- 以底边中心为锚点绘制（角色、猫）
function Sprites.DrawFeet(vg, name, cx, by, flip, alpha)
    local s = compiled[name]
    if not s then return end
    Sprites.Draw(vg, name, cx - floor(s.w / 2), by - s.h, flip, 1, alpha)
end

Sprites.DEFS = DEFS
return Sprites
