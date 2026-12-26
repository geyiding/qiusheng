-- Exercise production event routes with instrumented engine sound sources.
package.path="scripts/?.lua;tests/?.lua;"..package.path
require("stubs/engine_stub")
local UI=require("stubs/ui_stub")
package.preload["urhox-libs/UI"]=function() return UI end
dofile("scripts/main.lua")
Start()
local A=require("Game/Audio")
local Prefs=require("Game/Prefs")
local S=require("Game/State")
local scene=Scene()
A.Init(scene)
local voices=scene.children[1].components
local played={}
for _,src in ipairs(voices) do
    local play=src.Play
    src.Play=function(self,s)
        played[s.path]=(played[s.path] or 0)+1
        return play(self,s)
    end
end
local function file(key) return "audio/foley/"..key..".wav" end
local function count(key) return played[file(key)] or 0 end
local function running(key)
    for _,v in ipairs(voices) do
        if v.playing and v.playing.path==file(key) and v.gain>0 then
            assert(v.playing.looped)
            return true
        end
    end
end
local function location(id,night)
    for _=1,45 do A.Update(.04); A.SyncScene(.04,id,true,false,night) end
end
A.StartBgm()
assert(voices[1].playing.looped)
location("near_1")
assert(running("grove") and running("sails"))
location("near_1")
assert(count("grove")==1 and count("sails")==1)
location("near_1",true)
assert(running("fen") and not running("grove") and count("sails")==1)
local profiles={glacier_1="gale",volcano_1="magma",wind="sails",reef="tank",cache="fen",
    calm_lighthouse="sails",deep_bazaar="sails",near_2="tank",mid_1="grove",
    kelp_mangrove="fen",storm_1="gale",dive="tank",botany="grove",museum="sails",
    brewery="tank",cellar="gale",aquarium="tank"}
for id,key in pairs(profiles) do location(id);assert(running(key),id) end
location("ocean")
for _,v in ipairs(voices) do assert(v==voices[1] or not v.playing) end
A.SyncWeather("storm","ocean",1,true)
assert(played["audio/sfx_rain_loop.wav"]==1)
A.SyncWeather("sunny","ocean",1,true)
S.Emit("sharkBite");S.Emit("whirlpool")
assert(played["audio/sfx_shark_bite.wav"]==1 and count("vortex")==1)
for _,key in ipairs({"glass","page","feed","seal","water","case","pour","soil","pluck","blend","miss",
    "forge","roll","step","swamp","wood","crunch","flame","frost","venom","spark","drain"}) do
    local prev=count(key)
    A.Play(key);A.Play(key)
    assert(count(key)==prev+1,key)
end
local FX=require("Game/FindFX")
for i,key in ipairs({"collect","rare","vault"}) do
    A.Update(1)
    FX.show({{"wood",1}},{name="木箱",x=0,y=0},i,function()end)
    assert(count(key)==1,key)
end
local combat=require("Game/Combat")
local gear=require("Game/Arsenal")
local E=require("Game/PalmExpedition")
require("Game/Hud").StartVoyage()
require("Game/World").EnterIsland("near_1")
local d=gear.data()
d.manual=true;d.active=1;d.ammo.round=40;d.ammo.arrow=40
S.AddItem("spear",1,true);S.AddItem("harpoon_steel",1,true)
for _,w in ipairs(gear.list) do
    A.Update(2)
    d.owned[w.id]=true;d.slots[1]=w.id
    E.player.x,E.player.y=0,-65
    for _,c in ipairs(E.crabs) do c.dead=true end
    local target=E.crabs[1]
    target.x,target.y,target.hp,target.dead=0,-63,999,false
    combat.enter(E)
    local before=count(w.kind)
    local hits=(played["audio/sfx_hit.wav"] or 0)+count("crit")
    assert(combat.attack(E,true),w.id)
    assert(count(w.kind)==before+1,w.id)
    assert(not combat.attack(E,true))
    for _=1,30 do E.time=E.time+.02;A.Update(.02);combat.tick(E,.02) end
    local impact=(played["audio/sfx_hit.wav"] or 0)+count("crit")-hits
    assert(impact==(w.kind=="knife" and 3 or 1),w.id.." impacts "..impact)
end
Prefs.data.sfx=false;A.ApplyPrefs()
local n=count("case")
A.Play("case");location("brewery")
assert(count("case")==n and not running("tank"))
assert(audio.gains.Effect==0 and audio.gains.Music==1)
Prefs.data.sfx=true;Prefs.data.music=false;A.ApplyPrefs()
location("brewery")
assert(running("tank") and audio.gains.Effect==1 and audio.gains.Music==0)
local total=0
for path in pairs(played) do
    local f=assert(io.open("assets/"..path,"rb"),path)
    assert(f:read(4)=="RIFF" and f:seek("end")>44);f:close()
    local meta=assert(io.open("assets/"..path..".meta","rb"));meta:close()
    total=total+1
end
print("AUDIO PASS",total,"resources triggered, 20 weapons, 12 islands, 5 venues, loot, mute, transitions")
