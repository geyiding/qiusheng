-- Hand-authored coastlines, traversals and field activities. Coordinates also
-- drive the local chart, collision grid and the order of compass suggestions.
local State=require("Game/State")
local Config=require("Game/Config")
local A={}
local sin,cos,abs,min,max=math.sin,math.cos,math.abs,math.min,math.max
local profiles={
 calm_lighthouse={
    seed=37,terrain="cape",plant="fir",palette={0x69a477,0x86b886,0xd7b17d,0xc6c6af},
    hint="取回沉船透镜，点亮北岬灯塔",water={{-14,5,11,20},{-39,-21,5,10}},
    sites={{"船难湾",-32,-20,"lens"},{"守望灯塔",10,40,1},{"灯守密匣",38,9,"treasure"}},
    paths={{{-32,-20},{-35,15},{-20,34},{10,40},{38,9},{25,-18},{0,-46}}},
    animals={{-28,-17},{10,31},{35,14},{-29,29}},
    prize={{"royal_compass",1},{"telescope",1},{"glass",4}},ore="glass",crop="herb",box="signal",
 },
 near_2={
    seed=53,terrain="garden",plant="coral",palette={0xffcd9f,0xf5ac99,0xffedb9,0xffdcbe},
    hint="修复两处珊瑚苗床，再向潮坛祈福",water={{0,0,14,15},{-31,28,9,7},{34,22,8,12}},
    sites={{"赤珊瑚床",-28,-12,"bud1"},{"蓝珊瑚床",31,-14,"bud2"},{"潮汐祭坛",1,34,1},{"珍珠蚌宫",-44,9,"treasure"}},
    paths={{{-28,-12},{-44,9},{-16,21},{1,34},{19,24},{31,-14},{0,-46}},{{-28,-12},{0,-24},{31,-14}}},
    animals={{-32,-7},{26,-8},{-9,29},{42,3}},
    prize={{"equip_coral_charm",1},{"deep_pearl",3},{"coral_alloy",1}},ore="metal",crop="glow_kelp",box="shell",
 },
 kelp_mangrove={
    seed=67,terrain="marsh",plant="mangrove",palette={0x457960,0x629966,0xbe995c,0x739f72},
    hint="按西、北、东的潮纹顺序唤醒图腾",water={{-15,-10,8,21},{15,10,8,21},{-32,25,9,9},{35,-25,10,7}},
    sites={{"西沼图腾",-38,-8,1},{"北坛图腾",-6,39,3},{"东苇图腾",35,7,2},{"根须木库",1,-16,"treasure"}},
    paths={{{-32,-33},{-38,-8},{-18,19},{-6,39},{17,36},{35,7},{18,-17},{1,-16},{0,-46}}},
    animals={{-35,-13},{-9,35},{31,10},{2,-11},{26,25}},
    prize={{"ghost_lantern",1},{"glow_kelp",6},{"herbal_tea",2}},ore="clay",crop="glow_kelp",box="roots",
 },
 mid_1={
    seed=83,terrain="pasture",plant="orchard",palette={0xc3cb49,0x9ebe43,0xf8cb75,0xe5db98},
    hint="到南瓜田收成，再用风车烘焙",water={{-25,10,13,10},{29,-8,7,11}},
    sites={{"南瓜田",24,-25,"harvest"},{"风车磨坊",-8,28,1},{"蜂农粮仓",-40,-6,"treasure"}},
    paths={{{24,-25},{10,4},{-8,28},{-38,24},{-40,-6},{-14,-25},{0,-46}},{{10,4},{37,21}}},
    animals={{19,-19},{-12,22},{-33,-13},{35,16}},
    prize={{"dish_honey_cake",3},{"seed_watermelon",2},{"seed_strawberry",3}},ore="straw",crop="honey",box="hive",
 },
 deep_bazaar={
    seed=107,terrain="port",plant="awning",palette={0xc18853,0xd49858,0xe7c48a,0xb97542},
    hint="在商会接货，沿堤送到东船坞",water={{-24,7,13,7},{24,7,13,7},{0,34,8,13}},
    sites={{"珍品商会",-33,-14,1},{"海员酒馆",0,16,2},{"东船坞",37,-12,3},{"商队金库",29,32,"treasure"}},
    paths={{{-33,-14},{0,-12},{37,-12},{46,12},{29,32},{12,16},{0,16},{0,-12},{0,-46}},{{-33,-14},{-45,14},{-23,25},{0,16}}},
    animals={{-42,14},{44,16},{28,26}},
    prize={{"coin",125},{"cloth",8},{"message_note",2}},ore="scrap",crop="egg",box="bank",
 },
 volcano_1={
    seed=127,terrain="caldera",plant="basalt",palette={0x493c4b,0x684748,0xb26645,0x493541},
    hint="采两块黑曜石锻造，泡温泉降温",water={{0,3,19,18},{29,-23,7,8}},
    sites={{"黑曜矿床",32,-6,"ore"},{"地热温泉",-34,-13,1},{"炽阳锻炉",5,36,2},{"熔岩宝库",-28,28,"treasure"}},
    paths={{{12,-29},{32,-6},{26,18},{5,36},{-28,28},{-34,-13},{-16,-32},{0,-46}}},
    animals={{27,-11},{22,22},{1,31},{-22,31},{-32,-8}},
    prize={{"sunstone",2},{"obsidian",5},{"sulfur",4}},ore="obsidian",crop="sulfur",box="forge",
 },
 glacier_1={
    seed=139,terrain="frost",plant="ice",palette={0xb7deef,0xe1f6fa,0x92bed7,0xd2f4ff},
    hint="集六木材或一核心，启动供暖塔",water={{-13,5,7,28},{23,9,6,19}},
    sites={{"漂木堆",-29,-25,"fuel"},{"供暖塔",3,24,1},{"冰封科考箱",38,16,"treasure"}},
    paths={{{-29,-25},{-34,15},{-15,39},{3,24},{5,-20},{0,-46}},{{3,24},{19,36},{38,16},{38,-20},{5,-20}}},
    animals={{-30,-17},{5,16},{35,10},{20,32}},
    prize={{"icebreaker_kit",1},{"ice_crystal",5},{"fish_ice_cod",2}},ore="ice_crystal",crop="frost_berry",box="frozen",
 },
 storm_1={
    seed=157,terrain="storm",plant="obelisk",palette={0x494574,0x615581,0x8b82af,0x685b78},
    hint="闪避落雷，点亮三座避雷石柱",water={{0,5,10,11},{-33,-26,8,8},{34,-26,8,8}},
    sites={{"西避雷柱",-32,4,1},{"东避雷柱",33,4,2},{"神殿石柱",0,40,3},{"风暴圣龛",1,-18,"treasure"}},
    paths={{{1,-18},{-32,4},{0,40},{33,4},{1,-18}},{{-32,4},{-40,32},{0,40},{39,28},{33,4}}},
    animals={{-28,10},{28,11},{3,34},{-6,-19},{-22,27}},
    prize={{"abyssal_relic",3},{"steam_core",2},{"royal_compass",1}},ore="sulfur",crop="glow_kelp",box="storm",
 },
}
A.profiles=profiles
for _,o in ipairs(Config.World.islands) do
    local p=profiles[o.id]
    if p then p.name=o.name; p.biome=o.biomeType end
end
function A.layout(m)
    local p=profiles[m.id]
    m.profile=p
    m.name=p.name
    m.sites={{id="dock",name="南岸码头",x=0,y=-68},{id="camp",name="远征营地",x=-3,y=-46,camp=true}}
    for i,v in ipairs(p.sites) do
        m.sites[i+2]={id="site"..i,name=v[1],x=v[2],y=v[3],task=v[4]}
    end
    m.trails={{{0,-63},{0,-46}}}
    for _,path in ipairs(p.paths) do
        local line={{0,-46}}
        for _,v in ipairs(path) do line[#line+1]=v end
        m.trails[#m.trails+1]=line
    end
    m.crabs=p.animals
    m.radius=function(x,z)
        local a=math.atan(x,-z)
        return 70-3*cos(a)+6*sin(a*(3+p.seed%5))+3*sin(2*a+p.seed)*sin(a)
    end
    m.lake=function(x,z)
        local edge=100
        for _,v in ipairs(p.water) do
            edge=min(edge,(math.sqrt(((x-v[1])/v[3])^2+((z-v[2])/v[4])^2)-1)*min(v[3],v[4]))
        end
        return edge
    end
    m.region=function(x,z) return z< -57 and "南岸码头" or p.name end
    m.relief=function(x,z)
        if p.terrain=="caldera" then return 1+8*max(0,1-abs(math.sqrt(x*x+z*z)-28)/27) end
        if p.terrain=="frost" then return .95+max(0,z+10)*.074+sin(x*.28)*.45 end
        if p.terrain=="cape" then return 1+max(0,1-((x-9)^2+(z-38)^2)/1900)*8 end
        if p.terrain=="pasture" then return 2.3+sin(x*.12)*cos(z*.11)*1.55 end
        if p.terrain=="storm" then return 1+max(0,z)*.09 end
        return .79
    end
end
local tasks={
    lens={"chest","寻镜",{{"lighthouse_lens",1}}},bud1={"bush","栽种"},bud2={"bush","栽种"},
    harvest={"bush","收获",{{"pumpkin",2},{"honey",1}}},ore={"rock","开采",{{"obsidian",3}}},
    fuel={"log","拾柴",{{"wood",6}}},
}
local oreNames={glass="海玻璃",metal="铁矿",clay="沼泥",straw="麦穗",scrap="废铁",obsidian="黑曜矿",ice_crystal="冰晶",sulfur="硫磺矿"}
local cropNames={herb="海薄荷",glow_kelp="荧光藻",honey="蜂巢",egg="海鸟巢",sulfur="硫磺花",frost_berry="霜莓"}
local boxNames={signal="航标箱",shell="珊瑚蚌",roots="树根匣",hive="蜜糖箱",bank="商行货柜",forge="黑铁匣",frozen="冰晶箱",storm="星纹匣"}
function A.populate(m,add,prop)
    local p=m.profile
    prop("dock",0,-68,1)
    add("camp",-3,-46,"远征营地","camp")
    add("spring",4,-49)
    add("log",-2,-59)
    add("log",3,-54)
    if p.terrain=="frost" or p.terrain=="caldera" or p.terrain=="storm" then
        add("chest",-6,-54,"远征干粮箱",nil,{{"coconut",2},{"fish_cooked",1},{"leaf",2}})
    else
        add("palm",-6,-54)
    end
    if p.terrain=="cape" then prop("wreck",-39,-21,1) end
    for i=3,#m.sites do
        local o=m.sites[i]
        local a=o.task
        local special=tasks[a]
        local n=add(a=="treasure" and "chest" or special and special[1] or "seal",o.x,o.y,o.name,o.id,
            a=="treasure" and p.prize or special and special[3])
        o.index=n.id
        n.task=a
        if type(a)=="number" then
            n.landmark=a
            local lm=A.landmarks[p.biome][a]
            n.cta=lm.cta
            n.structure=lm.kind
            n.icon="compass"
        elseif a=="treasure" then
            n.strongbox=true
            n.cta="解封"
            n.box=p.box
        else
            n.cta=special[2]
            n.material=a=="harvest" and "pumpkin" or a=="ore" and "obsidian" or a=="lens" and "glass" or a
        end
    end
    -- Keep each island's first impression and harvest table specific to it.
    for i=-2,2 do
        if i~=0 then prop(p.plant,i*3.2,-62+abs(i)*1.6,1.08,.4,i+3) end
    end
    local seed=p.seed
    local function roll() seed=seed*48271%2147483647;return seed/2147483647 end
    for i=1,1170 do
        local x,z=roll()*148-74,roll()*148-74
        if m.shore(x,z)>1.3 and m.lake(x,z)>1 and m.trail(x,z)>2 and m.walkable(x,z) then
            local clear=true
            for _,n in ipairs(m.nodes) do
                if (n.x-x)^2+(n.y-z)^2<(n.task and 35 or 13) then clear=false; break end
            end
            if clear then
                if i%6==0 then
                    local k=({"rock","bush","log","chest","clue","palm","rock","bush"})[1+math.floor(roll()*8)]
                    if k=="palm" and (p.terrain=="frost" or p.terrain=="caldera" or p.terrain=="storm") then k="log" end
                    if k=="rock" then
                        local n=add(k,x,z,oreNames[p.ore],nil,{{p.ore,2},{"stone",1}})
                        n.material=p.ore
                    elseif k=="bush" then
                        local n=add(k,x,z,cropNames[p.crop],nil,{{p.crop,2},{"leaf",1}})
                        n.material=p.crop
                    elseif k=="chest" then
                        local n=add(k,x,z,boxNames[p.box],nil,{{p.ore,2},{p.crop,1},{"coin",9}})
                        n.box=p.box
                        n.cta=({frozen="破冰",shell="采蚌",roots="斩藤",bank="赎货",forge="撬锁",hive="采蜜"})[p.box] or "搜箱"
                    else add(k,x,z) end
                else
                    local k=roll()<.26 and "boulder" or p.plant
                    local s=.52+roll()*1.02
                    prop(k,x,z,s,(k=="boulder" and .83 or .38)*s,roll()*6.28)
                end
            end
        end
    end
end
-- Landmarks reuse the existing merchant, cooking, equipment and puzzle logic.
function A.bind(m,d,b,prior)
    d.steps=d.steps or {}
    if b.bound then return end
    local old={}
    for _,lm in ipairs(prior or {}) do old[lm.id]=lm.done end
    local spec=A.landmarks[m.profile.biome]
    for i=3,#m.sites do
        local o=m.sites[i]
        local t=m.nodes[o.index]
        local k=t.landmark
        if k then
            local src=spec[k]
            local done=d.steps[o.id] or old[src.id] or false
            b.landmarks[k]={id=src.id,kind=src.kind,name=o.name,icon=src.icon,cta=src.cta,x=o.x,y=o.y,r=2.2,done=done}
            if done then d.steps[o.id]=true end
            t.cta=src.cta
            t.structure=src.kind
        elseif t.strongbox then
            b.nodes[o.index].taken=d.reward==true
        elseif t.task=="lens" or t.task=="bud1" or t.task=="bud2" then
            b.nodes[o.index].taken=d.steps[o.id]==true
        end
    end
    b.bound=true
end
function A.target(m,d)
    if d.reward then return m.sites[1] end
    for i=3,#m.sites do
        local o=m.sites[i]
        if not d.steps[o.id] and not (m.id=="deep_bazaar" and o.task==2) and not (m.id=="volcano_1" and o.task==1) then return o end
    end
    return m.sites[#m.sites]
end
function A.openBox(m,d,t,n,e)
    if t.strongbox or not t.box then return true end
    if (t.box=="frozen" and not d.steps.site2) or t.box=="roots" then
        local need=t.box=="roots" and 2 or 3
        if e.swing>0 then return false,"稍等再挥击" end
        if n.hits and n.hits>=need-1 then return true end
        n.hits=(n.hits or 0)+1
        e.contact(n)
        State.Emit("palmNotice",(t.box=="roots" and "斩断树藤 " or "凿开冰层 ")..n.hits.."/"..need,t.box=="roots" and "axe" or "ice_crack")
        return false,nil
    elseif t.box=="bank" and not d.steps.site3 then
        if State.Count("coin")<5 then return false,"送货后免费，或花5金币" end
        State.AddItem("coin",-5)
    elseif t.box=="forge" and (d.exposure or 0)>65 then return false,"铁箱太烫，先到温泉降温"
    elseif t.box=="shell" and not d.steps.site3 and ((d.clock or 0)+n.id)%10>=6 then
        return false,"贝壳闭合，"..math.ceil(10-((d.clock or 0)+n.id)%10).."秒后张开"
    end
    return true
end
function A.action(m,d,t,n,perform)
    if t.strongbox then
        local nextSite=A.target(m,d)
        if nextSite.id~=t.tag then return false,"先去"..nextSite.name end
        return nil
    end
    local lm=t.landmark and State.data.island.landmarks[t.landmark]
    if not lm then
        if t.task=="bud1" or t.task=="bud2" then
            if not State.SpendCost({{"leaf",1}}) then return false,"需要一片棕榈叶固定珊瑚" end
            n.taken=true
            d.steps[t.tag]=true
            State.Emit("palmNotice","珊瑚已移植 · "..A.target(m,d).name,"heal")
            State.Emit("palmSave")
            return true,{},n
        end
        return nil
    end
    local k=lm.kind
    if k=="lighthouse" then
        if lm.done then return false,"灯塔已经点亮" end
        if not d.steps.site1 then return false,"先去船难湾找棱镜" end
        if State.Count("telescope")==0 and not State.CanAdd("telescope",1) then return false,"请先腾出背包" end
    elseif k=="coral_altar" then
        if not (d.steps.site1 and d.steps.site2) then return false,"先修复两处珊瑚苗床" end
    elseif k=="totem" or k=="storm_pillar" then
        if lm.done then return false,"此处已激活" end
        if k=="totem" and A.target(m,d).id~=t.tag then return false,"下一处是"..A.target(m,d).name end
        local last=true
        for _,v in ipairs(State.data.island.landmarks) do if v~=lm and not v.done then last=false end end
        local prize=k=="totem" and {{"glow_kelp",4},{"coral_alloy",1},{"herbal_tea",2}} or {{"abyssal_relic",2},{"royal_compass",1},{"ghost_lantern",1}}
        if last and not State.CanStoreBatch(prize) then return false,"请先腾出背包" end
    elseif k=="windmill" then
        if State.Count("pumpkin")==0 and State.Count("potato")==0 then return false,"带南瓜或土豆来加工" end
        if not State.CanAdd(State.Count("pumpkin")>0 and "dish_honey_cake" or "potato_baked",2) then return false,"请先腾出背包" end
    elseif k=="bazaar_dock" and not d.steps.site1 then return false,"先在商会接货"
    elseif k=="obsidian_forge" then
        if State.Count("obsidian")<2 then return false,"锻炉需要两块黑曜石" end
        if State.Count("ice_crystal")>0 and not State.data.world.puzzles.volcano_suit and not State.CanAdd("equip_thermal_suit",1) then return false,"请先腾出背包" end
    elseif k=="cryo_tower" and not lm.done then
        if not State.CanStoreBatch({{"radio_beacon",1},{"ice_crystal",4},{"frost_berry",3}}) then return false,"请先腾出背包" end
    end
    -- Read the real changes from the existing workstations, including items
    -- routed to the temporary bag. The presentation never grants the loot.
    local function goods()
        local result={}
        for key,qty in pairs(State.data.inv) do result[key]=qty end
        for _,slot in ipairs(State.data.overflow or {}) do result[slot.id]=(result[slot.id] or 0)+slot.n end
        return result
    end
    local before=goods()
    local ok=perform(lm)
    if not ok then return false,"需要六木材或一枚蒸汽核心" end
    lm.done=true
    d.steps[t.tag]=true
    local gains={}
    for key,qty in pairs(goods()) do
        local delta=qty-(before[key] or 0)
        if delta>0 and Config.Items[key] then gains[#gains+1]={key,delta} end
    end
    table.sort(gains,function(a,b) return a[1]<b[1] end)
    if #gains>0 then State.Emit("islandLoot",gains,n) end
    if k=="bazaar_shop" and not d.steps.site3 then State.Emit("palmNotice","货物已装好，送往东船坞","pickup") end
    State.Emit("palmSave")
    return true,{},n
end
function A.tick(m,d,e,dt)
    local p=e.player
    local terrain=m.profile.terrain
    local stats=State.data
    if terrain=="storm" and not (d.steps.site1 and d.steps.site2 and d.steps.site3) then
        if not e.bolt and e.time>2 and p.y> -39 and e.time>=(e.nextBolt or 0) then
            e.bolt={x=p.x,y=p.y,wind=1.45,radius=3}
        end
        if e.bolt then
            e.bolt.wind=e.bolt.wind-dt
            if e.bolt.wind<=0 then
                if m.dist(e.bolt,p)<3 then e.damage(15,"落雷") end
                e.bolt=nil; e.nextBolt=e.time+4.2
            end
        end
    elseif terrain=="caldera" or terrain=="frost" then
        local hot=terrain=="caldera"
        local safe=p.y< -42 or (hot and m.dist(p,m.sites[4])<6) or (not hot and d.steps.site2)
        local equipped=stats.equip and stats.equip.body
        local rate=(equipped=="equip_thermal_suit" or (not hot and equipped=="equip_wool_coat")) and .35 or 1
        local amount=hot and (m.lake(p.x,p.y)<6 and 9 or 1.3) or 2
        d.exposure=max(0,(d.exposure or 0)+dt*(safe and -15 or amount*rate))
        if d.exposure>=100 then e.damage(12,hot and "灼伤" or "失温");d.exposure=75 end
    end
end
return A
