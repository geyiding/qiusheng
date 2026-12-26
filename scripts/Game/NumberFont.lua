-- ============================================================================
-- NumberFont.lua - UrhoX / NanoVG Bitmap Art Number Runtime (Lua 5.4)
-- Styles: "normal" | "crit" | "heal" | "shield" | "poison"
-- Tokens: 0-9, ., +, -, 万, 亿, 兆, 京, !, 暴, 疗, 盾, 毒, [icon]
-- ============================================================================

local Data = require("Game/NumberFontData")

local M = {}

local DEFAULT_ASSET_BASE = "image/numbers"
local SPACE_ADVANCE_RATIO = 0.28

local config = {
    assetBasePath = DEFAULT_ASSET_BASE,
}

-- Weak-keyed by nvg handle so recreated NanoVG contexts get fresh textures.
local imageCache = setmetatable({}, { __mode = "k" })

local ICON_ALIASES = {
    ["[icon]"]   = "[icon]",
    ["[poison]"] = "[icon]",
    ["[shield]"] = "[icon]",
    ["[heal]"]   = "[icon]",
    ["[crit]"]   = "[icon]",
}

local function normalizePath(p)
    return (tostring(p):gsub("/+$", ""))
end

--- Configure bitmap number asset directory (default: "assets/ui/number_fonts").
function M.Configure(opts)
    if type(opts) ~= "table" then return end
    if opts.assetBasePath and opts.assetBasePath ~= "" then
        config.assetBasePath = normalizePath(opts.assetBasePath)
        imageCache = setmetatable({}, { __mode = "k" })
    end
end

local function getStyle(style)
    local s = Data.styles[style]
    if s then return s end
    return Data.styles.normal
end

local function getAtlasImage(nvg, style)
    if not nvg then return 0 end
    local perCtx = imageCache[nvg]
    if not perCtx then
        perCtx = {}
        imageCache[nvg] = perCtx
    end
    local img = perCtx[style]
    if img ~= nil then return img end

    local sdata = getStyle(style)
    local path = config.assetBasePath .. "/" .. sdata.atlas
    if type(nvgCreateImage) == "function" then
        img = nvgCreateImage(nvg, path, 0) or 0
    else
        img = 0
    end
    perCtx[style] = img
    return img
end

--- Parse a UTF-8 string with optional [icon] bracket tokens into an array of glyph keys.
local function parseTokens(str, out)
    local n = 0
    if str == nil then return out, 0 end
    local s = tostring(str)
    local len = #s
    local i = 1

    while i <= len do
        local b = string.byte(s, i)
        if b == 91 then -- '['
            local closeIdx = string.find(s, "]", i + 1, true)
            if closeIdx and (closeIdx - i) <= 16 then
                local tok = string.sub(s, i, closeIdx)
                local mapped = ICON_ALIASES[tok]
                if mapped then
                    n = n + 1
                    out[n] = mapped
                end
                i = closeIdx + 1
            else
                i = i + 1
            end
        elseif b < 128 then
            n = n + 1
            out[n] = string.sub(s, i, i)
            i = i + 1
        elseif b >= 240 then
            n = n + 1
            out[n] = string.sub(s, i, math.min(len, i + 3))
            i = i + 4
        elseif b >= 224 then
            n = n + 1
            out[n] = string.sub(s, i, math.min(len, i + 2))
            i = i + 3
        elseif b >= 192 then
            n = n + 1
            out[n] = string.sub(s, i, math.min(len, i + 1))
            i = i + 2
        else
            i = i + 1
        end
    end

    return out, n
end

-- Reusable scratch buffer for Measure/Draw to avoid per-frame allocations.
local scratchTokens = {}

--- Check whether every non-space token in `str` exists in the given style atlas.
function M.CanRender(style, str)
    local sdata = Data.styles[style]
    if not sdata then return false end
    local glyphs = sdata.glyphs
    local tokens, count = parseTokens(str, {})
    if count == 0 then return false end
    for i = 1, count do
        local t = tokens[i]
        if t ~= " " and not glyphs[t] then
            return false
        end
    end
    return true
end

local function trimZeros(str)
    if not string.find(str, ".", 1, true) then return str end
    str = string.gsub(str, "0+$", "")
    str = string.gsub(str, "%.$", "")
    return str
end

--- Format numbers into Chinese units (万/亿/兆/京) supported by the bitmap font.
function M.Format(num, opts)
    opts = opts or {}
    local n = tonumber(num) or 0
    local sign = ""
    if n < 0 then
        sign = "-"
        n = -n
    elseif opts.sign and n > 0 then
        sign = "+"
    elseif opts.forceNegative and n > 0 then
        sign = "-"
    end

    local decimals = opts.decimals
    if decimals == nil then decimals = 1 end
    local fmt = "%." .. tostring(decimals) .. "f"

    local body
    if n >= 1e16 then
        body = trimZeros(string.format(fmt, n / 1e16)) .. "京"
    elseif n >= 1e12 then
        body = trimZeros(string.format(fmt, n / 1e12)) .. "兆"
    elseif n >= 1e8 then
        body = trimZeros(string.format(fmt, n / 1e8)) .. "亿"
    elseif n >= 1e4 then
        body = trimZeros(string.format(fmt, n / 1e4)) .. "万"
    else
        body = tostring(math.floor(n + 0.5))
    end

    local prefix = opts.prefix or ""
    local suffix = opts.suffix or ""
    return prefix .. sign .. body .. suffix
end

local function measureTokens(sdata, tokens, count, scale, letterSpacing)
    local glyphs = sdata.glyphs
    local spaceAdv = sdata.lineHeight * SPACE_ADVANCE_RATIO * scale
    local totalW = 0
    local drawn = 0
    for i = 1, count do
        local tok = tokens[i]
        if tok == " " then
            totalW = totalW + spaceAdv
            drawn = drawn + 1
        else
            local g = glyphs[tok]
            if g then
                totalW = totalW + g.advance * scale
                drawn = drawn + 1
            end
        end
    end
    if drawn > 1 and letterSpacing ~= 0 then
        totalW = totalW + (drawn - 1) * letterSpacing
    end
    return totalW
end

--- Measure rendered width & height in pixels for a given style and target height.
function M.Measure(style, text, height, opts)
    local sdata = getStyle(style)
    local h = height or 24
    local scale = h / sdata.lineHeight
    local sx = (opts and opts.scaleX) or 1
    local sy = (opts and opts.scaleY) or 1
    local letterSpacing = (opts and opts.letterSpacing) or 0
    local _, count = parseTokens(text, scratchTokens)
    local w = measureTokens(sdata, scratchTokens, count, scale * sx, letterSpacing)
    return w, h * sy
end

--- Draw bitmap number text at (x, y) using NanoVG.
function M.Draw(nvg, style, text, x, y, height, opts)
    if not nvg or text == nil then return 0, 0 end
    local img = getAtlasImage(nvg, style)
    if not img or img == 0 then return 0, 0 end

    local sdata = getStyle(style)
    local h = height or 24
    local baseScale = h / sdata.lineHeight
    local scaleX = baseScale * ((opts and opts.scaleX) or 1)
    local scaleY = baseScale * ((opts and opts.scaleY) or 1)
    local align = (opts and opts.align) or "center"
    local valign = (opts and opts.valign) or "middle"
    local alpha = (opts and opts.alpha) or 1
    if alpha <= 0 then return 0, 0 end
    if alpha > 1 then alpha = 1 end
    local letterSpacing = (opts and opts.letterSpacing) or 0

    local _, count = parseTokens(text, scratchTokens)
    if count == 0 then return 0, 0 end

    local totalW = measureTokens(sdata, scratchTokens, count, scaleX, letterSpacing)
    local totalH = h * ((opts and opts.scaleY) or 1)

    local cx = x
    if align == "center" then
        cx = x - totalW * 0.5
    elseif align == "right" then
        cx = x - totalW
    end

    local cy = y
    if valign == "middle" then
        cy = y - totalH * 0.5
    elseif valign == "bottom" then
        cy = y - totalH
    end

    local glyphs = sdata.glyphs
    local spaceAdv = sdata.lineHeight * SPACE_ADVANCE_RATIO * scaleX
    local atlasW = sdata.atlasWidth * scaleX
    local atlasH = sdata.atlasHeight * scaleY

    for i = 1, count do
        local tok = scratchTokens[i]
        if tok == " " then
            cx = cx + spaceAdv + letterSpacing
        else
            local g = glyphs[tok]
            if g then
                local dx = cx + g.xOffset * scaleX
                local dy = cy + g.yOffset * scaleY
                local dw = g.w * scaleX
                local dh = g.h * scaleY
                local ox = dx - g.x * scaleX
                local oy = dy - g.y * scaleY

                nvgBeginPath(nvg)
                nvgRect(nvg, dx, dy, dw, dh)
                nvgFillPaint(nvg, nvgImagePattern(nvg, ox, oy, atlasW, atlasH, 0, img, alpha))
                nvgFill(nvg)

                cx = cx + g.advance * scaleX + letterSpacing
            end
        end
    end

    return totalW, totalH
end

-- ============================================================================
-- UrhoX UI.Widget integration (lazy, safe when running outside UI runtime)
-- ============================================================================
local okUI, UI = pcall(require, "urhox-libs/UI")
if okUI and UI and UI.Widget then
    local BitmapNumber = UI.Widget:Extend("BitmapNumberWidget")

    local function syncSize(self)
        if not self._autoWidth then return end
        local w = M.Measure(self.style, self.text, self.fontHeight, {
            letterSpacing = self.letterSpacing,
        })
        if self.SetWidth then
            self:SetWidth(math.ceil(w))
        elseif self.props then
            self.props.width = math.ceil(w)
        end
    end

    function BitmapNumber:Init(props)
        props = props or {}
        self.style = props.style or "normal"
        self.fontHeight = props.height or props.fontHeight or 24
        self.align = props.align or "center"
        self.valign = props.valign or "middle"
        self.alpha = props.alpha or 1
        self.letterSpacing = props.letterSpacing or 0
        self.formatOpts = {
            sign = props.sign,
            forceNegative = props.forceNegative,
            decimals = props.decimals,
            prefix = props.prefix,
            suffix = props.suffix,
        }
        self._autoWidth = (props.autoWidth == true) or (props.width == nil)

        if props.value ~= nil then
            self.text = M.Format(props.value, self.formatOpts)
        else
            self.text = tostring(props.text or "")
        end

        if props.height == nil then
            props.height = self.fontHeight
        end
        if self._autoWidth and props.width == nil then
            local w = M.Measure(self.style, self.text, self.fontHeight, {
                letterSpacing = self.letterSpacing,
            })
            props.width = math.ceil(math.max(1, w))
        end
        if props.flexShrink == nil then props.flexShrink = 0 end
        if props.pointerEvents == nil then props.pointerEvents = "none" end

        UI.Widget.Init(self, props)
    end

    function BitmapNumber:SetText(str)
        local nextStr = tostring(str or "")
        if self.text == nextStr then return end
        self.text = nextStr
        syncSize(self)
    end

    function BitmapNumber:SetValue(num, opts)
        local fmtOpts = opts or self.formatOpts
        self:SetText(M.Format(num, fmtOpts))
    end

    function BitmapNumber:SetStyle(style)
        if self.style == style then return end
        self.style = style or "normal"
        syncSize(self)
    end

    function BitmapNumber:SetHeight(h)
        if self.fontHeight == h then return end
        self.fontHeight = h or 24
        syncSize(self)
    end

    function BitmapNumber:SetAlpha(a)
        self.alpha = a or 1
    end

    function BitmapNumber:Render(nvg)
        if not self.text or self.text == "" then return end
        local l = self:GetAbsoluteLayout()
        local x = l.x + l.w * 0.5
        if self.align == "left" then
            x = l.x
        elseif self.align == "right" then
            x = l.x + l.w
        end
        local y = l.y + l.h * 0.5
        if self.valign == "top" then
            y = l.y
        elseif self.valign == "bottom" then
            y = l.y + l.h
        end
        M.Draw(nvg, self.style, self.text, x, y, self.fontHeight, {
            align = self.align,
            valign = self.valign,
            alpha = self.alpha,
            letterSpacing = self.letterSpacing,
        })
    end

    M.Widget = BitmapNumber
end

-- ============================================================================
-- Pre-allocated Floating Combat Number Pool (zero per-frame table allocation)
-- ============================================================================
local STYLE_DEFAULTS = {
    crit   = { height = 34, duration = 0.95, vy = -88,  popScale = 1.55, prefix = "[icon]暴", suffix = "!" },
    heal   = { height = 24, duration = 0.85, vy = -66,  popScale = 1.18, prefix = "[icon]",   sign = true },
    shield = { height = 24, duration = 0.85, vy = -58,  popScale = 1.18, prefix = "[icon]" },
    poison = { height = 23, duration = 0.90, vy = -50,  popScale = 1.12, prefix = "[icon]",   sway = 6 },
    normal = { height = 22, duration = 0.75, vy = -72,  popScale = 1.15 },
}

--- Create a fixed-size floating combat number pool for battle scenes.
function M.CreateFloatPool(maxCount)
    local cap = maxCount or 48
    local slots = {}
    for i = 1, cap do
        slots[i] = {
            active = false,
            style = "normal",
            text = "",
            x = 0, y = 0,
            vx = 0, vy = -70, gravity = 0,
            sway = 0, swayPhase = 0,
            age = 0, duration = 0.8,
            height = 24,
            popScale = 1.15,
            opts = { align = "center", valign = "middle", alpha = 1, scaleX = 1, scaleY = 1 },
        }
    end

    local pool = { _slots = slots, _cap = cap, _cursor = 1 }

    function pool:Spawn(style, valOrText, x, y, opts)
        local sName = Data.styles[style] and style or "normal"
        local def = STYLE_DEFAULTS[sName] or STYLE_DEFAULTS.normal
        local slot = nil

        for i = 1, self._cap do
            if not self._slots[i].active then
                slot = self._slots[i]
                break
            end
        end
        if not slot then
            slot = self._slots[self._cursor]
            self._cursor = (self._cursor % self._cap) + 1
        end

        local o = opts or {}
        if type(valOrText) == "number" then
            slot.text = M.Format(valOrText, {
                prefix = o.prefix ~= nil and o.prefix or def.prefix,
                suffix = o.suffix ~= nil and o.suffix or def.suffix,
                sign = o.sign ~= nil and o.sign or def.sign,
                forceNegative = o.forceNegative,
                decimals = o.decimals,
            })
        else
            slot.text = tostring(valOrText or "")
        end

        slot.active = true
        slot.style = sName
        slot.x = x or 0
        slot.y = y or 0
        slot.vx = o.vx or 0
        slot.vy = o.vy or def.vy
        slot.gravity = o.gravity or 0
        slot.sway = o.sway or def.sway or 0
        slot.swayPhase = o.swayPhase or ((self._cursor * 1.7) % 6.28)
        slot.age = 0
        slot.duration = o.duration or def.duration
        slot.height = o.height or def.height
        slot.popScale = o.popScale or def.popScale
    end

    function pool:Update(dt)
        if not dt or dt <= 0 then return end
        for i = 1, self._cap do
            local s = self._slots[i]
            if s.active then
                s.age = s.age + dt
                if s.age >= s.duration then
                    s.active = false
                else
                    s.vy = s.vy + s.gravity * dt
                    s.x = s.x + s.vx * dt
                    s.y = s.y + s.vy * dt
                end
            end
        end
    end

    function pool:Render(nvg)
        if not nvg then return end
        for i = 1, self._cap do
            local s = self._slots[i]
            if s.active then
                local p = s.age / s.duration
                local alpha = 1
                if p > 0.65 then
                    alpha = math.max(0, 1 - (p - 0.65) / 0.35)
                end

                local sc = 1
                if p < 0.14 then
                    local t = p / 0.14
                    sc = 0.75 + (s.popScale - 0.75) * t
                elseif p < 0.28 then
                    local t = (p - 0.14) / 0.14
                    sc = s.popScale + (1.0 - s.popScale) * t
                end

                local rx = s.x
                if s.sway ~= 0 then
                    rx = rx + math.sin(s.age * 11 + s.swayPhase) * s.sway
                end

                s.opts.alpha = alpha
                s.opts.scaleX = sc
                s.opts.scaleY = sc
                M.Draw(nvg, s.style, s.text, rx, s.y, s.height, s.opts)
            end
        end
    end

    function pool:Clear()
        for i = 1, self._cap do
            self._slots[i].active = false
        end
    end

    return pool
end

return M
