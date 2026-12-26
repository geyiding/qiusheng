-- Perspective viewport shared by all twelve islands. Render a moving window of terrain
-- chunks. Everything outside that window stays as plain map data.
local E=require("Game/PalmExpedition")
local Map=E.map
local State=require("Game/State")
local DayNight=require("Game/DayNight")
local EventView=require("Game/EncounterView")
local Mesh=require("Game/PalmMesh")
local Models=require("Game/PalmModels")
local Art=require("Game/IslandArt")
local WeaponArt=require("Game/WeaponArt")
local R={}
local sin,cos,abs,min,max,floor=math.sin,math.cos,math.abs,math.min,math.max,math.floor
local span=12
-- Keep the terrain and interactable streaming margins in step with the camera.
local distanceScale=1.30
local function hash(x,z,i)
    local n=(x*317+z*7121+i*5101)&0x7fffffff
    n=((n~(n>>13))*1274126177)&0x7fffffff
    return (n%65536)/65535
end
local function paint(x,z)
    local shore,lake=Map.shore(x,z),Map.lake(x,z)
    local path=Map.trail(x,z)
    local r=hash(x,z,7)
    if Map.profile then
        local p=Map.profile.palette
        if shore<4 or lake<1 then return p[4],false end
        if path<1.62 then return p[3],false end
        local grass=Map.profile.terrain=="pasture" or Map.profile.terrain=="marsh" or Map.profile.terrain=="cape"
        return r+.28*sin(x*.46+z*.22)>.48 and p[1] or p[2],grass
    end
    if Map.id=="wind" then
        if shore<4 or lake<1 then return 0x9f988b,false end
        if path<1.7 then return 0xd9aa71,false end
        return z>20 and (r>.55 and 0xacb8ae or 0xbac2ac) or (r>.5 and 0x9d993f or 0x899635),true
    elseif Map.id=="reef" then
        if path<1.35 then return 0xf8b797,false end
        return r>.4 and 0xf9deaa or 0xffe7bd,false
    elseif Map.id=="cache" then
        if path<1.4 then return 0xc89765,false end
        return r>.44 and 0x538879 or 0x497873,true
    end
    if shore<0 or lake<.7 then return 0xe7b66b,false end
    if shore<5.6+sin(x*.57+z*.19)+r then return r>.4 and 0xffdb90 or 0xffe6ab,false end
    if path<1.05+r*.48 then return r>.4 and 0xf3c473 or 0xe5ad5c,false end
    if lake<1.8 or shore<8+r or path<2.2 then return 0xc1cc56,true end
    if x< -22 and z>17 then return r>.42 and 0x9f9c73 or 0x878d6d,true end
    if z>38 and abs(x-7)<8 then return r>.63 and 0x94ad6b or 0x86a658,true end
    local k=.7*sin(z*.4+x*.31)+.5*cos(x*.38-z*.28)+r*.8
    return k>1.1 and 0x98c638 or k>.27 and 0x79b839 or k>-.45 and 0x57ac44 or 0x409d4e,true
end
local function water(d,r)
    if d>-.17 then return 0xdbfff1 end
    if d>-.86 then return 0x89f2da end
    if d> -2.5 then return r<.5 and 0x34d7cf or 0x44e2d4 end
    if d> -6 then return r>.6 and 0x19bacc or 0x22c3cd end
    return r>.5 and 0x128bbc or 0x119ac0
end
local function chunk(cx,cz)
    local originX,originZ=cx*span,cz*span
    local node=R.scene:CreateChild("IslandSector")
    local m=Mesh.new(node,"Shore")
    local waves
    local prev={}
    for x=originX,originX+span do
        local row={}
        for z=originZ,originZ+span do
            local edge,lake=Map.shore(x,z),Map.lake(x,z)
            local h=Map.height(x,z)
            local r=hash(x,z,3)
            local col,grass=paint(x,z)
            local d=min(edge,lake)
            local wh=lake<edge and .58 or 0
            local cur={v=Vector3(x,h,z),c=col,w=Vector3(x,wh,z),wc=water(d,r),d=d}
            if Map.id=="volcano_1" and lake<edge then cur.wc=d> -1 and 0xffc330 or (r>.6 and 0xff4f12 or 0xbd2217) end
            if Map.id=="kelp_mangrove" and lake<edge then cur.wc=r>.5 and 0x268479 or 0x216f6c end
            row[z]=cur
            if x>originX and z>originZ then
                local a,b,c=prev[z-1],row[z-1],prev[z]
                if max(a.d,b.d,c.d,d)>-.1 then
                    m:ground(a.v,b.v,c.v,a.c,b.c,c.c)
                    m:ground(b.v,cur.v,c.v,b.c,col,c.c)
                end
                if min(a.d,b.d,c.d,d)<.1 then
                    m:ground(a.w,b.w,c.w,a.wc,b.wc,c.wc)
                    m:ground(b.w,cur.w,c.w,b.wc,cur.wc,c.wc)
                end
            end
            if x<originX+span and z<originZ+span then
                if Map.id=="deep_bazaar" and d>.8 then
                    if z%2==0 then m:box(x,h+.017,z,1.005,.028,.053,0x995531) end
                    if r>.8 then m:disc(x,h+.015,z,.047,.028,0x805134,5) end
                elseif Map.id=="near_1" and z>=41 and z<=51 and x>=5 and x<=9 and r<.85 then
                    m:box(x,h+.02,z,.91,.14,.91,r<.45 and 0x93ac94 or 0x79a095,.04*sin(z))
                elseif Map.id~="volcano_1" and Map.id~="glacier_1" and lake>0 and lake<1.85 and r>.45 then
                    for j=1,4 do
                        local dx,dz=.13*cos(j*2),.13*sin(j*2)
                        m:beam(x+dx,h-.12,z+dz,x+2*dx,h+.4+j*.083,z+2*dz,.023,0x678f2b)
                        if j==2 then m:disc(x+2*dx,h+.5,z+2*dz,.066,.32,0xae572c,5) end
                    end
                elseif Map.id~="volcano_1" and Map.id~="glacier_1" and lake< -1.65 and r>.942 then
                    m:disc(x,.595,z,.34,.025,0x39ac59,8)
                    m:disc(x+.43,.593,z+.23,.17,.025,0x70c451,7)
                    if r>.975 then m:gem(x,.7,z,.16,.11,.17,0xff8f99,6) end
                elseif grass and r<.21 then
                    local col2=r<.11 and 0xc4dd45 or 0x3e9b39
                    for i=-1,1 do
                        local u,v=x+i*.13,z+i*.07
                        m:face(Vector3(u-.09,h-.08,v),Vector3(u+.09,h-.08,v),
                            Vector3(u+i*.15,h+.23+r*.74,v+.08),nil,col2,1,true)
                    end
                    if r<.028 then m:gem(x,h+.33,z,.097,.106,.097,r<.014 and 0xffc020 or 0xff684b,5) end
                elseif d<-.85 and r<.093 then
                    local u=.14+r*3.2
                    waves=waves or Mesh.new(node,"Ripples")
                    waves:face(Vector3(x-u,wh+.025,z),Vector3(x,wh+.025,z+.058),
                        Vector3(x+u,wh+.025,z),Vector3(x+.035,wh+.025,z-.047),0x93f4e8,.97,true)
                elseif edge>.9 and edge<4.7 and r>.82 then
                    for j=1,5 do
                        local a=j*math.pi*.4
                        m:face(Vector3(x-.061*sin(a),h+.043,z+.061*cos(a)),Vector3(x+.061*sin(a),h+.043,z-.061*cos(a)),
                            Vector3(x+.24*cos(a),h+.057,z+.24*sin(a)),nil,r>.93 and 0xff7841 or 0xfff9de,1,true)
                    end
                elseif d>1 and not grass and r>.94 then
                    m:gem(x,h+.018,z,.065+r*.055,.054,.093,0xb58552,5)
                end
            end
        end
        prev=row
    end
    m:finish(R.mat,false)
    return node,waves and waves:finish(R.mat,false)
end
local function stream(x,z,aspect)
    local ix,iz=floor(x/6),floor(z/6)
    if R.ix==ix and R.iz==iz and R.aspect==aspect then return end
    R.ix,R.iz,R.aspect=ix,iz,aspect
    local width=max(13,aspect*14)*distanceScale
    local back,front=max(12,7.6/aspect)*distanceScale,max(18,14/aspect)*distanceScale
    R.side,R.rear,R.ahead=width+5,back+5,front+5
    local x1,x2=floor((x-width-4)/span),floor((x+width+4)/span)
    local z1,z2=floor((z-back-6)/span),floor((z+front+6)/span)
    for i=x1,x2 do for j=z1,z2 do
        local key=i*128+j
        if not R.tiles[key] then
            local n,waves=chunk(i,j)
            R.tiles[key]={n=n,waves=waves,i=i,j=j}
            coroutine.yield()
        end
    end end
    for key,t in pairs(R.tiles) do
        if t.i<x1-1 or t.i>x2+1 or t.j<z1-1 or t.j>z2+1 then t.n:Remove(); R.tiles[key]=nil end
    end
    for _,o in ipairs(Map.objects) do
        local active=abs(o.x-x)<width+7 and o.y>z-back-8 and o.y<z+front+8
        if active and not R.fixed[o] then
            local n=Models.object(R.scene,R.mat,o)
            n.position=Vector3(o.x,(o.kind=="dock" or o.kind=="wreck") and 0 or Map.floor(o.x,o.y),o.y)
            if o.kind=="brazier" then
                local flame=Models.fire(n,R.mat)
                flame.position=Vector3(0,1.62,0)
            end
            R.fixed[o]=n
            coroutine.yield()
        elseif not active and R.fixed[o] then R.fixed[o]:Remove(); R.fixed[o]=nil end
    end
end
local function foreground(o,p)
    local d=p.y-o.y
    return d>0 and d<4.8 and abs(p.x-o.x)<1.7
end
local function props(p)
    for _,tile in pairs(R.tiles) do
        if tile.waves then
            local k=E.time*1.6+tile.i+tile.j
            tile.waves.position=Vector3(.19*sin(k),.027*cos(k),.075*cos(k))
        end
    end
    for o,n in pairs(R.fixed) do
        if (o.kind=="awning" and o.a<1.1) or o.kind=="ice" or o.kind=="basalt" or o.kind=="orchard" or o.kind=="mangrove" or o.kind=="fir" or o.kind=="obelisk" or o.kind=="tree" or o.kind=="palm" or o.kind=="tower" or o.kind=="wreck" or o.kind=="ruins" then
            local hide=foreground(o,p)
            if o.kind=="ruins" then hide=p.y>o.y+3 and p.y<o.y+10 and abs(p.x-o.x)<5.1 end
            local scale=hide and .15 or 1
            if n.scale.y~=scale then n.scale=Vector3(1,scale,1) end
        end
    end
    for i,t in ipairs(Map.nodes) do
        local n=State.data.island.nodes[i]
        local model=R.nodes[i]
        local built=E.camp(n)
        local lit=t.landmark and State.data.island.landmarks[t.landmark].done
        local visible=abs(t.x-p.x)<R.side and t.y>p.y-R.rear and t.y<p.y+R.ahead
        if n.taken and (t.kind=="log" or t.kind=="clue" or t.kind=="sand") then visible=false end
        if model and (not visible or model.taken~=n.taken or model.built~=built or model.lit~=lit) then
            model.obj:Remove()
            R.nodes[i],model=nil,nil
        end
        if visible and not model then
            local obj=Models.object(R.scene,R.mat,t,n.taken,built,lit)
            obj.position=Vector3(t.x,Map.floor(t.x,t.y),t.y)
            model={obj=obj,built=built,taken=n.taken,lit=lit}
            if t.structure=="obsidian_forge" then
                model.fire=Models.fire(obj,R.mat)
                model.fire.position=Vector3(0,1,-.31)
            end
            if t.structure=="windmill" then model.rotor=Art.rotor(obj,R.mat) end
            if built or (t.device=="wind" and n.taken) then model.fire=Models.fire(obj,R.mat) end
            if t.device=="reef" then
                local tide=Mesh.new(obj,"Tidal basin")
                tide:disc(0,0,0,1,.045,0x87e6d9,18)
                tide:disc(0,.045,0,.92,.045,0x27b9ca,18)
                tide:disc(0,.09,0,.69,.045,0x138eb4,18)
                model.water=tide:finish(R.mat,false)
            end
            R.nodes[i]=model
        end
        if model then
            if (t.kind=="palm" and not n.taken) or built then
                local hide=foreground(t,p)
                local scale=hide and .19 or 1
                if model.obj.scale.y~=scale then model.obj.scale=Vector3(1,scale,1) end
            end
            if model.rotor then model.rotor.rotation=Quaternion(0,0,E.time*51) end
            if t.structure then
                local behind=p.y>t.y and p.y<t.y+6.5 and abs(p.x-t.x)<1.8
                model.obj.scale=Vector3(1,behind and .22 or 1,1)
            end
            if model.water then
                local low,sec=E.voyage.low(E.data(),t.tag)
                local size=(low and 1.35 or 4.25)+.13*sin(E.time*3)
                model.water.scale=Vector3(size,1,size*.87)
                model.water.position=Vector3(0,low and -.075 or .19,0)
            end
            if model.fire then
                if t.device=="wind" then model.fire.position=Vector3(0,1.55,0) end
                model.fire.scale=Vector3(1,.95+.16*sin(E.time*13),1)
                model.fire.rotation=Quaternion(0,E.time*77,0)
            end
        end
    end
end
local function open()
    local scene=Scene()
    R.scene=scene
    R.hdr=renderer.hdrRendering
    renderer.hdrRendering=false
    scene:CreateComponent("Octree")
    R.cam=scene:CreateChild("IslandCamera")
    R.camera=R.cam:CreateComponent("Camera")
    R.camera.fov=43
    R.camera.nearClip=.25
    R.camera.farClip=120
    R.viewport=Viewport:new(scene,R.camera)
    local zone=scene:CreateComponent("Zone")
    zone.boundingBox=BoundingBox(Vector3(-200,-22,-200),Vector3(200,105,200))
    zone:SetAttribute("Bloom Enable",Variant(false))
    zone.autoExposureEnabled=false
    zone.vignetteEnabled=false
    zone.depthFogEnable=false
    R.zone=zone
    local sun=scene:CreateChild("TradeWindSun")
    sun.direction=Vector3(.55,-1,-.46):Normalized()
    local lamp=sun:CreateComponent("Light")
    lamp.lightType=LIGHT_DIRECTIONAL
    lamp.castShadows=true
    lamp.shadowIntensity=.18
    lamp.shadowCascade=CascadeParameters(28,54,78,105,.8)
    lamp.shadowBias=BiasParameters(.0004,.63)
    R.sun=lamp
    R.mat=Mesh.material()
    R.tiles,R.fixed,R.nodes,R.crabs={},{},{},{}
    R.hero=Models.hero(scene,R.mat)
    R.gulls={Models.gull(scene,R.mat),Models.gull(scene,R.mat)}
    for i,c in ipairs(E.crabs) do
        R.crabs[i]=c.kind=="crab" and Models.crab(scene,R.mat) or Art.animal(scene,R.mat,c)
    end
    R.loading=true
end
function R.close(canvas)
    if not R.scene then return end
    renderer:SetViewport(0,canvas and canvas.viewport or nil)
    renderer.hdrRendering=R.hdr
    R.scene:Clear()
    R.scene:Dispose()
    R.mat:Dispose()
    R.scene,R.hero,R.cam,R.camera,R.viewport,R.zone,R.mat,R.sun=nil,nil,nil,nil,nil,nil,nil,nil
    R.tiles,R.nodes,R.fixed,R.crabs,R.ix,R.iz,R.phase=nil,nil,nil,nil,nil,nil,nil
    R.loading,R.worker=nil,nil
    R.gulls,R.loot,R.field,R.missiles=nil,nil,nil,nil
end
local function lighting()
    local phase=DayNight.GetPhase()
    local weather=State.data.dayNight.weather
    if R.phase==phase..weather then return end
    R.phase=phase..weather
    local night=phase=="night"
    local warm=phase=="dawn" or phase=="dusk"
    R.zone.ambientColor=night and Color(.37,.48,.74) or warm and Color(.79,.60,.54) or Color(.78,.84,.9)
    R.sun.color=night and Color(.52,.72,1) or warm and Color(1,.61,.38) or Color(1,.92,.78)
    R.sun.brightness=night and .29 or ((weather=="rain" or weather=="storm") and .52 or .96)
end
function R.update(cam)
    if not R.scene then open() end
    local p=E.player
    local aspect=graphics:GetWidth()/max(1,graphics:GetHeight())
    local rot=Quaternion(55,0,0)
    local dist=max(20,15.85/aspect)*distanceScale
    local look=Vector3(cam.x,Map.floor(cam.x,cam.y)+.68,cam.y+1.6*distanceScale)
    R.cam.rotation=rot
    R.cam.position=look-rot*Vector3(0,0,1)*dist
    if not R.worker and (R.ix~=floor(cam.x/6) or R.iz~=floor(cam.y/6) or R.aspect~=aspect) then
        R.worker=coroutine.create(stream)
    end
    if R.worker then
        for _=1,4 do
            local ok,err=coroutine.resume(R.worker,cam.x,cam.y,aspect)
            if not ok then error(err) end
            if coroutine.status(R.worker)=="dead" then
                R.worker=nil
                if R.loading then renderer:SetViewport(0,R.viewport); R.loading=false end
                break
            end
        end
        if R.loading then return end
    end
    lighting()
    props(p)
    EventView.scene(R,Map)
    if Map.id=="cache" and E.voyage.log().done.cache and not R.loot then
        local v=E.data().bearing
        if v then
            R.loot=Models.object(R.scene,R.mat,{kind="vault"},true)
            R.loot.position=Vector3(v.x,Map.floor(v.x,v.y),v.y)
        end
    end
    for i,bird in ipairs(R.gulls) do
        local a=E.time*.43+i*.54
        local x,z=cos(a)*9,-69+sin(a)*5
        bird.body.position=Vector3(x,3.4+sin(a*2)*.54+i*.48,z)
        bird.body.rotation=Quaternion(0,-a*180/math.pi,sin(a)*11)
        local flap=sin(E.time*7+i)*24
        bird.wings[1].rotation=Quaternion(0,0,-flap)
        bird.wings[2].rotation=Quaternion(0,0,flap)
    end
    local hero=R.hero
    local step=E.moving and sin(E.stride) or 0
    hero.body.position=Vector3(p.x,Map.floor(p.x,p.y)+abs(step)*.096,p.y)
    for i=1,2 do
        local side=i==1 and 1 or -1
        hero.legs[i].rotation=Quaternion(side*step*37,0,0)
        hero.arms[i].rotation=Quaternion(-side*step*32-(i==2 and sin(E.swing*8)*103 or 0),0,0)
    end
    WeaponArt.update(R,E,step)
    for i,c in ipairs(E.crabs) do
        local node=R.crabs[i]
        node.enabled=not c.dead
        if not c.dead then
            local flying=c.kind=="bee" or c.kind=="bat" or c.kind=="wraith" or c.kind=="jelly"
            local rise=flying and .64+.21*sin(E.time*5+i) or .065*abs(sin(E.time*8))
            node.position=Vector3(c.x,Map.floor(c.x,c.y)+rise,c.y)
            local scale=c.elite and 1.3 or 1
            local flash=(c.flash or 0)*1.65
            node.scale=Vector3(scale+flash,scale-flash,scale+flash)
            node.rotation=Quaternion(c.wind and -20 or 0,(c.face or 0)*180/math.pi,sin(E.time*9)*4)
        end
    end
end
function R.project(o,l,h)
    local v=R.camera:WorldToScreenPoint(Vector3(o.x,Map.floor(o.x,o.y)+h,o.y))
    return l.x+v.x*l.w,l.y+v.y*l.h
end
return R
