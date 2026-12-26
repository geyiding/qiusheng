-- 椰林浅滩。平面坐标为东、北，单位米。渲染、行走、海图共用同一份地形。
local Atlas=require("Game/Archipelago")
local Voyage=require("Game/Voyage")
local function build(id)
local M = { id = id, name="椰林浅滩", pier = { x = 0, y = -68 }, nodes = {}, objects = {}, blocks = {}, cells = {} }
local sin,cos,sqrt,abs,min,max = math.sin,math.cos,math.sqrt,math.abs,math.min,math.max
local function clamp(v) return min(1,max(0,v)) end
local function smooth(v) v=clamp(v); return v*v*(3-2*v) end
function M.radius(x,z)
    local a=math.atan(x,-z)
    local bay=max(0,1-((a+1.155)/.24)^2)
    return 70+6*sin(3*a)-4*sin(5*a)-3*cos(7*a)+2*sin(9*a)-20*bay*bay
end
function M.shore(x,z) return M.radius(x,z)-sqrt(x*x+z*z) end
function M.lake(x,z) return sqrt(((x+12)*.8)^2+(z-4)^2)-8 end
local function hill(x,z,a,b,r) return smooth(1-((x-a)^2+(z-b)^2)/(r*r)) end
function M.height(x,z)
    local coast=M.shore(x,z)
    if coast<=0 then return max(-1.6,coast*.28) end
    local bank=M.lake(x,z)
    local h=.66+hill(x,z,8,43,32)*6.5+hill(x,z,42,12,25)*4.4
        +hill(x,z,-40,25,22)*3.8+hill(x,z,-22,-24,17)*2.3
        +.38*sin(x*.21)*cos(z*.19)+.16*sin(z*.5+x*.12)
    if M.relief then h=M.relief(x,z)
    elseif id=="wind" then h=.8+hill(x,z,8,33,38)*9+hill(x,z,-26,-5,25)*5
    elseif id=="reef" then h=.69+.11*sin(x*.5)*cos(z*.32)
    elseif id=="cache" then h=.9+hill(x,z,22,34,32)*4+hill(x,z,-32,16,27)*4 end
    h=.58+.14*min(1,max(0,bank))+(h-.72)*smooth((bank-1)/4)
    if bank<0 then h=.58+max(-1,bank*.32) end
    return min(coast*.14,.64)+smooth((coast-5)/6)*(h-.64)
end
function M.floor(x,z)
    if z < -62 and z >= -73 and abs(x)<1.45 then return .81 end
    -- The mesh is triangulated on a 1 m grid. Sample the same two triangles.
    local i,j=math.floor(x),math.floor(z)
    local u,v=x-i,z-j
    if u+v<=1 then return (1-u-v)*M.height(i,j)+u*M.height(i+1,j)+v*M.height(i,j+1) end
    return (u+v-1)*M.height(i+1,j+1)+(1-v)*M.height(i+1,j)+(1-u)*M.height(i,j+1)
end
M.trails={
    {{0,-63},{1,-55},{-1,-48},{2,-39},{-2,-26},{0,-14},{-6,-7},{1,2},{3,14},{9,24},{5,35},{7,47}},
    {{-1,-48},{-13,-42},{-28,-37},{-37,-28},{-44,-20},{-39,-7},{-34,4},{-25,15},{-12,20},{3,14}},
    {{2,-39},{16,-34},{23,-23},{32,-18},{38,-5},{42,12},{33,20},{22,19},{9,24}},
    {{-6,-7},{-17,-8},{-27,-4},{-34,4}},{{1,2},{14,0},{24,-9},{32,-18}},
    {{-25,15},{-33,28},{-26,39},{-14,43},{5,35}},{{42,12},{42,27},{32,38},{19,40},{7,47}},
}
local paths={}
local function indexPaths()
for _,line in ipairs(M.trails) do
    for i=2,#line do
        local a,b=line[i-1],line[i]
        local dx,dz=b[1]-a[1],b[2]-a[2]
        paths[#paths+1]={a[1],a[2],dx,dz,1/(dx*dx+dz*dz)}
    end
end
end
function M.trail(x,z)
    local best=99
    for _,l in ipairs(paths) do
        local u,v=x-l[1],z-l[2]
        local t=clamp((u*l[3]+v*l[4])*l[5])
        best=min(best,(u-t*l[3])^2+(v-t*l[4])^2)
    end
    return sqrt(best)
end
M.sites={
    {id="dock",name="南岸码头",x=0,y=-68},
    {id="south",name="椰林营地",x=-2,y=-50,camp=true},
    {id="wreck",name="沉船湾",x=-44,y=-20},
    {id="spring",name="月牙泉",x=-12,y=-5},
    {id="lake",name="湖畔营地",x=-23,y=0,camp=true},
    {id="east",name="瞭望峰",x=42,y=12},
    {id="quarry",name="玄武岩谷",x=-33,y=28},
    {id="ruin",name="双潮神殿",x=7,y=47},
}
M.crabs={{-39,-23},{-41,-13},{35,10},{40,17},{7,37},{-29,26},{23,-20},{22,37}}
function M.dist(a,b) return sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
function M.region(x,z)
    if z < -57 then return "南岸码头" end
    if z < -34 and abs(x)<19 then return "椰林营地" end
    if z > 32 and abs(x-7)<21 then return "双潮神殿" end
    if x < -24 then return z>10 and "玄武岩谷" or "沉船湾" end
    if x > 25 and z>1 then return "瞭望峰" end
    if M.lake(x,z)<11 then return "月牙泉" end
    if M.shore(x,z)<8 then return "白沙海岸" end
    return (x>10 and "东部雨林" or "林间小径")
end
-- A small spatial index keeps collision cost independent of island size.
local function cell(x,z) return math.floor(x/6)*128+math.floor(z/6) end
local function block(o,r)
    o.r=r
    M.blocks[#M.blocks+1]=o
    for i=math.floor((o.x-r-.5)/6),math.floor((o.x+r+.5)/6) do
        for j=math.floor((o.y-r-.5)/6),math.floor((o.y+r+.5)/6) do
            local key=i*128+j
            local list=M.cells[key] or {}
            list[#list+1]=o
            M.cells[key]=list
        end
    end
end
function M.blockedShot(x,z,nodes)
    local list=M.cells[cell(x,z)]
    if list then
        for _,o in ipairs(list) do
            if (x-o.x)^2+(z-o.y)^2<o.r*o.r and not (o.id and nodes[o.id] and nodes[o.id].taken) then return true end
        end
    end
    return false
end
function M.walkable(x,z,nodes)
    if abs(x)<=1.27 and z>=-72.7 and z<=-62 then return true end
    if M.shore(x,z)<.42 or M.lake(x,z)<.35 then return false end
    local list=M.cells[cell(x,z)]
    if list then
        for _,o in ipairs(list) do
            if (x-o.x)^2+(z-o.y)^2<(o.r+.36)^2 and
               not (o.id and nodes and nodes[o.id] and nodes[o.id].taken) then return false end
        end
    end
    return true
end
local defs={
    palm={"椰树",{{"wood",2},{"leaf",2},{"coconut",1}},.32,"砍树","wood"},
    rock={"矿岩",{{"stone",3},{"scrap",1}},.72,"采矿","stone"},
    bush={"野果丛",{{"berry",3},{"herb",1}},nil,"摘果","berry"},
    sand={"白沙堆",{{"sand",3},{"clay",2}},nil,"挖沙","shovel"},
    clue={"冒泡沙洞",nil,nil,"挖沙","shovel"},
    chest={"漂流箱",{{"coin",8},{"cloth",1},{"rope",1}},.52,"搜箱","chest"},
    log={"漂流木",{{"wood",3},{"leaf",1}},nil,"拾取","wood"},
    camp={"营地",nil,.55,"扎营","hammer"},
    spring={"清泉",nil,nil,"饮水","drop"},
    seal={"潮纹石",nil,.62,"取印","diamond"},
    vault={"神殿秘藏",{{"coin",32},{"chart_piece",1},{"steam_core",1}},.7,"开箱","chest"},
}
local function add(kind,x,z,name,tag,loot)
    local d=defs[kind]
    local o={id=#M.nodes+1,kind=kind,x=x,y=z,name=name or d[1],loot=loot or d[2],cta=d[4],icon=d[5],tag=tag,
        isChest=kind=="chest" or kind=="vault",clueType=kind=="clue" and "bubble_vent" or nil}
    M.nodes[o.id]=o
    if d[3] then block(o,d[3]) end
    return o
end
if id~="near_1" then
    local region=Atlas.profiles[id] and Atlas or Voyage
    region.layout(M)
    indexPaths()
    region.populate(M,add,function(kind,x,z,s,r,a)
        local o={kind=kind,x=x,y=z,s=s,a=a or 0}
        M.objects[#M.objects+1]=o
        if r then block(o,r) end
    end)
    -- Add after scattering so old saves retain every existing node ID.
    local sources={
        reef={"reef_gem",40,19,"fish_seabream"}, near_2={"reef_gem",-16,23,"fish_grouper"},
        glacier_1={"reef_gem",-37,19,"fish_ice_cod"},
        calm_lighthouse={"anchor_medal",-18,33,"relic_sextant"},
        wind={"anchor_medal",27,-16,"relic_spyglass"},
        storm_1={"anchor_medal",23,30,"relic_anchor_seal"},
    }
    local src=sources[id]
    if src then
        local gem=src[1]=="reef_gem"
        for j=0,240 do
            local x,z=src[2]+math.sqrt(j)*cos(j*2.4),src[3]+math.sqrt(j)*sin(j*2.4)
            local free=M.shore(x,z)>2 and M.lake(x,z)>2 and M.walkable(x,z)
            for _,n in ipairs(M.nodes) do if (x-n.x)^2+(z-n.y)^2<14 then free=false;break end end
            if free then
                local node=add(gem and "rock" or "chest",x,z,gem and "珊瑚晶簇" or "古船遗箱","hall",{{src[1],1},{src[4],1}})
                node.hall=src[1]
                node.icon=src[1]
                node.cta=gem and "采晶" or "取章"
                M.find=node
                break
            end
        end
        assert(M.find,"Missing island exhibit material")
    end
    return M
end
indexPaths()
-- Preserve the original resource IDs. Slot 14 now holds a separate puzzle
-- reward, saved permanently with the two seals.
add("palm",-3.8,-59); add("palm",4.1,-54); add("palm",16,-31); add("palm",27,-15)
add("rock",-31,25); add("rock",-35,29); add("rock",-32,31,"铁矿",nil,{{"metal",2},{"stone",3}})
add("sand",-7,-61); add("sand",7,-60)
add("bush",-4,-54)
add("bush",-10,-9,"湖畔野果",nil,{{"berry",3},{"seed_tomato",1}})
add("bush",2,-17,"野生菜圃",nil,{{"berry",2},{"seed_carrot",1},{"seed_potato",1}})
add("chest",-46,-18,"轮机舱木箱",nil,{{"coin",18},{"metal",2},{"deep_pearl",1}})
add("vault",7,47)
for _,v in ipairs({{-3,-64},{4,-62},{-9,-60},{10,-60},{-13,-59}}) do add("clue",v[1],v[2]) end
add("log",1.7,-60); add("log",-1.9,-56)
add("camp",-2,-50,"椰林营地","south"); add("camp",-23,0,"湖畔营地","lake")
for _,site in ipairs(M.sites) do
    if site.camp then
        for i=-1,1 do block({x=site.x+i,y=site.y+2.25},.88) end
    end
end
add("spring",-12,-5); add("spring",-15,13); add("spring",-1,4)
add("seal",-44,-20,"落潮印","wreck"); add("seal",42,12,"涨潮印","east")
for _,v in ipairs({{5,-48},{-30,-34},{-35,24},{-24,40},{24,-21},{37,16},{19,40},{-27,-4},{-3,29},{50,-16},{-50,1}}) do
    add("chest",v[1],v[2])
end
local function prop(kind,x,z,s,r,a)
    local o={kind=kind,x=x,y=z,s=s,a=a or 0}
    M.objects[#M.objects+1]=o
    if r then block(o,r) end
end
prop("dock",0,-68,1)
prop("sign",2.5,-52,1,.25)
prop("sign",-2,-40,1,.25)
prop("sign",1,-6,1,.25)
prop("sign",7,23,1,.25)
prop("wreck",-48,-21,1)
for z=-25,-17,2 do block({x=-48,y=z},1.65) end
prop("tower",45,13,1,1.85)
prop("ruins",7,47,1)
for _,x in ipairs({3.5,10.5}) do
    for _,z in ipairs({42,47,51}) do block({x=x,y=z},.75) end
end
for _,v in ipairs({{-5.8,-63,1.05},{6.2,-59,1.1},{-5,-47,1.1},{5,-45,.9},{5.2,-64,.7},{-7,-56,1.2}}) do
    prop("palm",v[1],v[2],v[3],.32,v[1])
end
local seed=4357
local function roll() seed=seed*48271%2147483647; return seed/2147483647 end
local function open(x,z,clear)
    if M.lake(x,z)<1 or M.trail(x,z)<1.85 or not M.walkable(x,z) then return false end
    if abs(x)<9 and z < -45 then return false end
    for _,v in ipairs(M.sites) do if (x-v.x)^2+(z-v.y)^2<35 then return false end end
    for _,v in ipairs(M.nodes) do if (x-v.x)^2+(z-v.y)^2<clear*clear then return false end end
    return true
end
-- Edible plants and mineral veins are concentrated along traversable routes.
for i=1,420 do
    local x,z=roll()*138-69,roll()*138-69
    if M.shore(x,z)>1 and M.trail(x,z)<6 and open(x,z,4.2) then
        add(M.shore(x,z)<6 and "sand" or (x< -21 and z>5 and "rock" or ({"log","bush","palm","rock","bush","palm"})[i%6+1]),x,z)
    end
end
-- Unmarked finds reward walking around the headlands instead of following
-- the signposts. Each group is pushed inland until it has a clear approach.
local caches={
    {{"message_note",1},{"glass",2}}, {{"fish_seabream",2},{"fish_sardine",2}},
    {{"deep_pearl",1},{"coin",9}}, {{"seed_pumpkin",2},{"honey",1}},
}
for i=1,42 do
    local a=i*math.pi/21
    local x,z=cos(a),sin(a)
    local rim=M.radius(x,z)
    for inset=2,15 do
        local u,v=x*(rim-inset),z*(rim-inset)
        if open(u,v,4.2) then
            if i%5==0 then
                add("chest",u,v,"海员遗箱",nil,caches[1+(i//5)%4])
            else
                add(({"sand","clue","log","palm"})[i%4+1],u,v)
            end
            break
        end
    end
end
for i=1,770 do
    local x,z=roll()*152-76,roll()*152-76
    local edge=M.shore(x,z)
    if edge>.8 and open(x,z,2.7) then
        local stone=edge<4 or (x< -20 and z>12) or roll()<.19
        local s=.55+roll()*(stone and 1.4 or .77)
        local kind=stone and "boulder" or (roll()<.46 and "palm" or "tree")
        prop(kind,x,z,s,stone and s*.83 or .35*s,roll()*6.28)
    end
end
return M

end
local maps,active=setmetatable({},{__mode="v"}),nil
local api={}
function api.supports(id) return Atlas.profiles[id]~=nil or id=="near_1" or id=="wind" or id=="reef" or id=="cache" end
function api.select(id)
    maps[id]=maps[id] or build(id)
    active=maps[id]
end
api.select("near_1")
return setmetatable(api,{__index=function(_,k) return active[k] end})
