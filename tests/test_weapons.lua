-- Production input and combat logic; engine rendering covered by native validation.
package.path="scripts/?.lua;tests/?.lua;"..package.path
local stub=require("stubs/engine_stub")
local UI=require("stubs/ui_stub")
package.preload["urhox-libs/UI"]=function() return UI end
dofile("scripts/main.lua")
Start()
local S=require("Game/State")
local W=require("Game/World")
local I=require("Game/Island")
local B=require("Game/Build")
local E=require("Game/PalmExpedition")
local A=require("Game/Arsenal")
local D=require("Game/Combat")
local C=require("Game/Config")
local H=require("Game/Hud")
local Save=require("Game/Save")
local art=require("Game/UIKitManifest").images
local checks=0
local function check(ok,reason) assert(ok,reason);checks=checks+1 end
local function click(id)
    UI.Click(assert(UI.Find(function(w) return w.props.id==id end),id))
end
local function frames(n)
    for _=1,n do HandleUpdate("Update",stub.EventData(.05)) end
end
math.randomseed(712)
H.StartVoyage()
check(S.Deserialize({level=15,inv={spear=1,harpoon_steel=1}}),"legacy")
check(A.current().id=="harpoon_steel","legacy trident")
S.AddItem("harpoon_steel",-1);check(A.current().id=="spear","legacy spear")
S.AddItem("spear",-1);check(A.current().id=="axe","fallback")
check(#A.list==20 and #C.Builds==31,"catalog")
for _,id in ipairs({"wood","rope","metal","glass","plank","scrap","stone","leaf","obsidian","coral_alloy","steam_core","ice_crystal","sulfur","glow_kelp","deep_pearl"}) do S.AddItem(id,65,true) end
S.AddItem("coin",900,true)
for _,place in ipairs({{"armory",-1,1},{"smithy",1,1},{"arms_hall",1,-1},{"ammo_bench",-1,-1}}) do
    check(art["icon_"..place[1]],"ship art")
    check(B.Place(table.unpack(place)),place[1])
end
check(B.Place("chest",0,1) and B.Place("chest",0,-1),"materials storage")
local workshop,forge,rack,bench=B.GetFacility(-1,1),B.GetFacility(1,1),B.GetFacility(1,-1),B.GetFacility(-1,-1)
local mat=S.Count("metal")
check(not A.craft(workshop,A.byId.lava) and S.Count("metal")==mat,"no parts")
for id in pairs(A.sites) do
    S.AddItem(id,22,true)
    check(art["icon_"..C.Items[id].icon],"part art")
end
for _,w in ipairs(A.list) do
    check(art["icon_"..w.icon],"weapon art "..w.id)
    if w.cost then
        local key,qty=table.unpack(w.cost[1])
        local before=S.Count(key)
        check(A.craft(workshop,w),w.id)
        check(S.Count(key)==before-qty,"material cost")
        check(not A.craft(workshop,w) and S.Count(key)==before-qty,"no duplicate")
    end
end
check(not A.upgrade(workshop,A.byId.lava),"wrong station")
check(not A.inlay(forge,A.byId.lava,A.runes[2]),"early inlay")
for i=1,5 do check(A.upgrade(forge,A.byId.lava),"upgrade") end
check(A.grade(A.byId.lava)==5 and not A.upgrade(forge,A.byId.lava),"cap")
local gems=S.Count("frost_part")
check(A.inlay(forge,A.byId.lava,A.runes[2]),"ice")
check(not A.inlay(forge,A.byId.lava,A.runes[2]) and S.Count("frost_part")==gems-1,"same rune")
for i=1,3 do check(A.pin(rack,A.list[i]),"display") end
check(not A.pin(rack,A.byId.lava),"rack capacity")
for _,r in ipairs(A.ammo) do
    check(art["icon_arm_"..r.id],"ammo icon")
    check(A.load(bench,r) and A.data().ammo[r.id]==r.n,"ammo craft")
end
check(A.equip(A.byId.lava,1) and A.equip(A.byId.bow,2),"two slots")
check(A.switch() and A.current().id=="lava","switch")
check(Save.SaveLocal() and S.Deserialize(Save.PeekLocal()),"restore")
check(A.current().id=="lava" and A.data().runes.lava=="ice" and #A.data().pins==3,"gear saved")
check(not A.upgrade(forge,A.byId.lava),"stale station")
W.EnterIsland("near_1")
local p=I.player
local function setup(id,x,y)
    local d=A.data()
    d.slots={id,"axe"};d.active=1;d.manual=true
    p.x,p.y,p.face=0,-65,math.pi/2
    D.enter(E)
    for _,v in ipairs(E.crabs) do v.dead=true end
    local c=E.crabs[1]
    c.x,c.y,c.dead,c.hp,c.maxHp,c.cd= x or 0,y or -63,false,500,500,100
    c.dotTime,c.stun,c.wind,c.dash,c.broken=nil,0,nil,nil,nil
    return c
end
for _,w in ipairs(A.list) do
    local c=setup(w.id)
    local b=E.combat
    local mag=A.magazine(w)
    local left=mag and A.data().ammo[mag]
    check(E.strike(true),"skill "..w.id)
    check(not E.strike(true) and b.skill>0,"skill cooldown")
    if mag then check(A.data().ammo[mag]==left-1,"per-shot consumption") end
    if w.ranged then
        check(c.hp==500 and #b.shots>0,"in flight")
        for i=1,10 do D.tick(E,.025) end
    end
    check(c.hp<500,"hit "..w.id)
    A.switch()
    check(not E.strike(true),"swap cooldown")
end
local c=setup("bow")
A.data().ammo.arrow=0;A.data().ammo.fire=0
check(not E.strike() and #E.combat.shots==0,"empty")
A.data().ammo.fire=1
check(A.magazine(A.current())=="fire" and E.strike(),"fallback ammo")
D.tick(E,.13)
check(c.dotTime,"fire arrow ignites")
c=setup("ghost")
S.data.hp=45;E.strike()
check(S.data.hp>45,"drain")
c=setup("venom")
E.strike()
local hp=c.hp
D.tick(E,.6)
check(c.hp<hp,"poison tick")
c=setup("lava")
check(E.strike() and c.dotTime and c.stun>0,"natural and inlaid")
c=setup("maul")
E.strike(true)
check(c.broken and c.stun>=2,"armor break")
D.tick(E,.86)
local remaining=c.stun
check(E.strike() and c.stun>=remaining,"normal hit cannot truncate stun")
c=setup("venom")
check(E.strike(true) and E.combat.flurry,"begin flurry")
local first=c.hp
for i=1,4 do E.time=E.time+.05;D.tick(E,.05) end
check(not E.combat.flurry and c.hp<first-25,"delayed flurry and critical hit")
c=setup("shotgun")
check(E.strike(),"shotgun trigger")
D.tick(E,.12)
check(#E.combat.numbers==1 and E.combat.numbers[1].n>=42,"pellet damage grouped")
c=setup("spear")
local c2=E.crabs[2]
c2.x,c2.y,c2.dead,c2.hp=0,-62,false,100
E.strike()
check(c2.hp<100,"pierce")
c=setup("whip")
c2.x,c2.y,c2.dead,c2.hp=1,-63,false,100
E.strike()
check(c2.hp<100,"chain")
c=setup("bow")
local tree=E.map.nodes[1]
p.x,p.y=tree.x-1.4,tree.y
c.x,c.y=tree.x+1.4,tree.y
check(not E.enemy(),"blocked aim")
c=setup("axe")
p.x,p.y=0,-71
local old=S.data.hp
check(E.dodge(0,-1) and not E.dodge(0,1),"roll gate")
E.damage(20,"test")
check(S.data.hp==old,"invulnerable")
for i=1,8 do E.walk(p,.05,0,-1);D.tick(E,.05) end
check(p.y>=-72.7 and E.map.walkable(p.x,p.y),"no crossing coast")
E.hurt=0;E.damage(10,"test")
check(S.data.hp==old-10,"end roll")
c=setup("axe")
frames(1)
c.x,c.y=p.x,p.y+1.55
c.stun=10
local attack=assert(UI.Find(function(v)return v.props.id=="attackHold" end))
attack.props.onPointerDown({pointerId=2})
local hp1=c.hp
attack.props.onPointerUp({pointerId=1})
frames(11)
check(c.hp<hp1,"multitouch hold")
attack.props.onPointerUp({pointerId=2})
hp1=c.hp;frames(12)
check(c.hp==hp1,"release")
attack.props.onPointerDown({pointerId=3})
click("fight_kit")
check(H.IsBlocking(),"kit opens")
hp1=c.hp;frames(12)
H.ClosePopup();frames(10)
check(c.hp==hp1,"modal cancels hold")
c=setup("axe")
c.elite=true;c.hp=1
local n=S.Count("claw_part")
check(E.strike() and c.dead and S.Count("claw_part")==n+2,"elite reward")
check(not E.strike() and S.Count("claw_part")==n+2,"no duplicate")
check(S.Deserialize(Save.PeekLocal()) and E.crabs[1].dead and A.data().learned.claw_part,"kill persisted")
W.LeaveIsland()
local tool=B.GetFacility(-1,1)
W.SetView(0,0,390,844)
H.HandleWorldTap(W.ToUI(W.raft.x-1.1,W.raft.y+1.1))
check(H.ArmsUI.mode=="armory" and H.IsBlocking(),"station tap")
click("armsammo_bench")
click("armsItem4")
check(H.ArmsUI.ammoIndex==4,"ammo tab")
click("armsAux");check(A.data().special.round,"ammo preference")
H.ClosePopup()
print("WEAPONS PASS",checks,"checks",#A.list,"weapons")
