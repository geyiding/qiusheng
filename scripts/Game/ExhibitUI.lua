local Room=require("Game/Venue")
local Kit=require("Game/UIKit")
local sprites={fish_sardine=0,fish_mackerel=1,fish_seabream=2,fish_grouper=3,fish_salmon=4,
    fish_lobster=5,fish_lantern=6,fish_golden=7,fish_tuna=8,fish_rainbow=9,fish_ice_cod=10,fish_angler=11}
local C=require("Game/Config")
local S=require("Game/State")
local X=require("Game/Exhibits")
local Audio=require("Game/Audio")
local Save=require("Game/Save")
local G={clock=0}
local sin,cos,min,max,floor=math.sin,math.cos,math.min,math.max,math.floor
local function indexOf(id)
    for i,v in ipairs(X.catalog[G.f.id]) do if v.id==id then return i end end
end
local function selected()
    return X.catalog[G.f.id][G.index].id
end
local function focus(i)
    G.focus=i
    if G.f.exhibits[i] then G.index=indexOf(G.f.exhibits[i].id) end
end
local function dot(v,x,y,r,c)
    nvgBeginPath(v);nvgCircle(v,x,y,r);nvgFillColor(v,c);nvgFill(v)
end
local function specimen(r,id,x,y,size,alpha)
    if not sprites[id] or not Kit.DrawSpriteFrame(r.vg_,"venue_shoal",sprites[id],x-size/2,y-size/2,size,size,alpha) then
        r:item(C.Items[id].icon,x,y,size,alpha)
    end
end
local function tickets(r,x,y,w)
    local coins=X.value(G.f)
    local label=coins>0 and "开馆 +"..coins.."金" or (#G.f.exhibits==0 and "待布展" or "已开馆")
    r:btn("hallOpen",x,y,w,label,coins>0 and "gold" or "wood")
end
local function tank(r,h)
    local f,t,v=G.f,G.clock,r.vg_
    local log=X.init(f)
    r:hit("water",180,h/2,360,h)
    local lure=G.lure
    local age=lure and t-lure.at or 9
    local pull=min(1,age*1.6)*max(0,min(1,(3.6-age)*.75))
    for i=1,22 do
        local x=15+(i*73)%330+5*sin(i+t)
        local y=h*(.9-(t*(.035+(i%4)*.008)+i*.24)%.84)
        dot(v,x,y,1.5+i%3,nvgRGBA(166,238,255,83))
        dot(v,x-.7,y-.9,.8,nvgRGBA(255,255,255,215))
    end
    if age<2 then
        for i=1,10 do
            dot(v,lure.x+sin(i*2.6)*27,lure.y-24+age*17+i*3,2.7,
                lure.food and nvgRGBA(255,181,50,248) or nvgRGBA(194,244,255,193))
        end
        nvgBeginPath(v);nvgEllipse(v,lure.x,lure.y,12+age*36,4+age*12)
        nvgStrokeWidth(v,2);nvgStrokeColor(v,nvgRGBA(200,249,255,floor(200-age*100)));nvgStroke(v)
    end
    local nameX,nameY,fish
    for i,e in ipairs(f.exhibits) do
        local a=t*(.39+.043*i)+i*2.33
        local id=e.id
        local x=180+112*sin(a)
        local y=h*(.258+((i*3)%5)*.119+.012*sin(t*1.3+i))
        if id=="fish_lobster" or id=="crab_lava" then
            y=h*(.766+.01*sin(a))
            x=122+60*sin(a)
        end
        local dir=cos(a)>0 and -1 or 1
        local size=(i==G.focus and 119 or 94)+(log.seen[id] or 0)*3
        if pull>0 then
            local target=lure.x+55*cos(i*2.51)
            dir=target>x and -1 or 1
            x=x+(target-x)*pull
            y=y+(lure.y+62*sin(i*2.51)-y)*pull
        end
        if i==G.focus then
            nameX,nameY,fish=x,y-size*.37,id
            r:glow(x,y,size*.61)
        end
        nvgSave(v);nvgTranslate(v,x,y);nvgRotate(v,.068*sin(t*2+i));nvgScale(v,dir,1)
        specimen(r,id,0,0,size)
        nvgRestore(v)
        r:hit("fish"..i,x,y,size*.88,size*.61)
    end
    if fish and pull<.5 then
        nameY=max(129,nameY)
        nameX=max(77,min(283,nameX))
        r:pill(nameX,nameY,144,"")
        r:txt(nameX-26,nameY,C.Items[fish].name,15,74)
        for j=1,3 do
            r:art("venue_heart",nameX+39+16*(j-2),nameY,15,14,j<=(log.seen[fish] or 0) and 1 or .38)
        end
    end
    if not fish then
        r:btn("stock",180,h*.48,172,"选择鱼放养","gold")
        r:pill(180,h*.48+46,196,"海钓、潜水或登岛收集")
    end
    r:pill(63,87,104,"放养  "..#f.exhibits.."/5",16)
    tickets(r,281,87,136)
    r:tool("catalog",46,h-59,"book","图鉴",69)
    r:tool("stock",131,h-59,"net","放养",72)
    local food=X.food()
    local label=f.feedTime>0 and ("饱食 "..math.ceil(f.feedTime).."秒") or (food and "投喂" or "缺鱼食")
    r:tool("hallFeed",285,h-64,"food",label,126,72)
    if f.feedTime<=0 and food then r:pill(285,h-123,103,C.Items[food].name.." ×1",13) end
end
local function museum(r,h)
    local f=G.f
    local n=#f.exhibits
    local e=f.exhibits[G.focus]
    local title,count=X.theme(f)
    if e then
        local def=C.Items[e.id]
        local s=min(205,h*.298)
        local y=h*.515-s*.47
        r:glow(180,y,s*.65)
        r:item(def.icon,180,y,s)
        r:hit("inspect",180,y,s,s)
        if n>1 then
            for i=1,n-1 do
                local j=(G.focus-1+(i==1 and -1 or 1))%n+1
                r:item(C.Items[f.exhibits[j].id].icon,i==1 and 26 or 334,h*.415,50)
                r:hit(i==1 and "left" or "right",i==1 and 26 or 334,h*.415,50,54)
            end
            r:arrows(h*.353,"left","right")
        end
        r:txt(180,h*.592,def.name,22,190)
    else
        r:btn("stock",180,h*.41,153,"挑选展品","gold")
        r:txt(180,h*.59,"空展柜",20)
    end
    r:pill(180,h*.659,163,"展位 "..n.."/3  ·  "..(e and "点展品鉴赏" or "等待布展"))
    local set=X.sets.museum[f.theme]
    r:txt(108,h*.742,title,18,108,true)
    r:txt(108,h*.79,"主题 "..count.."/3",15,108,true)
    r:txt(108,h*.836,X.init(f).awards[title] and "已获徽章" or "首展 +60金",14,110,true)
    for i=2,4 do
        local id=X.catalog.museum[set[i]].id
        local y=h*(.742+(i-2)*.047)
        r:item(C.Items[id].icon,208,y,26,X.index(f,id) and 1 or .38)
        r:txt(260,y,C.Items[id].name,14,80,true)
    end
    r:hit("catalog",180,h*.79,270,h*.175)
    r:btn("stock",58,h-40,94,"换展")
    r:btn("hallTheme",157,h-40,94,"换主题")
    tickets(r,279,h-40,139)
end
local function catalog(r)
    local f=G.f
    local aquatic=f.id=="aquarium"
    local list=X.catalog[f.id]
    local y=r:sheet(aquatic and "海洋图鉴" or "策展手册",491)
    local log=X.init(f)
    local awards=0
    for _ in pairs(log.awards) do awards=awards+1 end
    local title,count,names=X.theme(f)
    r:txt(180,y+70,title.."  "..count.."/3  ·  徽章 "..awards.."/"..#X.sets[f.id],16,286,true)
    r:txt(180,y+97,names,14,293,true)
    r:btn("hallTheme",80,y+133,102,"换主题")
    r:txt(219,y+133,log.awards[title] and "已获主题徽章" or "集齐首展 +60金",15,160,true)
    local from=floor((G.index-1)/5)*5
    for j=1,5 do
        local entry=list[from+j]
        if entry then
            local id=entry.id
            local active=X.index(f,id)
            local x=60+60*(j-1)
            if G.index==from+j then r:glow(x,y+198,42) end
            specimen(r,id,x,y+198,54,(active or S.Count(id)>0) and 1 or .32)
            r:txt(x,y+237,active and (aquatic and "在养" or "在展") or "×"..S.Count(id),13,55,true)
            r:hit("hallItem"..j,x,y+203,59,84)
        end
    end
    r:btn("hallPrev",72,y+276,74,"上页")
    r:txt(180,y+276,(from//5+1).." / "..math.ceil(#list/5),16,90,true)
    r:btn("hallNext",288,y+276,74,"下页")
    local id=selected()
    local active=X.index(f,id)
    local def=C.Items[id]
    r:txt(180,y+321,def.name.." · "..(list[G.index].tag or list[G.index].rarity),19,276,true)
    local hint=active and (aquatic and "亲密 "..(log.seen[id] or 0).."/3 · 点水面引鱼" or "点展柜可鉴赏")
        or (S.Count(id)>0 and "背包 ×"..S.Count(id) or (aquatic and "海钓、潜水或登岛收集" or "海钓、挖沙或搜寻古船遗箱"))
    r:txt(180,y+351,hint,14,290,true)
    r:btn("back",88,y+396,107,"返回")
    r:btn("hallTransfer",224,y+396,142,active and "取回" or aquatic and "放养" or "上展","gold")
    if G.other then r:btn("hallSwitch",180,y+448,160,aquatic and "去博物馆" or "去水族馆") end
end
function G.draw(r,h)
    if G.inspect then
        local def=C.Items[G.inspect]
        r:shade()
        r:glow(180,h*.406,170)
        r:item(def.icon,180,h*.406,294)
        r:txt(180,h*.68,def.name,25)
        r:txt(180,h*.74,(def.desc:match("^(.-) ·") or "航海遗珍").."  ·  估值 "..def.sell.." 金",16,320)
        r:btn("back",180,h*.84,140,"返回展厅")
        return
    end
    if G.f.id=="aquarium" then tank(r,h) else museum(r,h) end
    if G.page then catalog(r) end
end
function G.update(dt)
    if G.f then G.clock=G.clock+dt end
end
function G.build(make,label,open,toast,ink,current,switch)
    local function act(fn,sound)
        if G.clock<G.lock then return end
        local ok,msg=fn(G.f,selected())
        if not ok then Audio.Play("deny",.6);toast(msg,"warning");return end
        G.lock=G.clock+.25
        Audio.Play(sound,.75)
        if not Save.SaveLocal() then toast("本地保存失败，请稍后手动保存","warning") else toast(msg,"success") end
        return true
    end
    function G.press(id,x,y)
        local f=G.f
        local n=#f.exhibits
        local list=X.catalog[f.id]
        local fish=tonumber(id:match("^fish(%d+)$"))
        local item=tonumber(id:match("^hallItem(%d+)$"))
        if id=="paper" then return
        elseif id=="water" then
            if n>0 then
                G.lure={x=min(252,max(108,x)),y=min(G.view.h_*.7,max(G.view.h_*.28,y)),at=G.clock}
                Audio.Play("splash",.38)
            end
            return
        elseif id=="hallFeed" then
            if act(X.feed,"feed") then G.lure={x=180,y=G.view.h_*.48,at=G.clock,food=true} end
            return
        elseif id=="hallOpen" then
            local _,first=X.value(f)
            act(X.open,first and "vault" or "coin");return
        elseif id=="hallSwitch" then switch(G.other);return
        elseif id=="hallTransfer" then
            if act(X.transfer,f.id=="aquarium" and "splash" or "case") then
                focus(X.index(f,selected()) or 1)
                G.page=nil
            end
            return
        elseif id=="back" then G.inspect=nil;G.page=nil;focus(G.focus)
        elseif id=="inspect" then G.inspect=f.exhibits[G.focus].id;G.page="inspect"
        elseif id=="left" or id=="right" then focus((G.focus-1+(id=="left" and -1 or 1))%n+1)
        elseif fish then focus(fish)
        elseif id=="catalog" or id=="stock" then
            G.page="catalog"
            if id=="stock" and n<X.capacity(f) then
                for j,entry in ipairs(list) do
                    if S.Count(entry.id)>0 and not X.index(f,entry.id) then G.index=j;break end
                end
            end
        elseif id=="hallTheme" then
            G.index=X.cycle(f) or G.index
            if not G.page then focus(G.focus) end
        elseif item then G.index=floor((G.index-1)/5)*5+item
        elseif id=="hallNext" or id=="hallPrev" then
            G.index=((floor((G.index-1)/5)+(id=="hallNext" and 1 or -1))%math.ceil(#list/5))*5+1
        end
        if fish then Audio.Play("bubble",.38)
        elseif id=="inspect" then Audio.Play("glass",.52)
        elseif id=="catalog" or id=="hallNext" or id=="hallPrev" or id=="hallTheme" then Audio.Play("page",.55)
        elseif id=="left" or id=="right" then Audio.Play("case",.42)
        else Room.click() end
    end
    Room.attach(G,make,open,"exhibit",function()
        G.f=current()
        G.clock,G.lock,G.lure,G.index,G.inspect,G.other=0,0,nil,1,nil,nil
        X.init(G.f)
        for _,f in pairs(S.data.raft.facilities) do
            if f.id~=G.f.id and X.ready(f) then G.other=f;break end
        end
        focus(X.index(G.f,G.f.id=="museum" and "relic_sextant" or "fish_rainbow") or 1)
    end)
end
return G
