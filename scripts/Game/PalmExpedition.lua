local Map = require("Game/PalmMap")
local State = require("Game/State")
local Config = require("Game/Config")
local DayNight = require("Game/DayNight")
local Combat=require("Game/Combat")
local Audio=require("Game/Audio")
local surfaces={calm_lighthouse="wood",deep_bazaar="wood",kelp_mangrove="swamp",reef="swamp",
    near_2="swamp",volcano_1="crunch",glacier_1="crunch",storm_1="crunch",cache="crunch"}
local Arsenal=require("Game/Arsenal")
local Wildlife=require("Game/Wildlife")
local Events=require("Game/Encounters")
local Atlas=require("Game/Archipelago")
local V=require("Game/Voyage")
local E = { voyage=V, map=Map, crabs={}, cost={{"wood",4},{"leaf",2}} }
local min,max,sqrt,abs = math.min,math.max,math.sqrt,math.abs
local function data()
    if Map.id=="near_1" then return State.data.island.palm end
    return V.log()[Map.id]
end
E.data=data

-- Resources reset with the original two-hour timer. Camps, discoveries and the
-- two seals survive that reset. Keep the saved positions separate from the map.
function E.ensure(isl,now)
    local b=isl.byId[Map.id]
    local old=b or (Map.id=="near_1" and not next(isl.byId) and isl) or {}
    local previous=old.landmarks
    local reset=not old.resetAt or old.resetAt<=now
    if not b or reset or b.layout~=1 or not b.nodes or #b.nodes~=#Map.nodes then
        b={nodes={},landmarks={},layout=1,resetAt=reset and now+7200 or old.resetAt}
        for i,t in ipairs(Map.nodes) do
            local prev=not reset and (not Map.profile or old.layout==1) and old.nodes and old.nodes[i]
            b.nodes[i]={id=i,x=t.x,y=t.y,name=t.name,kind=t.kind,isChest=t.isChest,
                clueType=t.clueType,taken=prev and prev.taken==true or false,
                hits=prev and prev.hits or nil, buried=prev and prev.buried or nil}
        end
        isl.byId[Map.id]=b
    end
    isl.palm=isl.palm or {}
    local v=V.log()
    if Map.id~="near_1" then v[Map.id]=v[Map.id] or {} end
    local d=data()
    d.camps=d.camps or {}
    d.seals=d.seals or {}
    d.seen=d.seen or {}
    d.defeated=d.defeated or {}
    -- The old captain's chest shared index 14, but had no seal puzzle.
    -- Only opening this vault can complete the new expedition.
    if Map.id=="near_1" then b.nodes[14].taken=d.vault==true end
    if Map.profile then Atlas.bind(Map,d,b,previous)
    elseif b.nodes~=isl.nodes then
        for i,t in ipairs(Map.nodes) do
            if t.kind=="seal" then
                b.nodes[i].taken=d.seals[t.tag]==true or v.done[Map.id]==true
                    or (Map.id=="wind" and i-5<=(d.relay or 0)) or (Map.id=="cache" and d.bearing~=nil)
            end
        end
    end
    isl.nodes,isl.landmarks,isl.resetAt=b.nodes,b.landmarks,b.resetAt
end
function E.enter(p,resume)
    local d=data()
    State.data.island.active3d=Map.id
    local pos=resume and d.position
    p.x,p.y=Map.pier.x,Map.pier.y
    if pos and type(pos.x)=="number" and type(pos.y)=="number" and Map.walkable(pos.x,pos.y,State.data.island.nodes) then
        p.x,p.y=pos.x,pos.y
    end
    d.position={x=p.x,y=p.y}
    require("Game/FindFX").active={}
    E.bolt,E.nextBolt,E.slow=nil,nil,0
    E.player,E.crabs,E.time,E.swing,E.hurt,E.stride,E.moving=p,{},0,0,0,0,false
    E.goal,E.running,E.impact=nil,false,nil
    E.footDistance=0
    V.elapsed=0
    Combat.enter(E)
    for i,a in ipairs(Map.crabs) do
        E.crabs[i]=Wildlife.spawn(Map,i,d.defeated[tostring(i)]==State.data.dayNight.day)
    end
    d.seen.dock=true
    local event=Events.arrive(Map,resume)
    E.track=event and event.tracked and not event.done or false
end
function E.leave()
    State.data.island.active3d=nil
    if data() then data().position=nil end
    E.player=nil
    E.goal=nil
end
function E.camp(n)
    return n and n.kind=="camp" and data().camps[Map.nodes[n.id].tag]
end
function E.seals()
    local s=data().seals
    return (s.east and 1 or 0)+(s.wreck and 1 or 0)
end
function E.target()
    if V.remaining(Map.id)<=.25 then return Map.sites[1] end
    local field=Events.land(Map)
    if E.track and not E.goal and field and not field.done then return Events.landTarget(field,E.player) end
    if E.goal=="hall" then
        if Map.find and not State.data.island.nodes[Map.find.id].taken then return Map.find end
        E.goal=nil
    end
    if E.goal then return Map.sites[E.goal] end
    local d=data()
    if V.station(Map) then return V.station(Map) end
    if Map.profile then return Atlas.target(Map,d) end
    if Map.id~="near_1" then return V.target(Map,d) end
    if not d.approachedCamp and not d.seals.east and not d.seals.wreck then return Map.sites[2] end
    if not d.seals.wreck then return Map.sites[3] end
    if not d.seals.east then return Map.sites[6] end
    if not d.vault then return Map.sites[8] end
    return Map.sites[1]
end
function E.enemy()
    return Combat.target(E)
end
function E.canDig()
    return Map.id=="cache" and data().bearing and not V.log().done.cache and Map.dist(E.player,data().bearing)<=2
end
function E.primary(n)
    if Events.landAction(Map,E.player) then return Events.landAction(Map,E.player) end
    if E.canDig() then return "dig","挖宝","shovel",true end
    if not n then return "pace",E.running and "慢走" or "快跑","hiking_boot",false end
    if E.camp(n) then return "camp","营地","grill",true end
    local t=Map.nodes[n.id]
    if t.box=="bank" and not t.strongbox then
        if not data().steps.site3 then return "bank","付5金","coin",State.Count("coin")>=5 end
        return "bank","开箱","chest",true
    end
    if t.box=="frozen" and not t.strongbox and data().steps.site2 then return "chest","开箱","chest",true end
    if t.box=="shell" and not t.strongbox and not data().steps.site3 and ((data().clock or 0)+n.id)%10>=6 then
        return "closed","闭合","dive_clam_closed",false
    end
    return n.kind=="clue" and "gather" or n.kind,t.cta,t.icon,true
end
local function move(obj,dx,dz)
    local nodes=State.data.island.nodes
    local x,z=obj.x,obj.y
    if Map.walkable(x+dx,z+dz,nodes) then obj.x,obj.y=x+dx,z+dz
    elseif Map.walkable(x+dx,z,nodes) and dx~=0 then obj.x=x+dx
    elseif Map.walkable(x,z+dz,nodes) then obj.y=z+dz end
end
function E.walk(p,dt,mx,my)
    local len=sqrt(mx*mx+my*my)
    local n=max(1,math.ceil(dt/.05))
    local speed=(E.running and 8.4 or 5.6)*dt/max(1,len)/n
    if E.slow>0 then speed=speed*.55 end
    if Map.id=="reef" then
        for i=3,5 do
            local bed=Map.sites[i]
            if Map.dist(p,bed)<4 and not V.low(data(),bed.id) then
                speed=speed*.48
                State.data.wet=min(100,(State.data.wet or 0)+dt*6)
            end
        end
    end
    local x,z=p.x,p.y
    if E.combat.evade>0 then Combat.rollMove(E,dt,move)
    elseif len>.06 then
        p.face=math.atan(my,mx)
        for _=1,n do move(p,mx*speed,my*speed) end
    end
    local travel=sqrt((x-p.x)^2+(z-p.y)^2)
    if travel>0 and E.combat.evade<=0 then
        E.footDistance=(E.footDistance or 0)+travel
        if E.footDistance>=2.12 then
            E.footDistance=E.footDistance%2.12
            Audio.Play(surfaces[Map.id] or "step",E.running and .23 or .15)
        end
    end
    E.stride=E.stride+travel*2.5
    E.moving=travel>.001
    local d=data()
    d.position.x,d.position.y=p.x,p.y
    for i,v in ipairs(Map.sites) do
        if Map.dist(p,v)<5 then
            if v.id=="south" and Map.dist(p,v)<2.2 then d.approachedCamp=true end
            if i~=1 then V.visit(Map.id); require("Game/Vintage").explore(Map.id) end
            if not d.seen[v.id] then
                d.seen[v.id]=true
                State.Emit("palmNotice","发现 · "..v.name,"map")
            end
            if i==E.goal and Map.dist(p,v)<2.2 then E.goal=nil end
        end
    end
end
function E.damage(amount,name,kind)
    local d=State.data
    if E.combat.evade>0 or E.hurt>0 or State.godMode or d.dead then return end
    d.hp=max(0,d.hp-amount)
    if kind=="viper" then d.sickTimer=max(12,d.sickTimer or 0) end
    if kind=="jelly" or kind=="wolf" then E.slow=2.6 end
    if d.hp==0 then d.dead=true; State.Emit("dead") end
    E.hurt=.72
    State.Emit("stats")
    State.Emit("palmNotice",name.." · 生命 -"..amount,"hit")
end
function E.update(dt)
    E.time=E.time+dt
    Combat.tick(E,dt)
    Events.tickLand(Map,E.player,dt)
    local burning=data().flame
    V.tick(Map,data(),dt)
    if E.moving then V.elapsed=0 else V.measure(Map,E.player,dt) end
    if burning and not data().flame then
        for i,t in ipairs(Map.nodes) do if t.device=="wind" then State.data.island.nodes[i].taken=false end end
    end
    if E.impact and E.time-E.impact.at>.55 then E.impact=nil end
    E.hurt,E.swing=max(0,E.hurt-dt),max(0,E.swing-dt)
    local p,d=E.player,State.data
    E.slow=max(0,E.slow-dt)
    if Map.profile then Atlas.tick(Map,data(),E,dt) end
    for _,c in ipairs(E.crabs) do
        if not c.dead and (c.stun or 0)<=0 then Wildlife.tick(Map,c,p,dt,move,E.damage) end
    end
    for _,site in ipairs(Map.sites) do
        if site.camp and data().camps[site.id] and Map.dist(p,site)<4 then
            d.wet=max(0,(d.wet or 0)-dt*14)
            d.temp=d.temp+(24-d.temp)*min(1,dt)
            break
        end
    end
end
function E.contact(n)
    E.player.face=math.atan(n.y-E.player.y,n.x-E.player.x)
    E.swing=.39
    E.impact={x=n.x,y=n.y,at=E.time,kind=n.kind}
end
function E.strike(skill)
    return Combat.attack(E,skill)
end
function E.dodge(mx,my)
    return Combat.dodge(E,mx,my)
end
function E.useCamp(n,action)
    if not n or n.kind~="camp" or not E.player or Map.dist(n,E.player)>2.6 then return false,"请走近营地" end
    local d=State.data
    local tag=Map.nodes[n.id].tag
    if not E.camp(n) then
        if action~="build" or not State.HasCost(E.cost) then return false,"需要木材×4、棕榈叶×2" end
        State.SpendCost(E.cost)
        data().camps[tag]=true
        State.Emit("palmNotice","帐篷搭好了，靠近篝火可烘干","build")
    elseif action=="cook" then
        if d.food>=99 and d.water>=99 then return false,"现在还不饿" end
        if not State.SpendCost({{"coconut",1},{"wood",1}}) then return false,"需要椰子和木材各一份" end
        d.food=min(100,d.food+42)
        d.water=min(100,d.water+18)
        d.sickTimer=0
        State.Emit("palmNotice","烤椰肉 · 饱腹 +42  水分 +18","heal")
    elseif action=="sleep" then
        if V.remaining(Map.id)<=1 then return false,"风暴将至，无法再过夜" end
        if d.food<=15 or d.water<=18 then return false,"先补充食物和水" end
        d.food,d.water=d.food-15,d.water-18
        d.hp,d.temp,d.wet,d.sickTimer=min(100,d.hp+48),24,0,0
        V.advance(Map.id,1)
        data().exposure=0
        DayNight.Update((1.09-d.dayNight.time)*Config.DayNight.cycleSec,true)
        for i in ipairs(E.crabs) do E.crabs[i]=Wildlife.spawn(Map,i,false) end
        State.Emit("palmNotice","天亮了 · 恢复生命和体温","heal")
    else return false,"营地已建成" end
    State.Emit("stats")
    State.Emit("palmSave")
    return true
end
function E.use(n,perform)
    local t=Map.nodes[n.id]
    if t.task then
        local ok,result,obj=Atlas.action(Map,data(),t,n,perform)
        if ok~=nil then return ok,result,obj end
    end
    if t.device then return V.device(Map,data(),n,t) end
    if n.kind=="seal" then
        data().seals[t.tag]=true
        n.taken=true
        State.AddXP(24)
        State.Emit("palmNotice",n.name.." · "..(E.seals()==2 and "北方神殿已解封" or "潮印 1/2"),"lighthouse")
    elseif n.kind=="spring" then
        State.data.water=100
        State.data.temp=24
        State.Emit("stats")
        State.Emit("palmNotice","饮用山泉 · 水分已满","splash")
    elseif n.kind=="camp" then
        return false,"camp"
    elseif n.kind=="vault" and E.seals()<2 then
        return false,"还缺"..(data().seals.wreck and "瞭望峰的涨潮印" or "沉船湾的落潮印")
    else
        local loot=t.loot
        local weapon=Arsenal.current()
        if (n.kind=="palm" or n.kind=="log") and weapon.kind=="axe" then
            loot={}
            local bonus=weapon.id=="lava" and 2 or 1
            local found=false
            for _,it in ipairs(t.loot) do
                if it[1]=="wood" then found=true;loot[#loot+1]={"wood",it[2]+bonus}
                else loot[#loot+1]=it end
            end
            if not found then loot[#loot+1]={"wood",bonus} end
        end
        if not State.CanStoreBatch(loot) then return false,"背包和暂存箱已满" end
        if t.box then
            local allowed,why=Atlas.openBox(Map,data(),t,n,E)
            if not allowed then
                if why then return false,why end
                return true,{},n
            end
        end
        if t.strongbox then data().reward=true end
        if t.task then data().steps[t.tag]=true end
        if n.kind=="vault" then data().vault=true end
        n.taken=true
        for _,it in ipairs(loot) do
            State.AddItem(it[1],it[2])
            if Config.Items[it[1]].relic then State.RecordRelic(it[1]) end
        end
        if n.kind=="vault" then
            for _,b in ipairs(Config.Builds) do
                if not State.data.blueprints[b.id] then State.data.blueprints[b.id]=true; break end
            end
            State.RecordStat("puzzle","palm",1)
        end
        State.AddXP(n.isChest and 35 or 12)
        State.RecordStat("gather",n.kind,1)
        if n.isChest or t.task or t.hall then State.Emit("palmSave") end
        return true,loot,n
    end
    State.Emit("palmSave")
    return true,{},n
end
return E
