-- ============================================================================
-- Game/UIKit.lua · 像素航海暖木羊皮卷 UI 控件库（九宫格贴图 + 零分配 NanoVG 兜底）
-- 原则：
--   · 所有贴图按 nvg 对象弱表缓存，切换场景/重建上下文自动重载
--   · 所有自定义 Widget 字段以下划线结尾，规避属性路由递归
--   · Render(nvg) 内零表分配，零字符串拼接
-- ============================================================================

local UI = require("urhox-libs/UI")
local Manifest = require("Game/UIKitManifest")
local Config = require("Game/Config")

local UIKit = {}
local floor, min, max = math.floor, math.min, math.max

local NEAREST = NVG_IMAGE_NEAREST or 32
local FLAGS = { nearest = NEAREST, smooth = 0 }
local ctxCache_ = setmetatable({}, { __mode = "k" })

local FALLBACK_STYLE = {
    panel_bamboo = { fill = { 244, 231, 198 }, edge = { 164, 110, 66 }, hi = { 232, 184, 78 }, thick = 8, r = 14 },
    ribbon_title = { fill = { 164, 110, 66 },  edge = { 98, 58, 30 },   hi = { 206, 154, 102 }, thick = 3, r = 8 },
    quest_scroll = { fill = { 244, 231, 198 }, edge = { 154, 102, 58 }, hi = { 255, 246, 224 }, thick = 4, r = 8 },
    hud_pill     = { fill = { 142, 92, 52 },   edge = { 226, 184, 122 },hi = { 188, 134, 82 },  thick = 3, r = 10 },
    btn_gold     = { fill = { 246, 168, 42 },  edge = { 168, 96, 18 },  hi = { 255, 224, 122 }, thick = 4, r = 10 },
    btn_wood     = { fill = { 156, 104, 62 },  edge = { 94, 56, 30 },   hi = { 196, 144, 96 },  thick = 4, r = 10 },
    btn_red      = { fill = { 222, 84, 72 },   edge = { 138, 42, 34 },  hi = { 248, 142, 128 }, thick = 4, r = 10 },
    cell         = { fill = { 166, 112, 66 },  edge = { 112, 70, 38 },  hi = { 206, 154, 102 }, thick = 3, r = 10 },
    cell_sel     = { fill = { 196, 138, 72 },  edge = { 255, 212, 88 }, hi = { 255, 238, 156 }, thick = 4, r = 10 },
    tab_on       = { fill = { 244, 231, 198 }, edge = { 222, 174, 84 }, hi = { 255, 248, 228 }, thick = 2, r = 8 },
    tab_off      = { fill = { 138, 92, 56 },   edge = { 90, 56, 32 },   hi = { 166, 116, 74 },  thick = 2, r = 8 },
    close_btn    = { fill = { 214, 76, 66 },   edge = { 96, 32, 26 },   hi = { 244, 136, 124 }, thick = 3, r = 16 },
    round_wood   = { fill = { 158, 104, 60 },  edge = { 214, 168, 86 }, hi = { 202, 148, 96 },  thick = 3, r = 28 },
    round_gold   = { fill = { 246, 170, 48 },  edge = { 255, 228, 132 },hi = { 255, 236, 156 }, thick = 3, r = 46 },
    avatar_frame = { fill = { 0, 0, 0 },       edge = { 216, 168, 76 }, hi = { 255, 224, 132 }, thick = 4, r = 29, hollow = true },
    compass_base = { fill = { 132, 86, 48 },   edge = { 214, 172, 94 }, hi = { 188, 136, 86 },  thick = 4, r = 58 },
}

local function GetEntry(nvg, name)
    if not nvg or not name then return false end
    local bag = ctxCache_[nvg]
    if not bag then
        bag = {}
        ctxCache_[nvg] = bag
    end
    local cached = bag[name]
    if cached ~= nil then return cached end
    local e = Manifest.images and Manifest.images[name]
    if not e then
        bag[name] = false
        return false
    end
    if type(nvgCreateImage) ~= "function" then
        bag[name] = false
        return false
    end
    local flags = FLAGS[e.filter] or NEAREST
    local h = nvgCreateImage(nvg, e.file, flags)
    if (not h or h <= 0) and cache and cache.GetResourceFileName then
        local full = cache:GetResourceFileName(e.file)
        if full and full ~= "" then h = nvgCreateImage(nvg, full, flags) end
    end
    if not h or h <= 0 then
        bag[name] = false
        return false
    end
    local rec = { file = e.file, w = e.w, h = e.h, nine = e.nine, density = e.density or 1, handle = h }
    bag[name] = rec
    return rec
end

local function BlitSlice(nvg, e, sx, sy, sw, sh, dx, dy, dw, dh, alpha, insetX, insetY, padL, padT, padR, padB)
    if sw <= 0 or sh <= 0 or dw <= 0 or dh <= 0 then return end
    if insetX and sw >= 4 then sx = sx + 0.5; sw = sw - 1 end
    if insetY and sh >= 4 then sy = sy + 0.5; sh = sh - 1 end
    local kx, ky = dw / sw, dh / sh
    local paint = nvgImagePattern(nvg, dx - sx * kx, dy - sy * ky, e.w * kx, e.h * ky, 0, e.handle, alpha or 1)
    local pl, pt, pr, pb = padL or 0, padT or 0, padR or 0, padB or 0
    nvgBeginPath(nvg)
    nvgRect(nvg, dx - pl, dy - pt, dw + pl + pr, dh + pt + pb)
    nvgFillPaint(nvg, paint)
    nvgFill(nvg)
end

function UIKit.Draw(nvg, name, x, y, w, h, alpha)
    local e = GetEntry(nvg, name)
    if not e then return false end
    x, y, w, h = floor(x + 0.5), floor(y + 0.5), floor(w + 0.5), floor(h + 0.5)
    if w <= 0 or h <= 0 then return true end
    BlitSlice(nvg, e, 0, 0, e.w, e.h, x, y, w, h, alpha or 1, false, false, 0, 0, 0, 0)
    return true
end

function UIKit.DrawSpriteFrame(nvg, name, timeSec, x, y, w, h, alpha)
    local m = Manifest.images and Manifest.images[name]
    if not m or not m.fw or not m.fh then return false end
    local e = GetEntry(nvg, name)
    if not e then return false end
    local frames = m.frames or 1
    local fps = m.fps or 30
    local idx = floor((timeSec or 0) * fps)
    if m.loop ~= false then
        idx = idx % frames
    else
        idx = min(frames - 1, max(0, idx))
    end
    local cols = m.cols or max(1, floor(e.w / m.fw))
    local col = idx % cols
    local row = floor(idx / cols)
    x, y, w, h = floor(x + 0.5), floor(y + 0.5), floor(w + 0.5), floor(h + 0.5)
    if w <= 0 or h <= 0 then return true end
    BlitSlice(nvg, e, col * m.fw, row * m.fh, m.fw, m.fh, x, y, w, h, alpha or 1, false, false, 0, 0, 0, 0)
    return true
end

local function DrawFallbackFrame(nvg, name, x, y, w, h, alpha)
    local st = FALLBACK_STYLE[name]
    if not st then return end
    local a = floor((alpha or 1) * 255 + 0.5)
    local isRound = name == "close_btn" or name == "round_wood" or name == "round_gold"
        or name == "avatar_frame" or name == "compass_base"
    if isRound then
        local cx, cy = x + w * 0.5, y + h * 0.5
        local r = min(w, h) * 0.5 - 1
        if not st.hollow then
            nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
            nvgFillColor(nvg, nvgRGBA(st.fill[1], st.fill[2], st.fill[3], a)); nvgFill(nvg)
        end
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, r)
        nvgStrokeColor(nvg, nvgRGBA(st.edge[1], st.edge[2], st.edge[3], a))
        nvgStrokeWidth(nvg, st.thick); nvgStroke(nvg)
        nvgBeginPath(nvg); nvgCircle(nvg, cx, cy, max(1, r - st.thick * 0.5))
        nvgStrokeColor(nvg, nvgRGBA(58, 38, 46, a)); nvgStrokeWidth(nvg, 1.5); nvgStroke(nvg)
    else
        -- 像素九宫格未就绪时的阶梯像素边框兜底（零圆角线框）
        local px, py, pw, ph = floor(x + 0.5), floor(y + 0.5), floor(w + 0.5), floor(h + 0.5)
        local t = max(2, floor(st.thick or 3))
        if not st.hollow then
            nvgBeginPath(nvg); nvgRect(nvg, px, py, pw, ph)
            nvgFillColor(nvg, nvgRGBA(58, 38, 46, a)); nvgFill(nvg)
            nvgBeginPath(nvg); nvgRect(nvg, px + 1, py + 1, max(0, pw - 2), max(0, ph - 2))
            nvgFillColor(nvg, nvgRGBA(st.edge[1], st.edge[2], st.edge[3], a)); nvgFill(nvg)
            nvgBeginPath(nvg); nvgRect(nvg, px + t, py + t, max(0, pw - t * 2), max(0, ph - t * 2))
            nvgFillColor(nvg, nvgRGBA(st.fill[1], st.fill[2], st.fill[3], a)); nvgFill(nvg)
            nvgBeginPath(nvg); nvgRect(nvg, px + t + 1, py + t, max(0, pw - t * 2 - 2), max(1, min(3, ph * 0.14)))
            nvgFillColor(nvg, nvgRGBA(st.hi[1], st.hi[2], st.hi[3], floor(a * 0.55))); nvgFill(nvg)
        else
            nvgBeginPath(nvg); nvgRect(nvg, px, py, pw, ph)
            nvgStrokeColor(nvg, nvgRGBA(st.edge[1], st.edge[2], st.edge[3], a))
            nvgStrokeWidth(nvg, t); nvgStroke(nvg)
        end
    end
    if name == "close_btn" then
        local cx, cy = x + w * 0.5, y + h * 0.5
        local cr = min(w, h) * 0.22
        nvgBeginPath(nvg)
        nvgMoveTo(nvg, cx - cr, cy - cr); nvgLineTo(nvg, cx + cr, cy + cr)
        nvgMoveTo(nvg, cx + cr, cy - cr); nvgLineTo(nvg, cx - cr, cy + cr)
        nvgStrokeColor(nvg, nvgRGBA(255, 246, 232, a))
        nvgStrokeWidth(nvg, 3)
        nvgStroke(nvg)
    end
end

function UIKit.Nine(nvg, name, x, y, w, h, alpha)
    local e = GetEntry(nvg, name)
    if not e or not e.nine then
        DrawFallbackFrame(nvg, name, x, y, w, h, alpha)
        return false
    end
    x, y, w, h = floor(x + 0.5), floor(y + 0.5), floor(w + 0.5), floor(h + 0.5)
    if w <= 0 or h <= 0 then return true end
    local d = e.density or 1
    local l, t, r, b = e.nine[1], e.nine[2], e.nine[3], e.nine[4]
    local lD, tD, rD, bD = l / d, t / d, r / d, b / d
    local kw = (lD + rD > 0) and (w / (lD + rD)) or 1
    local kh = (tD + bD > 0) and (h / (tD + bD)) or 1
    local k = min(1, kw, kh)
    local L, T, R, B = floor(lD * k + 0.5), floor(tD * k + 0.5), floor(rD * k + 0.5), floor(bD * k + 0.5)
    local sw, sh = e.w - l - r, e.h - t - b
    local x0, x1, x2 = x, x + L, x + w - R
    local y0, y1, y2 = y, y + T, y + h - B
    local dw, dh = x2 - x1, y2 - y1
    local a = alpha or 1
    -- 关闭形状 AA + 内缝微重叠 + 拉伸轴 UV 内缩，消除九宫格真机井字细线与渗色
    local ovX = (a >= 0.99) and min(0.75, L, R) or 0
    local ovY = (a >= 0.99) and min(0.75, T, B) or 0
    nvgSave(nvg)
    if nvgShapeAntiAlias then nvgShapeAntiAlias(nvg, 0) end
    -- 1. 中心区（双向内缩 + 四向内部重叠）
    if dw > 0 and dh > 0 and sw > 0 and sh > 0 then
        BlitSlice(nvg, e, l, t, sw, sh, x1, y1, dw, dh, a, true, true, ovX, ovY, ovX, ovY)
    end
    -- 2. 四条边（仅拉伸轴内缩并向内部两角帽方向微重叠）
    if dw > 0 and sw > 0 then
        if T > 0 and t > 0 then BlitSlice(nvg, e, l, 0, sw, t, x1, y0, dw, T, a, true, false, ovX, 0, ovX, 0) end
        if B > 0 and b > 0 then BlitSlice(nvg, e, l, t + sh, sw, b, x1, y2, dw, B, a, true, false, ovX, 0, ovX, 0) end
    end
    if dh > 0 and sh > 0 then
        if L > 0 and l > 0 then BlitSlice(nvg, e, 0, t, l, sh, x0, y1, L, dh, a, false, true, 0, ovY, 0, ovY) end
        if R > 0 and r > 0 then BlitSlice(nvg, e, l + sw, t, r, sh, x2, y1, R, dh, a, false, true, 0, ovY, 0, ovY) end
    end
    -- 3. 四角帽最后绘制（无内缩、无外扩，保外廓干净无渗漏）
    if T > 0 and t > 0 then
        if L > 0 and l > 0 then BlitSlice(nvg, e, 0, 0, l, t, x0, y0, L, T, a, false, false, 0, 0, 0, 0) end
        if R > 0 and r > 0 then BlitSlice(nvg, e, l + sw, 0, r, t, x2, y0, R, T, a, false, false, 0, 0, 0, 0) end
    end
    if B > 0 and b > 0 then
        if L > 0 and l > 0 then BlitSlice(nvg, e, 0, t + sh, l, b, x0, y2, L, B, a, false, false, 0, 0, 0, 0) end
        if R > 0 and r > 0 then BlitSlice(nvg, e, l + sw, t + sh, r, b, x2, y2, R, B, a, false, false, 0, 0, 0, 0) end
    end
    nvgRestore(nvg)
    return true
end

-- ---------------------------------------------------------------------------
-- NineSlice 装饰底框控件
-- ---------------------------------------------------------------------------
local NineSlice = UI.Widget:Extend("SeaNineSlice")

function NineSlice:Init(props)
    props = props or {}
    props.position = props.position or "absolute"
    props.left = props.left or 0
    props.top = props.top or 0
    props.width = props.width or "100%"
    props.height = props.height or "100%"
    props.pointerEvents = props.pointerEvents or "none"
    UI.Widget.Init(self, props)
    self.preset_ = props.preset or "panel_bamboo"
    self.alpha_ = props.alpha or 1
    self.fit_ = props.fit == true
end

function NineSlice:SetPreset(preset)
    self.preset_ = preset
end

function NineSlice:SetSliceAlpha(a)
    self.alpha_ = a or 1
end

function NineSlice:Render(nvg)
    local l = self:GetAbsoluteLayout()
    if self.fit_ then
        if not UIKit.Draw(nvg, self.preset_, l.x, l.y, l.w, l.h, self.alpha_) then
            DrawFallbackFrame(nvg, self.preset_, l.x, l.y, l.w, l.h, self.alpha_)
        end
    else
        UIKit.Nine(nvg, self.preset_, l.x, l.y, l.w, l.h, self.alpha_)
    end
end

UIKit.NineSlice = NineSlice

-- ---------------------------------------------------------------------------
-- 径向光晕底座（用于无框大物品展示，绝对不加内框）
-- ---------------------------------------------------------------------------
local GlowStage = UI.Widget:Extend("SeaGlowStage")

function GlowStage:Init(props)
    props = props or {}
    props.pointerEvents = "none"
    props.flexShrink = 0
    UI.Widget.Init(self, props)
    self.color_ = props.glowColor or { 255, 224, 128 }
end

function GlowStage:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.5
    local r = min(l.w, l.h) * 0.52
    local c = self.color_
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    nvgFillPaint(nvg, nvgRadialGradient(nvg, cx, cy, r * 0.12, r,
        nvgRGBA(c[1], c[2], c[3], 115), nvgRGBA(c[1], c[2], c[3], 0)))
    nvgFill(nvg)
end

UIKit.GlowStage = GlowStage

-- ---------------------------------------------------------------------------
-- 未读红点角标（挂载按钮需设 overflow = "visible"）
-- ---------------------------------------------------------------------------
local RedDot = UI.Widget:Extend("SeaRedDot")

function RedDot:Init(props)
    props = props or {}
    local sz = props.size or 16
    props.position = "absolute"
    props.top = props.top or -5
    props.right = props.right or -5
    props.width = sz
    props.height = sz
    props.pointerEvents = "none"
    props.zIndex = 20
    UI.Widget.Init(self, props)
end

function RedDot:Render(nvg)
    if not self:IsVisible() then return end
    local l = self:GetAbsoluteLayout()
    local cx, cy = l.x + l.w * 0.5, l.y + l.h * 0.5
    local r = min(l.w, l.h) * 0.5
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy, r)
    nvgFillColor(nvg, nvgRGBA(236, 56, 48, 255))
    nvgFill(nvg)
    nvgStrokeColor(nvg, nvgRGBA(255, 250, 238, 255))
    nvgStrokeWidth(nvg, 1.8)
    nvgStroke(nvg)
    nvgBeginPath(nvg)
    nvgCircle(nvg, cx, cy - r * 0.15, 1.3)
    nvgRect(nvg, cx - 1, cy - r * 0.48, 2, r * 0.42)
    nvgFillColor(nvg, nvgRGBA(255, 255, 255, 240))
    nvgFill(nvg)
end

UIKit.RedDot = RedDot

-- ---------------------------------------------------------------------------
-- 像素航海木质开关（替代默认扁平 UI.Toggle）
-- ---------------------------------------------------------------------------
local Toggle = UI.Widget:Extend("SeaToggle")

function Toggle:Init(props)
    props = props or {}
    props.width = props.width or 56
    props.height = props.height or 28
    props.flexShrink = 0
    UI.Widget.Init(self, props)
    self.checked_ = props.checked == true
    self.anim_ = self.checked_ and 1 or 0
    self.onChange_ = props.onChange
    self:SetStyle({
        onClick = function(w, e)
            if e and e.StopPropagation then e:StopPropagation() end
            w:SetChecked(not w.checked_)
            if w.onChange_ then w.onChange_(w, w.checked_) end
        end,
    })
end

function Toggle:SetChecked(on)
    self.checked_ = on == true
end

function Toggle:IsChecked()
    return self.checked_
end

function Toggle:Step(dt)
    local target = self.checked_ and 1 or 0
    self.anim_ = self.anim_ + (target - self.anim_) * min(1, dt * 14)
end

function Toggle:Render(nvg)
    local l = self:GetAbsoluteLayout()
    local x, y, w, h = l.x, l.y, l.w, l.h
    local k = self.anim_
    UIKit.Nine(nvg, self.checked_ and "btn_gold" or "tab_off", x, y, w, h, 1)
    -- 滑轨内嵌状态指示条（翠绿开启 / 深木关闭）
    if k > 0.05 then
        nvgBeginPath(nvg)
        nvgRect(nvg, x + 5, y + 6, max(0, (w - 10) * k), max(2, h - 12))
        nvgFillColor(nvg, nvgRGBA(72, 186, 134, floor(150 * k)))
        nvgFill(nvg)
    end
    local kr = h * 0.42
    local kx = x + h * 0.5 + k * (w - h)
    local ky = y + h * 0.5
    if not UIKit.Draw(nvg, self.checked_ and "round_gold" or "round_wood", kx - kr, ky - kr, kr * 2, kr * 2, 1) then
        nvgBeginPath(nvg)
        nvgCircle(nvg, kx, ky, kr)
        nvgFillColor(nvg, nvgRGBA(248, 224, 174, 255))
        nvgFill(nvg)
        nvgStrokeColor(nvg, nvgRGBA(58, 38, 46, 255))
        nvgStrokeWidth(nvg, 1.8)
        nvgStroke(nvg)
    end
end

UIKit.Toggle = Toggle

-- ---------------------------------------------------------------------------
-- 九宫格雕刻木质/鎏金按钮
-- ---------------------------------------------------------------------------
UIKit.onDisabledClick = nil

function UIKit.Button(opts)
    opts = opts or {}
    local variant = opts.variant or "wood"
    local preset = (variant == "primary" or variant == "gold") and "btn_gold"
        or (variant == "danger" or variant == "red") and "btn_red" or "btn_wood"
    local slice = NineSlice({ preset = preset })
    local lbl = UI.Label({
        text = opts.text or "",
        fontSize = opts.fontSize or 15,
        fontColor = opts.fontColor or { 255, 252, 242, 255 },
        fontWeight = (opts.bold ~= false) and "bold" or "normal",
        textStroke = { width = 2, color = { 58, 34, 18, 235 } },
        textAlign = "center",
        whiteSpace = "nowrap",
        pointerEvents = "none",
    })
    local dot = opts.redDot and RedDot({ visible = false }) or nil
    local children = { slice, lbl }
    if dot then children[#children + 1] = dot end

    local btn
    local disabled_ = opts.disabled == true
    local disabledReason_ = opts.disabledReason
    local userClick = opts.onClick

    btn = UI.Panel({
        id = opts.id,
        text = opts.text or "",
        width = opts.width,
        minWidth = opts.minWidth,
        height = opts.height or 40,
        paddingHorizontal = opts.paddingHorizontal or 8,
        flexGrow = opts.flexGrow,
        flexBasis = opts.flexBasis,
        flexShrink = opts.flexShrink or 0,
        alignSelf = opts.alignSelf,
        overflow = "visible",
        flexDirection = "row",
        alignItems = "center",
        justifyContent = "center",
        transition = "scale 0.1s easeOut",
        onPointerDown = function(e, w) w:SetStyle({ scale = disabled_ and 0.97 or 0.94 }) end,
        onPointerUp = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onPointerLeave = function(e, w) w:SetStyle({ scale = 1.0 }) end,
        onClick = function(w, e)
            if disabled_ then
                if e and e.StopPropagation then e:StopPropagation() end
                local handler = opts.onDisabledClick or UIKit.onDisabledClick
                if handler then handler(disabledReason_ or "当前条件不足", w, e) end
                return
            end
            if userClick then userClick(w, e) end
        end,
        children = children,
    })

    function btn:SetText(s)
        btn.props.text = s
        lbl:SetText(s)
    end
    function btn:GetText()
        return lbl:GetText()
    end
    function btn:SetDisabled(d, reason)
        disabled_ = d == true
        disabledReason_ = disabled_ and reason or nil
        btn.props.disabled = disabled_
        btn.props.disabledReason = disabledReason_
        slice:SetSliceAlpha(disabled_ and 0.48 or 1.0)
        lbl:SetFontColor(disabled_ and { 220, 206, 186, 175 } or (opts.fontColor or { 255, 252, 242, 255 }))
    end
    function btn:GetDisabledReason()
        return disabledReason_
    end
    function btn:SetPreset(p)
        slice:SetPreset(p)
    end
    function btn:SetVariant(v)
        local p = (v == "primary" or v == "gold") and "btn_gold"
            or (v == "danger" or v == "red") and "btn_red" or "btn_wood"
        slice:SetPreset(p)
    end
    function btn:SetRedDot(show)
        if dot then dot:SetVisible(show == true) end
    end
    if disabled_ then btn:SetDisabled(true, disabledReason_) end
    return btn
end

-- ---------------------------------------------------------------------------
-- 单行等宽木质页签栏
-- ---------------------------------------------------------------------------
function UIKit.TabBar(labels, onSelect, height)
    local tabs = {}
    local activeIdx = 1
    local rowChildren = {}
    local nTabs = #labels
    local fontSz = (nTabs >= 6) and 13 or ((nTabs >= 5) and 14 or 16)
    for i, text in ipairs(labels) do
        local slice = NineSlice({ preset = (i == 1) and "tab_on" or "tab_off" })
        local lbl = UI.Label({
            text = text,
            fontSize = fontSz,
            fontColor = (i == 1) and Config.UIColor.ink or Config.UIColor.text,
            fontWeight = "bold",
            textAlign = "center",
            whiteSpace = "nowrap",
            pointerEvents = "none",
        })
        local tab = UI.Panel({
            flexGrow = 1, flexBasis = 0, flexShrink = 1, height = height or 38,
            flexDirection = "row", alignItems = "center", justifyContent = "center",
            onClick = function(_, e)
                if e and e.StopPropagation then e:StopPropagation() end
                if onSelect then onSelect(i) end
            end,
            children = { slice, lbl },
        })
        tabs[i] = { panel = tab, slice = slice, lbl = lbl }
        rowChildren[#rowChildren + 1] = tab
    end
    local bar = UI.Panel({
        width = "100%", height = height or 38, flexShrink = 0,
        flexDirection = "row", gap = 6,
        children = rowChildren,
    })
    function bar:SetActive(idx)
        activeIdx = idx
        for i, t in ipairs(tabs) do
            local on = (i == activeIdx)
            t.slice:SetPreset(on and "tab_on" or "tab_off")
            t.lbl:SetFontColor(on and Config.UIColor.ink or Config.UIColor.text)
        end
    end
    return bar
end

-- ---------------------------------------------------------------------------
-- 紧凑翻页栏（≤ 32px 高）
-- ---------------------------------------------------------------------------
function UIKit.PageBar(onPrev, onNext)
    local prevBtn = UIKit.Button({ text = "<", width = 46, height = 28, fontSize = 15, variant = "wood", onClick = onPrev })
    local nextBtn = UIKit.Button({ text = ">", width = 46, height = 28, fontSize = 15, variant = "wood", onClick = onNext })
    local pageLbl = UI.Label({
        text = "1 / 1",
        fontSize = 14,
        fontColor = Config.UIColor.ink,
        fontWeight = "bold",
        textAlign = "center",
        width = 88,
    })
    local row = UI.Panel({
        width = "100%", height = 30, flexShrink = 0,
        flexDirection = "row", alignItems = "center", justifyContent = "center", gap = 12,
        children = { prevBtn, pageLbl, nextBtn },
    })
    function row:SetPage(cur, total)
        total = max(1, total or 1)
        pageLbl:SetText(cur .. " / " .. total)
        prevBtn:SetDisabled(cur <= 1, "已是第一页")
        nextBtn:SetDisabled(cur >= total, "已是最后一页")
    end
    return row
end

function UIKit.Divider()
    return UI.Panel({
        width = "100%", height = 2, flexShrink = 0,
        backgroundColor = { 164, 114, 68, 85 },
    })
end

return UIKit
