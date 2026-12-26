-- ============================================================================
-- Game/Hud.lua · 美化后像素航海暖木风 HUD、弹窗、摇杆、标题页
-- 严格遵守 minigame-ui-spec：
--   · 所有控件在 Hud.Init 一次性创建，回调内零 ClearChildren / Destroy / SetRoot
--   · 主从网格格内 0 行文字，仅大图 + 角标，固定 4×3 分页，0px 高度跳变
--   · 全部弹窗复用 panel_bamboo + ribbon_title + close_btn，位于 FxLayer 之上
--   · SafeAreaView { nativeMenuInset = false }，右上角局部避让 capsuleReserve
-- ============================================================================

local UI = require("urhox-libs/UI")
local Config = require("Game/Config")
local State = require("Game/State")
local World = require("Game/World")
local WorldRender = require("Game/WorldRender")
local Widgets = require("Game/Widgets")
local UIKit = require("Game/UIKit")
local Audio = require("Game/Audio")
local Prefs = require("Game/Prefs")
local Build = require("Game/Build")
local Craft = require("Game/Craft")
local Fishing = require("Game/Fishing")
local Facilities = require("Game/Facilities")
local Exhibits = require("Game/Exhibits")
local ExhibitUI = require("Game/ExhibitUI")
local DayNight = require("Game/DayNight")
local Shark = require("Game/Shark")
local Island = require("Game/Island")
local Palm = require("Game/PalmExpedition")
local FindFX = require("Game/FindFX")
local PalmUI = require("Game/PalmUI")
local Dive = require("Game/Dive")
local Save = require("Game/Save")
local UpdateNotes = require("Game/UpdateNotes")
local AdService = require("Game/AdService")
local AdminAccess = require("Game/AdminAccess")
local DevConsole = require("Game/DevConsole")
local CardReveal = require("Game/CardReveal")

local Hud = {Arms=require("Game/Arsenal"), ArmsUI=require("Game/ArsenalUI"), Events=require("Game/Encounters"), Vintage=require("Game/Vintage"), VintageUI=require("Game/VintageUI")}

local UC = Config.UIColor
local U = Config.UI
local TX = Config.Text

local cb_ = {}
local root_, fx_, joy_
local bars_ = {}
local resLabels_, resIcons_ = {}, {}
local lvLabel_, avatarBox_, dayLabel_, questPanel_, questTitle_, questDesc_, questCheck_
local btnMain_, btnMainLbl_, interactCol_, btnInteract_, btnInteractLbl_, btnBag_, btnBuild_, btnFish_, btnGear_, btnMap_, btnAdmin_
local bagCol_, buildCol_, fishCol_, leftActionCol_
local guideBar_, guideLbl_
local deckCol_, deckBtns_ = nil, {}
local diveBar_, diveOxBar_, diveOxLbl_, diveInfoLbl_
local statusBadgeBox_, statusRow1_, statusRow2_, statusBadgeSlots_, questWrap_, lastStatusSig_ = nil, nil, nil, {}, nil, ""
local buildBar_, buildBarLbl_
local fishUI_ = { bar = nil, title = nil, pullBtn = nil, lastState = "idle" }
local toast_ = { wrap = nil, pill = nil, bg = nil, icon = nil, lbl = nil, timer = 0, dur = 2.0, baseTop = 236 }
local cardReveal_ = nil
local popups_ = {}
local openPopup_ = nil
local title_, titleStartBtn_, titleGearBtn_
local titleOpen_ = true
local questTimer_ = 0
local clock_ = 0
local lastToast_, lastToastT_ = "", -10
local suppressInv_ = false
local questText_ = ""
local dayText_ = ""
local mainActionKind_, mainActionText_ = "salvage", "打捞"
local interactKind_, interactText_ = nil, nil
local activeFac_ = nil

local TITLE_BG  = { 10, 56, 108, 210 }
local TITLE_BG0 = { 10, 56, 108, 0 }
local LOGO_STROKE = { 58, 34, 18, 255 }

-- ---------------------------------------------------------------------------
-- 通用小工具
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

function toast_.computeTop()
    if openPopup_ == popups_.facility then return 236 end
    if openPopup_ ~= nil then return 48 end
    if World.mode == "dive" then return 152 end
    if World.OnPalm() then return 258 end
    if statusBadgeBox_ and statusBadgeBox_:IsVisible() then return 316 end
    if guideBar_ and guideBar_:IsVisible() then return 236 end
    return 192
end

function toast_.build()
    toast_.bg = UIKit.NineSlice({ preset = "hud_pill" })
    toast_.icon = Widgets.Icon({ kind = "compass", size = 16 })
    toast_.lbl = Text("", 12, UC.text, true, true, { height = 20, overflow = "hidden", whiteSpace = "nowrap" })
    toast_.pill = UI.Panel({
        id = "gameToastPill",
        height = 40,
        minWidth = 164,
        maxWidth = 344,
        paddingHorizontal = 24,
        flexDirection = "row",
        alignItems = "center",
        justifyContent = "center",
        gap = 7,
        pointerEvents = "none",
        children = { toast_.bg, toast_.icon, toast_.lbl },
    })
    toast_.wrap = UI.Panel({
        id = "gameToastBanner",
        position = "absolute",
        left = 0, top = 236, width = "100%",
        zIndex = 165,
        flexDirection = "row",
        justifyContent = "center",
        pointerEvents = "none",
        children = { toast_.pill },
    })
    toast_.wrap:Hide()
    return toast_.wrap
end

local function Toast(msg, variant)
    msg = tostring(msg or "")
    if msg == "" then return end
    if msg == lastToast_ and clock_ - lastToastT_ < 0.8 then return end
    lastToast_, lastToastT_ = msg, clock_
    -- 仅记录无头单测统计（严禁再调引擎自带深灰 UI.Toast.Show 横幅）
    if UI.log and UI.log.toasts then
        UI.log.toasts[#UI.log.toasts + 1] = msg
    end
    if not toast_.wrap then return end
    variant = variant or "info"
    local icon = (variant == "success" and "check")
        or ((variant == "warning" or variant == "error") and "alert")
        or "compass"
    local preset = (variant == "warning" or variant == "error") and "btn_red" or "hud_pill"
    if toast_.bg and toast_.bg.SetPreset then toast_.bg:SetPreset(preset) end
    if toast_.icon and toast_.icon.SetKind then toast_.icon:SetKind(icon) end
    toast_.lbl:SetText(msg)
    toast_.baseTop = toast_.computeTop()
    toast_.timer = 0
    toast_.dur = 2.0
    toast_.wrap:SetStyle({ top = toast_.baseTop - 8, opacity = 0.01 })
    toast_.wrap:Show()
end
Hud.Toast = Toast

UIKit.onDisabledClick = function(reason)
    Audio.Play("deny")
    Toast(reason or "当前条件不足", "warning")
end

function toast_.missingCost(cost)
    if not cost then return "材料不足" end
    local miss = {}
    for _, c in ipairs(cost) do
        local have = State.Count(c[1])
        if have < c[2] then
            local nm = (Config.Items[c[1]] and Config.Items[c[1]].name) or c[1]
            miss[#miss + 1] = string.format("%s不足(%d/%d)", nm, have, c[2])
            if #miss >= 2 then break end
        end
    end
    if #miss == 0 then return "材料不足" end
    return table.concat(miss, "、")
end

function toast_.formatCostHave(cost)
    if not cost then return "" end
    local parts = {}
    for _, c in ipairs(cost) do
        local nm = (Config.Items[c[1]] and Config.Items[c[1]].name) or c[1]
        parts[#parts + 1] = string.format("%s%d/%d", nm, State.Count(c[1]), c[2])
    end
    return table.concat(parts, " · ")
end

function Hud._GetToastWidget()
    return toast_.wrap
end

function Hud._GetFxLayer()
    return fx_
end

toast_.alert = {
    prevHp = 100,
    prev = {},
    cd = {},
    hbAt = 0,
    lastPreset = "hud_pill",
}

function toast_.resetAlerts()
    toast_.alert.prevHp = (State.data and State.data.hp) or 100
    toast_.alert.prev = {}
    toast_.alert.cd = {}
    toast_.alert.hbAt = 0
    toast_.alert.lastPreset = "hud_pill"
    if toast_.statusBarBg and toast_.statusBarBg.SetPreset then
        toast_.statusBarBg:SetPreset("hud_pill")
    end
    if fx_ and fx_.SetDanger then fx_:SetDanger(0, "hp") end
end

function Hud.ShowCardReveal(info)
    if cardReveal_ then cardReveal_:Push(info) end
end

function Hud.CloseCardReveal()
    if cardReveal_ then cardReveal_:Clear() end
end

function toast_.showRelicReveal(relicId, sourceLabel, isNew)
    local def = Config.Items[relicId]
    if not def or not cardReveal_ then return end
    local rar = def.rarity or 3
    local tier = math.min(4, math.max(1, rar - 1))
    local rgb = (rar >= 5 and { 255, 198, 72 })
        or ((rar == 4) and { 186, 124, 255 })
        or ((rar == 3) and { 82, 206, 255 })
        or { 88, 224, 158 }
    local ribbon = (rar >= 5 and "传说遗珍") or ((rar == 4) and "史诗奇物") or "航海珍品"
    if isNew then ribbon = ribbon .. "·新" end
    cardReveal_:Push({
        tier = tier,
        stars = math.min(5, math.max(2, rar)),
        ribbon = ribbon,
        name = def.name,
        note = string.format("估值 %d 金 · %s", def.sell or 0, sourceLabel or "探索"),
        iconKind = def.icon or relicId,
        rgb = rgb,
    })
end

function toast_.showFishReveal(caught, isNew)
    if not caught or not cardReveal_ then return end
    local fTier = Fishing.GetRarityTier(caught)
    local tier = math.min(4, math.max(2, fTier))
    local rgb = (fTier >= 4 and { 255, 202, 76 })
        or ((fTier == 3) and { 182, 128, 255 })
        or { 78, 214, 178 }
    cardReveal_:Push({
        tier = tier,
        stars = math.min(5, fTier + 1),
        ribbon = isNew and "图鉴新获" or "稀有海获",
        name = caught.name,
        note = string.format("售价 %d 金 · +%d 经验", caught.sell or 0, caught.xp or 18),
        iconKind = caught.id,
        rgb = rgb,
    })
end

function toast_.handleGather(ok, loot, node, relicId, isNewRelic, isEmpty)
    if not ok then
        if World.OnPalm() and loot ~= "far" and loot ~= "taken" then Toast(loot, "warning"); return end
        Toast("附近没有可采集资源")
        return
    end
    if World.OnPalm() and node then
        Palm.contact(node)
        if loot and loot[1] and not relicId then
            FindFX.show(loot,Palm.map.nodes[node.id],nil,Hud.ShowCardReveal)
            return
        end
    end
    if node and node.kind == "clue" then
        if not World.OnPalm() then WorldRender.SpawnMudBurst(node.x, node.y, 1.3) end
        if isEmpty then
            Audio.Play("dig")
            Toast("挖开个空沙坑，换处试试", "info")
        elseif relicId then
            Audio.Play("bigwin")
            if not World.OnPalm() then WorldRender.SpawnPillar(node.x, node.y, 4) end
            toast_.showRelicReveal(relicId, "赶海挖沙", isNewRelic)
        elseif loot and loot[1] then
            Audio.Play("shell_pop")
            local nm = Config.Items[loot[1][1]] and Config.Items[loot[1][1]].name or "海货"
            Toast("挖出 " .. nm .. "×" .. (loot[1][2] or 1), "success")
        end
        return
    end
    if loot and loot[1] then
        Audio.Play("harvest")
        Toast("采集 " .. Config.Items[loot[1][1]].name, "success")
    end
end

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

function toast_.fireAlert(key, msg, cdSec, sfx, flash)
    local al = toast_.alert
    if clock_ < (al.cd[key] or 0) then return false end
    al.cd[key] = clock_ + (cdSec or 40)
    Toast(msg, "warning")
    if sfx then Audio.Play(sfx) end
    if flash and fx_ and fx_.FlashDamage then fx_:FlashDamage(flash) end
    if avatarBox_ then Bounce(avatarBox_, (flash and flash >= 0.9) and 1.24 or 1.16) end
    return true
end

local function StopEvent(e)
    if e and e.StopPropagation then e:StopPropagation() end
end

local function RefreshUpdateDots()
    local unread = UpdateNotes.HasUnread(Prefs.data.seenUpdateNoteId)
    if btnGear_ and btnGear_.SetRedDot then btnGear_:SetRedDot(unread) end
    if titleGearBtn_ and titleGearBtn_.SetRedDot then titleGearBtn_:SetRedDot(unread) end
    if popups_.settings and popups_.settings.noteBtn and popups_.settings.noteBtn.SetRedDot then
        popups_.settings.noteBtn:SetRedDot(unread)
    end
end

-- ---------------------------------------------------------------------------
-- 弹窗框架：竹木羊皮卷外框 + 木牌标题 + 红木×关闭
-- ---------------------------------------------------------------------------
local function ClosePopup()
    if not openPopup_ then return end
    openPopup_.overlay:Hide()
    if openPopup_.onClose then openPopup_.onClose() end
    openPopup_ = nil
    if joy_ then joy_:SetInputEnabled(not titleOpen_) end
end

local function OpenPopup(name)
    if name == "devConsole" and not AdminAccess.IsAdmin() then return end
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
        if p.card.StopAnimation then p.card:StopAnimation() end
        p.card:SetStyle({ scale = 1, opacity = 1 })
        p.card:Animate({
            keyframes = { [0] = { scale = 0.92, opacity = 0 }, [1] = { scale = 1, opacity = 1 } },
            duration = 0.18,
            easing = "easeOutBack",
        })
    end)
end
Hud.OpenPopup = OpenPopup
Hud.ClosePopup = ClosePopup

local function MakePopup(name, titleText, body, opts)
    opts = opts or {}
    local titleLbl = Text(titleText, 18, UC.text, true, true, { textAlign = "center", pointerEvents = "none" })
    local ribbon = UI.Panel({
        width = 180, height = 38, flexShrink = 0,
        alignSelf = "center",
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        children = { UIKit.NineSlice({ preset = "ribbon_title" }), titleLbl },
    })
    local closeBtn = UI.Panel({
        position = "absolute", top = 8, right = 8,
        width = 34, height = 34,
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        onClick = function(_, e)
            StopEvent(e)
            Audio.Play("click")
            ClosePopup()
        end,
        children = { UIKit.NineSlice({ preset = "close_btn", fit = true }) },
    })
    local children = {
        UIKit.NineSlice({ preset = "panel_bamboo" }),
        ribbon,
    }
    if opts.venue then children = {} end
    for _, c in ipairs(body) do children[#children + 1] = c end
    if not opts.noClose then children[#children + 1] = closeBtn end

    local card = UI.Panel({
        width = opts.width or U.popupWidth, maxWidth = opts.venue and 720 or 480,
        height = opts.height,
        paddingHorizontal = opts.paddingHorizontal or 22, paddingTop = opts.paddingTop or 18, paddingBottom = opts.paddingBottom or 20,
        flexDirection = "column", alignItems = "stretch", gap = opts.gap or 8,
        onClick = function(_, e) StopEvent(e) end,
        children = children,
    })
    local overlay = UI.Panel({
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        zIndex = 100, backgroundColor = opts.overlayColor or UC.overlay,
        paddingBottom = opts.overlayPaddingBottom,
        flexDirection = "column", alignItems = "center", justifyContent = opts.justifyContent or "center",
        onClick = function()
            if not opts.noClose then ClosePopup() end
        end,
        children = { card },
    })
    overlay:Hide()
    local p = {
        name = name, overlay = overlay, card = card,
        titleLbl = titleLbl, onOpen = opts.onOpen, onClose = opts.onClose, close = ClosePopup,
    }
    popups_[name] = p
    return p
end

-- ---------------------------------------------------------------------------
-- 通用纯图网格生成器（格内 0 行文字说明，仅大图 + 可选角标数字/锁）
-- ---------------------------------------------------------------------------
local function MakePureGrid(cols, rows, onCellClick)
    local cells = {}
    local rowPanels = {}
    local total = cols * rows
    for r = 1, rows do
        local rowKids = {}
        for c = 1, cols do
            local idx = (r - 1) * cols + c
            local bg = UIKit.NineSlice({ preset = "cell" })
            local icon = Widgets.Icon({ kind = "wood", size = 52 })
            local count = Text("", 12, UC.text, true, true, { position = "absolute", right = 5, bottom = 3 })
            local lock = Widgets.Icon({ kind = "lock", size = 18, visible = false })
            local lockWrap = UI.Panel({
                position = "absolute", right = 4, top = 4, width = 18, height = 18,
                pointerEvents = "none", visible = false,
                children = { lock },
            })
            local panel = UI.Panel({
                flexGrow = 1, flexBasis = 0, flexShrink = 1, aspectRatio = 1,
                flexDirection = "column", alignItems = "center", justifyContent = "center",
                onClick = function(_, e)
                    StopEvent(e)
                    if onCellClick then onCellClick(idx) end
                end,
                children = { bg, icon, count, lockWrap },
            })
            cells[idx] = { panel = panel, bg = bg, icon = icon, count = count, lockWrap = lockWrap, active = false }
            rowKids[#rowKids + 1] = panel
        end
        rowPanels[#rowPanels + 1] = UI.Panel({
            width = "100%", flexShrink = 0,
            flexDirection = "row", gap = 6, children = rowKids,
        })
    end
    local container = UI.Panel({
        width = "100%", flexShrink = 0,
        flexDirection = "column", gap = 6, children = rowPanels,
    })
    return container, cells, total
end

-- ---------------------------------------------------------------------------
-- 1. 背包：仅负责存储与直接使用（主从 4×3 纯图网格，0px 跳变）
-- ---------------------------------------------------------------------------
local BAG_CATS = { "food", "equip", "mat", "tool", "seed" }
local BAG_TAB_NAMES = { "食物", "装备", "材料", "工具", "种子" }
local bag_ = { catIdx = 1, page = 1, selIdx = 1, entries = {}, cells = {}, pageSize = 12, dropConfirmId = nil, dropConfirmAt = 0 }

local function CollectBagEntries()
    local cat = BAG_CATS[bag_.catIdx]
    local list = {}
    for _, id in ipairs(Config.ItemOrder) do
        local def = Config.Items[id]
        if def and def.cat == cat then
            list[#list + 1] = { kind = "item", id = id, def = def, count = State.Count(id) }
        end
    end
    table.sort(list, function(a, b)
        if (a.count > 0) ~= (b.count > 0) then return a.count > 0 end
        return a.id < b.id
    end)
    bag_.entries = list
end

local function RefreshBag()
    CollectBagEntries()
    local totalPages = math.max(1, math.ceil(#bag_.entries / bag_.pageSize))
    if bag_.page > totalPages then bag_.page = totalPages end
    local offset = (bag_.page - 1) * bag_.pageSize
    if bag_.selIdx > #bag_.entries then bag_.selIdx = math.max(1, #bag_.entries) end
    if bag_.selIdx <= offset or bag_.selIdx > offset + bag_.pageSize then
        bag_.selIdx = math.min(#bag_.entries, offset + 1)
    end

    local ovCount = #(State.data.overflow or {})
    if ovCount > 0 then
        bag_.capLbl:SetText(string.format("容量 %d/%d · 溢%d", State.UsedSlots(), State.Capacity(), ovCount))
    else
        bag_.capLbl:SetText(string.format("容量 %d/%d", State.UsedSlots(), State.Capacity()))
    end
    if bag_.claimBtn then
        bag_.claimBtn:SetVisible(ovCount > 0)
    end
    bag_.pageBar:SetPage(bag_.page, totalPages)

    for i = 1, bag_.pageSize do
        local c = bag_.cells[i]
        local ent = bag_.entries[offset + i]
        if ent then
            c.active = true
            c.icon:SetVisible(true)
            local sel = (offset + i) == bag_.selIdx
            c.bg:SetPreset(sel and "cell_sel" or "cell")
            c.bg:SetSliceAlpha(1)
            c.icon:SetKind(ent.def.icon)
            c.icon:SetIconAlpha(ent.count > 0 and 1 or 0.32)
            c.count:SetText(ent.count > 0 and tostring(ent.count) or "")
            c.lockWrap:SetVisible(false)
        else
            c.active = false
            c.bg:SetPreset("cell")
            c.bg:SetSliceAlpha(0.35)
            c.icon:SetVisible(false)
            c.count:SetText("")
            c.lockWrap:SetVisible(false)
        end
    end

    local cur = bag_.entries[bag_.selIdx]
    if cur then
        if bag_.dropConfirmId ~= cur.id then bag_.dropConfirmId = nil end
        bag_.dIcon:SetKind(cur.def.icon)
        bag_.dName:SetText(cur.def.name .. " ×" .. cur.count)
        bag_.dDesc:SetText(cur.def.desc)
        if cur.def.slot then
            bag_.actBtn:SetVisible(true)
            bag_.actBtn:SetText("穿戴")
            bag_.actBtn:SetDisabled(cur.count <= 0, "物品数量不足")
        elseif cur.def.use and cur.def.use.action == "telescope" then
            bag_.actBtn:SetVisible(true)
            bag_.actBtn:SetText("观测")
            bag_.actBtn:SetDisabled(cur.count <= 0, "物品数量不足")
        elseif cur.def.use and cur.def.use.action == "message_note" then
            bag_.actBtn:SetVisible(true)
            bag_.actBtn:SetText("拆信")
            bag_.actBtn:SetDisabled(cur.count <= 0, "物品数量不足")
        elseif cur.def.use then
            bag_.actBtn:SetVisible(true)
            bag_.actBtn:SetText("使用")
            bag_.actBtn:SetDisabled(cur.count <= 0, "物品数量不足")
        elseif cur.def.scoopable then
            bag_.actBtn:SetVisible(true)
            bag_.actBtn:SetText("舀水")
            bag_.actBtn:SetDisabled(cur.count <= 0, "物品数量不足")
        else
            bag_.actBtn:SetVisible(false)
        end
        if bag_.dropBtn then
            local canDrop = cur.count > 0 and cur.id ~= "coin"
            bag_.dropBtn:SetVisible(canDrop)
            bag_.dropBtn:SetText((bag_.dropConfirmId == cur.id) and "确认丢" or "丢弃")
        end
    else
        bag_.dropConfirmId = nil
        bag_.dName:SetText("暂无物品")
        bag_.dDesc:SetText("打捞漂流物收集更多物资")
        bag_.actBtn:SetVisible(false)
        if bag_.dropBtn then bag_.dropBtn:SetVisible(false) end
    end
end

local function BuildBag()
    bag_.tabBar = UIKit.TabBar(BAG_TAB_NAMES, function(idx)
        bag_.catIdx = idx
        bag_.page = 1
        bag_.selIdx = 1
        bag_.dropConfirmId = nil
        bag_.tabBar:SetActive(idx)
        Audio.Play("click")
        RefreshBag()
    end, 38)

    bag_.capLbl = Text("容量 0/18", 13, UC.inkDim, true, false, { flexGrow = 1, flexBasis = 0, textAlign = "right", height = 22, overflow = "hidden" })
    bag_.claimBtn = UIKit.Button({
        text = "收溢", variant = "gold", width = 56, height = 28, fontSize = 12, paddingHorizontal = 4, visible = false,
        onClick = function()
            local moved = 0
            for idx = #(State.data.overflow or {}), 1, -1 do
                if State.ClaimOverflow(idx) then moved = moved + 1 end
            end
            if moved > 0 then
                Audio.Play("pickup")
                Toast("已取回 " .. moved .. " 格暂存物资", "success")
            else
                Toast("背包仍满，请清理或建箱", "warning")
            end
            RefreshBag()
        end,
    })
    local capRow = UI.Panel({
        width = "100%", height = 30, flexShrink = 0,
        flexDirection = "row", alignItems = "center", justifyContent = "flex-end", gap = 6,
        children = { UIKit.Button({id="bagWeapons",text="武库",variant="wood",width=68,height=28,fontSize=13,onClick=function() Hud.ArmsUI.open(nil) end}),bag_.capLbl, bag_.claimBtn },
    })

    local gridPanel, cells = MakePureGrid(4, 3, function(slotIdx)
        local realIdx = (bag_.page - 1) * bag_.pageSize + slotIdx
        if bag_.entries[realIdx] then
            bag_.selIdx = realIdx
            Audio.Play("click")
            RefreshBag()
        end
    end)
    bag_.cells = cells

    bag_.pageBar = UIKit.PageBar(
        function() if bag_.page > 1 then bag_.page = bag_.page - 1; Audio.Play("click"); RefreshBag() end end,
        function()
            local tp = math.max(1, math.ceil(#bag_.entries / bag_.pageSize))
            if bag_.page < tp then bag_.page = bag_.page + 1; Audio.Play("click"); RefreshBag() end
        end
    )

    bag_.dIcon = Widgets.Icon({ kind = "wood", size = 62 })
    bag_.dName = Text("", 15, UC.ink, true, false, { flexGrow = 1, flexBasis = 0, minWidth = 0, height = 24, overflow = "hidden" })
    bag_.dDesc = Text("", 14, UC.inkDim, false, false, { width = "100%", minHeight = 20, whiteSpace = "normal", lineHeight = 1.28 })
    bag_.dropBtn = UIKit.Button({
        text = "丢弃", variant = "red", width = 58, height = 36, fontSize = 13, paddingHorizontal = 4, visible = false,
        onClick = function()
            local cur = bag_.entries[bag_.selIdx]
            if not cur then return end
            if bag_.dropConfirmId ~= cur.id then
                bag_.dropConfirmId = cur.id
                Toast("再点确认丢弃 1 个")
                RefreshBag()
                return
            end
            bag_.dropConfirmId = nil
            local ok, reason = State.DiscardItem(cur.id, 1)
            if ok then
                Audio.Play("click")
                Toast("已清理 " .. cur.def.name)
            elseif reason == "keep_hook" then
                Audio.Play("deny")
                Toast("唯一抓钩不可丢弃", "warning")
            end
            RefreshBag()
        end,
    })
    bag_.actBtn = UIKit.Button({
        text = "使用", variant = "gold", width = 62, height = 36, fontSize = 13, paddingHorizontal = 4,
        onClick = function()
            local cur = bag_.entries[bag_.selIdx]
            if not cur then return end
            if cur.def.slot or cur.def.use then
                local ok, reason = State.UseItem(cur.id)
                if ok then
                    Audio.Play("pickup")
                    if cur.def.slot then
                        Toast("已穿戴 " .. cur.def.name, "success")
                    elseif reason == "telescope" or reason == "message_note" then
                        ClosePopup()
                    else
                        WorldRender.TriggerHealVfx()
                        local u = cur.def.use
                        if (u.sick or 0) < 0 then
                            Toast("饮茶舒缓，状态回稳", "success")
                        else
                            Toast(string.format("水+%d 饱+%d", u.water or 0, u.food or 0), "success")
                        end
                    end
                elseif reason == "full" then
                    Toast(TX.full)
                else
                    Toast(TX.empty)
                end
            elseif cur.def.scoopable then
                if Facilities.ScoopSeawater() then
                    Audio.Play("splash")
                    Toast("舀取海水杯", "success")
                end
            end
            RefreshBag()
        end,
    })

    local artStage = UI.Panel({
        width = 72, height = 72, flexShrink = 0,
        alignItems = "center", justifyContent = "center",
        children = { UIKit.GlowStage({ position = "absolute", left = 0, top = 0, width = 72, height = 72 }), bag_.dIcon },
    })

    local detailDock = UI.Panel({
        width = "100%", flexShrink = 0,
        flexDirection = "row", alignItems = "flex-start", gap = 8,
        children = {
            artStage,
            UI.Panel({
                flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 4,
                children = {
                    bag_.dName,
                    bag_.dDesc,
                    UI.Panel({
                        width = "100%", height = 36, flexShrink = 0,
                        flexDirection = "row", alignItems = "center", justifyContent = "flex-end", gap = 8,
                        children = { bag_.dropBtn, bag_.actBtn },
                    }),
                },
            }),
        },
    })

    MakePopup("bag", "背包", { bag_.tabBar, capRow, gridPanel, bag_.pageBar, UIKit.Divider(), detailDock }, {
        height = 640,
        gap = 6,
        onOpen = function() bag_.dropConfirmId = nil; RefreshBag() end,
    })
end

-- ---------------------------------------------------------------------------
-- 2. 建造 & 制作 & 载具升级（4×3 纯图网格 + 无框底座，0px 跳变）
-- ---------------------------------------------------------------------------
local BUILD_CATS = { "base", "facility", "home", "craft", "vehicle" }
local BUILD_TAB_NAMES = { "基础", "设施", "家园", "制作", "载具" }
local build_ = { catIdx = 1, page = 1, selIdx = 1, entries = {}, cells = {}, pageSize = 12 }

local function CollectBuildEntries()
    local cat = BUILD_CATS[build_.catIdx]
    local list = {}
    if cat == "vehicle" then
        for i = 2, #Config.Vehicles do
            local v = Config.Vehicles[i]
            list[#list + 1] = { kind = "vehicle", idx = i, def = v }
        end
    elseif cat == "craft" then
        for _, r in ipairs(Config.Recipes) do
            list[#list + 1] = { kind = "recipe", id = r.id, def = r, item = Config.Items[r.out] }
        end
    else
        for _, b in ipairs(Config.Builds) do
            if b.cat == cat then
                list[#list + 1] = { kind = "build", def = b }
            end
        end
    end
    build_.entries = list
end

local SHORT_FAC_NAME = {
    shark_fence = "栅栏",
    sprinkler = "灌溉",
    lantern = "灯笼",
    hammock = "吊床",
    planter = "种植",
    purifier = "净水",
    workbench = "工作台",
    rain_catcher = "集雨",
}

local function RefreshBuild()
    CollectBuildEntries()
    local totalPages = math.max(1, math.ceil(#build_.entries / build_.pageSize))
    if build_.page > totalPages then build_.page = totalPages end
    local offset = (build_.page - 1) * build_.pageSize
    if build_.selIdx > #build_.entries then build_.selIdx = math.max(1, #build_.entries) end
    if build_.selIdx <= offset or build_.selIdx > offset + build_.pageSize then
        build_.selIdx = math.min(#build_.entries, offset + 1)
    end

    local curD = State.ActiveDeck()
    local vName = State.VehicleDef().name
    build_.infoLbl:SetText(string.format("%s · %dF · 舒适 %d", vName, curD, Build.GetComfort()))
    build_.pageBar:SetPage(build_.page, totalPages)

    local lv = State.data.level
    for i = 1, build_.pageSize do
        local c = build_.cells[i]
        local ent = build_.entries[offset + i]
        if ent then
            c.active = true
            c.icon:SetVisible(true)
            local sel = (offset + i) == build_.selIdx
            c.bg:SetPreset(sel and "cell_sel" or "cell")
            c.bg:SetSliceAlpha(1)
            if ent.kind == "vehicle" then
                c.icon:SetKind("vehicle_" .. ent.idx)
                local owned = (State.data.raft.vehicle or 1) >= ent.idx
                c.icon:SetIconAlpha(owned and 1 or (lv >= ent.def.level and 0.85 or 0.4))
                c.count:SetText(owned and "已升" or ("Lv." .. ent.def.level))
                c.lockWrap:SetVisible(lv < ent.def.level)
            elseif ent.kind == "recipe" then
                c.icon:SetKind(ent.item and ent.item.icon or "wood")
                local ok = Craft.CanCraft(ent.id)
                c.icon:SetIconAlpha(ok and 1 or 0.45)
                c.count:SetText(ent.def.n > 1 and ("×" .. ent.def.n) or "")
                c.lockWrap:SetVisible((ent.def.wb or 0) > Craft.GetWorkbenchLevel())
            else
                c.icon:SetKind(ent.def.icon)
                local locked = lv < ent.def.level or not State.data.blueprints[ent.def.id]
                c.icon:SetIconAlpha(locked and 0.45 or 1)
                c.count:SetText("")
                c.lockWrap:SetVisible(locked)
            end
        else
            c.active = false
            c.bg:SetPreset("cell")
            c.bg:SetSliceAlpha(0.35)
            c.icon:SetVisible(false)
            c.count:SetText("")
            c.lockWrap:SetVisible(false)
        end
    end

    local cur = build_.entries[build_.selIdx]
    if cur then
        if cur.kind == "vehicle" then
            local v = cur.def
            build_.dIcon:SetKind("vehicle_" .. cur.idx)
            build_.dName:SetText(v.name)
            local okUp, upCode, upMsg, st = Island.CheckVehicleUpgrade(cur.idx)
            local reqParts = { string.format("Lv.%d·%d层", v.level, v.decks or 1) }
            if st then
                if st.tilesNeed > 0 then reqParts[#reqParts + 1] = string.format("地基%d/%d", st.tilesHave, st.tilesNeed) end
                if st.comfortNeed > 0 then reqParts[#reqParts + 1] = string.format("舒适%d/%d", st.comfortHave, st.comfortNeed) end
                if st.fishNeed > 0 then reqParts[#reqParts + 1] = string.format("鱼鉴%d/%d", st.fishHave, st.fishNeed) end
                for _, fk in ipairs(st.facs or {}) do
                    reqParts[#reqParts + 1] = string.format("%s%d/%d", SHORT_FAC_NAME[fk.id] or fk.name, fk.have, fk.need)
                end
            end
            build_.dReq:SetText(table.concat(reqParts, " "))
            build_.dReq:SetVisible(true)
            local parts = {}
            for _, cs in ipairs(v.cost) do
                parts[#parts + 1] = Config.Items[cs[1]].name .. State.Count(cs[1]) .. "/" .. cs[2]
            end
            build_.dDesc:SetText(#parts > 0 and ("耗材：" .. table.concat(parts, " ")) or "初始竹筏形态")
            local curV = State.data.raft.vehicle or 1
            build_.actBtn:SetText(curV >= cur.idx and "已拥有" or "升阶")
            local vReason = (curV >= cur.idx and "已拥有当前座驾形态")
                or (cur.idx ~= curV + 1 and "请先升阶前序座驾")
                or ((not okUp) and ((upCode == "cost") and toast_.missingCost(v.cost) or (upMsg or "尚未满足升阶条件")))
                or nil
            build_.actBtn:SetDisabled(vReason ~= nil, vReason)
        elseif cur.kind == "recipe" then
            build_.dReq:SetVisible(false)
            local it = cur.item or Config.Items.wood
            build_.dIcon:SetKind(it.icon)
            build_.dName:SetText(it.name .. (cur.def.n > 1 and (" ×" .. cur.def.n) or ""))
            local parts = {}
            if (cur.def.wb or 0) > Craft.GetWorkbenchLevel() then
                parts[#parts + 1] = "需Lv." .. cur.def.wb .. "工作台"
            end
            for _, cs in ipairs(cur.def.cost) do
                parts[#parts + 1] = Config.Items[cs[1]].name .. State.Count(cs[1]) .. "/" .. cs[2]
            end
            build_.dDesc:SetText(table.concat(parts, " · "))
            build_.actBtn:SetText("制作")
            local cReason = ((cur.def.wb or 0) > Craft.GetWorkbenchLevel() and ("需工作台 Lv." .. cur.def.wb))
                or ((not State.HasCost(cur.def.cost)) and toast_.missingCost(cur.def.cost))
                or nil
            build_.actBtn:SetDisabled(cReason ~= nil, cReason)
        else
            build_.dReq:SetVisible(false)
            local b = cur.def
            build_.dIcon:SetKind(b.icon)
            build_.dName:SetText(b.name)
            local parts = { b.desc }
            for _, cs in ipairs(b.cost) do
                parts[#parts + 1] = Config.Items[cs[1]].name .. State.Count(cs[1]) .. "/" .. cs[2]
            end
            build_.dDesc:SetText(table.concat(parts, " · "))
            build_.actBtn:SetText("放置")
            local bReason = (lv < b.level and ("需角色达到 Lv." .. b.level))
                or ((not State.data.blueprints[b.id]) and "尚未解锁该设施蓝图")
                or ((not State.HasCost(b.cost)) and toast_.missingCost(b.cost))
                or nil
            build_.actBtn:SetDisabled(bReason ~= nil, bReason)
        end
    end
end

local function BuildBuild()
    build_.tabBar = UIKit.TabBar(BUILD_TAB_NAMES, function(idx)
        build_.catIdx = idx
        build_.page = 1
        build_.selIdx = 1
        build_.tabBar:SetActive(idx)
        Audio.Play("click")
        RefreshBuild()
    end, 38)

    build_.infoLbl = Text("木筏 9格 · 舒适 0", 14, UC.inkDim, true, false, { width = "100%", textAlign = "right", height = 22, flexShrink = 0 })

    local gridPanel, cells = MakePureGrid(4, 3, function(slotIdx)
        local realIdx = (build_.page - 1) * build_.pageSize + slotIdx
        if build_.entries[realIdx] then
            build_.selIdx = realIdx
            Audio.Play("click")
            RefreshBuild()
        end
    end)
    build_.cells = cells

    build_.pageBar = UIKit.PageBar(
        function() if build_.page > 1 then build_.page = build_.page - 1; Audio.Play("click"); RefreshBuild() end end,
        function()
            local tp = math.max(1, math.ceil(#build_.entries / build_.pageSize))
            if build_.page < tp then build_.page = build_.page + 1; Audio.Play("click"); RefreshBuild() end
        end
    )

    build_.dIcon = Widgets.Icon({ kind = "foundation", size = 62 })
    build_.dName = Text("", 15, UC.ink, true, false, { width = "100%", height = 24, overflow = "hidden" })
    build_.dReq = Text("", 12, UC.ink, false, false, { width = "100%", minHeight = 16, whiteSpace = "normal", lineHeight = 1.22, visible = false })
    build_.dDesc = Text("", 13, UC.inkDim, false, false, { width = "100%", minHeight = 20, whiteSpace = "normal", lineHeight = 1.24 })
    build_.actBtn = UIKit.Button({
        text = "放置", variant = "gold", width = 76, height = 38, fontSize = 15, paddingHorizontal = 6,
        onClick = function()
            local cur = build_.entries[build_.selIdx]
            if not cur then return end
            if cur.kind == "vehicle" then
                local ok, res, detail = Island.UpgradeVehicle()
                if ok then
                    Audio.Play("levelup")
                    Toast("融合升阶：" .. res.name, "success")
                    RefreshBuild()
                else
                    Toast(detail or TX.lack, "warning")
                end
            elseif cur.kind == "recipe" then
                local ok, reason = Craft.Execute(cur.id)
                if ok then
                    Audio.Play("build")
                    Toast("制作成功！", "success")
                elseif reason == "workbench" then
                    Toast("需建造或升级工作台", "warning")
                else
                    Toast(TX.lack, "warning")
                end
                RefreshBuild()
            else
                local b = cur.def
                if State.data.level < b.level then
                    Toast(string.format(TX.needLevel, b.level), "warning")
                elseif not State.HasCost(b.cost) then
                    Toast(TX.lack, "warning")
                else
                    ClosePopup()
                    Build.EnterMode(b.id)
                    buildBarLbl_:SetText(string.format("放置(%dF)：%s", State.ActiveDeck(), b.name))
                    buildBar_:Show()
                end
            end
        end,
    })

    local artStage = UI.Panel({
        width = 72, height = 72, flexShrink = 0,
        alignItems = "center", justifyContent = "center",
        children = { UIKit.GlowStage({ position = "absolute", left = 0, top = 0, width = 72, height = 72 }), build_.dIcon },
    })

    local detailDock = UI.Panel({
        width = "100%", flexShrink = 0,
        flexDirection = "row", alignItems = "flex-start", gap = 10,
        children = {
            artStage,
            UI.Panel({
                flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 4,
                children = {
                    UI.Panel({
                        width = "100%", height = 40, flexShrink = 0,
                        flexDirection = "row", alignItems = "center", gap = 8,
                        children = {
                            UI.Panel({ flexGrow = 1, flexBasis = 0, minWidth = 0, children = { build_.dName } }),
                            build_.actBtn,
                        },
                    }),
                    build_.dReq,
                    build_.dDesc,
                },
            }),
        },
    })

    MakePopup("build", "建造", { build_.tabBar, build_.infoLbl, gridPanel, build_.pageBar, UIKit.Divider(), detailDock }, {
        height = 640,
        gap = 6,
        onOpen = RefreshBuild,
    })
end

-- ---------------------------------------------------------------------------
-- 3. 设施操作弹窗（净水器 / 烤架 / 种植箱 / 熔炉 / 织布机 / 床 / 锚）
-- ---------------------------------------------------------------------------
local fac_ = {}

local SEED_PICK_LIST = { "seed_potato", "seed_carrot", "seed_pumpkin", "seed_tomato", "seed_watermelon", "seed_strawberry", "sapling_coconut" }
local GRILL_PICK_LIST = Facilities.GrillList
local SHORT_SEED_NAME = {
    seed_potato = "土豆", seed_carrot = "胡萝卜", seed_pumpkin = "南瓜",
    seed_tomato = "番茄", seed_watermelon = "西瓜", seed_strawberry = "草莓", sapling_coconut = "椰苗",
}

local function FormatCostShort(cost)
    if not cost then return "" end
    local parts = {}
    for _, c in ipairs(cost) do
        local nm = (Config.Items[c[1]] and Config.Items[c[1]].name) or c[1]
        parts[#parts + 1] = nm .. "×" .. c[2]
    end
    return table.concat(parts, " ")
end

local function RefreshFacilityPopup()
    local f = activeFac_
    if not f then return end
    local def = Build.FindDef(f.id)
    fac_.icon:SetKind(def and def.icon or "purifier")
    fac_.title:SetText(def and def.name or "设施")
    fac_.mainBtn:SetDisabled(false)
    fac_.subBtn:SetDisabled(false)
    fac_.subBtn:SetVisible(false)
    fac_.adBtn:SetVisible(false)
    if fac_.pickBox then fac_.pickBox:SetVisible(false) end
    if fac_.demBtn then
        fac_.demConfirm = false
        fac_.demBtn:SetText("拆除")
    end

    local facCount = 0
    for _ in pairs(State.data.raft.facilities) do facCount = facCount + 1 end
    local canCycle = facCount > 1
    if fac_.prevBtn then fac_.prevBtn:SetVisible(canCycle) end
    if fac_.nextBtn then fac_.nextBtn:SetVisible(canCycle) end

    local hasPick = false

    if f.damaged then
        fac_.status:SetText(string.format("设施受损 · 修复需 木材%d/1", State.Count("wood")))
        fac_.mainBtn:SetText("修复")
        fac_.mainBtn:SetDisabled(State.Count("wood") < 1, "木材不足(0/1)")
    elseif Hud.Arms.stations[f.id] then
        fac_.status:SetText(def.desc)
        fac_.mainBtn:SetText("进入")
    elseif Hud.Vintage.isShop(f) then
        fac_.status:SetText(f.job and "本批尚未收取，请先完成" or def.desc)
        fac_.mainBtn:SetText("进入")
    elseif Exhibits.isHall(f) then
        fac_.status:SetText(string.format("在展 %d/%d · 点击进入管理藏品",#(f.exhibits or {}),Exhibits.capacity(f)))
        fac_.mainBtn:SetText("进入")
    elseif f.id == "planter" or f.id == "greenhouse" then
        if not f.crop then
            local sel = fac_.selSeed
            if not sel or State.Count(sel) <= 0 then
                for _, sid in ipairs(SEED_PICK_LIST) do
                    local c = Config.Crops[sid]
                    if State.Count(sid) > 0 and ((c and c.level or 1) <= (State.data.level or 1)) then
                        sel = sid; break
                    end
                end
                fac_.selSeed = sel or "seed_potato"
            end
            local cDef = Config.Crops[fac_.selSeed]
            local reqLv = (cDef and cDef.level) or 1
            local cnt = State.Count(fac_.selSeed)
            local sReason = (reqLv > (State.data.level or 1) and ("需角色达到 Lv." .. reqLv))
                or (cnt <= 0 and string.format("缺少%s种子(0/1)", SHORT_SEED_NAME[fac_.selSeed] or ""))
                or nil
            fac_.status:SetText(string.format("已选：%s×%d (Lv.%d)", SHORT_SEED_NAME[fac_.selSeed] or "作物", cnt, reqLv))
            fac_.mainBtn:SetText("播种")
            fac_.mainBtn:SetDisabled(sReason ~= nil, sReason)
            if fac_.pickBox then
                fac_.pickBox:SetVisible(true)
                hasPick = true
                for i, btn in ipairs(fac_.pickBtns) do
                    local sid = SEED_PICK_LIST[i]
                    if sid then
                        local sc = State.Count(sid)
                        local c = Config.Crops[sid]
                        local lock = (c and c.level or 1) > (State.data.level or 1)
                        btn:SetVisible(true)
                        btn:SetText(lock and ((SHORT_SEED_NAME[sid] or "") .. "Lv" .. c.level) or (SHORT_SEED_NAME[sid] .. sc))
                        btn:SetPreset((fac_.selSeed == sid) and "btn_gold" or "btn_wood")
                    else
                        btn:SetVisible(false)
                    end
                end
            end
        else
            local p = Facilities.GetCropProgress(f)
            local crop = Config.Crops[f.crop]
            local cname = crop and crop.name or "作物"
            if p >= 1 then
                fac_.status:SetText(cname .. (f.pollinated and "已授粉 · 收成 +1" or "已成熟 · 点击收获！"))
                fac_.mainBtn:SetText("收获")
                fac_.mainBtn:SetDisabled(false)
            else
                fac_.status:SetText(string.format("%s 生长中 %d%%%s", cname, math.floor(p * 100), f.watered and (f.pollinated and " 已授粉" or "") or " (需浇水)"))
                fac_.mainBtn:SetText(f.watered and "等待中" or "浇水")
                fac_.mainBtn:SetDisabled(f.watered, "作物生长中，稍候或催熟")
                fac_.adBtn:SetVisible(true)
            end
        end
    elseif f.state == "ready" then
        local outDef = f.output and Config.Items[f.output]
        fac_.status:SetText("已完成 · " .. (outDef and outDef.name or "产出").."×"..(f.outputCount or 1))
        fac_.mainBtn:SetText("收取")
        fac_.mainBtn:SetDisabled(false)
    elseif f.state == "working" then
        local k = math.floor(math.min(1, (f.timer or 0) / math.max(1, f.duration or 1)) * 100)
        fac_.status:SetText(string.format("运转中…… %d%%", k))
        fac_.mainBtn:SetText("加工中")
        fac_.mainBtn:SetDisabled(true, "设施运转中，请稍候")
    elseif f.id=="coop" or f.id=="beehive" then
        local coop=f.id=="coop"
        local left=math.ceil((coop and 120 or 150)-(f.timer or 0))
        local feed=State.Count("potato")>0 and "土豆" or "胡萝卜"
        local crop=not coop and Facilities.PollenTarget(f)
        local info=coop and ("喂"..feed.."×1 多产1蛋") or (crop and Config.Crops[crop.crop].name.."授粉增产" or "同层种植可授粉")
        fac_.status:SetText(left.."秒后产"..(coop and "蛋" or "蜜").." · "..(f.tended and "本轮已照料" or info))
        fac_.mainBtn:SetText(f.tended and "已照料" or (coop and "喂食" or "授粉"))
        local reason=f.tended and "本轮已照料" or (coop and State.Count("potato")+State.Count("carrot")==0 and "需要土豆或胡萝卜") or (not coop and not crop and "同层需要生长中的作物")
        fac_.mainBtn:SetDisabled(not not reason,reason)
    elseif f.id=="net" then
        local mode=Facilities.NetMode(f)
        fac_.status:SetText(f.pendingCatch and "背包已满 · 物资留在网中" or string.format("%s · 每%d秒 1 件 · 还剩%d秒",mode[1],mode[2],math.ceil(mode[2]-f.timer)))
        fac_.mainBtn:SetText("换目标")
        fac_.mainBtn:SetDisabled(f.pendingCatch~=nil,"请先腾出背包")
    elseif f.id == "purifier" then
        local sw, wd, ec = State.Count("cup_seawater"), State.Count("wood"), State.Count("cup_empty")
        fac_.status:SetText(string.format("海水杯%d/1 · 木材%d/1 · 空杯%d", sw, wd, ec))
        local dReason = (sw <= 0 and wd <= 0) and "需先舀水并收集木材(0/1)"
            or (sw <= 0 and "先点舀水获得海水杯(0/1)")
            or (wd <= 0 and "木材不足(0/1)")
            or nil
        fac_.mainBtn:SetText("蒸馏")
        fac_.mainBtn:SetDisabled(dReason ~= nil, dReason)
        fac_.subBtn:SetVisible(true)
        fac_.subBtn:SetText("舀水")
        fac_.subBtn:SetDisabled(ec <= 0, "缺空水杯(0/1)，请在建造制作")
    elseif f.id == "grill" then
        local sel = fac_.selGrill
        if not sel then
            for _, gid in ipairs(GRILL_PICK_LIST) do
                if State.Count(gid) > 0 then sel = gid; break end
            end
            fac_.selGrill = sel or "fish_sardine"
            for j,key in ipairs(GRILL_PICK_LIST) do if key==fac_.selGrill then fac_.grillPage=math.ceil(j/8) end end
        end
        local page=fac_.grillPage or 1
        fac_.subBtn:SetVisible(true)
        fac_.subBtn:SetText(page==1 and "下页" or "上页")
        local gCost = { { fac_.selGrill, 1 }, { "wood", 1 } }
        fac_.status:SetText("烤制需 " .. toast_.formatCostHave(gCost))
        fac_.mainBtn:SetText("烤制")
        fac_.mainBtn:SetDisabled(not State.HasCost(gCost), toast_.missingCost(gCost))
        if fac_.pickBox then
            fac_.pickBox:SetVisible(true)
            hasPick = true
            for i, btn in ipairs(fac_.pickBtns) do
                local gid = GRILL_PICK_LIST[(page-1)*8+i]
                if gid then
                    local nmS = Config.Items[gid] and Config.Items[gid].name or gid
                    btn:SetVisible(true)
                    btn:SetText(nmS .. "×" .. math.min(99,State.Count(gid)))
                    btn:SetPreset((fac_.selGrill == gid) and "btn_gold" or "btn_wood")
                else
                    btn:SetVisible(false)
                end
            end
        end
    elseif f.id == "stew_pot" then
        local list = Config.StewRecipes or {}
        if not fac_.selRecipe or fac_.selRecipe < 1 or fac_.selRecipe > #list then fac_.selRecipe = 1 end
        local rec = list[fac_.selRecipe]
        local rItem = rec and Config.Items[rec.out]
        fac_.status:SetText(rec and (((rItem and rItem.name or rec.label) .. "：") .. toast_.formatCostHave(rec.cost)) or "选择菜谱下锅")
        fac_.mainBtn:SetText("下锅")
        local stReason = (not rec and "请先选择菜谱")
            or ((not State.HasCost(rec.cost)) and toast_.missingCost(rec.cost))
            or nil
        fac_.mainBtn:SetDisabled(stReason ~= nil, stReason)
        if fac_.pickBox then
            fac_.pickBox:SetVisible(true)
            hasPick = true
            local shortNames = { "鱼汤", "炖菜", "红蟹", "凉茶", "烤排", "雪蟹", "龙涎", "冷饮" }
            for i, btn in ipairs(fac_.pickBtns) do
                local r = list[i]
                if r then
                    btn:SetVisible(true)
                    btn:SetText(shortNames[i] or r.label)
                    btn:SetPreset((fac_.selRecipe == i) and "btn_gold" or "btn_wood")
                else
                    btn:SetVisible(false)
                end
            end
        end
    elseif f.id=="smelter" or f.id=="loom" then
        local qty=Facilities.Batch(f)
        hasPick=true
        fac_.pickBox:SetVisible(true)
        for j,btn in ipairs(fac_.pickBtns) do
            local q=({1,3,5})[j]
            btn:SetVisible(q~=nil)
            if q then
                btn:SetText(q.."份 · "..(f.id=="loom" and 8 or 14)*q.."秒")
                btn:SetPreset(q==qty and "btn_gold" or "btn_wood")
            end
        end
        if f.id=="loom" then
            local cost={{"leaf",4*qty}}
            fac_.status:SetText("织布需 "..toast_.formatCostHave(cost))
            fac_.mainBtn:SetText("织布×"..qty)
            fac_.mainBtn:SetDisabled(not State.HasCost(cost),toast_.missingCost(cost))
        else
        local mCost = { { "scrap", 3*qty }, { "wood", qty } }
        local glCost = { { "sand", 4*qty }, { "wood", qty } }
        fac_.status:SetText(string.format("废料%d/%d · 沙%d/%d · 木材%d/%d",State.Count("scrap"),3*qty,State.Count("sand"),4*qty,State.Count("wood"),qty))
        fac_.mainBtn:SetText("炼金属")
        fac_.mainBtn:SetDisabled(not State.HasCost(mCost), toast_.missingCost(mCost))
        fac_.subBtn:SetVisible(true)
        fac_.subBtn:SetText("炼玻璃")
        fac_.subBtn:SetDisabled(not State.HasCost(glCost), toast_.missingCost(glCost))
        end
    elseif f.id == "bed" then
        fac_.status:SetText("夜晚休息可跳过黑夜并回满体力")
        fac_.mainBtn:SetText("睡觉")
        local ph = DayNight.GetPhase()
        fac_.mainBtn:SetDisabled(ph ~= "night" and ph ~= "dusk", "傍晚或夜晚才可入睡")
    elseif f.id == "anchor" then
        local on = State.data.raft.anchored
        fac_.status:SetText(on and "船锚已放下，木筏稳固停泊" or "船锚已收起，可自由航行")
        fac_.mainBtn:SetText(on and "起锚" or "抛锚")
        fac_.mainBtn:SetDisabled(false)
    elseif f.id == "workbench" then
        local lv = math.max(f.level or 1, State.data.workbenchLv or 1)
        local cost = Craft.GetUpgradeCost(lv)
        if lv >= 3 or not cost then
            fac_.status:SetText("工作台 Lv.3 已达最高级")
            fac_.mainBtn:SetText("已满级")
            fac_.mainBtn:SetDisabled(true, "工作台已达最高级")
        else
            fac_.status:SetText(string.format("Lv.%d升阶：%s", lv, toast_.formatCostHave(cost)))
            fac_.mainBtn:SetText("升级")
            fac_.mainBtn:SetDisabled(not State.HasCost(cost), toast_.missingCost(cost))
        end
    else
        fac_.status:SetText(def and def.desc or "运行正常")
        fac_.mainBtn:SetText("关闭")
        fac_.mainBtn:SetDisabled(false)
    end

    if popups_.facility and popups_.facility.card then
        local oneRow=hasPick and (f.id=="loom" or f.id=="smelter" or (f.id=="grill" and fac_.grillPage==2))
        fac_.pickBox:SetStyle({height=oneRow and 30 or 64})
        fac_.pickSecond:SetVisible(not oneRow)
        popups_.facility.card:SetStyle({height=oneRow and 236 or hasPick and 270 or 200})
    end
end

local function SortedFacilities()
    local list = {}
    for _, f in pairs(State.data.raft.facilities) do
        list[#list + 1] = f
    end
    table.sort(list, function(a, b)
        if (a.deck or 1)~=(b.deck or 1) then return (a.deck or 1)<(b.deck or 1) end
        if a.gy ~= b.gy then return a.gy > b.gy end
        return a.gx < b.gx
    end)
    return list
end

local function CycleFacility(delta)
    local list = SortedFacilities()
    if #list == 0 then return end
    local idx = 1
    for i, f in ipairs(list) do
        if f == activeFac_ then idx = i; break end
    end
    idx = ((idx - 1 + delta) % #list) + 1
    activeFac_ = list[idx]
    fac_.selGrill=nil
    fac_.grillPage=1
    RefreshFacilityPopup()
end

local function BuildFacilityPopup()
    fac_.icon = Widgets.Icon({ kind = "purifier", size = 50 })
    fac_.prevBtn = UIKit.Button({ text = "<", width = 28, height = 26, fontSize = 13, paddingHorizontal = 2, variant = "wood", onClick = function() Audio.Play("click"); CycleFacility(-1) end })
    fac_.nextBtn = UIKit.Button({ text = ">", width = 28, height = 26, fontSize = 13, paddingHorizontal = 2, variant = "wood", onClick = function() Audio.Play("click"); CycleFacility(1) end })
    local iconStage = UI.Panel({
        width = 58, height = 58, flexShrink = 0, alignItems = "center", justifyContent = "center",
        children = { UIKit.GlowStage({ position = "absolute", width = 58, height = 58 }), fac_.icon },
    })
    fac_.title = Text("设施", 16, UC.ink, true, false, { flexGrow = 1, flexBasis = 0, minWidth = 0, height = 24, textAlign = "left", overflow = "hidden" })
    local titleRow = UI.Panel({
        width = "100%", height = 26, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 4,
        children = { fac_.title, fac_.prevBtn, fac_.nextBtn },
    })
    fac_.status = Text("", 12, UC.inkDim, false, false, { width = "100%", minHeight = 32, whiteSpace = "normal", lineHeight = 1.25, textAlign = "left" })
    local infoCol = UI.Panel({
        flexGrow = 1, flexBasis = 0, minWidth = 0,
        flexDirection = "column", justifyContent = "center", gap = 2,
        children = { titleRow, fac_.status },
    })
    local heroRow = UI.Panel({
        width = "100%", height = 66, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 8,
        children = { iconStage, infoCol },
    })

    fac_.subBtn = UIKit.Button({
        text = "舀水", variant = "wood", flexGrow = 1, flexBasis = 0, height = 38,
        onClick = function()
            local f = activeFac_
            if not f then return end
            if f.id=="grill" then
                fac_.grillPage=fac_.grillPage==2 and 1 or 2
                fac_.selGrill=GRILL_PICK_LIST[1+(fac_.grillPage-1)*8]
            elseif f.id == "purifier" then
                if Facilities.ScoopSeawater() then Audio.Play("splash"); Toast("已舀海水", "success") else Toast("缺空水杯(0/1)", "warning") end
            elseif f.id == "smelter" then
                if Facilities.StartSmelter(f, "glass") then Audio.Play("build"); Toast("开始烧制玻璃", "success") else Toast(toast_.missingCost({ { "sand", 4 }, { "wood", 1 } }), "warning") end
            end
            RefreshFacilityPopup()
        end,
    })

    local ripenIdle = "看视频催熟"
    fac_.adBtn = UIKit.Button({
        text = ripenIdle, variant = "wood", flexGrow = 1, flexBasis = 0, height = 38,
        onClick = function()
            local f = activeFac_
            if not f or AdService.inFlight then return end
            fac_.adBtn:SetDisabled(true, "视频加载中，请稍候")
            fac_.adBtn:SetText(TX.adLoading)
            AdService.ShowRewarded({
                placement = "ripenCrop",
                onRestore = function()
                    fac_.adBtn:SetText(ripenIdle)
                    fac_.adBtn:SetDisabled(false)
                end,
                onReward = function()
                    if activeFac_ then
                        Facilities.RipenInstant(activeFac_)
                        Audio.Play("harvest")
                        Toast("作物已催熟！", "success")
                        RefreshFacilityPopup()
                    end
                end,
                onLimit = function() Toast(TX.adLimit, "warning") end,
                onFail = function() Toast(TX.adFail, "warning") end,
            })
        end,
    })

    fac_.mainBtn = UIKit.Button({
        text = "确定", variant = "gold", flexGrow = 1, flexBasis = 0, height = 38,
        onClick = function()
            local f = activeFac_
            if not f then ClosePopup(); return end
            if f.damaged then
                if Build.RepairFacility(f) then
                    Audio.Play("build"); Toast("设施已修复", "success")
                else
                    Toast("木材不足(0/1)", "warning")
                end
                RefreshFacilityPopup()
                return
            end
            if Hud.Arms.stations[f.id] then Hud.ArmsUI.open(f);return end
            if Hud.Vintage.isShop(f) then OpenPopup("vintage");return end
            if Exhibits.isHall(f) then
                OpenPopup("exhibit")
                return
            elseif f.id=="net" then
                Facilities.ChangeNet(f)
                Audio.Play("click")
            elseif (f.id=="coop" or f.id=="beehive") and f.state=="idle" then
                local ok,msg=Facilities.Tend(f)
                Toast(msg,ok and "success" or "warning")
                Audio.Play(ok and "harvest" or "deny")
            elseif f.id == "planter" or f.id == "greenhouse" then
                if not f.crop then
                    local seed = fac_.selSeed or "seed_potato"
                    local ok, reason = Facilities.Plant(f, seed)
                    if ok then
                        Audio.Play("build"); Toast("已播下种子", "success")
                    elseif reason == "level" then
                        Toast("角色等级不足", "warning")
                    else
                        Toast("缺少对应种子", "warning")
                    end
                else
                    local ok, cid, qty = Facilities.Harvest(f)
                    if ok then
                        Audio.Play("harvest")
                        Toast("收获 " .. Config.Items[cid].name .. "×" .. qty, "success")
                    elseif cid=="full" then Toast("背包和暂存箱已满","warning")
                    elseif Facilities.Water(f) then
                        Audio.Play("splash"); Toast("已浇水", "success")
                    end
                end
            elseif f.state == "ready" then
                local ok, out, qty = Facilities.Collect(f)
                if ok then Audio.Play("pickup"); Toast("收取 " .. Config.Items[out].name.."×"..qty, "success") elseif out=="full" then Toast("背包和暂存箱已满","warning") end
            elseif f.id == "purifier" then
                if Facilities.StartPurifier(f) then Audio.Play("splash"); Toast("开始蒸馏淡水", "success") else Toast(TX.lack, "warning") end
            elseif f.id == "grill" then
                if Facilities.StartGrill(f, fac_.selGrill) then Audio.Play("cook"); Toast("开始烤制", "success") else Toast("缺食材或木材", "warning") end
            elseif f.id == "stew_pot" then
                local rec = (Config.StewRecipes or {})[fac_.selRecipe or 1]
                if Facilities.StartStewPot(f, rec and rec.id) then Audio.Play("cook"); Toast("下锅炖煮中", "success") else Toast(TX.lack, "warning") end
            elseif f.id == "smelter" then
                if Facilities.StartSmelter(f, "metal") then Audio.Play("build"); Toast("开始熔炼", "success") else Toast(TX.lack, "warning") end
            elseif f.id == "loom" then
                if Facilities.StartLoom(f) then Audio.Play("build"); Toast("开始织布", "success") else Toast(TX.lack, "warning") end
            elseif f.id == "bed" then
                if Facilities.UseBed(f) then Audio.Play("quest"); Toast("一觉睡到天亮", "success") else Toast("夜晚才可入睡") end
            elseif f.id == "anchor" then
                local _, on = Facilities.ToggleAnchor()
                Audio.Play("click"); Toast(on and "已抛锚停泊" or "已起锚启航")
            elseif f.id == "workbench" then
                local ok, lv = Craft.UpgradeWorkbench()
                if ok then Audio.Play("levelup"); Toast("工作台升至 Lv." .. lv, "success") else Toast(TX.lack, "warning") end
            else
                ClosePopup()
                return
            end
            RefreshFacilityPopup()
        end,
    })

    fac_.pickBtns = {}
    local rowA, rowB = {}, {}
    for i = 1, 8 do
        local btn = UIKit.Button({
            text = "选项", variant = "wood", flexGrow = 1, flexBasis = 0, height = 30, fontSize = 11, paddingHorizontal = 2,
            onClick = function()
                local f = activeFac_
                if not f then return end
                if f.id == "planter" or f.id == "greenhouse" then
                    fac_.selSeed = SEED_PICK_LIST[i]
                elseif f.id == "grill" then
                    fac_.selGrill = GRILL_PICK_LIST[((fac_.grillPage or 1)-1)*8+i]
                elseif f.id == "smelter" or f.id=="loom" then
                    f.batch=({1,3,5})[i] or 1
                elseif f.id == "stew_pot" then
                    fac_.selRecipe = i
                end
                Audio.Play("click")
                RefreshFacilityPopup()
            end,
        })
        fac_.pickBtns[i] = btn
        if i <= 4 then rowA[#rowA + 1] = btn else rowB[#rowB + 1] = btn end
    end
    fac_.pickSecond=UI.Panel({width="100%",height=30,flexDirection="row",gap=4,children=rowB})
    fac_.pickBox = UI.Panel({
        width = "100%", height = 64, flexShrink = 0, visible = false,
        flexDirection = "column", gap = 4,
        children = {
            UI.Panel({ width = "100%", height = 30, flexDirection = "row", gap = 4, children = rowA }),
            fac_.pickSecond,
        },
    })

    local demBtn = UIKit.Button({
        text = "拆除", variant = "red", width = 66, height = 38, fontSize = 13,
        onClick = function()
            local f = activeFac_
            if not f then return end
            if not fac_.demConfirm then
                fac_.demConfirm = true
                fac_.demBtn:SetText("确认拆")
                Toast("再点确认拆除并返还一半材料")
                return
            end
            fac_.demConfirm = false
            local ok,reason=Build.Demolish(f.gx, f.gy, f.deck)
            if not ok then
                fac_.demBtn:SetText("拆除")
                Toast(reason=="exhibits" and "请先取回全部展品" or reason=="full" and "请先腾出背包存放返材" or "请先收取产出","warning")
                return
            end
            Audio.Play("build")
            Toast("已拆除并返还一半材料")
            ClosePopup()
        end,
    })
    fac_.demBtn = demBtn

    local btnRow = UI.Panel({
        width = "100%", height = 38, flexShrink = 0,
        flexDirection = "row", gap = 8,
        children = { demBtn, fac_.subBtn, fac_.adBtn, fac_.mainBtn },
    })

    MakePopup("facility", "设施操作", { heroRow, fac_.pickBox, UIKit.Divider(), btnRow }, {
        height = 200,
        gap = 6,
        paddingHorizontal = 14,
        paddingTop = 14,
        paddingBottom = 16,
        justifyContent = "flex-end",
        overlayPaddingBottom = 18,
        overlayColor = { 8, 24, 42, 68 },
        onOpen = function() fac_.demConfirm = false; fac_.grillPage=1; fac_.selGrill=nil; RefreshFacilityPopup() end,
        onClose = function() AdService.CancelActive("popup_close") end,
    })
end

-- ---------------------------------------------------------------------------
-- 4. 航海志（目标 / 海图 / 鱼鉴 / 农鉴 / 订单，5 选项卡，0px 跳变）
-- ---------------------------------------------------------------------------
local J_TABS = { "目标", "海图", "鱼鉴", "农鉴", "订单" }
local jrn_ = { tab = 1, cells = {}, orderRows = {}, mileRows = {}, selIdx = 1, entries = {} }

local function OpenJournalTab(tabIdx)
    jrn_.tab = tabIdx or 1
    jrn_.selIdx = 1
    if jrn_.tabBar then jrn_.tabBar:SetActive(jrn_.tab) end
    OpenPopup("journal")
end

local function PalmAction(node)
    if Hud.IsBlocking() or State.data.dead then return end
    if Hud.Events.landAction(Palm.map,Island.player) then
        local e=Hud.Events.land(Palm.map)
        Hud.Events.interact(Palm.map,Island.player)
        if not e.done then Palm.track=true;Palm.goal=nil;e.tracked=true end
        return
    end
    if Palm.canDig() then Palm.voyage.complete("cache"); return end
    node = node or Island.NearestNode()
    if not node then
        Palm.running = not Palm.running
    elseif Palm.map.dist(node, Island.player) > 2.6 then
        Toast("走近" .. node.name .. "再操作")
    elseif node.kind == "camp" then
        if node ~= Island.NearestNode() then Toast("再靠近营地一点"); return end
        OpenPopup("palmCamp")
    else
        toast_.handleGather(Island.GatherNode(node))
    end
end

local function PerformInteract()
    if PalmUI.loading() then return end
    local kind = World.GetInteractAction()
    if kind=="field_cut" then Hud.Events.cut(World)
    elseif kind == "surface" then
        World.LeaveDive("manual")
        Audio.Play("splash")
        Toast("已上浮回到木筏")
    elseif kind == "gather" then
        toast_.handleGather(Island.GatherNearest())
    elseif kind == "rescue" then
        local ok, rKind, _, relicId, isNewRelic, rx, ry = World.CompleteRescue()
        if ok then
            Audio.Play("rescue")
            WorldRender.SpawnWaterBurst(rx or World.raft.x, ry or World.raft.y, 1.6)
            if fx_ then
                fx_:SpawnFirework(120, 260)
                fx_:SpawnFirework(270, 260)
                fx_:SpawnConfetti(195, 340, 48)
            end
            if relicId then
                toast_.showRelicReveal(relicId, (rKind == "giant") and "巨兽酬谢" or "遇险赠礼", isNewRelic)
            else
                Toast((rKind == "giant") and "剪网救下巨鲸！获龙涎香鲸油" or "救下遇险船员！获丰厚谢礼", "success")
            end
        end
    elseif kind == "closed_island" then
        Toast("先去另一座岛探索，再回这里","warning")
    elseif kind == "island_map" then
        OpenPopup("palmMap")
    elseif kind == "leave_island" then
        if World.OnPalm() and not Island.NearDock() then return end
        local savePalm = World.OnPalm()
        World.LeaveIsland()
        if savePalm then Save.SaveLocal() end
        Toast("已返回木筏")
    elseif kind == "shark" then
        local ok, res = Shark.Hit()
        if ok then
            Audio.Play("hit")
            Toast(res == "repelled" and "成功击退鲨鱼！" or "击中鲨鱼！", "success")
        end
    elseif kind == "kraken" then
        World.HitKraken()
    elseif kind == "lighthouse" then
        local ok, reason, lh = World.InteractLighthouse()
        if not ok and reason == "lack" then
            Toast("缺少修塔材料", "warning")
        end
    elseif kind == "ghost_ship" then
        local ok, res = World.GhostTrade()
        if not ok then Toast("需深海明珠或65金币", "warning") end
    elseif kind == "whale_loot" then
        World.CollectWhaleLoot()
    elseif kind == "geyser" then
        World.HarvestGeyser()
    elseif kind == "iceberg" then
        World.MineIceberg()
    elseif kind == "island" then
        local isl = World.NearIsland()
        World.EnterIsland(isl and isl.id or "near_1")
        Toast("登上 " .. (isl and isl.name or "小岛"), "success")
    elseif kind == "dive" then
        local idx = World.NearWreck()
        if idx and World.EnterDive(idx) then
            Audio.Play("splash")
            Toast("潜入沉船遗迹！注意氧气与海怪")
        else
            Toast("沉船近期已搜刮")
        end
    elseif kind == "merchant" then
        OpenPopup("merchant")
    elseif kind == "treasure" then
        World.DigTreasure()
    else
        Toast("附近没有可交互目标")
    end
end

local function OpenBuildTarget(catName, targetId)
    local tab = 1
    for i, c in ipairs(BUILD_CATS) do
        if c == catName then tab = i; break end
    end
    build_.catIdx = tab
    if build_.tabBar then build_.tabBar:SetActive(tab) end
    CollectBuildEntries()
    local sel = 1
    if targetId ~= nil then
        for i, ent in ipairs(build_.entries) do
            local id = (ent.kind == "build" and ent.def.id)
                or (ent.kind == "recipe" and ent.id)
                or (ent.kind == "vehicle" and ent.idx)
            if id == targetId then sel = i; break end
        end
    end
    build_.selIdx = sel
    build_.page = math.max(1, math.ceil(sel / build_.pageSize))
    OpenPopup("build")
end

local function OpenBagTarget(catName, itemId)
    local tab = 1
    for i, c in ipairs(BAG_CATS) do
        if c == catName then tab = i; break end
    end
    bag_.catIdx = tab
    if bag_.tabBar then bag_.tabBar:SetActive(tab) end
    CollectBagEntries()
    local sel = 1
    if itemId ~= nil then
        for i, ent in ipairs(bag_.entries) do
            if ent.id == itemId then sel = i; break end
        end
    end
    bag_.selIdx = sel
    bag_.page = math.max(1, math.ceil(sel / bag_.pageSize))
    OpenPopup("bag")
end

local function FindRaftFacility(idA, idB)
    for _, f in pairs(State.data.raft.facilities) do
        if f.id == idA or (idB and f.id == idB) then return f end
    end
    return nil
end

local function RunQuestGuide()
    local q = Config.Quests[State.data.quest]
    if not q then return end
    local g, qt = q.guide, q.type
    if g == "bag_food" or (qt == "use" and q.item) then
        if q.item == "cup_freshwater" and State.Count("cup_freshwater") <= 0 then
            local pf = FindRaftFacility("purifier")
            if pf and World.mode == "ocean" then
                activeFac_ = pf
                OpenPopup("facility")
                Toast("蒸馏海水并收取淡水杯")
            else
                OpenBuildTarget("facility", "purifier")
            end
        else
            OpenBagTarget("food", q.item)
        end
    elseif qt == "vehicle" then
        local idx = math.min(#Config.Vehicles, math.max(2, q.count or ((State.data.raft.vehicle or 1) + 1)))
        OpenBuildTarget("vehicle", idx)
    elseif qt == "craft" or g == "craft_tea" then
        OpenBuildTarget("craft", q.target or "herbal_tea")
    elseif qt == "raft_size" then
        OpenBuildTarget("base", "foundation")
    elseif qt == "comfort" then
        OpenBuildTarget("home", "lantern")
    elseif g == "build_veh" then
        OpenBuildTarget("vehicle", nil)
    elseif g == "map" then
        OpenJournalTab(2)
    elseif g == "build" or g == "build_fac" or qt == "build" then
        local target = q.target
        local cat = "base"
        for _, b in ipairs(Config.Builds) do
            if b.id == target then cat = b.cat; break end
        end
        OpenBuildTarget(cat, target)
    elseif qt == "plant" then
        local pl = FindRaftFacility("planter", "greenhouse")
        if pl and World.mode == "ocean" then
            activeFac_ = pl
            OpenPopup("facility")
        else
            OpenBuildTarget("home", "planter")
        end
    elseif g == "fish" or qt == "fish" or qt == "codex_fish" then
        if State.RodLevel() == 0 then
            OpenBuildTarget("craft", "rod")
            Toast("请先在制作页打造鱼竿")
            return
        end
        if openPopup_ then ClosePopup() end
        if World.mode ~= "ocean" then Toast("先返回木筏再钓鱼"); return end
        local ok = World.StartFishing()
        if ok then
            fishUI_.title:SetText(Fishing.inGoldTide and "黄金鱼潮！静候大鱼咬钩…" or "浮标轻晃，静候鱼儿咬钩…")
            fishUI_.bar:Show()
        else
            Toast(q.hint or TX.busy)
        end
    elseif g == "interact" then
        if openPopup_ then ClosePopup() end
        if World.GetInteractAction() then
            PerformInteract()
        else
            if interactCol_ and interactCol_:IsVisible() then Bounce(interactCol_, 1.15) end
            Toast(q.hint or "点击木筏设施或靠近目标")
        end
    elseif g == "journal" then
        OpenJournalTab((qt == "order") and 5 or 2)
    else
        if openPopup_ then ClosePopup() end
        if btnMain_ then Bounce(btnMain_, 1.15) end
        Toast(q.hint or "划船靠近漂流物点击打捞")
    end
end
Hud.RunQuestGuide = RunQuestGuide
Hud.OpenBuildTarget = OpenBuildTarget
Hud.OpenBagTarget = OpenBagTarget
Hud.OpenJournalTab = OpenJournalTab
Hud.OpenMerchant = function() OpenPopup("merchant") end
Hud.GetSeaMap = function() return jrn_.seaMap end

local function RefreshJournal()
    local isCodex = (jrn_.tab == 3 or jrn_.tab == 4)
    jrn_.goalBox:SetVisible(jrn_.tab == 1)
    jrn_.mapBox:SetVisible(jrn_.tab == 2)
    jrn_.gridBox:SetVisible(isCodex)
    jrn_.orderBox:SetVisible(jrn_.tab == 5)

    if jrn_.tab == 1 then
        local q = Config.Quests[State.data.quest]
        if q then
            local p, n = State.QuestProgress()
            local prog = (n > 0) and string.format(" %d/%d", p, n) or ""
            jrn_.curTitle:SetText(q.desc .. prog)
            local rw = ""
            if q.reward then
                local parts = {}
                if q.reward.xp then parts[#parts + 1] = "+" .. q.reward.xp .. "经" end
                if q.reward.items then
                    for _, it in ipairs(q.reward.items) do
                        parts[#parts + 1] = Config.Items[it[1]].name .. "×" .. it[2]
                    end
                end
                rw = "\n奖励：" .. table.concat(parts, " ")
            end
            jrn_.curHint:SetText((q.hint or "") .. rw)
            jrn_.curBtn:SetVisible(q.type ~= "none")
        end
        for _, m in ipairs(Config.Milestones or {}) do
            local row = jrn_.mileRows[m.id]
            if row then
                local claimed, nxt, cur, canClaim = State.MilestoneStatus(m.id)
                if nxt then
                    row.title:SetText(nxt.label)
                    row.sub:SetText(string.format("%d/%d · 奖%d金", math.min(cur, nxt.target), nxt.target, nxt.coin))
                    row.btn:SetText(canClaim and "领取" or "进行中")
                    row.btn:SetDisabled(not canClaim, string.format("进度未达标(%d/%d)", math.min(cur, nxt.target), nxt.target))
                else
                    row.title:SetText(m.title .. " · 已达成")
                    row.sub:SetText(string.format("完成 %d/%d 阶", claimed, #m.tiers))
                    row.btn:SetText("已满阶")
                    row.btn:SetDisabled(true, "该里程碑已全部领完")
                end
            end
        end
    elseif jrn_.tab == 2 then
        local pieces = State.Count("chart_piece")
        local bId = World.GetBiome()
        local zDef = Config.World and Config.World.zones and Config.World.zones[bId]
        local zName = (zDef and zDef.name) or "近海风平"
        local distHome = math.floor(math.sqrt(World.raft.x * World.raft.x + World.raft.y * World.raft.y) + 0.5)
        local litN = 0
        for _, v in pairs((State.data.world and State.data.world.lighthouses) or {}) do if v then litN = litN + 1 end end
        jrn_.mapInfo:SetText(string.format("%s · %dm · 塔%d/6 · 图%d", zName, distHome, litN, pieces))
        if jrn_.pinBtn then
            jrn_.pinBtn:SetText(jrn_.seaMap:IsPinMode() and "点图旗" or "插旗")
            jrn_.pinBtn:SetPreset(jrn_.seaMap:IsPinMode() and "btn_gold" or "btn_wood")
        end
        if jrn_.warpBtn then
            local canWarp = (litN > 0)
            jrn_.warpBtn:SetDisabled(not canWarp, "需先点亮至少1座灯塔")
            jrn_.warpBtn:SetText(canWarp and "跃迁" or "未亮")
        end
    elseif isCodex then
        local list = {}
        if jrn_.tab == 3 then
            local sorted = {}
            for _, f in ipairs(Config.Fish) do sorted[#sorted + 1] = f end
            table.sort(sorted, function(a, b)
                local ga = State.data.codex.fish[a.id] and 1 or 0
                local gb = State.data.codex.fish[b.id] and 1 or 0
                if ga ~= gb then return ga > gb end
                return (a.sell or 0) < (b.sell or 0)
            end)
            for _, f in ipairs(sorted) do
                list[#list + 1] = { id = f.id, name = f.name, desc = f.rarity .. " · 售价" .. f.sell .. "金", got = State.data.codex.fish[f.id] == true }
            end
        else
            for _, c in pairs(Config.Crops) do
                list[#list + 1] = { id = c.id, name = c.name, desc = "成长" .. math.floor(c.growSec / 60) .. "分", got = State.data.codex.crops[c.id] == true }
            end
        end
        jrn_.entries = list
        if jrn_.selIdx > #list then jrn_.selIdx = 1 end
        for i = 1, 12 do
            local c = jrn_.cells[i]
            local ent = list[i]
            if ent then
                c.icon:SetVisible(true)
                c.icon:SetKind(ent.id)
                c.icon:SetIconAlpha(ent.got and 1 or 0.28)
                c.bg:SetPreset((i == jrn_.selIdx) and "cell_sel" or "cell")
                c.bg:SetSliceAlpha(1)
                c.lockWrap:SetVisible(not ent.got)
            else
                c.icon:SetVisible(false)
                c.bg:SetPreset("cell")
                c.bg:SetSliceAlpha(0.35)
                c.lockWrap:SetVisible(false)
            end
        end
        local cur = list[jrn_.selIdx]
        if cur then
            jrn_.dIcon:SetKind(cur.id)
            jrn_.dName:SetText(cur.got and cur.name or "未解锁图鉴")
            jrn_.dDesc:SetText(cur.desc)
        end
    else
        Island.EnsureOrders()
        for i = 1, 3 do
            local row = jrn_.orderRows[i]
            local s = State.data.orders.slots[i]
            local tpl = s and Config.Orders[s.tplIdx]
            if tpl then
                local reqParts = {}
                for _, rq in ipairs(tpl.req) do
                    reqParts[#reqParts + 1] = Config.Items[rq[1]].name .. State.Count(rq[1]) .. "/" .. rq[2]
                end
                row.icon:SetKind(tpl.req[1][1])
                row.title:SetText(table.concat(reqParts, " · "))
                row.reward:SetText("报酬 " .. tpl.coin .. "金 +" .. tpl.xp .. "经验")
                row.btn:SetText(s.done and "已完成" or "交付")
                local oReason = s.done and "该订单已完成" or ((not State.HasCost(tpl.req)) and toast_.missingCost(tpl.req)) or nil
                row.btn:SetDisabled(oReason ~= nil, oReason)
            end
        end
    end
end

local function BuildJournal()
    jrn_.tabBar = UIKit.TabBar(J_TABS, function(idx)
        jrn_.tab = idx
        jrn_.selIdx = 1
        jrn_.tabBar:SetActive(idx)
        Audio.Play("click")
        RefreshJournal()
    end, 38)

    -- 1. 阶段引导 + 中长期可选目标（L 型卡片 + 防换行按钮，自适应不腰斩）
    jrn_.curTitle = Text("", 14, UC.ink, true, false, { flexGrow = 1, flexBasis = 0, minWidth = 0, height = 22, overflow = "hidden" })
    jrn_.curHint = Text("", 14, UC.inkDim, false, false, { width = "100%", minHeight = 24, whiteSpace = "normal", lineHeight = 1.3 })
    jrn_.curBtn = UIKit.Button({
        text = "前往", variant = "gold", width = 62, height = 28, fontSize = 13, paddingHorizontal = 6,
        onClick = function() RunQuestGuide() end,
    })
    local curCard = UI.Panel({
        width = "100%", minHeight = 76, flexShrink = 0,
        flexDirection = "column", gap = 4,
        children = {
            UI.Panel({
                width = "100%", height = 32, flexShrink = 0,
                flexDirection = "row", alignItems = "center", gap = 8,
                children = { jrn_.curTitle, jrn_.curBtn },
            }),
            jrn_.curHint,
        },
    })
    local mileTitle = Text("中长期自由目标（按偏好自选领取）", 12, UC.inkDim, true, false, { width = "100%", height = 18 })
    local mileKids = {}
    for _, m in ipairs(Config.Milestones or {}) do
        local icon = Widgets.Icon({ kind = m.icon, size = 28 })
        local tLbl = Text(m.title, 13, UC.ink, true, false, { width = "100%", height = 20, overflow = "hidden" })
        local sLbl = Text("", 11, UC.inkDim, false, false, { width = "100%", height = 18, overflow = "hidden" })
        local cBtn = UIKit.Button({
            text = "进行中", variant = "gold", width = 72, height = 34, fontSize = 13, paddingHorizontal = 6,
            onClick = function()
                local ok, tier = State.ClaimMilestone(m.id)
                if ok and tier then
                    Audio.Play("quest")
                    Toast("达成" .. m.title .. " +" .. tier.coin .. "金", "success")
                    RefreshJournal()
                end
            end,
        })
        jrn_.mileRows[m.id] = { title = tLbl, sub = sLbl, btn = cBtn }
        mileKids[#mileKids + 1] = UI.Panel({
            width = "100%", height = 58, flexShrink = 0,
            flexDirection = "row", alignItems = "center", gap = 6,
            children = {
                UI.Panel({ width = 38, height = 38, flexShrink = 0, alignItems = "center", justifyContent = "center", children = { UIKit.NineSlice({ preset = "cell" }), icon } }),
                UI.Panel({ flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 2, children = { tLbl, sLbl } }),
                cBtn,
            },
        })
    end
    jrn_.goalBox = UI.Panel({
        width = "100%", height = 386, flexShrink = 0,
        flexDirection = "column", gap = 6,
        children = {
            curCard,
            UIKit.Divider(),
            mileTitle,
            UI.Panel({ width = "100%", flexDirection = "column", gap = 5, children = mileKids }),
        },
    })

    -- 2. 像素羊皮纸互动海图 + 工具栏 + 手册/拖船回家
    jrn_.mapInfo = Text("近海 · 海图 0/3", 13, UC.ink, true, false, { width = "100%", height = 22, textAlign = "center", overflow = "hidden" })
    jrn_.seaMap = Widgets.SeaMap({
        width = "100%",
        height = 248,
        onTapWorld = function(wx, wy)
            if jrn_.seaMap:IsPinMode() then
                local added = World.ToggleCustomPin(wx, wy)
                Audio.Play("map")
                Toast(added and "已添加地图旗标" or "已移除地图旗标")
                RefreshJournal()
            else
                Toast("先点插旗再轻触海面标点")
            end
        end,
    })
    local zOutBtn = UIKit.Button({ text = "-", variant = "wood", width = 26, height = 34, fontSize = 14, paddingHorizontal = 2, onClick = function() jrn_.seaMap:SetZoom(jrn_.seaMap:GetZoom() * 0.58); Audio.Play("click") end })
    local zInBtn  = UIKit.Button({ text = "+", variant = "wood", width = 26, height = 34, fontSize = 14, paddingHorizontal = 2, onClick = function() jrn_.seaMap:SetZoom(jrn_.seaMap:GetZoom() * 1.65); Audio.Play("click") end })
    jrn_.pinBtn = UIKit.Button({
        text = "插旗", variant = "wood", flexGrow = 1, flexBasis = 0, height = 34, fontSize = 11, paddingHorizontal = 2,
        onClick = function()
            jrn_.seaMap:SetPinMode(not jrn_.seaMap:IsPinMode())
            Audio.Play("click")
            RefreshJournal()
        end,
    })
    jrn_.warpBtn = UIKit.Button({
        text = "跃迁", variant = "gold", width = 42, height = 34, fontSize = 11, paddingHorizontal = 2,
        onClick = function()
            local litMap = (State.data.world and State.data.world.lighthouses) or {}
            local sel = jrn_.seaMap:GetSelectedLighthouse()
            if sel and litMap[sel.id] then
                ClosePopup()
                World.WarpToLighthouse(sel.id)
                return
            end
            for _, lh in ipairs(Config.World.lighthouses or {}) do
                if litMap[lh.id] then
                    ClosePopup()
                    World.WarpToLighthouse(lh.id)
                    return
                end
            end
            Toast("先在海域点亮1座古灯塔", "warning")
        end,
    })
    local bookBtn = UIKit.Button({
        text = "手册", variant = "wood", width = 42, height = 34, fontSize = 11, paddingHorizontal = 2,
        onClick = function() OpenPopup("handbook") end,
    })
    local towBtn = UIKit.Button({
        text = "返航", variant = "wood", width = 44, height = 34, fontSize = 11, paddingHorizontal = 2,
        onClick = function()
            ClosePopup()
            World.TowHome()
        end,
    })
    local mapLegend = Text("红X宝藏 · 灯塔跃迁 · ±缩放", 11, UC.inkDim, false, false, { width = "100%", height = 18, textAlign = "center", overflow = "hidden" })
    jrn_.mapBox = UI.Panel({
        width = "100%", height = 356, flexShrink = 0, visible = false,
        flexDirection = "column", alignItems = "center", justifyContent = "space-between", gap = 6,
        children = {
            jrn_.mapInfo,
            jrn_.seaMap,
            UI.Panel({
                width = "100%", height = 36, flexShrink = 0,
                flexDirection = "row", alignItems = "center", gap = 3,
                children = { zOutBtn, zInBtn, jrn_.pinBtn, jrn_.warpBtn, bookBtn, towBtn },
            }),
            mapLegend,
        },
    })

    -- 3/4. 图鉴纯图网格 (4x3 容纳10鱼/7作物)
    local gridPanel, cells = MakePureGrid(4, 3, function(slotIdx)
        if jrn_.entries[slotIdx] then
            jrn_.selIdx = slotIdx
            Audio.Play("click")
            RefreshJournal()
        end
    end)
    jrn_.cells = cells
    jrn_.dIcon = Widgets.Icon({ kind = "fish_sardine", size = 60 })
    jrn_.dName = Text("", 16, UC.ink, true, false, { width = "100%", height = 24, overflow = "hidden" })
    jrn_.dDesc = Text("", 13, UC.inkDim, false, false, { width = "100%", minHeight = 18, whiteSpace = "normal", lineHeight = 1.25 })
    jrn_.gridBox = UI.Panel({
        width = "100%", height = 356, flexShrink = 0, visible = false,
        flexDirection = "column", justifyContent = "space-between", gap = 10,
        children = {
            gridPanel,
            UIKit.Divider(),
            UI.Panel({
                width = "100%", height = 84, flexShrink = 0,
                flexDirection = "row", alignItems = "center", gap = 10,
                children = {
                    UI.Panel({
                        width = 72, height = 72, flexShrink = 0, alignItems = "center", justifyContent = "center",
                        children = { UIKit.GlowStage({ position = "absolute", width = 72, height = 72 }), jrn_.dIcon },
                    }),
                    UI.Panel({
                        flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 4,
                        children = { jrn_.dName, jrn_.dDesc },
                    }),
                },
            }),
        },
    })

    -- 5. 订单列表（含封面图标缩略图）
    local ordKids = {}
    for i = 1, 3 do
        local icon = Widgets.Icon({ kind = "fish_cooked", size = 48 })
        local title = Text("", 14, UC.ink, true, false, { width = "100%", height = 22, overflow = "hidden" })
        local reward = Text("", 12, UC.inkDim, false, false, { width = "100%", height = 18, overflow = "hidden" })
        local btn = UIKit.Button({
            text = "交付", variant = "gold", width = 76, height = 34, fontSize = 14, paddingHorizontal = 6,
            onClick = function()
                local ok, coin = Island.CompleteOrder(i)
                if ok then
                    Audio.Play("order_done",.74)
                    Toast("交付成功 +" .. coin .. "金币", "success")
                else
                    Toast(TX.lack, "warning")
                end
                RefreshJournal()
            end,
        })
        jrn_.orderRows[i] = { icon = icon, title = title, reward = reward, btn = btn }
        ordKids[#ordKids + 1] = UI.Panel({
            width = "100%", height = 76, flexShrink = 0, paddingHorizontal = 6,
            flexDirection = "row", alignItems = "center", gap = 10,
            children = {
                UI.Panel({
                    width = 56, height = 56, flexShrink = 0, alignItems = "center", justifyContent = "center",
                    children = { UIKit.NineSlice({ preset = "cell" }), icon },
                }),
                UI.Panel({
                    flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 3,
                    children = { title, reward },
                }),
                btn,
            },
        })
        if i < 3 then ordKids[#ordKids + 1] = UIKit.Divider() end
    end
    jrn_.orderBox = UI.Panel({
        width = "100%", height = 356, flexShrink = 0, visible = false,
        flexDirection = "column", justifyContent = "center", gap = 6,
        children = ordKids,
    })

    MakePopup("journal", "航海志", { jrn_.tabBar, jrn_.goalBox, jrn_.mapBox, jrn_.gridBox, jrn_.orderBox }, {
        height = 540,
        onOpen = RefreshJournal,
    })
end

-- ---------------------------------------------------------------------------
-- 5. 海上商人 & 沉船潜水弹窗
-- ---------------------------------------------------------------------------
local shop_ = { tab = 1, selIdx = 1, sellPage = 1, sellConfirmId = nil, cells = {}, entries = {} }

local function RefreshMerchant()
    local list = {}
    if shop_.tab == 1 then
        for i, s in ipairs(State.data.merchant.stock or {}) do
            list[#list + 1] = { idx = i, id = s.id, price = s.price, n = s.n, sold = s.sold }
        end
    else
        for _, id in ipairs(Config.ItemOrder) do
            local def = Config.Items[id]
            local cnt = State.Count(id)
            if def and (def.sell or 0) > 0 and id ~= "coin" and cnt > 0 then
                list[#list + 1] = { id = id, price = def.sell, n = cnt }
            end
        end
    end
    shop_.entries = list
    local totalPages = (shop_.tab == 2) and math.max(1, math.ceil(#list / 8)) or 1
    if shop_.sellPage > totalPages then shop_.sellPage = totalPages end
    local offset = (shop_.tab == 2) and ((shop_.sellPage - 1) * 8) or 0
    if shop_.selIdx > #list then shop_.selIdx = math.max(1, #list) end
    if shop_.selIdx <= offset or shop_.selIdx > offset + 8 then
        shop_.selIdx = math.min(#list, offset + 1)
    end
    if shop_.pageBar then
        shop_.pageBar:SetVisible(shop_.tab == 2 and #list > 8)
        shop_.pageBar:SetPage(shop_.sellPage, totalPages)
    end

    local greets = Config.Merchant.greetings or {}
    local talk = greets[((State.data.dayNight.day or 1) % math.max(1, #greets)) + 1] or "新鲜好货，随便挑！"
    local leftSec = math.max(0, math.floor(State.data.merchant.timer or 0))
    if shop_.npcTitle then
        shop_.npcTitle:SetText((Config.Merchant.name or "老海叔") .. (leftSec > 0 and string.format(" · 停泊 %ds", leftSec) or " · 海上行商"))
    end
    if shop_.npcTalk then
        shop_.npcTalk:SetText(talk)
    end
    shop_.coinLbl:SetText("持有金币：" .. State.Count("coin"))
    for i = 1, 8 do
        local c = shop_.cells[i]
        local ent = list[offset + i]
        if ent then
            c.icon:SetVisible(true)
            c.icon:SetKind(ent.id)
            c.icon:SetIconAlpha(ent.sold and 0.3 or 1)
            c.bg:SetPreset(((offset + i) == shop_.selIdx) and "cell_sel" or "cell")
            c.bg:SetSliceAlpha(1)
            c.count:SetText(ent.sold and "售罄" or ("×" .. ent.n))
            c.lockWrap:SetVisible(ent.sold == true)
        else
            c.icon:SetVisible(false)
            c.bg:SetPreset("cell")
            c.bg:SetSliceAlpha(0.35)
            c.count:SetText("")
            c.lockWrap:SetVisible(false)
        end
    end
    local cur = list[shop_.selIdx]
    if cur then
        if shop_.sellConfirmId ~= cur.id then shop_.sellConfirmId = nil end
        local def = Config.Items[cur.id]
        shop_.dIcon:SetKind(cur.id)
        shop_.dName:SetText((def and def.name or cur.id) .. " ×" .. cur.n)
        shop_.dDesc:SetText((shop_.tab == 1 and "售价 " or "回收 ") .. cur.price .. " 金币")
        shop_.actBtn:SetVisible(true)
        shop_.actBtn:SetText(shop_.tab == 1 and "购买" or "卖1个")
        local mReason = (cur.sold == true and "该商品已售罄")
            or ((shop_.tab == 1 and State.Count("coin") < cur.price) and string.format("金币不足(%d/%d)", State.Count("coin"), cur.price))
            or nil
        shop_.actBtn:SetDisabled(mReason ~= nil, mReason)
        if shop_.sellAllBtn then
            shop_.sellAllBtn:SetVisible(shop_.tab == 2 and (cur.n or 0) > 1)
            shop_.sellAllBtn:SetText((shop_.sellConfirmId == cur.id) and "确认全" or "全卖")
        end
    else
        shop_.sellConfirmId = nil
        shop_.dName:SetText("暂无货物")
        shop_.dDesc:SetText("可点击刷新货架或稍后再来")
        shop_.actBtn:SetVisible(false)
        if shop_.sellAllBtn then shop_.sellAllBtn:SetVisible(false) end
    end
end

local function BuildMerchant()
    shop_.tabBar = UIKit.TabBar({ "购买货物", "出售物资" }, function(idx)
        shop_.tab = idx; shop_.sellPage = 1; shop_.selIdx = 1; shop_.sellConfirmId = nil; shop_.tabBar:SetActive(idx)
        Audio.Play("click"); RefreshMerchant()
    end, 38)
    shop_.coinLbl = Text("持有金币：0", 13, UC.ink, true, false, { width = "100%", height = 20, textAlign = "right" })
    local gridPanel, cells = MakePureGrid(4, 2, function(slotIdx)
        local realIdx = ((shop_.tab == 2 and ((shop_.sellPage - 1) * 8) or 0)) + slotIdx
        if shop_.entries[realIdx] then shop_.selIdx = realIdx; Audio.Play("click"); RefreshMerchant() end
    end)
    shop_.cells = cells
    shop_.pageBar = UIKit.PageBar(
        function() if shop_.sellPage > 1 then shop_.sellPage = shop_.sellPage - 1; Audio.Play("click"); RefreshMerchant() end end,
        function()
            local tp = math.max(1, math.ceil(#shop_.entries / 8))
            if shop_.sellPage < tp then shop_.sellPage = shop_.sellPage + 1; Audio.Play("click"); RefreshMerchant() end
        end
    )
    shop_.pageBar:SetVisible(false)
    shop_.dIcon = Widgets.Icon({ kind = "coin", size = 54 })
    shop_.dName = Text("", 14, UC.ink, true, false, { width = "100%", height = 22, overflow = "hidden" })
    shop_.dDesc = Text("", 12, UC.inkDim, false, false, { width = "100%", height = 18, overflow = "hidden" })
    shop_.sellAllBtn = UIKit.Button({
        text = "全卖", variant = "red", width = 68, height = 36, fontSize = 13, paddingHorizontal = 4, visible = false,
        onClick = function()
            local cur = shop_.entries[shop_.selIdx]
            if not cur or shop_.tab ~= 2 then return end
            local def = Config.Items[cur.id]
            local risky = def and (def.cat == "tool" or def.cat == "equip" or (def.sell or 0) >= 20)
            if risky and shop_.sellConfirmId ~= cur.id then
                shop_.sellConfirmId = cur.id
                Toast("贵重/装备物资，再点确认全部出售")
                RefreshMerchant()
                return
            end
            shop_.sellConfirmId = nil
            local ok, earn = Island.SellItem(cur.id, cur.n)
            if ok then Audio.Play("coin"); Toast("全部售出 +" .. earn .. "金", "success") end
            RefreshMerchant()
        end,
    })
    shop_.actBtn = UIKit.Button({
        text = "购买", variant = "gold", width = 70, height = 36, fontSize = 13, paddingHorizontal = 4,
        onClick = function()
            local cur = shop_.entries[shop_.selIdx]
            if not cur then return end
            if shop_.tab == 1 then
                if Island.BuyMerchant(cur.idx) then Audio.Play("coin"); Toast("购买成功", "success") else Toast("金币不足", "warning") end
            else
                local ok, earn = Island.SellItem(cur.id, 1)
                if ok then Audio.Play("coin"); Toast("出售 +" .. earn .. "金", "success") end
            end
            RefreshMerchant()
        end,
    })
    shop_.refBtn = UIKit.Button({
        text = "刷新货架", variant = "wood", width = 96, height = 36, fontSize = 13, paddingHorizontal = 6,
        onClick = function()
            if AdService.inFlight then return end
            shop_.refBtn:SetDisabled(true, "视频加载中，请稍候")
            shop_.refBtn:SetText(TX.adLoading)
            AdService.ShowRewarded({
                placement = "refreshShop",
                onRestore = function()
                    shop_.refBtn:SetText("刷新货架")
                    shop_.refBtn:SetDisabled(false)
                end,
                onReward = function()
                    Island.RefreshMerchantStock()
                    Audio.Play("quest")
                    Toast("货架已刷新", "success")
                    RefreshMerchant()
                end,
                onLimit = function() Toast(TX.adLimit, "warning") end,
                onFail = function() Toast(TX.adFail, "warning") end,
            })
        end,
    })
    local dock = UI.Panel({
        width = "100%", height = 58, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 8,
        children = {
            UI.Panel({
                width = 58, height = 58, flexShrink = 0, alignItems = "center", justifyContent = "center",
                children = { UIKit.GlowStage({ position = "absolute", width = 58, height = 58 }), shop_.dIcon },
            }),
            UI.Panel({
                flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 3,
                children = { shop_.dName, shop_.dDesc },
            }),
        },
    })
    local actRow = UI.Panel({
        width = "100%", height = 38, flexShrink = 0,
        flexDirection = "row", alignItems = "center", justifyContent = "space-between", gap = 6,
        children = {
            shop_.refBtn,
            UI.Panel({
                flexDirection = "row", alignItems = "center", gap = 6,
                children = { shop_.sellAllBtn, shop_.actBtn },
            }),
        },
    })
    local npcArt = Widgets.Icon({ kind = "merchant", size = 50 })
    shop_.npcTitle = Text((Config.Merchant.name or "老海叔") .. " · 海上行商", 14, UC.ink, true, false, { width = "100%", height = 22 })
    shop_.npcTalk = Text("新鲜补给，随便挑！", 11, UC.inkDim, false, false, { width = "100%", height = 18, overflow = "hidden" })
    local npcStrip = UI.Panel({
        width = "100%", height = 60, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 10,
        children = {
            UI.Panel({
                width = 58, height = 58, flexShrink = 0, alignItems = "center", justifyContent = "center",
                children = { UIKit.GlowStage({ position = "absolute", width = 58, height = 58 }), npcArt },
            }),
            UI.Panel({
                flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 3,
                children = { shop_.npcTitle, shop_.npcTalk },
            }),
        },
    })
    MakePopup("merchant", "海上商人", { npcStrip, shop_.tabBar, shop_.coinLbl, gridPanel, shop_.pageBar, UIKit.Divider(), dock, actRow }, {
        height = 532,
        gap = 5,
        onOpen = function() shop_.sellConfirmId = nil; RefreshMerchant() end,
        onClose = function() AdService.CancelActive("popup_close") end,
    })
end

local function BuildDiveBar()
    diveOxBar_ = Widgets.StatBar({ color = { 86, 210, 245, 255 }, bg = { 18, 42, 68, 220 }, height = 10, width = 94 })
    diveOxLbl_ = Text("100%", 12, UC.text, true, true, { width = 54, height = 18 })
    diveInfoLbl_ = Text("深潜 0m · 鱼0 · 宝0/7", 12, UC.gold, true, true, { height = 18 })
    diveBar_ = UI.Panel({
        position = "absolute", top = U.edge + U.avatar + 66, left = U.edge,
        paddingHorizontal = 14, paddingVertical = 8,
        flexDirection = "column", gap = 4,
        children = {
            UIKit.NineSlice({ preset = "hud_pill" }),
            UI.Panel({
                flexDirection = "row", alignItems = "center", gap = 6,
                children = { Widgets.Icon({ kind = "dive_o2", size = 18 }), diveOxBar_, diveOxLbl_ },
            }),
            diveInfoLbl_,
        },
    })
    diveBar_:Hide()
    return diveBar_
end

-- ---------------------------------------------------------------------------
-- 6. 设置 / 更新公告 / 兑换码 / 2次红字重置 / 云存档失败 / 昏迷弹窗
-- ---------------------------------------------------------------------------
local set_ = {}

local function SettingRow(kind, label, key, onToggle)
    local tgl = UIKit.Toggle({
        checked = Prefs.data[key],
        onChange = function(_, checked)
            Prefs.Set(key, checked)
            Audio.Play("click")
            if onToggle then onToggle(checked) end
        end,
    })
    set_.toggles[key] = tgl
    return UI.Panel({
        width = "100%", height = 40, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 10, paddingHorizontal = 6,
        children = {
            Widgets.Icon({ kind = kind, size = 22 }),
            Text(label, 15, UC.ink, true, false, { flexGrow = 1 }),
            tgl,
        },
    })
end

local function RefreshSettings()
    for k, tgl in pairs(set_.toggles) do tgl:SetChecked(Prefs.data[k]) end
    local lStr = Save.status.localFailed and TX.saveFail or Save.FormatTime(Save.status.localSavedAt)
    local cStr = Save.status.cloudFailed and TX.saveFail or Save.FormatTime(Save.status.cloudSavedAt)
    set_.saveLbl:SetText("本地：" .. lStr .. " · 云端：" .. cStr)
    set_.saveLbl:SetFontColor((Save.status.localFailed or Save.status.cloudFailed) and UC.bad or UC.inkDim)
    RefreshUpdateDots()
end

local function BuildSettings()
    set_.toggles = {}
    set_.saveLbl = Text("本地：未保存 · 云端：未保存", 11, UC.inkDim, false, false, {
        width = "100%", height = 18, textAlign = "center", overflow = "hidden",
    })
    local saveBtn = UIKit.Button({
        text = "保存", variant = "wood", flexGrow = 1, flexBasis = 0, height = 36, fontSize = 14,
        onClick = function(w)
            w:SetDisabled(true, "正在保存存档，请稍候")
            Save.ManualSave(function(okL)
                w:SetDisabled(false)
                Toast(okL and TX.saveOk or TX.saveFail, okL and "success" or "warning")
                RefreshSettings()
            end)
        end,
    })
    local noteBtn = UIKit.Button({
        text = "公告", variant = "wood", flexGrow = 1, flexBasis = 0, height = 36, fontSize = 14, redDot = true,
        onClick = function()
            if UpdateNotes.MarkRead(Prefs.data) then Prefs.Save() end
            RefreshUpdateDots()
            OpenPopup("updateNotes")
        end,
    })
    local codeBtn = UIKit.Button({
        text = "兑换", variant = "wood", flexGrow = 1, flexBasis = 0, height = 36, fontSize = 14,
        onClick = function() OpenPopup("redeem") end,
    })
    local resetBtn = UIKit.Button({
        text = "重置", variant = "red", flexGrow = 1, flexBasis = 0, height = 36, fontSize = 14,
        onClick = function() OpenPopup("reset1") end,
    })
    local actionRow = UI.Panel({
        width = "100%", height = 38, flexShrink = 0, overflow = "visible",
        flexDirection = "row", gap = 6,
        children = { saveBtn, noteBtn, codeBtn, resetBtn },
    })
    local okBtn = UIKit.Button({
        text = "确定", variant = "gold", width = 148, height = 40, fontSize = 16, alignSelf = "center",
        onClick = function() Audio.Play("click"); ClosePopup() end,
    })

    local p = MakePopup("settings", "设置", {
        SettingRow("note", "音乐", "music", function() Audio.ApplyPrefs() end),
        UIKit.Divider(),
        SettingRow("speaker", "音效", "sfx", function() Audio.ApplyPrefs() end),
        UIKit.Divider(),
        SettingRow("heart", "悠闲模式", "casualMode", function(on) Toast(on and "生存消耗减半" or "标准生存模式") end),
        UIKit.Divider(),
        actionRow,
        set_.saveLbl,
        Text(Config.VERSION, 11, UC.inkDim, false, false, { width = "100%", height = 18, textAlign = "center" }),
        okBtn,
    }, { height = 376, gap = 6, onOpen = RefreshSettings })
    p.noteBtn = noteBtn
end

local function BuildUpdateNotes()
    local cards = {}
    for idx, entry in ipairs(UpdateNotes.entries) do
        local itemRows = {}
        for _, line in ipairs(entry.items) do
            itemRows[#itemRows + 1] = UI.Panel({
                width = "100%", flexDirection = "row", alignItems = "flex-start", gap = 6,
                children = {
                    Text("•", 13, UC.ink, true, false, { flexShrink = 0 }),
                    UI.Panel({
                        flexGrow = 1, flexBasis = 0, flexShrink = 1, minWidth = 0,
                        children = { Text(line, 13, UC.inkDim, false, false, { width = "100%", whiteSpace = "normal", lineHeight = 1.3 }) },
                    }),
                },
            })
        end
        local hdrKids = {
            Text(entry.date, 12, UC.inkDim, true, false),
            Text(entry.title, 15, UC.ink, true, false, { flexGrow = 1 }),
        }
        if idx == 1 then
            hdrKids[#hdrKids + 1] = Text("最新", 12, UC.bad, true, false)
        end
        cards[#cards + 1] = UI.Panel({
            width = "100%", flexDirection = "column", gap = 4, paddingVertical = 6,
            children = {
                UI.Panel({ width = "100%", flexDirection = "row", alignItems = "center", gap = 8, children = hdrKids }),
                UI.Panel({ width = "100%", flexDirection = "column", gap = 3, children = itemRows }),
                UIKit.Divider(),
            },
        })
    end
    local latest = UpdateNotes.Latest()
    local sumTxt = latest and ("最新 · " .. latest.date .. "（共 " .. #UpdateNotes.entries .. " 期）") or "暂无更新记录"
    local scroll = UI.ScrollView({
        width = "100%", flexGrow = 1, flexBasis = 0, minHeight = 0, scrollY = true, overflow = "hidden",
        children = cards,
    })
    local okBtn = UIKit.Button({
        text = "知道了", variant = "gold", width = 136, height = 38, alignSelf = "center",
        onClick = ClosePopup,
    })
    MakePopup("updateNotes", "更新公告", {
        Text(sumTxt, 13, UC.ink, true, false, { width = "100%", height = 20, textAlign = "center" }),
        UIKit.Divider(),
        scroll,
        okBtn,
    }, { height = 410 })
end

local function BuildRedeem()
    local inputBox = UI.TextField({
        width = "100%", height = 38, placeholder = "输入礼包兑换码",
        backgroundColor = UC.parchmentDeep, fontColor = UC.ink, borderRadius = 8, paddingHorizontal = 10,
    })
    local statusLbl = Text("区分字母无效，可领漂流礼包", 13, UC.inkDim, false, false, {
        width = "100%", height = 22, textAlign = "center", overflow = "hidden",
    })
    local goBtn = UIKit.Button({
        text = "兑换", variant = "gold", flexGrow = 1, flexBasis = 0, height = 38,
        onClick = function()
            local raw = (inputBox.GetText and inputBox:GetText()) or inputBox.props.text or ""
            local code = string.upper((raw:gsub("%s+", "")))
            local cfg = Config.RedeemCodes[code]
            if not cfg then
                statusLbl:SetText("兑换码无效")
                statusLbl:SetFontColor(UC.bad)
                return
            end
            if State.data.redeemedCodes[code] then
                statusLbl:SetText("该兑换码已领取")
                statusLbl:SetFontColor(UC.bad)
                return
            end
            State.data.redeemedCodes[code] = true
            for _, it in ipairs(cfg.items) do State.AddItem(it[1], it[2]) end
            Audio.Play("quest")
            statusLbl:SetText("领取成功：" .. cfg.desc)
            statusLbl:SetFontColor(UC.good)
            Save.SaveLocal()
        end,
    })
    local backBtn = UIKit.Button({
        text = "返回", variant = "wood", flexGrow = 1, flexBasis = 0, height = 38,
        onClick = function() OpenPopup("settings") end,
    })
    MakePopup("redeem", "礼包兑换", {
        inputBox,
        statusLbl,
        UI.Panel({ width = "100%", height = 40, flexShrink = 0, flexDirection = "row", gap = 10, children = { backBtn, goBtn } }),
    }, { height = 224 })
end

local function BuildResetModals()
    MakePopup("reset1", "重置确认", {
        Text("危险警告（1/2）", 17, UC.bad, true, false, { width = "100%", height = 26, textAlign = "center" }),
        Text("此操作将清除本地与云端存档，且无法恢复", 13, UC.bad, false, false, { width = "100%", minHeight = 36, whiteSpace = "normal", textAlign = "center" }),
        UI.Panel({
            width = "100%", height = 40, flexShrink = 0, flexDirection = "row", gap = 10,
            children = {
                UIKit.Button({ text = "取消", variant = "wood", flexGrow = 1, flexBasis = 0, height = 38, onClick = function() OpenPopup("settings") end }),
                UIKit.Button({ text = "继续重置", variant = "red", flexGrow = 1, flexBasis = 0, height = 38, onClick = function() OpenPopup("reset2") end }),
            },
        }),
    }, { height = 220, noClose = true })

    MakePopup("reset2", "最后确认", {
        Text("最终红色警告（2/2）", 17, UC.bad, true, false, { width = "100%", height = 26, textAlign = "center" }),
        Text("点击彻底清空后将立即从零开始，绝无撤销机会", 13, UC.bad, true, false, { width = "100%", minHeight = 36, whiteSpace = "normal", textAlign = "center" }),
        UI.Panel({
            width = "100%", height = 40, flexShrink = 0, flexDirection = "row", gap = 10,
            children = {
                UIKit.Button({ text = "取消保留", variant = "wood", flexGrow = 1, flexBasis = 0, height = 38, onClick = ClosePopup }),
                UIKit.Button({
                    text = "彻底清空", variant = "red", flexGrow = 1, flexBasis = 0, height = 38,
                    onClick = function()
                        Dive.active = false
                        Save.ResetAll()
                        World.Init()
                        DayNight.SnapWeather()
                        ClosePopup()
                        Toast("已重置存档", "success")
                    end,
                }),
            },
        }),
    }, { height = 220, noClose = true })
end

local function BuildCloudFail()
    local newBtn
    local cfConfirm = false
    newBtn = UIKit.Button({
        text = "开始新档", variant = "red", flexGrow = 1, flexBasis = 0, height = 38,
        onClick = function()
            if not cfConfirm then
                cfConfirm = true
                newBtn:SetText("确认新档")
                Toast("再点一次清空当前云败残留")
                return
            end
            cfConfirm = false
            newBtn:SetText("开始新档")
            if not State.playing then
                Dive.active = false
                Save.ResetAll()
                World.Init()
                DayNight.SnapWeather()
            end
            ClosePopup()
        end,
    })
    MakePopup("cloudFail", TX.cloudFailTitle, {
        UI.Panel({
            width = 84, height = 84, alignSelf = "center", alignItems = "center", justifyContent = "center",
            children = { UIKit.GlowStage({ position = "absolute", width = 84, height = 84 }), Widgets.Icon({ kind = "alert", size = 56 }) },
        }),
        Text(TX.cloudFailDesc, 14, UC.inkDim, false, false, { width = "100%", minHeight = 36, whiteSpace = "normal", textAlign = "center" }),
        UI.Panel({
            width = "100%", height = 40, flexShrink = 0, flexDirection = "row", gap = 10,
            children = {
                newBtn,
                UIKit.Button({
                    text = "重试读取", variant = "gold", flexGrow = 1, flexBasis = 0, height = 38,
                    onClick = function()
                        ClosePopup()
                        Save.StartupSync()
                    end,
                }),
            },
        }),
    }, { height = 290, noClose = true, onOpen = function() cfConfirm = false; newBtn:SetText("开始新档") end })
end

local function BuildDeath()
    local adBtn
    local adIdle = "满血复活"
    adBtn = UIKit.Button({
        text = adIdle, variant = "gold", flexGrow = 1, flexBasis = 0, height = 40,
        onClick = function()
            if AdService.inFlight then return end
            adBtn:SetDisabled(true, "视频加载中，请稍候")
            adBtn:SetText(TX.adLoading)
            AdService.ShowRewarded({
                placement = "revive",
                onRestore = function()
                    adBtn:SetText(adIdle)
                    adBtn:SetDisabled(false)
                end,
                onReward = function()
                    State.Revive(true)
                    ClosePopup()
                end,
                onLimit = function() Toast(TX.adLimit, "warning") end,
                onFail = function() Toast(TX.adFail, "warning") end,
            })
        end,
    })
    local freeBtn = UIKit.Button({
        text = TX.revive, variant = "wood", flexGrow = 1, flexBasis = 0, height = 40,
        onClick = function()
            AdService.CancelActive("free_revive")
            local lost = State.Revive(false)
            ClosePopup()
            Toast((lost and lost > 0) and string.format("老海叔救回！遗落%d份散料", lost) or "老海叔救回！享90秒休整保护", "info")
        end,
    })
    MakePopup("dead", TX.deadTitle, {
        UI.Panel({
            width = 84, height = 84, alignSelf = "center", alignItems = "center", justifyContent = "center",
            children = { UIKit.GlowStage({ position = "absolute", width = 84, height = 84 }), Widgets.Icon({ kind = "merchant", size = 56 }) },
        }),
        Text(TX.deadDesc, 14, UC.inkDim, false, false, { width = "100%", minHeight = 36, whiteSpace = "normal", textAlign = "center" }),
        UI.Panel({
            width = "100%", height = 42, flexShrink = 0, flexDirection = "row", gap = 10,
            children = { freeBtn, adBtn },
        }),
    }, { height = 296, noClose = true, onClose = function() AdService.CancelActive("popup_close") end })
end

-- ---------------------------------------------------------------------------
-- 10. 角色状态详览弹窗（点击左上头像与状态栏打开）
-- ---------------------------------------------------------------------------
local st_ = { bars = {}, vals = {}, tags = {}, eqIcons = {}, eqLbls = {} }
local EQUIP_SLOTS = {
    { key = "head",  label = "头部", fallback = "equip_straw_hat" },
    { key = "body",  label = "身体", fallback = "equip_raincoat" },
    { key = "charm", label = "饰品", fallback = "equip_coral_charm" },
}

local function VitalTag(v)
    if v >= 80 then return "充沛", UC.good end
    if v >= 50 then return "正常", UC.inkDim end
    if v >= 25 then return "偏低", UC.goldDeep end
    return "告急", UC.bad
end

local function RefreshStatus()
    local d = State.data
    local mx = Config.Survival.max
    local vh = Config.Vehicles[d.raft.vehicle or 1]
    local zone = World.GetSeaZone()
    local zName = (zone == "far" and "远海") or (zone == "mid" and "中海") or "近海"
    st_.titleInfo:SetText(string.format("漂流少女 · Lv.%d", d.level))
    st_.expInfo:SetText(string.format("经验 %d/%d · %s %d格", d.xp, State.XPNeed(d.level), vh and vh.name or "小木筏", State.TileCount()))
    st_.raftInfo:SetText(string.format("航速 %.1fm/s · 舒适%d · %s", Build.GetSpeedBonus(), State.GetComfort(), zName))
    local uid = AdminAccess.GetCurrentUserId()
    st_.uidInfo:SetText(uid and ("UID " .. uid) or "UID 未登录")

    local vals = { hp = d.hp, water = d.water, food = d.food }
    for k, v in pairs(vals) do
        local n = math.floor(v + 0.5)
        st_.bars[k]:SetValue(v / mx)
        st_.vals[k]:SetText(n .. "/" .. mx)
        local txt, col = VitalTag(v)
        st_.tags[k]:SetText(txt)
        st_.tags[k]:SetFontColor(col)
    end

    local temp = d.temp or 24
    local wet = math.floor((d.wet or 0) + 0.5)
    if st_.tempMeter then st_.tempMeter:SetTemp(temp) end
    if st_.tempInfo then
        st_.tempInfo:SetText(string.format("体温 %.1f°C · 潮湿 %d%%", temp, wet))
    end

    local eq = d.equip or {}
    for _, sl in ipairs(EQUIP_SLOTS) do
        local itemId = eq[sl.key]
        local icon = st_.eqIcons[sl.key]
        local lbl = st_.eqLbls[sl.key]
        if itemId and Config.Items[itemId] then
            icon:SetKind(Config.Items[itemId].icon or itemId)
            icon:SetIconAlpha(1)
            lbl:SetText(Config.Items[itemId].name)
        else
            icon:SetKind(sl.fallback)
            icon:SetIconAlpha(0.24)
            lbl:SetText(sl.label .. "(空)")
        end
    end

    local eff = State.GetEffects()
    local effList = {}
    if eff.hot then effList[#effList + 1] = "偏热:加速缺水" end
    if eff.cold then effList[#effList + 1] = "寒冷:加速耗饱" end
    if eff.soaked then effList[#effList + 1] = "潮湿:降温加重" end
    if eff.sick then effList[#effList + 1] = "反胃:需薄荷/凉茶" end
    if eff.protected then effList[#effList + 1] = "休整保护:半耗免鲨" end
    if eff.satiated then effList[#effList + 1] = "饱足:经验+10%" end
    if (eff.comfortMit or 0) > 0 then
        effList[#effList + 1] = string.format("舒适减耗-%d%%", math.floor(eff.comfortMit * 100 + 0.5))
    end
    if eff.thirsty then effList[#effList + 1] = "口渴:航速-25%" end
    if eff.hungry then effList[#effList + 1] = "饥饿:打捞变慢" end
    if eff.storm then effList[#effList + 1] = "风暴:下锚防漂"
    elseif eff.raining then effList[#effList + 1] = "雨天:水耗-40%" end
    if (d.raft.vehicle or 1) >= 4 and (d.raft.fuel or 0) > 0 then
        effList[#effList + 1] = string.format("蒸汽加速 %ds", math.ceil(d.raft.fuel))
    end
    if eff.darkNight then effList[#effList + 1] = "夜暗:点暖光灯笼" end
    if eff.casual then effList[#effList + 1] = "悠闲:半耗" end
    if State.IsDoubleSalvage() then effList[#effList + 1] = "双倍打捞中" end
    if #effList == 0 then effList[1] = "状态平稳（保持>80获经验加成）" end
    st_.effLbl:SetText(table.concat(effList, " · "))

    if st_.fuelBtn then
        st_.fuelBtn:SetVisible((d.raft.vehicle or 1) >= 4)
    end

    local cat = d.cat or {}
    st_.catLbl:SetText(string.format("%s · 心情%d/20", cat.name or "橘子", cat.mood or 10))
end

local function BuildStatus()
    local heroArt = Widgets.Icon({ kind = "heroine", size = 54 })
    st_.titleInfo = Text("漂流少女 · Lv.1", 15, UC.ink, true, false, { width = "100%", height = 22 })
    st_.expInfo = Text("", 11, UC.inkDim, false, false, { width = "100%", height = 18, overflow = "hidden" })
    st_.raftInfo = Text("", 11, UC.inkDim, false, false, { width = "100%", height = 18, overflow = "hidden" })
    st_.uidInfo = Text("", 11, UC.inkDim, false, false, { width = "100%", height = 18, overflow = "hidden" })
    local header = UI.Panel({
        width = "100%", height = 82, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 10,
        children = {
            UI.Panel({
                width = 64, height = 64, flexShrink = 0, alignItems = "center", justifyContent = "center",
                children = { UIKit.GlowStage({ position = "absolute", width = 64, height = 64 }), heroArt },
            }),
            UI.Panel({
                flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 3,
                children = { st_.titleInfo, st_.expInfo, st_.raftInfo, st_.uidInfo },
            }),
        },
    })

    local function DetailRow(key, iconKind, label, c1, c2)
        local bar = Widgets.StatBar({ width = 88, height = 11, color = c1, color2 = c2, initial = 1 })
        local vLbl = Text("100/100", 11, UC.ink, true, false, { width = 64, textAlign = "right" })
        local tLbl = Text("充沛", 12, UC.good, true, false, { width = 36, textAlign = "right" })
        st_.bars[key], st_.vals[key], st_.tags[key] = bar, vLbl, tLbl
        return UI.Panel({
            width = "100%", height = 24, flexShrink = 0,
            flexDirection = "row", alignItems = "center", gap = 4,
            children = {
                Widgets.Icon({ kind = iconKind, size = 18 }),
                Text(label, 12, UC.ink, true, false, { width = 32 }),
                bar, vLbl, tLbl,
            },
        })
    end

    st_.tempInfo = Text("体温 24.0°C · 潮湿 0%", 12, UC.ink, true, false, { width = "100%", height = 19, overflow = "hidden" })
    st_.tempMeter = Widgets.TempMeter({ width = "100%", height = 14 })

    local eqRowKids = {}
    for _, sl in ipairs(EQUIP_SLOTS) do
        local ic = Widgets.Icon({ kind = sl.fallback, size = 34 })
        local lb = Text(sl.label .. "(空)", 11, UC.inkDim, false, false, { width = "100%", height = 17, textAlign = "center", overflow = "hidden" })
        st_.eqIcons[sl.key] = ic
        st_.eqLbls[sl.key] = lb
        eqRowKids[#eqRowKids + 1] = UI.Panel({
            flexGrow = 1, flexBasis = 0, height = 64, flexShrink = 0,
            flexDirection = "column", alignItems = "center", justifyContent = "center", gap = 2,
            onClick = function()
                local curId = State.data.equip and State.data.equip[sl.key]
                if curId then
                    State.UnequipSlot(sl.key)
                    Audio.Play("equip")
                    Toast("已卸下 " .. (Config.Items[curId] and Config.Items[curId].name or curId))
                    RefreshStatus()
                else
                    OpenBagTarget("equip", nil)
                end
            end,
            children = {
                UI.Panel({
                    width = 42, height = 42, alignItems = "center", justifyContent = "center",
                    children = { UIKit.NineSlice({ preset = "cell" }), ic },
                }),
                lb,
            },
        })
    end
    local eqRow = UI.Panel({
        width = "100%", height = 66, flexShrink = 0,
        flexDirection = "row", gap = 6, children = eqRowKids,
    })

    st_.effLbl = Text("", 12, UC.inkDim, false, false, { width = "100%", minHeight = 32, whiteSpace = "normal", lineHeight = 1.24 })

    st_.catLbl = Text("", 11, UC.ink, true, false, { flexGrow = 1, flexBasis = 0, overflow = "hidden" })
    local petBtn = UIKit.Button({
        text = "抚摸", variant = "gold", width = 68, height = 30, fontSize = 13, paddingHorizontal = 6,
        onClick = function()
            local _, gift = Island.PetCat()
            Audio.Play("cat")
            WorldRender.TriggerCatBubble("fish_sardine")
            if gift == "happy" then
                Toast("橘子蹭了蹭你的手（心情+1）", "success")
            else
                Toast("橘子递给你 " .. Config.Items[gift].name .. "×2", "success")
            end
            RefreshStatus()
        end,
    })
    local catRow = UI.Panel({
        width = "100%", height = 38, flexShrink = 0,
        flexDirection = "row", alignItems = "center", gap = 8,
        children = { Widgets.Icon({ kind = "cat", size = 30 }), st_.catLbl, petBtn },
    })

    local supplyBtn = UIKit.Button({
        text = "背包补给", variant = "wood", flexGrow = 1, flexBasis = 0, height = 36, fontSize = 13, paddingHorizontal = 4,
        onClick = function()
            OpenBagTarget("food", nil)
        end,
    })
    st_.fuelBtn = UIKit.Button({
        text = "添柴加速", variant = "gold", flexGrow = 1, flexBasis = 0, height = 36, fontSize = 13, paddingHorizontal = 4, visible = false,
        onClick = function()
            local ok, reason = State.AddFuel()
            if ok then
                Audio.Play("build")
                Toast("蒸汽加速120秒！", "success")
                RefreshStatus()
            elseif reason == "lack" then
                Toast("需要木材×3 添柴", "warning")
            end
        end,
    })
    local closeBtn = UIKit.Button({
        text = "关闭", variant = "gold", flexGrow = 1, flexBasis = 0, height = 36, fontSize = 13, paddingHorizontal = 4,
        onClick = ClosePopup,
    })

    MakePopup("status", "角色状态", {
        header,
        UIKit.Divider(),
        DetailRow("hp", "heart", "生命", UC.hp, UC.hp2),
        DetailRow("water", "drop", "水分", UC.water, UC.water2),
        DetailRow("food", "food", "饱食", UC.food, UC.food2),
        st_.tempInfo,
        st_.tempMeter,
        UIKit.Divider(),
        eqRow,
        st_.effLbl,
        UIKit.Divider(),
        catRow,
        UI.Panel({ width = "100%", height = 38, flexShrink = 0, flexDirection = "row", gap = 6, children = { supplyBtn, st_.fuelBtn, closeBtn } }),
    }, { height = 528, gap = 5, onOpen = RefreshStatus })
end

-- ---------------------------------------------------------------------------
-- 10b. 状态解法卡 / 生存手册 / 座驾升阶贺卡
-- ---------------------------------------------------------------------------
local sg_ = { kind = "calm" }
local HANDBOOK_ROWS = {
    { icon = "status_hot",  title = "烈日防暑", tip = "戴草帽/搭遮阳伞/喝凉茶" },
    { icon = "status_cold", title = "寒夜保暖", tip = "穿羊毛大衣/守烤架取暖" },
    { icon = "status_wet",  title = "雨暴防潮", tip = "穿雨衣遮挡，防体温骤降" },
    { icon = "status_sick", title = "生食反胃", tip = "熟食不反胃；饮海草凉茶解" },
}

local function ApplyStatusGuide(kind)
    sg_.kind = kind or "calm"
    local g = (Config.StatusGuides and Config.StatusGuides[sg_.kind]) or (Config.StatusGuides and Config.StatusGuides.calm)
    if not g or not sg_.title then return end
    local iconMap = { lowHp = "heart", hot = "status_hot", cold = "status_cold", wet = "status_wet", sick = "status_sick", thirsty = "cup_freshwater", hungry = "fish_cooked", calm = "compass" }
    sg_.icon:SetKind(iconMap[sg_.kind] or "compass")
    sg_.title:SetText(g.title)
    sg_.desc:SetText(g.desc)
    sg_.fix:SetText("解法：" .. g.fix)
    sg_.ctaBtn:SetText(g.cta or "确定")
    sg_.action = g.action
end

function Hud.OpenStatusGuide(kind)
    local eff = State.GetEffects()
    if not kind then
        if eff.lowHp then kind = "lowHp"
        elseif eff.sick then kind = "sick"
        elseif eff.hot then kind = "hot"
        elseif eff.cold then kind = "cold"
        elseif eff.soaked then kind = "wet"
        elseif eff.thirsty then kind = "thirsty"
        elseif eff.hungry then kind = "hungry"
        else kind = "calm" end
    end
    ApplyStatusGuide(kind)
    OpenPopup("statusGuide")
end

local function BuildStatusGuide()
    sg_.icon = Widgets.Icon({ kind = "status_hot", size = 72 })
    sg_.title = Text("状态提示", 16, UC.ink, true, false, { width = "100%", height = 24, textAlign = "center", overflow = "hidden" })
    sg_.desc = Text("", 13, UC.inkDim, false, false, { width = "100%", height = 20, textAlign = "center", overflow = "hidden" })
    sg_.fix = Text("", 13, UC.ink, true, false, { width = "100%", height = 20, textAlign = "center", overflow = "hidden" })
    sg_.ctaBtn = UIKit.Button({
        text = "去处理", variant = "gold", flexGrow = 1, flexBasis = 0, height = 38,
        onClick = function()
            local act = sg_.action
            ClosePopup()
            if act == "craft_tea" then
                OpenBuildTarget("craft", "herbal_tea")
            elseif act == "status" then
                OpenPopup("status")
            elseif act == "bag_food" then
                OpenBagTarget("food", nil)
            elseif act == "map" then
                OpenJournalTab(2)
            end
        end,
    })
    local bookBtn = UIKit.Button({
        text = "手册", variant = "wood", width = 74, height = 38,
        onClick = function() OpenPopup("handbook") end,
    })
    MakePopup("statusGuide", "状态解法", {
        UI.Panel({
            width = 92, height = 92, alignSelf = "center", alignItems = "center", justifyContent = "center",
            children = { UIKit.GlowStage({ position = "absolute", width = 92, height = 92 }), sg_.icon },
        }),
        sg_.title,
        sg_.desc,
        sg_.fix,
        UI.Panel({ width = "100%", height = 40, flexShrink = 0, flexDirection = "row", gap = 8, children = { bookBtn, sg_.ctaBtn } }),
    }, { height = 296, gap = 6 })
end

local function BuildHandbook()
    local rows = {}
    for _, r in ipairs(HANDBOOK_ROWS) do
        rows[#rows + 1] = UI.Panel({
            width = "100%", height = 48, flexShrink = 0,
            flexDirection = "row", alignItems = "center", gap = 8,
            children = {
                UI.Panel({ width = 42, height = 42, flexShrink = 0, alignItems = "center", justifyContent = "center", children = { UIKit.NineSlice({ preset = "cell" }), Widgets.Icon({ kind = r.icon, size = 32 }) } }),
                UI.Panel({
                    flexGrow = 1, flexBasis = 0, minWidth = 0, flexDirection = "column", gap = 2,
                    children = {
                        Text(r.title, 13, UC.ink, true, false, { width = "100%", height = 20, overflow = "hidden" }),
                        Text(r.tip, 12, UC.inkDim, false, false, { width = "100%", height = 19, overflow = "hidden" }),
                    },
                }),
            },
        })
    end
    MakePopup("handbook", "生存手册", {
        UI.Panel({
            width = 88, height = 88, alignSelf = "center", alignItems = "center", justifyContent = "center",
            children = { UIKit.GlowStage({ position = "absolute", width = 88, height = 88 }), Widgets.Icon({ kind = "compass", size = 64 }) },
        }),
        UI.Panel({ width = "100%", height = 212, flexShrink = 0, flexDirection = "column", gap = 6, children = rows }),
        UIKit.Button({ text = "关闭", variant = "gold", width = 120, height = 38, alignSelf = "center", onClick = ClosePopup }),
    }, { height = 446, gap = 8 })
end

local vs_ = {}
function Hud.ShowVesselShowcase(vDef)
    if not vs_.icon or not vDef then return end
    local id = vDef.id or 2
    vs_.icon:SetKind("vehicle_" .. math.max(2, math.min(8, id)))
    vs_.name:SetText(vDef.name or "新座驾")
    vs_.info:SetText(string.format("航速 %.1fm/s · %d层甲板 · 视野 %.0fm", vDef.speed or 3, vDef.decks or 1, vDef.camMeters or 15))
    OpenPopup("vesselUp")
end

local function BuildVesselShowcase()
    vs_.icon = Widgets.Icon({ kind = "vehicle_2", size = 84 })
    vs_.name = Text("大帆竹筏", 17, UC.ink, true, false, { width = "100%", height = 25, textAlign = "center" })
    vs_.info = Text("航速提升 · 航行更稳健", 13, UC.inkDim, false, false, { width = "100%", height = 20, textAlign = "center" })
    MakePopup("vesselUp", "座驾升阶", {
        UI.Panel({
            width = 104, height = 104, alignSelf = "center", alignItems = "center", justifyContent = "center",
            children = { UIKit.GlowStage({ position = "absolute", width = 104, height = 104 }), vs_.icon },
        }),
        vs_.name,
        vs_.info,
        UIKit.Button({ text = "启航", variant = "gold", width = 120, height = 38, alignSelf = "center", onClick = ClosePopup }),
    }, { height = 286, gap = 8 })
end

-- ---------------------------------------------------------------------------
-- HUD 主体（像素航海暖木风控件全面升级）
-- ---------------------------------------------------------------------------
local statusChipIcon_, statusChipLbl_, lastStatusChip_ = nil, nil, ""
local statusBarPanel_ = nil

local function BuildTopLeft()
    local avatarRing = UI.Panel({
        width = U.avatar, height = U.avatar, pointerEvents = "none",
        flexDirection = "column", alignItems = "center", justifyContent = "center",
        children = {
            Widgets.Icon({ kind = "heroine", size = U.avatar - 12 }),
            UIKit.NineSlice({ preset = "avatar_frame", fit = true }),
        },
    })
    lvLabel_ = Text("Lv.1", 11, UC.ink, true, false, { pointerEvents = "none" })
    local lvBadge = UI.Panel({
        position = "absolute", bottom = -6, left = (U.avatar - 42) / 2,
        width = 42, height = 18, pointerEvents = "none",
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        children = { UIKit.NineSlice({ preset = "btn_gold" }), lvLabel_ },
    })
    avatarBox_ = UI.Panel({
        width = U.avatar, height = U.avatar, flexDirection = "column", pointerEvents = "none",
        children = { avatarRing, lvBadge },
    })
    local function StatRow(key, kind, c1, c2, warnT, critT)
        local bar = Widgets.StatBar({ width = 44, height = 10, color = c1, color2 = c2, initial = 1, warnThresh = warnT, critThresh = critT })
        local valLbl = Text("100", 11, UC.text, true, true, { width = 32, height = 17, textAlign = "right", overflow = "hidden" })
        bars_[key] = bar
        bars_[key .. "Lbl"] = valLbl
        bars_[key .. "Last"] = "100"
        return UI.Panel({
            height = 17, flexDirection = "row", alignItems = "center", gap = 3, pointerEvents = "none",
            children = { Widgets.Icon({ kind = kind, size = 14 }), bar, valLbl },
        })
    end
    local plate = UI.Panel({
        paddingVertical = 4, paddingLeft = 6, paddingRight = 6, pointerEvents = "none",
        flexDirection = "column", gap = 1,
        children = {
            UIKit.NineSlice({ preset = "hud_pill" }),
            StatRow("hp", "heart", UC.hp, UC.hp2, 0.50, 0.30),
            StatRow("water", "drop", UC.water, UC.water2, 0.35, 0.25),
            StatRow("food", "food", UC.food, UC.food2, 0.35, 0.25),
        },
    })
    local vitalsRow = UI.Panel({
        flexDirection = "row", alignItems = "center", gap = 6, pointerEvents = "none",
        children = { avatarBox_, plate },
    })

    statusChipIcon_ = Widgets.Icon({ kind = "compass", size = 14 })
    statusChipLbl_ = Text("24°C · 状态平稳", 11, UC.text, true, true, { height = 18, overflow = "hidden" })
    toast_.statusBarBg = UIKit.NineSlice({ preset = "hud_pill" })
    statusBarPanel_ = UI.Panel({
        height = 24, paddingHorizontal = 10, alignSelf = "flex-start",
        flexDirection = "row", alignItems = "center", gap = 4,
        onClick = function(_, e)
            if e and e.StopPropagation then e:StopPropagation() end
            Audio.Play("click")
            Hud.OpenStatusGuide()
        end,
        children = {
            toast_.statusBarBg,
            statusChipIcon_,
            statusChipLbl_,
        },
    })

    return UI.Panel({
        position = "absolute", top = U.edge, left = U.edge,
        flexDirection = "column", alignItems = "flex-start", gap = 8,
        onClick = function()
            Audio.Play("click")
            Bounce(avatarBox_, 1.12)
            OpenPopup("status")
        end,
        children = { vitalsRow, statusBarPanel_ },
    })
end

local function BuildTopRight()
    local children = { UIKit.NineSlice({ preset = "hud_pill" }) }
    for _, id in ipairs(Config.HudResources) do
        local icon = Widgets.Icon({ kind = Config.Items[id].icon, size = 15 })
        local label = Text("0", 12, UC.text, true, true, { minWidth = 14 })
        resIcons_[id], resLabels_[id] = icon, label
        children[#children + 1] = UI.Panel({
            flexDirection = "row", alignItems = "center", gap = 3,
            children = { icon, label },
        })
    end
    local pill = UI.Panel({
        height = 34, paddingHorizontal = 18,
        flexDirection = "row", alignItems = "center", gap = 5,
        onClick = function() OpenPopup("bag") end,
        children = children,
    })
    btnGear_ = Widgets.RoundButton({ kind = "gear", size = 38, redDot = true, onClick = function() OpenPopup("settings") end })
    btnMap_ = Widgets.RoundButton({ kind = "compass", size = 36, onClick = function()
        if World.OnPalm() then OpenPopup("palmMap") else OpenJournalTab(2) end
    end })
    local kids = {
        pill,
        UI.Panel({ flexDirection = "row", gap = 8, children = { btnMap_, btnGear_ } }),
    }
    btnAdmin_ = nil
    if AdminAccess.IsAdmin() then
        btnAdmin_ = UIKit.Button({
            id = "adminConsoleEntry",
            text = "调试",
            variant = "red",
            width = 62,
            height = 28,
            fontSize = 12,
            paddingHorizontal = 6,
            onClick = function()
                if AdminAccess.IsAdmin() then OpenPopup("devConsole") end
            end,
        })
        kids[#kids + 1] = btnAdmin_
    end
    return UI.Panel({
        position = "absolute", top = U.edge + U.capsuleReserve, right = U.edge,
        flexDirection = "column", alignItems = "flex-end", gap = 6,
        children = kids,
    })
end

local function BuildQuest()
    questTitle_ = Text("", 15, UC.ink, true, false)
    questDesc_ = Text("", 13, UC.inkDim, false, false)
    questCheck_ = Widgets.Icon({ kind = "check", size = 16 })
    questCheck_:Hide()
    dayLabel_ = Text("第1天 · 昼 · 晴", 11, UC.text, true, true)
    local dayPill = UI.Panel({
        height = 24, paddingHorizontal = 18, alignSelf = "flex-start",
        flexDirection = "row", alignItems = "center", justifyContent = "center",
        children = { UIKit.NineSlice({ preset = "hud_pill" }), dayLabel_ },
    })
    questPanel_ = UI.Panel({
        minWidth = 194, paddingVertical = 10, paddingHorizontal = 26,
        flexDirection = "column", gap = 3,
        onClick = function() OpenJournalTab(1) end,
        children = {
            UIKit.NineSlice({ preset = "quest_scroll" }),
            UI.Panel({
                flexDirection = "row", alignItems = "center", gap = 5,
                children = { Widgets.Icon({ kind = "alert", size = 16 }), questTitle_ },
            }),
            UI.Panel({
                flexDirection = "row", alignItems = "center", gap = 5, paddingLeft = 2,
                children = { Widgets.Icon({ kind = "diamond", size = 11 }), questDesc_, questCheck_ },
            }),
        },
    })
    questWrap_ = UI.Panel({
        position = "absolute", top = U.edge + U.avatar + 38, left = U.edge,
        flexDirection = "column", gap = 5,
        children = { dayPill, questPanel_ },
    })
    return questWrap_
end

local STATUS_BADGE_META = {
    lowHp   = { icon = "heart",       label = "低血", color = { 216, 54, 58 },  urgent = true },
    sick    = { icon = "status_sick", label = "生病", color = { 132, 178, 56 }, urgent = true },
    thirsty = { icon = "drop",        label = "脱水", color = { 46, 150, 224 }, urgent = true },
    hungry  = { icon = "food",        label = "挨饿", color = { 226, 138, 38 }, urgent = true },
    hot     = { icon = "status_hot",  label = "过热", color = { 224, 88, 42 },  urgent = true },
    cold    = { icon = "status_cold", label = "过冷", color = { 78, 176, 222 }, urgent = true },
    wet     = { icon = "status_wet",  label = "潮湿", color = { 64, 124, 198 }, urgent = false },
}

local function BuildStatusBadges()
    statusBadgeSlots_ = {}
    local r1, r2 = {}, {}
    for i = 1, 7 do
        local slot
        slot = Widgets.StatusBadge({
            width = 58, height = 22,
            onClick = function()
                if slot.statusKey_ then
                    Audio.Play("click")
                    Hud.OpenStatusGuide(slot.statusKey_)
                end
            end,
        })
        slot:Hide()
        statusBadgeSlots_[i] = slot
        if i <= 4 then r1[#r1 + 1] = slot else r2[#r2 + 1] = slot end
    end
    statusRow1_ = UI.Panel({ flexDirection = "row", alignItems = "center", gap = 3, children = r1 })
    statusRow2_ = UI.Panel({ flexDirection = "row", alignItems = "center", gap = 3, children = r2 })
    statusRow2_:Hide()
    statusBadgeBox_ = UI.Panel({
        position = "absolute", top = U.edge + U.avatar + 36, left = U.edge,
        flexDirection = "column", alignItems = "flex-start", gap = 3,
        children = { statusRow1_, statusRow2_ },
    })
    statusBadgeBox_:Hide()
    return statusBadgeBox_
end

local function RefreshDeckSwitcher()
    if not deckCol_ then return end
    local maxD = State.MaxDecks()
    local show = (not titleOpen_) and (World.mode == "ocean") and (maxD >= 2)
    if show and not deckCol_:IsVisible() then deckCol_:Show()
    elseif not show and deckCol_:IsVisible() then deckCol_:Hide() end
    if not show then return end
    local curD = State.ActiveDeck()
    for d = 1, 4 do
        local b = deckBtns_[d]
        if b then
            if d <= maxD then
                if not b:IsVisible() then b:Show() end
                b:SetVariant(d == curD and "gold" or "wood")
            else
                if b:IsVisible() then b:Hide() end
            end
        end
    end
end

local function BuildDeckSwitcher()
    local btns = {}
    for d = 4, 1, -1 do
        local floorIdx = d
        local btn = UIKit.Button({
            id = "deckBtn_" .. floorIdx,
            text = floorIdx .. "F",
            variant = "wood",
            width = 46,
            height = 30,
            fontSize = 12,
            paddingHorizontal = 4,
            onClick = function()
                Audio.Play("click")
                State.SetActiveDeck(floorIdx)
                RefreshDeckSwitcher()
                local nm = (Config.DeckNames and Config.DeckNames[floorIdx]) or (floorIdx .. "F")
                Toast("切至 " .. nm, "info")
            end,
        })
        deckBtns_[floorIdx] = btn
        btns[#btns + 1] = btn
    end
    deckCol_ = UI.Panel({
        position = "absolute", top = 236, right = U.edge,
        flexDirection = "column", alignItems = "flex-end", gap = 4,
        children = btns,
    })
    deckCol_:Hide()
    return deckCol_
end

local function BuildGuideBar()
    guideLbl_ = Text("", 11, UC.ink, true, false, { flexGrow = 1, flexBasis = 0, height = 18, overflow = "hidden" })
    local goBtn = UIKit.Button({
        text = "前往", variant = "gold", width = 52, height = 26, fontSize = 12, paddingHorizontal = 6,
        onClick = function() RunQuestGuide() end,
    })
    local hideBtn = UIKit.Button({
        text = "×", variant = "wood", width = 24, height = 26, fontSize = 12, paddingHorizontal = 4,
        onClick = function()
            State.data.guideDismissed = true
            guideBar_:Hide()
        end,
    })
    guideBar_ = UI.Panel({
        position = "absolute", top = 184, left = U.edge, right = U.edge, height = 44,
        paddingHorizontal = 16,
        flexDirection = "row", alignItems = "center", gap = 5,
        children = {
            UIKit.NineSlice({ preset = "quest_scroll" }),
            Widgets.Icon({ kind = "alert", size = 15 }),
            guideLbl_,
            goBtn,
            hideBtn,
        },
    })
    guideBar_:Hide()
    return guideBar_
end

local function ActionButton(kind, label, size, big, onClick)
    local btn = Widgets.RoundButton({ kind = kind, size = size, big = big, onClick = onClick })
    local lbl = Text(label, big and 15 or 12, UC.text, true, true, { marginTop = big and -10 or -6 })
    local col = UI.Panel({
        flexDirection = "column", alignItems = "center",
        children = { btn, lbl },
    })
    return col, btn, lbl
end

local function RunDivePrimaryAction(targetInteractable)
    if targetInteractable or World.GetPrimaryAction() == "dive_interact" then
        local ok, status, a, b = targetInteractable and Dive.InteractTarget(targetInteractable) or Dive.InteractNearest()
        if ok and a and a[1] then
            Audio.Play("pickup")
            Toast("获得 " .. Config.Items[a[1][1]].name .. "×" .. a[1][2], "success")
        elseif status == "closed" then
            Audio.Play("hit")
            Toast("珍珠蚌紧闭夹伤！氧气-10", "warning")
        elseif status == "progress" then
            Audio.Play("build")
            local verb = (targetInteractable and targetInteractable.mode == "dig") and "拨沙挖掘" or "撬开中"
            Toast(string.format("%s %d/%d", verb, a or 1, b or 1), "info")
        end
    else
        local ok = Dive.FireHarpoon()
        if ok then Audio.Play("splash") end
    end
end

local function BuildBottomRight()
    local bagCol, bag = ActionButton("bag", "背包", U.smallBtn, false, function() OpenPopup("bag") end)
    local buildCol, build = ActionButton("hammer", "建造", U.smallBtn, false, function() OpenPopup("build") end)
    local fishCol, fish = ActionButton("rod", "钓鱼", U.smallBtn, false, function()
        if World.mode ~= "ocean" then return end
        local ok, reason = World.StartFishing()
        if ok then
            fishUI_.title:SetText(Fishing.inGoldTide and "黄金鱼潮！静候大鱼咬钩…" or "浮标轻晃，静候鱼儿咬钩…")
            fishUI_.bar:Show()
        elseif reason == "no_rod" then
            OpenBuildTarget("craft", "rod")
            Toast("请先在制作页打造鱼竿")
        else
            Toast(TX.busy)
        end
    end)
    bagCol_, buildCol_, fishCol_ = bagCol, buildCol, fishCol
    leftActionCol_ = UI.Panel({ flexDirection = "column", alignItems = "center", gap = 6, marginBottom = 6, children = { buildCol, bagCol, fishCol } })
    local itCol, itBtn, itLbl = ActionButton("purifier", "设施", 58, false, function()
        Audio.Play("click", 0.5)
        PerformInteract()
    end)
    itCol:Hide()
    interactCol_, btnInteract_, btnInteractLbl_ = itCol, itBtn, itLbl

    local salCol, sal, salLbl = ActionButton("hand", "打捞", U.bigBtn, true, function()
        Audio.Play("click", 0.5)
        if World.mode == "dive" then
            RunDivePrimaryAction()
            return
        end
        if World.mode == "island" then
            if World.OnPalm() then PalmAction(); return end
            local lm = Island.NearestLandmark and Island.NearestLandmark()
            if lm then
                local ok, res = Island.InteractLandmark(lm)
                if not ok and res == "lack" then Toast("所需材料不足", "warning") end
                return
            end
            toast_.handleGather(Island.GatherNearest())
            return
        end
        local ok, reason = false, "far"
        if cb_.onSalvage then ok, reason = cb_.onSalvage() end
        if not ok and reason == "far" then Toast(TX.noTarget) end
    end)
    btnBag_, btnBuild_, btnFish_, btnMain_, btnMainLbl_ = bag, build, fish, sal, salLbl
    return UI.Panel({
        position = "absolute", right = U.edge + 2, bottom = U.edge + 14,
        flexDirection = "row", alignItems = "flex-end", gap = 8,
        children = {
            leftActionCol_,
            UI.Panel({ flexDirection = "column", alignItems = "center", gap = 8, children = { itCol, salCol } }),
        },
    })
end

-- ---------------------------------------------------------------------------
-- 建造放置浮动条 & 钓鱼拉扯条（一次创建，按需 Show/Hide）
-- ---------------------------------------------------------------------------
local demolishMode_ = false
local demToggleBtn_, placeConfirmBtn_

local function BuildPlacementAndFishingBars()
    buildBarLbl_ = Text("放置：木筏地基", 14, UC.ink, true, false, { width = "100%", height = 22, textAlign = "center" })
    demToggleBtn_ = UIKit.Button({
        text = "拆地基", width = 58, height = 36, variant = "wood", fontSize = 12, paddingHorizontal = 2,
        onClick = function()
            demolishMode_ = not demolishMode_
            demToggleBtn_:SetPreset(demolishMode_ and "btn_red" or "btn_wood")
            demToggleBtn_:SetText(demolishMode_ and "放置态" or "拆地基")
            placeConfirmBtn_:SetText(demolishMode_ and "拆除" or "放置")
            placeConfirmBtn_:SetPreset(demolishMode_ and "btn_red" or "btn_gold")
        end,
    })
    placeConfirmBtn_ = UIKit.Button({
        text = "放置", flexGrow = 1, flexBasis = 0, height = 36, variant = "gold", fontSize = 13,
        onClick = function()
            if demolishMode_ then
                if Build.GetFacility(Build.mode.gx, Build.mode.gy, 1) then
                    Toast("点设施确认拆除后再拆地基","warning")
                    return
                end
                local ok, reason = Build.Demolish(Build.mode.gx, Build.mode.gy, 1)
                if ok then
                    Audio.Play("build")
                    Toast(reason=="facility" and "已拆除设施" or "已拆地基返还木材×2", "success")
                else
                    Audio.Play("deny")
                    local msg = (reason == "full" and "请先腾出背包存放返材") or (reason == "has_facility" and "请先拆除格子上的设施")
                        or (reason == "disconnected" and "拆除此格会导致甲板断裂")
                        or "核心 3×3 地基受保护"
                    Toast(msg, "warning")
                end
                return
            end
            local ok, reason, stillActive = Build.Confirm()
            if ok then
                Audio.Play("build")
                if stillActive then
                    Toast("已放置！可继续点选空位", "success")
                else
                    Toast("建造完成！", "success")
                    buildBar_:Hide()
                end
            else
                Audio.Play("deny")
                local msg = (reason == "need_edge" and "需贴1F外缘放置")
                    or (reason == "deck1_only" and "仅1F主甲板可放置")
                    or (reason == "cost" and TX.lack)
                    or "此处无法放置"
                Toast(msg, "warning")
            end
        end,
    })
    buildBar_ = UI.Panel({
        position = "absolute", bottom = 22, left = "4%", width = "92%", height = 104,
        paddingHorizontal = 12, paddingVertical = 12,
        flexDirection = "column", justifyContent = "space-between",
        children = {
            UIKit.NineSlice({ preset = "panel_bamboo" }),
            buildBarLbl_,
            UI.Panel({
                width = "100%", height = 38, flexDirection = "row", gap = 4,
                children = {
                    UIKit.Button({ text = "<", width = 32, height = 36, fontSize = 12, paddingHorizontal = 2, variant = "wood", onClick = function() Build.MoveCursor(-1, 0) end }),
                    UIKit.Button({ text = "^", width = 32, height = 36, fontSize = 12, paddingHorizontal = 2, variant = "wood", onClick = function() Build.MoveCursor(0, 1) end }),
                    UIKit.Button({ text = "v", width = 32, height = 36, fontSize = 12, paddingHorizontal = 2, variant = "wood", onClick = function() Build.MoveCursor(0, -1) end }),
                    UIKit.Button({ text = ">", width = 32, height = 36, fontSize = 12, paddingHorizontal = 2, variant = "wood", onClick = function() Build.MoveCursor(1, 0) end }),
                    demToggleBtn_,
                    UIKit.Button({
                        text = "完成", width = 52, height = 36, variant = "wood", fontSize = 13, paddingHorizontal = 2,
                        onClick = function() demolishMode_ = false; Build.ExitMode(); buildBar_:Hide() end,
                    }),
                    placeConfirmBtn_,
                },
            }),
        },
    })
    buildBar_:Hide()

    fishUI_.title = Text("浮标轻晃，静候鱼儿咬钩…", 14, UC.ink, true, false, { width = "100%", height = 22, textAlign = "center" })
    fishUI_.pullBtn = UIKit.Button({
        id = "fishPullBtn",
        text = "候鱼中…",
        flexGrow = 1, flexBasis = 0, height = 40, variant = "wood",
        onClick = function()
            local ok, st = Fishing.Pull()
            if not ok and st == "wait" then
                Toast("还没咬钩，等浮标下沉再拉杆", "info")
            end
        end,
    })
    fishUI_.bar = UI.Panel({
        id = "fishingActionBar",
        position = "absolute", bottom = 22, left = "8%", width = "84%", height = 94,
        paddingHorizontal = 16, paddingVertical = 12,
        flexDirection = "column", alignItems = "center", justifyContent = "space-between",
        children = {
            UIKit.NineSlice({ preset = "panel_bamboo" }),
            fishUI_.title,
            UI.Panel({
                width = "100%", height = 40, flexDirection = "row", gap = 10,
                children = {
                    UIKit.Button({
                        text = "收竿", width = 84, height = 40, variant = "wood",
                        onClick = function() Fishing.Cancel(); fishUI_.bar:Hide() end,
                    }),
                    fishUI_.pullBtn,
                },
            }),
        },
    })
    fishUI_.bar:Hide()
end

-- ---------------------------------------------------------------------------
-- 标题页（透出大海与竹筏 + 暖木金按钮 + 快捷设置）
-- ---------------------------------------------------------------------------
function Hud.StartVoyage()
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
            onComplete = function()
                if not titleOpen_ then title_:Hide() end
            end,
        })
    end)
    if not ok then title_:Hide() end
    print("[Hud] start drifting")
end

local function BuildTitle()
    titleStartBtn_ = UIKit.Button({
        text = TX.start, variant = "gold", width = 220, height = 52, fontSize = 20,
        onClick = Hud.StartVoyage,
    })
    titleGearBtn_ = Widgets.RoundButton({
        kind = "gear", size = 42, redDot = true,
        onClick = function() OpenPopup("settings") end,
    })
    title_ = UI.Panel({
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        flexDirection = "column", alignItems = "center", justifyContent = "space-between",
        children = {
            UI.Panel({
                width = "100%", paddingTop = 86, paddingBottom = 64,
                flexDirection = "column", alignItems = "center", gap = 8,
                backgroundGradient = { type = "linear", direction = "to-bottom", from = TITLE_BG, to = TITLE_BG0 },
                children = {
                    Text(TX.titleName, 48, UC.text, true, false, { textStroke = { width = 5, color = LOGO_STROKE } }),
                    Text(TX.titleSub, 15, UC.text, false, false, { textStroke = { width = 3, color = LOGO_STROKE } }),
                },
            }),
            UI.Panel({
                width = "100%", paddingTop = 76, paddingBottom = 40,
                flexDirection = "column", alignItems = "center", gap = 12,
                backgroundGradient = { type = "linear", direction = "to-bottom", from = TITLE_BG0, to = TITLE_BG },
                children = {
                    UI.Panel({ flexDirection = "row", alignItems = "center", gap = 12, children = { titleStartBtn_, titleGearBtn_ } }),
                    Text(Config.VERSION, 11, UC.textDim, false, false, { marginTop = 2 }),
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

local STAGE_TAG = {
    ["新手引导"] = "新手",
    ["荒海立足"] = "立足",
    ["中期建设"] = "中期",
    ["远海长线"] = "远航",
}

local function RefreshQuest()
    local q = Config.Quests[State.data.quest]
    if not q then return end
    local tag = STAGE_TAG[q.stage] or "目标"
    questTitle_:SetText("[" .. tag .. "] " .. q.title)
    questText_ = State.QuestText()
    questDesc_:SetText(questText_)
    if guideLbl_ then
        local idx = math.min(State.data.quest, 7)
        guideLbl_:SetText(string.format("%d/7 · %s", idx, q.hint or q.desc))
    end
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
        if def then
            local tx, ty = FlyTarget(id)
            fx_:SpawnFly(def.icon, sx, sy, tx, ty, (i - 1) * 0.12, OnFlyArrive, id)
            fx_:SpawnText("+" .. n .. " " .. def.name, sx, sy - 18 - (i - 1) * 24, UC.gold, 17)
        end
    end
end

local function Subscribe()
    State.On("inv", function(id)
        if not suppressInv_ then RefreshRes(id) end
        if openPopup_ == popups_.bag then RefreshBag() end
    end)
    State.On("level", function(lv)
        lvLabel_:SetText("Lv." .. lv)
        Bounce(avatarBox_, 1.15)
        Audio.Play("levelup")
        Toast(TX.levelUp .. " Lv." .. lv, "success")
        if fx_ then
            fx_:SpawnConfetti(195, 290, 44)
            fx_:SpawnFirework(120, 210)
            fx_:SpawnFirework(270, 210)
        end
    end)
    State.On("quest", function() RefreshQuest() end)
    State.On("questDone", function()
        questCheck_:Show()
        Bounce(questPanel_, 1.08)
        Audio.Play("quest")
        Toast(TX.questDone, "success")
        questTimer_ = 1.3
    end)
    State.On("stageClear", function()
        Toast("新手引导完成！可自由漂流或按目标探索", "success")
    end)
    State.On("dead", function() OpenPopup("dead") end)
    State.On("cloudFail", function() OpenPopup("cloudFail") end)
    State.On("saveStatus", function()
        if openPopup_ == popups_.settings then RefreshSettings() end
    end)
    State.On("sharkAttack", function()
        Audio.Play("shark")
        Toast("鲨鱼靠近木筏！点击击退", "warning")
    end)
    State.On("diveHit", function()
        Audio.Play("hit")
        Toast("触碰海洋危险！氧气骤减", "warning")
    end)
    State.On("diveBreath", function()
        Audio.Play("splash")
        Toast("穿过气泡柱，氧气恢复！", "success")
    end)
    State.On("diveFish", function(f)
        Audio.Play("pickup")
        if f and f.name then
            Toast("射叉捕获 " .. f.name, "success")
        end
    end)
    State.On("divePinch", function()
        Audio.Play("hit")
    end)
    State.On("diveSharkHit", function(droppedMeat)
        Audio.Play("hit")
        Toast(droppedMeat and "击退鲨鱼！获鲨鱼肉" or "鱼叉击晕鲨鱼！趁机探宝", "success")
    end)
    State.On("diveEnd", function(reason, keptCount, droppedCount)
        if reason == "suffocate" or reason == "oxygen" then
            if (droppedCount or 0) > 0 then
                Toast(string.format("缺氧救援！丢失%d件战利品", droppedCount), "warning")
            else
                Toast("氧气耗尽！紧急上浮返回木筏", "warning")
            end
        elseif (keptCount or 0) > 0 then
            Audio.Play("quest")
            Toast(string.format("安全上浮！%d件战利品入包", keptCount), "success")
        end
    end)
    State.On("raft", function()
        RefreshDeckSwitcher()
        if openPopup_ == popups_.build then RefreshBuild() end
    end)
    State.On("catRescue", function()
        Audio.Play("pickup")
        Toast("橘子叼来应急淡水与烤鱼！", "success")
    end)
    State.On("stormWarn", function()
        Audio.Play("shark")
        Toast("暴风雨来袭！下锚稳船防漂移", "warning")
    end)
    State.On("facilityDamaged", function()
        Audio.Play("hit")
        Toast("鲨鱼撞松设施！点击即可抢修", "warning")
    end)
    State.On("bagFull", function()
        Toast("背包已满，请建造储物箱", "warning")
    end)
    State.On("overflow", function()
        Toast("背包已满，新物品暂存溢出篮", "info")
        if openPopup_ == popups_.bag then RefreshBag() end
    end)
    State.On("equip", function()
        if openPopup_ == popups_.status then RefreshStatus() end
        if openPopup_ == popups_.bag then RefreshBag() end
    end)
    State.On("vesselUp", function(vDef)
        Audio.Play("upgrade")
        if fx_ then
            fx_:SpawnConfetti(195, 260, 64)
            fx_:SpawnFirework(96, 200)
            fx_:SpawnFirework(294, 200)
        end
        Hud.ShowVesselShowcase(vDef)
    end)
    State.On("goldTideSpawn", function()
        Audio.Play("bubble")
        Toast("附近出现黄金鱼潮！下竿必有惊喜", "success")
    end)
    State.On("rescueSpawn", function(rs)
        Audio.Play("merchant_bell")
        local msg = (rs and rs.kind == "giant") and "海面发现受困巨鲸！前往剪网" or "海面传来求救信号！前往救援"
        Toast(msg, "warning")
    end)
    State.On("firstStatus", function(kind)
        if toast_.alert and toast_.alert.cd and kind then
            toast_.alert.cd[kind] = math.max(toast_.alert.cd[kind] or 0, clock_ + 45)
        end
        local g = Config.StatusGuides and Config.StatusGuides[kind]
        if g then
            local short = g.title:gsub("（.*）", "")
            Toast(short .. " · 点状态栏看解法", "warning")
        end
    end)
    State.On("toast", function(msg) Toast(msg, "info") end)
    State.On("reset", function()
        lvLabel_:SetText("Lv." .. State.data.level)
        for _, id in ipairs(Config.HudResources) do RefreshRes(id) end
        Build.ExitMode()
        demolishMode_ = false
        Fishing.Cancel()
        if buildBar_ then buildBar_:Hide() end
        if fishUI_.bar then fishUI_.bar:Hide() end
        if diveBar_ then diveBar_:Hide() end
        lastStatusSig_ = ""
        lastStatusChip_ = ""
        toast_.resetAlerts()
        RefreshQuest()
        RefreshDeckSwitcher()
        if not State.playing and title_ then
            titleOpen_ = true
            if title_.StopAnimation then pcall(function() title_:StopAnimation() end) end
            if title_.SetOpacity then
                pcall(function() title_:SetOpacity(1) end)
            else
                pcall(function() title_:SetStyle({ opacity = 1 }) end)
            end
            title_:Show()
        end
        if cardReveal_ then cardReveal_:Clear() end
        if toast_.wrap then toast_.wrap:Hide(); toast_.timer = 0 end
        ClosePopup()
        if joy_ then joy_:SetInputEnabled(not titleOpen_ and openPopup_ == nil) end
    end)
    Fishing.onBite = function(_, pullChance)
        Audio.Play("bite")
        WorldRender.SpawnWaterBurst(Fishing.bobberX, Fishing.bobberY, 1.3)
        local pct = math.floor((pullChance or Fishing.pullChance or 0.8) * 100 + 0.5)
        fishUI_.title:SetText(string.format("鱼咬钩了！成功率 %d%%", pct))
        if fishUI_.pullBtn then
            fishUI_.pullBtn:SetVariant("gold")
            fishUI_.pullBtn:SetText("立刻拉杆！")
        end
    end
    Fishing.onPullStart = function()
        Audio.Play("reel")
        WorldRender.SpawnWaterBurst(Fishing.bobberX, Fishing.bobberY, 1.5)
        fishUI_.title:SetText("收竿拉鱼中…")
        if fishUI_.pullBtn then
            fishUI_.pullBtn:SetVariant("wood")
            fishUI_.pullBtn:SetText("拉杆中…")
        end
    end
    Fishing.onCatch = function(caught, isNew, relicId, isNewRelic)
        fishUI_.bar:Hide()
        local tier = Fishing.GetRarityTier(caught)
        WorldRender.SpawnFlyingFish(Fishing.bobberX, Fishing.bobberY, caught.id, tier)
        WorldRender.SpawnPillar(Fishing.bobberX, Fishing.bobberY, tier)
        Audio.Play((tier >= 4 or relicId) and "bigwin" or tier==3 and "rare" or "fish_jump",.7)
        if relicId then
            toast_.showRelicReveal(relicId, "海钓奇遇", isNewRelic)
        end
        if isNew or tier >= 3 then
            toast_.showFishReveal(caught, isNew)
        else
            Toast("钓到 " .. caught.name, "success")
            if fx_ then fx_:SpawnText("+" .. caught.name, 195, 360, { 255, 232, 128 }, 20) end
        end
    end
    Fishing.onEscape = function(reason)
        fishUI_.bar:Hide()
        Audio.Play("escape")
        WorldRender.SpawnWaterBurst(Fishing.bobberX, Fishing.bobberY, 1.2)
        if reason == "timeout" then
            Toast("错过咬钩，鱼儿溜走了", "warning")
        else
            Toast("鱼挣脱了！升鱼竿提成功率", "warning")
        end
    end
end

local function RefreshAll()
    if lvLabel_ then lvLabel_:SetText("Lv." .. (State.data.level or 1)) end
    for _, id in ipairs(Config.HudResources) do RefreshRes(id) end
    RefreshQuest()
    RefreshDeckSwitcher()
    RefreshUpdateDots()
    if openPopup_ == popups_.bag then RefreshBag()
    elseif openPopup_ == popups_.build then RefreshBuild()
    elseif openPopup_ == popups_.journal then RefreshJournal()
    elseif openPopup_ == popups_.merchant then RefreshMerchant()
    elseif openPopup_ == popups_.status then RefreshStatus()
    elseif openPopup_ == popups_.settings then RefreshSettings() end
end
Hud.RefreshAll = RefreshAll

-- ---------------------------------------------------------------------------
-- 初始化
-- ---------------------------------------------------------------------------
local function HandleWorldTap(ux, uy)
    if Hud.IsBlocking() then return end
    if World.mode=="ocean" and require("Game/EncounterView").tap(ux,uy) then return end
    if World.mode == "ocean" then
        if Build.mode.active then
            local gx, gy = World.PickGridAtUI(ux, uy)
            if gx and gy then
                Build.mode.gx, Build.mode.gy = gx, gy
                WorldRender.SetTapPulse(gx, gy)
            end
            return
        end
        local fac = World.PickFacilityAtUI(ux, uy)
        if fac then
            WorldRender.SetTapPulse(fac.gx, fac.gy)
            if fac.damaged then
                if Build.RepairFacility(fac) then
                    Audio.Play("build")
                    Toast("设施已抢修恢复运转", "success")
                else
                    Audio.Play("deny")
                    Toast("需要木材×1 才能抢修", "warning")
                end
                return
            end
            if Hud.Arms.stations[fac.id] then Hud.ArmsUI.open(fac);return end
            if Hud.Vintage.isShop(fac) then
                activeFac_=fac
                OpenPopup("vintage")
                return
            end
            if Exhibits.isHall(fac) then
                activeFac_=fac
                OpenPopup("exhibit")
                return
            end
            if fac.state == "ready" then
                local ok, out, amount = Facilities.Collect(fac)
                if not ok and out=="full" then Toast("背包和暂存箱已满","warning");return end
                if ok and out then
                    Audio.Play("pickup")
                    Toast("收取 " .. Config.Items[out].name.."×"..amount, "success")
                    return
                end
            elseif (fac.id == "planter" or fac.id == "greenhouse") and fac.crop and Facilities.GetCropProgress(fac) >= 1 then
                local ok, cid, qty = Facilities.Harvest(fac)
                if ok and cid then
                    Audio.Play("harvest")
                    Toast("收获 " .. Config.Items[cid].name .. "×" .. (qty or 1), "success")
                    return
                end
            end
            activeFac_ = fac
            OpenPopup("facility")
            return
        end
        if World.PickMerchantAtUI(ux, uy) then
            Audio.Play("click")
            OpenPopup("merchant")
            return
        end
    elseif World.mode == "island" then
        if World.OnPalm() then
            local node = PalmUI.pick(ux, uy)
            if node then PalmAction(node) end
            return
        end
        local wx, wy = World.UIToWorld(ux, uy)
        local node = Island.FindNodeAt(wx, wy, 1.8)
        if node then
            local dx = node.x - Island.player.x
            local dy = node.y - Island.player.y
            if dx * dx + dy * dy <= 2.6 * 2.6 then
                toast_.handleGather(Island.GatherNode(node))
            else
                Toast("请走近该资源点再采集")
            end
            return
        end
        if Island.NearDock() and wy < -10.5 then
            World.LeaveIsland()
            Toast("已返回木筏")
        end
    elseif World.mode == "dive" then
        local wx, wy = World.UIToWorld(ux, uy)
        local tr = Dive.FindTreasureAt(wx, wy, 1.8)
        if tr then
            local dx = tr.x - Dive.diver.x
            local dy = tr.y - Dive.diver.y
            if dx * dx + dy * dy <= 2.4 * 2.4 then
                RunDivePrimaryAction(tr)
            else
                Toast("游近后点击互动撬开/采珠")
            end
            return
        end
        if Dive.FireHarpoon(wx, wy) then
            Audio.Play("splash")
        end
    end
end
Hud.HandleWorldTap = HandleWorldTap

function Hud.Init(cb, worldView)
    cb_ = cb or {}
    popups_.devConsole = nil
    btnAdmin_ = nil
    openPopup_ = nil
    titleOpen_ = true
    print("[Hud] Init")
    pcall(function()
        UI.Theme.SetTheme(UI.Theme.ExtendTheme(UI.Theme.GetTheme(), { colors = Config.ThemeColors }))
    end)
    Hud.ArmsUI.build(Hud,MakePopup,Text,function(f)
        if not Hud.Arms.ready(f) then return end
        activeFac_=f
        OpenPopup("facility")
    end,UC.ink)
    BuildBag()
    BuildBuild()
    BuildFacilityPopup()
    ExhibitUI.build(MakePopup,Text,OpenPopup,Toast,UC.ink,function() return activeFac_ end,function(other)
        if not Exhibits.ready(other) then return end
        ClosePopup()
        activeFac_=other
        State.SetActiveDeck(other.deck or 1)
        OpenPopup("exhibit")
    end)
    Hud.VintageUI.build(MakePopup,Text,OpenPopup,Toast,UC.ink,function() return activeFac_ end,function(other)
        ClosePopup()
        activeFac_=other
        State.SetActiveDeck(other.deck or 1)
        OpenPopup("vintage")
    end,Hud.ShowCardReveal)
    BuildJournal()
    BuildMerchant()
    BuildSettings()
    BuildUpdateNotes()
    BuildRedeem()
    BuildResetModals()
    BuildCloudFail()
    BuildDeath()
    BuildStatus()
    BuildStatusGuide()
    BuildHandbook()
    BuildVesselShowcase()
    BuildPlacementAndFishingBars()
    PalmUI.build(MakePopup, Text, ClosePopup, Toast, UC.ink)

    joy_ = Widgets.Joystick({
        position = "absolute", left = 0, bottom = 0, width = "54%", height = "40%",
    })
    joy_:SetInputEnabled(false)
    fx_ = Widgets.FxLayer({})

    Hud.seaActions=BuildBottomRight()
    local inner = UI.Panel({
        flexGrow = 1,
        pointerEvents = "box-none",
        flexDirection = "column",
        children = {
            joy_, BuildTopLeft(), BuildStatusBadges(), BuildTopRight(), BuildQuest(), BuildDiveBar(), BuildGuideBar(), BuildDeckSwitcher(), Hud.seaActions, Hud.ArmsUI.pad(Text,PerformInteract,PalmAction),
            buildBar_, fishUI_.bar,
        },
    })
    local hud = UI.SafeAreaView({
        position = "absolute", left = 0, top = 0, width = "100%", height = "100%",
        nativeMenuInset = false,
        pointerEvents = "box-none",
        flexDirection = "column",
        children = { inner },
    })

    local children = {}
    if worldView then children[#children + 1] = worldView end
    children[#children + 1] = hud
    children[#children + 1] = fx_
    -- 标题页必须排在弹窗之前，否则全屏覆盖会挡住并吞掉弹窗的点击
    local titlePanel = BuildTitle()
    children[#children + 1] = titlePanel
    children[#children + 1] = popups_.palmMap.overlay
    children[#children + 1] = popups_.palmCamp.overlay
    children[#children + 1] = popups_.exhibit.overlay
    children[#children + 1] = popups_.vintage.overlay
    children[#children + 1] = popups_.arsenal.overlay
    for _, name in ipairs({ "bag", "build", "facility", "journal", "merchant", "settings", "updateNotes", "redeem", "reset1", "reset2", "cloudFail", "dead", "status", "statusGuide", "handbook", "vesselUp" }) do
        children[#children + 1] = popups_[name].overlay
    end
    children[#children + 1] = toast_.build()
    if AdminAccess.IsAdmin() then
        local dc = DevConsole.BuildOverlay({
            openPopup = OpenPopup,
            closePopup = ClosePopup,
            toast = Toast,
            refreshAll = RefreshAll,
        })
        if dc then
            popups_.devConsole = dc
            children[#children + 1] = dc.overlay
        end
    end

    WorldRender.onTap = HandleWorldTap

    root_ = UI.Panel({
        width = "100%", height = "100%",
        flexDirection = "column",
        children = children,
    })
    cardReveal_ = CardReveal.New(root_, { zIndex = 180 })
    UI.SetRoot(root_)
    Subscribe()
    for _, id in ipairs(Config.HudResources) do RefreshRes(id) end
    RefreshQuest()
    RefreshDeckSwitcher()
    RefreshUpdateDots()
    print("[Hud] Init done")
end

-- ---------------------------------------------------------------------------
-- 每帧
-- ---------------------------------------------------------------------------
function Hud.IsBlocking()
    return titleOpen_ or PalmUI.loading() or openPopup_ ~= nil or (cardReveal_ ~= nil and cardReveal_:Busy())
end

function Hud.AudioRoom()
    if openPopup_ and (openPopup_==popups_.exhibit or openPopup_==popups_.vintage) then
        return activeFac_ and activeFac_.id
    end
end

function Hud._GetRoot()
    return root_
end

function Hud.SetSalvageReady(on)
    if btnMain_ then btnMain_:SetGlow(on) end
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
    if cardReveal_ and cardReveal_:Busy() then
        if KeyPress(KEY_SPACE) or KeyPress(KEY_ESCAPE) then cardReveal_:Tap() end
        return
    end
    if KEY_F9 ~= nil and KeyPress(KEY_F9) and AdminAccess.IsAdmin() then
        if openPopup_ == popups_.devConsole then ClosePopup() else OpenPopup("devConsole") end
        return
    end
    if KeyPress(KEY_ESCAPE) and openPopup_ and openPopup_.name ~= "dead" and openPopup_.name ~= "reset1" and openPopup_.name ~= "reset2" then
        ClosePopup()
        return
    end
    if titleOpen_ then return end
    if openPopup_ == nil and KeyPress(KEY_SPACE) then
        if Fishing.state == "bite" then
            Fishing.Pull()
        elseif World.mode == "dive" then
            RunDivePrimaryAction()
        elseif World.mode == "island" then
            if World.OnPalm() then PalmAction(); return end
            local lm = Island.NearestLandmark and Island.NearestLandmark()
            if lm then
                Island.InteractLandmark(lm)
            else
                toast_.handleGather(Island.GatherNearest())
            end
        elseif cb_.onSalvage then
            local ok, reason = cb_.onSalvage()
            if not ok and reason == "far" then Toast(TX.noTarget) end
        end
    end
    if openPopup_ == nil and KeyPress(KEY_E) then
        if World.GetInteractAction() then
            PerformInteract()
        elseif cb_.onSalvage then
            local ok, reason = cb_.onSalvage()
            if not ok and reason == "far" then Toast(TX.noTarget) end
        end
    end
    if KeyPress(KEY_B) then
        if openPopup_ == popups_.bag then ClosePopup() elseif openPopup_ == nil then OpenPopup("bag") end
    end
end

function Hud.Update(dt)
    clock_ = clock_ + dt
    HandleKeys()
    Hud.ArmsUI.update(dt)
    ExhibitUI.update(dt)
    if not cardReveal_ or not cardReveal_:Busy() then Hud.VintageUI.update(dt) end
    local d = State.data
    local mx = Config.Survival.max
    local eff = State.GetEffects()
    local reasons = State.GetDrainReasons(eff)
    local hpInt = math.floor((d.hp or 0) + 0.5)
    local wtInt = math.floor((d.water or 0) + 0.5)
    local fdInt = math.floor((d.food or 0) + 0.5)
    bars_.hp:SetValue(d.hp / mx)
    bars_.hp:SetDraining(eff.draining)
    bars_.water:SetValue(d.water / mx)
    bars_.food:SetValue(d.food / mx)
    bars_.hp:Step(dt); bars_.water:Step(dt); bars_.food:Step(dt)
    for _, kv in ipairs({
        { "hp", hpInt, 50, 30 },
        { "water", wtInt, 35, 25 },
        { "food", fdInt, 35, 25 },
    }) do
        local lbl = bars_[kv[1] .. "Lbl"]
        if lbl then
            local s = tostring(kv[2])
            if s ~= bars_[kv[1] .. "Last"] then
                bars_[kv[1] .. "Last"] = s
                lbl:SetText(s)
            end
            local col = (kv[2] <= kv[4]) and UC.badBright or ((kv[2] <= kv[3]) and UC.gold or UC.text)
            lbl:SetFontColor(col)
        end
    end
    for _, tgl in pairs(set_.toggles or {}) do tgl:Step(dt) end
    joy_:Step(dt)
    btnMain_:Step(dt)
    if btnInteract_ then btnInteract_:Step(dt) end
    btnBag_:Step(dt)
    btnBuild_:Step(dt)
    if btnFish_ then btnFish_:Step(dt) end
    if btnGear_ then btnGear_:Step(dt) end
    if btnMap_ then btnMap_:Step(dt) end
    if titleGearBtn_ then titleGearBtn_:Step(dt) end
    if fx_ and fx_.SetDanger then
        if titleOpen_ or d.dead or openPopup_ == popups_.dead then
            fx_:SetDanger(0, "hp")
        elseif d.hp <= 30 then
            fx_:SetDanger(1.0, "hp")
        elseif d.hp <= 50 then
            local dk = eff.draining and "hp" or (eff.hot and "hot" or (eff.cold and "cold" or (eff.sick and "sick" or "hp")))
            fx_:SetDanger(0.55, dk)
        elseif eff.draining then
            local dk = eff.hot and "hot" or (eff.cold and "cold" or (eff.sick and "sick" or "hp"))
            fx_:SetDanger(0.42, dk)
        elseif eff.thirsty or eff.hungry then
            fx_:SetDanger(0.28, "hp")
        else
            fx_:SetDanger(0, "hp")
        end
    end
    fx_:Step(dt)
    if cardReveal_ then cardReveal_:Update(dt) end
    FindFX.update(dt)

    -- 主动式分阶段危急状态提醒（30% 危急 / 50% 过半 / 扣血前兆每次触发均带冷却横幅 + 音效）
    if (not titleOpen_) and (not d.dead) and openPopup_ ~= popups_.dead then
        local al = toast_.alert
        local cause1 = reasons[1]
        if d.hp <= 30 then
            if al.prevHp > 30 then al.cd.hp30 = 0 end
            local msg30 = cause1
                and string.format("生命危急(%d%%)！%s扣血·点状态栏", hpInt, cause1)
                or string.format("生命危急(%d%%)！快补水进食", hpInt)
            toast_.fireAlert("hp30", msg30, 22, "hit", 1.0)
            if eff.draining and (not Hud.IsBlocking()) and clock_ >= (al.hbAt or 0) then
                al.hbAt = clock_ + 5.0
                Audio.Play("deny", 0.35)
            end
        elseif d.hp <= 50 then
            if al.prevHp > 50 then al.cd.hp50 = 0 end
            if al.prevHp > 50 or eff.draining then
                local msg50 = cause1
                    and string.format("体力过半(%d%%)！%s扣血·速处理", hpInt, cause1)
                    or string.format("体力降至%d%%！注意及时补给", hpInt)
                toast_.fireAlert("hp50", msg50, 45, "deny", 0.65)
            end
        end
        for _, cond in ipairs({
            { "thirsty", eff.thirsty, "严重口渴！即将扣血，速喝淡水" },
            { "hungry",  eff.hungry,  "严重饥饿！即将扣血，速吃食物" },
            { "hot",     eff.hot,     "体温过热扣血中！喝凉茶或造遮阳伞" },
            { "cold",    eff.cold,    "体温过冷扣血中！靠火堆或穿棉衣" },
            { "sick",    eff.sick,    "肠胃不适扣血中！喝热汤/凉茶解毒" },
        }) do
            local k, on, msg = cond[1], cond[2] == true, cond[3]
            if on and not al.prev[k] then
                toast_.fireAlert(k, msg, 45, "deny", 0.35)
            end
            al.prev[k] = on
        end
        al.prevHp = d.hp
    end

    -- 自研暖木横幅动画（滑入/停留/淡出，避开右上资源条、多状态徽标与弹窗）
    if toast_.wrap and toast_.wrap:IsVisible() then
        toast_.baseTop = toast_.computeTop()
        toast_.timer = toast_.timer + dt
        if toast_.timer >= toast_.dur then
            toast_.wrap:Hide()
        elseif toast_.timer < 0.16 then
            local k = toast_.timer / 0.16
            toast_.wrap:SetStyle({ top = toast_.baseTop - (1 - k) * 10, opacity = k })
        elseif toast_.timer > toast_.dur - 0.35 then
            local k = (toast_.timer - (toast_.dur - 0.35)) / 0.35
            toast_.wrap:SetStyle({ top = toast_.baseTop - k * 6, opacity = math.max(0, 1 - k) })
        else
            toast_.wrap:SetStyle({ top = toast_.baseTop, opacity = 1 })
        end
    end

    -- 昼夜/季节/天气标签按变化刷新
    local sName = DayNight.GetSeasonName and DayNight.GetSeasonName() or "晴季"
    local dtStr = string.format("第%d天·%s·%s·%s", d.dayNight.day or 1, sName, DayNight.GetPhaseName(), DayNight.GetWeatherName())
    if World.OnPalm() then
        dtStr = string.format("%s · 第%d天 · %s", Palm.map.region(Island.player.x,Island.player.y), d.dayNight.day, DayNight.GetPhaseName())
    end
    if dtStr ~= dayText_ then
        dayText_ = dtStr
        dayLabel_:SetText(dtStr)
    end

    if statusChipLbl_ and statusChipIcon_ then
        local tVal = math.floor((d.temp or 24) + 0.5)
        local cIcon, chipKey = "compass", string.format("%d°C · 状态平稳", tVal)
        local urgentPill = eff.lowHp or eff.draining or eff.thirsty or eff.hungry or eff.sick
        if eff.lowHp then
            cIcon = "heart"
            chipKey = string.format("危急%d%%·%s", hpInt, (#reasons > 0) and (reasons[1] .. "扣血") or "速补给")
        elseif eff.draining then
            cIcon = (eff.sick and "status_sick") or (eff.hot and "status_hot") or (eff.cold and "status_cold") or "heart"
            chipKey = string.format("扣血%d%%·%s", hpInt, reasons[1] or "异常")
        elseif eff.thirsty then
            cIcon, chipKey = "drop", string.format("%d°C · 口渴补水", tVal)
        elseif eff.hungry then
            cIcon, chipKey = "food", string.format("%d°C · 饥饿进食", tVal)
        elseif eff.soaked then
            cIcon, chipKey = "status_wet", string.format("%d°C · 潮湿烤火", tVal)
        end
        local wantPreset = urgentPill and "btn_red" or "hud_pill"
        if toast_.statusBarBg and wantPreset ~= toast_.alert.lastPreset then
            toast_.alert.lastPreset = wantPreset
            toast_.statusBarBg:SetPreset(wantPreset)
        end
        if chipKey ~= lastStatusChip_ then
            lastStatusChip_ = chipKey
            statusChipIcon_:SetKind(cIcon)
            statusChipLbl_:SetText(chipKey)
        end

        if statusBadgeBox_ then
            local active = (not titleOpen_) and State.GetActiveStatuses(eff) or {}
            local sig = table.concat(active, ",")
            if sig ~= lastStatusSig_ then
                lastStatusSig_ = sig
                for i = 1, #statusBadgeSlots_ do
                    local key = active[i]
                    local slot = statusBadgeSlots_[i]
                    local meta = key and STATUS_BADGE_META[key]
                    if meta then
                        slot.statusKey_ = key
                        slot:SetBadge(meta.icon, meta.label, meta.color, meta.urgent)
                        if not slot:IsVisible() then slot:Show() end
                    else
                        slot.statusKey_ = nil
                        if slot:IsVisible() then slot:Hide() end
                    end
                end
                if #active > 0 then
                    if not statusBadgeBox_:IsVisible() then statusBadgeBox_:Show() end
                else
                    if statusBadgeBox_:IsVisible() then statusBadgeBox_:Hide() end
                end
                if #active > 4 then
                    if not statusRow2_:IsVisible() then statusRow2_:Show() end
                else
                    if statusRow2_:IsVisible() then statusRow2_:Hide() end
                end
                local rows = (#active == 0) and 0 or ((#active > 4) and 2 or 1)
                local shift = (rows == 2) and 52 or ((rows == 1) and 28 or 0)
                if questWrap_ then questWrap_:SetStyle({ top = U.edge + U.avatar + 38 + shift }) end
                if diveBar_ then diveBar_:SetStyle({ top = U.edge + U.avatar + 66 + shift }) end
                if guideBar_ then guideBar_:SetStyle({ top = 184 + shift }) end
                if deckCol_ then deckCol_:SetStyle({ top = 236 + shift }) end
            end
            for i = 1, #statusBadgeSlots_ do
                local slot = statusBadgeSlots_[i]
                if slot:IsVisible() then slot:Step(dt) end
            end
        end
    end

    -- 主按钮（打捞/采集）与交互/设备按钮（设施/商人/登岛/赶鲨）彻底分离
    local pKind, pTxt, pIcon = World.GetPrimaryAction()
    if pKind ~= mainActionKind_ or pTxt ~= mainActionText_ then
        mainActionKind_, mainActionText_ = pKind, pTxt
        btnMain_:SetKind(pIcon or "hand")
        btnMainLbl_:SetText(pTxt)
    end

    if interactCol_ and btnInteract_ and btnInteractLbl_ then
        local iKind, iTxt, iIcon, iGlow = World.GetInteractAction()
        if iKind then
            if not interactCol_:IsVisible() then interactCol_:Show() end
            if iKind ~= interactKind_ or iTxt ~= interactText_ then
                interactKind_, interactText_ = iKind, iTxt
                btnInteract_:SetKind(iIcon or "purifier")
                btnInteractLbl_:SetText(iTxt)
            end
            btnInteract_:SetGlow(iGlow == true)
            btnInteract_:SetRedDot(iKind == "shark" or iKind == "merchant")
        else
            if interactCol_:IsVisible() then interactCol_:Hide() end
            interactKind_, interactText_ = nil, nil
        end
    end

    local inDive = (World.mode == "dive")
    RefreshDeckSwitcher()
    if diveBar_ then
        if inDive then
            if not diveBar_:IsVisible() then diveBar_:Show() end
            local ratio = math.max(0, math.min(1, Dive.ox / math.max(1, Dive.oxMax)))
            diveOxBar_:SetValue(ratio)
            diveOxBar_:Step(dt)
            diveOxLbl_:SetText(string.format("%d%%", math.max(0, math.ceil(ratio * 100))))
            diveInfoLbl_:SetText(string.format("深潜 %.0fm · 鱼%d · 宝%d/%d", math.abs(Dive.diver.y), Dive.fishCaught or 0, Dive.collectedCount, Dive.totalCount))
        else
            if diveBar_:IsVisible() then diveBar_:Hide() end
        end
    end
    if questPanel_ then
        local showQ = not inDive and not World.OnPalm()
        if showQ and not questPanel_:IsVisible() then questPanel_:Show()
        elseif not showQ and questPanel_:IsVisible() then questPanel_:Hide() end
    end
    if bagCol_ and buildCol_ and fishCol_ and leftActionCol_ then
        local inFish = Fishing.IsActive()
        if inDive or inFish then
            if leftActionCol_:IsVisible() then leftActionCol_:Hide() end
            if bagCol_:IsVisible() then bagCol_:Hide() end
            if buildCol_:IsVisible() then buildCol_:Hide() end
            if fishCol_:IsVisible() then fishCol_:Hide() end
        else
            if not leftActionCol_:IsVisible() then leftActionCol_:Show() end
            if not bagCol_:IsVisible() then bagCol_:Show() end
            if World.OnPalm() then
                if buildCol_:IsVisible() then buildCol_:Hide() end
            elseif not buildCol_:IsVisible() then buildCol_:Show() end
            if World.mode ~= "island" then
                if not fishCol_:IsVisible() then fishCol_:Show() end
            else
                if fishCol_:IsVisible() then fishCol_:Hide() end
            end
        end
        if btnMain_ then
            local showMain = not inFish
            if showMain and not btnMain_:IsVisible() then btnMain_:Show(); if btnMainLbl_ then btnMainLbl_:Show() end
            elseif not showMain and btnMain_:IsVisible() then btnMain_:Hide(); if btnMainLbl_ then btnMainLbl_:Hide() end end
        end
    end

    if guideBar_ then
        local showGuide = (not titleOpen_) and (openPopup_ == nil) and (not inDive) and not World.OnPalm() and (d.quest <= 7) and (not d.guideDismissed)
        if showGuide and not guideBar_:IsVisible() then guideBar_:Show()
        elseif not showGuide and guideBar_:IsVisible() then guideBar_:Hide() end
    end

    if openPopup_ == popups_.status then
        RefreshStatus()
    end

    -- 直觉拉杆钓鱼栏实时同步（非钓鱼状态自动收起，零残留）
    if Fishing.IsActive() then
        local st = Fishing.state
        if st ~= fishUI_.lastState then
            fishUI_.lastState = st
            if st == "wait" then
                fishUI_.title:SetText(Fishing.inGoldTide and "黄金鱼潮！静候大鱼咬钩…" or "浮标轻晃，静候鱼儿咬钩…")
                if fishUI_.pullBtn then
                    fishUI_.pullBtn:SetVariant("wood")
                    fishUI_.pullBtn:SetText("候鱼中…")
                    fishUI_.pullBtn:SetStyle({ scale = 1.0 })
                end
            elseif st == "bite" then
                local pct = math.floor((Fishing.pullChance or 0.8) * 100 + 0.5)
                fishUI_.title:SetText(string.format("鱼咬钩了！成功率 %d%%", pct))
                if fishUI_.pullBtn then
                    fishUI_.pullBtn:SetVariant("gold")
                    fishUI_.pullBtn:SetText("立刻拉杆！")
                end
            elseif st == "pull" then
                fishUI_.title:SetText("收竿拉鱼中…")
                if fishUI_.pullBtn then
                    fishUI_.pullBtn:SetVariant("wood")
                    fishUI_.pullBtn:SetText("拉杆中…")
                    fishUI_.pullBtn:SetStyle({ scale = 1.0 })
                end
            end
        end
        if st == "bite" and fishUI_.pullBtn then
            local pulse = 1.0 + math.sin(clock_ * 12) * 0.04
            fishUI_.pullBtn:SetStyle({ scale = pulse })
        end
    else
        fishUI_.lastState = "idle"
        if fishUI_.bar and fishUI_.bar:IsVisible() then fishUI_.bar:Hide() end
    end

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
