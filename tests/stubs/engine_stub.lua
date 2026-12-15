-- ============================================================================
-- tests/stubs/engine_stub.lua · 引擎全局桩（纯 Lua 运行 Demo 逻辑与渲染用）
-- NanoVG 桩对每个参数做严格校验：nil / NaN / inf / 颜色越界 / 未知函数 → 立即报错
-- ============================================================================

local Stub = {}

Stub.screenW, Stub.screenH = 390, 844
Stub.keysDown, Stub.keysPress = {}, {}
Stub.files = {}
Stub.subscriptions = {}
Stub.nvgCalls = 0
Stub.textDrawn = {}
Stub.record = nil       -- devtools/preview 用：设为 {} 时记录每次 nvg 调用（回放成图片）

-- ---------------------------------------------------------------------------
-- NanoVG（严格）
-- ---------------------------------------------------------------------------
local function Fail(fname, msg)
    error(string.format("[nvg] %s: %s", fname, msg), 3)
end

local function Num(fname, i, v)
    if type(v) ~= "number" then Fail(fname, "arg " .. i .. " expected number, got " .. tostring(v)) end
    if v ~= v then Fail(fname, "arg " .. i .. " is NaN") end
    if v == math.huge or v == -math.huge then Fail(fname, "arg " .. i .. " is inf") end
end

local function Ctx(fname, vg)
    if vg == nil then Fail(fname, "nil context") end
end

local COLOR, PAINT = {}, {}

local function IsColor(c) return type(c) == "table" and c.__tag == COLOR end
local function IsPaint(p) return type(p) == "table" and p.__tag == PAINT end

local function Def(name, nNums, check)
    _G[name] = function(vg, ...)
        Stub.nvgCalls = Stub.nvgCalls + 1
        Ctx(name, vg)
        local args = { ... }
        for i = 1, nNums do Num(name, i, args[i]) end
        if check then check(name, args) end
        if Stub.record then Stub.record[#Stub.record + 1] = { name, args } end
    end
end

for _, n in ipairs({ "nvgBeginPath", "nvgClosePath", "nvgFill", "nvgStroke", "nvgSave", "nvgRestore", "nvgResetTransform" }) do
    Def(n, 0)
end
Def("nvgRect", 4)
Def("nvgRoundedRect", 5)
Def("nvgCircle", 3, function(n, a) if a[3] < 0 then Fail(n, "negative radius " .. a[3]) end end)
Def("nvgEllipse", 4)
Def("nvgMoveTo", 2)
Def("nvgLineTo", 2)
Def("nvgQuadTo", 4)
Def("nvgBezierTo", 6)
Def("nvgArc", 6, function(n, a) if a[6] ~= 1 and a[6] ~= 2 then Fail(n, "bad winding " .. tostring(a[6])) end end)
Def("nvgTranslate", 2)
Def("nvgRotate", 1)
Def("nvgScale", 2)
Def("nvgScissor", 4)
Def("nvgGlobalAlpha", 1, function(n, a) if a[1] < 0 or a[1] > 1 then Fail(n, "alpha out of range " .. a[1]) end end)
Def("nvgStrokeWidth", 1, function(n, a) if a[1] < 0 then Fail(n, "negative width") end end)
Def("nvgFontSize", 1, function(n, a) if a[1] <= 0 then Fail(n, "non-positive font size") end end)
Def("nvgLineCap", 1)
Def("nvgLineJoin", 1)
Def("nvgShapeAntiAlias", 1)
Def("nvgTextAlign", 1)
Def("nvgPathWinding", 1)
Def("nvgFontFace", 0, function(n, a) if type(a[1]) ~= "string" then Fail(n, "face must be string") end end)
Def("nvgText", 2, function(n, a)
    if type(a[3]) ~= "string" then Fail(n, "text must be string, got " .. tostring(a[3])) end
    Stub.textDrawn[#Stub.textDrawn + 1] = a[3]
end)
Def("nvgFillColor", 0, function(n, a) if not IsColor(a[1]) then Fail(n, "expected color, got " .. tostring(a[1])) end end)
Def("nvgStrokeColor", 0, function(n, a) if not IsColor(a[1]) then Fail(n, "expected color, got " .. tostring(a[1])) end end)
Def("nvgFillPaint", 0, function(n, a) if not IsPaint(a[1]) then Fail(n, "expected paint, got " .. tostring(a[1])) end end)
Def("nvgStrokePaint", 0, function(n, a) if not IsPaint(a[1]) then Fail(n, "expected paint, got " .. tostring(a[1])) end end)

function nvgRGBA(r, g, b, a)
    Stub.nvgCalls = Stub.nvgCalls + 1
    for i, v in ipairs({ r, g, b, a }) do
        Num("nvgRGBA", i, v)
        if v < 0 or v > 255 then Fail("nvgRGBA", "channel " .. i .. " out of range: " .. v) end
        if math.type(v) ~= "integer" and v ~= math.floor(v) then Fail("nvgRGBA", "channel " .. i .. " not integral: " .. v) end
    end
    return { __tag = COLOR, r, g, b, a }
end

local function Gradient(name, nNums)
    _G[name] = function(vg, ...)
        Stub.nvgCalls = Stub.nvgCalls + 1
        Ctx(name, vg)
        local a = { ... }
        for i = 1, nNums do Num(name, i, a[i]) end
        if not IsColor(a[nNums + 1]) or not IsColor(a[nNums + 2]) then Fail(name, "gradient colors invalid") end
        return { __tag = PAINT, kind = name, args = a }
    end
end
Gradient("nvgLinearGradient", 4)
Gradient("nvgRadialGradient", 4)
Gradient("nvgBoxGradient", 6)

NVG_ROUND, NVG_CW, NVG_CCW = 1, 2, 1
NVG_ALIGN_LEFT, NVG_ALIGN_CENTER, NVG_ALIGN_RIGHT = 1, 2, 4
NVG_ALIGN_TOP, NVG_ALIGN_MIDDLE, NVG_ALIGN_BOTTOM = 8, 16, 32
NVG_IMAGE_NEAREST = 32

function nvgCreateImage(vg, path, flags)
    Stub.nvgCalls = Stub.nvgCalls + 1
    return 0
end

function nvgImagePattern(vg, ox, oy, ex, ey, angle, img, alpha)
    Stub.nvgCalls = Stub.nvgCalls + 1
    return { __tag = PAINT, kind = "nvgImagePattern", args = { ox, oy, ex, ey, angle, img, alpha } }
end

-- 任何未定义的 nvgXxx 调用都应直接报错（防止拼错函数名）
setmetatable(_G, {
    __index = function(_, k)
        if type(k) == "string" and k:match("^nvg%u") then
            error("[nvg] unknown NanoVG function: " .. k, 2)
        end
        return nil
    end,
})

-- ---------------------------------------------------------------------------
-- 引擎对象
-- ---------------------------------------------------------------------------
graphics = {
    windowTitle = "",
    GetWidth = function() return Stub.screenW end,
    GetHeight = function() return Stub.screenH end,
    GetDPR = function() return 2 end,
}
graphics.width = Stub.screenW
graphics.height = Stub.screenH

engine = { pauseMinimized = false }

local function Component(kind)
    local c = { kind = kind, gain = 1, soundType = 0 }
    function c:Play(sound)
        if sound == nil then error("SoundSource:Play(nil)") end
        self.playing = sound
    end
    function c:Stop()
        self.playing = nil
    end
    function c:IsPlaying()
        return self.playing ~= nil
    end
    return c
end

local function Node(name)
    local n = { name = name, children = {}, components = {} }
    function n:CreateChild(cname)
        local c = Node(cname)
        self.children[#self.children + 1] = c
        return c
    end
    function n:CreateComponent(kind)
        local c = Component(kind)
        self.components[#self.components + 1] = c
        return c
    end
    return n
end

function Scene() return Node("Scene") end

SOUND_MUSIC, SOUND_EFFECT = "Music", "Effect"
audio = { gains = {} }
function audio:SetMasterGain(t, g) self.gains[t] = g end

cache = {}
function cache:GetResource(kind, path)
    if kind == "Sound" then return { path = path, looped = false } end
    return { path = path }
end

FILE_READ, FILE_WRITE = 1, 2
fileSystem = {}
function fileSystem:FileExists(name) return Stub.files[name] ~= nil end
function fileSystem:Delete(name) Stub.files[name] = nil end

function File(name, mode)
    local f = { name = name, mode = mode }
    function f:IsOpen() return true end
    function f:ReadString() return Stub.files[name] or "" end
    function f:WriteString(s) Stub.files[name] = s end
    function f:Close() end
    return f
end

function SubscribeToEvent(evt, handler) Stub.subscriptions[evt] = handler end

KEY_A, KEY_B, KEY_D, KEY_E, KEY_S, KEY_W = 97, 98, 100, 101, 115, 119
KEY_SPACE, KEY_ESCAPE = 32, 27
KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT = 1001, 1002, 1003, 1004

input = {}
function input:GetKeyDown(k) return Stub.keysDown[k] == true end
function input:GetKeyPress(k)
    local v = Stub.keysPress[k] == true
    Stub.keysPress[k] = nil
    return v
end

function Stub.SetScreen(w, h)
    Stub.screenW, Stub.screenH = w, h
    graphics.width, graphics.height = w, h
end

function Stub.EventData(dt)
    return { TimeStep = { GetFloat = function() return dt end } }
end

-- cjson（支持嵌套 table / 数组，供 Save 与 Prefs 单测使用）
package.preload["cjson"] = function()
    local cjson = {}
    local function encodeVal(v)
        local tp = type(v)
        if tp == "string" then
            return string.format("%q", v)
        elseif tp == "number" or tp == "boolean" then
            return tostring(v)
        elseif tp == "table" then
            local isArr = v[1] ~= nil
            if isArr then
                local parts = {}
                for i = 1, #v do parts[i] = encodeVal(v[i]) end
                return "[" .. table.concat(parts, ",") .. "]"
            else
                local keys, parts = {}, {}
                for k in pairs(v) do keys[#keys + 1] = tostring(k) end
                table.sort(keys)
                for _, k in ipairs(keys) do
                    local val = v[k]
                    if val ~= nil then parts[#parts + 1] = string.format("%q:%s", k, encodeVal(val)) end
                end
                return "{" .. table.concat(parts, ",") .. "}"
            end
        end
        return "null"
    end
    function cjson.encode(t) return encodeVal(t) end
    local function parseVal(s, pos)
        pos = s:match("^%s*()", pos)
        local ch = s:sub(pos, pos)
        if ch == "{" then
            local obj = {}
            pos = s:match("^%s*()", pos + 1)
            if s:sub(pos, pos) == "}" then return obj, pos + 1 end
            while true do
                local k
                k, pos = parseVal(s, pos)
                pos = s:match("^%s*:%s*()", pos)
                local v
                v, pos = parseVal(s, pos)
                obj[k] = v
                pos = s:match("^%s*()", pos)
                local sep = s:sub(pos, pos)
                if sep == "}" then return obj, pos + 1 end
                pos = s:match("^%s*,%s*()", pos)
            end
        elseif ch == "[" then
            local arr = {}
            pos = s:match("^%s*()", pos + 1)
            if s:sub(pos, pos) == "]" then return arr, pos + 1 end
            while true do
                local v
                v, pos = parseVal(s, pos)
                arr[#arr + 1] = v
                pos = s:match("^%s*()", pos)
                local sep = s:sub(pos, pos)
                if sep == "]" then return arr, pos + 1 end
                pos = s:match("^%s*,%s*()", pos)
            end
        elseif ch == '"' then
            local e = pos + 1
            while true do
                local c = s:sub(e, e)
                if c == "\\" then e = e + 2
                elseif c == '"' then break
                else e = e + 1 end
            end
            local raw = s:sub(pos + 1, e - 1):gsub('\\"', '"'):gsub("\\n", "\n"):gsub("\\\\", "\\")
            return raw, e + 1
        elseif s:sub(pos, pos + 3) == "true" then return true, pos + 4
        elseif s:sub(pos, pos + 4) == "false" then return false, pos + 5
        elseif s:sub(pos, pos + 3) == "null" then return nil, pos + 4
        else
            local num, np = s:match("^([%-0-9%.eE%+]+)()", pos)
            return tonumber(num), np
        end
    end
    function cjson.decode(s)
        if type(s) ~= "string" or s == "" then error("empty json") end
        local v = parseVal(s, 1)
        return v
    end
    return cjson
end

return Stub
