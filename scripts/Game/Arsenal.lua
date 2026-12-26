-- The locker owns unique weapons, two quick slots and a ship-wide magazine.
-- Existing fishing tools continue to follow the bag, including sale/discard.
local S=require("Game/State")
local C=require("Game/Config")
local A={list={},byId={}}
local function add(id,name,kind,power,range,delay,crit,tier,skill,desc,cost,part,element,ammo)
    local w={id=id,name=name,kind=kind,power=power,range=range,delay=delay,crit=crit,
        tier=tier,skill=skill,desc=desc,cost=cost,part=part,element=element,ammo=ammo,
        legacy=id=="spear" or id=="harpoon_steel",index=#A.list+1}
    w.icon=w.legacy and id or "arm_"..id
    w.ranged=ammo~=nil or kind=="staff"
    A.list[w.index]=w
    A.byId[id]=w
end
A.parts={
    crab="claw_part",boar="tusk_part",viper="venom_part",jelly="jelly_part",
    ember="magma_part",wolf="frost_part",wraith="thunder_part",idol="star_part",
    bee="honey",bat="cloth",
}
A.sites={
    claw_part="椰林浅滩·岩蟹",tusk_part="风铃高地·山猪",venom_part="红树沼泽·红树蝮",
    jelly_part="珊瑚彩礁或双潮环礁·电水母",magma_part="黑曜火山岛·熔甲蟹",
    frost_part="极光冰川岛·霜狼",thunder_part="风暴遗迹·雷石灵",star_part="星盘密藏岛·星石卫",
}
A.grades={"普通","精良","稀有","史诗","传说"}
A.runes={{id="fire",name="烈焰",part="magma_part"},{id="ice",name="冰霜",part="frost_part"},{id="drain",name="虹吸",part="venom_part"}}
A.stations={armory="武器工坊",smithy="锻造台",arms_hall="武器陈列馆",ammo_bench="弹药台"}
A.ammo={
    {id="arrow",name="箭矢",n=12,cost={{"wood",2},{"leaf",2}},desc="弓与弩通用"},
    {id="round",name="弹丸",n=8,cost={{"metal",1},{"scrap",2}},desc="火枪与霰弹枪通用"},
    {id="fire",name="燃烧箭",n=8,cost={{"wood",2},{"sulfur",1}},desc="弓弩命中附加灼烧"},
    {id="shock",name="雷鸣弹",n=6,cost={{"metal",1},{"glow_kelp",2}},desc="火器命中附加电击"},
}
add("axe","伐木斧","axe",10,2.85,.39,5,1,"旋风斩","环斩周围敌人 · 砍树多得1木")
add("flint","石制匕首","knife",9,2.25,.24,14,1,"连刺","集中三击，最后一击暴击",{{"stone",3},{"rope",1}})
add("spear","防身鱼叉","spear",20,3.55,.46,6,2,"穿刺","沿直线贯穿敌人",{{"plank",2},{"metal",1},{"rope",1}})
add("maul","铁战锤","hammer",24,2.75,.84,7,2,"重震","范围破甲，眩晕两秒",{{"metal",3},{"wood",4}})
add("bow","猎弓","bow",15,7.4,.63,14,2,"穿云箭","贯穿直线上的敌人",{{"plank",3},{"rope",2}},nil,nil,"arrow")
add("crossbow","手弩","crossbow",22,7.8,.82,12,2,"齐射","向前扇射三箭",{{"plank",4},{"metal",2},{"rope",2}},nil,nil,"arrow")
add("pistol","燧发枪","pistol",30,7,.99,16,3,"精准射击","必定暴击，忽略护甲",{{"metal",4},{"plank",2},{"glass",1}},nil,nil,"round")
add("harpoon_steel","精钢三叉戟","trident",27,3.9,.57,10,3,"破浪刺","穿透并击晕，保留潜水加成",{{"metal",3},{"obsidian",1},{"rope",3}})
add("claw","蟹钳短刀","knife",14,2.4,.27,19,3,"碎甲连刺","三段连刺，破除护甲",{{"claw_part",2},{"metal",2}},"claw_part")
add("tusk","獠牙长矛","spear",24,4.25,.49,12,3,"獠牙突刺","纵向贯穿，击退目标",{{"tusk_part",2},{"plank",4},{"rope",2}},"tusk_part")
add("venom","淬毒匕首","knife",16,2.4,.26,18,3,"毒刃连刺","三连击，毒素持续伤害",{{"venom_part",2},{"obsidian",2}},"venom_part","poison")
add("whip","电击长鞭","whip",18,4.9,.55,12,3,"连锁雷击","电弧跳向附近目标",{{"jelly_part",2},{"rope",4},{"metal",2}},"jelly_part","shock")
add("lava","熔岩战斧","axe",34,3.25,.68,12,4,"熔岩震地","环形灼烧 · 砍树多得2木",{{"magma_part",2},{"obsidian",4},{"metal",3}},"magma_part","fire")
add("storm","雷霆重锤","hammer",41,3.1,.88,10,4,"雷暴震荡","范围破甲、眩晕与连锁电击",{{"thunder_part",2},{"coral_alloy",1}},"thunder_part","shock")
add("frostbow","冰霜长弓","bow",25,9,.66,18,4,"冰封箭","贯穿并冻结直线上的目标",{{"frost_part",2},{"ice_crystal",3},{"rope",2}},"frost_part","ice","arrow")
add("repeater","连发弩","crossbow",18,8.4,.33,14,4,"箭雨","五箭扇射，覆盖整片射界",{{"tusk_part",2},{"coral_alloy",1},{"metal",3}},"tusk_part",nil,"arrow")
add("shotgun","霰弹枪","shotgun",14,5.8,.94,12,4,"破阵散射","三弹散射，技能七弹并击退",{{"magma_part",2},{"metal",6},{"plank",3}},"magma_part",nil,"round")
add("staff","冰晶法杖","staff",21,7.6,.7,9,4,"极寒领域","冰球命中后范围冻结 · 无需弹药",{{"frost_part",2},{"ice_crystal",4},{"deep_pearl",1}},"frost_part","ice")
add("ghost","幽灵三叉戟","trident",32,4.15,.54,15,4,"噬魂","贯穿，命中回复生命",{{"jelly_part",2},{"venom_part",2},{"glow_kelp",3}},"jelly_part","drain")
add("star","星陨神戟","trident",46,4.6,.62,22,5,"星陨降临","召唤星落，震晕并灼烧周围敌人",{{"star_part",2},{"thunder_part",1},{"steam_core",1}},"star_part","fire")
function A.owns(w)
    if not w then return false end
    if w.legacy then return S.Count(w.id)>0 end
    return w.id=="axe" or (S.data.arsenal and S.data.arsenal.owned[w.id])==true
end
function A.best()
    return S.Count("harpoon_steel")>0 and "harpoon_steel" or S.Count("spear")>0 and "spear" or "axe"
end
function A.data()
    local d=S.data.arsenal
    if not d then
        d={owned={axe=true},plus={},runes={},ammo={arrow=0,round=0,fire=0,shock=0},special={},pins={},learned={},active=1,slots={A.best(),"axe"}}
        S.data.arsenal=d
    end
    if not d.manual then d.slots[1]=A.best() end
    for i=#d.pins,1,-1 do
        if not A.owns(A.byId[d.pins[i]]) then table.remove(d.pins,i) end
    end
    for i=1,2 do
        if not A.owns(A.byId[d.slots[i]]) then d.slots[i]="axe" end
    end
    return d
end
function A.current()
    local d=A.data()
    return A.byId[d.slots[d.active]]
end
function A.power(w) return math.floor(w.power*(1+.16*(A.data().plus[w.id] or 0))+.5) end
function A.grade(w) return math.min(5,w.tier+((A.data().plus[w.id] or 0)>=3 and 1 or 0)) end
function A.ready(f,id)
    if not f or not A.stations[f.id] or f.damaged or (id and id~=f.id) then return false end
    for _,v in pairs(S.data.raft.facilities) do if v==f then return true end end
    return false
end
local function commit(msg)
    S.Emit("palmSave")
    return true,msg
end
function A.equip(w,slot)
    if not A.owns(w) or (slot~=1 and slot~=2) then return false,"尚未获得" end
    local d=A.data()
    local other=3-slot
    if d.slots[other]==w.id then d.slots[other]=d.slots[slot] end
    d.slots[slot],d.active,d.manual=w.id,slot,true
    return commit("已装备 · "..w.name)
end
function A.switch()
    local d=A.data()
    if d.slots[1]==d.slots[2] then return false,"在武库设置副武器" end
    d.active=3-d.active
    d.manual=true
    return true,A.current().name
end
function A.forgeCost(w)
    local lv=A.data().plus[w.id] or 0
    local cost={{"metal",lv+1},{"coin",10*(lv+1)}}
    if lv>=2 then cost[3]={w.part or "scrap",lv-1} end
    return cost
end
function A.craft(f,w)
    if not A.ready(f,"armory") or not w or not w.cost or A.owns(w) then return false,"已有这件武器" end
    if w.legacy and S.UsedSlots()>=S.Capacity() then return false,"请先腾出背包" end
    local d=A.data()
    if w.part and not d.learned[w.part] and S.Count(w.part)==0 then return false,"击败对应生物获得图纸" end
    if not S.SpendCost(w.cost) then return false,"缺少制作材料" end
    if w.legacy then S.AddItem(w.id,1,true) else d.owned[w.id]=true end
    S.AddXP(18+w.tier*5)
    return commit("制作成功 · "..w.name)
end
function A.upgrade(f,w)
    if not A.ready(f,"smithy") or not A.owns(w) then return false,"需要锻造台和武器" end
    local d=A.data()
    local lv=d.plus[w.id] or 0
    if lv>=5 then return false,"强化已满" end
    if not S.SpendCost(A.forgeCost(w)) then return false,"强化材料不足" end
    d.plus[w.id]=lv+1
    return commit(w.name.." +"..(lv+1))
end
function A.inlay(f,w,rune)
    local d=A.data()
    if not A.ready(f,"smithy") or not A.owns(w) or (d.plus[w.id] or 0)<3 then return false,"强化到 +3 后可镶嵌" end
    if not rune or w.element==rune.id or d.runes[w.id]==rune.id then return false,"已有相同属性" end
    if not S.SpendCost({{rune.part,1}}) then return false,"缺少"..C.Items[rune.part].name end
    d.runes[w.id]=rune.id
    return commit("镶嵌成功 · "..rune.name)
end
function A.load(f,recipe)
    if not A.ready(f,"ammo_bench") or not recipe then return false,"需要弹药台" end
    local d=A.data()
    if d.ammo[recipe.id]+recipe.n>999 then return false,"弹药已满" end
    if not S.SpendCost(recipe.cost) then return false,"弹药材料不足" end
    d.ammo[recipe.id]=d.ammo[recipe.id]+recipe.n
    return commit(recipe.name.." +"..recipe.n)
end
function A.magazine(w)
    if not w.ammo then return nil end
    local d=A.data()
    local special=w.ammo=="arrow" and "fire" or "shock"
    if d.special[w.ammo] and d.ammo[special]>0 then return special end
    if d.ammo[w.ammo]>0 then return w.ammo end
    if d.ammo[special]>0 then return special end
    return w.ammo
end
function A.pin(f,w)
    if not A.ready(f,"arms_hall") or not A.owns(w) then return false,"尚未获得这件武器" end
    local d=A.data()
    for i,id in ipairs(d.pins) do
        if w.id==id then table.remove(d.pins,i);return commit("已撤下") end
    end
    if #d.pins>=3 then return false,"请先撤下一件展品" end
    d.pins[#d.pins+1]=w.id
    return commit("已陈列 · "..w.name)
end
return A
