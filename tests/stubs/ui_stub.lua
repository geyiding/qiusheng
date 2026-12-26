-- ============================================================================
-- tests/stubs/ui_stub.lua · urhox-libs/UI 的最小桩
-- 模拟“最坏情况”的属性路由：给实例赋一个不带下划线的新字段时，
-- 若类上存在同名 SetXxx 方法就转调它（递归超过 3 层直接报错），
-- 用来提前暴露自定义控件字段与 Setter 同名的隐患。
-- ============================================================================

local UI = {}
UI.log = { clearChildren = 0, destroy = 0, setRoot = 0, toasts = {} }
UI.root = nil
UI.inCallback = false

local function Cap(k) return k:sub(1, 1):upper() .. k:sub(2) end

local Widget = { __name = "Widget" }

local function MakeMeta(cls)
    return {
        __index = function(t, k)
            local v = cls[k]
            if v ~= nil then return v end
            local props = rawget(t, "props")
            if props then return props[k] end
            return nil
        end,
        __newindex = function(t, k, v)
            if type(k) == "string" and not k:match("_$") and type(v) ~= "function" then
                local setter = cls["Set" .. Cap(k)]
                if setter then
                    local depth = (rawget(t, "__depth") or 0) + 1
                    if depth > 3 then error("property routing recursion on field '" .. k .. "' of " .. cls.__name) end
                    rawset(t, "__depth", depth)
                    setter(t, v)
                    rawset(t, "__depth", depth - 1)
                    return
                end
            end
            rawset(t, k, v)
        end,
    }
end

function Widget:Extend(name)
    local cls = { __name = name, super = self }
    cls.__meta = MakeMeta(cls)
    setmetatable(cls, {
        __index = self,
        __call = function(c, props) return c:New(props) end,
    })
    return cls
end

function Widget:New(props)
    local o = setmetatable({}, self.__meta)
    o:Init(props or {})
    return o
end

function Widget.Init(self, props)
    props = props or {}
    rawset(self, "props", props)
    rawset(self, "kids", {})
    rawset(self, "visible", props.visible ~= false)
    -- 最坏情况：实例化时按 props 调用同名 Setter（真实库是否如此未知，按严格处理）
    local cls = getmetatable(self).__index
    for k, v in pairs(props) do
        if type(k) == "string" and k ~= "children" and type(v) ~= "function" and type(v) ~= "table" then
            local s = self["Set" .. Cap(k)]
            if s and s ~= Widget["Set" .. Cap(k)] then s(self, v) end
        end
    end
    if props.children then
        for _, c in ipairs(props.children) do self:AddChild(c) end
    end
    _ = cls
end

function Widget:AddChild(c)
    if c == nil then error("AddChild(nil)") end
    rawset(c, "parent", self)
    local kids = rawget(self, "kids")
    kids[#kids + 1] = c
end

function Widget:GetChildren() return rawget(self, "kids") end
function Widget:ClearChildren()
    UI.log.clearChildren = UI.log.clearChildren + 1
    rawset(self, "kids", {})
end
function Widget:Destroy() UI.log.destroy = UI.log.destroy + 1 end
function Widget:Show() rawset(self, "visible", true) end
function Widget:Hide() rawset(self, "visible", false) end
function Widget:SetVisible(v) rawset(self, "visible", v and true or false) end
function Widget:IsVisible() return rawget(self, "visible") end
function Widget:SetStyle(t)
    if type(t) ~= "table" then error("SetStyle expects table") end
    for k, v in pairs(t) do self.props[k] = v end
end
function Widget:Animate(opts)
    if type(opts) ~= "table" or type(opts.keyframes) ~= "table" then error("Animate: bad opts") end
    if opts.fillMode == "forwards" or opts.fillMode == "both" then
        local maxT, lastFrame = nil, nil
        for t, props in pairs(opts.keyframes) do
            if type(t) == "number" and (maxT == nil or t > maxT) then
                maxT, lastFrame = t, props
            end
        end
        if type(lastFrame) == "table" then
            for k, v in pairs(lastFrame) do self.props[k] = v end
        end
    end
    if opts.onComplete then opts.onComplete() end
end
function Widget:SetOpacity(o) self:SetStyle({ opacity = o }) end
function Widget:StopAnimation() end
function Widget:SetText(t)
    if type(t) ~= "string" then error("SetText expects string, got " .. type(t)) end
    self.props.text = t
end
function Widget:GetText() return self.props.text end
function Widget:SetFontColor(c)
    if type(c) ~= "table" then error("SetFontColor expects table") end
    self.props.fontColor = c
end
function Widget:SetFontSize(s) self.props.fontSize = s end
function Widget:SetDisabled(d) self.props.disabled = d end
function Widget:SetChecked(c) self.props.checked = c end
function Widget:GetAbsoluteLayout()
    local l = rawget(self, "layout")
    if l then return l end
    return { x = 0, y = 0, w = 100, h = 100 }
end

UI.Widget = Widget

local function Simple(name)
    local cls = Widget:Extend(name)
    function cls:Init(props) Widget.Init(self, props) end
    return cls
end

UI.Panel = Simple("Panel")
UI.Label = Simple("Label")
UI.Button = Simple("Button")
UI.Toggle = Simple("Toggle")
UI.SimpleGrid = Simple("SimpleGrid")
UI.SafeAreaView = Simple("SafeAreaView")
UI.ScrollView = Simple("ScrollView")
UI.TextField = Simple("TextField")
UI.Avatar = Simple("Avatar")

UI.Scale = { DEFAULT = "DEFAULT", DPR = "DPR" }
UI.Toast = {}
function UI.Toast.Show(a, b)
    local msg = type(a) == "table" and a.message or a
    if type(msg) ~= "string" then error("Toast message must be string") end
    UI.log.toasts[#UI.log.toasts + 1] = msg
end

UI.Theme = {}
function UI.Theme.FontFace(family, weight) return family .. "-" .. (weight or "normal") end
function UI.Theme.GetTheme() return { colors = {} } end
function UI.Theme.ExtendTheme(base, ext)
    local t = { colors = {} }
    for k, v in pairs(base.colors or {}) do t.colors[k] = v end
    for k, v in pairs(ext.colors or {}) do t.colors[k] = v end
    return t
end
function UI.Theme.SetTheme(t) UI.theme = t end
UI.Theme.defaultTheme = { colors = {} }

UI.Input = { handlers = {} }
function UI.Input.On(evt, fn)
    UI.Input.handlers[#UI.Input.handlers + 1] = { evt = evt, fn = fn }
    return #UI.Input.handlers
end

function UI.Init(cfg)
    if type(cfg) ~= "table" or not cfg.fonts then error("UI.Init needs fonts") end
    UI.config = cfg
end
function UI.SetRoot(r)
    UI.log.setRoot = UI.log.setRoot + 1
    UI.root = r
end
function UI.Shutdown() end
function UI.IsPointerOverUI() return false end

-- ---------------------------------------------------------------------------
-- 测试辅助：粗略布局 + 遍历渲染
-- ---------------------------------------------------------------------------
local function Resolve(v, parent, fallback)
    if type(v) == "number" then return v end
    if type(v) == "string" and v:match("%%$") then return parent * tonumber(v:sub(1, -2)) / 100 end
    return fallback
end

function UI.Layout(w, x, y, pw, ph)
    local p = w.props
    local lw = Resolve(p.width, pw, pw)
    local lh = Resolve(p.height, ph, ph)
    if p.size and type(p.size) == "number" then lw, lh = p.size, p.size end
    local lx, ly = x, y
    if p.position == "absolute" then
        if type(p.left) == "number" then lx = x + p.left end
        if type(p.top) == "number" then ly = y + p.top end
        if type(p.right) == "number" then lx = x + pw - p.right - lw end
        if type(p.bottom) == "number" then ly = y + ph - p.bottom - lh end
    end
    rawset(w, "layout", { x = lx, y = ly, w = lw, h = lh })
    local oy = ly
    for _, c in ipairs(rawget(w, "kids")) do
        UI.Layout(c, lx, oy, lw, lh)
        if c.props.position ~= "absolute" then
            oy = oy + math.min(rawget(c, "layout").h, 60)
        end
    end
end

function UI.RenderAll(vg, w)
    w = w or UI.root
    if not rawget(w, "visible") then return 0 end
    local n = 0
    if w.Render and w.Render ~= Widget.Render then
        w:Render(vg)
        n = 1
    end
    for _, c in ipairs(rawget(w, "kids")) do n = n + UI.RenderAll(vg, c) end
    return n
end

function UI.Find(pred, w)
    w = w or UI.root
    if pred(w) then return w end
    for _, c in ipairs(rawget(w, "kids")) do
        local r = UI.Find(pred, c)
        if r then return r end
    end
    return nil
end

function UI.FindAll(pred, w, out)
    w = w or UI.root
    out = out or {}
    if pred(w) then out[#out + 1] = w end
    for _, c in ipairs(rawget(w, "kids")) do UI.FindAll(pred, c, out) end
    return out
end

--- 模拟点击：调用 onClick(widget, event)，期间统计是否有 ClearChildren / SetRoot / Destroy
function UI.Click(w,x,y)
    local fn = w.props.onClick
    if not fn then error("widget has no onClick") end
    local before = UI.log.clearChildren + UI.log.destroy + UI.log.setRoot
    UI.inCallback = true
    fn(w, { x = x or 0, y = y or 0, pointerId = 0, StopPropagation = function() end })
    UI.inCallback = false
    local after = UI.log.clearChildren + UI.log.destroy + UI.log.setRoot
    if after ~= before then error("ClearChildren/Destroy/SetRoot called inside onClick") end
end

-- Exercise the actual rendered hit list, including sheet occlusion and scaling.
function UI.TapScene(owner,id)
    local w=owner.view
    w.layout={x=12,y=7,w=390,h=844}
    w:Render(UI)
    for i=w.count_,1,-1 do
        local a=w.regions_[i]
        if a.id==id then
            UI.Click(w,w.left_+a.x*w.scale_,w.top_+a.y*w.scale_)
            return
        end
    end
    error("No visible target: "..id)
end

return UI
