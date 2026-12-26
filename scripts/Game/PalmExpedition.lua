local Map = require("Game/PalmMap")
local State = require("Game/State")
local Config = require("Game/Config")
local DayNight = require("Game/DayNight")
local E = { map=Map, crabs={}, cost={{"wood",4},{"leaf",2}} }
local min,max,sqrt,abs = math.min,math.max,math.sqrt,math.abs
local function data() return State.data.island.palm end

-- Resources reset with the original two-hour timer. Camps, discoveries and the
-- two seals survive that reset. Keep the saved positions separate from the map.
function E.ensure(isl,now)
    local b=isl.byId[Map.id]
    local old=b or (not next(isl.byId) and isl) or {}
    local reset=not old.resetAt or old.resetAt<=now
    if not b or reset or b.layout~=1 or not b.nodes or #b.nodes~=#Map.nodes then
        b={nodes={},landmarks={},layout=1,resetAt=reset and now+7200 or old.resetAt}
        for i,t in ipairs(Map.nodes) do
            local prev=not reset and old.nodes and old.nodes[i]
            b.nodes[i]={id=i,x=t.x,y=t.y,name=t.name,kind=t.kind,isChest=t.isChest,
                clueType=t.clueType,taken=prev and prev.taken==true or false}
        end
        isl.byId[Map.id]=b
    end
    isl.palm=isl.palm or {}
    local d=isl.palm
    d.camps=d.camps or {}
    d.seals=d.seals or {}
    d.seen=d.seen or {}
    d.defeated=d.defeated or {}
    -- The old captain's chest shared index 14, but had no seal puzzle.
    -- Only opening this vault can complete the new expedition.
    b.nodes[14].taken=d.vault==true
    if b.nodes~=isl.nodes then
        for i,t in ipairs(Map.nodes) do
            if t.kind=="seal" then b.nodes[i].taken=d.seals[t.tag]==true end
        end
    end
    isl.nodes,isl.landmarks,isl.resetAt=b.nodes,b.landmarks,b.resetAt
end
function E.enter(p,resume)
    local d=data()
    local pos=resume and d.position
    p.x,p.y=Map.pier.x,Map.pier.y
    if pos and type(pos.x)=="number" and type(pos.y)=="number" and Map.walkable(pos.x,pos.y,State.data.island.nodes) then
        p.x,p.y=pos.x,pos.y
    end
    d.position={x=p.x,y=p.y}
    E.player,E.crabs,E.time,E.swing,E.hurt,E.stride,E.moving=p,{},0,0,0,0,false
    E.goal,E.running,E.impact=nil,false,nil
    for i,a in ipairs(Map.crabs) do
        E.crabs[i]={x=a[1],y=a[2],id=i,hp=2,cd=.6,dead=d.defeated[tostring(i)]==State.data.dayNight.day}
    end
    d.seen.dock=true
end
function E.leave()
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
    if E.goal then return Map.sites[E.goal] end
    local d=data()
    if not d.approachedCamp and not d.seals.east and not d.seals.wreck then return Map.sites[2] end
    if not d.seals.wreck then return Map.sites[3] end
    if not d.seals.east then return Map.sites[6] end
    if not d.vault then return Map.sites[8] end
    return Map.sites[1]
end
function E.enemy()
    local best,dist=nil,2.85
    for _,c in ipairs(E.crabs) do
        if not c.dead then
            local k=Map.dist(E.player,c)
            if k<dist then best,dist=c,k end
        end
    end
    return best
end
function E.primary(n)
    if E.enemy() then return "fight","挥击","spear",E.swing<=0 end
    if not n then return "pace",E.running and "慢走" or "快跑","hiking_boot",false end
    if E.camp(n) then return "camp","营地","grill",true end
    local t=Map.nodes[n.id]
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
    local x,z=p.x,p.y
    if len>.06 then
        p.face=math.atan(my,mx)
        for _=1,n do move(p,mx*speed,my*speed) end
    end
    local travel=sqrt((x-p.x)^2+(z-p.y)^2)
    E.stride=E.stride+travel*2.5
    E.moving=travel>.001
    local d=data()
    d.position.x,d.position.y=p.x,p.y
    for i,v in ipairs(Map.sites) do
        if Map.dist(p,v)<5 then
            if v.id=="south" and Map.dist(p,v)<2.2 then d.approachedCamp=true end
            if not d.seen[v.id] then
                d.seen[v.id]=true
                State.Emit("palmNotice","发现 · "..v.name,"map")
            end
            if i==E.goal and Map.dist(p,v)<2.2 then E.goal=nil end
        end
    end
end
function E.update(dt)
    E.time=E.time+dt
    if E.impact and E.time-E.impact.at>.55 then E.impact=nil end
    E.hurt,E.swing=max(0,E.hurt-dt),max(0,E.swing-dt)
    local p,d=E.player,State.data
    for _,c in ipairs(E.crabs) do
        if not c.dead then
            local a=Map.crabs[c.id]
            local dist=Map.dist(c,p)
            c.cd=max(0,c.cd-dt)
            if c.wind then
                c.wind=c.wind-dt
                if c.wind<=0 then
                    c.wind,c.cd=nil,1.8
                    if dist<2.35 and E.hurt<=0 and not State.godMode and not d.dead then
                        d.hp=max(0,d.hp-11)
                        if d.hp==0 then d.dead=true; State.Emit("dead") end
                        E.hurt=.72
                        State.Emit("stats")
                        State.Emit("palmNotice","蟹钳击中 · 生命 -11","hit")
                    end
                end
            elseif dist<1.95 and c.cd<=0 then
                c.wind=.68
            else
                local chase=dist<7 and (p.x-a[1])^2+(p.y-a[2])^2<110
                local dx,dz=(chase and p.x or a[1])-c.x,(chase and p.y or a[2])-c.y
                local r=sqrt(dx*dx+dz*dz)
                if r>(chase and 1.28 or .25) then
                    c.face=math.atan(dx,dz)
                    move(c,dx*dt*2.15/r,dz*dt*2.15/r)
                end
            end
        end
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
function E.strike()
    local c=E.enemy()
    if not c or E.swing>0 then return false end
    E.contact(c)
    c.hp=c.hp-(State.Count("spear")>0 and 2 or 1)
    c.wind,c.cd=nil,1
    if c.hp<=0 then
        c.dead=true
        data().defeated[tostring(c.id)]=State.data.dayNight.day
        State.AddItem("coin",4)
        State.AddXP(8)
        State.Emit("palmNotice","击退岩蟹 · 金币 +4","coin")
    else
        State.Emit("palmNotice","再挥击一次！","hit")
    end
    return true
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
        if d.food<=15 or d.water<=18 then return false,"先补充食物和水" end
        d.food,d.water=d.food-15,d.water-18
        d.hp,d.temp,d.wet,d.sickTimer=min(100,d.hp+48),24,0,0
        DayNight.Update((1.09-d.dayNight.time)*Config.DayNight.cycleSec,true)
        for _,c in ipairs(E.crabs) do c.dead=false; c.hp=2 end
        State.Emit("palmNotice","天亮了 · 恢复生命和体温","heal")
    else return false,"营地已建成" end
    State.Emit("stats")
    State.Emit("palmSave")
    return true
end
function E.use(n)
    local t=Map.nodes[n.id]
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
        if not State.CanStoreBatch(t.loot) then return false,"背包和暂存箱已满" end
        if n.kind=="vault" then data().vault=true end
        n.taken=true
        for _,it in ipairs(t.loot) do State.AddItem(it[1],it[2]) end
        if n.kind=="vault" then
            for _,b in ipairs(Config.Builds) do
                if not State.data.blueprints[b.id] then State.data.blueprints[b.id]=true; break end
            end
            State.RecordStat("puzzle","palm",1)
        end
        State.AddXP(n.isChest and 35 or 12)
        State.RecordStat("gather",n.kind,1)
        if n.isChest then State.Emit("palmSave") end
        return true,t.loot,n
    end
    State.Emit("palmSave")
    return true,{},n
end
return E
