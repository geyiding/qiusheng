-- Appended only to a local preview copy. Never shipped in the game or in a save.
local startGame=Start
local armsFrame,armsRoute
local function armTrial(route)
    local A=require("Game/Arsenal")
    local E=require("Game/PalmExpedition")
    local B=require("Game/Build")
    if route=="resume" and Save.status.hasSave then return end
    if World.OnPalm() then World.LeaveIsland() end
    local d=A.data()
    if not d.trial then
        d.trial=true
        State.data.level=18
        State.data.quest=16
        State.data.guideDismissed=true
        for _,id in ipairs({"wood","scrap","metal","stone","plank","glass","rope","leaf","cloth","obsidian","sulfur","glow_kelp","deep_pearl","ice_crystal","coral_alloy","steam_core"}) do State.AddItem(id,35,true) end
        State.AddItem("coin",1500)
        for id in pairs(A.sites) do State.AddItem(id,8,true);d.learned[id]=true end
        for _,v in ipairs({{"armory",-1,1},{"smithy",1,1},{"ammo_bench",-1,-1},{"arms_hall",1,-1}}) do assert(B.Place(v[1],v[2],v[3])) end
        for _,id in ipairs({"claw","whip","lava","frostbow","shotgun","storm","star","ghost","repeater","staff"}) do d.owned[id]=true end
        d.plus.lava=3
        d.ammo={arrow=80,round=60,fire=24,shock=12}
        d.pins={"lava","frostbow","star"}
        d.slots={"lava","frostbow"}
        d.manual=true
    end
    armsRoute,armsFrame=route,0
    if A.stations[route] or route=="ship" then
        World.raft.x,World.raft.y=12,60
        World.cam.x,World.cam.y=12,60
        return
    end
    local w=A.byId[route]
    if not w then w=A.byId.lava end
    d.slots={w.id,w.id=="frostbow" and "lava" or "frostbow"}
    d.active=1
    World.raft.x,World.raft.y=12,60
    State.data.world.raftX,State.data.world.raftY=12,60
    require("Game/Voyage").log().closed=nil
    World.EnterIsland("near_1")
    Island.player.x,Island.player.y=0,-58
    World.cam.x,World.cam.y=0,-58
    for i,v in ipairs({{-2.72,-57.1},{2.72,-57.1},{.1,-54.92}}) do
        local c=E.crabs[i]
        c.x,c.y,c.dead,c.cd=v[1],v[2],false,2.5
        c.stun=1.2
        c.hp,c.maxHp,c.elite=110,110,true
        E.map.crabs[i]={c.x,c.y}
    end
end
local walkTest,polarFrame
local hallFrame,hallRoute
local fieldFrame,fieldChoice,venueShot
-- Drive the same scaled hit targets used on the touch screen, only in the
-- isolated guest runtime created by island_trial.py.
local function venueTap(owner,id)
    local view=owner.view
    for i=view.count_,1,-1 do
        local a=view.regions_[i]
        if a.id==id then
            view:tap({x=view.left_+a.x*view.scale_,y=view.top_+a.y*view.scale_})
            return
        end
    end
    error("No visible venue control "..id)
end
local function prepareField(choice,shot)
    if shot and choice>=15 then
        venueShot=choice
        choice=({[15]=7,[16]=9,[17]=9,[18]=8,[19]=9})[choice] or choice
    end
    local B=require("Game/Build")
    local A=require("Game/Encounters")
    local V=require("Game/Vintage")
    local E=require("Game/PalmExpedition")
    if not Save.status.hasSave then
        State.data.level=15
        State.data.quest=16
        State.data.guideDismissed=true
        for _,id in ipairs({"wood","plank","clay","metal","glass","cup_freshwater","leaf","honey","coconut","berry","strawberry","frost_berry","watermelon"}) do State.AddItem(id,32,true) end
        assert(B.Place("brewery",-1,1))
        assert(B.Place("cellar",1,1))
        assert(B.Place("botany",1,-1))
    end
    if choice==0 then return end
    if World.OnPalm() then World.LeaveIsland() end
    local d=V.data()
    d.sea=nil;d.seaWait=30
    local r=World.raft
    r.x,r.y,r.vx,r.vy,r.face=0,-93,0,0,math.pi/2
    State.data.world.raftX,State.data.world.raftY=r.x,r.y
    World.cam.x,World.cam.y=r.x,r.y
    if choice==12 and shot then
        assert(A.beginSea(World,3,{x=0,y=-83.4}))
        fieldFrame,fieldChoice=0,choice
    elseif choice<=3 then
        assert(A.beginSea(World,choice,{x=0,y=-83.4}))
    elseif choice<=6 or choice==11 then
        r.x,r.y=12,60
        State.data.world.raftX,State.data.world.raftY=12,60
        require("Game/Voyage").log().closed=nil
        World.EnterIsland("near_1")
        if choice==11 then fieldFrame,fieldChoice=0,choice end
        local e=A.arrive(E.map,false,choice==11 and 5 or choice)
        e.tracked=true;E.track=true
        local first=e.points[1]
        Island.player.x,Island.player.y=first.x,first.y-1.5
        World.cam.x,World.cam.y=Island.player.x,Island.player.y
        if shot and (choice==4 or choice==5) then A.interact(E.map,Island.player) end
    else
        if not d.sample then
            d.sample=true
            for i,flavor in ipairs(V.flavors) do
                d.herbs[i]=math.max(d.herbs[i],3)
                d.species[tostring(i)]=d.species[tostring(i)] or {wins=1,origin="试玩花园",last="试玩花园"}
                d.serial=d.serial+1
                d.lots[#d.lots+1]={id=d.serial,kind=i,rank=3+i%3,day=1,age=125,origin=flavor.event}
                d.record[tostring(i)]=3+i%3
                if i<=3 then d.pins[#d.pins+1]=d.serial end
            end
        end
        if shot and choice==13 then
            assert(Save.SaveLocal() and State.Deserialize(Save.PeekLocal()))
            assert(#V.data().pins==3 and V.data().lots[1].kind==1)
            choice=9
        end
        if shot and choice==10 then assert(V.start(B.GetFacility(-1,1),1)) end
        if shot and choice==8 then assert(V.grow(B.GetFacility(1,-1),1)) end
        if venueShot==18 then B.GetFacility(1,-1).job.left=0 end
        fieldFrame,fieldChoice=0,choice
    end
    Save.SaveLocal()
end
local function prepareHalls(route)
    local B=require("Game/Build")
    local X=require("Game/Exhibits")
    if not Save.status.hasSave then
        State.data.level=15
        State.data.quest=10
        State.data.guideDismissed=true
        for _,it in ipairs({{"plank",25},{"glass",8},{"metal",12},{"wood",18},{"leaf",12},{"berry",8},{"potato",5},{"reef_gem",4},{"anchor_medal",4},{"straw",5},{"nail",9},{"scrap",20},{"rope",5},{"stone",10},{"sand",22},{"clay",8},{"seed_potato",2}}) do
            State.AddItem(it[1],it[2],true)
        end
        for _,pool in pairs(X.catalog) do
            for _,v in ipairs(pool) do State.AddItem(v.id,1,true) end
        end
        assert(B.Place("aquarium",-1,1))
        assert(B.Place("museum",1,1))
        local tank,museum=B.GetFacility(-1,1),B.GetFacility(1,1)
        if route~="hall_empty" then
            for _,i in ipairs({1,3,8,10,7}) do assert(X.transfer(tank,Config.Fish[i].id)) end
            for _,i in ipairs({1,2,3}) do assert(X.transfer(museum,Config.RelicPool[i].id)) end
        end
        local id=({hall_coop="coop",hall_bee="beehive",hall_grill="grill",hall_net="net",hall_melt="smelter",hall_loom="loom"})[route]
        if id then
            assert(B.Place(id,1,-1))
            if id=="beehive" then
                assert(B.Place("planter",-1,-1))
                assert(require("Game/Facilities").Plant(B.GetFacility(-1,-1),"seed_potato"))
            end
        end
        assert(Save.SaveLocal(),"guest save failed")
        if route=="hall_reload" then
            assert(State.Deserialize(assert(Save.PeekLocal())))
            assert(X.ready(B.GetFacility(-1,1)) and X.ready(B.GetFacility(1,1)),"reloaded hall identity")
            assert(#B.GetFacility(-1,1).exhibits==5 and #B.GetFacility(1,1).exhibits==3)
        end
    end
    hallFrame,hallRoute=0,route
end
function Start()
    Save.IsCloudAvailable=function() return false end
    startGame()
    for _,arg in ipairs(GetArguments()) do
        local trial=arg:match("^%-arms=(.+)") or arg:match("^%-palmshot=arms_(.+)")
        if trial then Hud.StartVoyage();armTrial(trial);return end
    end
    for _,arg in ipairs(GetArguments()) do
        local pick=arg:match("^%-field=(%d+)$") or arg:match("^%-palmshot=field(%d+)$")
        if pick then
            Hud.StartVoyage()
            prepareField(tonumber(pick),arg:match("palmshot"))
            return
        end
    end
    local gallery
    for _,arg in ipairs(GetArguments()) do
        if arg=="-galleries" then gallery="hall_tank" end
        gallery=arg:match("^%-palmshot=(hall_.+)$") or gallery
    end
    if gallery then
        Hud.StartVoyage()
        prepareHalls(gallery)
        return
    end
    local voyage=false
    for _,arg in ipairs(GetArguments()) do if arg=="-voyage" then voyage=true end end
    local chosen
    for _,arg in ipairs(GetArguments()) do chosen=arg:match("^%-island=(.+)") or chosen end
    if chosen then
        for _,o in ipairs(Config.World.islands) do
            if o.id==chosen then
                if World.OnPalm() then World.LeaveIsland() end
                State.data.level=math.max(State.data.level,2)
                World.raft.x,World.raft.y=o.x,o.y-14
                State.data.world.raftX,State.data.world.raftY=World.raft.x,World.raft.y
                World.EnterIsland(o.id)
                break
            end
        end
    elseif voyage and not World.OnPalm() and not Save.status.hasSave then
        local V=require("Game/Voyage")
        local dest=V.next() or V.wind
        State.data.level=math.max(State.data.level,2)
        World.raft.x,World.raft.y=dest.x,dest.y-14
        State.data.world.raftX,State.data.world.raftY=World.raft.x,World.raft.y
        World.EnterIsland(dest.id)
    elseif not voyage and not World.OnPalm() then
        World.raft.x,World.raft.y=12,60
        State.data.world.raftX,State.data.world.raftY=12,60
        World.EnterIsland("near_1")
    end
    Hud.StartVoyage()
    for _,arg in ipairs(GetArguments()) do
        local route=arg:match("^%-palmshot=(.+)")
        if route then
            local atlas=require("Game/Archipelago")
            local id=route:match("^zone_(.+)") or route:match("^chart_(.+)")
            if route:match("^polar_") then
                World.LeaveIsland()
                World.EnterIsland("glacier_1")
                local E=require("Game/PalmExpedition")
                local m=E.map
                local box=m.sites[#m.sites]
                E.data().steps.site1,E.data().steps.site2=true,true
                Island.player.x,Island.player.y=box.x,box.y-1.65
                World.cam.x,World.cam.y=Island.player.x,Island.player.y
                polarFrame=0
            elseif id and atlas.profiles[id] then
                World.LeaveIsland()
                World.EnterIsland(id)
                local map=require("Game/PalmMap")
                local site=map.sites[({mid_1=4,volcano_1=5,calm_lighthouse=4,near_2=5,glacier_1=4})[id] or 3]
                Island.player.x,Island.player.y=site.x,site.y-4.5
                World.cam.x,World.cam.y=Island.player.x,Island.player.y
                if route:match("^chart_") then Hud.OpenPopup("palmMap") end
            elseif route=="legend" or route=="rare" or route=="common" then
                local item=route=="legend" and {{"icebreaker_kit",1},{"ice_crystal",5},{"fish_ice_cod",2}} or route=="rare" and {{"deep_pearl",2},{"metal",1}} or {{"wood",3},{"leaf",1}}
                for _,it in ipairs(item) do State.AddItem(it[1],it[2]) end
                State.Emit("islandLoot",item,{name="冰封科考箱",x=0,y=-67},route=="legend" and 3 or route=="rare" and 2 or 1)
            end
            local material=route:match("^material_(.+)")
            if material then
                World.LeaveIsland()
                World.EnterIsland(material)
                local m=require("Game/PalmMap")
                local o=assert(m.find)
                Island.player.x,Island.player.y=o.x,o.y-2
                World.cam.x,World.cam.y=Island.player.x,Island.player.y
                if material=="near_2" then Hud.OpenPopup("palmMap") end
            end
            if route=="walk" then walkTest={stage=1,frames=0} end
            if route=="wind" or route=="reef" or route=="cache" or route=="sonar" or route=="windmap" then
                local V=require("Game/Voyage")
                World.LeaveIsland()
                if route=="cache" or route=="sonar" then V.log().done={wind=true,reef=true}; V.sync() end
                World.EnterIsland(route=="sonar" and "cache" or route=="windmap" and "wind" or route)
                if route=="sonar" then V.log().cache.bearing={x=9,y=16} end
                if route=="windmap" then Hud.OpenPopup("palmMap") end
            end
            local p=Island.player
            local spots={wind={2,-37},windmap={0,-52},reef={-35,-14},cache={0,-32},sonar={2,6},camp={-2,-52},beach={0,-60},lake={-11,-6},wreck={-45,-22},east={42,10},ruins={7,44},forest={2,-37},night={-2,-52},map={0,-57},ocean={0,-68},setup={-2,-52},rest={-2,-52}}
            local v=spots[route]
            if v then
                p.x,p.y=v[1],v[2]
                World.cam.x,World.cam.y=v[1],v[2]
            end
            if route=="camp" or route=="night" or route=="rest" then
                State.data.island.palm.camps.south=true
                if route=="night" then State.data.dayNight.time=.8 end
            end
            if route=="map" then Hud.OpenPopup("palmMap") end
            if route=="setup" or route=="rest" then Hud.OpenPopup("palmCamp") end
            if route=="ocean" then World.LeaveIsland() end
        end
    end
end

-- Native renderer regression. Enter / stream / collect / camp / save / leave /
-- return using normal movement, without repositioning the character.
local updateGame=HandleUpdate
function HandleUpdate(kind,event)
    updateGame(kind,event)
    if armsFrame then
        armsFrame=armsFrame+1
        local A=require("Game/Arsenal")
        local E=require("Game/PalmExpedition")
        if armsFrame==45 and A.stations[armsRoute] then
            for _,f in pairs(State.data.raft.facilities) do
                if f.id==armsRoute then
                    local x,y=require("Game/Build").GridToLocal(f.gx,f.gy)
                    WorldRender.onTap(World.ToUI(World.raft.x+x,World.raft.y+y))
                    assert(Hud.IsBlocking(),"missing weapon station "..armsRoute)
                end
            end
        end
        if armsFrame==80 and armsRoute=="kit" then Hud.ArmsUI.open(nil) end
        if armsRoute=="hold" then
            local pad=Hud.ArmsUI.buttons.attack.icon
            if armsFrame==72 then
                A.data().slots[1]="repeater"
                A.data().ammo.arrow=12
                pad.props.onPointerDown({pointerId=7})
            elseif armsFrame==126 then
                pad.props.onPointerUp({pointerId=7})
                local d=A.data()
                assert(d.ammo.arrow<11 and d.ammo.arrow>0,"hold did not fire repeatedly")
                armsRoute="released_"..d.ammo.arrow
            end
        elseif armsRoute:match("^released_") and armsFrame==166 then
            local left=tonumber(armsRoute:match("%d+"))
            assert(A.data().ammo.arrow==left,"input persisted after release")
            assert(Save.SaveLocal())
            local snapshot=assert(Save.PeekLocal())
            assert(snapshot.arsenal.ammo.arrow==left and snapshot.arsenal.slots[1]=="repeater")
        end
        if armsFrame==98 and armsRoute=="fx" then assert(E.strike(true)) end
        if armsFrame==98 and armsRoute=="crit" then
            A.data().owned.pistol=true; A.data().slots[1]="pistol";assert(E.strike(true))
        end
        if armsFrame==98 and armsRoute=="roll" then E.dodge(1,0) end
        if armsRoute=="models" and armsFrame>=75 and armsFrame<175 and armsFrame%5==0 then
            local w=A.list[(armsFrame-75)//5+1]
            if w.legacy then State.AddItem(w.id,1,true) else A.data().owned[w.id]=true end
            A.data().slots[1]=w.id
        end
        return
    end
    if fieldFrame then
        fieldFrame=fieldFrame+1
        if venueShot and fieldFrame==72 then
            local id=({[15]="recipes",[16]="exhibition",[17]="vtNext",[19]="travel"})[venueShot]
            if id then venueTap(require("Game/VintageUI"),id) end
        end
        if venueShot==17 and (fieldFrame==77 or fieldFrame==82 or fieldFrame==87) then
            venueTap(require("Game/VintageUI"),fieldFrame==87 and "vtAlt" or "vtNext")
        end
        if fieldFrame==65 and fieldChoice==14 then
            local V=require("Game/Vintage")
            local f=require("Game/Build").GetFacility(-1,1)
            assert(V.start(f,1))
            for i=1,3 do
                for j=1,140 do
                    f.job.t=f.job.t+.025
                    local x,c,w=V.dial(f.job)
                    if f.job.t>.35 and math.abs(x-c)<w then break end
                end
                assert(V.press(f))
            end
            V.update(46)
            V.explore("near_1")
            local ok,_,lot=V.bottle(f)
            assert(ok and lot.rank==5 and not V.bottle(f))
            assert(Save.PeekLocal().vintage.lots[7].rank==5)
            require("Game/VintageUI").present(lot,Hud.ShowCardReveal)
        end
        if fieldFrame==65 and fieldChoice==11 then Hud.OpenPopup("palmMap") end
        if fieldFrame==65 and fieldChoice==12 then
            local A=require("Game/Encounters")
            local e=A.sea()
            for k=1,3 do
                local o=A.target(e,World.raft)
                World.raft.x,World.raft.y=o.x,o.y
                e.cool=0
                for j=1,140 do
                    e.time=e.time+.02
                    if select(4,A.seaAction(World)) then break end
                end
                assert(A.cut(World))
            end
            assert(not A.sea() and require("Game/Vintage").data().herbs[3]==2)
            assert(Save.PeekLocal().vintage.herbs[3]==2)
        end
        if fieldFrame==36 and fieldChoice~=12 then
            local gx=fieldChoice==8 or fieldChoice==9
            local x,y=require("Game/Build").GridToLocal(gx and 1 or -1,fieldChoice==8 and -1 or 1)
            WorldRender.onTap(World.ToUI(World.raft.x+x,World.raft.y+y))
        end
    end
    if hallFrame then
        hallFrame=hallFrame+1
        if hallFrame==70 then
            local id=({hall_inspect="inspect",hall_catalog="catalog",hall_feed="hallFeed"})[hallRoute]
            if id then venueTap(require("Game/ExhibitUI"),id) end
        end
        if hallFrame==36 and World.mode=="ocean" then
            local B=require("Game/Build")
            local gx,gy=-1,1
            if hallRoute=="hall_museum" or hallRoute=="hall_inspect" then gx=1 end
            if hallRoute=="hall_coop" or hallRoute=="hall_bee" or hallRoute=="hall_grill" or hallRoute=="hall_net" or hallRoute=="hall_melt" or hallRoute=="hall_loom" then gx,gy=1,-1 end
            local x,y=B.GridToLocal(gx,gy)
            if hallRoute=="hall_build" then Hud.OpenBuildTarget("home","aquarium")
            elseif hallRoute~="hall_deck" then
                WorldRender.onTap(World.ToUI(World.raft.x+x,World.raft.y+y))
            end
        end
        return
    end
    if polarFrame then
        polarFrame=polarFrame+1
        if polarFrame==65 then
            local ok,loot,n=Island.GatherNearest()
            assert(ok and n and State.Count("icebreaker_kit")==1)
            State.Emit("islandLoot",loot,require("Game/PalmMap").nodes[n.id])
        end
    end
    if not walkTest or PalmScene.loading then return end
    local q=walkTest
    local E=require("Game/PalmExpedition")
    local route={{1,-60,20},{-1,-56,21},{-2,-51.5,22},{0,-60},{0,-68}}
    q.frames=q.frames+1
    local v=route[q.stage]
    local p=Island.player
    if v then
        local dx,dz=v[1]-p.x,v[2]-p.y
        if dx*dx+dz*dz>.03 then
            World.Update(.05,dx/.28,dz/.28,true)
            return
        end
        if v[3] then
            local n=assert(Island.NearestNode())
            assert(n.id==v[3],"Unexpected interactable")
            if n.kind=="camp" then
                assert(E.useCamp(n,"build"))
                assert(Save.SaveLocal(),"Guest save failed")
                local saved=assert(Save.PeekLocal())
                assert(saved.island.palm.camps.south,"Missing saved camp")
            else
                assert(Island.GatherNearest())
                E.contact(n)
            end
        end
        q.stage=q.stage+1
    elseif q.stage==6 then
        assert(Island.NearDock())
        World.LeaveIsland()
        q.stage=7
    elseif q.stage==7 then
        assert(not PalmScene.scene and World.mode=="ocean","Viewport not restored")
        World.EnterIsland("near_1")
        q.stage=8
    elseif q.stage==8 then
        assert(PalmScene.scene and State.data.island.nodes[20].taken and E.camp(State.data.island.nodes[22]),"Re-entry failed")
        Hud.OpenPopup("palmMap")
        walkTest=nil
    end
    assert(q.frames<225,"Walk test did not finish")
end
