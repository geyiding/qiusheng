package.path="scripts/?.lua;tests/?.lua;"..package.path
local stub=require("stubs/engine_stub")
package.preload["urhox-libs/UI"]=function() return require("stubs/ui_stub") end
dofile("scripts/main.lua")
Start()
local W=require("Game/World")
local S=require("Game/State")
local I=require("Game/Island")
local E=require("Game/PalmExpedition")
local V=E.voyage
local M=E.map
local C=require("Game/Config")
local Save=require("Game/Save")
require("Game/Hud").StartVoyage()
S.data.level=2
local p=I.player
local function route(x,z)
    local function key(u,v) return math.floor(u*2+.5)*1024+math.floor(v*2+.5) end
    local function pos(k) local i=math.floor(k/1024+.5);return i/2,(k-i*1024)/2 end
    local start=key(p.x,p.y)
    local q,prev,h={start},{[start]=start},1
    local goal
    while h<=#q do
        local k=q[h];h=h+1
        local u,v=pos(k)
        if (u-x)^2+(v-z)^2<2.2 then goal=k;break end
        for _,a in ipairs({k+1,k-1,k+1024,k-1024,k+1025,k-1025,k+1023,k-1023}) do
            if not prev[a] then
                local b,c=pos(a)
                if M.walkable(b,c) and M.walkable((b+u)/2,(c+v)/2) then
                    q[#q+1]=a;prev[a]=k
                end
            end
        end
    end
    assert(goal,"no route")
    local path={}
    while goal~=start do path[#path+1]=goal;goal=prev[goal] end
    E.running=true
    for i=#path,1,-1 do
        local a,b=pos(path[i])
        for step=1,18 do
            local dx,dz=a-p.x,b-p.y
            if dx*dx+dz*dz<.00001 then break end
            local dt=math.min(.05,math.sqrt(dx*dx+dz*dz)/8.4)
            W.Update(dt,dx/(8.4*dt),dz/(8.4*dt),true)
            I.Update(dt)
            if E.enemy() then E.strike() end
            assert(step<18,"blocked")
        end
    end
end
local function go(i)
    local o=M.sites[i]
    route(o.x,o.y)
    local n=assert(I.NearestNode())
    assert(M.nodes[n.id].tag==o.id,n.name)
end
local measured={}
local function measure()
    if measured[M.id] then return end
    measured[M.id]=true
    local q,seen,h={-136},{[-136]=true},1
    while h<=#q do
        local k=q[h]; h=h+1
        for _,a in ipairs({k-1,k+1,k-1024,k+1024}) do
            if seen[a]==nil then
                local i=math.floor(a/1024+.5)
                seen[a]=M.walkable(i/2,(a-i*1024)/2)
                if seen[a] then q[#q+1]=a end
            end
        end
    end
    print("connected m2",M.id,#q*.25)
    assert(#q*.25>572*20)
    for _,o in ipairs(M.nodes) do
        local ok=false
        for dx=-3,3 do for dz=-3,3 do
            local i,j=math.floor(o.x*2+.5)+dx,math.floor(o.y*2+.5)+dz
            if seen[i*1024+j] and (o.x-i/2)^2+(o.y-j/2)^2<2.2^2 then ok=true end
        end end
        assert(ok,o.name)
    end
end
local function enter(id)
    local o=V[id]
    W.raft.x,W.raft.y=o.x,o.y-14
    assert(W.GetInteractAction()=="island",id)
    W.EnterIsland(id)
    assert(W.OnPalm() and M.id==id and I.NearDock())
    print(id,#M.nodes,#M.blocks)
    measure()
end
assert(#C.World.islands==11 and W.EnterIsland("cache")==false)
enter("wind")
go(3);assert(I.GatherNearest())
I.Update(13)
assert(not E.data().flame and not S.data.island.nodes[6].taken)
assert(I.GatherNearest())
go(4);assert(I.GatherNearest())
go(5);assert(I.GatherNearest())
assert(V.log().done.wind and not V.unlocked())
W.LeaveIsland()
enter("reef")
for i=3,5 do
    go(i)
    local tag=M.sites[i].id
    local d=E.data()
    for j=1,190 do if not V.low(d,tag) then break end;I.Update(.1) end
    assert(not I.GatherNearest())
    for j=1,190 do if V.low(d,tag) then break end;I.Update(.1) end
    assert(I.GatherNearest())
end
W.LeaveIsland()
assert(V.unlocked() and #C.World.islands==12 and S.Count("chart_piece")==2)
enter("cache")
go(3);assert(I.GatherNearest())
assert(Save.SaveLocal() and S.Deserialize(Save.PeekLocal()))
assert(M.id=="cache" and W.OnPalm() and not E.canDig())
local b=E.data().bearing
route(b.x,b.y)
assert(E.canDig())
local before=S.Count("steam_core")
stub.keysPress[KEY_SPACE]=true
HandleUpdate("Update",stub.EventData(.016))
assert(V.log().done.cache and not E.canDig() and S.Count("steam_core")==before+2)
V.complete("cache")
assert(S.Count("steam_core")==before+2)
V.log().stays.cache=1.99999
W.Update(.05,0,0,true)
assert(W.mode=="ocean" and W.EnterIsland("cache")==false)
enter("reef")
assert(V.log().closed=="cache")
route(-3,-48)
assert(not V.log().closed and V.remaining("cache")==2)
W.LeaveIsland()
enter("cache")
assert(V.log().done.cache)
W.LeaveIsland()
local alloy=S.Count("coral_alloy")
for step,id in ipairs({"near_1","wind","reef","cache"}) do
    assert(V.next().id==id)
    W.EnterIsland(id)
    local o=assert(V.station(M))
    route(o.x,o.y)
    for i=1,66 do W.Update(.05,0,0,true);I.Update(.05) end
    assert(V.log().survey==step)
    W.LeaveIsland()
end
assert(S.Count("coral_alloy")==alloy+2)
assert(V.next().id=="calm_lighthouse")
V.log().survey=12
W.EnterIsland("near_1")
assert(V.station(M).id~="spring")
W.LeaveIsland()
S.Reset(); W.Init()
assert(#C.World.islands==11 and not V.unlocked())
local Hud=require("Game/Hud")
local grade=require("Game/FindFX").grade
assert(grade({{"wood",1}}, {})==1 and grade({{"ice_crystal",1}}, {})==2)
for i=2,9 do
    local o=C.World.islands[i]
    S.Reset()
    Hud.StartVoyage()
    S.data.level=15
    W.raft.x,W.raft.y=o.x,o.y-14
    W.EnterIsland(o.id)
    assert(W.OnPalm() and M.profile and M.id==o.id)
    measure()
    assert(#I.GetLandmarks()>0)
    for _,n in ipairs(M.nodes) do
        for _,it in ipairs(n.loot or {}) do assert(C.Items[it[1]],it[1]) end
    end
    local last=#M.sites
    go(last)
    assert(not I.GatherNearest(),"locked "..o.id)
    if o.id=="near_2" then
        for j=3,4 do
            local n=M.nodes[j];route(n.x,n.y)
            assert(I.GatherNode(S.data.island.nodes[j]))
        end
    end
    for i=3,last-1 do
        go(i)
        local ok,why=I.GatherNearest()
        assert(ok,o.id.." - "..tostring(why))
        Hud.ClosePopup()
        if i==3 then
            assert(Save.SaveLocal() and S.Deserialize(Save.PeekLocal()))
            assert(M.id==o.id and E.data().steps[M.sites[i].id])
        end
    end
    go(last)
    local n=I.NearestNode()
    assert(grade(M.nodes[n.id].loot,M.nodes[n.id])==3)
    local ok,why=I.GatherNearest()
    assert(ok,o.id.." treasure "..tostring(why))
    assert(E.data().reward and n.taken and not I.GatherNode(n))
    W.LeaveIsland()
    S.data.island.byId[o.id].resetAt=0
    W.EnterIsland(o.id)
    assert(S.data.island.nodes[n.id].taken)
    print("completed",o.id,#M.nodes,E.crabs[1].kind)
    W.LeaveIsland()
end
print("VOYAGE PASS")
