package.path="scripts/?.lua;tests/?.lua;"..package.path
local stub=require("stubs/engine_stub")
local UI=require("stubs/ui_stub")
package.preload["urhox-libs/UI"]=function() return UI end
dofile("scripts/main.lua")
Start()
local S=require("Game/State")
local B=require("Game/Build")
local F=require("Game/Facilities")
local W=require("Game/World")
local I=require("Game/Island")
local E=require("Game/PalmExpedition")
local X=require("Game/Exhibits")
local G=require("Game/ExhibitUI")
local H=require("Game/Hud")
local C=require("Game/Config")
local Save=require("Game/Save")
local function click(id)
    UI.TapScene(G,id)
end
local function grant(id,n) S.AddItem(id,n,true) end
local function pass() G.update(.3) end
H.StartVoyage()
assert(#C.Builds==31)
assert(S.Deserialize({level=15,blueprints={chest=true}}))
assert(S.data.blueprints.aquarium and S.data.blueprints.museum)
for _,id in ipairs({"glass","metal","plank","wood"}) do grant(id,30) end
assert(not B.CanPlace("aquarium",-1,1) and not B.CanPlace("museum",1,1))
for _,id in ipairs({"reef","near_2","glacier_1","calm_lighthouse","wind","storm_1"}) do
    W.EnterIsland(id)
    local t=assert(E.map.find)
    local n=S.data.island.nodes[t.id]
    local old=S.Count(t.hall)
    assert(not I.GatherNode(n))
    E.goal="hall"
    assert(E.target()==t)
    local free=false
    for j=1,16 do
        local a=j*math.pi/8
        local x,y=n.x+math.cos(a)*1.8,n.y+math.sin(a)*1.8
        if E.map.walkable(x,y) then I.player.x,I.player.y=x,y;free=true;break end
    end
    assert(free and I.GatherNode(n))
    assert(S.Count(t.hall)==old+1 and not I.GatherNode(n))
    assert(E.target()~=t)
    W.LeaveIsland()
    W.EnterIsland(id)
    assert(S.data.island.nodes[t.id].taken)
    W.LeaveIsland()
end
assert(S.Count("reef_gem")==3 and S.Count("anchor_medal")==3)
assert(B.Place("aquarium",-1,1) and B.Place("museum",1,1))
assert(S.Count("reef_gem")==1 and S.Count("anchor_medal")==1)
local a,m=B.GetFacility(-1,1),B.GetFacility(1,1)
local function tap(f)
    W.SetView(0,0,390,844)
    local u,v=B.GridToLocal(f.gx,f.gy)
    require("Game/WorldRender").onTap(W.ToUI(W.raft.x+u,W.raft.y+v))
    assert(H.IsBlocking() and G.f==f)
end
grant("berry",4)
for _,pool in pairs(X.catalog) do for _,entry in ipairs(pool) do grant(entry.id,1) end end
tap(a)
local fish=S.Count("fish_sardine")
click("stock");click("hallItem1");click("hallTransfer")
click("catalog");click("hallTransfer");click("back")
assert(#a.exhibits==1 and S.Count("fish_sardine")==fish-1)
assert(not B.Demolish(-1,1))
pass();click("stock");click("hallItem2");click("hallTransfer")
pass();click("stock");click("hallItem3");click("hallTransfer")
assert(select(2,X.theme(a))==3)
pass();click("hallFeed");assert(a.feedTime==120 and S.Count("berry")==3)
assert(not X.feed(a))
pass();local prev=S.Count("coin")
click("hallOpen");assert(S.Count("coin")>prev+60 and not X.open(a))
click("catalog");click("hallNext");assert(G.index==6)
click("hallPrev");assert(G.index==1)
click("hallSwitch");assert(G.f==m)
for j=1,3 do pass();click("stock");click("hallItem"..j);click("hallTransfer") end
click("left");assert(G.focus==2)
click("inspect");assert(G.inspect=="relic_sextant")
click("back");assert(not G.inspect)
assert(#m.exhibits==3 and not X.transfer(m,C.RelicPool[4].id))
pass();click("hallOpen")
assert(X.init(m).awards["领航者"] and not X.open(m))
click("hallTheme");assert(m.theme==2)
H.ClosePopup()
assert(not H.IsBlocking() and not G.f)
assert(Save.SaveLocal() and S.Deserialize(Save.PeekLocal()))
a,m=B.GetFacility(-1,1),B.GetFacility(1,1)
assert(#a.exhibits==3 and #m.exhibits==3 and not X.open(a) and m.theme==2)
a.damaged=true
assert(not X.transfer(a,"fish_sardine"))
F.Update(60)
assert(a.feedTime==120)
assert(B.RepairFacility(a))
F.Update(120)
assert(X.feed(a) and X.init(a).seen.fish_sardine==2)
S.data.dayNight.day=S.data.dayNight.day+1
assert(X.open(a) and not X.open(a))
local id=a.exhibits[1].id
local inv,overflow=S.data.inv,S.data.overflow
S.data.inv={wood=9999}; S.data.overflow={}
for j=1,C.Survival.overflowCap do S.data.overflow[j]={id="blocked"..j,n=1} end
assert(not X.transfer(a,id) and #a.exhibits==3)
S.data.inv,S.data.overflow=inv,overflow
while #a.exhibits>0 do assert(X.transfer(a,a.exhibits[1].id)) end
assert(B.Demolish(-1,1))
assert(not X.transfer(a,"fish_sardine"))
S.Reset(); H.StartVoyage()
S.data.level=15
for _,id in ipairs({"potato","sand","wood","scrap","leaf","seed_tomato","fish_tuna"}) do grant(id,30) end
local function facility(id,x)
    local f={gx=x,gy=0,deck=1,id=id,state="idle",timer=0}
    S.data.raft.facilities[B.Key(x,0)]=f
    return f
end
local coop,bee,crop=facility("coop",-1),facility("beehive",0),facility("planter",1)
F.Update(150)
assert(coop.outputCount==1 and bee.outputCount==1)
assert(F.Collect(coop) and F.Collect(bee))
assert(F.Plant(crop,"seed_tomato"))
assert(F.Tend(coop) and S.Count("potato")==29 and not F.Tend(coop))
assert(F.Tend(bee) and not F.Tend(bee) and crop.pollinated)
F.RipenInstant(crop)
local ok,kind,qty=F.Harvest(crop)
assert(ok and kind=="tomato" and qty>=4 and not crop.pollinated and crop.state=="growing")
F.Update(150); assert(coop.outputCount==2 and bee.outputCount==1)
local net=facility("net",2)
F.Update(15);F.ChangeNet(net);assert(net.timer==22.5)
local wood=S.Count("wood")
F.Update(22.5);assert(S.Count("wood")==wood+1)
local melt=facility("smelter",3)
local loom=facility("loom",4)
melt.batch=5;loom.batch=3
assert(F.StartSmelter(melt,"glass") and F.StartLoom(loom))
assert(S.Count("sand")==10 and S.Count("leaf")==18)
assert(not F.StartLoom(loom))
F.Update(24);assert(loom.state=="ready" and melt.state=="working")
assert(F.Collect(loom) and S.Count("cloth")==3)
F.Update(46);assert(melt.state=="ready")
S.data.inv={wood=9999}
for j=1,12 do S.data.overflow[j]={id="full"..j,n=1} end
assert(not F.Collect(melt) and melt.outputCount==5 and melt.state=="ready")
local okRemove,reason=B.Demolish(3,0)
assert(not okRemove and reason=="busy" and B.GetFacility(3,0)==melt)
local okRefund,why=B.Demolish(4,0)
assert(not okRefund and why=="full" and B.GetFacility(4,0)==loom)
S.data.inv={wood=3,fish_tuna=2}
assert(F.Collect(melt) and S.Count("glass")==5)
local grill=facility("grill",5)
assert(not F.StartGrill(grill,"wood") and F.StartGrill(grill,"fish_tuna"))
print("EXHIBITS PASS - 6 islands, 2 halls, storage, tickets, touch, care, pollination, filters, batches, full bag")
