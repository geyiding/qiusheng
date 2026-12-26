package.path="scripts/?.lua;tests/?.lua;"..package.path
local stub=require("stubs/engine_stub")
local UI=require("stubs/ui_stub")
package.preload["urhox-libs/UI"]=function() return UI end
dofile("scripts/main.lua")
Start()
local S=require("Game/State")
local W=require("Game/World")
local E=require("Game/PalmExpedition")
local I=require("Game/Island")
local A=require("Game/Encounters")
local V=require("Game/Vintage")
local B=require("Game/Build")
local H=require("Game/Hud")
local Save=require("Game/Save")
local C=require("Game/Config")
local UIShop=require("Game/VintageUI")
local X=require("Game/Exhibits")
math.randomseed(2077)
H.StartVoyage()
S.data.level=15
S.data.quest=16
local function restore()
    assert(Save.SaveLocal())
    assert(S.Deserialize(Save.PeekLocal()))
end
local function click(id)
    UI.TapScene(UIShop,id)
end
local function near(o)
    I.player.x,I.player.y=o.x,o.y-1
    E.walk(I.player,.05,0,0)
end
local m=E.map
local r=W.raft
local center={x=0,y=-83.4}
local function begin(k)
    W.Init()
    r.x,r.y,r.vx,r.vy=0,-93,0,0
    assert(A.beginSea(W,k,center))
end
for k=1,3 do
    begin(k)
    local e=A.sea()
    local left=e.left
    A.tickSea(W,4,true)
    assert(e.left==left)
    A.tickSea(W,.05,false)
    if k==3 then
        e.time=(math.pi/2-1)/2.28
        assert(not A.cut(W) and e.step==1)
    end
    for i=1,1600 do
        if not A.sea() then break end
        local goal=A.target(e,r)
        local x,z=goal.x-r.x,goal.y-r.y
        local length=math.max(1,math.sqrt(x*x+z*z))
        W.Update(.05,x/length,z/length,true)
        if k==3 and select(4,A.seaAction(W)) then
            assert(A.cut(W));assert(not A.cut(W))
        end
        if i==19 then
            restore()
            e=assert(A.sea())
            assert(e.kind==k)
        end
    end
    assert(not A.sea() and V.data().herbs[k]==2,"sea failed "..k)
    assert(S.Count(V.flavors[k].gift)==1)
    H.CloseCardReveal()
    print("sea",k,"won")
end
begin(1);A.tickSea(W,86,false);assert(not A.sea() and V.data().herbs[1]==2)
begin(2);A.skip();assert(not A.sea() and V.data().herbs[2]==2)
S.data.level=15
W.EnterIsland("near_1")
local e=A.arrive(m,false,4)
for i=1,3 do
    near(e.points[i])
    assert(A.interact(m,I.player))
    A.tickLand(m,I.player,.5)
    assert(e.step==i)
    if i==1 then
        restore();e=A.land(m)
        assert(e.orbit)
    end
    for j=1,130 do
        local tgt=A.pollen(e)
        local dx,dz=tgt.x-I.player.x,tgt.y-I.player.y
        E.walk(I.player,.045,dx,dz)
        A.tickLand(m,I.player,.045)
        if e.step~=i then break end
    end
    assert(e.step==i+1)
end
assert(e.done and V.data().herbs[4]==2)
H.CloseCardReveal()
e=A.arrive(m,false,5)
near(e.points[1])
assert(A.interact(m,I.player))
e.time=e.time+6
near(e.points[e.code[1]%3+1])
assert(not A.interact(m,I.player) and e.step==1)
for j=1,4 do
    e.time=e.time+1
    near(e.points[e.code[j]])
    assert(A.interact(m,I.player))
end
assert(e.done and V.data().herbs[5]==2)
H.CloseCardReveal()
e=A.arrive(m,false,6)
near(e.points[1]);assert(A.interact(m,I.player))
I.player.x=I.player.x+12
A.tickLand(m,I.player,.05)
assert(e.lost and not e.done)
near(e.points[1])
local a={x=I.player.x,y=I.player.y}
for j=1,250 do
    I.player.x,I.player.y=a.x+(e.home.x-a.x)*j/250,a.y+(e.home.y-a.y)*j/250
    A.tickLand(m,I.player,.05)
end
assert(e.done and V.data().herbs[6]==2)
assert(not A.interact(m,I.player))
H.CloseCardReveal()
W.LeaveIsland()
W.EnterIsland("near_1")
assert(A.land(m).done)
W.LeaveIsland()
-- Ensure every biome can place all event anchors on navigable land.
require("Game/Voyage").log().done={wind=true,reef=true}
require("Game/Voyage").sync()
local checked=0
for _,o in ipairs(C.World.islands) do
    W.EnterIsland(o.id)
    for i=4,6 do
        local scene=assert(A.arrive(m,false,i),o.id)
        for _,obj in ipairs(scene.points) do assert(m.walkable(obj.x,obj.y),o.id) end
        checked=checked+1
    end
    W.LeaveIsland()
end
assert(checked==36)
print("land",checked,"layouts")
for _,id in ipairs({"wood","clay","plank","metal","glass","leaf","berry","watermelon","honey","strawberry","frost_berry","coconut","cup_freshwater"}) do S.AddItem(id,40,true) end
assert(B.Place("brewery",-1,1))
assert(B.Place("botany",1,-1))
assert(B.Place("cellar",1,1))
local f=B.GetFacility(-1,1)
local g=B.GetFacility(1,-1)
local h=B.GetFacility(1,1)
assert(V.grow(g,1));assert(not B.Demolish(1,-1))
assert(V.grow(g,1) and not V.grow(g,1))
g.damaged=true
V.update(100);assert(g.job.left>0)
g.damaged=false
V.update(100);assert(V.grow(g,1) and V.data().herbs[1]==5)
local function align(q,hit)
    for j=1,140 do
        q.t=q.t+.02
        local x,c,w=V.dial(q)
        if q.t>=.34 and (math.abs(x-c)<=w)==hit then return end
    end
    error("no timing window")
end
for i=1,6 do
    local glass=S.Count("glass")
    assert(V.start(f,i) and not V.start(f,i) and not V.press(f))
    assert(S.Count("glass")==glass-1 and not B.Demolish(-1,1))
    for step=1,3 do
        align(f.job,i~=2)
        assert(V.press(f))
        assert(not V.press(f))
    end
    assert(not V.bottle(f))
    if i==1 then
        restore()
        f=B.GetFacility(-1,1);h=B.GetFacility(1,1)
        assert(f.job.hits==3)
        W.EnterIsland("wind")
        assert(V.rank(f.job)==4)
        near(m.sites[2])
        W.LeaveIsland()
    end
    V.update(46)
    local ok,_,lot=V.bottle(f)
    assert(ok and lot.rank==(i==1 and 5 or i==2 and 1 or 4))
    assert(not V.bottle(f))
    if i<=3 then assert(V.pin(h,lot.id) and not V.sell(h,lot.id)) end
end
assert(V.show(h,1));assert(not V.show(h,1))
local d=V.data()
local function arrange(suite)
    while #d.pins>0 do assert(V.pin(h,d.pins[1])) end
    for j=2,4 do assert(V.pin(h,V.suites[suite][j])) end
end
for i=2,4 do
    arrange(i)
    local coin=S.Count("coin")
    assert(V.show(h,i) and S.Count("coin")==coin+120)
    assert(not V.show(h,i))
end
arrange(1)
local price=V.price(d.lots[6])
V.update(61)
assert(V.price(d.lots[6])>price)
assert(V.sell(h,6) and not V.sell(h,6))
assert(d.record["6"]==4)
restore()
assert(#V.data().lots==5 and #V.data().pins==3 and V.data().awards["海上奇缘"])
H.ClosePopup()
W.SetView(0,0,390,844)
local x,y=B.GridToLocal(-1,1)
H.HandleWorldTap(W.ToUI(W.raft.x+x,W.raft.y+y))
assert(UIShop.f and UIShop.f.id=="brewery")
click("recipes");click("vtItem1");click("vtMain")
assert(UIShop.f.job)
local job=UIShop.f.job
click("recipes");click("vtItem2");assert(UIShop.kind==1 and job==UIShop.f.job)
click("back")
for step=1,3 do
    UIShop.update(.4)
    align(job,true)
    click("vtMain")
    assert(job.hits==step)
end
assert(job.left==45)
click("travel");click("vtcellar");assert(UIShop.f.id=="cellar")
click("pin2");assert(UIShop.lotId==2)
click("vtNext");click("vtNext");assert(UIShop.lotId==4)
click("vtAlt");assert(UIShop.page=="sell")
click("back");assert(V.lot(4))
click("vtAlt");click("sell");assert(not V.lot(4))
click("exhibition");click("vtNextSet");assert(UIShop.suite==2)
click("back")
click("travel");click("vtbotany");assert(UIShop.f.id=="botany")
click("vtItem1");click("vtMain");assert(UIShop.f.job)
UIShop.update(.3);click("vtAlt");assert(UIShop.f.job.fed)
local before=V.data().herbs[1]
UIShop.update(96);click("vtMain")
assert(not UIShop.f.job and V.data().herbs[1]==before+3)
click("close")
assert(not H.IsBlocking())
-- Full backpack and overflow: preserve every rescue reward. A pending
-- delivery must not mark subsequent successful deliveries as held.
S.Reset();H.StartVoyage();S.data.level=15
S.data.inv={wood=9999}
for j=1,C.Survival.overflowCap do S.data.overflow[j]={id="test"..j,n=1} end
begin(3)
local e=A.sea()
for i=1,3 do
    local knot=A.target(e,r)
    r.x,r.y=knot.x,knot.y
    e.cool=0
    for j=1,160 do
        e.time=e.time+.02
        if select(4,A.seaAction(W)) then break end
    end
    assert(A.cut(W))
end
assert(S.Count("whale_oil")==1 and S.Count("ambergris")==1)
assert(V.data().species["3"].held==1 and not V.claim(3))
local deferred=true
S.On("fieldWin",function(_,_,held) deferred=held end)
S.data.inv.wood=1
V.award(3,"远海")
assert(not deferred and V.claim(3) and S.Count("fish_lantern")==2)
assert(not V.claim(3))
-- Check natural nonrepeating selection and the clock while paused.
local found={}
r.x,r.y,r.speed=0,-100,2
for i=1,3 do
    V.data().seaWait=.01
    A.tickSea(W,.05,false)
    local sea=assert(A.sea())
    assert(not found[sea.kind]);found[sea.kind]=true
    local previous=sea.left
    W.Update(.05,0,0,false)
    assert(sea.left==previous)
    A.skip()
end
-- Capacity is shared across the ship, including when a second workshop
-- finishes a job after the final space is occupied.
for _,id in ipairs({"plank","metal","glass","berry"}) do S.AddItem(id,30,true) end
assert(B.Place("brewery",-1,1) and B.Place("brewery",1,1))
local brew=assert(B.GetFacility(-1,1))
local other=B.GetFacility(1,1)
assert(V.start(other,3))
for j=1,3 do align(other.job,true);assert(V.press(other)) end
V.update(46)
local stock=V.data()
for i=1,24 do stock.lots[i]={id=i,rank=1,kind=1,day=1,age=0,origin="test"} end
local count=stock.herbs[3]
assert(not V.start(brew,3) and count==stock.herbs[3])
assert(not V.bottle(other) and other.job and #stock.lots==24)
print("FIELD PASS - sailing, puzzles, seeds, inventory, quality, aging, four exhibitions and saves")
