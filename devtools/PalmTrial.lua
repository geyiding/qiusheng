-- Appended only to a local preview copy. Never shipped in the game or in a save.
local startGame=Start
local walkTest
function Start()
    Save.IsCloudAvailable=function() return false end
    startGame()
    if not World.OnPalm() then
        World.raft.x,World.raft.y=12,60
        State.data.world.raftX,State.data.world.raftY=12,60
        World.EnterIsland("near_1")
    end
    Hud.StartVoyage()
    for _,arg in ipairs(GetArguments()) do
        local route=arg:match("^%-palmshot=(.+)")
        if route then
            if route=="walk" then walkTest={stage=1,frames=0} end
            local p=Island.player
            local spots={camp={-2,-52},beach={0,-60},lake={-11,-6},wreck={-45,-22},east={42,10},ruins={7,44},forest={2,-37},night={-2,-52},map={0,-57},ocean={0,-68},setup={-2,-52},rest={-2,-52}}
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
