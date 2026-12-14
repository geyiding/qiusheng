-- ============================================================================
-- Game/UpdateNotes.lua · 更新公告数据源与指纹未读判定（按日期倒序）
-- 规范：minigame-ui-spec save-architecture.md §5
-- ============================================================================

local UpdateNotes = {}

UpdateNotes.entries = {
    {
        date = "2026-12-14",
        title = "豪华游轮多层甲板上线",
        items = {
            "载具拓展至八阶，终极可升四层豪华游轮",
            "需建齐前置功能模块与稀有材料融合升阶",
            "新增深海明珠、蒸汽核心等4种稀缺高阶材料",
            "实装绝境保底救援、风暴搏浪与分岛独立采集",
            "右侧新增1F至4F楼层切换，每层独立建造",
            "潜海与登岛重制：真实鱼叉捕鱼与贴地拾宝",
        },
    },
    {
        date = "2026-12-11",
        title = "海上家园正式启航",
        items = {
            "全套像素航海暖木风弹窗与按钮美化上线",
            "新增钓鱼拉扯、净水器、烤架与工作台制作",
            "开放木筏地基扩建与十余种实用设施建造",
            "新增昼夜天气循环、鲨鱼来袭与橘猫互动",
            "支持登岛采集、沉船潜水、商人交易与种田",
        },
    },
    {
        date = "2026-12-01",
        title = "像素美术定调版",
        items = {
            "实装高密度像素海面、竹筏、少女与橘猫",
            "实装漂流物抛钩打捞与基础生存属性系统",
        },
    },
}

function UpdateNotes.Latest()
    return UpdateNotes.entries[1]
end

function UpdateNotes.LatestId()
    local e = UpdateNotes.entries[1]
    if not e then return "" end
    local raw = (e.date or "") .. "|" .. (e.title or "") .. "|" .. table.concat(e.items or {}, "|")
    local h = 5381
    for i = 1, #raw do
        h = ((h * 33) + string.byte(raw, i)) % 2147483647
    end
    return string.format("%s#%d", e.date or "", h)
end

function UpdateNotes.HasUnread(seenId)
    local id = UpdateNotes.LatestId()
    if id == "" then return false end
    return seenId ~= id
end

function UpdateNotes.MarkRead(prefsOrState)
    local id = UpdateNotes.LatestId()
    if id == "" then return false end
    if prefsOrState.seenUpdateNoteId == id then return false end
    prefsOrState.seenUpdateNoteId = id
    return true
end

return UpdateNotes
