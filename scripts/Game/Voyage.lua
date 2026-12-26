-- Shared voyage log. Only persistent accomplishments grant bearings.
local State=require("Game/State")
local Config=require("Game/Config")
local V={}
local function island(id,name,x,y,sprite,desc)
    return {id=id,name=name,x=x,y=y,radius=10.5,level=2,zone="calm",biomeType="beach",sprite="island_ocean_"..sprite,desc=desc}
end
V.wind=island("wind","风铃高地",99,83,"windmill","接力传火，取得西半图")
V.reef=island("reef","双潮环礁",-72,48,"coral","趁退潮采集三枚潮珠")
V.cache=island("cache","星盘密藏岛",14,181,"ruins","借助星盘测距，挖出秘藏")
function V.log()
    local i=State.data.island
    i.voyage=i.voyage or {stays={},done={}}
    return i.voyage
end
function V.unlocked()
    local d=V.log().done
    return d.wind and d.reef
end
function V.sync()
    local list=Config.World.islands
    if list[#list]==V.cache then table.remove(list) end
    if list[#list]~=V.reef then
        list[#list+1]=V.wind
        list[#list+1]=V.reef
    end
    for _,o in ipairs({V.wind,V.reef}) do State.data.island.discovered[o.id]=true end
    if V.unlocked() then
        list[#list+1]=V.cache
        State.data.island.discovered.cache=true
    end
end
-- After the vault, rotate the survey station on each island every voyage.
local circuit={"near_1","wind","reef","cache","calm_lighthouse","near_2","kelp_mangrove","mid_1","deep_bazaar","volcano_1","glacier_1","storm_1"}
function V.survey()
    local v=V.log()
    if not v.done.cache then return end
    local step=v.survey or 0
    return circuit[step%#circuit+1],step//#circuit,step%4+1
end
function V.station(m)
    local id,lap=V.survey()
    if id~=m.id then return end
    return m.sites[3+(lap+1)%(#m.sites-2)]
end
function V.measure(m,p,dt)
    local o=V.station(m)
    if not o or m.dist(p,o)>3.5 then V.elapsed=0; return end
    V.elapsed=(V.elapsed or 0)+dt
    if V.elapsed<3 then return end
    V.elapsed=0
    local v=V.log()
    v.survey=(v.survey or 0)+1
    local finish=v.survey%4==0
    State.AddItem("coin",finish and 80 or 15)
    if finish then State.AddItem("coral_alloy",2) end
    State.Emit("palmNotice",finish and "巡测完成 · 精钢×2 金币×80" or "测绘完成 · 金币×15","coin")
    State.Emit("palmSave")
end
function V.next()
    local v=V.log()
    if not v.done.wind and v.closed~="wind" then return V.wind end
    if not v.done.reef and v.closed~="reef" then return V.reef end
    if V.unlocked() and not v.done.cache and v.closed~="cache" then return V.cache end
    local id=V.survey()
    if id and id~=v.closed then
        for _,o in ipairs(Config.World.islands) do if o.id==id then return o end end
    end
    if v.closed then return v.closed=="wind" and V.reef or V.wind end
end
function V.visit(id)
    local v=V.log()
    if v.lastExplored~=id or v.closed then
        for other in pairs(v.stays) do if other~=id then v.stays[other]=nil end end
        v.lastExplored=id
    end
    if v.closed and v.closed~=id then
        v.stays[v.closed]=nil
        v.closed=nil
        State.Emit("palmNotice","风暴已散，可以返回旧营地","map")
    end
end
function V.remaining(id)
    return math.max(0,2-(V.log().stays[id] or 0))
end
function V.advance(id,days)
    local v=V.log()
    local before=V.remaining(id)
    v.stays[id]=(v.stays[id] or 0)+days
    if before>.25 and V.remaining(id)<=.25 then State.Emit("palmNotice","风暴将至，尽快回到码头","thunder") end
    if V.remaining(id)<=0 then v.closed=id; return true end
end
function V.complete(id)
    local v=V.log()
    if v.done[id] then return end
    v.done[id]=true
    V.visit(id)
    State.AddXP(65)
    State.RecordStat("puzzle",id,1)
    if id=="cache" then
        State.AddItem("steam_core",2)
        State.AddItem("coral_alloy",3)
        State.AddItem("coin",120)
        State.Emit("islandLoot",{{"steam_core",2},{"coral_alloy",3},{"coin",120}},{name="星盘秘藏"},3)
    else
        State.AddItem("chart_piece",1)
        State.Emit("islandLoot",{{"chart_piece",1}},V.log()[id].position,2)
        State.Emit("palmNotice",V.unlocked() and "藏宝图拼合！密藏岛已现身" or "获得半张藏宝图 · 1/2","lighthouse")
    end
    State.Emit("palmSave")
end
local function site(id,name,x,y) return {id=id,name=name,x=x,y=y} end
function V.layout(m)
    local id=m.id
    local wind,reef=id=="wind",id=="reef"
    m.name=V[id].name
    m.sites={site("dock","南岸码头",0,-68),site("camp","避风营",-3,-48)}
    m.sites[2].camp=true
    local points=wind and {site("fire","引火台",2,-35),site("pass","山脊烽台",-25,-4),site("peak","云顶烽塔",10,36)}
        or reef and {site("west","西贝床",-35,-12),site("north","北贝床",0,38),site("east","东贝床",36,-6)}
        or {site("dial","寻宝星盘",0,-29),site("gate","残破石门",-28,14),site("spire","观星台",26,31)}
    for _,o in ipairs(points) do table.insert(m.sites,o) end
    m.trails=wind and {{{0,-63},{-3,-48},{2,-35},{-17,-24},{-25,-4},{-9,19},{10,36}},{{2,-35},{23,-18},{29,9},{10,36}}}
        or reef and {{{0,-63},{-3,-48},{-27,-32},{-35,-12},{-30,22},{0,38},{26,27},{36,-6},{24,-35},{-3,-48}}}
        or {{{0,-63},{-3,-48},{0,-29},{-28,14},{-10,37},{26,31},{30,-15},{0,-29}}}
    m.crabs=wind and {{22,-17},{28,12},{-16,18}} or reef and {{-30,14},{24,21},{21,-31}} or {{-20,12},{20,15},{7,-7},{-26,-22}}
    m.radius=function(x,z)
        local a=math.atan(x,-z)
        return 67+(wind and 10*math.sin(3*a)-6*math.sin(2*a) or reef and 6*math.sin(7*a)+3.5*(1-math.cos(a)) or 9*math.sin(5*a))
    end
    m.lake=function(x,z)
        if reef then return math.sqrt((x*.88)^2+z*z)-21 end
        if wind then return math.sqrt(((x-5)*1.7)^2+((z+1)*.7)^2)-9 end
        return math.min(math.sqrt((x+25)^2+(z+9)^2)-8,math.sqrt((x-27)^2+(z-10)^2)-7)
    end
    m.region=function(x,z)
        if z< -58 then return "南岸码头" end
        return m.name
    end
end
function V.populate(m,add,prop)
    local id=m.id
    prop("dock",0,-68,1)
    add("camp",-3,-48,"避风营","camp")
    if id=="wind" then
        add("log",-3,-60)
        add("log",2,-53)
        add("bush",6,-55)
        add("spring",4,-45)
        for _,x in ipairs({-3.8,3.8}) do prop("brazier",x,-63,1,.7) end
    elseif id=="reef" then
        add("palm",3,-60)
        add("log",-4,-54)
        add("clue",-3,-61)
        add("spring",-7,-44)
        for i=-3,3 do
            if i~=0 then prop("coral",i*1.8,-64+math.abs(i)*.9,1.28,.4,math.abs(i)*1.7) end
        end
    else
        add("chest",-4,-57,"旧营地物资",nil,{{"wood",4},{"leaf",2}})
        add("log",5,-51)
        add("rock",4,-59)
        add("spring",-6,-46)
        for i=1,3 do
            for _,x in ipairs({-3.5,3.5}) do prop("obelisk",x,-66+i*4,1.23,.6) end
        end
    end
    for i=3,5 do
        local o=m.sites[i]
        if id~="cache" or i==3 then
            local n=add("seal",o.x,o.y,o.name,o.id)
            n.cta=id=="wind" and "传火" or id=="reef" and "采珠" or "校准"
            n.icon=id=="reef" and "deep_pearl" or id=="wind" and "grill" or "compass"
            n.device=id
        end
    end
    if id=="cache" then prop("ruins",-28,14,1); prop("tower",26,31,1,1.7) end
    if id=="wind" then prop("tower",14,36,1,1.7) end
    local seed=({wind=731,reef=135,cache=913})[id]
    local function rand() seed=seed*48271%2147483647; return seed/2147483647 end
    for i=1,1150 do
        local x,z=rand()*146-73,rand()*146-73
        if m.shore(x,z)>1 and m.lake(x,z)>1 and m.trail(x,z)>2 and m.walkable(x,z) then
            local clear=true
            for _,o in ipairs(m.nodes) do if (x-o.x)^2+(z-o.y)^2<12 then clear=false;break end end
            if id=="cache" and math.abs(x)<20 and z>0 and z<33 then clear=false end
            if clear then
                if i%6==0 then
                    local kind=({"rock","bush","log","chest","palm","clue"})[1+math.floor(rand()*6)]
                    local loot=kind=="chest" and (id=="wind" and {{"metal",2},{"cloth",2}} or id=="reef" and {{"glow_kelp",3},{"deep_pearl",1}} or {{"coin",18},{"glass",3}}) or nil
                    add(kind,x,z,nil,nil,loot)
                else
                    local s=.6+rand()*.9
                    local kind=rand()<.34 and "boulder" or id=="wind" and "fir" or id=="reef" and "coral" or "obelisk"
                    prop(kind,x,z,s,(kind=="boulder" and .82 or .35)*s,rand()*6.28)
                end
            end
        end
    end
end
function V.target(m,d)
    if V.log().done[m.id] then return m.sites[1] end
    if m.id=="wind" then return m.sites[3+(d.relay or 0)] end
    if m.id=="reef" then
        for i=3,5 do if not d.seals[m.sites[i].id] then return m.sites[i] end end
    end
    return m.sites[3]
end
function V.low(d,tag)
    local phase=((d.clock or 0)+({west=0,north=6,east=12})[tag])%18
    return phase<8,math.ceil(phase<8 and 8-phase or 18-phase)
end
function V.tick(m,d,dt)
    d.clock=(d.clock or 0)+dt
    if d.flame then
        d.flame=d.flame-dt
        if d.flame<=0 then
            d.flame,d.relay=nil,nil
            State.Emit("palmNotice","火种熄灭，返回引火台","deny")
        end
    end
end
function V.device(m,d,n,t)
    if m.id=="wind" then
        if V.target(m,d).id~=t.tag then return false,"先去"..V.target(m,d).name end
        d.relay=(d.relay or 0)+1
        if d.relay==3 then d.flame=nil; V.complete(m.id)
        else d.flame=12; State.Emit("palmNotice","火把燃起！12秒内赶到下一站","build") end
    elseif m.id=="reef" then
        local low,sec=V.low(d,t.tag)
        if not low then return false,"涨潮中，"..sec.."秒后退潮" end
        d.seals[t.tag]=true
        State.AddItem("deep_pearl",1)
        State.Emit("islandLoot",{{"deep_pearl",1}},n,2)
        if d.seals.west and d.seals.north and d.seals.east then V.complete(m.id)
        else State.Emit("palmNotice","潮珠到手 · 前往下一处贝床","pickup") end
    else
        d.bearing=d.bearing or {x=math.random(-16,16),y=math.random(5,28)}
        State.Emit("palmNotice","移动测距，距秘藏两米内挖掘","map")
    end
    n.taken=true
    State.Emit("palmSave")
    return true,{},n
end
return V
