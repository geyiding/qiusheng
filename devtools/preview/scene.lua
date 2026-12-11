-- ============================================================================
-- devtools/preview/scene.lua · 把 WorldRender 的一帧记录成 NanoVG 调用列表（JSON）
-- 由 devtools/preview/render.py 调用；不依赖引擎，复用 tests/stubs 的桩。
-- 参数（全局变量，由 render.py 注入）：
--   PREVIEW_W, PREVIEW_H   逻辑分辨率（默认 390×844）
--   PREVIEW_SCENE          "sea" | "island" | "salvage" | "sprites" | "avatar"
--   PREVIEW_OUT            输出 JSON 路径
--   PREVIEW_PIXEL          true = 按真机像素画布尺寸记录（逻辑尺寸 × PREVIEW_DPR / k），配合 replay 的 pixel 模式
-- ============================================================================

package.path = "scripts/?.lua;tests/?.lua;" .. package.path

local Stub = require("stubs/engine_stub")
local UIStub = require("stubs/ui_stub")
package.preload["urhox-libs/UI"] = function() return UIStub end

local W, H = PREVIEW_W or 390, PREVIEW_H or 844
Stub.SetScreen(W, H)

dofile("scripts/main.lua")
math.randomseed(7)
Start()

local function Frames(n)
    local handler = _G[Stub.subscriptions["Update"]]
    for _ = 1, n do handler("Update", Stub.EventData(1 / 60)) end
end

local Config = require("Game/Config")
local World = require("Game/World")
local WR = require("Game/WorldRender")
local State = require("Game/State")

Frames(5)
local startBtn = UIStub.Find(function(w) return w.props.text == Config.Text.start and w.props.onClick ~= nil end)
UIStub.Click(startBtn)
Frames(30)

local scene = PREVIEW_SCENE or "sea"
if scene == "island" then
    local isl = Config.World.island
    World.raft.x, World.raft.y = isl.x - 7, isl.y - isl.radius - 1.5
    WR.showIslandHint = false
    Frames(90)
    PREVIEW_CAM_DY = 5
elseif scene == "salvage" then
    Frames(40)
    World.TrySalvage()
    Frames(14)
else
    Frames(200)
end

local VG = {}
local callsBefore = Stub.nvgCalls
Stub.record = {}
UIStub.Layout(UIStub.root, 0, 0, W, H)
local OW, OH = W, H
if PREVIEW_PIXEL then
    local dpr = PREVIEW_DPR or 3
    local physW, physH = W * dpr, H * dpr
    local k = math.max(2, math.floor(math.min(physW, physH) / Config.View.pixelTarget + 0.5))
    OW, OH = math.ceil(physW / k), math.ceil(physH / k)
end
if scene == "avatar" then
    -- 只画主角头像（检查 Icons.heroine）
    local Icons = require("Game/Icons")
    nvgBeginPath(VG) nvgRect(VG, 0, 0, OW, OH) nvgFillColor(VG, nvgRGBA(12, 36, 66, 255)) nvgFill(VG)
    Icons.Draw(VG, "heroine", 20, 20, OW - 40, OW - 40, 1)
    Icons.Draw(VG, "heroine", 20, OW, 52, 52, 1)
elseif scene == "sprites" then
    -- 精灵表：逐个排开（像素模式下看清每个像素）
    local Sprites = require("Game/Sprites")
    nvgBeginPath(VG) nvgRect(VG, 0, 0, OW, OH) nvgFillColor(VG, nvgRGBA(232, 192, 104, 255)) nvgFill(VG)
    local x, y = 4, 4
    for _, name in ipairs({ "girl_front", "girl_back", "cat", "cat_blink", "gull_up", "gull_down", "arrow", "arm_down", "arm_up", "arm_pull", "ribbon_a" }) do
        local w, h = Sprites.Size(name)
        if x + w > OW - 4 then x, y = 4, y + 34 end
        Sprites.Draw(VG, name, x, y, false)
        x = x + w + 4
    end
else
    if PREVIEW_CAM_DY then World.cam.y = World.cam.y + PREVIEW_CAM_DY end   -- 构图：镜头上移
    if PREVIEW_PIXEL then
        WR.DrawWorld(VG, OW, OH)
    else
        WR.Draw(VG, { x = 0, y = 0, w = W, h = H })
    end
end
local rec = Stub.record
Stub.record = nil
local fills, prims = 0, 0
for i = 1, #rec do
    local n = rec[i][1]
    if n == "nvgFill" or n == "nvgStroke" then fills = fills + 1
    elseif n == "nvgRect" or n == "nvgMoveTo" or n == "nvgLineTo" or n == "nvgEllipse" or n == "nvgQuadTo" or n == "nvgRoundedRect" or n == "nvgCircle" then prims = prims + 1 end
end
print(string.format("draw batches (fill+stroke) = %d, path primitives = %d", fills, prims))

-- ---------------------------------------------------------------------------
-- 极简 JSON 编码
-- ---------------------------------------------------------------------------
local function Enc(v, out)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then out[#out + 1] = "0"
        elseif math.type(v) == "integer" then out[#out + 1] = tostring(v)
        else out[#out + 1] = string.format("%.3f", v) end
    elseif t == "string" then
        out[#out + 1] = '"' .. v:gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end) .. '"'
    elseif t == "boolean" then out[#out + 1] = tostring(v)
    elseif t == "table" then
        if v.__tag ~= nil then
            if v.kind then
                out[#out + 1] = '{"paint":"' .. v.kind .. '","args":'
                Enc(v.args, out)
                out[#out + 1] = "}"
            else
                out[#out + 1] = string.format('{"c":[%d,%d,%d,%d]}', v[1], v[2], v[3], v[4])
            end
            return
        end
        out[#out + 1] = "["
        for i = 1, #v do
            if i > 1 then out[#out + 1] = "," end
            Enc(v[i], out)
        end
        out[#out + 1] = "]"
    else out[#out + 1] = "null" end
end

local out = {}
out[#out + 1] = string.format('{"w":%d,"h":%d,"calls":', OW, OH)
Enc(rec, out)
out[#out + 1] = "}"
local f = assert(io.open(PREVIEW_OUT or "preview.json", "w"))
f:write(table.concat(out))
f:close()
print(string.format("recorded %d nvg calls, %d incl. colors/paints (%s, %dx%d, quest %d)", #rec, Stub.nvgCalls - callsBefore, scene, OW, OH, State.data.quest))
