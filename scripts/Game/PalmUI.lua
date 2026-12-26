-- Island navigation and actions use the game's existing wood skin and popup stack.
local UI=require("urhox-libs/UI")
local Kit=require("Game/UIKit")
local State=require("Game/State")
local E=require("Game/PalmExpedition")
local Map=E.map
local R=require("Game/PalmScene")
local Island=require("Game/Island")
local DayNight=require("Game/DayNight")
local CombatFX=require("Game/CombatFX")
local Finds=require("Game/FindFX")
local P={}
local Events=require("Game/Encounters")
local EventView=require("Game/EncounterView")
local V=require("Game/Vintage")
local max,min,sin,cos,pi=math.max,math.min,math.sin,math.cos,math.pi
local function color(c,a) return nvgRGBA(c>>16,(c>>8)&255,c&255,a or 255) end
local function text(vg,x,y,s,size,ink,stroke)
    nvgFontFace(vg,UI.Theme.FontFace and UI.Theme.FontFace("sans","normal") or "sans")
    nvgFontSize(vg,size)
    nvgTextAlign(vg,(NVG_ALIGN_CENTER or 2)+(NVG_ALIGN_MIDDLE or 16))
    if stroke then
        nvgFillColor(vg,color(stroke))
        for i=0,3 do nvgText(vg,x+1.35*cos(i*pi*.5),y+1.35*sin(i*pi*.5),s) end
    end
    nvgFillColor(vg,color(ink))
    nvgText(vg,x,y,s)
end
local function circle(vg,x,y,r,c)
    nvgBeginPath(vg); nvgCircle(vg,x,y,r); nvgFillColor(vg,color(c)); nvgFill(vg)
end
local function arrow(vg,x,y,dx,dy,r)
    local a=math.atan(dy,dx)
    for j=1,2 do
        local k=r+(2-j)*3
        nvgBeginPath(vg)
        nvgMoveTo(vg,x+k*cos(a),y+k*sin(a))
        nvgLineTo(vg,x+k*cos(a+2.39),y+k*sin(a+2.39))
        nvgLineTo(vg,x-k*.26*cos(a),y-k*.26*sin(a))
        nvgLineTo(vg,x+k*cos(a-2.39),y+k*sin(a-2.39))
        nvgClosePath(vg)
        nvgFillColor(vg,color(j==1 and 0x502815 or 0xffdd55))
        nvgFill(vg)
    end
end
local function glow(vg,x,y,r)
    nvgBeginPath(vg)
    for i=0,7 do
        local k=i%2==0 and r or r*.32
        local a=i*pi*.25
        if i==0 then nvgMoveTo(vg,x+k,y) else nvgLineTo(vg,x+k*cos(a),y+1.25*k*sin(a)) end
    end
    nvgClosePath(vg)
    nvgFillColor(vg,color(0xffed7d)); nvgFill(vg)
    circle(vg,x,y,r*.36,0xffffff)
end
local function chartPos(l)
    return l.x+l.w*.5,l.y+l.h*.5,min(l.w,l.h)/173
end
local offsets={{0,15},{0,-15},{-7,15},{25,12},{-27,-11},{16,17},{-8,-15},{0,-16}}
local function labelOffset(i)
    if not Map.profile or i<3 then return offsets[i][1],offsets[i][2] end
    local o=Map.sites[i]
    return 0,(o.y>20 or (Map.id=="kelp_mangrove" and i==3)) and -17 or 17
end
local function sitePos(l,i)
    local v=Map.sites[i]
    local x,y,s=chartPos(l)
    return x+v.x*s,y-v.y*s
end
local Chart=UI.Widget:Extend("PalmChart")
function Chart:Init(props)
    props.width,props.height,props.flexShrink="100%",332,0
    UI.Widget.Init(self,props)
    self.onClick=function(_,event)
        if not event then return end
        local l=self:GetAbsoluteLayout()
        local best,dist=nil,34^2
        for i=1,#Map.sites do
            local x,y=sitePos(l,i)
            local dx,dy=event.x-x,event.y-y
            local ox,oy=labelOffset(i)
            local r=min(dx*dx+dy*dy,(dx-ox)^2+(dy-oy)^2)
            if r<dist then best,dist=i,r end
        end
        if best then props.selectSite(best) end
    end
end
function Chart:Render(vg)
    local l=self:GetAbsoluteLayout()
    local x,y,s=chartPos(l)
    local d=E.data()
    if not d or not E.player then return end
    nvgSave(vg)
    nvgScissor(vg,l.x,l.y,l.w,l.h)
    nvgBeginPath(vg); nvgRoundedRect(vg,l.x,l.y,l.w,l.h,13)
    nvgFillColor(vg,color(0x15778c)); nvgFill(vg)
    for i=-7,7 do
        local h=x+i*12*s
        local k=y+i*12*s
        nvgBeginPath(vg)
        nvgMoveTo(vg,h,l.y); nvgLineTo(vg,h,l.y+l.h)
        nvgMoveTo(vg,l.x,k); nvgLineTo(vg,l.x+l.w,k)
        nvgStrokeWidth(vg,1); nvgStrokeColor(vg,color(0xb1ead5,49)); nvgStroke(vg)
    end
    for i,pair in ipairs({{4,0x48c6bb},{0,0xffda88},{-6,0x77aa52},{-14,0x4a954d}}) do
        nvgBeginPath(vg)
        for k=0,120 do
            local a=k*pi/60
            local r=(Map.radius(cos(a),sin(a))+pair[1])*s
            local u,v=x+r*cos(a),y-r*sin(a)
            if k==0 then nvgMoveTo(vg,u,v) else nvgLineTo(vg,u,v) end
        end
        nvgClosePath(vg); nvgFillColor(vg,color(Map.profile and i>=3 and Map.profile.palette[i-2] or pair[2])); nvgFill(vg)
    end
    nvgBeginPath(vg)
    if Map.profile then
        for _,pool in ipairs(Map.profile.water) do nvgEllipse(vg,x+pool[1]*s,y-pool[2]*s,pool[3]*s,pool[4]*s) end
    elseif Map.id=="reef" then nvgEllipse(vg,x,y,24*s,21*s)
    elseif Map.id=="wind" then nvgEllipse(vg,x+5*s,y+s,5*s,13*s)
    elseif Map.id=="cache" then nvgCircle(vg,x-25*s,y+9*s,8*s); nvgCircle(vg,x+27*s,y-10*s,7*s)
    else nvgEllipse(vg,x-12*s,y-4*s,10*s,8*s) end
    nvgFillColor(vg,color(Map.id=="volcano_1" and 0xff6534 or 0x40c9cd)); nvgFill(vg)
    for _,line in ipairs(Map.trails) do
        nvgBeginPath(vg)
        for j,v in ipairs(line) do
            if j==1 then nvgMoveTo(vg,x+v[1]*s,y-v[2]*s)
            else nvgLineTo(vg,x+v[1]*s,y-v[2]*s) end
        end
        nvgStrokeColor(vg,color(0xf5d482)); nvgStrokeWidth(vg,2.7); nvgStroke(vg)
    end
    for i,v in ipairs(Map.sites) do
        local u,w=sitePos(l,i)
        local done=d.seen[v.id]
        if E.target()==v then circle(vg,u,w,10,0xffda4b) end
        circle(vg,u,w,7,0x5e392a)
        circle(vg,u,w,4.6,done and 0x7ef1ce or 0xffecb2)
        local ox,oy=labelOffset(i)
        text(vg,u+ox,w+oy,v.name,13,0xfff8de,0x3b3327)
    end
    if Map.find and not State.data.island.nodes[Map.find.id].taken then
        local u,w=x+Map.find.x*s,y-Map.find.y*s
        circle(vg,u,w,11,0x664626)
        Kit.Draw(vg,"icon_"..Map.find.hall,u-10,w-10,20,20,1)
    end
    local event=Events.land(Map)
    if event and not event.done then
        for i,o in ipairs(event.points) do
            local u,w=x+o.x*s,y-o.y*s
            if event.kind==5 then
                circle(vg,u,w,6,0x413328)
                circle(vg,u,w,4,({0xf65941,0x63dcff,0xffd549})[i])
            elseif event.kind==6 or i==event.step then glow(vg,u,w,8) end
        end
    end
    local p=E.player
    arrow(vg,x+p.x*s,y-p.y*s,cos(p.face),-sin(p.face),10)
    text(vg,l.x+23,l.y+21,"北",14,0xffffff)
    nvgRestore(vg)
end
function P.build(makePopup,label,close,toast,ink)
    local notes=label("",14,ink,true,false,{textAlign="center",height=22})
    local function untrack()
        local e=Events.land(Map)
        if e then e.tracked=false end
        E.track=false
    end
    local chart=Chart({selectSite=function(i)
        untrack()
        E.goal=i
        close()
        toast("已标记 · "..Map.sites[i].name,"success")
    end})
    local mission=label("",13,ink,false,false,{textAlign="center"})
    local find=Kit.Button({text="寻找馆材",variant="wood",height=41,flexGrow=1,flexBasis=0,onClick=function()
        if Map.find and not State.data.island.nodes[Map.find.id].taken then
            untrack(); E.goal="hall"; close(); toast("已标记 · "..Map.find.name)
        end
    end})
    local field=Kit.Button({id="trackField",text="追踪奇遇",variant="gold",height=38,onClick=function()
        local e=Events.land(Map)
        if e and not e.done then
            E.goal=nil
            E.track=not E.track
            e.tracked=E.track
            close()
            toast(E.track and V.flavors[e.kind].event or "已恢复岛上目标")
        end
    end})
    local chartPopup
    chartPopup=makePopup("palmMap","椰林浅滩",{
        notes,chart,field,
        label("点地名指路 · 金箭头是你",14,ink,true,false,{textAlign="center"}),
        mission,
        label("驻岛满两天撤离，探索别岛后重开",13,ink,false,false,{textAlign="center"}),
        UI.Panel({width="100%",height=41,flexDirection="row",gap=6,children={
            find,Kit.Button({text="指向码头",variant="gold",height=41,flexGrow=1,flexBasis=0,onClick=function() untrack(); E.goal=1; close() end})}}),
    },{width="90%",gap=8,onOpen=function()
        local e=Events.land(Map)
        field:SetVisible(e~=nil)
        if e then
            field:SetText((e.done and "今日已完成" or E.track and "取消追踪" or "追踪奇遇").." · "..V.flavors[e.kind].event)
            field:SetDisabled(e.done==true,"次日重登有新奇遇")
        end
        find:SetVisible(Map.find~=nil)
        if Map.find then
            local taken=State.data.island.nodes[Map.find.id].taken
            find:SetText(taken and "已采集" or (Map.find.hall=="reef_gem" and "找珊瑚晶" or "找古锚章"))
            find:SetDisabled(taken,"资源刷新后可再采集")
        end
        local seen=0
        for _,v in ipairs(Map.sites) do if E.data().seen[v.id] then seen=seen+1 end end
        local log=E.voyage.log()
        local count=(log.done.wind and 1 or 0)+(log.done.reef and 1 or 0)
        chartPopup.titleLbl:SetText(Map.name)
        notes:SetText("足迹 "..seen.."/"..#Map.sites.."    残图 "..count.."/2    "..math.ceil(E.voyage.remaining(Map.id)*24).."时后撤离")
        local hints={near_1="沉船湾和瞭望峰各有一印",wind="引火后依次跑向山脊、云顶",reef="各贝床潮时不同，退潮时采珠",cache="校准星盘，沿距离缩短方向挖宝"}
        local id,lap,step=E.voyage.survey()
        if Map.profile and not E.data().reward then
            mission:SetText(Map.profile.hint)
        elseif id then
            local dest=E.voyage.next()
            mission:SetText("巡测 "..step.."/4 · "..dest.name.." · 到站静止3秒")
        else
            mission:SetText((log.done[Map.id] or E.data().reward) and "已完成，回码头继续航行" or hints[Map.id])
        end
    end})
    local hint=label("",15,ink,true,false,{textAlign="center"})
    local function use(action)
        local ok,why=E.useCamp(Island.NearestNode(),action)
        if ok then close() else toast(why,"warning") end
    end
    local setup=Kit.Button({text="搭建帐篷和篝火",variant="gold",height=45,onClick=function() use("build") end})
    local cook=Kit.Button({text="烤椰肉 · 椰子和木材各 1",variant="wood",fontSize=14,height=44,onClick=function() use("cook") end})
    local sleep=Kit.Button({text="睡到清晨 · 生命 +48",variant="gold",fontSize=15,height=44,onClick=function() use("sleep") end})
    local detail=label("",13,ink,false,false,{textAlign="center"})
    makePopup("palmCamp","野外营地",{hint,detail,setup,cook,sleep},{width="85%",gap=13,onOpen=function()
        local n=Island.NearestNode()
        if E.camp(n) then
            hint:SetText("靠近篝火可以取暖、烘干")
            detail:SetText("过夜消耗 15 饱腹和 18 水分")
            setup:Hide(); cook:Show(); sleep:Show()
        else
            hint:SetText("木材 "..State.Count("wood").."/4     棕榈叶 "..State.Count("leaf").."/2")
            detail:SetText("拾取漂流木，搭好后可做饭、过夜")
            setup:Show(); cook:Hide(); sleep:Hide()
        end
    end})
end
local function height(n)
    if n.kind=="palm" then return 2.55 end
    if n.kind=="camp" or n.kind=="seal" then return 2.1 end
    if n.kind=="rock" then return 1.65 end
    return n.kind=="log" and .63 or 1.08
end
function P.loading() return R.loading end
function P.pick(x,y)
    if not P.layout or not R.camera or R.loading then return nil end
    local best,dist=nil,27^2
    for _,n in ipairs(State.data.island.nodes) do
        if not n.taken and Map.dist(n,E.player)<19 then
            local u,v=R.project(n,P.layout,height(n)*.55)
            local r=(u-x)^2+(v-y)^2
            if r<dist then best,dist=n,r end
        end
    end
    return best
end
function P.overlay(vg,l)
    if not R.camera then return end
    P.layout=l
    local x,y,w,h=l.x,l.y,l.w,l.h
    nvgSave(vg)
    if R.loading then
        nvgBeginPath(vg); nvgRect(vg,x,y,w,h)
        nvgFillColor(vg,color(0x17667b)); nvgFill(vg)
        text(vg,x+w*.5,y+h*.5,Map.name.." · 正在靠岸",20,0xffecb1)
        nvgRestore(vg)
        return
    end
    local p,t=E.player,E.time
    if DayNight.GetPhase()=="night" then
        local u,v=x+w*.5,y+h*.53
        for _,site in ipairs(Map.sites) do
            if site.camp and E.data().camps[site.id] and Map.dist(site,p)<9 then
                u,v=R.project(site,l,.38)
                break
            end
        end
        nvgBeginPath(vg); nvgRect(vg,x,y,w,h)
        nvgFillPaint(vg,nvgRadialGradient(vg,u,v,w*.13,w*.77,color(0x122155,4),color(0x102757,137)))
        nvgFill(vg)
    end
    if Map.id=="kelp_mangrove" then
        nvgBeginPath(vg); nvgRect(vg,x,y,w,h)
        nvgFillPaint(vg,nvgRadialGradient(vg,x+w*.5,y+h*.53,w*.24,w*.94,color(0xb8f7d9,0),color(0x9dddc3,152)))
        nvgFill(vg)
    elseif Map.id=="glacier_1" or Map.id=="volcano_1" then
        local cold=Map.id=="glacier_1"
        for j=1,44 do
            local px=x+(j*113.4+sin(t+j)*14+t*14)%w
            local py=y+(j*397.3+t*(cold and 47 or -68))%h
            circle(vg,px,py,1.1+j%3*.49,cold and 0xffffff or 0xffad27)
        end
    end
    if E.hurt>0 then
        nvgBeginPath(vg); nvgRect(vg,x,y,w,h)
        nvgFillColor(vg,color(0xff3118,math.floor(E.hurt*102))); nvgFill(vg)
    end
    if DayNight.rainIntensity>.06 then
        nvgBeginPath(vg)
        for i=1,math.floor(104*DayNight.rainIntensity) do
            local u,v=x+(i*137.1-t*125)%w,y+(i*341.7+t*680)%h
            nvgMoveTo(vg,u,v); nvgLineTo(vg,u-3,v+15)
        end
        nvgStrokeColor(vg,color(0xdcffff,134)); nvgStrokeWidth(vg,1.5); nvgStroke(vg)
    end
    local near=Island.NearestNode()
    if E.impact then
        local hit=E.impact
        local k=(t-hit.at)/.55
        local u,v=R.project(hit,l,.62)
        for i=1,9 do
            local a=i*2.4
            local r=k*(27+i*2)
            local size=(1-k)*(i%2==0 and 5 or 3)
            local dx,dy=u+cos(a)*r,v+sin(a)*r*.58-49*k*(1-k)
            if i%3==0 then glow(vg,dx,dy,size)
            else circle(vg,dx,dy,size,hit.kind=="spring" and 0x64f3ff or (i%2==0 and 0xffdf77 or 0xffffff)) end
        end
    end
    for _,n in ipairs(State.data.island.nodes) do
        if not n.taken and (n.x-p.x)^2+(n.y-p.y)^2<128 then
            local u,v=R.project(n,l,height(n))
            if n==near then
                text(vg,u,v-20,n.name,15,0xfff8c8,0x482916)
            elseif n.kind~="camp" or not E.camp(n) then
                glow(vg,u,v-5+sin(t*2+n.id)*3,4.8+sin(t*3+n.id)*1.2)
            end
        end
    end
    local function warning(point,radius)
        local cx,cy=R.project(point,l,.09)
        local edge=R.project({x=point.x+radius,y=point.y},l,.09)
        nvgBeginPath(vg); nvgEllipse(vg,cx,cy,edge-cx,(edge-cx)*.8)
        nvgFillColor(vg,color(0xff3714,60)); nvgFill(vg)
        nvgStrokeColor(vg,color(0xff5b26)); nvgStrokeWidth(vg,3); nvgStroke(vg)
    end
    if E.bolt then
        warning(E.bolt,E.bolt.radius)
        local bx,by=R.project(E.bolt,l,.5)
        text(vg,bx,by-60,"落雷",17,0xffda50,0x602444)
    end
    for _,c in ipairs(E.crabs) do
        if not c.dead and Map.dist(p,c)<10 then
            local u,v=R.project(c,l,1.95)
            if c.wind then
                if c.spec.attack=="rush" then
                    -- One continuous capsule projects the swept hit area.
                    local a=math.atan(c.uz,c.ux)
                    nvgBeginPath(vg)
                    for side=0,1 do
                        for j=0,12 do
                            local phi=a+pi*(.5+j/12+side)
                            local point={x=c.x+side*c.range*c.ux+cos(phi)*c.radius,
                                y=c.y+side*c.range*c.uz+sin(phi)*c.radius}
                            local px,py=R.project(point,l,.1)
                            if side+j==0 then nvgMoveTo(vg,px,py) else nvgLineTo(vg,px,py) end
                        end
                    end
                    nvgClosePath(vg); nvgFillColor(vg,color(0xff5314,51)); nvgFill(vg)
                    nvgStrokeColor(vg,color(0xff4115)); nvgStrokeWidth(vg,2.5); nvgStroke(vg)
                else warning(c.aim,c.radius) end
            end
            local status=c.wind and "快躲开" or (c.stun or 0)>.2 and "定身" or c.dotTime and "持续伤害" or c.broken and "破甲"
            local label=(c.elite and "★" or "")..c.spec.name
            text(vg,u,v-18,status or label,14,c.elite and 0xffcc49 or 0xffdf99,0x812613)
            nvgBeginPath(vg);nvgRect(vg,u-26,v-9,52,7)
            nvgFillColor(vg,color(0x441923));nvgFill(vg)
            nvgBeginPath(vg);nvgRect(vg,u-25,v-8,50*c.hp/c.maxHp,5)
            nvgFillColor(vg,color(c.elite and 0xff9629 or 0xff5355));nvgFill(vg)
        end
    end
    CombatFX.render(vg,l,E,R)
    Finds.draw(vg,l,R.project,text,glow,color)
    local goal=E.target()
    local d=E.data()
    local extra
    if Map.profile then
        if Island.NearDock() then extra=d.reward and "秘藏已取" or Map.profile.hint
        elseif d.exposure and d.exposure>0 then extra=(Map.id=="glacier_1" and "失温 " or "灼热 ")..math.floor(d.exposure).."%"
        elseif E.slow>0 then extra="移动减速"
        end
    elseif Island.NearDock() and Map.id~="near_1" and not E.voyage.log().done[Map.id] then
        extra=({wind="接力传火 · 取得西半图",reef="退潮采珠 · 取得东半图",cache="校准星盘 · 追踪秘藏"})[Map.id]
    elseif d.flame then extra="火种剩余 "..math.ceil(d.flame).." 秒"
    elseif Map.id=="reef" and not E.voyage.log().done.reef then
        local tag=near and Map.nodes[near.id].tag or goal.id
        if tag=="west" or tag=="north" or tag=="east" then
            local low,sec=E.voyage.low(d,tag)
            extra=(low and "退潮可采 " or "距退潮 ")..sec.." 秒"
        end
    elseif Map.id=="cache" and d.bearing and not E.voyage.log().done.cache and not E.goal and E.voyage.remaining(Map.id)>.25 then
        goal=d.bearing
        local r=Map.dist(p,goal)
        if r<30 then
            local px,py=R.project(p,l,.12)
            local k=(t*(1.4+3*(1-r/30)))%1
            nvgBeginPath(vg); nvgEllipse(vg,px,py,25+42*k,18+30*k)
            nvgStrokeColor(vg,color(0xffda61,math.floor(220*(1-k)))); nvgStrokeWidth(vg,3); nvgStroke(vg)
        end

        extra="移动测距 · 两米内挖掘"
    end
    local station=E.voyage.station(Map)
    if station and station==goal then
        extra="巡测 · 到站静止 "..math.ceil(3-(E.voyage.elapsed or 0)).." 秒"
    end
    local left=E.voyage.remaining(Map.id)
    if left<.25 then extra="撤离倒计时 "..math.ceil(left*600).." 秒" end
    local cx=x+w*.5
    local cy=y+math.max(160,min(h*.18,190))
    local name=(goal.name or "秘藏").."  "..math.floor(Map.dist(p,goal)+.5).."米"
    local fieldVisible=left>=.25 and not d.flame and EventView.land(vg,l,E,R,cx,cy)
    if Island.NearDock() and (not extra or math.floor(t/4)%2==1) then
        local ev=Events.land(Map)
        if ev and not ev.done then extra="岛图可追踪 · "..V.flavors[ev.kind].event end
    end
    if extra and not fieldVisible then text(vg,cx,cy+31,extra,16,0xffe86b,0x462b20) end
    Kit.Nine(vg,"hud_pill",cx-93,cy-18,186,36,1)
    if goal==d.bearing then glow(vg,cx-59,cy,7) else arrow(vg,cx-59,cy,goal.x-p.x,p.y-goal.y,9) end
    text(vg,cx+11,cy,name,15,0xfff7d1,0x5f361d)
    nvgRestore(vg)
end
return P
