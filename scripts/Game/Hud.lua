-- ============================================================================
-- Game/Hud.lua · 全部界面：HUD、摇杆、动作按钮、弹窗、标题页
--
-- 原则（见 minigame-ui-spec）：
--   · 所有控件在 Init 中一次性创建；之后只 Show/Hide/SetText/SetStyle，
--     回调里不 ClearChildren / SetRoot / Destroy
--   · 每个容器显式写 flexDirection；右上角为平台胶囊预留 capsuleReserve
--   · 数值只在变化时刷新文本；动画状态在 Update(dt) 推进
--
-- 对外接口：
--   Hud.Init(cb)            cb = { onSalvage = fn() -> ok, reason }
--   Hud.Update(dt)
--   Hud.GetMove()           -> mx, my（世界方向，my>0 向北）
--   Hud.IsBlocking()        标题页 / 弹窗打开时为 true（暂停生存衰减与移动）
--   Hud.SetSalvageReady(b)  打捞按钮呼吸光
--   Hud.OnSalvaged(type, sx, sy)  World 收回钩子时调用：结算 + 飞入动效
-- ============================================================================

local UI = require("urhox-libs/UI")
local Config = require("Game/Config")
local State = require("Game/State")
local Widgets = require("Game/Widgets")
local Audio = require("Game/Audio")
local Prefs = require("Game/Prefs")

local Hud = {}

local UC = Config.UIColor
local U = Config.UI
local TX = Config.Text

local cb_ = {}
local root_, fx_, joy_
local bars_ = {}
local resLabels_, resIcons_ = {}, {}
local lvLabel_, avatarBox_
local questPanel_, questTitle_, questDesc_, questCheck_
local btnSalvage_, btnBag_, btnBuild_
local popups_ = {}
local openPopup_ = nil
local title_
local titleOpen_ = true
local questTimer_ = 0
local clock_ = 0
local lastToast_, lastToastT_ = "", -10
local suppressInv_ = false
local questText_ = ""

local DARK_TEXT = { 60, 36, 6, 255 }
local WHITE_EDGE = { 255, 255, 255, 230 }
local CELL_BG = { 255, 255, 255, 18 }
local CELL_EDGE = { 255, 255, 255, 40 }
local LOCK_BG = { 4, 18, 36, 170 }
local TITLE_BG = { 8, 40, 80, 255 }
local TITLE_BG0 = { 8, 40, 80, 0 }
local LOGO_STROKE = { 10, 60, 120, 255 }

-- ---------------------------------------------------------------------------
-- 小工具
-- ---------------------------------------------------------------------------
local function Text(str, size, color, bold, stroke, extra)
    local p = {
        text = str,
        fontSize = size,
        fontColor = color or UC.text,
        fontWeight = bold and "bold" or "normal",
    }
    if stroke ~= false then p.textStroke = { width = 2, color = UC.stroke } end
    if extra then
        for k, v in pairs(extra) do p[k] = v end
    end
    return UI.Label(p)
end

local function Toast(msg, variant)
    if msg == lastToast_ and clock_ - lastToastT_ < 1.2 then return end
    lastToast_, lastToastT_ = msg, clock_
    local ok = pcall(UI.Toast.Show, { message = msg, variant = variant or "info", duration = 1.6 })
    if not ok then pcall(UI.Toast.Show, msg, { variant = variant or "info", duration = 1.6 }) end
end
Hud.Toast = Toast

local function Bounce(w, amount)
    if not w then return end
    pcall(function()
        w:Animate({
            keyframes = { [0] = { scale = 1 }, [0.35] = { scale = amount or 1.18 }, [1] = { scale = 1 } },
            duration = 0.3,
            easing = "easeOut",
        })
    end)
end

local function StopEvent(e)
    if e and e.StopPropagation then e:StopPropagation() end
end

--- 等宽网格：手动分行，每格 flexGrow=1 + flexBasis=0 + aspectRatio=1（不依赖 SimpleGrid 的子项尺寸策略）
local function Grid(cells, columns, gap)
    local rows = {}
    for i = 1, #cells, columns do
        local rowChildren = {}
        for j = i, i + columns - 1 do
            if cells[j] then
                rowChildren[#rowChildren + 1] = cells[j]
            else
                rowChildren[#rowChildren + 1] = UI.Panel({ flexGrow = 1, flexBasis = 0, flexShrink = 1 })
            end
        end
        rows[#rows + 1] = UI.Panel({ width = "100%", flexDirection = "row", gap = gap, children = rowChildren })
    end
    return UI.Panel({ width = "100%", flexDirection = "column", gap = gap, children = rows })
end

--- 图标 + 文字的圆形按钮（文字压在按钮下方）
local function ActionButton(kind, label, size, big, onClick)
    local btn = Widgets.RoundButton({ kind = kind, size = size, big = big, onClick = onClick })
    local col = UI.Panel({
        flexDirection = "column",
        alignItems = "center",
        children = {
            btn,
            Text(label, big and 15 or 12, UC.text, true, true, { marginTop = big and -10 or -6 }),
        },
    })
    return col, btn
end

-- ---------------------------------------------------------------------------
-- 弹窗框架：全屏遮罩（Alpha 120）+ 90% 宽卡片 + 右上角 ×
-- ---------------------------------------------------------------------------
local function ClosePopup()
    if not openPopup_ then return end
    openPopup_.overlay:Hide()
    if openPopup_.onClose then openPopup_.onClose() end
    openPopup_ = nil
    if joy_ then joy_:SetInputEnabled(not titleOpen_) end
end

local function OpenPopup(name)
    local p = popups_[name]
    if not p then return end
    if openPopup_ == p then return end
    if openPopup_ then ClosePopup() end
    if p.onOpen then p.onOpen() end
    p.overlay:Show()
    openPopup_ = p
    if joy_ then joy_:SetInputEnabled(false) end
    Audio.Play("click")
    pcall(function()
        p.card:Animate({
            keyframes = { [0] = { scale = 0.9, opacity = 0 }, [1] = { scale = 1, opacity = 1 } },
            duration = 0.18,
            easing = "easeOutBack",
        })
    end)
end
Hud.OpenPopup = OpenPopup

local function MakePopup(name, titleText, body, opts)
    opts = opts or {}
    local closeBtn = UI.Panel({
        position = "absolute", top = 10, right = 10,
        width = 32, height = 32, borderRadius = 16,
        backgroundColor = CELL_BG,
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        onClick = function(w, e)
            StopEvent(e)
            Audio.Play("click")
            ClosePopup()
        end,
        children = { Widgets.Icon({ kind = "close", size = 16 }) },
    })
    local children = {
        Text(titleText, 19, UC.gold, true, false, { textAlign = "center", width = "100%" }),
    }
    for _, c in ipairs(body) do children[#children + 1] = c end
    if not opts.noClose then children[#children + 1] = closeBtn end
    local card = UI.Panel({
        width = U.popupWidth, maxWidth = 440,
        backgroundColor = UC.card,
        borderRadius = 18, borderWidth = 2, borderColor = UC.panelEdge,
        paddingHorizontal = 16, paddingTop = 16, paddingBottom = 18,
        flexDirection = "column", alignItems = "stretch", gap = 12,
        onClick = function(w, e) StopEvent(e) end,
        children = children,
    })
    local overlay = UI.Panel({
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = UC.overlay,
        flexDirection = "column", alignItems = "center", justifyContent = "center",
        onClick = function()
            if not opts.noClose then ClosePopup() end
        end,
        children = { card },
    })
    overlay:Hide()
    local p = { name = name, overlay = overlay, card = card, onOpen = opts.onOpen, onClose = opts.onClose }
    popups_[name] = p
    return p
end

-- ---------------------------------------------------------------------------
-- 背包
-- ---------------------------------------------------------------------------
local bag_ = { cells = {}, sel = nil }

local function RefreshBag()
    for i, id in ipairs(Config.ItemOrder) do
        local c = bag_.cells[i]
        local n = State.Count(id)
        c.count:SetText(tostring(n))
        c.icon:SetIconAlpha(n > 0 and 1 or 0.35)
        c.panel:SetStyle({ borderColor = (bag_.sel == id) and UC.cellSel or CELL_EDGE })
    end
    local id = bag_.sel
    local def = id and Config.Items[id]
    if def then
        bag_.dIcon:SetKind(def.icon)
        bag_.dName:SetText(def.name .. "  ×" .. State.Count(id))
        bag_.dDesc:SetText(def.desc)
        bag_.useBtn:SetVisible(def.use ~= nil)
    end
end

local function BuildBag()
    local cells = {}
    local gridChildren = {}
    for i = 1, 8 do
        local id = Config.ItemOrder[i]
        local def = id and Config.Items[id]
        local icon = Widgets.Icon({ kind = def and def.icon or "lock", size = 34, alpha = def and 1 or 0.25 })
        local count = Text("0", 12, UC.text, true, true, { position = "absolute", right = 6, bottom = 3 })
        local nameL = Text(def and def.name or "未解锁", 11, UC.textDim, false, false, { marginTop = 2 })
        local panel = UI.Panel({
            flexGrow = 1, flexBasis = 0, flexShrink = 1, aspectRatio = 1,
            backgroundColor = CELL_BG, borderRadius = 12, borderWidth = 2, borderColor = CELL_EDGE,
            flexDirection = "column", alignItems = "center", justifyContent = "center",
            onClick = def and function(w, e)
                StopEvent(e)
                bag_.sel = id
                Audio.Play("click")
                RefreshBag()
            end or nil,
            children = def and { icon, nameL, count } or { icon, nameL },
        })
        gridChildren[#gridChildren + 1] = panel
        if def then cells[#cells + 1] = { panel = panel, icon = icon, count = count } end
    end
    bag_.cells = cells
    bag_.dIcon = Widgets.Icon({ kind = "wood", size = 46 })
    bag_.dName = Text("", 16, UC.text, true, false)
    bag_.dDesc = Text("", 13, UC.textDim, false, false, { whiteSpace = "normal", maxLines = 2 })
    bag_.useBtn = UI.Button({
        text = "食用", variant = "primary", width = 84, height = 36, fontSize = 15,
        onClick = function()
            local id = bag_.sel
            local ok, reason = State.UseItem(id)
            if ok then
                Audio.Play("pickup")
                local u = Config.Items[id].use
                Toast(string.format("解渴 +%d · 饱腹 +%d", u.water or 0, u.food or 0), "success")
            elseif reason == "full" then
                Toast(TX.full)
            else
                Toast(TX.empty)
            end
            RefreshBag()
        end,
    })
    local detail = UI.Panel({
        width = "100%", height = 92,
        backgroundColor = CELL_BG, borderRadius = 12, padding = 10,
        flexDirection = "row", alignItems = "center", gap = 10,
        children = {
            bag_.dIcon,
            UI.Panel({
                flexGrow = 1, flexShrink = 1, flexDirection = "column", gap = 4,
                children = { bag_.dName, bag_.dDesc },
            }),
            bag_.useBtn,
        },
    })
    local grid = Grid(gridChildren, 4, 8)
    MakePopup("bag", "背包", { grid, detail }, {
        onOpen = function()
            bag_.sel = bag_.sel or Config.ItemOrder[1]
            RefreshBag()
        end,
    })
end

-- ---------------------------------------------------------------------------
-- 建造（预览）
-- ---------------------------------------------------------------------------
local build_ = { cells = {}, sel = 1, costRows = {} }

local function RefreshBuild()
    local lv = State.data.level
    for i, b in ipairs(Config.Builds) do
        local c = build_.cells[i]
        c.lock:SetVisible(lv < b.level)
        c.panel:SetStyle({ borderColor = (build_.sel == i) and UC.cellSel or CELL_EDGE })
    end
    local b = Config.Builds[build_.sel]
    build_.dIcon:SetKind(b.icon)
    build_.dName:SetText(b.name)
    build_.dDesc:SetText(b.desc)
    for k = 1, 2 do
        local row = build_.costRows[k]
        local cost = b.cost[k]
        if cost then
            local have = State.Count(cost[1])
            row.panel:SetVisible(true)
            row.icon:SetKind(Config.Items[cost[1]].icon)
            row.label:SetText(have .. "/" .. cost[2])
            row.label:SetFontColor(have >= cost[2] and UC.good or UC.bad)
        else
            row.panel:SetVisible(false)
        end
    end
end

local function BuildBuild()
    local gridChildren = {}
    for i, b in ipairs(Config.Builds) do
        local lockLabel = Text("Lv." .. b.level, 12, UC.gold, true, true)
        local lock = UI.Panel({
            position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
            borderRadius = 12, backgroundColor = LOCK_BG,
            flexDirection = "column", alignItems = "center", justifyContent = "center", gap = 2,
            pointerEvents = "none",
            children = { Widgets.Icon({ kind = "lock", size = 22 }), lockLabel },
        })
        local panel = UI.Panel({
            flexGrow = 1, flexBasis = 0, flexShrink = 1, aspectRatio = 1,
            backgroundColor = CELL_BG, borderRadius = 12, borderWidth = 2, borderColor = CELL_EDGE,
            flexDirection = "column", alignItems = "center", justifyContent = "center", gap = 4,
            onClick = function(w, e)
                StopEvent(e)
                build_.sel = i
                Audio.Play("click")
                RefreshBuild()
            end,
            children = {
                Widgets.Icon({ kind = b.icon, size = 40 }),
                Text(b.name, 12, UC.text, true, false),
                lock,
            },
        })
        gridChildren[#gridChildren + 1] = panel
        build_.cells[i] = { panel = panel, lock = lock }
    end
    build_.dIcon = Widgets.Icon({ kind = "foundation", size = 44 })
    build_.dName = Text("", 16, UC.text, true, false)
    build_.dDesc = Text("", 12, UC.textDim, false, false)
    local costChildren = {}
    for k = 1, 2 do
        local icon = Widgets.Icon({ kind = "wood", size = 18 })
        local label = Text("0/0", 13, UC.good, true, false)
        local p = UI.Panel({ flexDirection = "row", alignItems = "center", gap = 3, children = { icon, label } })
        build_.costRows[k] = { panel = p, icon = icon, label = label }
        costChildren[#costChildren + 1] = p
    end
    local buildBtn = UI.Button({
        text = "建造", variant = "primary", width = 84, height = 36, fontSize = 15,
        onClick = function()
            local b = Config.Builds[build_.sel]
            if State.data.level < b.level then
                Toast(string.format(TX.needLevel, b.level), "warning")
            elseif not State.HasCost(b.cost) then
                Toast(TX.lack, "warning")
            else
                Toast(TX.buildWip)
            end
        end,
    })
    local detail = UI.Panel({
        width = "100%", height = 92,
        backgroundColor = CELL_BG, borderRadius = 12, padding = 10,
        flexDirection = "row", alignItems = "center", gap = 10,
        children = {
            build_.dIcon,
            UI.Panel({
                flexGrow = 1, flexShrink = 1, flexDirection = "column", gap = 3,
                children = {
                    build_.dName, build_.dDesc,
                    UI.Panel({ flexDirection = "row", alignItems = "center", gap = 10, children = costChildren }),
                },
            }),
            buildBtn,
        },
    })
    local grid = Grid(gridChildren, 3, 8)
    MakePopup("build", "建造", { grid, detail }, { onOpen = RefreshBuild })
end

-- ---------------------------------------------------------------------------
-- 设置 / 昏迷
-- ---------------------------------------------------------------------------
local function SettingRow(kind, label, key)
    return UI.Panel({
        width = "100%", height = 48,
        backgroundColor = CELL_BG, borderRadius = 12, paddingHorizontal = 12,
        flexDirection = "row", alignItems = "center", gap = 10,
        children = {
            Widgets.Icon({ kind = kind, size = 22 }),
            Text(label, 15, UC.text, true, false, { flexGrow = 1 }),
            UI.Toggle({
                checked = Prefs.data[key],
                onChange = function(_, checked)
                    Prefs.Set(key, checked)
                    Audio.ApplyPrefs()
                end,
            }),
        },
    })
end

local function BuildSettings()
    MakePopup("settings", "设置", {
        SettingRow("note", "音乐", "music"),
        SettingRow("speaker", "音效", "sfx"),
        Text(Config.VERSION, 12, UC.textDim, false, false, { textAlign = "center", width = "100%" }),
        UI.Panel({
            width = "100%", flexDirection = "row", justifyContent = "center",
            children = {
                UI.Button({ text = "确定", variant = "primary", width = "50%", height = 40, fontSize = 16, onClick = ClosePopup }),
            },
        }),
    })
end

local function BuildDeath()
    MakePopup("dead", TX.deadTitle, {
        Text(TX.deadDesc, 14, UC.textDim, false, false, { whiteSpace = "normal", textAlign = "center", width = "100%" }),
        UI.Panel({
            width = "100%", flexDirection = "row", justifyContent = "center",
            children = {
                UI.Button({
                    text = TX.revive, variant = "primary", width = "60%", height = 44, fontSize = 17,
                    onClick = function()
                        State.Revive()
                        ClosePopup()
                    end,
                }),
            },
        }),
    }, { noClose = true })
end

-- ---------------------------------------------------------------------------
-- HUD 主体
-- ---------------------------------------------------------------------------
local function BuildTopLeft()
    local avatarRing = UI.Panel({
        width = U.avatar, height = U.avatar, borderRadius = U.avatar / 2,
        backgroundColor = UC.panel, borderWidth = 3, borderColor = UC.gold,
        flexDirection = "column", alignItems = "center", justifyContent = "center",
        children = { UI.Avatar({ src = "image/avatar_heroine.png", size = U.avatar - 8, shape = "circle" }) },
    })
    lvLabel_ = Text("Lv.1", 10, DARK_TEXT, true, false)
    local lvBadge = UI.Panel({
        position = "absolute", bottom = -6, left = (U.avatar - 38) / 2,
        width = 38, height = 16, borderRadius = 8,
        backgroundColor = UC.gold, borderWidth = 1.5, borderColor = WHITE_EDGE,
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        children = { lvLabel_ },
    })
    avatarBox_ = UI.Panel({
        width = U.avatar, height = U.avatar, flexDirection = "column",
        children = { avatarRing, lvBadge },
    })
    local function StatRow(key, kind, c1, c2)
        local bar = Widgets.StatBar({ color = c1, color2 = c2, initial = 1 })
        bars_[key] = bar
        return UI.Panel({
            flexDirection = "row", alignItems = "center", gap = 5,
            children = { Widgets.Icon({ kind = kind, size = 14 }), bar },
        })
    end
    local plate = UI.Panel({
        backgroundColor = UC.panel, borderRadius = 12,
        paddingVertical = 6, paddingLeft = 7, paddingRight = 9,
        flexDirection = "column", gap = 5,
        children = {
            StatRow("hp", "heart", UC.hp, UC.hp2),
            StatRow("water", "drop", UC.water, UC.water2),
            StatRow("food", "food", UC.food, UC.food2),
        },
    })
    return UI.Panel({
        position = "absolute", top = U.edge, left = U.edge,
        flexDirection = "row", alignItems = "center", gap = 6,
        children = { avatarBox_, plate },
    })
end

local function BuildTopRight()
    local children = {}
    for _, id in ipairs(Config.HudResources) do
        local icon = Widgets.Icon({ kind = Config.Items[id].icon, size = 17 })
        local label = Text("0", 13, UC.text, true, true, { minWidth = 20 })
        resIcons_[id], resLabels_[id] = icon, label
        children[#children + 1] = UI.Panel({
            flexDirection = "row", alignItems = "center", gap = 3,
            children = { icon, label },
        })
    end
    local pill = UI.Panel({
        height = 32, borderRadius = 16,
        backgroundColor = UC.panel, borderWidth = 1, borderColor = UC.panelEdge,
        paddingHorizontal = 9,
        flexDirection = "row", alignItems = "center", gap = 8,
        onClick = function() OpenPopup("bag") end,
        children = children,
    })
    local gear = Widgets.RoundButton({ kind = "gear", size = 36, onClick = function() OpenPopup("settings") end })
    -- 资源栏独占一行（避免与左上头像块在窄屏上重叠），设置齿轮放在其下方右对齐
    return UI.Panel({
        position = "absolute", top = U.edge + U.capsuleReserve, right = U.edge,
        flexDirection = "column", alignItems = "flex-end", gap = 8,
        children = { pill, gear },
    })
end

local function BuildQuest()
    questTitle_ = Text("", 14, UC.gold, true, true)
    questDesc_ = Text("", 13, UC.text, false, true)
    questCheck_ = Widgets.Icon({ kind = "check", size = 18 })
    questCheck_:Hide()
    questPanel_ = UI.Panel({
        position = "absolute", top = U.edge + U.avatar + 14, left = U.edge,
        minWidth = 170,
        backgroundColor = UC.panel, borderRadius = 12, borderWidth = 1, borderColor = UC.panelEdge,
        paddingVertical = 8, paddingHorizontal = 10,
        flexDirection = "column", gap = 4,
        children = {
            UI.Panel({
                flexDirection = "row", alignItems = "center", gap = 5,
                children = { Widgets.Icon({ kind = "alert", size = 18 }), questTitle_ },
            }),
            UI.Panel({
                flexDirection = "row", alignItems = "center", gap = 5, paddingLeft = 3,
                children = { Widgets.Icon({ kind = "diamond", size = 12 }), questDesc_, questCheck_ },
            }),
        },
    })
    return questPanel_
end

local function BuildBottomRight()
    local bagCol, bag = ActionButton("bag", "背包", U.smallBtn, false, function() OpenPopup("bag") end)
    local buildCol, build = ActionButton("hammer", "建造", U.smallBtn, false, function() OpenPopup("build") end)
    local salCol, sal = ActionButton("hand", "打捞", U.bigBtn, true, function()
        Audio.Play("click", 0.5)
        local ok, reason = false, "far"
        if cb_.onSalvage then ok, reason = cb_.onSalvage() end
        if not ok and reason == "far" then Toast(TX.noTarget) end
    end)
    btnBag_, btnBuild_, btnSalvage_ = bag, build, sal
    return UI.Panel({
        position = "absolute", right = U.edge + 2, bottom = U.edge + 14,
        flexDirection = "row", alignItems = "flex-end", gap = 10,
        children = {
            UI.Panel({ flexDirection = "column", alignItems = "center", gap = 8, marginBottom = 6, children = { buildCol, bagCol } }),
            salCol,
        },
    })
end

-- ---------------------------------------------------------------------------
-- 标题页
-- ---------------------------------------------------------------------------
local function BuildTitle()
    local startBtn = UI.Button({
        text = TX.start, variant = "primary",
        width = "58%", height = 52, fontSize = 20, borderRadius = 26,
        onClick = function()
            if not titleOpen_ then return end
            titleOpen_ = false
            Audio.Play("click")
            Audio.StartBgm()
            State.playing = true
            if joy_ then joy_:SetInputEnabled(openPopup_ == nil) end
            local ok = pcall(function()
                title_:Animate({
                    keyframes = { [0] = { opacity = 1 }, [1] = { opacity = 0 } },
                    duration = 0.35,
                    fillMode = "forwards",
                    onComplete = function() title_:Hide() end,
                })
            end)
            if not ok then title_:Hide() end
            print("[Hud] start drifting")
        end,
    })
    title_ = UI.Panel({
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        backgroundColor = TITLE_BG,
        flexDirection = "column", alignItems = "center",
        children = {
            UI.Panel({
                width = "100%", height = "58%",
                backgroundImage = "image/title_keyart.jpg", backgroundFit = "cover",
                flexDirection = "column", justifyContent = "flex-end",
                children = {
                    UI.Panel({
                        width = "100%", height = 140,
                        backgroundGradient = { type = "linear", direction = "to-bottom", from = TITLE_BG0, to = TITLE_BG },
                    }),
                },
            }),
            UI.Panel({
                width = "100%", flexGrow = 1, flexShrink = 1,
                flexDirection = "column", alignItems = "center", justifyContent = "center", gap = 12,
                paddingBottom = 28,
                children = {
                    Text(TX.titleName, 46, UC.text, true, false, { textStroke = { width = 4, color = LOGO_STROKE } }),
                    Text(TX.titleSub, 15, UC.textDim, false, false),
                    UI.Panel({ height = 18 }),
                    startBtn,
                    Text(Config.VERSION, 11, UC.textDim, false, false, { marginTop = 8 }),
                },
            }),
        },
    })
    return title_
end

-- ---------------------------------------------------------------------------
-- 事件 → 界面
-- ---------------------------------------------------------------------------
local function RefreshRes(id)
    local l = resLabels_[id]
    if l then l:SetText(tostring(State.Count(id))) end
end

local function RefreshQuest()
    local q = Config.Quests[State.data.quest]
    if not q then return end
    questTitle_:SetText(q.title)
    questText_ = State.QuestText()
    questDesc_:SetText(questText_)
end

local function OnFlyArrive(id)
    RefreshRes(id)
    Bounce(resIcons_[id] or btnBag_, 1.3)
    Audio.Play("pickup", 0.6)
end

local function FlyTarget(id)
    local w = resIcons_[id] or btnBag_
    local l = w:GetAbsoluteLayout()
    return l.x + l.w * 0.5, l.y + l.h * 0.5
end

function Hud.OnSalvaged(debrisType, sx, sy)
    suppressInv_ = true
    local loot = State.OnSalvaged(debrisType)
    suppressInv_ = false
    for i, l in ipairs(loot) do
        local id, n = l[1], l[2]
        local def = Config.Items[id]
        local tx, ty = FlyTarget(id)
        fx_:SpawnFly(def.icon, sx, sy, tx, ty, (i - 1) * 0.12, OnFlyArrive, id)
        fx_:SpawnText("+" .. n .. " " .. def.name, sx, sy - 18 - (i - 1) * 24, UC.gold, 17)
    end
end

local function Subscribe()
    State.On("inv", function(id, delta)
        if not suppressInv_ then RefreshRes(id) end
        if openPopup_ == popups_.bag then RefreshBag() end
    end)
    State.On("level", function(lv)
        lvLabel_:SetText("Lv." .. lv)
        Bounce(avatarBox_, 1.15)
        Toast(TX.levelUp .. " Lv." .. lv, "success")
    end)
    State.On("quest", function()
        RefreshQuest()
    end)
    State.On("questDone", function()
        questCheck_:Show()
        Bounce(questPanel_, 1.08)
        Audio.Play("quest")
        Toast(TX.questDone, "success")
        questTimer_ = 1.3
    end)
    State.On("dead", function()
        OpenPopup("dead")
    end)
end

-- ---------------------------------------------------------------------------
-- 初始化
-- ---------------------------------------------------------------------------
function Hud.Init(cb, worldView)
    cb_ = cb or {}
    print("[Hud] Init")
    pcall(function()
        UI.Theme.SetTheme(UI.Theme.ExtendTheme(UI.Theme.GetTheme(), { colors = Config.ThemeColors }))
    end)
    BuildBag()
    BuildBuild()
    BuildSettings()
    BuildDeath()
    joy_ = Widgets.Joystick({
        position = "absolute", left = 0, bottom = 0, width = "54%", height = "40%",
    })
    joy_:SetInputEnabled(false)
    fx_ = Widgets.FxLayer({})
    -- SafeAreaView 负责刘海/底部手势区内边距；HUD 元素绝对定位在内层无 padding 的容器里，
    -- 这样 top/left/right/bottom 一律相对“安全区”计算，不依赖 Yoga 对绝对定位 + padding 的处理细节
    local inner = UI.Panel({
        flexGrow = 1,
        pointerEvents = "box-none",
        flexDirection = "column",
        children = { joy_, BuildTopLeft(), BuildTopRight(), BuildQuest(), BuildBottomRight() },
    })
    local hud = UI.SafeAreaView({
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        pointerEvents = "box-none",
        flexDirection = "column",
        children = { inner },
    })
    local children = {}
    if worldView then children[#children + 1] = worldView end
    children[#children + 1] = hud
    children[#children + 1] = fx_
    for _, name in ipairs({ "bag", "build", "settings", "dead" }) do
        children[#children + 1] = popups_[name].overlay
    end
    children[#children + 1] = BuildTitle()
    root_ = UI.Panel({
        width = "100%", height = "100%",
        flexDirection = "column",
        children = children,
    })
    UI.SetRoot(root_)
    Subscribe()
    for _, id in ipairs(Config.HudResources) do RefreshRes(id) end
    RefreshQuest()
    print("[Hud] Init done")
end

-- ---------------------------------------------------------------------------
-- 每帧
-- ---------------------------------------------------------------------------
function Hud.IsBlocking()
    return titleOpen_ or openPopup_ ~= nil
end

function Hud.SetSalvageReady(on)
    if btnSalvage_ then btnSalvage_:SetGlow(on) end
end

local function KeyDown(k)
    return k ~= nil and input:GetKeyDown(k)
end

local function KeyPress(k)
    return k ~= nil and input:GetKeyPress(k)
end

function Hud.GetMove()
    if Hud.IsBlocking() then return 0, 0 end
    local mx, my = 0, 0
    if joy_ then
        local vx, vy = joy_:GetVector()
        mx, my = vx, -vy
    end
    if input then
        local kx, ky = 0, 0
        if KeyDown(KEY_D) or KeyDown(KEY_RIGHT) then kx = kx + 1 end
        if KeyDown(KEY_A) or KeyDown(KEY_LEFT) then kx = kx - 1 end
        if KeyDown(KEY_W) or KeyDown(KEY_UP) then ky = ky + 1 end
        if KeyDown(KEY_S) or KeyDown(KEY_DOWN) then ky = ky - 1 end
        if kx ~= 0 or ky ~= 0 then
            local len = math.sqrt(kx * kx + ky * ky)
            mx, my = kx / len, ky / len
        end
    end
    return mx, my
end

local function HandleKeys()
    if not input then return end
    if KeyPress(KEY_ESCAPE) and openPopup_ and openPopup_.name ~= "dead" then ClosePopup() return end
    if titleOpen_ then
        return
    end
    if openPopup_ == nil and (KeyPress(KEY_SPACE) or KeyPress(KEY_E)) and cb_.onSalvage then
        local ok, reason = cb_.onSalvage()
        if not ok and reason == "far" then Toast(TX.noTarget) end
    end
    if KeyPress(KEY_B) then
        if openPopup_ == popups_.bag then ClosePopup() elseif openPopup_ == nil then OpenPopup("bag") end
    end
end

function Hud.Update(dt)
    clock_ = clock_ + dt
    HandleKeys()
    local d = State.data
    local max = Config.Survival.max
    bars_.hp:SetValue(d.hp / max)
    bars_.water:SetValue(d.water / max)
    bars_.food:SetValue(d.food / max)
    for _, b in pairs(bars_) do b:Step(dt) end
    joy_:Step(dt)
    btnSalvage_:Step(dt)
    btnBag_:Step(dt)
    btnBuild_:Step(dt)
    fx_:Step(dt)
    -- “驶向小岛”的距离实时变化：只在文本变化时刷新
    local q = Config.Quests[d.quest]
    if q and q.type == "reach" and not d.questFinished then
        local s = State.QuestText()
        if s ~= questText_ then
            questText_ = s
            questDesc_:SetText(s)
        end
    end
    if questTimer_ > 0 then
        questTimer_ = questTimer_ - dt
        if questTimer_ <= 0 then
            questCheck_:Hide()
            State.NextQuest()
        end
    end
end

return Hud
