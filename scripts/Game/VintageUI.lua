local UI=require("urhox-libs/UI")
local Kit=require("Game/UIKit")
local S=require("Game/State")
local C=require("Game/Config")
local V=require("Game/Vintage")
local Sound=require("Game/Audio")
local D=require("Game/EncounterView")
local U={time=0}
local sin,cos,pi,min,max=math.sin,math.cos,math.pi,math.min,math.max
local Workshop=UI.Widget:Extend("CellarDisplay")
local refresh
local names={botany="奇花暖房",brewery="海风酿酒坊",cellar="珍酿酒窖"}
local steps={"选香","调和","封桶"}
local function text(vg,x,y,str,size)
    nvgFontFace(vg,UI.Theme.FontFace and UI.Theme.FontFace("sans","bold") or "sans")
    nvgFontSize(vg,size);nvgTextAlign(vg,(NVG_ALIGN_CENTER or 2)+(NVG_ALIGN_MIDDLE or 16))
    nvgFillColor(vg,nvgRGBA(43,23,14,255));nvgText(vg,x+1,y+1,str)
    nvgFillColor(vg,nvgRGBA(255,230,151,255));nvgText(vg,x,y,str)
end
local function art(vg,id,x,y,s,alpha)
    Kit.Draw(vg,id,x-s*.5,y-s*.5,s,s,alpha or 1)
end
local function selectKind(i)
    U.kind=i;U.confirm=nil;U.lotId=nil
    for _,v in ipairs(V.data().lots) do if v.kind==i then U.lotId=v.id end end
end
function Workshop:Init(props)
    props.width="100%";props.height=184;props.flexShrink=0
    props.onClick=function(_,e)
        if not e or not U.f or U.f.id~="cellar" then return end
        local l=self:GetAbsoluteLayout()
        local index=math.floor(((e.x-l.x)/l.w-.11)/.26)+1
        local lot=V.lot(V.data().pins[index])
        if lot then U.kind=lot.kind;U.lotId=lot.id;U.confirm=nil;refresh() end
    end
    UI.Widget.Init(self,props)
end
function Workshop:Render(vg)
    if not U.f then return end
    local l=self:GetAbsoluteLayout()
    local x,y,w,h=l.x,l.y,l.w,l.h
    if w<1 or h<1 then return end
    local f,t,q,d=U.f,U.time,U.f.job,V.data()
    local mid=x+w/2
    nvgSave(vg);nvgScissor(vg,x,y,w,h)
    Kit.Draw(vg,f.id=="botany" and "sunhouse" or "barrel_room",x,y,w,h,1)
    if f.id=="cellar" then
        for i=1,3 do
            local cx=x+w*(.24+.26*(i-1))
            local lot=V.lot(d.pins[i])
            if lot then
                local size=min(w*.246,h*.64)
                art(vg,"bottle"..lot.kind,cx,y+h*.77-size*.51,size)
                text(vg,cx,y+h*.90,V.titles[lot.rank],14)
            else
                text(vg,cx,y+h*.59,"空展位",14)
            end
        end
    else
        local size=min(h*.67,w*.32)
        local growing=f.id=="botany"
        if growing then
            size=size*(q and (.56+.44*(1-q.left/95)) or .94)
            art(vg,"bloom"..U.kind,mid,y+h*.775-size*.52,size,d.species[tostring(U.kind)] and 1 or .55)
        else
            art(vg,"bloom"..U.kind,mid-w*.24,y+h*.60,size*.57)
            art(vg,"bottle"..U.kind,mid,y+h*.77-size*.51+sin(t*2)*2,size)
            require("Game/Icons").Draw(vg,C.Items[V.flavors[U.kind].base].icon,mid+w*.24-size*.27,y+h*.6-size*.27,size*.54,size*.54)
        end
        if q then
            for i=1,12 do
                local k=(i*.31+t*.42)%1
                nvgBeginPath(vg);nvgCircle(vg,mid+sin(i*4.12+t*.4)*size*.48,y+h*(.7-.55*k),1+i%3)
                nvgFillColor(vg,nvgRGBA(255,232,126,math.floor(188*(1-k))));nvgFill(vg)
            end
            if q.left then
                local ratio=1-q.left/(growing and 95 or 45)
                nvgBeginPath(vg);nvgRoundedRect(vg,x+w*.15,y+h*.855,w*.70,8,4)
                nvgFillColor(vg,nvgRGBA(33,21,12,230));nvgFill(vg)
                nvgBeginPath(vg);nvgRoundedRect(vg,x+w*.15,y+h*.855,max(1,w*.70*ratio),8,4)
                nvgFillColor(vg,nvgRGBA(255,198,57,255));nvgFill(vg)
            else D.dial(vg,mid,y+h*.84,w*.72,V.dial(q)) end
        end
    end
    nvgRestore(vg)
end
local function lots()
    local list,idx={},1
    for _,lot in ipairs(V.data().lots) do
        if lot.kind==U.kind then
            list[#list+1]=lot
            if lot.id==U.lotId then idx=#list end
        end
    end
    return list,idx
end
local function buttonState(b,title,why)
    b:SetVisible(title~=nil)
    if title then b:SetText(title);b:SetDisabled(not not why,why) end
end
refresh=function()
    local f=U.f
    if not f then return end
    local d,q,i=V.data(),f.job,U.kind
    local info,seed=V.flavors[i],d.species[tostring(i)]
    local isCellar=f.id=="cellar"
    local plant=f.id=="botany"
    local n,count=0,0
    for j,cell in ipairs(U.cells) do
        local key=tostring(j)
        if d.species[key] then n=n+1 end
        if d.record[key] then count=count+1 end
        cell.bg:SetPreset(i==j and "cell_sel" or "cell")
        cell.icon.key=(plant and "bloom" or "bottle")..j
        cell.icon.dim=not (isCellar and d.record[key] or not isCellar and d.species[key])
        local sum=0
        if isCellar then for _,lot in ipairs(d.lots) do if lot.kind==j then sum=sum+1 end end end
        cell.qty:SetText(isCellar and ("×"..sum) or d.species[key] and ("×"..d.herbs[j]) or "未发现")
    end
    U.title:SetText(names[f.id])
    U.status:SetText("种源 "..n.."/6    酒谱 "..count.."/6    藏酒 "..#d.lots.."/24")
    U.prev:SetVisible(isCellar);U.next:SetVisible(isCellar)
    U.topic:SetVisible(isCellar);U.theme:SetVisible(isCellar);U.show:SetVisible(isCellar)
    U.claim:SetVisible(seed and (seed.held or 0)>0 or false)
    if isCellar then
        local list,j=lots()
        local lot=list[j]
        U.name:SetText(info.name..(#list>0 and ("  "..j.."/"..#list) or ""))
        U.prev:SetDisabled(#list<2,"仅有这一批");U.next:SetDisabled(#list<2,"仅有这一批")
        local pinned=lot and V.pinIndex(lot.id)
        if lot then
            U.lotId=lot.id
            U.details:SetText(string.format("第%d天 · %s · %s · 第%d号",lot.day,lot.origin,V.titles[lot.rank],lot.id))
            U.hint:SetText("陈藏 "..math.floor(lot.age).."/900秒  ·  最高 "..V.titles[d.record[tostring(i)] or lot.rank])
        else
            U.details:SetText("从"..info.event.."取得"..info.plant)
            U.hint:SetText(d.record[tostring(i)] and ("历史最高 · "..V.titles[d.record[tostring(i)]]) or "在酿酒坊装瓶后收入酒窖")
        end
        buttonState(U.main,pinned and "撤下" or "上架",not lot and "还没有这款酒")
        buttonState(U.alt,lot and (U.confirm==lot.id and "确认出售" or "售 "..V.price(lot).."金") or nil,pinned and "先撤下展品")
        local s=V.suites[U.suite]
        U.topic:SetText(s[1].." · "..(d.awards[s[1]] and "已获章" or "首展120金 + 精钢×2"))
        U.theme:SetText(V.flavors[s[2]].name.." · "..V.flavors[s[3]].name.." · "..V.flavors[s[4]].name)
        U.show:SetDisabled(d.awards[s[1]]==true,"已获此章")
    else
        U.name:SetText(plant and info.plant or info.name)
        U.details:SetText((i<=3 and "海上" or "岛上").." · "..info.event.." · "..info.plant.." ×"..d.herbs[i])
        if plant then
            local ready=q and q.left<=0
            U.hint:SetText(q and (ready and "花已盛开，可采收" or ("还有 "..math.ceil(q.left).." 秒 · "..(q.fed and "已施肥" or "施肥提速并增产"))) or
                (seed and ("采自"..seed.origin.." · 浇水繁育，种源永久保留") or "先完成该奇遇，解锁种源"))
            buttonState(U.main,ready and "采收" or q and "生长中" or "浇水×1",not seed and "尚未获得种源" or q and not ready and "正在生长")
            buttonState(U.alt,q and not q.fed and not ready and "施肥 · 叶×2" or nil)
            if not q and seed then U.details:SetText(info.plant.." ×"..d.herbs[i].." · 淡水杯 "..S.Count("cup_freshwater").."/1") end
        elseif q then
            if q.left then
                U.details:SetText((q.left>0 and ("封桶 "..math.ceil(q.left).."秒") or "可装瓶").." · "..V.titles[V.rank(q)])
                U.hint:SetText(d.itinerary>q.trip and "已有远航加成 · 品质 +1" or "装瓶前探索另一岛地标可加一星")
                buttonState(U.main,"装瓶",q.left>0 and "封桶尚未完成")
            else
                U.details:SetText(steps[q.step].." "..q.step.."/3 · 金区命中 "..q.hits.." 次")
                U.hint:SetText("指针进入金色区域时按下，每次命中加一星")
                buttonState(U.main,steps[q.step])
            end
            buttonState(U.alt,nil)
        else
            U.hint:SetText(C.Items[info.base].name.." "..S.Count(info.base).."/1 · 玻璃 "..S.Count("glass").."/1 · 花材 1 份")
            buttonState(U.main,"开始调酿",d.herbs[i]<1 and "需要"..info.plant)
            buttonState(U.alt,nil)
        end
    end
end
local Mini=UI.Widget:Extend("VintageIcon")
function Mini:Init(props) UI.Widget.Init(self,props) end
function Mini:Render(vg)
    local l=self:GetAbsoluteLayout()
    if self.key then Kit.Draw(vg,self.key,l.x,l.y,l.w,l.h,self.dim and .33 or 1) end
end
function U.update(dt)
    if not U.f then return end
    U.time=U.time+dt
    local q=U.f.job
    if q then
        if not q.left then q.t=q.t+dt
        else
            local before=math.ceil(q.left)
            q.left=max(0,q.left-dt)
            if math.ceil(q.left)~=before then refresh() end
        end
    end
end
function U.present(lot,card)
    U.last=lot.kind
    card({tier=lot.rank>=4 and 4 or 3,stars=lot.rank,ribbon="珍酿入窖",name=V.flavors[lot.kind].name,
        note=V.titles[lot.rank].." · 第"..lot.id.."号 · "..lot.origin,
        drawArt=function(vg,x,y,w,h) Kit.Draw(vg,"bottle"..lot.kind,x,y,w,h,1) end})
end
function U.build(make,label,open,toast,ink,current,switch,card)
    local function line(size,h)
        return label("",size,ink,true,false,{width="100%",height=h,textAlign="center",pointerEvents="none"})
    end
    local function row(kids,h)
        return UI.Panel({width="100%",height=h or 40,flexShrink=0,flexDirection="row",alignItems="center",gap=5,children=kids})
    end
    local function btn(id,txt,fn,width,gold)
        return Kit.Button({id="vt"..id,text=txt,variant=gold and "gold" or "wood",height=38,width=width,flexGrow=width and 0 or 1,flexBasis=not width and 0 or nil,fontSize=14,paddingHorizontal=4,onClick=fn})
    end
    local function apply(action)
        if not U.f or U.time<U.lock then return end
        local ok,msg,lot=action()
        U.lock=U.time+.21
        Sound.Play(ok and "pickup" or "deny",.7)
        if lot then
            U.present(lot,card)
        else toast(msg,ok and "success" or "warning") end
        refresh()
    end
    local tabs={}
    for _,id in ipairs({"botany","brewery","cellar"}) do
        tabs[#tabs+1]=btn(id,names[id],function()
            if U.f.id==id then return end
            for _,f in pairs(S.data.raft.facilities) do
                if f.id==id and V.valid(f) then switch(f);return end
            end
            toast("请先建造或修复"..names[id],"warning")
        end)
    end
    U.tabs=tabs;U.status=line(14,22)
    U.cells={}
    local list={}
    for j=1,6 do
        local icon=Mini({width=42,height=42,pointerEvents="none"})
        local c={icon=icon,bg=Kit.NineSlice({preset="cell"}),qty=label("",11,C.UIColor.text,true,true,{height=16,textAlign="center"})}
        list[j]=UI.Panel({id="vtItem"..j,height=67,flexGrow=1,flexBasis=0,alignItems="center",justifyContent="center",
            children={c.bg,icon,c.qty},onClick=function()
                if U.f.job then toast("请先完成当前批次");return end
                selectKind(j);refresh()
            end})
        U.cells[j]=c
    end
    local function turn(delta)
        local list,j=lots()
        if #list>0 then U.lotId=list[(j-1+delta)%#list+1].id;U.confirm=nil;refresh() end
    end
    U.prev=btn("Prev","<",function()turn(-1)end,41)
    U.next=btn("Next",">",function()turn(1)end,41)
    U.name=label("",17,ink,true,false,{flexGrow=1,flexBasis=0,height=28,textAlign="center"})
    U.details=line(14,23);U.hint=line(13,22);U.topic=line(13,21);U.theme=line(13,22)
    U.main=btn("Main","调酿",function()
        local f=U.f
        U.confirm=nil
        if f.id=="botany" then apply(function()return V.grow(f,U.kind)end)
        elseif f.id=="cellar" then apply(function()return V.pin(f,U.lotId)end)
        elseif not f.job then apply(function()return V.start(f,U.kind)end)
        elseif not f.job.left then apply(function()return V.press(f)end)
        else apply(function()return V.bottle(f)end) end
    end,nil,true)
    U.alt=btn("Alt","施肥",function()
        if U.f.id=="botany" then apply(function()return V.grow(U.f,U.kind)end)
        elseif U.confirm~=U.lotId then U.confirm=U.lotId;refresh()
        else
            apply(function()
                local ok,msg=V.sell(U.f,U.lotId)
                if ok then selectKind(U.kind) end
                return ok,msg
            end)
        end
    end)
    U.claim=btn("Claim","取寄存",function()apply(function()return V.claim(U.kind)end)end,72)
    U.show=btn("Show","办展",function()apply(function()return V.show(U.f,U.suite)end)end,nil,true)
    U.suiteRow=row({btn("NextSet","换主题",function()U.suite=U.suite%#V.suites+1;refresh()end),U.show})
    local manage=btn("Manage","管理",function()open("facility")end,65)
    U.popup=make("vintage","海风酿酒坊",{row(tabs),U.status,Workshop({}),row(list,67),row({U.prev,U.name,U.next}),
        U.details,U.hint,row({manage,U.claim,U.alt,U.main}),U.topic,U.theme,U.suiteRow},
        {width="94%",paddingHorizontal=18,gap=5,onOpen=function()
            U.f=current()
            U.suite=U.suite or 1
            U.lock=0;U.time=0
            U.suiteRow:SetVisible(U.f.id=="cellar")
            for i,id in ipairs({"botany","brewery","cellar"}) do U.tabs[i]:SetVariant(U.f.id==id and "gold" or "wood") end
            selectKind(U.f.job and U.f.job.i or U.last or 1)
            refresh()
        end,onClose=function() U.last=U.kind;U.f=nil end})
    U.title=U.popup.titleLbl
end
return U
