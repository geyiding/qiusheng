-- Run with devtools/run_lua.py. No render stubs are used as graphical evidence.
package.path="scripts/?.lua;tests/?.lua;"..package.path
local stub=require("stubs/engine_stub")
local ui=require("stubs/ui_stub")
package.preload["urhox-libs/UI"]=function() return ui end
dofile("scripts/main.lua")
Start()
local Island=require("Game/Island")
local World=require("Game/World")
local State=require("Game/State")
local Save=require("Game/Save")
local E=require("Game/PalmExpedition")
local Map=E.map
local Hud=require("Game/Hud")
local Config=require("Game/Config")
local checks=0
local function check(v,msg) assert(v,msg); checks=checks+1 end
local function click(s)
    local w=ui.Find(function(v) return v.props.text==s and v.props.onClick end)
    check(w,"missing button "..s); ui.Click(w)
end
local function press(key)
    stub.keysPress[key]=true
    HandleUpdate("Update",stub.EventData(1/60))
end
click(Config.Text.start)
State.data.level=2
World.raft.x,World.raft.y=12,60
check(World.GetInteractAction()=="island","reachable island entry")
press(KEY_E)
check(World.OnPalm() and Island.NearDock(),"dock spawn via HUD")
local p=Island.player
for _,n in ipairs(Map.nodes) do
    for _,it in ipairs(n.loot or {}) do check(Config.Items[it[1]],"missing loot item "..it[1]) end
end
local function grid(step)
    local stride=2048
    local function id(x,z) return math.floor(x/step+.5)*stride+math.floor(z/step+.5) end
    local function at(k)
        local i=math.floor(k/stride+.5)
        return i*step,(k-i*stride)*step
    end
    local start=id(p.x,p.y)
    local queue={start}
    local from={[start]=start}
    local h=1
    while h<=#queue do
        local key=queue[h]
        h=h+1
        for _,k in ipairs({key+1,key-1,key+stride,key-stride}) do
            if from[k]==nil then
                from[k]=false
                local x,z=at(k)
                if Map.walkable(x,z) then
                    from[k]=key
                    queue[#queue+1]=k
                end
            end
        end
    end
    local old=0
    for i=-16/step,16/step do for j=-16/step,16/step do
        local x,z=i*step,j*step
        local a,b=Island.ClampPlayer(x,z)
        local ok=math.abs(a-x)+math.abs(b-z)<.001
        if ok then
            for _,o in ipairs({{-2.4,4.2,1.55},{-8.4,3.8,1.15},{8.6,3.8,1.1},{-1.6,8.4,.85},{4.4,8,.85}}) do
                if (x-o[1])^2+(z-o[2])^2<(o[3]+.42)^2 then ok=false end
            end
            if ok then old=old+1 end
        end
    end end
    local area=#queue*step*step
    print(string.format("%.2fm grid: connected %.2fm2, legacy %.2fm2, %.2fx; vs 26x22 rectangle %.2fx",step,area,old*step*step,#queue/old,area/572))
    check(area>20*572 and #queue/old>20,"20x playable land")
    for i,n in ipairs(Map.nodes) do
        local found=false
        for dx=-2,2,step do for dz=-2,2,step do
            local k=id(n.x+dx,n.y+dz)
            if from[k] then
                local x,z=at(k)
                local near,dist=nil,2.2^2
                for j,v in ipairs(Map.nodes) do
                    local d=(v.x-x)^2+(v.y-z)^2
                    if d<dist then near,dist=j,d end
                end
                if near==i then found=true; break end
            end
        end if found then break end end
        check(found,"unreachable or shadowed node "..i.." "..n.name)
    end
    return id,at,from
end
grid(.25)
local id,at,access=grid(.5)
local function walkTo(x,z)
    local start,goal=id(p.x,p.y),id(x,z)
    local q,h={start},1
    local parent={[start]=start}
    while h<=#q and not parent[goal] do
        local k=q[h]; h=h+1
        for _,i in ipairs({k-1,k+1,k+2048,k-2048}) do
            if not parent[i] and access[i] then
                local a,b=at(k)
                local u,v=at(i)
                if Map.walkable((a+u)*.5,(b+v)*.5) and Map.walkable(a*.75+u*.25,b*.75+v*.25)
                    and Map.walkable(a*.25+u*.75,b*.25+v*.75) then
                    q[#q+1]=i; parent[i]=k
                end
            end
        end
    end
    check(parent[goal],"route endpoint "..x..","..z)
    local route={}
    while goal~=start do route[#route+1]=goal; goal=parent[goal] end
    for j=#route,1,-1 do
        local u,v=at(route[j])
        local ticks=0
        while (p.x-u)^2+(p.y-v)^2>.001 do
            local dt=.05
            World.Update(dt,(u-p.x)/(dt*5.6),(v-p.y)/(dt*5.6),true)
            Island.Update(dt)
            if E.enemy() then E.strike() end
            ticks=ticks+1
            assert(ticks<12,string.format("blocked at %.2f %.2f heading %.1f %.1f",p.x,p.y,u,v))
        end
    end
end
local function interact(i)
    local n=Island.NearestNode()
    check(n and n.id==i,"wrong target, expected "..i.." got "..tostring(n and n.id))
    press(KEY_SPACE)
    return n
end
check(not Island.GatherNode(State.data.island.nodes[1]),"no remote harvesting")
walkTo(1,-60)
local log=interact(20)
check(log.taken and State.Count("wood")>=3,"shore loot")
local wood=State.Count("wood")
check(not Island.GatherNode(log) and wood==State.Count("wood"),"no repeats")
walkTo(-1,-56)
interact(21)
walkTo(-2.5,-59)
interact(1)
walkTo(-2,-51.5)
local camp=interact(22)
check(Hud.IsBlocking(),"camp pauses")
local before=State.Count("wood")
click("搭建帐篷和篝火")
check(E.camp(camp) and State.Count("wood")==before-4 and not Hud.IsBlocking(),"build and spend")
State.data.food=40
interact(22)
click("烤椰肉 · 椰子和木材各 1")
check(State.data.food>81,"cooking")
local day=State.data.dayNight.day
interact(22)
click("睡到清晨 · 生命 +48")
check(State.data.dayNight.day==day+1 and State.data.dayNight.time<.11,"sleep until morning")
press(KEY_E)
check(Hud.IsBlocking(),"map opens away from dock")
local oldX,oldY=p.x,p.y
stub.keysDown[KEY_W]=true
HandleUpdate("Update",stub.EventData(.05))
stub.keysDown[KEY_W]=false
check(oldX==p.x and oldY==p.y,"no movement behind map")
click("指向码头")
check(E.target().id=="dock" and not Hud.IsBlocking(),"dock waypoint")
walkTo(-12,-6)
State.data.water=20
interact(24)
check(State.data.water==100,"spring water")
walkTo(7,45.5)
local vault=interact(14)
check(not vault.taken,"locked without seals")
walkTo(-44,-21.5)
interact(27)
check(E.seals()==1,"west seal")
walkTo(42,10.5)
interact(28)
check(E.seals()==2,"east seal")
walkTo(7,45.5)
local cores=State.Count("steam_core")
interact(14)
check(vault.taken and State.Count("steam_core")==cores+1 and State.data.island.palm.vault,"vault grants actual loot")
check(next(State.data.island.palm.defeated)~=nil,"crabs engaged en route")
check(Save.SaveLocal(),"island save")
local saved=Save.PeekLocal()
check(saved and State.Deserialize(saved),"save round-trip")
check(World.OnPalm() and math.abs(p.y-45.5)<.01 and E.seals()==2 and E.camp(camp) and State.data.island.nodes[14].taken,"auto-resume expedition")
walkTo(0,-68)
press(KEY_E)
check(World.mode=="ocean" and not State.data.island.palm.position and State.Count("steam_core")==cores+1,"return and bank")
State.data.island.byId.near_1.resetAt=0
World.EnterIsland("near_1")
check(State.data.island.nodes[14].taken and not State.data.island.nodes[1].taken and E.camp(camp),"no vault farming after timer")
walkTo(1,-60)
State.data.inv={stone=9999}
State.data.overflow={}
for i=1,Config.Survival.overflowCap do State.data.overflow[i]={id="full"..i,n=1} end
local item=State.data.island.nodes[20]
check(not Island.GatherNode(item) and not item.taken and State.Count("wood")==0,"no loot destroyed when full")
State.data.overflow={}
for i=1,Config.Survival.overflowCap-1 do State.data.overflow[i]={id="full"..i,n=1} end
check(not Island.GatherNode(item) and not item.taken and #State.data.overflow==Config.Survival.overflowCap-1,"reserve full batch")
State.Reset()
State.data.island.nodes={{taken=true}}
State.data.island.resetAt=os.time()+600
World.EnterIsland("near_1")
check(State.data.island.nodes[1].taken and State.data.island.nodes[1].x==Map.nodes[1].x,"legacy gathered ID preserved")
State.Reset()
local legacy={}
for i=1,19 do legacy[i]={id=i,taken=(i==13 or i==14)} end
State.data.island.byId.near_1={nodes=legacy,resetAt=os.time()+7100}
World.EnterIsland("near_1")
check(State.data.island.nodes[13].taken and not State.data.island.nodes[14].taken,"legacy captain chest cannot suppress the seal quest")
local d=State.data.island.palm
d.seals={wreck=true,east=true}
check(E.target().id=="ruin","two seals point to the available vault")
p.x,p.y=7,45.5
check(Island.GatherNearest() and d.vault and E.target().id=="dock","legacy save can finish the vault immediately")
check(not Island.GatherNearest(),"vault cannot be collected twice")
print("PALM PASS",checks,"checks",#Map.nodes,"nodes",#Map.blocks,"colliders")
