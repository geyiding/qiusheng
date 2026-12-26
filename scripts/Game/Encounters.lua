-- Persistent field events. No engine objects, callbacks or transient clock
-- references are stored in the save. One active challenge per destination.
local V=require("Game/Vintage")
local S=require("Game/State")
local C=require("Game/Config")
local A={}
local sin,cos,pi,min,max=math.sin,math.cos,math.pi,math.min,math.max
local function dist(a,b) return math.sqrt((a.x-b.x)^2+(a.y-b.y)^2) end
A.dist=dist
local function notice(msg,sfx) S.Emit("palmNotice",msg,sfx or "map") end
local function choose(land)
    local d=V.data()
    local bag=land and d.landBag or d.seaBag
    local last=land and d.lastLand or d.lastSea
    if #bag==0 then
        for i=1,3 do bag[i]=i+(land and 3 or 0) end
    end
    local i=math.random(#bag)
    if #bag>1 and bag[i]==last then i=i%#bag+1 end
    local k=table.remove(bag,i)
    if land then d.lastLand=k else d.lastSea=k end
    return k
end
local function polar(o,a,r,name)
    return {x=o.x+cos(a)*r,y=o.y+sin(a)*r,name=name}
end
function A.sea() return V.data().sea end
function A.land(m) return V.data().land[m.id] end
function A.beginSea(world,k,center)
    local d=V.data()
    if d.sea then return false end
    local r=world.raft
    if not center then
        for j=1,24 do
            local angle=r.face+(j<9 and (math.random()-.5)*1.9 or j*2.4)
            local o=polar(r,angle,16+math.random()*17)
            if o.x^2+o.y^2<(C.World.worldRadius-24)^2 and world.ClearWater(o.x,o.y,12+world.HullRadius()) then
                center=o;break
            end
        end
    end
    if not center then d.seaWait=6;return false end
    k=k or choose(false)
    local a=math.atan(r.y-center.y,r.x-center.x)
    d.sea={kind=k,x=center.x,y=center.y,angle=a,time=0,left=85,score=0,step=1,taken={},cool=0}
    notice(V.flavors[k].event.." · 顺着金箭头靠近",k==1 and "fish_jump" or k==2 and "merchant_bell" or "whale")
    S.Emit("palmSave")
    return true
end
function A.seaPoint(e,i)
    if e.kind==1 then
        return polar(e,e.angle+e.time*.225-(i or 0)*.45,8)
    elseif e.kind==2 then
        if i==5 then return e end
        return polar(e,e.angle+pi*.5*(i-1)+e.time*.067,7.9+sin(e.time*.5+i)*1.2)
    end
    return polar(e,e.angle+(i-1)*2*pi/3,6.8)
end
function A.mine(e,i) return polar(e,e.angle+pi*i+.65-e.time*.24,5) end
function A.target(e,p)
    if e.kind==1 then return A.seaPoint(e,1) end
    if e.kind==2 then
        if e.score>=3 then return e end
        local near,d=nil,1e9
        for i=1,4 do
            if not e.taken[tostring(i)] then
                local a=A.seaPoint(e,i)
                local r=dist(p,a)
                if r<d then near,d=a,r end
            end
        end
        return near
    end
    return A.seaPoint(e,e.step)
end
local function finishSea(world,e)
    local d=V.data()
    if d.sea~=e then return end
    d.sea=nil
    d.seaWait=math.random(43,68)
    if e.kind==1 then world.SpawnGoldTide(world.raft.x,world.raft.y,42)
    elseif e.kind==2 then
        S.AddItem("coin",38);S.AddItem("metal",2,true);S.AddItem("rope",3,true)
    else
        S.AddItem("ambergris",1);S.AddItem("whale_oil",1,true);S.AddItem("coin",55)
    end
    V.award(e.kind,({[1]="海豚航道",[2]="失事商船",[3]="鲸群海湾"})[e.kind])
end
function A.cutWindow(e)
    return .5+.48*sin(e.time*(2+e.step*.28)),.27+e.step*.135,.17
end
function A.seaAction(world)
    local e=A.sea()
    if A.paused or not e or e.kind~=3 or dist(world.raft,A.target(e,world.raft))>3.2 then return nil end
    local x,g,w=A.cutWindow(e)
    return "field_cut","割绳","spear",math.abs(x-g)<=w and e.cool==0
end
function A.skip()
    local d=V.data()
    if not d.sea then return end
    d.sea=nil;d.seaWait=52
    notice("已略过本次奇遇","click")
    S.Emit("palmSave")
end
function A.cut(world)
    if A.paused or not A.seaAction(world) then return false end
    local e=A.sea()
    if e.cool>0 then return false end
    e.cool=.55
    local x,g,w=A.cutWindow(e)
    if math.abs(x-g)>w then
        e.left=max(.1,e.left-2)
        notice("绳结收紧 · 时间 -2秒","deny")
        return false
    end
    e.step=e.step+1
    if e.step==4 then finishSea(world,e)
    else notice("割断绳结 · 换到下一侧","knife") end
    return true
end
function A.tickSea(world,dt,blocked)
    local d,r=V.data(),world.raft
    A.paused=blocked and true or false
    if blocked then return end
    local e=d.sea
    if not e then
        if S.data.level<2 or r.speed<.6 then return end
        d.seaWait=d.seaWait-dt
        if d.seaWait<=0 then A.beginSea(world) end
        return
    end
    e.time=e.time+dt
    e.left=e.left-dt
    e.cool=max(0,e.cool-dt)
    if e.left<=0 or dist(e,r)>100 then
        d.sea=nil
        d.seaWait=math.random(23,40)
        notice("已离开奇遇海域","splash")
        return
    end
    if e.kind==1 then
        local delta=dist(r,A.target(e,r))
        e.follow=delta<3.7 and r.speed>.45
        if e.follow then e.score=e.score+dt
        elseif delta>6 then e.score=max(0,e.score-dt*.4) end
        if e.score>=10 then finishSea(world,e) end
    elseif e.kind==2 then
        if e.cool<=0 then
            for i=1,2 do
                if dist(r,A.mine(e,i))<1.7 then
                    e.cool=2.6
                    e.left=max(.1,e.left-6)
                    notice("撞到浮雷 · 时间 -6秒","shotgun")
                    break
                end
            end
        end
        if e.score<3 then
            for i=1,4 do
                local key=tostring(i)
                if not e.taken[key] and dist(r,A.seaPoint(e,i))<2.35 then
                    e.taken[key]=true
                    e.score=e.score+1
                    notice(e.score==3 and "物资齐了，回中心接人" or "打捞货桶 "..e.score.."/3","pickup")
                    break
                end
            end
        elseif dist(r,e)<3.2 and r.speed<1.25 then
            e.board=(e.board or 0)+dt
            if e.board>=2 then finishSea(world,e) end
        else e.board=0 end
    end
end

-- Sample small clearings away from regular gather points and hostile nests.
local function clearing(m,x,y,others)
    local origin={x=x,y=y}
    for i=0,1400 do
        -- Expand past central lakes on atolls; leave room to run a full lap.
        local p=polar(origin,i*2.4,math.sqrt(i)*1.12)
        if m.shore(p.x,p.y)>4 and m.lake(p.x,p.y)>3 then
            local ok=true
            for _,o in ipairs(others) do if dist(p,o)<6 then ok=false;break end end
            if ok then
                for _,o in ipairs(m.nodes) do if dist(p,o)<4 then ok=false;break end end
            end
            if ok then
                for _,o in ipairs(m.crabs) do if (p.x-o[1])^2+(p.y-o[2])^2<64 then ok=false;break end end
            end
            if ok then
                for j=0,24 do
                    local u=polar(p,j*pi/6,j==0 and 0 or j<=12 and 1.38 or 2.54)
                    if not m.walkable(u.x,u.y) then ok=false;break end
                end
            end
            if ok then return p end
        end
    end
end
function A.arrive(m,resume,force)
    local d=V.data()
    local old=d.land[m.id]
    if not force and old and (old.day==S.data.dayNight.day or (resume and not old.done)) then return old end
    local k=force or choose(true)
    local e={kind=k,day=S.data.dayNight.day,time=0,points={},step=1,phase=math.random()*6,score=0}
    local x=math.random(-16,16)
    local z=math.random(-35,-18)
    local side=x<0 and 1 or -1
    local centers=k==4 and {{x,z},{x+side*15,z+7},{x+side*27,z+20}}
        or k==5 and {{x,z},{x-6,z+7},{x+6,z+7}} or {{x,z+7}}
    for i,v in ipairs(centers) do
        local o=clearing(m,v[1],v[2],e.points)
        if not o then return end
        o.name=k==4 and "花丛" or k==5 and ({"赤石","蓝石","金石"})[i] or "走失幼兽"
        e.points[i]=o
    end
    if k==5 then
        e.code={math.random(3)}
        for i=2,4 do e.code[i]=(e.code[i-1]-1+math.random(2))%3+1 end
    elseif k==6 then
        local camp=m.sites[2]
        e.home={x=camp.x,y=camp.y-2,name="避风营地"}
    end
    d.land[m.id]=e
    return e
end
function A.landTarget(e,p)
    if e.kind==4 then return e.orbit and A.pollen(e) or e.points[e.step] end
    if e.kind==6 then return e.trail and not e.lost and e.home or e.points[1] end
    if not e.started then return e.points[1] end
    local o=e.points[1]
    return {x=o.x,y=o.y,name="回声石阵"}
end
function A.landAction(m,p)
    local e=A.land(m)
    if not e or e.done then return end
    if e.kind==6 then
        if not e.trail and dist(e.points[1],p)<2.7 then return "field","安抚","heart",true end
    elseif e.kind==4 then
        if not e.orbit and dist(e.points[e.step],p)<2.5 then return "field","摇花","leaf",true end
    else
        for i,o in ipairs(e.points) do
            if dist(o,p)<2.55 then return "field",e.started and "敲响" or "记阵","hammer",true,i end
        end
    end
end
function A.pollen(e)
    local angle=(e.orbit or 0)+e.time*(e.step%2==0 and -1 or 1)*(1+.16*e.step)
    return polar(e.points[e.step],angle,2.2+.38*sin(e.time*3),"金色花粉")
end
local function finishLand(m,e)
    if e.done then return end
    e.done=true;e.trail=nil
    V.explore(m.id)
    V.award(e.kind,m.name)
end
function A.interact(m,p)
    local kind,_,_,_,at=A.landAction(m,p)
    if not kind then return false end
    local e=A.land(m)
    if e.time<(e.nextAction or 0) then return false end
    e.nextAction=e.time+.38
    if e.kind==4 then
        local flower=e.points[e.step]
        local speed=(e.step%2==0 and -1 or 1)*(1+.16*e.step)
        e.orbit=math.atan(p.y-flower.y,p.x-flower.x)+pi-e.time*speed
        e.origin={x=p.x,y=p.y}
        e.left=e.left or 42
        notice("绕花移动，接住金色花粉","harvest")
    elseif e.kind==5 then
        if not e.started then
            e.started=true;e.replay=e.time+5
        elseif at~=e.code[e.step] then
            e.step=1;e.replay=e.time+4;notice("回声错位，重新记住顺序","deny");return false
        else
            e.step=e.step+1
            if e.step==5 then finishLand(m,e) else notice("回声吻合 "..(e.step-1).."/4","blend") end
        end
    else
        e.trail={{x=p.x,y=p.y}};e.lost=false
        notice("慢走带它回营，别离太远","cat")
    end
    return true
end
function A.tickLand(m,p,dt)
    local e=A.land(m)
    if not e or e.done then return end
    e.time=e.time+dt
    if e.kind==4 and e.left then
        e.left=e.left-dt
        if e.orbit and dist(p,e.origin)>.75 and dist(p,A.pollen(e))<1.15 then
            e.orbit=nil;e.origin=nil;e.step=e.step+1
            if e.step==4 then finishLand(m,e);return end
            e.left=42
            notice("花粉已接住 · 前往下一丛","pluck")
        end
        if e.left<=0 then
            e.left=nil;e.orbit=nil;e.origin=nil;e.step=1
            notice("花粉失效，回第一丛再试","deny")
        end
    elseif e.trail then
        local pet=e.points[1]
        local last=e.trail[#e.trail] or pet
        if dist(p,pet)>7 then e.lost=true end
        if dist(p,pet)<3 then e.lost=false end
        if #e.trail<72 and dist(last,p)>.42 then e.trail[#e.trail+1]={x=p.x,y=p.y} end
        if e.lost then e.trail={};return end
        local o=e.trail[1]
        if o then
            local r=dist(pet,o)
            local k=min(1,dt*4.65/max(r,.001))
            pet.face=math.atan(o.x-pet.x,o.y-pet.y)
            pet.x=pet.x+(o.x-pet.x)*k;pet.y=pet.y+(o.y-pet.y)*k
            if k>=1 then table.remove(e.trail,1) end
        end
        if dist(e.home,p)<3.6 and dist(e.home,pet)<3.6 then finishLand(m,e) end
    end
end
return A
