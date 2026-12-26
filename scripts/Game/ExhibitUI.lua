local UI=require("urhox-libs/UI")
local Kit=require("Game/UIKit")
local C=require("Game/Config")
local S=require("Game/State")
local X=require("Game/Exhibits")
local Icons=require("Game/Icons")
local Widgets=require("Game/Widgets")
local Audio=require("Game/Audio")
local Save=require("Game/Save")
local View=UI.Widget:Extend("ShipGallery")
local G={clock=0}
local sin,cos,min,max,floor=math.sin,math.cos,math.min,math.max,math.floor
local pageSize=5
local function circle(vg,x,y,r,c)
    nvgBeginPath(vg);nvgCircle(vg,x,y,r);nvgFillColor(vg,c);nvgFill(vg)
end
local function indexOf(f,id)
    for i,item in ipairs(X.catalog[f.id]) do if item.id==id then return i end end
end
function View:Init(props)
    props.width="100%"
    props.height=196
    props.flexShrink=0
    props.onClick=function(_,ev)
        if not ev or not G.f then return end
        if G.inspect then G.inspect=nil; Audio.Play("click",.4);return end
        local best,dist=nil,36^2
        for _,v in ipairs(G.hits) do
            local r=(ev.x-v.x)^2+(ev.y-v.y)^2
            if r<dist then best,dist=v,r end
        end
        if best then
            G.select(indexOf(G.f,best.id))
            if G.f.id=="museum" then G.inspect=best.id end
        elseif G.f.id=="aquarium" and #G.f.exhibits>0 then
            local l=self:GetAbsoluteLayout()
            G.lure={x=min(.84,max(.16,(ev.x-l.x)/l.w)),y=min(.75,max(.23,(ev.y-l.y)/l.h)),at=G.clock}
            Audio.Play("splash",.38)
        end
    end
    UI.Widget.Init(self,props)
end
local bottom={fish_lobster=true,crab_lava=true}
function View:Render(vg)
    if not G.f then return end
    local f,t=G.f,G.clock
    local l=self:GetAbsoluteLayout()
    local x,y,w,h=l.x,l.y,l.w,l.h
    if w<=0 or h<=0 then return end
    local tank=f.id=="aquarium"
    nvgSave(vg)
    nvgScissor(vg,x,y,w,h)
    Kit.Draw(vg,tank and "tank_view" or "relic_view",x,y,w,h,1)
    local lure=G.lure
    local age=lure and t-lure.at or 9
    local attraction=min(1,max(0,age*1.65))*max(0,min(1,(3.6-age)*.75))
    if tank then
        for i=1,19 do
            local u=(.08+((i*7)%19)/22+.009*sin(i+t*1.8))*w
            local v=(.9-(t*(.06+(i%4)*.011)+i*.24)%.84)*h
            circle(vg,x+u,y+v,1.5+i%3,nvgRGBA(190,245,255,72))
            circle(vg,x+u-.62,y+v-.9,.9,nvgRGBA(255,255,255,191))
        end
        if age<2 then
            for i=1,8 do
                circle(vg,x+w*lure.x+sin(i*2.6)*26,y+h*lure.y-25+age*19+i*3,2.6,
                    lure.food and nvgRGBA(255,189,56,232) or nvgRGBA(194,244,255,169))
            end
        end
    end
    G.hits={}
    local selected=X.catalog[f.id][G.index].id
    local log=X.init(f)
    for i,v in ipairs(f.exhibits) do
        local u,b,size,dir
        if tank then
            local a=t*(.47+.075*(i%3))+i*2.33
            local bottomDweller=bottom[v.id]
            u=.5+.367*sin(a)
            b=bottomDweller and .81 or .21+((i*3)%5)*.132+.049*sin(t*1.3+i)
            size=min(.19*w,.35*h)*(1+.055*(log.seen[v.id] or 0))
            dir=cos(a)>0 and -1 or 1
            if attraction>0 then
                local nx=lure.x+.127*cos(i*2.5)
                dir=nx>u and -1 or 1
                u=u+(nx-u)*attraction
                b=b+(lure.y+.16*sin(i*2.5)-b)*attraction
            end
            if v.id=="fish_lantern" then dir=-dir end
        else
            u=.22+(i-1)*.28
            size=min(.237*w,.46*h)
            b=.69-size*.46/h
            dir=1
        end
        local cx,cy=x+w*u,y+h*b
        G.hits[#G.hits+1]={x=cx,y=cy,id=v.id}
        if selected==v.id then
            nvgBeginPath(vg);nvgCircle(vg,cx,cy,size*.74)
            nvgFillPaint(vg,nvgRadialGradient(vg,cx,cy,3,size*.74,nvgRGBA(255,224,108,160),nvgRGBA(255,224,108,0)))
            nvgFill(vg)
        end
        nvgSave(vg);nvgTranslate(vg,cx,cy)
        if tank then nvgRotate(vg,.068*sin(t*2+i)) end
        nvgScale(vg,dir,1)
        Icons.Draw(vg,C.Items[v.id].icon,-size/2,-size/2,size,size)
        nvgRestore(vg)
    end
    if G.inspect then
        local def=C.Items[G.inspect]
        nvgBeginPath(vg); nvgRect(vg,x,y,w,h)
        nvgFillColor(vg,nvgRGBA(8,25,36,216)); nvgFill(vg)
        local s=min(w*.43,h*.8)
        local cx,cy=x+w*.24,y+h*.51
        nvgBeginPath(vg); nvgCircle(vg,cx,cy,s*.76)
        nvgFillPaint(vg,nvgRadialGradient(vg,cx,cy,4,s*.76,nvgRGBA(255,209,106,163),nvgRGBA(219,116,37,0)));nvgFill(vg)
        Icons.Draw(vg,def.icon,cx-s/2,cy-s/2+sin(t*2)*3,s,s)
        nvgFontFace(vg,UI.Theme.FontFace and UI.Theme.FontFace("sans","normal") or "sans")
        nvgTextAlign(vg,(NVG_ALIGN_CENTER or 2)+(NVG_ALIGN_MIDDLE or 16))
        local function line(offset,size,txt,gold)
            nvgFontSize(vg,size)
            nvgFillColor(vg,gold and nvgRGBA(255,210,93,255) or nvgRGBA(255,249,223,255))
            nvgText(vg,x+w*.72,cy+offset,txt)
        end
        line(-46,19,def.name,true)
        line(-13,14,def.desc:match("^(.-) ·") or "航海遗珍")
        line(16,15,"估值 "..def.sell.." 金",true)
        line(56,13,"点画面返回")
    end
    if #f.exhibits==0 then
        Kit.Nine(vg,"hud_pill",x+w*.5-103,y+h*.44-18,206,36,1)
        nvgFontFace(vg,UI.Theme.FontFace and UI.Theme.FontFace("sans","normal") or "sans")
        nvgFontSize(vg,14);nvgTextAlign(vg,(NVG_ALIGN_CENTER or 2)+(NVG_ALIGN_MIDDLE or 16))
        nvgFillColor(vg,nvgRGBA(255,244,198,255))
        nvgText(vg,x+w*.5,y+h*.44,tank and "从下方选鱼放养" or "从下方选择遗珍上展")
    end
    nvgRestore(vg)
end

local function refresh()
    local f=G.f
    if not f then return end
    local log=X.init(f)
    local tank=f.id=="aquarium"
    local list=X.catalog[f.id]
    local from=floor((G.index-1)/pageSize)*pageSize
    local id=list[G.index].id
    local active=X.index(f,id)
    local title,count,names=X.theme(f)
    local awards=0
    for _ in pairs(log.awards) do awards=awards+1 end
    G.popup.titleLbl:SetText(tank and "海洋水族馆" or "海洋博物馆")
    G.status:SetText(string.format("%s %d/%d     主题徽章 %d/%d",tank and "放养" or "展位",#f.exhibits,X.capacity(f),awards,#X.sets[f.id]))
    G.theme:SetText(title.."  "..count.."/3"..(log.awards[title] and " · 已获章" or " · 首展 +60金"))
    G.members:SetText(names)
    G.page:SetText(string.format("藏品 %d/%d",G.index,#list))
    for i,c in ipairs(G.slots) do
        local item=list[from+i]
        c.cell:SetOpacity(item and 1 or 0)
        if item then
            local key=item.id
            local showing=X.index(f,key)
            local available=S.Count(key)
            c.icon:SetKind(C.Items[key].icon)
            c.icon:SetIconAlpha((showing or available>0) and 1 or .37)
            c.bg:SetPreset(key==id and "cell_sel" or "cell")
            c.qty:SetText(showing and (tank and "在养" or "在展") or (available>0 and "×"..min(available,999) or "未持有"))
        end
    end
    local def=C.Items[id]
    local tag=tank and list[G.index].rarity or list[G.index].tag
    G.name:SetText(def.name.." · "..tag)
    local hint=active and (tank and ("亲密 "..(log.seen[id] or 0).."/3 · 点水面引鱼") or ("展台 "..active.." · 点展品鉴赏"))
        or (S.Count(id)>0 and ("背包 ×"..S.Count(id).." · 取回无损") or (tank and "海钓、潜水或岛上搜集" or "海钓、挖沙或搜寻古船遗箱"))
    G.hint:SetText(hint)
    G.transfer:SetText(active and "取回" or (tank and "放养" or "上展"))
    G.transfer:SetVariant(active and "wood" or "gold")
    local reason=not active and (S.Count(id)<1 and "背包中没有该物品" or #f.exhibits>=X.capacity(f) and "请先取回一件展品")
    G.transfer:SetDisabled(reason~=nil and reason~=false,reason or nil)
    local coins=X.value(f)
    G.open:SetText(coins>0 and "开馆 +"..coins.."金" or (#f.exhibits==0 and "等待布展" or "今日已开馆"))
    G.open:SetDisabled(coins==0,#f.exhibits==0 and "先布置展品" or "明天可再收门票")
    G.feed:SetVisible(tank)
    if tank then
        local food=X.food()
        G.feed:SetText(f.feedTime>0 and ("饱食 "..math.ceil(f.feedTime).."秒") or (food and "喂"..C.Items[food].name.."×1" or "缺鱼食"))
        G.feed:SetDisabled(f.feedTime>0 or not food or #f.exhibits==0,f.feedTime>0 and "航行消化后再喂" or (#f.exhibits==0 and "先放入海洋生物" or "需要野果或土豆"))
    end
end
function G.select(i)
    G.inspect=nil
    G.index=i
    Audio.Play("click",.45)
    refresh()
end
function G.update(dt)
    if G.f then G.clock=G.clock+dt end
end
function G.build(make,label,open,toast,ink,getFacility,switchHall)
    local function line(s,size,h)
        return label(s,size,ink,true,false,{height=h,width="100%",textAlign="center",pointerEvents="none"})
    end
    local function row(kids,h)
        return UI.Panel({width="100%",height=h,flexShrink=0,flexDirection="row",gap=5,alignItems="center",children=kids})
    end
    local function button(id,txt,variant,fn,w)
        return Kit.Button({id=id,text=txt,variant=variant,height=40,width=w,flexGrow=w and 0 or 1,flexBasis=not w and 0 or nil,fontSize=14,paddingHorizontal=4,onClick=fn})
    end
    local function action(fn,sound)
        if not G.f or G.clock<(G.lock or 0) then return end
        local ok,msg=fn()
        if ok then
            G.inspect=nil
            G.lock=G.clock+.25
            Audio.Play(sound,.75)
            if not Save.SaveLocal() then toast("本地保存失败，请稍后手动保存","warning") else toast(msg,"success") end
        else toast(msg,"warning") end
        refresh()
    end
    local function turn(delta)
        local total=#X.catalog[G.f.id]
        G.select(((floor((G.index-1)/pageSize)+delta)%math.ceil(total/pageSize))*pageSize+1)
    end
    G.slots={}
    local cells={button("hallPrev","<","wood",function() turn(-1) end,34)}
    for i=1,pageSize do
        local c={}
        c.icon=Widgets.Icon({kind="fish_sardine",size=38})
        c.bg=Kit.NineSlice({preset="cell"})
        c.qty=label("",12,C.UIColor.text,true,true,{height=17,textAlign="center"})
        c.cell=UI.Panel({id="hallItem"..i,height=64,flexGrow=1,flexBasis=0,alignItems="center",justifyContent="center",
            onClick=function()
                local idx=floor((G.index-1)/pageSize)*pageSize+i
                if X.catalog[G.f.id][idx] then G.select(idx) end
            end,children={c.bg,c.icon,c.qty}})
        G.slots[i]=c
        cells[#cells+1]=c.cell
    end
    cells[#cells+1]=button("hallNext",">","wood",function() turn(1) end,34)
    G.status=label("",14,ink,true,false,{height=22,flexGrow=1,flexBasis=0,textAlign="center"})
    local change=button("hallSwitch","去博物馆","wood",function()
        switchHall(G.other)
    end,94)
    G.page=line("",12,18)
    G.theme=line("",15,22)
    G.members=line("",13,21)
    G.name=line("",15,23)
    G.hint=line("",12,20)
    G.transfer=button("hallTransfer","放养","gold",function()
        action(function() return X.transfer(G.f,X.catalog[G.f.id][G.index].id) end,"pickup")
    end,76)
    G.feed=button("hallFeed","投喂","wood",function()
        action(function()
            local ok,msg=X.feed(G.f)
            if ok then G.lure={x=.5,y=.4,at=G.clock,food=true} end
            return ok,msg
        end,"splash")
    end)
    G.open=button("hallOpen","开馆","gold",function() action(function() return X.open(G.f) end,"coin") end)
    local themeButton=button("hallTheme","换主题","wood",function()
        G.select(X.cycle(G.f) or G.index)
    end,79)
    local info=UI.Panel({flexGrow=1,flexBasis=0,children={G.name,G.hint}})
    local title=UI.Panel({flexGrow=1,flexBasis=0,children={G.theme,G.members}})
    local settings=button("hallManage","管理","wood",function() open("facility") end,63)
    G.popup=make("exhibit","海洋水族馆",{
        row({G.status,change},40),View({id="hallScene"}),row({title,themeButton},48),Kit.Divider(),
        G.page,row(cells,65),row({info,G.transfer},47),Kit.Divider(),row({settings,G.feed,G.open},42),
    },{width="94%",paddingHorizontal=19,gap=7,onOpen=function()
        G.f=getFacility()
        G.clock,G.lock,G.lure,G.index,G.hits,G.inspect=0,0,nil,1,{},nil
        X.init(G.f)
        G.other=nil
        for _,f in pairs(S.data.raft.facilities) do
            if f.id~=G.f.id and X.ready(f) then G.other=f;break end
        end
        change:SetVisible(G.other~=nil)
        change:SetText(G.f.id=="aquarium" and "去博物馆" or "去水族馆")
        for i,v in ipairs(X.catalog[G.f.id]) do
            if S.Count(v.id)>0 or X.index(G.f,v.id) then G.index=i;break end
        end
        refresh()
    end,onClose=function() G.f=nil end})
end
return G
