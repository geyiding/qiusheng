local Room=require("Game/Venue")
local Kit=require("Game/UIKit")
local S=require("Game/State")
local C=require("Game/Config")
local V=require("Game/Vintage")
local Sound=require("Game/Audio")
local U={time=0}
local sin,cos,pi,min,max=math.sin,math.cos,math.pi,math.min,math.max
local names={botany="奇花暖房",brewery="海风酿酒坊",cellar="珍酿酒窖"}
local steps={"选香","调和","封桶"}
local function choose(i)
    U.kind,U.confirm,U.lotId=i,nil,nil
    for _,lot in ipairs(V.data().lots) do if lot.kind==i then U.lotId=lot.id end end
end
local function batch(lot)
    U.kind,U.lotId,U.confirm=lot.kind,lot.id,nil
end
local function progress(r,y,ratio,x,w)
    local v=r.vg_
    x,w=x or 65,w or 230
    nvgBeginPath(v);nvgRoundedRect(v,x,y,w,10,5)
    nvgFillColor(v,nvgRGBA(22,14,9,225));nvgFill(v)
    nvgBeginPath(v);nvgRoundedRect(v,x+2,y+2,max(1,(w-4)*ratio),6,3)
    nvgFillColor(v,nvgRGBA(255,201,69,255));nvgFill(v)
end
local function dial(r,y,radius,q)
    local v=r.vg_
    local cursor,c,w=V.dial(q)
    local function angle(t) return pi*(1.05+.9*t) end
    local function arc(rad,thick,a,b,col)
        nvgBeginPath(v);nvgArc(v,180,y,rad,angle(a),angle(b),NVG_CW or 2)
        nvgStrokeWidth(v,thick);nvgStrokeColor(v,col);nvgStroke(v)
    end
    local function pointer(t,lo,hi,width,col)
        local a=angle(t)
        nvgBeginPath(v);nvgMoveTo(v,180+cos(a)*lo,y+sin(a)*lo)
        nvgLineTo(v,180+cos(a)*hi,y+sin(a)*hi)
        nvgStrokeWidth(v,width);nvgStrokeColor(v,col);nvgStroke(v)
    end
    arc(radius,44,0,1,nvgRGBA(73,31,11,255))
    arc(radius,39,0,1,nvgRGBA(244,170,47,255))
    arc(radius,33,0,1,nvgRGBA(33,53,57,255))
    arc(radius,32,c-w,c+w,nvgRGBA(255,205,43,255))
    for i=0,40 do
        local major=i%5==0
        pointer(i/40,radius+(major and -3 or 6),radius+14,major and 2 or 1,nvgRGBA(255,245,183,252))
    end
    pointer(cursor,0,radius+13,7,nvgRGBA(77,16,8,255))
    pointer(cursor,0,radius+13,4,nvgRGBA(255,68,32,255))
    r:art("round_gold",180,y,28)
end
local function brewery(r,h,d,q,i,info)
    local brewing=q and not q.left
    local stage=q and min(3,q.step) or 0
    for j=1,3 do
        local x=180+92*(j-2)
        if stage==j then
            Kit.Nine(r.vg_,"btn_gold",x-42,77,84,34,1)
            r:txt(x,93,steps[j],17,70,true)
        else r:pill(x,94,78,steps[j],15) end
    end
    r:art("venue_tag",278,h*.289,121,123)
    r:txt(278,h*.289-4,info.name,16,91,true)
    r:txt(274,h*.289+19,q and (V.titles[V.rank(q)]) or info.plant,14,81,true)
    r:art("bottle"..i,279,h*.502,138)
    r:art("bloom"..i,56,h*.601,87)
    r:item(C.Items[info.base].icon,139,h*.615,62)
    if q then
        for j=1,11 do
            local a=(j*.29+U.time*.55)%1
            local v=r.vg_
            nvgBeginPath(v);nvgCircle(v,119+sin(j*4.9+U.time)*50,h*(.432-.088*a),1+j%3)
            nvgFillColor(v,nvgRGBA(238,255,207,math.floor(201*(1-a))));nvgFill(v)
        end
    end
    if brewing then
        local y=h-85
        dial(r,y,min(122,h*.32-128),q)
        r:pill(180,h*.677,227,"指针进金区时按下 · 命中 "..q.hits,14)
        r:btn("vtMain",180,h-43,158,steps[q.step],"gold",52)
    elseif q then
        r:txt(180,h*.713,q.left>0 and "封桶中  "..math.ceil(q.left).."秒" or "熟成完毕",20)
        progress(r,h*.764,1-q.left/45)
        r:pill(180,h*.833,289,d.itinerary>q.trip and "远航加成 · 品质 +1" or "装瓶前探索另一座岛的地标可加一星")
        r:btn("vtMain",180,h-47,159,"装瓶",q.left>0 and "wood" or "gold")
    else
        r:hit("recipes",279,h*.465,140,h*.32)
        r:txt(180,h*.719,info.plant.." "..d.herbs[i].."/1   ·   "..C.Items[info.base].name.." "..S.Count(info.base).."/1   ·   玻璃 "..S.Count("glass").."/1",16,330)
        r:pill(180,h*.796,257,d.herbs[i]>0 and "三次命中金区，每次加一星" or "花材来源 · "..info.event,15)
        r:btn("vtMain",184,h-50,167,"开始调酿","gold",51)
    end
    r:tool("recipes",47,h-57,"book","酒谱",72)
end
local function pot(r,x,y,i,size,alpha,scale)
    r:art("venue_pot",x,y-size*.25,size*.74,size*.55)
    r:art("bloom"..i,x,y-size*(.33+.41*scale),size*scale,size*scale,alpha)
end
local function garden(r,h,d,q,i,info)
    local seed=d.species[tostring(i)]
    local ready=q and q.left<=0
    r:pill(104,92,176,"淡水杯 ×"..S.Count("cup_freshwater").."   叶 ×"..S.Count("leaf"),14)
    for j=1,6 do
        local col=(j-1)%3
        local x=180+(col-1)*114
        local y=h*((j<=3 and .367 or .574)+(col==1 and 0 or .017))
        local found=d.species[tostring(j)]
        if i==j then r:glow(x,y-46,77) end
        pot(r,x,y,j,i==j and 96 or 83,found and 1 or .35,1)
        r:pill(x,y+10,92,found and V.flavors[j].plant.." ×"..d.herbs[j] or "未发现",13)
        r:hit("vtItem"..j,x,y-41,107,130)
    end
    local y=h*.849
    if ready then r:glow(95,y-85,107) end
    pot(r,95,y,i,127,seed and 1 or .58,q and 1-.51*q.left/95 or 1)
    r:pill(95,y-8,107,info.plant,16)
    r:pill(252,h*.674,186,seed and "采自"..seed.origin or (i<=3 and "海上 · " or "岛上 · ")..info.event,14)
    local msg=seed and "浇水繁育 · 保留种源" or "完成奇遇解锁种源"
    if q then
        msg=ready and ("可采收 ×"..(q.fed and 3 or 2)) or "生长中  "..math.ceil(q.left).."秒"
        if not ready then progress(r,h*.835,1-q.left/95,173,158) end
    end
    r:pill(252,h*.739,186,msg,16)
    if q and not ready then r:pill(252,h*.796,175,q.fed and "已施肥 · 多收一份" or "施肥提速并增产",14) end
    if ready then
        r:tool("vtMain",174,h-54,"basket","采收",98,66)
        r:hit("vtMain",95,y-76,121,150)
    elseif q then
        if not q.fed then r:tool("vtAlt",184,h-53,"feed","施肥 · 叶×2",123) end
    else r:tool("vtMain",178,h-54,"water","浇水 ×1",99) end
    r:tool("recipes",48,h-52,"book","花册",73,46)
end
local function cellar(r,h,d,q,i,info)
    for j=1,3 do
        local x=184+75*(j-2)
        local v=V.lot(d.pins[j])
        if v then
            if v.id==U.lotId then r:glow(x,h*.254,50) end
            r:art("bottle"..v.kind,x,h*.299-36,75)
        else r:txt(x,h*.26,"+",28) end
        r:hit("pin"..j,x,h*.299-36,75,88)
    end
    r:pill(180,h*.352,198,"陈列 "..#d.pins.."/3   ·   藏酒 "..#d.lots.."/24",15)
    local lot=V.lot(U.lotId)
    local y=h*.635
    r:arrows(y,"vtPrev","vtNext")
    r:glow(141,y,118)
    nvgSave(r.vg_);nvgTranslate(r.vg_,137,y);nvgRotate(r.vg_,.22)
    r:art("bottle"..i,0,0,213,213,lot and 1 or .56)
    nvgRestore(r.vg_)
    r:hit("recipes",137,y,183,209)
    r:art("venue_tag",266,y+14,149,193)
    r:txt(266,y-14,info.name,18,118,true)
    if lot then
        r:txt(266,y+10,V.titles[lot.rank].." · 第"..lot.id.."号",14,112,true)
        r:txt(266,y+31,"陈藏 "..math.floor(lot.age).."/900秒",13,114,true)
        r:txt(266,y+51,"第"..lot.day.."天",13,105,true)
        r:txt(254,y+71,lot.origin,13,82,true)
    else
        r:txt(266,y+6,"尚未入窖",15,110,true)
        r:txt(266,y+31,info.event,14,108,true)
        r:txt(266,y+53,info.plant,14,97,true)
    end
    local pinned=lot and V.pinIndex(lot.id)
    if lot and not pinned then
        r:btn("vtAlt",193,h*.833,124,"售 "..V.price(lot).."金")
    else
        r:pill(180,h*.833,194,pinned and "展位 "..pinned.." · 撤下后可出售" or "在酿酒坊装瓶后入窖")
    end
    r:tool("recipes",44,h-51,"book","酒藏",68,48)
    r:btn("exhibition",129,h-44,87,"办展","red",45)
    r:btn("vtMain",224,h-44,97,pinned and "撤下" or "上架",lot and "gold" or "wood")
end
local function recipes(r,d)
    local id=U.f.id
    local plant=id=="botany"
    local stored=id=="cellar"
    local y=r:sheet(plant and "奇花图册" or stored and "珍酿收藏" or "海风酒谱",492)
    local known,record=0,0
    for j=1,6 do
        if d.species[tostring(j)] then known=known+1 end
        if d.record[tostring(j)] then record=record+1 end
    end
    r:txt(180,y+70,"种源 "..known.."/6    酒谱 "..record.."/6    藏酒 "..#d.lots.."/24",14,295,true)
    for j,info in ipairs(V.flavors) do
        local x=81+(j-1)%3*99
        local cy=y+142+((j-1)//3)*133
        local seed=d.species[tostring(j)]
        local qty=d.herbs[j]
        if stored then
            qty=0
            for _,lot in ipairs(d.lots) do if lot.kind==j then qty=qty+1 end end
        end
        if U.kind==j then r:glow(x,cy,62) end
        r:art((plant and "bloom" or "bottle")..j,x,cy,80,80,(qty>0 or seed) and 1 or .45)
        r:txt(x,cy+51,plant and info.plant or info.name,15,96,true)
        local best=d.record[tostring(j)]
        local note=stored and ("×"..qty..(best and " · "..V.titles[best] or "")) or (seed and "花材 ×"..qty or info.event)
        r:txt(x,cy+72,note,13,95,true)
        r:hit("vtItem"..j,x,cy+17,96,128)
    end
    r:txt(180,y+387,stored and "左右翻看不同批次的藏酒" or "点选品种查看详情",15,290,true)
    r:btn("back",180,y+441,146,"返回")
end
local function sheet(r,d)
    if U.page=="recipes" then recipes(r,d);return end
    if U.page=="sell" then
        local lot=V.lot(U.confirm)
        local y=r:sheet("出售藏酒",317)
        if lot then
            r:art("bottle"..lot.kind,180,y+121,105)
            r:txt(180,y+191,V.flavors[lot.kind].name.." · 第"..lot.id.."号",17,267,true)
            r:txt(180,y+220,"售价 "..V.price(lot).." 金 · 售出后无法取回",14,280,true)
            r:btn("sell",246,y+265,129,"确认出售","red")
        end
        r:btn("back",107,y+265,112,"取消")
    elseif U.page=="show" then
        local s=V.suites[U.suite]
        local y=r:sheet(s[1],348)
        for j=2,4 do
            local x=180+96*(j-3)
            local placed=false
            for _,id in ipairs(d.pins) do
                local lot=V.lot(id)
                if lot and lot.kind==s[j] then placed=true end
            end
            r:art("bottle"..s[j],x,y+117,82,82,placed and 1 or .43)
            r:txt(x,y+171,V.flavors[s[j]].name,15,95,true)
            r:txt(x,y+196,placed and "在展" or "待上架",13,90,true)
        end
        r:txt(180,y+239,d.awards[s[1]] and "已获主题章" or "首展 120 金 · 精钢 ×2",16,289,true)
        r:btn("vtNextSet",111,y+292,121,"换主题")
        r:btn("vtShow",249,y+292,120,"办展","gold")
    elseif U.page=="travel" then
        local y=r:sheet("船上场馆",309)
        for j,id in ipairs({"botany","brewery","cellar"}) do
            local cy=y+j*68+27
            r:item(id,84,cy,57)
            r:btn("vt"..id,216,cy,174,names[id],U.f.id==id and "gold" or "wood")
        end
    end
end
local rooms={botany=garden,brewery=brewery,cellar=cellar}
function U.draw(r,h)
    local d,i=V.data(),U.kind
    rooms[U.f.id](r,h,d,U.f.job,i,V.flavors[i])
    r:btn("travel",315,h-44,73,"场馆")
    local seed=d.species[tostring(i)]
    if seed and (seed.held or 0)>0 then
        local y=U.f.id=="brewery" and h*.22 or U.f.id=="cellar" and h*.41 or h*.15
        r:btn("vtClaim",68,y,111,"取寄存 ×"..seed.held)
    end
    if U.page then sheet(r,d) end
end
function U.update(dt)
    if not U.f then return end
    U.time=U.time+dt
    local q=U.f.job
    if q then
        if q.left then q.left=max(0,q.left-dt)
        elseif not U.page then q.t=q.t+dt end
    end
end
function U.present(lot,card)
    U.last=lot.kind
    card({tier=lot.rank>=4 and 4 or 3,stars=lot.rank,ribbon="珍酿入窖",name=V.flavors[lot.kind].name,
        note=V.titles[lot.rank].." · 第"..lot.id.."号 · "..lot.origin,
        drawArt=function(vg,x,y,w,h) Kit.Draw(vg,"bottle"..lot.kind,x,y,w,h,1) end})
end
function U.build(make,label,open,toast,ink,current,switch,card)
    local function apply(fn,...)
        if U.time<U.lock then return end
        local q=U.f.job
        local hits=q and q.hits
        local ok,msg,lot=fn(...)
        U.lock=U.time+.21
        local cue="pickup"
        if not ok then cue="deny"
        elseif fn==V.start then cue="pour"
        elseif fn==V.press then
            cue=q.hits>hits and "blend" or "miss"
            if q.left then Sound.Play("seal",.54) end
        elseif fn==V.bottle then
            cue="glass"
            if lot.rank>=4 then Sound.Play(lot.rank==5 and "vault" or "rare",.53) end
        elseif fn==V.grow then cue=not q and "water" or U.f.job and "soil" or "pluck"
        elseif fn==V.sell then cue="coin"
        elseif fn==V.pin then cue="glass"
        elseif fn==V.show then cue="vault" end
        Sound.Play(cue,.67)
        if lot then
            U.lotId=lot.id
            U.present(lot,card)
        else toast(msg,ok and "success" or "warning") end
        return ok
    end
    function U.press(id)
        local f,d=U.f,V.data()
        local item=tonumber(id:match("^vtItem(%d+)$"))
        local slot=tonumber(id:match("^pin(%d+)$"))
        local dest=id:sub(3)
        if id=="paper" then return
        elseif id=="back" then U.page=nil;U.confirm=nil
        elseif id=="travel" then U.page="travel"
        elseif names[dest] then
            if f.id==dest then U.page=nil;return end
            for _,other in pairs(S.data.raft.facilities) do
                if other.id==dest and V.valid(other) then switch(other);return end
            end
            toast("请先建造或修复"..names[dest],"warning");return
        elseif id=="recipes" then U.page="recipes"
        elseif id=="exhibition" then U.page="show"
        elseif id=="vtNextSet" then U.suite=U.suite%#V.suites+1
        elseif id=="vtShow" then apply(V.show,f,U.suite);return
        elseif id=="vtClaim" then apply(V.claim,U.kind);return
        elseif item then
            if f.job and f.job.i~=item then toast("请先完成当前批次");return end
            choose(item);U.page=nil
        elseif slot then
            local lot=V.lot(d.pins[slot])
            if lot then batch(lot) else U.page="recipes" end
        elseif id=="vtPrev" or id=="vtNext" then
            local _,at=V.lot(U.lotId)
            if #d.lots>0 then
                batch(d.lots[((at or (id=="vtNext" and 0 or 1))-1+(id=="vtNext" and 1 or -1))%#d.lots+1])
            else choose((U.kind-1+(id=="vtNext" and 1 or -1))%6+1) end
        elseif id=="sell" then
            if U.confirm==U.lotId and apply(V.sell,f,U.confirm) then
                U.page=nil;choose(U.kind)
                if not U.lotId and #d.lots>0 then batch(d.lots[#d.lots]) end
            end
            return
        elseif id=="vtAlt" and f.id=="cellar" then U.confirm=U.lotId;U.page="sell"
        elseif id=="vtMain" or id=="vtAlt" then
            if f.id=="botany" then
                if id=="vtAlt" and (not f.job or f.job.left<=0) then return end
                apply(V.grow,f,U.kind)
            elseif f.id=="cellar" then apply(V.pin,f,U.lotId)
            elseif not f.job then apply(V.start,f,U.kind)
            elseif not f.job.left then apply(V.press,f)
            else apply(V.bottle,f) end
            return
        end
        if id=="recipes" or id=="vtNextSet" then Sound.Play("page",.56)
        elseif slot or id=="vtPrev" or id=="vtNext" then Sound.Play("glass",.38)
        elseif item and f.id=="botany" then Sound.Play("pluck",.4)
        else Room.click() end
    end
    Room.attach(U,make,open,"vintage",function()
        U.f=current()
        U.suite,U.lock,U.time=U.suite or 1,0,0
        local d=V.data()
        local i=U.f.job and U.f.job.i or U.last or 1
        if not U.f.job and U.f.id~="cellar" and not d.species[tostring(i)] then
            for j=1,6 do if d.species[tostring(j)] then i=j;break end end
        end
        choose(i)
        if U.f.id=="cellar" and not U.lotId and #d.lots>0 then batch(d.lots[#d.lots]) end
    end,function() U.last=U.kind end)
end
return U
