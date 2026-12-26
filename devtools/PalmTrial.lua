-- Appended only to a local preview copy. Never shipped in the game or in a save.
local startGame=Start
local walkTest,polarFrame
local hallFrame,hallRoute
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
    if hallFrame then
        hallFrame=hallFrame+1
        if hallFrame==70 and hallRoute=="hall_inspect" then require("Game/ExhibitUI").inspect="relic_sextant" end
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
