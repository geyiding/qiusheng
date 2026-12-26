-- Island navigation and actions use the game's existing wood skin and popup stack.
local UI=require("urhox-libs/UI")
local Kit=require("Game/UIKit")
local State=require("Game/State")
local E=require("Game/PalmExpedition")
local Map=E.map
local R=require("Game/PalmScene")
local Island=require("Game/Island")
local DayNight=require("Game/DayNight")
local P={}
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
            local r=min(dx*dx+dy*dy,(dx-offsets[i][1])^2+(dy-offsets[i][2])^2)
            if r<dist then best,dist=i,r end
        end
        if best then props.selectSite(best) end
    end
end
function Chart:Render(vg)
    local l=self:GetAbsoluteLayout()
    local x,y,s=chartPos(l)
    local d=State.data.island.palm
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
        nvgClosePath(vg); nvgFillColor(vg,color(pair[2])); nvgFill(vg)
    end
    nvgBeginPath(vg); nvgEllipse(vg,x-12*s,y-4*s,10*s,8*s)
    nvgFillColor(vg,color(0x40c9cd)); nvgFill(vg)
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
        text(vg,u+offsets[i][1],w+offsets[i][2],v.name,13,0xfff8de,0x3b3327)
    end
    local p=E.player
    arrow(vg,x+p.x*s,y-p.y*s,cos(p.face),-sin(p.face),10)
    text(vg,l.x+23,l.y+21,"北",14,0xffffff)
    nvgRestore(vg)
end
function P.build(makePopup,label,close,toast,ink)
    local notes=label("",14,ink,true,false,{textAlign="center",height=22})
    local chart=Chart({selectSite=function(i)
        E.goal=i
        close()
        toast("已标记 · "..Map.sites[i].name,"success")
    end})
    makePopup("palmMap","椰林浅滩",{
        notes,chart,
        label("点地名指路 · 金箭头是你",14,ink,true,false,{textAlign="center"}),
        label("沉船湾与瞭望峰各藏着一枚潮印",13,ink,false,false,{textAlign="center"}),
        Kit.Button({text="指向码头",variant="gold",height=41,onClick=function() E.goal=1; close() end}),
    },{width="90%",gap=8,onOpen=function()
        local seen=0
        for _,v in ipairs(Map.sites) do if State.data.island.palm.seen[v.id] then seen=seen+1 end end
        notes:SetText("足迹 "..seen.."/8     潮印 "..E.seals().."/2     "..(State.data.island.palm.vault and "秘藏已取" or "北上寻宝"))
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
        text(vg,x+w*.5,y+h*.5,"椰林浅滩 · 正在靠岸",20,0xffecb1)
        nvgRestore(vg)
        return
    end
    local p,t=E.player,E.time
    if DayNight.GetPhase()=="night" then
        local u,v=x+w*.5,y+h*.53
        for _,site in ipairs(Map.sites) do
            if site.camp and State.data.island.palm.camps[site.id] and Map.dist(site,p)<9 then
                u,v=R.project(site,l,.38)
                break
            end
        end
        nvgBeginPath(vg); nvgRect(vg,x,y,w,h)
        nvgFillPaint(vg,nvgRadialGradient(vg,u,v,w*.13,w*.77,color(0x122155,4),color(0x102757,137)))
        nvgFill(vg)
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
    local enemy=E.enemy()
    local near=not enemy and Island.NearestNode()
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
    for _,c in ipairs(E.crabs) do
        if not c.dead and Map.dist(p,c)<8 then
            local u,v=R.project(c,l,1.2)
            if c.wind then
                local cx,cy=R.project(c,l,.08)
                local edge=R.project({x=c.x+2.35,y=c.y},l,0)
                nvgBeginPath(vg); nvgEllipse(vg,cx,cy,edge-cx,(edge-cx)*.8)
                nvgFillColor(vg,color(0xff3714,53)); nvgFill(vg)
                nvgStrokeColor(vg,color(0xff5b26)); nvgStrokeWidth(vg,3); nvgStroke(vg)
            end
            text(vg,u,v-20,c.wind and "快躲开" or (c.hp==1 and "再击一次" or "岩蟹"),14,0xffdf99,0x812613)
        end
    end
    local goal=E.target()
    local cx=x+w*.5
    local cy=y+math.max(160,min(h*.18,190))
    local name=goal.name.."  "..math.floor(Map.dist(p,goal)+.5).."米"
    Kit.Nine(vg,"hud_pill",cx-93,cy-18,186,36,1)
    arrow(vg,cx-59,cy,goal.x-p.x,p.y-goal.y,9)
    text(vg,cx+11,cy,name,15,0xfff7d1,0x5f361d)
    nvgRestore(vg)
end
return P
