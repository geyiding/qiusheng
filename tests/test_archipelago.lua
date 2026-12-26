-- Interaction and save boundaries for the twelve-island expansion.
package.path="scripts/?.lua;tests/?.lua;"..package.path
local stub=require("stubs/engine_stub")
local UI=require("stubs/ui_stub")
package.preload["urhox-libs/UI"]=function() return UI end
dofile("scripts/main.lua")
Start()
local Hud=require("Game/Hud")
local S=require("Game/State")
local I=require("Game/Island")
local E=require("Game/PalmExpedition")
local W=require("Game/World")
local M=E.map
local Save=require("Game/Save")
local function start(id)
    S.Reset()
    Hud.StartVoyage()
    W.EnterIsland(id)
    assert(W.OnPalm())
end
local function near(test)
    for i,t in ipairs(M.nodes) do
        if test(t) then
            local n=S.data.island.nodes[i]
            I.player.x,I.player.y=n.x,n.y-1.2
            return n
        end
    end
    error("Missing node "..M.id)
end
local function regular(t) return t.box and not t.strongbox end
local function final(t) return t.strongbox end
local function press(k)
    stub.keysPress[k]=true
    HandleUpdate("Update",stub.EventData(1/60))
end
start("deep_bazaar")
local safe=near(final)
assert(select(2,W.GetPrimaryAction())=="解封")
assert(not I.GatherNode(safe))
local bank=near(regular)
assert(not I.GatherNode(bank) and not bank.taken)
S.AddItem("coin",10)
assert(I.GatherNode(bank) and S.Count("coin")==14)
assert(not I.GatherNode(bank) and S.Count("coin")==14)
local other=near(function(t) return regular(t) and t.id~=bank.id end)
S.data.inv={coin=10,stone=9999}
for i=1,12 do S.data.overflow[i]={id="blocked"..i,n=1} end
assert(not I.GatherNode(other) and S.Count("coin")==10 and not other.taken)
start("glacier_1")
local ice=near(regular)
assert(I.GatherNode(ice) and ice.hits==1 and not ice.taken)
assert(not I.GatherNode(ice))
I.Update(.45)
assert(I.GatherNode(ice) and ice.hits==2 and not ice.taken)
I.Update(.45)
assert(I.GatherNode(ice) and ice.taken)
local fuel=near(function(t) return t.task=="fuel" end)
assert(I.GatherNode(fuel))
local tower=near(function(t) return t.structure=="cryo_tower" end)
assert(I.GatherNode(tower))
local thaw=near(function(t) return regular(t) and t.id~=ice.id end)
assert(I.GatherNode(thaw) and thaw.taken)
local treasure=near(final)
for _,c in ipairs(E.crabs) do c.dead=true end
press(KEY_SPACE)
assert(S.Count("icebreaker_kit")==1 and treasure.taken and Hud.IsBlocking())
local time=E.time
local overlay=UI.Find(function(w) return w.props.id=="card-reveal-overlay" end)
assert(overlay)
local function tap()
    overlay.props.onPointerDown()
    overlay.props.onPointerUp()
    overlay.props.onClick()
end
tap()
for _=1,25 do HandleUpdate("Update",stub.EventData(.04)) end
assert(Hud.IsBlocking() and E.time==time and S.Count("icebreaker_kit")==1)
tap()
for _=1,25 do HandleUpdate("Update",stub.EventData(.04)) end
assert(not Hud.IsBlocking() and S.Count("icebreaker_kit")==1)
assert(Save.SaveLocal() and S.Deserialize(Save.PeekLocal()))
assert(E.data().reward and not I.GatherNode(S.data.island.nodes[treasure.id]))
start("near_2")
local shell=near(regular)
E.data().clock=10-shell.id%10+8
assert(not I.GatherNode(shell))
E.data().clock=E.data().clock+2
assert(I.GatherNode(shell))
start("kelp_mangrove")
local east=near(function(t) return t.landmark==2 end)
assert(not I.GatherNode(east))
local roots=near(regular)
assert(I.GatherNode(roots) and not roots.taken)
I.Update(.5)
assert(I.GatherNode(roots) and roots.taken)
start("volcano_1")
local forge=near(regular)
E.data().exposure=80
assert(not I.GatherNode(forge))
E.data().exposure=0
assert(I.GatherNode(forge))
start("storm_1")
I.player.x,I.player.y=0,-25
for _=1,42 do I.Update(.05) end
assert(E.bolt)
for _=1,30 do I.Update(.05) end
assert(S.data.hp==85)
start("mid_1")
local bee=E.crabs[1]
I.player.x,I.player.y=bee.x,bee.y-3
I.Update(.8)
assert(bee.wind)
I.player.y=I.player.y-4
I.Update(1.2)
assert(S.data.hp==100)
start("kelp_mangrove")
local snake=E.crabs[1]
I.player.x,I.player.y=snake.x,snake.y-1
I.Update(.8)
I.Update(.8)
assert(S.data.sickTimer>0 and S.data.hp<100)
print("ARCHIPELAGO PASS - locks, cost, capacity, rapid input, reveal, save, weather, creatures")
