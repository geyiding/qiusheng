-- ============================================================================
-- Game/Config.lua · 海上求生 全局配置（纯数据，无引擎调用）
-- 所有可调数值、调色板、文案集中在这里；逻辑模块只读不写。
-- ============================================================================

local C = {}

C.VERSION = "v1.0 · 海上家园"

-- ---------------------------------------------------------------------------
-- 调色板（2D 世界，RGB 0~255，NanoVG 绘制；保留已有海面与竹筏色板）
-- ---------------------------------------------------------------------------
C.Palette = {
    outline      = { 58, 38, 46 },
    -- 海水
    sea          = { 40, 138, 196 },
    seaDeep      = { 26, 102, 164 },
    seaLight     = { 86, 184, 222 },
    seaMid       = { 20, 128, 212 },
    seaFar       = { 12, 88, 172 },
    crest        = { 214, 244, 252 },
    under        = { 18, 78, 136 },
    shallow      = { 72, 206, 204 },
    shallowHi    = { 150, 234, 216 },
    foam         = { 255, 255, 255 },
    shadow       = { 10, 52, 98 },
    sparkle      = { 255, 250, 228 },
    sparkleWarm  = { 255, 230, 160 },
    -- 竹筏与建筑
    bamboo       = { 232, 192, 104 },
    bambooHi     = { 255, 230, 156 },
    bambooDark   = { 184, 132, 62 },
    bambooSide   = { 138, 92, 46 },
    wood         = { 182, 118, 70 },
    woodHi       = { 222, 160, 98 },
    woodDark     = { 124, 76, 48 },
    rope         = { 236, 206, 146 },
    ropeDark     = { 170, 128, 78 },
    canvas       = { 250, 244, 226 },
    canvasShade  = { 218, 204, 178 },
    stripe       = { 228, 94, 80 },
    metal        = { 128, 142, 160 },
    metalHi      = { 206, 218, 228 },
    metalDark    = { 84, 94, 112 },
    -- 主角（草帽 + 水手服少女）
    skin         = { 255, 218, 184 },
    skinShade    = { 234, 168, 136 },
    blush        = { 246, 140, 136 },
    eye          = { 58, 38, 46 },
    hair         = { 122, 70, 48 },
    hairHi       = { 170, 106, 66 },
    shirt        = { 252, 250, 242 },
    shirtShade   = { 198, 208, 228 },
    navy         = { 54, 82, 146 },
    navyDark     = { 36, 56, 106 },
    scarf        = { 230, 84, 74 },
    shoe         = { 156, 98, 62 },
    hat          = { 246, 212, 126 },
    hatHi        = { 255, 240, 188 },
    hatShade     = { 210, 160, 82 },
    hatBand      = { 222, 76, 70 },
    -- 伙伴小猫
    cat          = { 246, 164, 74 },
    catStripe    = { 210, 112, 50 },
    catLight     = { 255, 234, 200 },
    catNose      = { 244, 138, 148 },
    catEye       = { 96, 54, 42 },
    -- 海鸥
    gull         = { 250, 250, 246 },
    gullShade    = { 196, 206, 218 },
    gullTip      = { 70, 74, 88 },
    beak         = { 246, 178, 60 },
    -- 岛屿 / 布景
    sand         = { 250, 226, 166 },
    sandHi       = { 255, 242, 200 },
    sandWet      = { 220, 186, 122 },
    grass        = { 104, 190, 86 },
    grassDark    = { 62, 146, 74 },
    grassHi      = { 156, 220, 106 },
    palmLeaf     = { 78, 180, 90 },
    palmLeafHi   = { 136, 214, 100 },
    palmLeafDark = { 40, 128, 76 },
    palmTrunk    = { 176, 126, 80 },
    palmTrunkDark= { 124, 84, 56 },
    rock         = { 134, 146, 164 },
    rockHi       = { 190, 202, 214 },
    rockDark     = { 92, 102, 124 },
    rockDeep     = { 60, 70, 94 },
    weed         = { 74, 150, 104 },
    weedDark     = { 42, 102, 84 },
    coral        = { 250, 128, 116 },
    coral2       = { 255, 186, 102 },
    coconut      = { 132, 84, 50 },
    coconutHi    = { 178, 124, 76 },
    husk         = { 124, 172, 80 },
    huskHi       = { 170, 210, 108 },
    leafGreen    = { 96, 184, 90 },
    leafDark     = { 54, 140, 76 },
    -- 扩展系统世界色
    gold         = { 255, 210, 86 },
    goldDeep     = { 222, 136, 36 },
    shark        = { 56, 78, 106 },
    sharkFin     = { 92, 118, 148 },
    lantern      = { 255, 214, 120 },
    soil         = { 104, 68, 42 },
    soilWet      = { 74, 48, 28 },
    glass        = { 164, 226, 246 },
    flame        = { 255, 152, 62 },
    -- UI 暖木羊皮卷配色
    uiWood       = { 164, 110, 66 },
    uiWoodHi     = { 206, 154, 102 },
    uiWoodDark   = { 108, 66, 36 },
    uiParchment  = { 244, 231, 198 },
    uiParchDeep  = { 226, 206, 164 },
    uiBrass      = { 232, 184, 78 },
    uiInk        = { 74, 46, 28 },
}

-- UI 颜色（RGBA 0~255）
C.UIColor = {
    panel         = { 128, 82, 46, 232 },
    panelEdge     = { 226, 184, 122, 230 },
    parchment     = { 244, 231, 198, 250 },
    parchmentDeep = { 226, 204, 162, 250 },
    ink           = { 74, 46, 28, 255 },
    inkDim        = { 124, 88, 56, 255 },
    text          = { 255, 252, 242, 255 },
    textDim       = { 228, 212, 184, 255 },
    stroke        = { 58, 34, 18, 235 },
    gold          = { 255, 212, 88, 255 },
    goldDeep      = { 216, 134, 28, 255 },
    hp            = { 244, 88, 98, 255 },
    hp2           = { 196, 42, 62, 255 },
    water         = { 72, 182, 255, 255 },
    water2        = { 34, 118, 214, 255 },
    food          = { 255, 180, 68, 255 },
    food2         = { 220, 114, 24, 255 },
    good          = { 70, 164, 72, 255 },
    goodBright    = { 108, 224, 114, 255 },
    bad           = { 206, 56, 52, 255 },
    badBright     = { 255, 96, 92, 255 },
    overlay       = { 8, 24, 42, 124 },
    card          = { 244, 231, 198, 252 },
    cardInner     = { 164, 110, 66, 36 },
    cellSel       = { 255, 206, 84, 255 },
    seaTeal       = { 68, 174, 162, 255 },
}

C.ThemeColors = {
    primary         = { 246, 164, 48, 255 },
    primaryHover    = { 255, 184, 78, 255 },
    primaryPressed  = { 216, 132, 26, 255 },
    secondary       = { 146, 96, 56, 255 },
    secondaryHover  = { 168, 116, 72, 255 },
    secondaryPressed= { 118, 74, 40, 255 },
}

-- UI 布局常量（基准像素）
C.UI = {
    capsuleReserve = 46,
    edge           = 10,
    avatar         = 54,
    barWidth       = 76,
    barHeight      = 9,
    smallBtn       = 52,
    bigBtn         = 90,
    joystickBase   = 58,
    joystickKnob   = 25,
    popupWidth     = "92%",
}

-- ---------------------------------------------------------------------------
-- 2D 俯视视野（完全保留 Demo 基准）
-- ---------------------------------------------------------------------------
C.View = {
    metersAcross = 14,
    buildMeters  = 17,
    focusY       = 0.53,
    follow       = 4.0,
    lookAhead    = 1.2,
    heightK      = 0.75,
    pixelTarget  = 400,
}

C.Raft = {
    maxSpeed   = 2.6,
    accel      = 2.4,
    drag       = 1.4,
    turnRate   = 8.0,
    bobAmp     = 0.025,
    rockAmp    = 1.6,
    logCount   = 9,
    logLength  = 3.4,
    logWidth   = 0.34,
    radius     = 1.9,
    gridSize   = 1.1,
    tileMaxHp  = 100,
}

-- ---------------------------------------------------------------------------
-- 打捞与漂流物
-- ---------------------------------------------------------------------------
C.Salvage = {
    range        = 4.6,
    rangePerHook = 0.8,
    markerRange  = 10.5,
    throwTime    = 0.34,
    pullTime     = 0.70,
    cooldown     = 0.25,
}

C.Debris = {
    poolSize    = 14,
    spawnMin    = 16,
    spawnMax    = 22,
    despawn     = 30,
    current     = { x = 0.10, y = -0.30 },
    firstSpawn  = { x = 2.3, y = 3.4 },
}

C.DebrisTypes = {
    plank   = { name = "木板",   weight = 40, w2 = 34, w3 = 28, loot = { { "wood", 2 } } },
    crate   = { name = "木箱",   weight = 16, w2 = 16, w3 = 14, loot = { { "wood", 1 }, { "scrap", 2 }, { "coin", 3 } } },
    barrel  = { name = "木桶",   weight = 16, w2 = 14, w3 = 12, loot = { { "scrap", 2 }, { "coin", 1 } } },
    coconut = { name = "椰子",   weight = 4,  w2 = 3,  w3 = 2,  loot = { { "coconut", 1 } } },
    leaves  = { name = "棕榈叶", weight = 14, w2 = 12, w3 = 10, loot = { { "leaf", 2 } } },
    bottle  = { name = "塑料瓶", weight = 0,  w2 = 8,  w3 = 10, loot = { { "plastic", 1 } } },
    message = { name = "漂流瓶", weight = 0,  w2 = 2,  w3 = 3,  loot = { { "message_note", 1 }, { "chart_piece", 1 } } },
    supply  = { name = "补给箱", weight = 0,  w2 = 2,  w3 = 4,  loot = { { "wood", 2 }, { "scrap", 2 }, { "coin", 5 }, { "potato", 1 } }, bpChance = 0.25 },
    seeds   = { name = "种子包", weight = 0,  w2 = 3,  w3 = 5,  loot = { { "seed_potato", 2 }, { "seed_carrot", 1 } } },
}
C.DebrisOrder = { "plank", "crate", "barrel", "coconut", "leaves", "bottle", "message", "supply", "seeds" }

-- ---------------------------------------------------------------------------
-- 物品全量表（描述均 <= 18 汉字，无违禁词）
-- cat: mat(材料) | food(食物) | tool(工具) | seed(种子)
-- ---------------------------------------------------------------------------
C.Items = {
    claw_part = {name="巨蟹钳",icon="arm_claw_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败椰林浅滩的岩蟹获得"},
    tusk_part = {name="山猪獠牙",icon="arm_tusk_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败风铃高地的山猪获得"},
    venom_part = {name="蛇毒囊",icon="arm_venom_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败红树沼泽的红树蝮获得"},
    jelly_part = {name="电母核心",icon="arm_jelly_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败珊瑚彩礁和双潮环礁的电水母获得"},
    magma_part = {name="熔岩核心",icon="arm_magma_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败黑曜火山岛的熔甲蟹获得"},
    frost_part = {name="霜狼牙",icon="arm_frost_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败极光冰川岛的霜狼获得"},
    thunder_part = {name="雷霆结晶",icon="arm_thunder_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败风暴遗迹的雷石灵获得"},
    star_part = {name="星陨金属",icon="arm_star_part",cat="mat",stack=99,sell=12,weaponPart=true,desc="击败星盘密藏岛的星石卫获得"},
    reef_gem = { name="珊瑚晶", icon="reef_gem", cat="mat", stack=30, sell=48, desc="水族馆用料 · 双潮环礁、珊瑚彩礁岛、极光冰川岛" },
    anchor_medal = { name="古锚章", icon="anchor_medal", cat="mat", stack=30, sell=55, desc="博物馆用料 · 灯塔礁、风铃高地、风暴失落遗迹" },
    -- 基础与加工材料
    wood            = { name = "木材",     icon = "wood",           cat = "mat",  stack = 99, sell = 1,  desc = "扩建木筏与制作基础材料" },
    scrap           = { name = "废料",     icon = "scrap",          cat = "mat",  stack = 99, sell = 2,  desc = "可锻造成钉子与金属工具" },
    coin            = { name = "金币",     icon = "coin",           cat = "mat",  stack = 9999, sell = 1, desc = "与海上商人交易的货币" },
    leaf            = { name = "棕榈叶",   icon = "leaf",           cat = "mat",  stack = 99, sell = 1,  desc = "编织绳索、布料与船帆" },
    plastic         = { name = "塑料",     icon = "plastic",        cat = "mat",  stack = 99, sell = 2,  desc = "制作容器与自动设施材料" },
    plank           = { name = "木板",     icon = "plank",          cat = "mat",  stack = 99, sell = 3,  desc = "平整坚固的建筑木板" },
    nail            = { name = "钉子",     icon = "nail",           cat = "mat",  stack = 99, sell = 2,  desc = "加固木筏与设施连接件" },
    rope            = { name = "绳索",     icon = "rope",           cat = "mat",  stack = 99, sell = 2,  desc = "绑扎木筏与渔具必需品" },
    cloth           = { name = "布料",     icon = "cloth",          cat = "mat",  stack = 99, sell = 5,  desc = "制作船帆与温暖床铺" },
    metal           = { name = "金属锭",   icon = "metal",          cat = "mat",  stack = 99, sell = 8,  desc = "熔炉冶炼的精炼金属" },
    glass           = { name = "玻璃",     icon = "glass",          cat = "mat",  stack = 99, sell = 7,  desc = "海沙烧制，可建造温室" },
    sand            = { name = "细沙",     icon = "sand",           cat = "mat",  stack = 99, sell = 1,  desc = "海岛采集，可烧制玻璃" },
    stone           = { name = "石头",     icon = "stone",          cat = "mat",  stack = 99, sell = 2,  desc = "搭建熔炉与灶台的石块" },
    clay            = { name = "黏土",     icon = "clay",           cat = "mat",  stack = 99, sell = 3,  desc = "海岛泥土，耐火建材原料" },
    straw           = { name = "稻草",     icon = "straw",          cat = "mat",  stack = 99, sell = 2,  desc = "搭建鸡舍与喂养家禽" },
    deep_pearl      = { name = "深海明珠", icon = "deep_pearl",     cat = "mat",  stack = 30, sell = 36, desc = "潜海采珠蚌与深海宝箱珍材" },
    steam_core      = { name = "蒸汽核心", icon = "steam_core",     cat = "mat",  stack = 20, sell = 58, desc = "沉船秘箱与远岛遗迹动力核" },
    coral_alloy     = { name = "珊瑚精钢", icon = "coral_alloy",    cat = "mat",  stack = 30, sell = 75, desc = "2级工作台锻造的高阶船壳钢" },
    royal_compass   = { name = "皇家海仪", icon = "royal_compass",  cat = "mat",  stack = 10, sell = 120,desc = "3级工作台精制的巨轮导航仪" },
    herb            = { name = "海薄荷草", icon = "herb",           cat = "mat",  stack = 30, sell = 6,  desc = "岛屿采摘，可煮凉茶解暑止吐", use = { hp = 8, sick = -18, cool = 4 } },
    chart_piece     = { name = "航海图碎片", icon = "chart_piece",  cat = "mat",  stack = 20, sell = 0,  desc = "集齐3张解锁远海航路" },
    message_note    = { name = "漂流纸条", icon = "message_note",   cat = "mat",  stack = 20, sell = 5,  desc = "拆开标注海面藏宝X点", use = { action = "message_note" } },
    obsidian        = { name = "黑曜矿石", icon = "obsidian",       cat = "mat",  stack = 50, sell = 24, desc = "火山熔岩凝结的玄铁黑矿" },
    ice_crystal     = { name = "极光冰晶", icon = "ice_crystal",    cat = "mat",  stack = 50, sell = 26, desc = "冰川裂谷凝结的恒冷晶簇" },
    ambergris       = { name = "深海龙涎香",icon = "ambergris",     cat = "mat",  stack = 20, sell = 55, desc = "蓝鲸伴生的珍贵香料矿蜡" },
    abyssal_relic   = { name = "深渊古印", icon = "abyssal_relic",  cat = "mat",  stack = 20, sell = 95, desc = "风暴遗迹深海守护者秘印" },
    glow_kelp       = { name = "荧光海藻", icon = "glow_kelp",      cat = "mat",  stack = 50, sell = 12, desc = "深藻区发亮海草，可照亮" },
    sulfur          = { name = "火山硫磺", icon = "sulfur",         cat = "mat",  stack = 50, sell = 14, desc = "热泉喷口采得的高能矿晶" },
    sunstone        = { name = "炽阳火石", icon = "sunstone",       cat = "mat",  stack = 20, sell = 68, desc = "黑曜锻炉融铸的恒温火核", use = { warm = 14, wet = -40 } },
    lighthouse_lens = { name = "灯塔棱镜", icon = "lighthouse_lens",cat = "mat",  stack = 10, sell = 65, desc = "修复古代灯塔所需聚光镜" },
    whale_oil       = { name = "黄金鲸油", icon = "whale_oil",      cat = "mat",  stack = 20, sell = 38, desc = "蒸汽加注燃料或长效照明", use = { fuel = 60, warm = 6 } },

    -- 航海奇物遗珍（来自《潮塘模拟器》 · 赶海挖沙 / 黄金鱼潮 / 巨兽救援 / 沉船秘箱）
    relic_glass_float      = { name = "玻璃浮球",   icon = "relic_glass_float",      cat = "mat", stack = 10, sell = 60,  relic = true, rarity = 2, desc = "渔网旧浮球 · 可售换金币" },
    relic_sextant          = { name = "黄铜六分仪", icon = "relic_sextant",          cat = "mat", stack = 10, sell = 85,  relic = true, rarity = 3, desc = "古航海星仪 · 可售换金币" },
    relic_spyglass         = { name = "船长望远镜", icon = "relic_spyglass",         cat = "mat", stack = 10, sell = 95,  relic = true, rarity = 3, desc = "雕纹铜镜筒 · 可售换金币" },
    relic_anchor_seal      = { name = "沉船锚印",   icon = "relic_anchor_seal",      cat = "mat", stack = 10, sell = 110, relic = true, rarity = 3, desc = "沉船铜印玺 · 可售换金币" },
    relic_nautilus_cup     = { name = "鹦鹉螺金杯", icon = "relic_nautilus_cup",     cat = "mat", stack = 10, sell = 145, relic = true, rarity = 4, desc = "镶金海螺杯 · 罕见奇物" },
    relic_night_pearl      = { name = "海底夜明珠", icon = "relic_night_pearl",      cat = "mat", stack = 10, sell = 165, relic = true, rarity = 4, desc = "幽海夜光珠 · 罕见奇物" },
    relic_coral_crown      = { name = "珊瑚皇冠",   icon = "relic_coral_crown",      cat = "mat", stack = 10, sell = 180, relic = true, rarity = 4, desc = "王族珊瑚冠 · 罕见奇物" },
    relic_dragon_astrolabe = { name = "龙纹星盘",   icon = "relic_dragon_astrolabe", cat = "mat", stack = 10, sell = 240, relic = true, rarity = 5, desc = "失落海星盘 · 传说遗珍" },
    relic_sapphire_chalice = { name = "海蓝圣杯",   icon = "relic_sapphire_chalice", cat = "mat", stack = 10, sell = 260, relic = true, rarity = 5, desc = "蓝宝金圣杯 · 传说遗珍" },
    relic_gold_galleon     = { name = "黄金帆船像", icon = "relic_gold_galleon",     cat = "mat", stack = 10, sell = 320, relic = true, rarity = 5, desc = "纯金大帆船 · 传说遗珍" },

    -- 食物与饮品
    coconut         = { name = "椰子",     icon = "coconut",        cat = "food", stack = 20, sell = 4,  desc = "应急解渴 +12 · 饱腹 +8", use = { water = 12, food = 8 } },
    cup_empty       = { name = "空水杯",   icon = "cup_empty",      cat = "food", stack = 10, sell = 2,  desc = "在筏边舀海水后蒸馏", scoopable = true },
    cup_seawater    = { name = "海水杯",   icon = "cup_seawater",   cat = "food", stack = 10, sell = 0,  desc = "建议蒸馏；急饮解渴+12会反胃", use = { water = 12, hp = -8, sick = 25 } },
    cup_freshwater  = { name = "淡水杯",   icon = "cup_freshwater", cat = "food", stack = 20, sell = 5,  desc = "清甜淡水 · 解渴 +42", use = { water = 42, food = 0 } },
    herbal_tea      = { name = "海草凉茶", icon = "herbal_tea",     cat = "food", stack = 20, sell = 18, desc = "解渴+28 · 解暑止吐 · 体力+15", use = { water = 28, food = 8, hp = 15, cool = 10, sick = -999 } },
    fish_sardine    = { name = "沙丁鱼",   icon = "fish_sardine",   cat = "food", stack = 20, sell = 3,  rawRisk = 0.30, desc = "生吃易闹肚子，烤熟更稳妥", use = { water = 0, food = 6 } },
    fish_mackerel   = { name = "鲭鱼",     icon = "fish_mackerel",  cat = "food", stack = 20, sell = 5,  rawRisk = 0.30, desc = "生吃易反胃，烤食饱腹翻倍", use = { water = 0, food = 8 } },
    fish_seabream   = { name = "海鲷",     icon = "fish_seabream",  cat = "food", stack = 20, sell = 9,  rawRisk = 0.25, desc = "鲜嫩中海鱼，建议上烤架", use = { water = 0, food = 10 } },
    fish_grouper    = { name = "石斑鱼",   icon = "fish_grouper",   cat = "food", stack = 20, sell = 12, rawRisk = 0.25, desc = "肥美石斑鱼，适合煮汤烤制", use = { water = 0, food = 12 } },
    fish_salmon     = { name = "海鲑鱼",   icon = "fish_salmon",    cat = "food", stack = 20, sell = 14, rawRisk = 0.20, desc = "富含油脂的中海珍鱼", use = { water = 0, food = 14 } },
    fish_lobster    = { name = "海龙虾",   icon = "fish_lobster",   cat = "food", stack = 20, sell = 28, rawRisk = 0.20, desc = "珊瑚海域红虾，蟹虾宴主材", use = { water = 0, food = 16 } },
    fish_lantern    = { name = "灯笼鱼",   icon = "fish_lantern",   cat = "food", stack = 20, sell = 18, rawRisk = 0.35, desc = "夜晚深海荧光鱼，生吃风险高", use = { water = 0, food = 10 } },
    fish_golden     = { name = "金锦鲤",   icon = "fish_golden",    cat = "food", stack = 20, sell = 45, desc = "稀有金鱼 · 售价高也可食用", use = { water = 8, food = 18, hp = 12 } },
    fish_tuna       = { name = "金枪鱼",   icon = "fish_tuna",      cat = "food", stack = 20, sell = 25, rawRisk = 0.20, desc = "远海大型美味海鱼", use = { water = 0, food = 16 } },
    fish_rainbow    = { name = "彩虹鱼",   icon = "fish_rainbow",   cat = "food", stack = 20, sell = 80, desc = "雨后远海传说彩鱼", use = { water = 10, food = 25 } },
    fish_cooked     = { name = "烤鱼",     icon = "fish_cooked",    cat = "food", stack = 20, sell = 8,  desc = "饱腹 +34 · 体力 +6", use = { food = 34, hp = 6 } },
    shark_meat      = { name = "鲨鱼肉",   icon = "shark_meat",     cat = "food", stack = 20, sell = 16, rawRisk = 0.45, desc = "厚实鲨鱼排，生吃易反胃", use = { food = 22, hp = 4 } },
    potato          = { name = "土豆",     icon = "potato",         cat = "food", stack = 20, sell = 4,  rawRisk = 0.25, desc = "饱腹 +12 · 烤熟香甜不反胃", use = { food = 12 } },
    potato_baked    = { name = "烤土豆",   icon = "potato_baked",   cat = "food", stack = 20, sell = 7,  desc = "饱腹 +25 · 暖胃回温", use = { food = 25, warm = 4 } },
    carrot          = { name = "胡萝卜",   icon = "carrot",         cat = "food", stack = 20, sell = 5,  desc = "解渴 +5 · 饱腹 +14", use = { water = 5, food = 14 } },
    tomato          = { name = "番茄",     icon = "tomato",         cat = "food", stack = 20, sell = 6,  desc = "解渴 +12 · 饱腹 +10", use = { water = 12, food = 10 } },
    watermelon      = { name = "西瓜",     icon = "watermelon",     cat = "food", stack = 20, sell = 18, desc = "解渴 +30 · 饱腹 +10 · 降温", use = { water = 30, food = 10, cool = 6 } },
    pumpkin         = { name = "南瓜",     icon = "pumpkin",        cat = "food", stack = 20, sell = 30, desc = "饱腹 +32 · 炖菜主料", use = { food = 32 } },
    strawberry      = { name = "草莓",     icon = "strawberry",     cat = "food", stack = 20, sell = 12, desc = "解渴 +10 · 饱腹 +16", use = { water = 10, food = 16 } },
    berry           = { name = "海岛浆果", icon = "berry",          cat = "food", stack = 20, sell = 3,  desc = "解渴 +8 · 饱腹 +8", use = { water = 8, food = 8 } },
    egg             = { name = "鸡蛋",     icon = "egg",            cat = "food", stack = 20, sell = 8,  rawRisk = 0.20, desc = "生食略腥，料理主材", use = { food = 14 } },
    honey           = { name = "蜂蜜",     icon = "honey",          cat = "food", stack = 20, sell = 16, desc = "饱腹 +20 · 体力 +12", use = { food = 20, hp = 12 } },
    dish_fish_soup  = { name = "鲜鱼浓汤", icon = "dish_fish_soup", cat = "food", stack = 10, sell = 28, desc = "解渴 +22 · 饱腹 +52 · 暖身", use = { water = 22, food = 52, hp = 15, warm = 6 } },
    dish_crab_feast = { name = "香烤红蟹", icon = "dish_crab_feast",cat = "food", stack = 10, sell = 48, desc = "饱腹 +65 · 体力 +22 · 饱足", use = { food = 65, hp = 22, satiated = 1800 } },
    dish_veggie_stew= { name = "田园炖菜", icon = "dish_veggie_stew", cat = "food", stack = 10, sell = 26, desc = "饱腹 +45 · 暖胃 · 饱足", use = { food = 45, warm = 5, satiated = 1800 } },
    dish_fruit_juice= { name = "鲜榨果汁", icon = "dish_fruit_juice", cat = "food", stack = 10, sell = 32, desc = "解渴 +60 · 降温 +8 · 回血", use = { water = 60, hp = 10, cool = 8 } },
    dish_honey_cake = { name = "蜂蜜松饼", icon = "dish_honey_cake", cat = "food", stack = 10, sell = 38, desc = "饱腹 +40 · 经验 +20%", use = { food = 40, xpBoost = 600 } },
    frost_berry     = { name = "冰霜浆果", icon = "frost_berry",    cat = "food", stack = 30, sell = 11, desc = "极地冷果，解渴+16降暑+8", use = { water = 16, food = 10, cool = 8 } },
    crab_lava       = { name = "熔岩赤蟹", icon = "crab_lava",      cat = "food", stack = 20, sell = 42, rawRisk = 0.25, desc = "火山口红蟹，烤炖风味绝佳", use = { food = 18, warm = 4 } },
    fish_ice_cod    = { name = "极地冰鳕", icon = "fish_ice_cod",   cat = "food", stack = 20, sell = 36, rawRisk = 0.20, desc = "冰海珍鳕鱼，肉质鲜嫩耐寒", use = { food = 18, cool = 3 } },
    fish_angler     = { name = "深渊灯鱼", icon = "fish_angler",    cat = "food", stack = 20, sell = 62, rawRisk = 0.35, desc = "深渊猛鱼，炖汤滋补极强", use = { food = 22 } },
    dish_ice_pot    = { name = "极地雪蟹锅", icon = "dish_crab_feast",cat = "food", stack = 10, sell = 78, desc = "饱腹+80回血+25，防寒防暑", use = { food = 80, hp = 25, warm = 8, satiated = 2400 } },
    dish_whale_feast= { name = "龙涎鲸油宴", icon = "dish_fish_soup", cat = "food", stack = 10, sell = 92, desc = "全满补给并获双倍经验", use = { water = 50, food = 85, hp = 35, xpBoost = 1200, satiated = 2400 } },
    dish_frost_drink= { name = "冰晶冷萃饮", icon = "herbal_tea",     cat = "food", stack = 10, sell = 38, desc = "解渴+55降温+15解反胃", use = { water = 55, hp = 12, cool = 15, sick = -999 } },

    -- 穿戴装备（head / body / charm）
    equip_straw_hat   = { name = "编织草帽", icon = "equip_straw_hat",   cat = "equip", slot = "head",  stack = 5, sell = 12, stats = { hotMit = 0.65, heatShield = 8 }, desc = "头部 · 遮阳防晒，暴晒降65%" },
    equip_diving_cap  = { name = "黄铜潜帽", icon = "equip_diving_cap",  cat = "equip", slot = "head",  stack = 5, sell = 30, stats = { oxBonus = 35, wetMit = 0.30 }, desc = "头部 · 水下供氧+35，防泼溅" },
    equip_raincoat    = { name = "防水雨衣", icon = "equip_raincoat",    cat = "equip", slot = "body",  stack = 5, sell = 22, stats = { wetMit = 0.85, coldMit = 0.35 }, desc = "身体 · 雨暴防潮85%，微保暖" },
    equip_wool_coat   = { name = "厚羊毛大衣",icon= "equip_wool_coat",   cat = "equip", slot = "body",  stack = 5, sell = 34, stats = { coldMit = 0.85, wetMit = 0.40 }, desc = "身体 · 寒夜御寒85%，暖身护体" },
    equip_thermal_suit= { name = "恒温探险服",icon= "equip_thermal_suit",cat = "equip", slot = "body",  stack = 5, sell = 88, stats = { hotMit = 0.85, coldMit = 0.85, wetMit = 0.90 }, desc = "身体 · 冰火两极双防85%" },
    equip_coral_charm = { name = "珊瑚护符", icon = "equip_coral_charm", cat = "equip", slot = "charm", stack = 5, sell = 28, stats = { hotMit = 0.35, coldMit = 0.35, sickMit = 0.50 }, desc = "饰品 · 调和冷热，反胃减半" },
    ghost_lantern     = { name = "幽灵提灯", icon = "ghost_lantern",     cat = "equip", slot = "charm", stack = 5, sell = 85, stats = { abyssSight = true, nightSafe = true, coldMit = 0.25 }, desc = "饰品 · 照亮深渊破除黑夜暗角" },
    icebreaker_kit    = { name = "破冰撞角", icon = "icebreaker_kit",    cat = "equip", slot = "charm", stack = 5, sell = 72, stats = { speedBonus = 0.12, iceBonus = 2 }, desc = "饰品 · 航速+12%，碎冰加倍" },

    -- 工具
    hook            = { name = "木制抓钩", icon = "hook",           cat = "tool", stack = 1,  sell = 0,  desc = "打捞距离 4.6 米" },
    hook_2          = { name = "铁制抓钩", icon = "hook_2",         cat = "tool", stack = 1,  sell = 15, desc = "打捞距离 +0.8 米" },
    hook_3          = { name = "精钢抓钩", icon = "hook_3",         cat = "tool", stack = 1,  sell = 30, desc = "打捞距离 +1.6 米" },
    rod             = { name = "木制鱼竿", icon = "rod",            cat = "tool", stack = 1,  sell = 8,  desc = "甩竿垂钓，咬钩直接拉杆" },
    rod_2           = { name = "竹节鱼竿", icon = "rod_2",          cat = "tool", stack = 1,  sell = 18, desc = "拉杆成功率 +10% · 咬钩更快" },
    rod_3           = { name = "金属鱼竿", icon = "rod_3",          cat = "tool", stack = 1,  sell = 35, desc = "拉杆成功率 +20% · 易出海珍" },
    rod_4           = { name = "碳素鱼竿", icon = "rod_4",          cat = "tool", stack = 1,  sell = 60, desc = "拉杆成功率 +30% · 极速咬钩" },
    spear           = { name = "防身鱼叉", icon = "spear",          cat = "tool", stack = 1,  sell = 20, desc = "可装备登岛，也能击退鲨鱼" },
    watering_can    = { name = "铜洒水壶", icon = "watering_can",   cat = "tool", stack = 1,  sell = 18, desc = "为种植箱作物浇水" },
    shovel          = { name = "海岛铁铲", icon = "shovel",         cat = "tool", stack = 1,  sell = 16, desc = "在岛上挖掘沙砾与宝藏X点" },
    telescope       = { name = "黄铜望远镜", icon = "telescope",    cat = "tool", stack = 1,  sell = 24, desc = "使用揭示大范围海图迷雾", use = { action = "telescope" } },
    radio_beacon    = { name = "远洋无线电", icon = "radio_beacon", cat = "tool", stack = 1,  sell = 48, desc = "追踪未探明岛屿与古灯塔", use = { action = "radio_beacon" } },
    harpoon_steel   = { name = "精钢三叉戟", icon = "harpoon_steel",cat = "tool", stack = 1,  sell = 45, desc = "可装备登岛，水下射叉伤害翻倍" },

    -- 种子
    seed_potato     = { name = "土豆种子", icon = "seed_potato",    cat = "seed", stack = 30, sell = 2,  desc = "1级种植，3分收获可烤熟" },
    seed_carrot     = { name = "胡萝卜种", icon = "seed_carrot",    cat = "seed", stack = 30, sell = 3,  desc = "3级种植，清脆解渴又顶饿" },
    seed_tomato     = { name = "番茄种子", icon = "seed_tomato",    cat = "seed", stack = 30, sell = 4,  desc = "5级种植，可重复收获3次" },
    seed_watermelon = { name = "西瓜种子", icon = "seed_watermelon",cat = "seed", stack = 30, sell = 6,  desc = "8级种植，清凉降温大西瓜" },
    seed_pumpkin    = { name = "南瓜种子", icon = "seed_pumpkin",   cat = "seed", stack = 30, sell = 8,  desc = "4级可用 · 丰产金黄大南瓜" },
    seed_strawberry = { name = "草莓种子", icon = "seed_strawberry",cat = "seed", stack = 30, sell = 6,  desc = "12级种植，可重复收获5次" },
    sapling_coconut = { name = "椰子树苗", icon = "sapling_coconut",cat = "seed", stack = 10, sell = 15, desc = "甲板盆栽稳定产椰子" },
}

C.ItemOrder = {
    "claw_part","tusk_part","venom_part","jelly_part","magma_part","frost_part","thunder_part","star_part",
    "reef_gem", "anchor_medal",
    "wood", "scrap", "coin", "leaf", "plastic", "plank", "nail", "rope", "cloth",
    "metal", "glass", "sand", "stone", "clay", "straw", "herb", "obsidian", "ice_crystal", "glow_kelp", "sulfur",
    "ambergris", "sunstone", "abyssal_relic", "lighthouse_lens", "whale_oil", "chart_piece", "message_note",
    "deep_pearl", "steam_core", "coral_alloy", "royal_compass",
    "relic_glass_float", "relic_sextant", "relic_spyglass", "relic_anchor_seal",
    "relic_nautilus_cup", "relic_night_pearl", "relic_coral_crown",
    "relic_dragon_astrolabe", "relic_sapphire_chalice", "relic_gold_galleon",
    "coconut", "cup_empty", "cup_seawater", "cup_freshwater", "herbal_tea", "dish_frost_drink",
    "fish_sardine", "fish_mackerel", "fish_seabream", "fish_grouper", "fish_salmon", "fish_lobster",
    "fish_lantern", "fish_golden", "fish_tuna", "fish_rainbow", "crab_lava", "fish_ice_cod", "fish_angler",
    "fish_cooked", "shark_meat", "potato", "potato_baked", "carrot", "tomato", "watermelon", "pumpkin", "strawberry",
    "berry", "frost_berry", "egg", "honey", "dish_fish_soup", "dish_crab_feast", "dish_veggie_stew",
    "dish_fruit_juice", "dish_honey_cake", "dish_ice_pot", "dish_whale_feast",
    "equip_straw_hat", "equip_diving_cap", "equip_raincoat", "equip_wool_coat", "equip_thermal_suit",
    "equip_coral_charm", "ghost_lantern", "icebreaker_kit",
    "hook", "hook_2", "hook_3", "rod", "rod_2", "rod_3", "rod_4", "spear", "harpoon_steel",
    "watering_can", "shovel", "telescope", "radio_beacon",
    "seed_potato", "seed_carrot", "seed_tomato", "seed_pumpkin", "seed_watermelon", "seed_strawberry", "sapling_coconut",
}

C.HudResources = { "wood", "scrap", "coin" }

-- ---------------------------------------------------------------------------
-- 生存与升级
-- ---------------------------------------------------------------------------
C.Survival = {
    max           = 100,
    waterDecay    = 0.28,
    foodDecay     = 0.18,
    starveDamage  = 1.25,
    regen         = 0.34,
    baseSlots     = 18,
    chestSlots    = 12,
    overflowCap   = 12,
    thirstThresh  = 25,
    hungerThresh  = 25,
    hpLowThresh   = 30,
    wetThresh     = 60,
    satiatedThresh= 80,
    tempNeutralMin= 15,
    tempNeutralMax= 35,
    seawaterHarmHp= 8,
}

C.Level = {
    xpPerSalvage = 12,
    need = {
        50, 90, 140, 200, 270, 350, 440, 540, 650, 770,
        900, 1040, 1190, 1350, 1520, 1700, 1890, 2090, 2300, 2520,
        2750, 2990, 3240, 3500, 3800, 4120, 4460, 4820, 5200, 5600,
        6020, 6460,
    },
}

-- ---------------------------------------------------------------------------
-- 钓鱼（§4.4）
-- ---------------------------------------------------------------------------
C.Fish = {
    { id = "fish_sardine",  name = "沙丁鱼",   rarity = "普通", zone = "near",        phase = "all",   safeW = 0.40, speed = 0.55, pullBase = 0.86, xp = 15,  sell = 3 },
    { id = "fish_mackerel", name = "鲭鱼",     rarity = "普通", zone = "near",        phase = "day",   safeW = 0.35, speed = 0.72, pullBase = 0.84, xp = 20,  sell = 5 },
    { id = "fish_seabream", name = "海鲷",     rarity = "少见", zone = "mid",         phase = "twi",   safeW = 0.30, speed = 0.80, pullBase = 0.74, xp = 30,  sell = 9 },
    { id = "fish_grouper",  name = "石斑鱼",   rarity = "少见", zone = "reef",        phase = "all",   safeW = 0.28, speed = 0.68, pullBase = 0.72, xp = 35,  sell = 12 },
    { id = "fish_salmon",   name = "海鲑鱼",   rarity = "少见", zone = "mid",         phase = "all",   safeW = 0.27, speed = 0.78, pullBase = 0.70, xp = 38,  sell = 14 },
    { id = "fish_lobster",  name = "海龙虾",   rarity = "稀有", zone = "reef",        phase = "all",   safeW = 0.23, speed = 0.86, pullBase = 0.58, xp = 55,  sell = 28 },
    { id = "fish_lantern",  name = "灯笼鱼",   rarity = "稀有", zone = "all",         phase = "night", safeW = 0.25, speed = 0.96, pullBase = 0.60, xp = 45,  sell = 18 },
    { id = "fish_golden",   name = "金锦鲤",   rarity = "稀有", zone = "mid",         phase = "day",   safeW = 0.24, speed = 0.95, pullBase = 0.56, xp = 85,  sell = 45 },
    { id = "fish_tuna",     name = "金枪鱼",   rarity = "稀有", zone = "far",         phase = "day",   safeW = 0.22, speed = 1.05, pullBase = 0.54, xp = 60,  sell = 25 },
    { id = "fish_rainbow",  name = "彩虹鱼",   rarity = "传说", zone = "far",         phase = "rain",  safeW = 0.18, speed = 1.25, pullBase = 0.44, xp = 120, sell = 80 },
    { id = "crab_lava",     name = "熔岩赤蟹", rarity = "稀有", zone = "volcano",     phase = "all",   safeW = 0.21, speed = 1.02, pullBase = 0.56, xp = 85,  sell = 42 },
    { id = "fish_ice_cod",  name = "极地冰鳕", rarity = "少见", zone = "glacier",     phase = "all",   safeW = 0.25, speed = 0.92, pullBase = 0.70, xp = 75,  sell = 36 },
    { id = "fish_angler",   name = "深渊灯鱼", rarity = "传说", zone = "storm_grave", phase = "night", safeW = 0.18, speed = 1.22, pullBase = 0.42, xp = 135, sell = 62 },
}

C.RelicPool = {
    { id = "relic_glass_float",      w = 24, rarity = 2, tag = "少见" },
    { id = "relic_sextant",          w = 18, rarity = 3, tag = "稀有" },
    { id = "relic_spyglass",         w = 16, rarity = 3, tag = "稀有" },
    { id = "relic_anchor_seal",      w = 14, rarity = 3, tag = "稀有" },
    { id = "relic_nautilus_cup",     w = 9,  rarity = 4, tag = "史诗" },
    { id = "relic_night_pearl",      w = 8,  rarity = 4, tag = "史诗" },
    { id = "relic_coral_crown",      w = 7,  rarity = 4, tag = "史诗" },
    { id = "relic_dragon_astrolabe", w = 4,  rarity = 5, tag = "传说" },
    { id = "relic_sapphire_chalice", w = 3,  rarity = 5, tag = "传说" },
    { id = "relic_gold_galleon",     w = 2,  rarity = 5, tag = "传说" },
}

-- ---------------------------------------------------------------------------
-- 建造（§4.6，cat: base | facility | home）
-- ---------------------------------------------------------------------------
C.Builds = {
    { id = "foundation",   name = "木筏地基", icon = "foundation",   cat = "base",     level = 1, w = 1, h = 1, xp = 10, comfort = 0,  cost = { { "wood", 4 } },                                      desc = "贴边扩建 1 格木筏" },
    { id = "chest",        name = "储物箱",   icon = "chest",        cat = "base",     level = 1, w = 1, h = 1, xp = 20, comfort = 2,  cost = { { "wood", 6 }, { "scrap", 1 } },                      desc = "背包容量 +12 格" },
    { id = "purifier",     name = "净水器",   icon = "purifier",     cat = "facility", level = 1, w = 1, h = 1, xp = 25, comfort = 2,  cost = { { "wood", 6 }, { "scrap", 3 } },                      desc = "海水蒸馏成淡水" },
    { id = "grill",        name = "烤架",     icon = "grill",        cat = "facility", level = 1, w = 1, h = 1, xp = 25, comfort = 2,  cost = { { "wood", 5 }, { "scrap", 2 } },                      desc = "烤制鱼肉与土豆" },
    { id = "planter",      name = "种植箱",   icon = "planter",      cat = "home",     level = 2, w = 1, h = 1, xp = 25, comfort = 4,  cost = { { "wood", 8 }, { "leaf", 4 } },                       desc = "甲板种菜收获食材" },
    { id = "sail",         name = "船帆",     icon = "sail",         cat = "base",     level = 2, w = 1, h = 1, xp = 35, comfort = 3,  cost = { { "wood", 6 }, { "leaf", 8 } },                       desc = "大幅提升航速 +40%" },
    { id = "workbench",    name = "工作台",   icon = "workbench",    cat = "facility", level = 2, w = 1, h = 1, xp = 35, comfort = 3,  cost = { { "wood", 6 }, { "scrap", 4 } },                      desc = "解锁工具与高级制作" },
    { id = "net",          name = "打捞网",   icon = "net",          cat = "base",     level = 3, w = 1, h = 1, xp = 30, comfort = 2,  edgeOnly = true, cost = { { "rope", 4 }, { "plank", 2 } },       desc = "自动收集，可选打捞目标" },
    { id = "anchor",       name = "船锚",     icon = "anchor",       cat = "base",     level = 3, w = 1, h = 1, xp = 30, comfort = 2,  cost = { { "scrap", 6 }, { "rope", 2 } },                      desc = "停泊抗流不再漂移" },
    { id = "bed",          name = "简易床",   icon = "bed",          cat = "home",     level = 4, w = 1, h = 1, xp = 30, comfort = 8,  cost = { { "plank", 4 }, { "cloth", 3 } },                     desc = "夜晚休息天亮回血" },
    { id = "rain_catcher", name = "集雨桶",   icon = "rain_catcher", cat = "facility", level = 4, w = 1, h = 1, xp = 30, comfort = 3,  cost = { { "plank", 4 }, { "cloth", 2 } },                     desc = "雨天自动收集淡水" },
    { id = "lantern",      name = "暖光灯笼", icon = "lantern",      cat = "home",     level = 3, w = 1, h = 1, xp = 20, comfort = 6,  cost = { { "wood", 3 }, { "scrap", 2 } },                      desc = "照亮夜晚防范围缩水" },
    { id = "shark_fence",  name = "防鲨栅栏", icon = "shark_fence",  cat = "base",     level = 4, w = 1, h = 1, xp = 25, comfort = 3,  edgeOnly = true, cost = { { "plank", 3 }, { "nail", 4 } },       desc = "保护木筏免受啃咬" },
    { id = "smelter",      name = "熔炉",     icon = "smelter",      cat = "facility", level = 6, w = 1, h = 1, xp = 45, comfort = 3,  cost = { { "stone", 8 }, { "clay", 4 } },                      desc = "把废料沙子炼锭玻璃" },
    { id = "loom",         name = "织布机",   icon = "loom",         cat = "facility", level = 5, w = 1, h = 1, xp = 35, comfort = 4,  cost = { { "plank", 4 }, { "rope", 4 } },                      desc = "棕榈叶编织布料" },
    { id = "stew_pot",     name = "炖锅",     icon = "stew_pot",     cat = "facility", level = 4, w = 1, h = 1, xp = 45, comfort = 5,  cost = { { "metal", 3 }, { "plank", 2 } },                     desc = "熬煮浓汤、炖菜与解毒热茶" },
    { id = "coop",         name = "鸡舍",     icon = "coop",         cat = "home",     level = 10, w = 1, h = 1, xp = 50, comfort = 10, cost = { { "plank", 8 }, { "nail", 6 }, { "straw", 4 } },       desc = "自动产蛋，喂蔬菜多产1枚" },
    { id = "beehive",      name = "蜂箱",     icon = "beehive",      cat = "home",     level = 11, w = 1, h = 1, xp = 50, comfort = 10, cost = { { "plank", 6 }, { "leaf", 6 } },                      desc = "自动产蜜，可给同层作物授粉" },
    { id = "greenhouse",   name = "温室",     icon = "greenhouse",   cat = "home",     level = 14, w = 1, h = 1, xp = 60, comfort = 14, cost = { { "glass", 6 }, { "metal", 4 } },                     desc = "作物生长加速30%" },
    { id = "sprinkler",    name = "自动灌溉", icon = "sprinkler",    cat = "home",     level = 12, w = 1, h = 1, xp = 45, comfort = 6,  cost = { { "metal", 3 }, { "plastic", 4 } },                   desc = "自动浇灌船上作物" },
    { id = "aquarium", name = "海洋水族馆", icon = "aquarium", cat = "home", level = 8, w = 1, h = 1, xp = 85, comfort = 16, cost = { {"reef_gem",2},{"glass",5},{"plank",6} }, desc = "环礁、彩礁或冰川采晶" },
    { id = "museum", name = "海洋博物馆", icon = "museum", cat = "home", level = 10, w = 1, h = 1, xp = 90, comfort = 18, cost = { {"anchor_medal",2},{"metal",4},{"plank",8} }, desc = "灯塔、风铃或风暴岛寻章" },
    {id="armory",name="武器工坊",icon="armory",cat="facility",level=2,w=1,h=1,xp=30,comfort=3,cost={{"wood",6},{"scrap",3}},desc="制作武器，查看材料产地"},
    {id="smithy",name="锻造台",icon="smithy",cat="facility",level=4,w=1,h=1,xp=40,comfort=4,cost={{"stone",6},{"metal",2},{"wood",3}},desc="强化至+5，+3可镶嵌"},
    {id="arms_hall",name="武器陈列馆",icon="arms_hall",cat="home",level=6,w=1,h=1,xp=50,comfort=12,cost={{"plank",5},{"glass",3},{"metal",2}},desc="收藏与陈列武器"},
    {id="ammo_bench",name="弹药台",icon="ammo_bench",cat="facility",level=3,w=1,h=1,xp=30,comfort=3,cost={{"plank",3},{"scrap",3}},desc="制作箭矢、弹丸和特种弹"},
    {id="brewery",name="海风酿酒坊",icon="brewery",cat="home",level=6,w=1,h=1,xp=55,comfort=8,cost={{"plank",6},{"metal",3},{"glass",3}},desc="用奇遇花材调制六款酒"},
    {id="botany",name="奇花暖房",icon="botany",cat="home",level=7,w=1,h=1,xp=60,comfort=10,cost={{"glass",5},{"wood",6},{"clay",2}},desc="繁育奇遇种源，收获花材"},
    {id="cellar",name="珍酿酒窖",icon="cellar",cat="home",level=8,w=1,h=1,xp=70,comfort=14,cost={{"plank",8},{"glass",4},{"metal",2}},desc="陈藏、品鉴与组合特展"},
    { id = "hammock",      name = "海风吊床", icon = "hammock",      cat = "home",     level = 6,  w = 1, h = 1, xp = 25, comfort = 12, cost = { { "cloth", 3 }, { "rope", 4 } },                      desc = "家园舒适度大幅提升" },
    { id = "parasol",      name = "遮阳伞",   icon = "parasol",      cat = "home",     level = 5,  w = 1, h = 1, xp = 20, comfort = 8,  cost = { { "wood", 4 }, { "cloth", 2 } },                      desc = "舒适海滩遮阳装扮" },
}

-- ---------------------------------------------------------------------------
-- 制作配方（§4.7 + 烹饪）
-- ---------------------------------------------------------------------------
C.Recipes = {
    { id = "rope",            out = "rope",            n = 1, wb = 0, time = 2,  xp = 5,  cost = { { "leaf", 2 } },                                         desc = "棕榈叶快速编绳" },
    { id = "rod",             out = "rod",             n = 1, wb = 0, time = 4,  xp = 10, cost = { { "wood", 4 }, { "rope", 2 }, { "scrap", 1 } },          desc = "在木筏边甩竿钓鱼" },
    { id = "plank",           out = "plank",           n = 2, wb = 0, time = 3,  xp = 6,  cost = { { "wood", 3 } },                                         desc = "木材锯成规整木板" },
    { id = "nail",            out = "nail",            n = 2, wb = 1, time = 3,  xp = 6,  cost = { { "scrap", 1 } },                                        desc = "废料敲打成铁钉" },
    { id = "cloth",           out = "cloth",           n = 1, wb = 1, time = 5,  xp = 10, cost = { { "leaf", 6 } },                                         desc = "应急手织布料（织布机省料）" },
    { id = "cup_empty",       out = "cup_empty",       n = 1, wb = 1, time = 3,  xp = 8,  cost = { { "wood", 3 }, { "plastic", 1 } },                       desc = "制作盛装海水水杯" },
    { id = "metal",           out = "metal",           n = 1, wb = 1, time = 10, xp = 12, cost = { { "scrap", 5 }, { "wood", 2 } },                         desc = "应急敲炼金属（熔炉省料）" },
    { id = "glass",           out = "glass",           n = 1, wb = 1, time = 10, xp = 12, cost = { { "sand", 6 }, { "wood", 2 } },                          desc = "应急烧制玻璃（熔炉省料）" },
    { id = "hook_2",          out = "hook_2",          n = 1, wb = 1, time = 6,  xp = 18, cost = { { "metal", 2 }, { "rope", 4 } },                         desc = "打捞范围延伸 +0.8米" },
    { id = "hook_3",          out = "hook_3",          n = 1, wb = 2, time = 8,  xp = 28, cost = { { "metal", 4 }, { "rope", 6 } },                         desc = "打捞范围延伸 +1.6米" },
    { id = "rod_2",           out = "rod_2",           n = 1, wb = 1, time = 6,  xp = 18, cost = { { "plank", 3 }, { "rope", 3 }, { "nail", 2 } },          desc = "竹节竿，咬钩更快" },
    { id = "rod_3",           out = "rod_3",           n = 1, wb = 2, time = 8,  xp = 28, cost = { { "metal", 2 }, { "plank", 2 }, { "rope", 4 } },         desc = "金属竿，拉鱼更稳" },
    { id = "rod_4",           out = "rod_4",           n = 1, wb = 3, time = 10, xp = 40, cost = { { "metal", 4 }, { "plastic", 4 }, { "cloth", 2 } },      desc = "碳素竿，钓彩虹鱼利器" },
    { id = "spear",           out = "spear",           n = 1, wb = 1, time = 6,  xp = 20, cost = { { "plank", 2 }, { "metal", 1 }, { "rope", 1 } },         desc = "快速击退啃筏鲨鱼" },
    { id = "watering_can",    out = "watering_can",    n = 1, wb = 1, time = 5,  xp = 15, cost = { { "metal", 2 }, { "plastic", 2 } },                      desc = "灌溉种植箱作物" },
    { id = "shovel",          out = "shovel",          n = 1, wb = 1, time = 5,  xp = 15, cost = { { "plank", 2 }, { "metal", 1 } },                        desc = "岛屿挖掘沙砾黏土" },
    { id = "telescope",       out = "telescope",       n = 1, wb = 2, time = 6,  xp = 25, cost = { { "metal", 2 }, { "glass", 2 } },                        desc = "远眺海域解锁海图" },
    { id = "dish_fish_soup",  out = "dish_fish_soup",  n = 1, wb = 1, time = 5,  xp = 24, cost = { { "fish_sardine", 1 }, { "potato", 1 }, { "cup_freshwater", 1 } }, desc = "炖锅熬制鲜鱼浓汤" },
    { id = "dish_veggie_stew",out = "dish_veggie_stew",n = 1, wb = 1, time = 5,  xp = 24, cost = { { "carrot", 1 }, { "tomato", 1 }, { "potato", 1 } },     desc = "温暖时蔬炖菜" },
    { id = "dish_fruit_juice",out = "dish_fruit_juice",n = 1, wb = 1, time = 4,  xp = 24, cost = { { "watermelon", 1 }, { "coconut", 1 } },                   desc = "冰爽水果特饮" },
    { id = "dish_honey_cake", out = "dish_honey_cake", n = 1, wb = 2, time = 6,  xp = 30, cost = { { "honey", 1 }, { "egg", 1 }, { "straw", 2 } },          desc = "松软蜂蜜蛋饼" },
    { id = "coral_alloy",     out = "coral_alloy",     n = 1, wb = 2, time = 10, xp = 45, cost = { { "metal", 3 }, { "deep_pearl", 1 }, { "clay", 2 } },       desc = "锻造游艇与邮轮船壳精钢" },
    { id = "royal_compass",   out = "royal_compass",   n = 1, wb = 3, time = 12, xp = 75, cost = { { "chart_piece", 2 }, { "deep_pearl", 2 }, { "glass", 4 }, { "metal", 4 } }, desc = "精制巨型邮轮远洋导航仪" },
    { id = "dish_crab_feast", out = "dish_crab_feast", n = 1, wb = 1, time = 6,  xp = 32, cost = { { "fish_lobster", 1 }, { "herb", 1 } },                  desc = "香烤红蟹大餐" },
    { id = "herbal_tea",      out = "herbal_tea",      n = 1, wb = 0, time = 3,  xp = 15, cost = { { "herb", 2 }, { "cup_freshwater", 1 } },                  desc = "随时调制清凉解毒茶" },
    { id = "equip_straw_hat", out = "equip_straw_hat", n = 1, wb = 0, time = 4,  xp = 16, cost = { { "leaf", 6 }, { "rope", 2 } },                            desc = "遮阳防中暑草帽" },
    { id = "equip_raincoat",  out = "equip_raincoat",  n = 1, wb = 1, time = 6,  xp = 24, cost = { { "cloth", 3 }, { "plastic", 2 } },                        desc = "防水防潮雨衣外套" },
    { id = "equip_wool_coat", out = "equip_wool_coat", n = 1, wb = 2, time = 7,  xp = 32, cost = { { "cloth", 5 }, { "rope", 3 } },                           desc = "寒夜高保暖羊毛大衣" },
    { id = "equip_diving_cap",out = "equip_diving_cap",n = 1, wb = 2, time = 8,  xp = 36, cost = { { "metal", 2 }, { "glass", 2 }, { "plastic", 2 } },        desc = "水下供氧+35潜帽" },
    { id = "equip_coral_charm",out="equip_coral_charm",n = 1, wb = 2, time = 8,  xp = 40, cost = { { "deep_pearl", 1 }, { "glass", 1 }, { "rope", 2 } },      desc = "调和冷热与肠胃护符" },
    { id = "radio_beacon",    out = "radio_beacon",    n = 1, wb = 2, time = 9,  xp = 45, cost = { { "metal", 3 }, { "glass", 2 }, { "glow_kelp", 1 } },          desc = "远海电台定位未知岛与灯塔" },
    { id = "harpoon_steel",   out = "harpoon_steel",   n = 1, wb = 2, time = 8,  xp = 42, cost = { { "metal", 3 }, { "obsidian", 1 }, { "rope", 3 } },            desc = "高伤水下钢叉一叉破大鱼" },
    { id = "lighthouse_lens", out = "lighthouse_lens", n = 1, wb = 2, time = 8,  xp = 48, cost = { { "glass", 4 }, { "metal", 2 }, { "glow_kelp", 2 } },          desc = "点亮远古灯塔必配光学棱镜" },
    { id = "equip_thermal_suit",out="equip_thermal_suit",n=1, wb = 3, time = 12, xp = 85, cost = { { "cloth", 4 }, { "obsidian", 2 }, { "ice_crystal", 2 } },      desc = "融合冰晶火矿的抗极地战衣" },
    { id = "icebreaker_kit",  out = "icebreaker_kit",  n = 1, wb = 3, time = 10, xp = 70, cost = { { "coral_alloy", 1 }, { "ice_crystal", 2 }, { "metal", 3 } },  desc = "加装撞角畅行冰原提速" },
    { id = "ghost_lantern",   out = "ghost_lantern",   n = 1, wb = 3, time = 10, xp = 80, cost = { { "glass", 2 }, { "glow_kelp", 3 }, { "ambergris", 1 } },      desc = "照亮深渊海域的幽魂古灯" },
    { id = "dish_ice_pot",    out = "dish_ice_pot",    n = 1, wb = 2, time = 8,  xp = 45, cost = { { "crab_lava", 1 }, { "frost_berry", 1 }, { "herb", 1 } },      desc = "极地雪蟹火锅抗寒回血" },
    { id = "dish_whale_feast",out = "dish_whale_feast",n = 1, wb = 2, time = 9,  xp = 60, cost = { { "fish_ice_cod", 1 }, { "ambergris", 1 }, { "pumpkin", 1 } },desc = "海味珍馐双倍经验大餐" },
    { id = "dish_frost_drink",out = "dish_frost_drink",n = 1, wb = 1, time = 5,  xp = 26, cost = { { "frost_berry", 1 }, { "herb", 1 }, { "cup_freshwater", 1 } },desc = "冰晶冷萃饮解暑又止吐" },
}

C.StewRecipes = {
    { id = "dish_fish_soup",   out = "dish_fish_soup",   dur = 12, cost = { { "fish_sardine", 1 }, { "potato", 1 }, { "cup_freshwater", 1 } }, label = "鲜鱼浓汤" },
    { id = "dish_veggie_stew", out = "dish_veggie_stew", dur = 12, cost = { { "carrot", 1 }, { "tomato", 1 }, { "potato", 1 } },               label = "田园炖菜" },
    { id = "dish_crab_feast",  out = "dish_crab_feast",  dur = 14, cost = { { "fish_lobster", 1 }, { "herb", 1 } },                             label = "香烤红蟹" },
    { id = "herbal_tea",       out = "herbal_tea",       dur = 8,  cost = { { "herb", 2 }, { "cup_freshwater", 1 } },                           label = "海草凉茶" },
    { id = "fish_cooked",      out = "fish_cooked",      dur = 10, cost = { { "shark_meat", 1 }, { "wood", 1 } },                               label = "鲜嫩烤排" },
    { id = "dish_ice_pot",     out = "dish_ice_pot",     dur = 14, cost = { { "crab_lava", 1 }, { "frost_berry", 1 }, { "herb", 1 } },          label = "雪蟹火锅" },
    { id = "dish_whale_feast", out = "dish_whale_feast", dur = 15, cost = { { "fish_ice_cod", 1 }, { "ambergris", 1 }, { "pumpkin", 1 } },    label = "龙涎珍宴" },
    { id = "dish_frost_drink", out = "dish_frost_drink", dur = 8,  cost = { { "frost_berry", 1 }, { "herb", 1 }, { "cup_freshwater", 1 } },    label = "冰晶冷饮" },
}

-- ---------------------------------------------------------------------------
-- 作物表（§4.13，支持离线绝对时间戳生长）
-- ---------------------------------------------------------------------------
C.Crops = {
    seed_potato     = { id = "potato",     name = "土豆",   seed = "seed_potato",     level = 1, growSec = 180,  yieldMin = 2, yieldMax = 3, regrow = 0, xp = 12 },
    seed_carrot     = { id = "carrot",     name = "胡萝卜", seed = "seed_carrot",     level = 3, growSec = 240,  yieldMin = 2, yieldMax = 3, regrow = 0, xp = 15 },
    seed_tomato     = { id = "tomato",     name = "番茄",   seed = "seed_tomato",     level = 5, growSec = 360,  yieldMin = 3, yieldMax = 4, regrow = 3, xp = 20 },
    seed_watermelon = { id = "watermelon", name = "西瓜",   seed = "seed_watermelon", level = 8, growSec = 600,  yieldMin = 1, yieldMax = 1, regrow = 0, xp = 28 },
    seed_pumpkin    = { id = "pumpkin",    name = "南瓜",   seed = "seed_pumpkin",    level = 4,  growSec = 420, yieldMin = 1, yieldMax = 2, regrow = 0, xp = 28 },
    seed_strawberry = { id = "strawberry", name = "草莓",   seed = "seed_strawberry", level = 12, growSec = 720, yieldMin = 3, yieldMax = 3, regrow = 5, xp = 35 },
    sapling_coconut = { id = "coconut",    name = "椰子盆栽", seed = "sapling_coconut", level = 15, growSec = 1200, yieldMin = 2, yieldMax = 3, regrow = 99, xp = 40 },
}

-- ---------------------------------------------------------------------------
-- 载具升级（§4.2）
-- ---------------------------------------------------------------------------
C.Vehicles = {
    { id = 1, name = "竹筏",     speed = 2.6, sailBonus = 0.40, maxR = 2, decks = 1, camMeters = 14.0, hullR = 1.9, level = 1,
      reqs = {}, cost = {} },
    { id = 2, name = "大帆竹筏", speed = 3.2, sailBonus = 0.50, maxR = 3, decks = 1, camMeters = 14.6, hullR = 2.3, level = 4,
      reqs = { tiles = 12, facs = { { "sail", 1 }, { "purifier", 1 }, { "grill", 1 } } },
      cost = { { "plank", 8 }, { "rope", 6 }, { "cloth", 3 } } },
    { id = 3, name = "双体帆船", speed = 3.9, sailBonus = 0.60, maxR = 4, decks = 1, camMeters = 15.4, hullR = 2.7, level = 7,
      reqs = { tiles = 18, comfort = 16, facs = { { "workbench", 1 }, { "anchor", 1 }, { "net", 1 } } },
      cost = { { "plank", 14 }, { "metal", 6 }, { "cloth", 6 }, { "deep_pearl", 1 } } },
    { id = 4, name = "蒸汽轮船", speed = 4.6, sailBonus = 0.45, maxR = 4, decks = 2, camMeters = 16.4, hullR = 3.2, level = 10,
      reqs = { tiles = 24, comfort = 28, facs = { { "smelter", 1 }, { "loom", 1 }, { "shark_fence", 2 } } },
      cost = { { "metal", 12 }, { "glass", 6 }, { "plank", 16 }, { "steam_core", 1 } } },
    { id = 5, name = "木屋庄园", speed = 4.8, sailBonus = 0.50, maxR = 5, decks = 2, camMeters = 17.6, hullR = 3.8, level = 14,
      reqs = { tiles = 30, comfort = 48, facs = { { "stew_pot", 1 }, { "planter", 2 }, { "bed", 1 }, { "lantern", 2 } } },
      cost = { { "plank", 24 }, { "metal", 16 }, { "glass", 10 }, { "deep_pearl", 2 }, { "coin", 180 } } },
    { id = 6, name = "双层游艇", speed = 5.4, sailBonus = 0.50, maxR = 5, decks = 2, camMeters = 19.0, hullR = 4.6, level = 18,
      reqs = { tiles = 36, comfort = 72, facs = { { "coop", 1 }, { "beehive", 1 }, { "hammock", 1 } } },
      cost = { { "coral_alloy", 3 }, { "glass", 16 }, { "steam_core", 2 }, { "coin", 360 } } },
    { id = 7, name = "三层邮轮", speed = 5.8, sailBonus = 0.55, maxR = 6, decks = 3, camMeters = 22.2, hullR = 5.8, level = 22,
      reqs = { tiles = 44, comfort = 100, facs = { { "greenhouse", 1 }, { "sprinkler", 1 }, { "parasol", 2 } } },
      cost = { { "coral_alloy", 6 }, { "deep_pearl", 4 }, { "royal_compass", 1 }, { "coin", 620 } } },
    { id = 8, name = "豪华游轮", speed = 6.4, sailBonus = 0.60, maxR = 6, decks = 4, camMeters = 26.5, hullR = 7.2, level = 26,
      reqs = { tiles = 52, comfort = 140, codexFish = 5, facs = { { "greenhouse", 2 }, { "chest", 3 }, { "shark_fence", 4 } } },
      cost = { { "coral_alloy", 10 }, { "steam_core", 4 }, { "royal_compass", 3 }, { "deep_pearl", 6 }, { "coin", 1200 } } },
}

C.DeckNames = { "1F主甲板", "2F客舱层", "3F泳池层", "4F舰桥层" }

-- ---------------------------------------------------------------------------
-- 世界布景与 2,400m 苍蓝群岛海域（6 大生态海区 · 9 大岛屿 · 6 座灯塔 · 洋流奇观）
-- ---------------------------------------------------------------------------
C.World = {
    worldRadius = 1200,
    island    = { x = 12, y = 74, radius = 9 },
    islands   = {
        { id = "near_1",          name = "椰林浅滩",     x = 12,   y = 74,   radius = 10.5, zone = "calm",        level = 1,  biomeType = "beach",      bg = "scene_island_bg",          sprite = "island_ocean_palm",       desc = "近海沙洲，盛产椰子与海薄荷" },
        { id = "calm_lighthouse", name = "渔民灯塔礁",   x = -165, y = 110,  radius = 11.0, zone = "calm",        level = 2,  biomeType = "lighthouse", bg = "scene_island_bg",          sprite = "island_ocean_lighthouse", desc = "守望礁塔，点亮启明远航路" },
        { id = "near_2",          name = "珊瑚彩礁岛",   x = -380, y = -240, radius = 11.5, zone = "kelp",        level = 3,  biomeType = "coral",      bg = "scene_island_bg_coral",    sprite = "island_ocean_coral",      desc = "七彩珊瑚礁与潮汐祈福祭坛" },
        { id = "kelp_mangrove",   name = "迷雾红树沼泽", x = -640, y = -490, radius = 12.5, zone = "kelp",        level = 5,  biomeType = "mangrove",   bg = "scene_island_bg_mangrove", sprite = "island_ocean_mangrove",   desc = "栈道纵横的迷雾湿地，解开三图腾" },
        { id = "mid_1",           name = "风车草药屿",   x = 420,  y = 380,  radius = 13.0, zone = "deep",        level = 6,  biomeType = "meadow",     bg = "scene_island_bg_meadow",   sprite = "island_ocean_windmill",   desc = "高地草甸与木风车小麦磨坊" },
        { id = "deep_bazaar",     name = "苍蓝浮城集市", x = 690,  y = -140, radius = 13.5, zone = "deep",        level = 8,  biomeType = "bazaar",     bg = "scene_island_bg_bazaar",   sprite = "island_ocean_bazaar",     desc = "百船相连的海上商会与珍品集市" },
        { id = "volcano_1",       name = "黑曜火山岛",   x = 820,  y = -680, radius = 14.0, zone = "volcano",     level = 10, biomeType = "volcano",    bg = "scene_island_bg_volcano",  sprite = "island_ocean_volcano",    desc = "喷涌黑曜石矿、温泉池与炽阳锻炉" },
        { id = "glacier_1",       name = "极光冰川岛",   x = -760, y = 680,  radius = 14.0, zone = "glacier",     level = 12, biomeType = "glacier",    bg = "scene_island_bg_glacier",  sprite = "island_ocean_glacier",    desc = "极地冰穹下封存的科考供暖站" },
        { id = "storm_1",         name = "风暴失落遗迹", x = 120,  y = 980,  radius = 14.5, zone = "storm_grave", level = 15, biomeType = "ruins",      bg = "scene_island_bg_ruins",    sprite = "island_ocean_ruins",      desc = "电闪雷鸣中的古神殿与终极秘藏" },
    },
    zones     = {
        calm        = { id = "calm",        name = "浅碧珊瑚湾",   tempMod = 0,   wetMult = 1.0, sea = { 34, 134, 182 }, seaDeep = { 22, 92, 146 }, seaLight = { 82, 184, 218 }, color = { 48, 152, 206 }, desc = "浪缓鱼丰，适合起步建筏" },
        kelp        = { id = "kelp",        name = "翡翠迷雾藻海", tempMod = -3,  wetMult = 1.4, sea = { 26, 114, 118 }, seaDeep = { 16, 76, 86 },  seaLight = { 76, 168, 146 }, color = { 42, 158, 146 }, desc = "漩涡暗涌，出产海鲑荧光藻" },
        deep        = { id = "deep",        name = "鲸歌深蓝裂谷", tempMod = -2,  wetMult = 1.1, sea = { 24, 92, 162 },  seaDeep = { 14, 58, 118 }, seaLight = { 66, 138, 204 }, color = { 34, 118, 194 }, desc = "蓝鲸巡游，浮城集市所在" },
        volcano     = { id = "volcano",     name = "赤焰黑曜火山", tempMod = 11,  wetMult = 0.6, sea = { 66, 46, 60 },   seaDeep = { 44, 28, 38 },  seaLight = { 132, 76, 62 },  color = { 196, 86, 56 },  desc = "熔岩沸腾注意防暑，产黑曜硫磺" },
        glacier     = { id = "glacier",     name = "凛冬极光冰川", tempMod = -13, wetMult = 1.2, sea = { 28, 72, 128 },  seaDeep = { 16, 46, 94 },  seaLight = { 108, 178, 224 },color = { 92, 182, 232 }, desc = "浮冰千里夜现极光，穿寒衣防冻" },
        storm_grave = { id = "storm_grave", name = "风暴沉船墓场", tempMod = -5,  wetMult = 1.6, sea = { 36, 42, 82 },   seaDeep = { 22, 24, 56 },  seaLight = { 84, 88, 148 },  color = { 112, 92, 186 }, desc = "幽灵船与海妖栖息的终极禁域" },
    },
    lighthouses = {
        { id = "lh_calm",    name = "珊瑚浅滩灯塔", x = -140, y = 95,   zone = "calm",        revealR = 180, cost = { { "plank", 4 }, { "glass", 2 } } },
        { id = "lh_kelp",    name = "红树迷雾灯塔", x = -460, y = -320, zone = "kelp",        revealR = 180, cost = { { "metal", 3 }, { "glow_kelp", 2 } } },
        { id = "lh_deep",    name = "浮城航道灯塔", x = 520,  y = 180,  zone = "deep",        revealR = 190, cost = { { "metal", 4 }, { "lighthouse_lens", 1 } } },
        { id = "lh_volcano", name = "黑曜炎岬灯塔", x = 740,  y = -560, zone = "volcano",     revealR = 190, cost = { { "obsidian", 2 }, { "lighthouse_lens", 1 } } },
        { id = "lh_glacier", name = "极光冻土灯塔", x = -640, y = 560,  zone = "glacier",     revealR = 190, cost = { { "ice_crystal", 2 }, { "lighthouse_lens", 1 } } },
        { id = "lh_storm",   name = "遗迹引魂灯塔", x = 80,   y = 860,  zone = "storm_grave", revealR = 220, cost = { { "coral_alloy", 2 }, { "lighthouse_lens", 1 } } },
    },
    currents = {
        { x1 = -95,  y1 = -58,  x2 = -360, y2 = -220, width = 44, speedMult = 1.65, name = "珊瑚暖流" },
        { x1 = -360, y1 = -220, x2 = -620, y2 = -470, width = 44, speedMult = 1.65, name = "红树暗流" },
        { x1 = 110,  y1 = 88,   x2 = 410,  y2 = 340,  width = 46, speedMult = 1.65, name = "鲸歌高速流" },
        { x1 = 440,  y1 = -80,  x2 = 790,  y2 = -620, width = 46, speedMult = 1.70, name = "熔岩信风流" },
        { x1 = -160, y1 = 120,  x2 = -720, y2 = 640,  width = 46, speedMult = 1.70, name = "极光寒流" },
        { x1 = 180,  y1 = 420,  x2 = 120,  y2 = 920,  width = 48, speedMult = 1.70, name = "风暴涡流" },
    },
    encounters = {
        whirlpools = {
            { id = "wp_1", x = -280, y = -360, r = 14 },
            { id = "wp_2", x = -540, y = -390, r = 15 },
            { id = "wp_3", x = -110, y = 790,  r = 16 },
            { id = "wp_4", x = 310,  y = 810,  r = 16 },
        },
        geysers = {
            { id = "gy_1", x = 660, y = -480, r = 9, phase = 0.0 },
            { id = "gy_2", x = 780, y = -520, r = 9, phase = 4.2 },
            { id = "gy_3", x = 890, y = -580, r = 9, phase = 8.4 },
            { id = "gy_4", x = 710, y = -740, r = 9, phase = 11.5 },
        },
        icebergs = {
            { id = "ib_1", x = -520, y = 420, ax = -520, ay = 420, r = 10, rx = 32, ry = 18, spd = 0.12 },
            { id = "ib_2", x = -680, y = 510, ax = -680, ay = 510, r = 10, rx = 28, ry = 24, spd = 0.10 },
            { id = "ib_3", x = -840, y = 620, ax = -840, ay = 620, r = 11, rx = 36, ry = 20, spd = 0.09 },
            { id = "ib_4", x = -590, y = 740, ax = -590, ay = 740, r = 10, rx = 26, ry = 28, spd = 0.11 },
            { id = "ib_5", x = -790, y = 840, ax = -790, ay = 840, r = 11, rx = 30, ry = 22, spd = 0.13 },
        },
        whaleRoute = { cx = 480, cy = 120, rx = 210, ry = 140, spd = 0.055 },
        ghostShip  = { cx = -60, cy = 840, rx = 160, ry = 90,  spd = 0.075 },
        krakenZones = {
            { id = "kr_1", x = 260,  y = 890, r = 18 },
            { id = "kr_2", x = -220, y = 940, r = 18 },
        },
    },
    wrecks    = {
        { x = -6.2, y = 10.5, rot = 25,  s = 1.0,  tier = 1, diveBiome = "shallow", name = "近海浅滩沉船" },
        { x = 5.8,  y = 20,   rot = -40, s = 0.8,  tier = 1, diveBiome = "shallow", name = "渔民搁浅木艇" },
        { x = 140,  y = -90,  rot = 12,  s = 1.0,  tier = 1, diveBiome = "shallow", name = "珊瑚商船残骸" },
        { x = -310, y = -190, rot = 15,  s = 1.1,  tier = 2, diveBiome = "kelp",    name = "绿藻古旧潜艇" },
        { x = -520, y = -410, rot = 18,  s = 1.15, tier = 2, diveBiome = "kelp",    name = "红树沉没拖船" },
        { x = 350,  y = 280,  rot = -18, s = 1.1,  tier = 2, diveBiome = "kelp",    name = "深蓝探险潜艇" },
        { x = 640,  y = -430, rot = -22, s = 1.2,  tier = 3, diveBiome = "volcano", name = "火山古神殿廊" },
        { x = 760,  y = -610, rot = 28,  s = 1.25, tier = 3, diveBiome = "volcano", name = "炽焰祭祀神龛" },
        { x = 860,  y = -480, rot = -12, s = 1.2,  tier = 3, diveBiome = "volcano", name = "黑曜矿船遗骸" },
        { x = -580, y = 480,  rot = 16,  s = 1.25, tier = 4, diveBiome = "abyss",   name = "冰渊幽灵巡洋舰" },
        { x = -720, y = 780,  rot = -32, s = 1.3,  tier = 4, diveBiome = "abyss",   name = "极光沉没破冰船" },
        { x = 40,   y = 910,  rot = 20,  s = 1.35, tier = 4, diveBiome = "abyss",   name = "海妖王幽灵旗舰" },
    },
    rocks     = {
        { x = -4.6, y = -6.5, s = 1.0 },
        { x = 4.8,  y = 31,   s = 0.8 },
        { x = -9,   y = 26,   s = 1.3 },
        { x = 12.5, y = -6.5, s = 0.7 },
        { x = -220, y = -160, s = 1.4 },
        { x = -490, y = -280, s = 1.6 },
        { x = 290,  y = 190,  s = 1.5 },
        { x = 610,  y = -290, s = 1.4 },
        { x = 790,  y = -590, s = 1.7 },
        { x = -540, y = 390,  s = 1.6 },
        { x = -710, y = 590,  s = 1.5 },
        { x = -40,  y = 760,  s = 1.8 },
        { x = 210,  y = 840,  s = 1.6 },
    },
    reachDist = 16,
    waveCell  = 0.8,
    depthCell = 10,
}

C.Seasons = {
    { id = 1, name = "晴季", full = "风和晴季", tempMod = 0,  rainBoost = 0,   fishMult = 1.00, aurora = false },
    { id = 2, name = "雨季", full = "季风梅雨", tempMod = -2, rainBoost = 30,  fishMult = 1.25, aurora = false },
    { id = 3, name = "炎季", full = "烈日熔暑", tempMod = 5,  rainBoost = -15, fishMult = 1.05, aurora = false },
    { id = 4, name = "极光", full = "寒潮极光", tempMod = -6, rainBoost = 5,   fishMult = 1.15, aurora = true },
}

-- ---------------------------------------------------------------------------
-- 昼夜、天气、鲨鱼与橘猫（§4.9 / §4.10 / §4.19）
-- ---------------------------------------------------------------------------
C.DayNight = {
    cycleSec = 600,     -- 10 分钟一昼夜
    dayEnd   = 0.65,
    duskEnd  = 0.70,
    nightEnd = 0.95,
}

C.WeatherWeights = {
    { id = "sunny",  name = "晴",   w = 55 },
    { id = "cloudy", name = "多云", w = 20 },
    { id = "rain",   name = "小雨", w = 15 },
    { id = "storm",  name = "风暴", w = 10 },
}

C.Shark = {
    unlockLevel    = 3,
    minTiles       = 12,
    threatCooldown = 90,
    maxDailyMeat   = 4,
    circleMin      = 28,
    circleMax      = 48,
    circleRadius   = 7.5,
    biteDmgPerSec  = 20,
    biteDuration   = 5.0,
    hitsToRepel    = 3,
    fleeDuration   = 6.0,
}

C.Cat = {
    defaultName   = "橘子",
    fetchInterval = 120,
    petCooldown   = 180,
}

-- ---------------------------------------------------------------------------
-- 商人、订单、兑换码、激励广告配置
-- ---------------------------------------------------------------------------
C.Merchant = {
    name        = "老海叔",
    intervalDay = 2,
    staySec     = 180,
    greetings   = {
        "新鲜补给，随便挑！",
        "远海好货，童叟无欺！",
        "富余物资照单全收！",
    },
    pool = {
        { id = "seed_potato",     price = 6,  n = 2 },
        { id = "seed_carrot",     price = 8,  n = 2 },
        { id = "seed_pumpkin",    price = 18, n = 2 },
        { id = "seed_tomato",     price = 10, n = 2 },
        { id = "seed_watermelon", price = 14, n = 1 },
        { id = "seed_strawberry", price = 14, n = 1 },
        { id = "herb",            price = 12, n = 2 },
        { id = "herbal_tea",      price = 22, n = 1 },
        { id = "equip_straw_hat", price = 22, n = 1 },
        { id = "equip_raincoat",  price = 34, n = 1 },
        { id = "metal",           price = 18, n = 2 },
        { id = "cloth",           price = 12, n = 2 },
        { id = "glass",           price = 16, n = 2 },
        { id = "nail",            price = 10, n = 4 },
        { id = "shovel",          price = 26, n = 1 },
        { id = "telescope",       price = 36, n = 1 },
        { id = "message_note",    price = 12, n = 1 },
        { id = "sapling_coconut", price = 25, n = 1 },
        { id = "steam_core",      price = 85, n = 1 },
        { id = "radio_beacon",    price = 75, n = 1 },
        { id = "lighthouse_lens", price = 88, n = 1 },
        { id = "obsidian",        price = 36, n = 1 },
        { id = "ice_crystal",     price = 38, n = 1 },
        { id = "equip_thermal_suit", price = 128, n = 1 },
    },
}

C.Orders = {
    { req = { { "fish_cooked", 2 }, { "coconut", 2 } },       coin = 25, xp = 40 },
    { req = { { "plank", 4 }, { "rope", 3 } },                coin = 24, xp = 35 },
    { req = { { "potato", 3 }, { "cup_freshwater", 2 } },     coin = 28, xp = 45 },
    { req = { { "carrot", 3 }, { "fish_sardine", 3 } },       coin = 32, xp = 50 },
    { req = { { "tomato", 3 }, { "egg", 2 } },                coin = 40, xp = 60 },
    { req = { { "dish_fish_soup", 1 }, { "honey", 1 } },      coin = 58, xp = 80 },
}

C.RedeemCodes = {
    SEA2026  = { desc = "漂流补给礼包", items = { { "wood", 10 }, { "scrap", 6 }, { "coin", 30 } } },
    CATLOVE  = { desc = "橘猫零食礼包", items = { { "fish_sardine", 3 }, { "coconut", 2 } } },
    FARMHOME = { desc = "海上菜园礼包", items = { { "seed_potato", 3 }, { "seed_tomato", 2 }, { "coin", 20 } } },
}

C.Ads = {
    revive       = { dailyLimit = 99, label = "满血复活" },
    doubleSalvage= { dailyLimit = 3,  label = "双倍打捞" },
    ripenCrop    = { dailyLimit = 5,  label = "立即催熟" },
    refreshShop  = { dailyLimit = 2,  label = "刷新商品" },
}

-- ---------------------------------------------------------------------------
-- 分阶段任务链（第1~7为新手引导，第8~14荒海立足，第15~27中长期远航目标）
-- ---------------------------------------------------------------------------
C.Quests = {
    -- 一、新手引导（1-7：熟悉打捞、补给、扩建、钓鱼、净水后移交充分自由）
    { stage = "新手引导", title = "生存下去", desc = "打捞漂流物",   type = "salvage",     count = 1,  guide = "salvage",   hint = "靠近漂流物点打捞",     reward = { xp = 20 } },
    { stage = "新手引导", title = "生存下去", desc = "收集木材",     type = "item",        item = "wood", count = 10, guide = "salvage", hint = "多捞木板攒10木材", reward = { xp = 30 } },
    { stage = "新手引导", title = "补充体力", desc = "食用椰子",     type = "use",         item = "coconut", count = 1, guide = "bag_food", hint = "背包食物栏吃椰子", reward = { xp = 20 } },
    { stage = "新手引导", title = "扩建木筏", desc = "建造木筏地基", type = "build",       target = "foundation", count = 1, guide = "build", hint = "点建造放木筏地基", reward = { xp = 30, items = { { "rod", 1 } } } },
    { stage = "新手引导", title = "海的馈赠", desc = "钓到一条海鱼", type = "fish",        count = 1,  guide = "fish",      hint = "点钓鱼甩竿，咬钩立刻拉杆", reward = { xp = 40 } },
    { stage = "新手引导", title = "干净的水", desc = "建造净水器",   type = "build",       target = "purifier", count = 1, guide = "build_fac", hint = "造净水器放到木筏上",   reward = { xp = 35, items = { { "cup_empty", 2 } } } },
    { stage = "新手引导", title = "蒸馏饮水", desc = "饮用淡水杯",   type = "use",         item = "cup_freshwater", count = 1, guide = "interact", hint = "点木筏净水器滤水饮用", reward = { xp = 35 } },
    -- 二、荒海立足（8-14：农田、海岛与护筏，引导渐隐保留目标可选）
    { stage = "荒海立足", title = "生火烤鱼", desc = "建造烤架",     type = "build",       target = "grill", count = 1, guide = "build_fac", hint = "造烤架把生鱼烤熟更顶饿", reward = { xp = 35 } },
    { stage = "荒海立足", title = "海上菜园", desc = "建造种植箱",   type = "build",       target = "planter", count = 1, guide = "build_fac", hint = "放置种植箱开启甲板种菜", reward = { xp = 40, items = { { "seed_potato", 3 } } } },
    { stage = "荒海立足", title = "播撒希望", desc = "种下土豆",     type = "plant",       count = 1,  guide = "interact",  hint = "点击木筏种植箱种下土豆", reward = { xp = 40 } },
    { stage = "荒海立足", title = "远方的岛", desc = "驶向小岛",     type = "reach",       count = 1,  guide = "journal",   hint = "沿金色海岛罗盘标航行靠岸", reward = { xp = 60 } },
    { stage = "荒海立足", title = "登岛探索", desc = "岛上采集",     type = "gather",      count = 5,  guide = "interact",  hint = "靠近海岛点登岛并采集五次", reward = { xp = 70, blueprints = { "sail" } } },
    { stage = "荒海立足", title = "扬帆起航", desc = "建造船帆",     type = "build",       target = "sail", count = 1, guide = "build", hint = "装上船帆让木筏跑得更快", reward = { xp = 80 } },
    { stage = "荒海立足", title = "不速之客", desc = "击退鲨鱼",     type = "repel_shark", count = 1,  guide = "interact",  hint = "鲨鱼靠近时点赶鲨按钮击退", reward = { xp = 80 } },
    -- 三、中期建设（15-20）
    { stage = "中期建设", title = "稳固家园", desc = "木筏扩至16格", type = "raft_size",   count = 16, guide = "build",     hint = "持续扩建木筏打造十六格甲板", reward = { xp = 100, items = { { "coin", 20 } } } },
    { stage = "中期建设", title = "精工匠作", desc = "建造工作台",   type = "build",       target = "workbench", count = 1, guide = "build_fac", hint = "造工作台解锁防具与精锻道具", reward = { xp = 120 } },
    { stage = "中期建设", title = "海上商路", desc = "完成商人订单", type = "order",       count = 1,  guide = "journal",   hint = "在航海志订单页交付一批货物", reward = { xp = 150, items = { { "coin", 30 } } } },
    { stage = "中期建设", title = "升级座驾", desc = "升级大帆竹筏", type = "vehicle",     count = 2,  guide = "build_veh", hint = "前往建造载具栏升级大帆竹筏", reward = { xp = 120 } },
    { stage = "中期建设", title = "渔夫图鉴", desc = "解锁4种海鱼",  type = "codex_fish",  count = 4,  guide = "fish",      hint = "去中远海或夜晚试钓新鱼类", reward = { xp = 150, items = { { "coin", 40 } } } },
    { stage = "中期建设", title = "舒适避风", desc = "舒适度达24",   type = "comfort",     count = 24, guide = "build",     hint = "添置床铺灯笼吊床提升舒适度", reward = { xp = 160 } },
    -- 四、远海长线（21-27，也可随时自由探索）
    { stage = "远海长线", title = "海上庄园", desc = "木筏扩至25格", type = "raft_size",   count = 25, guide = "build",     hint = "扩张甲板到二十五格迎接远航", reward = { xp = 200, items = { { "coin", 50 } } } },
    { stage = "远海长线", title = "远航帆船", desc = "升级木质帆船", type = "vehicle",     count = 3,  guide = "build",     hint = "收集铁锭布料升级木质帆船", reward = { xp = 240 } },
    { stage = "远海长线", title = "失落海图", desc = "集齐3航海图",  type = "item",        item = "chart_piece", count = 3, guide = "journal", hint = "从沉船海岛凑齐三张海图", reward = { xp = 260, items = { { "coin", 60 } } } },
    { stage = "远海长线", title = "商队伙伴", desc = "完成5笔订单",  type = "order",       count = 5,  guide = "journal",   hint = "持续接取漂流瓶订单换金币", reward = { xp = 300, items = { { "coin", 80 } } } },
    { stage = "远海长线", title = "海上巨舰", desc = "木筏扩至36格", type = "raft_size",   count = 36, guide = "build",     hint = "筑成三十六格宽阔海上家园", reward = { xp = 360 } },
    { stage = "远海长线", title = "全鱼收藏", desc = "解锁7种海鱼",  type = "codex_fish",  count = 7,  guide = "fish",      hint = "集齐昼夜晴雨全海域七种海鱼", reward = { xp = 400, items = { { "coin", 120 } } } },
    -- 五、苍蓝远征（27-30：灯塔网络、黑曜锻造、冰原科考、风暴终章）
    { stage = "苍蓝远征", title = "启明灯塔", desc = "点亮1座古灯塔", type = "lighthouse",  count = 1,  guide = "journal",   hint = "在海图找近海灯塔修好并点亮", reward = { xp = 240, items = { { "radio_beacon", 1 } } } },
    { stage = "苍蓝远征", title = "熔岩之海", desc = "踏足火山海区",  type = "biome",       target = "volcano", count = 1, guide = "journal", hint = "搭火山暖流前往东南赤焰火山", reward = { xp = 320, items = { { "lighthouse_lens", 1 } } } },
    { stage = "苍蓝远征", title = "极光冰川", desc = "点亮3座古灯塔", type = "lighthouse",  count = 3,  guide = "journal",   hint = "点亮各区灯塔后可用海图跃迁", reward = { xp = 420, items = { { "equip_thermal_suit", 1 } } } },
    { stage = "苍蓝远征", title = "海洋传说", desc = "自由探索苍蓝群岛", type = "none",      count = 0,  guide = "journal",   hint = "探索9岛12船与鲸群风暴遗迹" },
}

-- ---------------------------------------------------------------------------
-- 可选中长期成长里程碑（在「航海志 · 目标」随时自选领取，不强制节奏）
-- ---------------------------------------------------------------------------
C.Milestones = {
    {
        id = "raft", title = "海上庄园", icon = "foundation", stat = "raft_size",
        tiers = {
            { target = 12, coin = 25,  xp = 60,  label = "木筏扩至12格" },
            { target = 16, coin = 50,  xp = 120, label = "木筏扩至16格" },
            { target = 25, coin = 100, xp = 220, label = "木筏扩至25格" },
            { target = 36, coin = 180, xp = 360, label = "木筏扩至36格" },
        },
    },
    {
        id = "fish", title = "海钓达人", icon = "fish_sardine", stat = "codex_fish",
        tiers = {
            { target = 2, coin = 25,  xp = 60,  label = "解锁2种鱼图鉴" },
            { target = 4, coin = 55,  xp = 140, label = "解锁4种鱼图鉴" },
            { target = 6, coin = 110, xp = 240, label = "解锁6种鱼图鉴" },
            { target = 7, coin = 180, xp = 360, label = "集齐7种全图鉴" },
        },
    },
    {
        id = "voyage", title = "远洋船长", icon = "sail", stat = "vehicle",
        tiers = {
            { target = 2, coin = 35,  xp = 90,  label = "升级大帆竹筏" },
            { target = 4, coin = 95,  xp = 210, label = "升级蒸汽轮船" },
            { target = 6, coin = 180, xp = 360, label = "升级双层游艇" },
            { target = 8, coin = 360, xp = 600, label = "升级豪华游轮" },
        },
    },
    {
        id = "trade", title = "商海大亨", icon = "coin", stat = "order",
        tiers = {
            { target = 1,  coin = 25,  xp = 60,  label = "完成1笔订单" },
            { target = 3,  coin = 60,  xp = 140, label = "完成3笔订单" },
            { target = 8,  coin = 130, xp = 260, label = "完成8笔订单" },
            { target = 15, coin = 220, xp = 420, label = "完成15笔订单" },
        },
    },
}

-- ---------------------------------------------------------------------------
-- 文案表（严格遵守 Gate B：简短、无开发调试词、无违禁词）
-- ---------------------------------------------------------------------------
C.StatusGuides = {
    lowHp   = { title = "体力危急（低血量）", desc = "生命值低于30%，注意及时补给", fix = "吃熟食、喝凉茶或泡火山温泉", cta = "打开背包", action = "bag_food" },
    hot     = { title = "体温偏高（防中暑）", desc = "正午暴晒，缺水速度变快", fix = "戴草帽/搭遮阳伞/喝凉茶", cta = "打开制作", action = "craft_tea" },
    cold    = { title = "海风寒冷（防失温）", desc = "夜风与远洋让体温快速降低", fix = "烤架旁取暖/穿羊毛大衣", cta = "查看装备", action = "status" },
    wet     = { title = "衣物潮湿（体感冷）", desc = "雨雪或浪溅浸湿衣服易着凉", fix = "穿雨衣/烤火烘干/搭顶棚", cta = "查看装备", action = "status" },
    sick    = { title = "肠胃不适（生食/海水）", desc = "误食生鱼肉或海水导致乏力", fix = "吃海薄荷或喝海草凉茶", cta = "喝茶调理", action = "craft_tea" },
    thirsty = { title = "口渴缺水",             desc = "水分低于25%影响恢复速度", fix = "净水器蒸馏或吃椰子西瓜", cta = "打开背包", action = "bag_food" },
    hungry  = { title = "饥肠辘辘",             desc = "饱腹低于25%停止自然回血", fix = "上烤架烤鱼土豆或炖菜",   cta = "打开背包", action = "bag_food" },
    calm    = { title = "状态平稳",             desc = "温湿度适宜 · 海面风景刚好", fix = "可继续打捞、垂钓或扬帆探险", cta = "打开海图", action = "map" },
}

C.Text = {
    noTarget   = "附近没有漂流物",
    busy       = "正在操作中",
    lack       = "材料不足",
    levelUp    = "升级了！",
    full       = "已经很饱了",
    empty      = "没有可用的物品",
    questDone  = "任务完成！",
    needLevel  = "需要 Lv.%d 解锁",
    bagFull    = "背包空间已满",
    deadTitle  = "体力透支",
    deadDesc   = "老海叔路过搭救回甲板，船体与稀缺材完好",
    revive     = "休整启航",
    titleName  = "海上求生",
    titleSub   = "一只木筏 · 一片汪洋 · 海上家园",
    start      = "开始漂流",
    continue   = "继续漂流",
    adLoading  = "广告加载中",
    adFail     = "广告加载失败，请重试",
    adLimit    = "今日次数已用完",
    saveOk     = "存档已保存",
    saveFail   = "保存失败",
    cloudFailTitle = "云存档读取失败",
    cloudFailDesc  = "未能拉取云端进度，请选择重试或新开",
}

return C
