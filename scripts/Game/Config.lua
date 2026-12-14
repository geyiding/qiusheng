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
    chart_piece     = { name = "航海图碎片", icon = "chart_piece",  cat = "mat",  stack = 20, sell = 0,  desc = "集齐3张解锁远海航路" },
    message_note    = { name = "漂流纸条", icon = "message_note",   cat = "mat",  stack = 20, sell = 5,  desc = "记录前人航向的线索" },
    deep_pearl      = { name = "深海明珠", icon = "deep_pearl",     cat = "mat",  stack = 30, sell = 36, desc = "潜海采珠蚌与深海宝箱珍材" },
    steam_core      = { name = "蒸汽核心", icon = "steam_core",     cat = "mat",  stack = 20, sell = 58, desc = "沉船秘箱与远岛遗迹动力核" },
    coral_alloy     = { name = "珊瑚精钢", icon = "coral_alloy",    cat = "mat",  stack = 30, sell = 75, desc = "2级工作台锻造的高阶船壳钢" },
    royal_compass   = { name = "皇家海仪", icon = "royal_compass",  cat = "mat",  stack = 10, sell = 120,desc = "3级工作台精制的巨轮导航仪" },

    -- 食物与饮品
    coconut         = { name = "椰子",     icon = "coconut",        cat = "food", stack = 20, sell = 4,  desc = "应急解渴 +12 · 饱腹 +8", use = { water = 12, food = 8 } },
    cup_empty       = { name = "空水杯",   icon = "cup_empty",      cat = "food", stack = 10, sell = 2,  desc = "在筏边舀海水后蒸馏", scoopable = true },
    cup_seawater    = { name = "海水杯",   icon = "cup_seawater",   cat = "food", stack = 10, sell = 0,  desc = "咸苦海水，需净水器蒸馏" },
    cup_freshwater  = { name = "淡水杯",   icon = "cup_freshwater", cat = "food", stack = 20, sell = 5,  desc = "清甜淡水 · 解渴 +42", use = { water = 42, food = 0 } },
    fish_sardine    = { name = "沙丁鱼",   icon = "fish_sardine",   cat = "food", stack = 20, sell = 3,  desc = "生鱼，烤熟后饱腹 +18", use = { water = 0, food = 6 } },
    fish_mackerel   = { name = "鲭鱼",     icon = "fish_mackerel",  cat = "food", stack = 20, sell = 5,  desc = "近海常见鱼，烤食更香", use = { water = 0, food = 8 } },
    fish_seabream   = { name = "海鲷",     icon = "fish_seabream",  cat = "food", stack = 20, sell = 9,  desc = "肉质鲜嫩的中海鱼类", use = { water = 0, food = 10 } },
    fish_grouper    = { name = "石斑鱼",   icon = "fish_grouper",   cat = "food", stack = 20, sell = 12, desc = "礁石旁肥美的石斑鱼", use = { water = 0, food = 12 } },
    fish_lantern    = { name = "灯笼鱼",   icon = "fish_lantern",   cat = "food", stack = 20, sell = 18, desc = "夜晚海面微光鱼类", use = { water = 0, food = 10 } },
    fish_tuna       = { name = "金枪鱼",   icon = "fish_tuna",      cat = "food", stack = 20, sell = 25, desc = "远海大型美味海鱼", use = { water = 0, food = 16 } },
    fish_rainbow    = { name = "彩虹鱼",   icon = "fish_rainbow",   cat = "food", stack = 20, sell = 80, desc = "雨后远海传说彩鱼", use = { water = 10, food = 25 } },
    fish_cooked     = { name = "烤鱼",     icon = "fish_cooked",    cat = "food", stack = 20, sell = 8,  desc = "饱腹 +34 · 体力 +6", use = { food = 34, hp = 6 } },
    shark_meat      = { name = "鲨鱼肉",   icon = "shark_meat",     cat = "food", stack = 20, sell = 16, desc = "饱腹 +36 · 体力 +8", use = { food = 36, hp = 8 } },
    potato          = { name = "土豆",     icon = "potato",         cat = "food", stack = 20, sell = 4,  desc = "饱腹 +12 · 可烤熟", use = { food = 12 } },
    potato_baked    = { name = "烤土豆",   icon = "potato_baked",   cat = "food", stack = 20, sell = 7,  desc = "饱腹 +25 · 暖胃香甜", use = { food = 25 } },
    carrot          = { name = "胡萝卜",   icon = "carrot",         cat = "food", stack = 20, sell = 5,  desc = "解渴 +5 · 饱腹 +14", use = { water = 5, food = 14 } },
    tomato          = { name = "番茄",     icon = "tomato",         cat = "food", stack = 20, sell = 6,  desc = "解渴 +12 · 饱腹 +10", use = { water = 12, food = 10 } },
    watermelon      = { name = "西瓜",     icon = "watermelon",     cat = "food", stack = 20, sell = 18, desc = "解渴 +30 · 饱腹 +10", use = { water = 30, food = 10 } },
    pumpkin         = { name = "南瓜",     icon = "pumpkin",        cat = "food", stack = 20, sell = 30, desc = "饱腹 +32 · 可作料理", use = { food = 32 } },
    strawberry      = { name = "草莓",     icon = "strawberry",     cat = "food", stack = 20, sell = 12, desc = "解渴 +10 · 饱腹 +16", use = { water = 10, food = 16 } },
    berry           = { name = "海岛浆果", icon = "berry",          cat = "food", stack = 20, sell = 3,  desc = "解渴 +8 · 饱腹 +8", use = { water = 8, food = 8 } },
    egg             = { name = "鸡蛋",     icon = "egg",            cat = "food", stack = 20, sell = 8,  desc = "饱腹 +15 · 鸡舍产出", use = { food = 15 } },
    honey           = { name = "蜂蜜",     icon = "honey",          cat = "food", stack = 20, sell = 16, desc = "饱腹 +20 · 体力 +12", use = { food = 20, hp = 12 } },
    dish_fish_soup  = { name = "鲜鱼浓汤", icon = "dish_fish_soup", cat = "food", stack = 10, sell = 28, desc = "解渴 +20 · 饱腹 +50", use = { water = 20, food = 50, hp = 15 } },
    dish_veggie_stew= { name = "田园炖菜", icon = "dish_veggie_stew", cat = "food", stack = 10, sell = 26, desc = "饱腹 +45 · 饱足30分", use = { food = 45, satiated = 1800 } },
    dish_fruit_juice= { name = "鲜榨果汁", icon = "dish_fruit_juice", cat = "food", stack = 10, sell = 32, desc = "解渴 +60 · 体力 +10", use = { water = 60, hp = 10 } },
    dish_honey_cake = { name = "蜂蜜松饼", icon = "dish_honey_cake", cat = "food", stack = 10, sell = 38, desc = "饱腹 +40 · 经验 +20%", use = { food = 40, xpBoost = 600 } },

    -- 工具
    hook            = { name = "木制抓钩", icon = "hook",           cat = "tool", stack = 1,  sell = 0,  desc = "打捞距离 4.6 米" },
    hook_2          = { name = "铁制抓钩", icon = "hook_2",         cat = "tool", stack = 1,  sell = 15, desc = "打捞距离 +0.8 米" },
    hook_3          = { name = "精钢抓钩", icon = "hook_3",         cat = "tool", stack = 1,  sell = 30, desc = "打捞距离 +1.6 米" },
    rod             = { name = "木制鱼竿", icon = "rod",            cat = "tool", stack = 1,  sell = 8,  desc = "可在木筏边缘垂钓" },
    rod_2           = { name = "竹节鱼竿", icon = "rod_2",          cat = "tool", stack = 1,  sell = 18, desc = "安全区 +5% · 等待 -15%" },
    rod_3           = { name = "金属鱼竿", icon = "rod_3",          cat = "tool", stack = 1,  sell = 35, desc = "安全区 +10% · 等待 -30%" },
    rod_4           = { name = "碳素鱼竿", icon = "rod_4",          cat = "tool", stack = 1,  sell = 60, desc = "安全区 +15% · 等待 -45%" },
    spear           = { name = "防身鱼叉", icon = "spear",          cat = "tool", stack = 1,  sell = 20, desc = "击退靠近木筏的鲨鱼" },
    watering_can    = { name = "铜洒水壶", icon = "watering_can",   cat = "tool", stack = 1,  sell = 18, desc = "为种植箱作物浇水" },
    shovel          = { name = "海岛铁铲", icon = "shovel",         cat = "tool", stack = 1,  sell = 16, desc = "在岛上挖掘沙砾黏土" },
    telescope       = { name = "黄铜望远镜", icon = "telescope",    cat = "tool", stack = 1,  sell = 24, desc = "解锁海图查看周围岛屿" },

    -- 种子
    seed_potato     = { name = "土豆种子", icon = "seed_potato",    cat = "seed", stack = 30, sell = 2,  desc = "种入种植箱，8分收获" },
    seed_carrot     = { name = "胡萝卜种", icon = "seed_carrot",    cat = "seed", stack = 30, sell = 3,  desc = "种入种植箱，12分收获" },
    seed_tomato     = { name = "番茄种子", icon = "seed_tomato",    cat = "seed", stack = 30, sell = 4,  desc = "可重复收获3次番茄" },
    seed_watermelon = { name = "西瓜种子", icon = "seed_watermelon",cat = "seed", stack = 30, sell = 6,  desc = "甘甜西瓜，大幅解渴" },
    seed_pumpkin    = { name = "南瓜种子", icon = "seed_pumpkin",   cat = "seed", stack = 30, sell = 8,  desc = "丰产金黄大南瓜" },
    seed_strawberry = { name = "草莓种子", icon = "seed_strawberry",cat = "seed", stack = 30, sell = 6,  desc = "可重复收获5次草莓" },
    sapling_coconut = { name = "椰子树苗", icon = "sapling_coconut",cat = "seed", stack = 10, sell = 15, desc = "甲板盆栽稳定产椰子" },
}

C.ItemOrder = {
    "wood", "scrap", "coin", "leaf", "plastic", "plank", "nail", "rope", "cloth",
    "metal", "glass", "sand", "stone", "clay", "straw", "chart_piece", "message_note",
    "deep_pearl", "steam_core", "coral_alloy", "royal_compass",
    "coconut", "cup_empty", "cup_seawater", "cup_freshwater",
    "fish_sardine", "fish_mackerel", "fish_seabream", "fish_grouper", "fish_lantern", "fish_tuna", "fish_rainbow",
    "fish_cooked", "shark_meat", "potato", "potato_baked", "carrot", "tomato", "watermelon", "pumpkin", "strawberry",
    "berry", "egg", "honey", "dish_fish_soup", "dish_veggie_stew", "dish_fruit_juice", "dish_honey_cake",
    "hook", "hook_2", "hook_3", "rod", "rod_2", "rod_3", "rod_4", "spear", "watering_can", "shovel", "telescope",
    "seed_potato", "seed_carrot", "seed_tomato", "seed_watermelon", "seed_pumpkin", "seed_strawberry", "sapling_coconut",
}

C.HudResources = { "wood", "scrap", "coin" }

-- ---------------------------------------------------------------------------
-- 生存与升级
-- ---------------------------------------------------------------------------
C.Survival = {
    max          = 100,
    waterDecay   = 0.55,
    foodDecay    = 0.34,
    starveDamage = 1.6,
    regen        = 0.28,
    baseSlots    = 16,
    chestSlots   = 12,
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
    { id = "fish_sardine",  name = "沙丁鱼", rarity = "普通", zone = "near", phase = "all",   safeW = 0.40, speed = 0.55, xp = 15,  sell = 3 },
    { id = "fish_mackerel", name = "鲭鱼",   rarity = "普通", zone = "near", phase = "day",   safeW = 0.35, speed = 0.72, xp = 20,  sell = 5 },
    { id = "fish_seabream", name = "海鲷",   rarity = "少见", zone = "mid",  phase = "twi",   safeW = 0.30, speed = 0.80, xp = 30,  sell = 9 },
    { id = "fish_grouper",  name = "石斑鱼", rarity = "少见", zone = "reef", phase = "all",   safeW = 0.28, speed = 0.68, xp = 35,  sell = 12 },
    { id = "fish_lantern",  name = "灯笼鱼", rarity = "稀有", zone = "all",  phase = "night", safeW = 0.25, speed = 0.96, xp = 45,  sell = 18 },
    { id = "fish_tuna",     name = "金枪鱼", rarity = "稀有", zone = "far",  phase = "day",   safeW = 0.22, speed = 1.05, xp = 60,  sell = 25 },
    { id = "fish_rainbow",  name = "彩虹鱼", rarity = "传说", zone = "far",  phase = "rain",  safeW = 0.18, speed = 1.25, xp = 120, sell = 80 },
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
    { id = "net",          name = "打捞网",   icon = "net",          cat = "base",     level = 3, w = 1, h = 1, xp = 30, comfort = 2,  edgeOnly = true, cost = { { "rope", 4 }, { "plank", 2 } },       desc = "每30秒自动收漂流物" },
    { id = "anchor",       name = "船锚",     icon = "anchor",       cat = "base",     level = 3, w = 1, h = 1, xp = 30, comfort = 2,  cost = { { "scrap", 6 }, { "rope", 2 } },                      desc = "停泊抗流不再漂移" },
    { id = "bed",          name = "简易床",   icon = "bed",          cat = "home",     level = 4, w = 1, h = 1, xp = 30, comfort = 8,  cost = { { "plank", 4 }, { "cloth", 3 } },                     desc = "夜晚休息天亮回血" },
    { id = "rain_catcher", name = "集雨桶",   icon = "rain_catcher", cat = "facility", level = 4, w = 1, h = 1, xp = 30, comfort = 3,  cost = { { "plank", 4 }, { "cloth", 2 } },                     desc = "雨天自动收集淡水" },
    { id = "lantern",      name = "暖光灯笼", icon = "lantern",      cat = "home",     level = 3, w = 1, h = 1, xp = 20, comfort = 6,  cost = { { "wood", 3 }, { "scrap", 2 } },                      desc = "照亮夜晚防范围缩水" },
    { id = "shark_fence",  name = "防鲨栅栏", icon = "shark_fence",  cat = "base",     level = 4, w = 1, h = 1, xp = 25, comfort = 3,  edgeOnly = true, cost = { { "plank", 3 }, { "nail", 4 } },       desc = "保护木筏免受啃咬" },
    { id = "smelter",      name = "熔炉",     icon = "smelter",      cat = "facility", level = 6, w = 1, h = 1, xp = 45, comfort = 3,  cost = { { "stone", 8 }, { "clay", 4 } },                      desc = "把废料沙子炼锭玻璃" },
    { id = "loom",         name = "织布机",   icon = "loom",         cat = "facility", level = 5, w = 1, h = 1, xp = 35, comfort = 4,  cost = { { "plank", 4 }, { "rope", 4 } },                      desc = "棕榈叶编织布料" },
    { id = "stew_pot",     name = "炖锅",     icon = "stew_pot",     cat = "facility", level = 7, w = 1, h = 1, xp = 45, comfort = 5,  cost = { { "metal", 3 }, { "plank", 2 } },                     desc = "烹饪增益暖心料理" },
    { id = "coop",         name = "鸡舍",     icon = "coop",         cat = "home",     level = 10, w = 1, h = 1, xp = 50, comfort = 10, cost = { { "plank", 8 }, { "nail", 6 }, { "straw", 4 } },       desc = "定时产出新鲜鸡蛋" },
    { id = "beehive",      name = "蜂箱",     icon = "beehive",      cat = "home",     level = 11, w = 1, h = 1, xp = 50, comfort = 10, cost = { { "plank", 6 }, { "leaf", 6 } },                      desc = "定时酿造香甜蜂蜜" },
    { id = "greenhouse",   name = "温室",     icon = "greenhouse",   cat = "home",     level = 14, w = 1, h = 1, xp = 60, comfort = 14, cost = { { "glass", 6 }, { "metal", 4 } },                     desc = "作物生长加速30%" },
    { id = "sprinkler",    name = "自动灌溉", icon = "sprinkler",    cat = "home",     level = 12, w = 1, h = 1, xp = 45, comfort = 6,  cost = { { "metal", 3 }, { "plastic", 4 } },                   desc = "自动浇灌周边作物" },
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
}

-- ---------------------------------------------------------------------------
-- 作物表（§4.13，支持离线绝对时间戳生长）
-- ---------------------------------------------------------------------------
C.Crops = {
    seed_potato     = { id = "potato",     name = "土豆",   seed = "seed_potato",     level = 1, growSec = 180,  yieldMin = 2, yieldMax = 3, regrow = 0, xp = 12 },
    seed_carrot     = { id = "carrot",     name = "胡萝卜", seed = "seed_carrot",     level = 3, growSec = 240,  yieldMin = 2, yieldMax = 3, regrow = 0, xp = 15 },
    seed_tomato     = { id = "tomato",     name = "番茄",   seed = "seed_tomato",     level = 5, growSec = 360,  yieldMin = 3, yieldMax = 4, regrow = 3, xp = 20 },
    seed_watermelon = { id = "watermelon", name = "西瓜",   seed = "seed_watermelon", level = 8, growSec = 600,  yieldMin = 1, yieldMax = 1, regrow = 0, xp = 28 },
    seed_pumpkin    = { id = "pumpkin",    name = "南瓜",   seed = "seed_pumpkin",    level = 10, growSec = 900, yieldMin = 1, yieldMax = 2, regrow = 0, xp = 32 },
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
    { id = 7, name = "三层邮轮", speed = 5.8, sailBonus = 0.55, maxR = 6, decks = 3, camMeters = 20.6, hullR = 5.8, level = 22,
      reqs = { tiles = 44, comfort = 100, facs = { { "greenhouse", 1 }, { "sprinkler", 1 }, { "parasol", 2 } } },
      cost = { { "coral_alloy", 6 }, { "deep_pearl", 4 }, { "royal_compass", 1 }, { "coin", 620 } } },
    { id = 8, name = "豪华游轮", speed = 6.4, sailBonus = 0.60, maxR = 6, decks = 4, camMeters = 22.5, hullR = 7.2, level = 26,
      reqs = { tiles = 52, comfort = 140, codexFish = 5, facs = { { "greenhouse", 2 }, { "chest", 3 }, { "shark_fence", 4 } } },
      cost = { { "coral_alloy", 10 }, { "steam_core", 4 }, { "royal_compass", 3 }, { "deep_pearl", 6 }, { "coin", 1200 } } },
}

C.DeckNames = { "1F主甲板", "2F客舱层", "3F泳池层", "4F舰桥层" }

-- ---------------------------------------------------------------------------
-- 世界布景与海域（保留原有坐标）
-- ---------------------------------------------------------------------------
C.World = {
    island    = { x = 12, y = 74, radius = 9 },
    islands   = {
        { id = "near_1", name = "椰林小岛", x = 12,  y = 74,  radius = 9 },
        { id = "near_2", name = "浅滩珊瑚岛", x = -88, y = -54, radius = 10 },
        { id = "mid_1",  name = "风车遗迹岛", x = 190, y = 260, radius = 12 },
    },
    wrecks    = {
        { x = -6.2, y = 10.5, rot = 25,  s = 1.0 },
        { x = 5.8,  y = 20,   rot = -40, s = 0.8 },
        { x = -38,  y = 64,   rot = 15,  s = 1.1 },
        { x = -96,  y = -34,  rot = 18,  s = 1.15 },
        { x = 168,  y = 238,  rot = -22, s = 1.25 },
    },
    rocks     = {
        { x = -4.6, y = -6.5, s = 1.0 },
        { x = 4.8,  y = 31,   s = 0.8 },
        { x = -9,   y = 26,   s = 1.3 },
        { x = 7.5,  y = -2.5, s = 0.6 },
    },
    reachDist = 16,
    waveCell  = 0.8,
    depthCell = 10,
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
    unlockLevel    = 2,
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
        { id = "seed_potato",     price = 4,  n = 2 },
        { id = "seed_carrot",     price = 6,  n = 2 },
        { id = "seed_tomato",     price = 8,  n = 2 },
        { id = "seed_watermelon", price = 14, n = 1 },
        { id = "seed_strawberry", price = 14, n = 1 },
        { id = "metal",           price = 12, n = 2 },
        { id = "cloth",           price = 9,  n = 2 },
        { id = "glass",           price = 11, n = 2 },
        { id = "nail",            price = 5,  n = 4 },
        { id = "sapling_coconut", price = 25, n = 1 },
        { id = "steam_core",      price = 85, n = 1 },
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
    { stage = "新手引导", title = "海的馈赠", desc = "钓到一条海鱼", type = "fish",        count = 1,  guide = "fish",      hint = "点钓鱼甩竿并收线",     reward = { xp = 40 } },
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
    { stage = "中期建设", title = "升级座驾", desc = "升级大帆竹筏", type = "vehicle",     count = 2,  guide = "build",     hint = "前往建造载具栏升级大帆竹筏", reward = { xp = 120 } },
    { stage = "中期建设", title = "海上商路", desc = "完成商人订单", type = "order",       count = 1,  guide = "journal",   hint = "在航海志订单页交付一批货物", reward = { xp = 150, items = { { "coin", 30 } } } },
    { stage = "中期建设", title = "精工匠作", desc = "建造工作台",   type = "build",       target = "workbench", count = 1, guide = "build_fac", hint = "造工作台解锁高级鱼竿与熔炉", reward = { xp = 120 } },
    { stage = "中期建设", title = "渔夫图鉴", desc = "解锁4种海鱼",  type = "codex_fish",  count = 4,  guide = "fish",      hint = "去中远海或夜晚试钓新鱼类", reward = { xp = 150, items = { { "coin", 40 } } } },
    { stage = "中期建设", title = "舒适避风", desc = "舒适度达24",   type = "comfort",     count = 24, guide = "build",     hint = "添置床铺灯笼吊床提升舒适度", reward = { xp = 160 } },
    -- 四、远海长线（21-27，也可随时自由探索）
    { stage = "远海长线", title = "海上庄园", desc = "木筏扩至25格", type = "raft_size",   count = 25, guide = "build",     hint = "扩张甲板到二十五格迎接远航", reward = { xp = 200, items = { { "coin", 50 } } } },
    { stage = "远海长线", title = "远航帆船", desc = "升级木质帆船", type = "vehicle",     count = 3,  guide = "build",     hint = "收集铁锭布料升级木质帆船", reward = { xp = 240 } },
    { stage = "远海长线", title = "失落海图", desc = "集齐3航海图",  type = "item",        item = "chart_piece", count = 3, guide = "journal", hint = "从沉船海岛凑齐三张海图", reward = { xp = 260, items = { { "coin", 60 } } } },
    { stage = "远海长线", title = "商队伙伴", desc = "完成5笔订单",  type = "order",       count = 5,  guide = "journal",   hint = "持续接取漂流瓶订单换金币", reward = { xp = 300, items = { { "coin", 80 } } } },
    { stage = "远海长线", title = "海上巨舰", desc = "木筏扩至36格", type = "raft_size",   count = 36, guide = "build",     hint = "筑成三十六格宽阔海上家园", reward = { xp = 360 } },
    { stage = "远海长线", title = "全鱼收藏", desc = "解锁7种海鱼",  type = "codex_fish",  count = 7,  guide = "fish",      hint = "集齐昼夜晴雨全海域七种海鱼", reward = { xp = 400, items = { { "coin", 120 } } } },
    { stage = "远海长线", title = "海上家园", desc = "自由经营生活", type = "none",        count = 0,  guide = "journal",   hint = "按自己节奏扩建垂钓交易吧" },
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
