local Kit=require("Game/UIKit")
local UI=require("urhox-libs/UI")
local A=require("Game/Encounters")
local V=require("Game/Vintage")
local Mesh=require("Game/PalmMesh")
local D={}
local sin,cos,min,max,pi=math.sin,math.cos,math.min,math.max,math.pi
local function rect(vg,x,y,w,h,c)
    nvgBeginPath(vg);nvgRoundedRect(vg,x,y,w,h,min(h*.5,5));nvgFillColor(vg,c);nvgFill(vg)
end
function D.dial(vg,x,y,width,cursor,center,half)
    local left=x-width*.5
    rect(vg,left-3,y-3,width+6,18,nvgRGBA(52,32,29,238))
    rect(vg,left,y,width,12,nvgRGBA(43,116,123,255))
    rect(vg,left+width*(center-half),y,2*width*half,12,nvgRGBA(255,194,46,255))
    rect(vg,left+width*cursor-4,y-6,8,24,nvgRGBA(82,42,22,255))
    rect(vg,left+width*cursor-2,y-5,4,22,nvgRGBA(255,255,237,255))
end
local function txt(vg,x,y,label,size)
    nvgFontFace(vg,UI.Theme.FontFace and UI.Theme.FontFace("sans","bold") or "sans")
    nvgFontSize(vg,size)
    nvgTextAlign(vg,(NVG_ALIGN_CENTER or 2)+(NVG_ALIGN_MIDDLE or 16))
    nvgFillColor(vg,nvgRGBA(61,27,20,255));nvgText(vg,x+1,y+1,label)
    nvgFillColor(vg,nvgRGBA(255,245,196,255));nvgText(vg,x,y,label)
end
function D.sea(vg,l,W)
    local e=A.sea()
    if not e or W.mode~="ocean" then return end
    local p,t=W.raft,e.time
    local goal=A.target(e,p)
    local cx=l.x+l.w*.5
    local y=l.y+max(263,min(l.h*.26,304))
    D.skipAt={x=cx+137,y=y}
    local dist=math.floor(A.dist(p,goal)+.5)
    local msg
    if e.kind==1 then
        msg="跟进绿圈 "..math.floor(e.score).."/10秒"
    elseif e.kind==2 then
        msg=e.score<3 and "收桶 "..e.score.."/3 · 避红雷" or "靠近水手停船 "..math.floor(e.board or 0).."/2秒"
    else msg="绕鲸割绳 "..(e.step-1).."/3" end
    nvgSave(vg)
    if A.paused then msg="暂缓计时" end
    Kit.Nine(vg,"hud_pill",cx-166,y-29,332,58,1)
    Kit.Draw(vg,"close_btn",cx+117,y-20,40,40,1)
    nvgSave(vg)
    nvgTranslate(vg,cx-128,y)
    nvgRotate(vg,math.atan(p.y-goal.y,goal.x-p.x))
    nvgBeginPath(vg);nvgMoveTo(vg,16,0);nvgLineTo(vg,-12,-11);nvgLineTo(vg,-6,0);nvgLineTo(vg,-12,11);nvgClosePath(vg)
    nvgFillColor(vg,nvgRGBA(255,223,76,255));nvgFill(vg)
    nvgStrokeColor(vg,nvgRGBA(82,42,22,235));nvgStrokeWidth(vg,2);nvgStroke(vg)
    nvgRestore(vg)
    txt(vg,cx,y-10,V.flavors[e.kind].event.."  ·  "..math.ceil(e.left).."秒",15)
    txt(vg,cx,y+10,msg.."  "..dist.."米",14)
    if e.kind==3 and A.seaAction(W) then
        D.dial(vg,cx,y+34,202,A.cutWindow(e))
        txt(vg,cx,y+65,"金区内点割绳",15)
    end
    nvgRestore(vg)
end
function D.tap(x,y)
    if A.sea() and D.skipAt and math.abs(x-D.skipAt.x)<23 and math.abs(y-D.skipAt.y)<23 then
        A.skip();D.skipAt=nil
        return true
    end
end
function D.ocean(vg,W,ppm)
    local e=A.sea()
    if not e then return end
    local t=e.time
    local function sprite(o,key,size,angle)
        local x,y=W.ToScreen(o.x,o.y)
        nvgSave(vg);nvgTranslate(vg,x,y+sin(t*3)*1.2)
        if angle then nvgRotate(vg,angle) end
        Kit.Draw(vg,key,-size/2,-size/2,size,size,1)
        nvgRestore(vg)
    end
    local function ring(o,r,red)
        local x,y=W.ToScreen(o.x,o.y)
        nvgBeginPath(vg);nvgEllipse(vg,x,y,r*ppm,r*ppm*.93)
        nvgFillColor(vg,red and nvgRGBA(255,70,35,45) or nvgRGBA(69,255,171,51));nvgFill(vg)
        nvgStrokeWidth(vg,2);nvgStrokeColor(vg,red and nvgRGBA(255,68,41,225) or nvgRGBA(137,255,172,238));nvgStroke(vg)
    end
    if e.kind==1 then
        ring(A.target(e,W.raft),3.7,false)
        for i=0,2 do
            local a=e.angle+t*.225+i*.28
            local r=8+(i==0 and 0 or i==1 and -1.55 or 1.3)
            local o={x=e.x+cos(a)*r,y=e.y+sin(a)*r}
            sprite(o,"dolphin",max(29,ppm*(i==0 and 3.7 or 2.7)),a)
        end
    elseif e.kind==2 then
        if e.score>=3 then ring(e,3.2,false) end
        sprite(e,"castaway",max(32,ppm*3.1))
        if e.score<3 then
            for i=1,4 do
                if not e.taken[tostring(i)] then
                    local o=A.seaPoint(e,i)
                    ring(o,2.35,false)
                    sprite(o,"drift_cask",max(23,ppm*1.8),sin(t+i)*.13)
                end
            end
        end
        for i=1,2 do
            local o=A.mine(e,i)
            ring(o,1.7,true)
            sprite(o,"sea_mine",max(19,ppm*1.64))
        end
    else
        local x,y=W.ToScreen(e.x,e.y)
        for i=e.step,3 do
            local o=A.seaPoint(e,i)
            local u,v=W.ToScreen(o.x,o.y)
            nvgBeginPath(vg);nvgMoveTo(vg,x,y);nvgLineTo(vg,u,v)
            nvgStrokeWidth(vg,2);nvgStrokeColor(vg,nvgRGBA(124,75,28,240));nvgStroke(vg)
            if i==e.step then ring(o,3.2,false) end
            sprite(o,"icon_rope",max(19,ppm*1.55))
        end
        sprite(e,"snared",max(65,ppm*7))
    end
end
local colors={0xe24a35,0x2db8ff,0xffbd21}
local function model(scene,mat,k,i)
    local m=Mesh.new(scene,"FieldEvent")
    if k==4 then
        for j=1,7 do
            local a=j*pi*2/7
            m:gem(.6*cos(a),.32,.6*sin(a),.53,.26,.43,0x40aa50,6)
            m:gem(.42*cos(a),1.01,.42*sin(a),.39,.26,.37,j%2==0 and 0xff6881 or 0xde2753,6)
        end
        m:gem(0,1.23,0,.33,.28,.33,0xffd444,8)
    elseif k==5 then
        m:disc(0,-.18,0,.89,.46,0x344459,8)
        m:loft(0,.28,0,6,0x596171,{{0,.65},{1.65,.46}})
        m:disc(0,1.96,0,.68,.17,0xe3ac43,7)
        m:gem(0,2.79,0,.52,.78,.52,colors[i],6)
        for j=1,i do m:box((j-(i+1)*.5)*.23,1.05,-.57,.12,.65,.12,colors[i]) end
    else
        local tan=0xc66836
        m:gem(0,.56,0,.46,.45,.61,tan,8)
        m:gem(0,.88,.44,.62,.57,.54,0xef9749,8)
        m:gem(0,.67,.82,.42,.26,.28,0xffefcf,7)
        m:gem(0,.79,1.05,.12,.1,.09,0x2c2132)
        m:gem(0,.8,-.67,.27,.33,.51,0xf7c877,6)
        for j=-1,1,2 do
            m:gem(j*.25,.99,.91,.096,.12,.09,0x292236,6)
            m:loft(j*.37,1.18,.42,5,tan,{{0,.26},{.52,.01,nil,j*.12}})
            for a=-1,1,2 do m:gem(j*.26,.18,a*.34,.15,.22,.17,0x753823,5) end
        end
    end
    return m:finish(mat)
end
function D.scene(R,m)
    local e=A.land(m)
    if not e then return end
    if not R.field then
        R.field={}
        for i=1,#e.points do R.field[i]=model(R.scene,R.mat,e.kind,i) end
    end
    for i,o in ipairs(e.points) do
        local n=R.field[i]
        n.enabled=not e.done
        if n.enabled then
            local bob=e.kind==6 and .07*math.abs(sin(e.time*7)) or 0
            n.position=Vector3(o.x,m.floor(o.x,o.y)+bob,o.y)
            n.rotation=Quaternion(0,e.kind==6 and (o.face or pi)*180/pi or sin(e.time*2)*6,0)
            local s=e.kind==4 and (i==e.step and 1.12 or .7) or 1
            if e.kind==5 and e.replay and e.time<e.replay then
                local beat=math.floor((e.time-e.replay+5)*1.25)%4+1
                if e.code[beat]==i then s=1.26 end
            end
            n.scale=Vector3(s,s,s)
        end
    end
end
function D.land(vg,l,E,R,x,y)
    local m,p=E.map,E.player
    local e=A.land(m)
    if not e or e.done then return end
    local nearest=999
    for i,o in ipairs(e.points) do
        local r=A.dist(o,p)
        nearest=min(nearest,r)
        if r<11 then
            local u,v=R.project(o,l,e.kind==5 and 3.7 or 2.1)
            txt(vg,u,v,e.kind==4 and (i==e.step and "金蕊花" or "花丛") or o.name,15)
        end
    end
    if not E.track and nearest>6 and not e.trail then return end
    local line
    if e.kind==4 then
        line="授粉 "..(e.step-1).."/3"..(e.left and " · "..math.ceil(e.left).."秒" or "")
        if e.orbit then
            local pos=A.pollen(e)
            local u,v=R.project(pos,l,.45)
            local a,b=R.project(e.points[e.step],l,.75)
            nvgBeginPath(vg);nvgMoveTo(vg,a,b);nvgLineTo(vg,u,v)
            nvgStrokeColor(vg,nvgRGBA(255,219,64,190));nvgStrokeWidth(vg,2);nvgStroke(vg)
            nvgBeginPath(vg);nvgCircle(vg,u,v,29)
            nvgFillPaint(vg,nvgRadialGradient(vg,u,v,2,29,nvgRGBA(255,220,35,235),nvgRGBA(255,206,44,0)));nvgFill(vg)
            for j=1,7 do
                nvgBeginPath(vg);nvgCircle(vg,u+cos(j*2.4+e.time*3)*10,v+sin(j*2.4+e.time*3)*10,3.5)
                nvgFillColor(vg,nvgRGBA(255,243,134,255));nvgFill(vg)
            end
            line="移动接花粉 · "..math.ceil(e.left).."秒"
        elseif A.landAction(m,p) then line="摇花后追逐金色花粉" end
    elseif e.kind==5 then
        if e.replay and e.time<e.replay then
            local seq={}
            for i,k in ipairs(e.code) do seq[i]=({"赤","蓝","金"})[k] end
            line="记住 "..table.concat(seq," › ")
        else
            if e.started then
                local nextStone=e.points[e.code[e.step]]
                line=nearest>9 and "岛图查看三色石柱" or ("依序敲石 "..(e.step-1).."/4")
                if e.step>=2 and A.dist(p,nextStone)>11 then line=line.." · 查看岛图" end
            else line="靠近石柱记住颜色" end
        end
    else line=not e.trail and "靠近安抚幼兽" or e.lost and "幼兽掉队了，回去接它" or "慢走带它回避风营" end
    txt(vg,x,y+32,line,16)
    return true
end
return D
