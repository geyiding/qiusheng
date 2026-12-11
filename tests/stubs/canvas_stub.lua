-- ============================================================================
-- tests/stubs/canvas_stub.lua · 像素画布用到的引擎对象桩（渲染目标 / 材质 / 视口 / 自定义几何体）
-- 只在需要测试 Game/PixelCanvas 时 require；记录关键调用供断言。
-- ============================================================================

local C = { log = {}, contexts = 0, textures = {} }

local function Log(name, ...) C.log[#C.log + 1] = { name, ... } end

local function Obj(kind)
    local o = { kind = kind }
    return setmetatable(o, {
        __index = function(t, k)
            -- 任意方法调用都接受（返回 nil），属性默认 nil
            return function(self, ...) Log(kind .. ":" .. k, ...) end
        end,
    })
end

TEXTURE_RENDERTARGET, FILTER_NEAREST, TRIANGLE_LIST, TU_DIFFUSE, CULL_NONE = 2, 0, 0, 0, 0

function nvgCreate(flags)
    assert(flags == 0, "pixel canvas must use non-AA context")
    C.contexts = C.contexts + 1
    return { id = C.contexts }
end
function nvgDelete(vg) assert(vg, "nvgDelete nil") ; Log("nvgDelete") end
function nvgSetRenderOrder(vg, o) assert(vg and type(o) == "number") end
function nvgSetRenderTarget(vg, tex) assert(vg and tex, "render target nil"); Log("nvgSetRenderTarget", tex.w, tex.h) end
function nvgBeginFrame(vg, w, h, dpr)
    assert(vg and w > 0 and h > 0 and dpr > 0, "bad nvgBeginFrame")
    Log("nvgBeginFrame", w, h, dpr)
end
function nvgEndFrame(vg) assert(vg); Log("nvgEndFrame") end

Texture2D = {}
function Texture2D:new()
    local t = Obj("Texture2D")
    rawset(t, "SetSize", function(self, w, h, fmt, usage)
        assert(w > 0 and h > 0 and math.type(w) == "integer" and math.type(h) == "integer", "texture size must be positive integers")
        assert(usage == TEXTURE_RENDERTARGET)
        rawset(self, "w", w); rawset(self, "h", h)
    end)
    rawset(t, "SetFilterMode", function(self, m) assert(m == FILTER_NEAREST, "must be nearest"); rawset(self, "filter", m) end)
    C.textures[#C.textures + 1] = t
    return t
end
Graphics = { GetRGBAFormat = function() return 1 end }
Material = { new = function() return Obj("Material") end }
Viewport = { new = function() return Obj("Viewport") end }
renderer = Obj("renderer")
function Vector3(x, y, z) return { x, y, z } end
function Vector2(x, y) return { x, y } end
function Color(r, g, b, a) return { r, g, b, a } end
function Variant(v) return { v } end
function BoundingBox(a, b) return { a, b } end

-- Scene() 在 engine_stub 里已有（音频用）；这里换成能挂任意组件的版本
local function Node(name)
    local n = Obj("Node")
    rawset(n, "name", name)
    rawset(n, "CreateChild", function(self, cname) return Node(cname) end)
    rawset(n, "CreateComponent", function(self, kind) return Obj(kind) end)
    return n
end
function Scene() return Node("Scene") end

return C
