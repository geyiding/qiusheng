local UI=require("urhox-libs/UI")
local Kit=require("Game/UIKit")
local Widgets=require("Game/Widgets")
local Icons=require("Game/Icons")
local S=require("Game/State")
local C=require("Game/Config")
local A=require("Game/Arsenal")
local E=require("Game/PalmExpedition")
local W=require("Game/World")
local Audio=require("Game/Audio")
local U={clock=0}
local skillArt={axe="spin",knife="cut",spear="pierce",trident="pierce",hammer="smash",bow="volley",
    crossbow="volley",pistol="blast",shotgun="blast",staff="frost",whip="smash"}
local refresh
local function selected() return A.list[U.index] end
local function pinned(id)
    for _,key in ipairs(A.data().pins) do if key==id then return true end end
end
local function set(btn,label,reason)
    btn:SetVisible(label~=nil)
    if label then btn:SetText(label);btn:SetDisabled(not not reason,reason or nil) end
end
local function cost(items)
    if not items then return "" end
    local parts={}
    for _,v in ipairs(items) do
        parts[#parts+1]=C.Items[v[1]].name..math.min(S.Count(v[1]),999).."/"..v[2]
    end
    return table.concat(parts,"  ")
end
local stationSound={smithy="forge",armory="case",ammo_bench="crossbow",arms_hall="glass"}
local function notice(ok,msg)
    if msg then U.hud.Toast(msg,ok and "success" or "warning") end
    Audio.Play(ok and (stationSound[U.mode] or "equip") or "deny",.68)
end
local Stage=UI.Widget:Extend("WeaponStage")
function Stage:Init(props)
    props.height=157;props.width="100%";props.flexShrink=0
    props.onClick=function(_,ev)
        if U.mode~="arms_hall" or not ev then return end
        local l=self:GetAbsoluteLayout()
        local index=math.floor(((ev.x-l.x)/l.w-.08)/.28)+1
        local w=A.byId[A.data().pins[index]]
        if w then U.index=w.index;refresh() end
    end
    UI.Widget.Init(self,props)
end
function Stage:Render(vg)
    local l=self:GetAbsoluteLayout()
    if l.w<1 or l.h<1 then return end
    local x,y,w,h=l.x,l.y,l.w,l.h
    local display=U.mode=="arms_hall"
    Kit.Draw(vg,display and "relic_view" or "barrel_room",x,y,w,h,1)
    if display then
        for i=1,3 do
            local weapon=A.byId[A.data().pins[i]]
            if weapon and A.owns(weapon) then
                local size=math.min(w*.24,h*.62)
                Icons.Draw(vg,weapon.icon,x+w*(.22+(i-1)*.28)-size*.5,y+h*.69-size,size,size)
            end
        end
    else
        local icon=U.mode=="ammo_bench" and "arm_"..A.ammo[U.ammoIndex].id or selected().icon
        local size=math.min(h*.86,w*.38)
        local cx,cy=x+w*.5,y+h*.45+math.sin(U.clock*2)*2
        nvgBeginPath(vg);nvgCircle(vg,cx,cy,size*.68)
        nvgFillPaint(vg,nvgRadialGradient(vg,cx,cy,5,size*.68,nvgRGBA(251,196,84,170),nvgRGBA(248,135,36,0)));nvgFill(vg)
        Icons.Draw(vg,icon,cx-size/2,cy-size/2,size,size)
        for j,id in ipairs(A.data().slots) do
            local px=x+w*(j==1 and .24 or .76)
            local sz=math.min(h*.36,w*.17)
            Icons.Draw(vg,A.byId[id].icon,px-sz*.5,y+h*.4,sz,sz,j==A.data().active and 1 or .62)
        end
    end
end
local function station()
    if W.mode=="ocean" and A.ready(U.f,U.mode) then return U.f end
end
function U.open(f)
    U.f=f
    U.mode=f and f.id or "kit"
    U.index=A.current().index
    if f and f.id=="armory" then
        for i,w in ipairs(A.list) do if not A.owns(w) and S.HasCost(w.cost) then U.index=i;break end end
    end
    U.ammoIndex=1;U.rune=A.current().element=="fire" and 2 or 1;U.lock=0
    U.hud.OpenPopup("arsenal")
end
local function switchMode(id)
    if id==U.mode then return end
    if id=="kit" then U.f=nil
    elseif W.mode~="ocean" then notice(false,"返回船上使用"..A.stations[id]);return
    else
        local found
        for _,f in pairs(S.data.raft.facilities) do
            if A.ready(f,id) then found=f;break end
        end
        if not found then notice(false,"请先建造或修复"..A.stations[id]);return end
        U.f=found
    end
    U.mode=id
    if id=="smithy" and selected().element==A.runes[U.rune].id then U.rune=U.rune%3+1 end
    refresh()
end
local function perform(fn)
    if U.clock<U.lock then return end
    U.lock=U.clock+.22
    local ok,msg=fn()
    notice(ok,msg)
    refresh()
end
local function equip(slot) perform(function()return A.equip(selected(),slot)end) end
local function act()
    local w=selected()
    if U.mode=="kit" then equip(1);return end
    if not station() then notice(false,"设施不可用");return end
    perform(function()
        if U.mode=="armory" then return A.craft(U.f,w)
        elseif U.mode=="smithy" then return A.upgrade(U.f,w)
        elseif U.mode=="arms_hall" then return A.pin(U.f,w)
        else return A.load(U.f,A.ammo[U.ammoIndex]) end
    end)
end
local tabs={{"kit","装备"},{"armory","制作"},{"smithy","强化"},{"ammo_bench","弹药"},{"arms_hall","陈列"}}
refresh=function()
    local w,d=selected(),A.data()
    local ammo=U.mode=="ammo_bench"
    local owned=A.owns(w)
    local total=0
    for _,v in ipairs(A.list) do if A.owns(v) then total=total+1 end end
    local page=math.floor((U.index-1)/10)
    U.popup.titleLbl:SetText(A.stations[U.mode] or "随身武库")
    for j,t in ipairs(tabs) do U.tabs[j]:SetVariant(t[1]==U.mode and "gold" or "wood") end
    U.stats:SetText("图鉴 "..total.."/"..#A.list.."    主 "..A.byId[d.slots[1]].name.."    副 "..A.byId[d.slots[2]].name)
    U.row2:SetVisible(not ammo)
    U.page:SetVisible(not ammo)
    U.page:SetText(page==0 and "进阶 ›" or "‹ 基础")
    for i,c in ipairs(U.cells) do
        local v=ammo and A.ammo[i] or A.list[page*10+i]
        c.btn:SetVisible(not ammo or i<=4)
        if v and (not ammo or i<=4) then
            local on=ammo and i==U.ammoIndex or not ammo and w==v
            c.bg:SetPreset(on and "cell_sel" or "cell")
            c.icon:SetKind(ammo and "arm_"..v.id or v.icon)
            c.icon:SetIconAlpha((ammo or A.owns(v) or on) and 1 or .55)
            local msg=ammo and "×"..d.ammo[v.id] or (not A.owns(v) and "未造" or (v.id==d.slots[d.active] and "手持" or pinned(v.id) and "展出" or "+"..(d.plus[v.id] or 0)))
            c.tag:SetText(msg)
        end
    end
    set(U.aux,nil);set(U.other,nil)
    U.manage:SetVisible(U.f~=nil)
    if ammo then
        local r=A.ammo[U.ammoIndex]
        U.name:SetText(r.name.." ×"..r.n)
        U.details:SetText(r.desc)
        local base=(r.id=="fire" or r.id=="arrow") and "arrow" or "round"
        U.effect:SetText("优先使用"..(d.special[base] and "特殊弹药" or "普通弹药").." · 用尽自动换弹")
        U.cost:SetText(cost(r.cost))
        U.hint:SetText("每次射击消耗 1 份，技能齐射也只消耗 1 份")
        set(U.main,"制作",not S.HasCost(r.cost) and "弹药材料不足")
        set(U.aux,"换弹种")
        return
    end
    local level=d.plus[w.id] or 0
    local rune=""
    for _,v in ipairs(A.runes) do if v.id==d.runes[w.id] then rune=" · "..v.name end end
    U.name:SetText(w.name.." +"..level.." · "..A.grades[A.grade(w)]..rune)
    U.details:SetText(string.format("攻击 %d   射程 %.1f米   间隔 %.2f秒   暴击 %d%%",A.power(w),w.range,w.delay,w.crit))
    U.effect:SetText(w.skill.." · "..w.desc)
    U.cost:SetText(owned and "已收录" or cost(w.cost))
    U.hint:SetText(w.part and ("图纸与材料 · "..A.sites[w.part]) or (owned and "主副手可在登岛时快速切换" or "基础图纸 · 在武器工坊制作"))
    local missing=not owned and "请先制作该武器"
    if U.mode=="kit" then
        if owned then
            local mag=A.magazine(w)
            if mag then
                for _,v in ipairs(A.ammo) do if v.id==mag then U.cost:SetText(v.name.." 余 "..d.ammo[mag].." · 弹药台补充") end end
            end
        end
        set(U.main,"装备主手",missing);set(U.aux,"装备副手",missing)
    elseif U.mode=="armory" then
        set(U.main,owned and "已制作" or "制作",owned and "已有这件武器" or not S.HasCost(w.cost) and "制作材料不足")
        if owned then set(U.aux,"装备主手");set(U.other,"装备副手") end
    elseif U.mode=="smithy" then
        local need=A.forgeCost(w)
        U.cost:SetText(level==5 and "已达强化上限" or ("强化 · "..cost(need)))
        set(U.main,level==5 and "满级" or "强化",missing or level==5 and "强化已满" or not S.HasCost(need) and "强化材料不足")
        if level>=3 then
            local v=A.runes[U.rune]
            U.hint:SetText("替换为"..v.name.." · "..C.Items[v.part].name.." "..S.Count(v.part).."/1")
            set(U.aux,"换属性")
            set(U.other,"镶嵌",missing or (v.id==w.element or v.id==d.runes[w.id]) and "已有相同属性" or S.Count(v.part)<1 and "缺少"..C.Items[v.part].name)
        else U.hint:SetText("强化到 +3 提升品质，可镶嵌烈焰、冰霜或虹吸") end
    else
        U.cost:SetText("陈列 "..#d.pins.."/3 · 展品可继续随身使用")
        U.hint:SetText("点展品查看属性，选武器换展")
        set(U.main,pinned(w.id) and "撤下" or "陈列",missing)
    end
end
function U.build(hud,make,label,openFacility,ink)
    U.hud=hud
    local function line(size,h)
        return label("",size,ink,true,false,{width="100%",height=h,textAlign="center",pointerEvents="none"})
    end
    local function row(kids,h)
        return UI.Panel({width="100%",height=h,flexDirection="row",gap=5,alignItems="center",flexShrink=0,children=kids})
    end
    local function btn(id,title,fn,w)
        return Kit.Button({id="arms"..id,text=title,width=w,height=39,fontSize=14,variant=id=="Main" and "gold" or "wood",paddingHorizontal=3,flexGrow=w and 0 or 1,flexBasis=not w and 0 or nil,onClick=fn})
    end
    U.tabs={}
    for i,t in ipairs(tabs) do U.tabs[i]=btn(t[1],t[2],function() switchMode(t[1]) end) end
    U.stats=line(13,22)
    U.cells={}
    local rows={{},{}}
    for i=1,10 do
        local c={bg=Kit.NineSlice({preset="cell"}),icon=Widgets.Icon({kind="arm_axe",size=44}),tag=label("",11,C.UIColor.text,true,true,{height=16,textAlign="center"})}
        c.btn=UI.Panel({id="armsItem"..i,height=67,flexGrow=1,flexBasis=0,alignItems="center",justifyContent="center",
            onClick=function()
                if U.mode=="ammo_bench" then U.ammoIndex=i else U.index=math.floor((U.index-1)/10)*10+i end
                refresh()
            end,children={c.bg,c.icon,c.tag}})
        U.cells[i]=c
        table.insert(rows[i<=5 and 1 or 2],c.btn)
    end
    U.row2=row(rows[2],68)
    U.page=btn("Page","进阶",function() U.index=U.index<=10 and 11 or 1;refresh() end,76)
    U.name=label("",16,ink,true,false,{flexGrow=1,flexBasis=0,height=25,textAlign="center"})
    U.details=line(13,22);U.effect=line(13,22);U.cost=line(13,24);U.hint=line(13,22)
    U.manage=btn("Manage","管理",function()openFacility(U.f) end,61)
    U.main=btn("Main","制作",act)
    U.aux=btn("Aux","副手",function()
        if U.mode=="kit" then equip(2)
        elseif U.mode=="smithy" then U.rune=U.rune%3+1;refresh()
        elseif U.mode=="ammo_bench" then
            local base=U.ammoIndex%2==1 and "arrow" or "round"
            local d=A.data()
            d.special[base]=not d.special[base];S.Emit("palmSave");refresh()
        else equip(1) end
    end)
    U.other=btn("Other","副手",function()
        if U.mode=="smithy" then perform(function() return A.inlay(station(),selected(),A.runes[U.rune]) end)
        else equip(2) end
    end)
    U.popup=make("arsenal","随身武库",{row(U.tabs,40),U.stats,Stage({}),row(rows[1],68),U.row2,
        row({U.name,U.page},41),U.details,U.effect,Kit.Divider(),U.cost,U.hint,row({U.manage,U.aux,U.other,U.main},41)},
        {width="94%",paddingHorizontal=17,gap=5,onOpen=refresh})
end
local function active()
    return W.OnPalm() and E.player and not U.hud.IsBlocking() and not S.data.dead
end
local function actCombat(skill,quiet)
    if not active() then return end
    local ok,reason=E.strike(skill)
    if not ok and not quiet then
        if reason=="far" then U.hud.Toast("射程内没有可命中的目标")
        elseif reason=="empty" then U.hud.Toast("弹药用尽，切换武器","warning") end
    end
end
local function dodge()
    if active() then E.dodge(U.hud.GetMove()) end
end
local function switch()
    if not active() then return end
    local ok,msg=A.switch()
    if not ok then U.open(nil) else Audio.Play("equip",.6) end
end
local function release(ev)
    if not ev or not ev.pointerId or ev.pointerId==U.pointer then
        U.pointer=nil;U.held=false
    end
end
local Strike=UI.Widget:Extend("IslandAttack")
function Strike:Init(props)
    props.onPointerDown=function(ev)
        if not active() or U.held then return end
        U.held=true;U.pointer=ev and ev.pointerId
        U.lastDown=U.clock
        actCombat(false,false)
    end
    props.onPointerUp=release
    props.onPointerCancel=release
    props.onPointerLeave=release
    props.onClick=function()
        if not U.lastDown then actCombat(false,false) end
        U.lastDown=nil
    end
    UI.Widget.Init(self,props)
end
function Strike:Render(vg)
    if not W.OnPalm() then return end
    local l=self:GetAbsoluteLayout()
    local size=math.min(l.w,l.h)
    local cx,cy=l.x+l.w/2,l.y+l.h/2
    if U.held then size=size*.93 end
    Kit.Draw(vg,"round_gold",cx-size*.5,cy-size*.5,size,size,1)
    local w=A.current()
    Icons.Draw(vg,w.icon,cx-size*.315,cy-size*.315,size*.63,size*.63,1)
    local cd=E.combat and E.combat.cd or 0
    if cd>0 then
        nvgBeginPath(vg)
        nvgArc(vg,cx,cy,size*.42,-math.pi*.5,math.pi*(2*math.min(1,cd/w.delay)-.5),NVG_CW or 2)
        nvgStrokeWidth(vg,4);nvgStrokeColor(vg,nvgRGBA(84,36,22,205));nvgStroke(vg)
    end
end
function U.pad(label,interact,primary)
    U.buttons={}
    local kids={}
    local function add(name,kind,title,x,y,size,action)
        local icon
        if name=="attack" then
            icon=Strike({id="attackHold",width=size,height=size,pointerEvents="auto"})
        else
            icon=Widgets.RoundButton({id="fight_"..name,kind=kind,size=size,onClick=action})
        end
        local caption=label(title,13,C.UIColor.text,true,true,{height=19,pointerEvents="none",marginTop=-6,textAlign="center"})
        local col=UI.Panel({position="absolute",right=x,bottom=y,alignItems="center",width=size+8,pointerEvents="box-none",children={icon,caption}})
        U.buttons[name]={icon=icon,label=caption,col=col,kind=kind,title=title}
        kids[#kids+1]=col
    end
    add("attack",nil,"攻击",0,0,93)
    add("skill","arm_storm","技能",101,4,65,function() actCombat(true,false) end)
    add("roll","hiking_boot","翻滚",177,5,60,dodge)
    add("action","hand","采集",5,111,63,function() if active() then primary() end end)
    add("switch","arm_axe","切换",84,94,56,switch)
    add("map","compass","岛图",6,193,52,function() if active() then interact() end end)
    add("bag","bag","背包",77,177,49,function() if active() then U.hud.OpenPopup("bag") end end)
    add("kit","armory","武库",149,153,49,function() if active() then U.open(nil) end end)
    U.panel=UI.Panel({position="absolute",right=9,bottom=18,width=253,height=265,pointerEvents="box-none",visible=false,children=kids})
    if UI.Input and UI.Input.On then
        UI.Input.On("PointerUp",release)
        pcall(function() UI.Input.On("PointerCancel",release) end)
    end
    return U.panel
end
local function paint(key,kind,title,dim)
    local c=U.buttons[key]
    if c.kind~=kind then c.icon:SetKind(kind);c.kind=kind end
    if c.title~=title then c.label:SetText(title);c.title=title end
    if c.icon.SetDim then c.icon:SetDim(dim==true) end
end
function U.update(dt)
    U.clock=U.clock+dt
    local island=W.OnPalm()
    if U.session~=E.combat then
        release();U.session=E.combat;U.lastDown=nil
    end
    if U.panel:IsVisible()~=island then
        U.panel:SetVisible(island)
        U.hud.seaActions:SetVisible(not island)
    end
    if not active() then release();return end
    local b=E.combat
    if input then
        if KEY_Q and input:GetKeyPress(KEY_Q) then switch() end
        if KEY_R and input:GetKeyPress(KEY_R) then U.open(nil);return end
        if KEY_L and input:GetKeyPress(KEY_L) then dodge() end
        if KEY_K and input:GetKeyPress(KEY_K) then actCombat(true,false) end
    end
    if U.held or (input and KEY_J and input:GetKeyDown(KEY_J)) then actCombat(false,true) end
    local w,d=A.current(),A.data()
    local ammo=A.magazine(w)
    local mark=ammo and ({arrow="箭",round="弹",fire="火箭",shock="雷弹"})[ammo]
    paint("attack",nil,ammo and (mark.." "..d.ammo[ammo]) or "攻击")
    paint("roll","arm_dodge",b.roll>0 and string.format("%.1f秒",b.roll) or "翻滚",b.roll>0)
    paint("skill","arm_"..skillArt[w.kind],b.skill>0 and string.format("%.1f秒",b.skill) or w.skill,b.skill>0)
    local other=d.slots[3-d.active]
    paint("switch",other==w.id and "arm_swap" or A.byId[other].icon,other==w.id and "配装" or "切换")
    local _,title,icon,ready=W.GetPrimaryAction()
    paint("action",icon,title)
    local _,name,symbol=W.GetInteractAction()
    paint("map",symbol,name)
    U.buttons.action.icon:SetGlow(ready)
    U.buttons.action.icon:Step(dt)
end
return U
