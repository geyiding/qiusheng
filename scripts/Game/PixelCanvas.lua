-- ============================================================================
-- Game/PixelCanvas.lua · 像素画布：低分辨率渲染目标 → 整数倍最近邻上屏
--
-- 做法（沿用 chaotang 项目已在真机验证的方案）：
--   · 独立 NanoVG 上下文 low（无抗锯齿）画到一张 Texture2D 渲染目标上，尺寸 = 物理分辨率 / k
--   · 用一个正交相机 + 全屏四边形把这张贴图按 FILTER_NEAREST 显示出来，每个世界像素严格 k×k 物理像素
--   · UI 库照常在上层绘制 HUD
-- k 的选择：屏幕短边 / Config.View.pixelTarget 取整（至少 2），手机竖屏约 260~390 像素宽。
--
-- 用法（main.lua）：
--   canvas = PixelCanvas.New()
--   SubscribeToEvent(canvas.low, "NanoVGRender", "HandleWorldDraw")      -- Begin → 画世界 → Finish
--   SubscribeToEvent(canvas.screen, "NanoVGRender", "HandleWorldPresent") -- Present
-- ============================================================================

local Config = require("Game/Config")

local PixelCanvas = {}
PixelCanvas.__index = PixelCanvas

function PixelCanvas.New()
    local self = setmetatable({}, PixelCanvas)
    self.low = nvgCreate(0)          -- 0 = 不开抗锯齿：硬边像素
    self.screen = nvgCreate(0)
    self.texture = nil
    self.width, self.height, self.k = 0, 0, 2
    self.physW, self.physH = 0, 0
    self.disposed = false
    nvgSetRenderOrder(self.low, 100)
    nvgSetRenderOrder(self.screen, 200)
    self:CreatePresenter()
    self:Resize()
    return self
end

-- 唯一的 3D 几何体就是显示像素画面的四边形；动态 RT 不经 nvgCreateVideo（其独立采样器会覆盖最近邻设置）
function PixelCanvas:CreatePresenter()
    self.scene = Scene()
    self.scene:CreateComponent("Octree")
    local zone = self.scene:CreateComponent("Zone")
    zone.boundingBox = BoundingBox(Vector3(-10, -10, -10), Vector3(10, 10, 10))
    zone.depthFogEnable, zone.heightFogEnable = false, false
    zone:SetAttribute("Bloom Enable", Variant(false))
    zone.autoExposureEnabled, zone.vignetteEnabled = false, false
    local cameraNode = self.scene:CreateChild("PixelCamera")
    cameraNode.position = Vector3(0, 0, -1)
    self.camera = cameraNode:CreateComponent("Camera")
    self.camera.orthographic = true
    self.camera.orthoSize = 2
    self.camera.nearClip, self.camera.farClip = 0.1, 4
    self.quad = self.scene:CreateChild("PixelQuad"):CreateComponent("CustomGeometry")
    self.material = Material:new()
    self.material:SetTechnique(0, cache:GetResource("Technique", "Techniques/DiffUnlit.xml"))
    self.material:SetShaderParameter("MatDiffColor", Variant(Color(1, 1, 1, 1)))
    self.material:SetCullMode(CULL_NONE)
    self.quad:SetMaterial(self.material)
    self.quad.castShadows = false
    self.viewport = Viewport:new(self.scene, self.camera)
    renderer:SetViewport(0, self.viewport)
end

function PixelCanvas:BuildPresenter()
    -- orthoSize=2 对应半高 1；裁掉 ceil 多出来的最右/最下纹素，保证每格严格 k 个物理像素
    local aspect = self.physW / self.physH
    local maxU = self.physW / (self.width * self.k)
    local maxV = self.physH / (self.height * self.k)
    self.quad:BeginGeometry(0, TRIANGLE_LIST)
    local vertices = {
        { -aspect, -1, 0, maxV }, { aspect, -1, maxU, maxV }, { aspect, 1, maxU, 0 },
        { -aspect, -1, 0, maxV }, { aspect, 1, maxU, 0 }, { -aspect, 1, 0, 0 },
    }
    for _, v in ipairs(vertices) do
        self.quad:DefineVertex(Vector3(v[1], v[2], 0))
        self.quad:DefineNormal(Vector3(0, 0, -1))
        self.quad:DefineTexCoord(Vector2(v[3], v[4]))
    end
    self.quad:Commit()
    if self.texture then self.material:SetTexture(TU_DIFFUSE, self.texture) end
end

function PixelCanvas.PickK(w, h)
    local target = Config.View.pixelTarget or 300
    return math.max(2, math.floor(math.min(w, h) / target + 0.5))
end

function PixelCanvas:Resize()
    local w, h = graphics:GetWidth(), graphics:GetHeight()
    if w <= 0 or h <= 0 then return end
    local k = PixelCanvas.PickK(w, h)
    if w == self.physW and h == self.physH and k == self.k and self.texture then return end
    self.physW, self.physH, self.k = w, h, k
    self.width, self.height = math.ceil(w / k), math.ceil(h / k)
    if self.texture then self.texture:Dispose() end
    self.texture = Texture2D:new()
    self.texture:SetNumLevels(1)
    self.texture:SetSize(self.width, self.height, Graphics:GetRGBAFormat(), TEXTURE_RENDERTARGET)
    self.texture:SetFilterMode(FILTER_NEAREST)
    nvgSetRenderTarget(self.low, self.texture)
    self:BuildPresenter()
    print(string.format("[PixelCanvas] %dx%d x%d -> %dx%d", self.width, self.height, k, w, h))
end

function PixelCanvas:Begin()
    self:Resize()
    nvgBeginFrame(self.low, self.width, self.height, 1)
end

function PixelCanvas:Finish()
    nvgEndFrame(self.low)
end

--- 画面由 GPU 四边形采样显示；screen 上下文只需空提交
function PixelCanvas:Present()
    local dpr = graphics:GetDPR()
    nvgBeginFrame(self.screen, self.physW / dpr, self.physH / dpr, dpr)
    nvgEndFrame(self.screen)
end

function PixelCanvas:Dispose()
    if self.disposed then return end
    self.disposed = true
    renderer:SetNumViewports(0)
    self.scene:Dispose()
    self.material:Dispose()
    if self.low then nvgDelete(self.low); self.low = nil end
    if self.screen then nvgDelete(self.screen); self.screen = nil end
    if self.texture then self.texture:Dispose(); self.texture = nil end
end

return PixelCanvas
