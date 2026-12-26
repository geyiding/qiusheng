-- The botanical register and numbered bottles belong to the ship. Growing
-- and brewing jobs belong to the particular piece of deck equipment.
local S=require("Game/State")
local C=require("Game/Config")
local V={}
V.flavors={
    {name="月汐贝露",plant="贝蓝花",base="coconut",event="海豚引航",gift="fish_rainbow"},
    {name="落日金橘酒",plant="日落金橘",base="honey",event="沉船抢险",gift="relic_glass_float"},
    {name="远鲸夜曲",plant="鲸铃花",base="berry",event="幼鲸解网",gift="fish_lantern"},
    {name="扶桑绯红",plant="海扶桑",base="strawberry",event="追花授粉",gift="fish_seabream"},
    {name="星屿紫酿",plant="星芒堇",base="frost_berry",event="回声石阵",gift="relic_sextant"},
    {name="青岚薄荷酒",plant="青岚薄荷",base="watermelon",event="幼兽归巢",gift="relic_spyglass"},
}
V.suites={{"海上奇缘",1,2,3},{"林野风物",4,5,6},{"暮色星河",1,3,5},{"夏日果园",2,4,6}}
V.titles={"初酿","佳酿","珍品","典藏","传奇"}
function V.data()
    local d=S.data
    if not d.vintage then
        d.vintage={herbs={0,0,0,0,0,0},species={},lots={},pins={},awards={},record={},serial=0,
            seaWait=25,land={},itinerary=0,seaBag={},landBag={}}
    end
    return d.vintage
end
function V.isShop(f)
    return f and (f.id=="brewery" or f.id=="botany" or f.id=="cellar")
end
function V.valid(f)
    if not V.isShop(f) or f.damaged then return false end
    for _,v in pairs(S.data.raft.facilities) do if v==f then return true end end
    return false
end
local function commit()
    S.Emit("palmSave")
end
function V.award(index,place)
    local d=V.data()
    local info=V.flavors[index]
    local key=tostring(index)
    local seed=d.species[key] or {wins=0,origin=place}
    seed.wins=seed.wins+1
    seed.last=place
    d.species[key]=seed
    d.herbs[index]=d.herbs[index]+2
    local id=info.gift
    local gift=C.Items[id]
    local held=not S.CanAdd(id,1)
    if not held then
        S.AddItem(id,1)
        if gift.relic then S.RecordRelic(id) else S.data.codex.fish[id]=true end
    else
        -- Remain claimable from the expedition log even with both bags full.
        seed.held=(seed.held or 0)+1
    end
    S.AddXP(35)
    S.Emit("fieldWin",index,seed.wins==1,held)
    commit()
end
function V.claim(i)
    local entry=V.data().species[tostring(i)]
    local id=V.flavors[i].gift
    if not entry or (entry.held or 0)<1 then return false,"没有寄存物" end
    if not S.CanAdd(id,1) then return false,"请先腾出背包" end
    entry.held=entry.held-1
    S.AddItem(id,1)
    if C.Items[id].relic then S.RecordRelic(id) else S.data.codex.fish[id]=true end
    commit()
    return true,"已取回"..C.Items[id].name
end
function V.grow(f,i)
    if not V.valid(f) or f.id~="botany" then return false,"暖房不可用" end
    local d=V.data()
    local seed=d.species[tostring(i)]
    if not seed then return false,"先完成"..V.flavors[i].event end
    if f.job then
        local q=f.job
        if q.i~=i then return false,"花盆正在使用" end
        if q.left<=0 then
            local count=q.fed and 3 or 2
            d.herbs[i]=d.herbs[i]+count
            seed.harvest=(seed.harvest or 0)+1
            f.job=nil
            commit()
            return true,V.flavors[i].plant.." +"..count
        end
        if q.fed then return false,"本轮已施肥" end
        if not S.SpendCost({{"leaf",2}}) then return false,"需要棕榈叶×2" end
        q.fed=true
        q.left=q.left*.7
        commit()
        return true,"生长提速 · 多收一份"
    end
    if not S.SpendCost({{"cup_freshwater",1}}) then return false,"需要淡水杯×1" end
    f.job={i=i,left=95}
    commit()
    return true,"已种下"..V.flavors[i].plant
end
function V.start(f,i)
    if not V.valid(f) or f.id~="brewery" or f.job then return false,"酒坊忙碌中" end
    local d=V.data()
    if d.herbs[i]<1 then return false,"缺少"..V.flavors[i].plant end
    if #d.lots>=24 then return false,"酒窖已满，先出售一瓶" end
    local cost={{V.flavors[i].base,1},{"glass",1}}
    if not S.HasCost(cost) then return false,"缺少果料或玻璃" end
    d.herbs[i]=d.herbs[i]-1
    local seed=d.species[tostring(i)]
    f.job={i=i,hits=0,step=1,t=0,origin=seed and seed.last or "船上暖房",seed=math.random(1,999)}
    S.SpendCost(cost)
    commit()
    return true,"指针进入金区时按下"
end
function V.dial(q)
    local center=.19+.62*((q.seed*17+q.step*41)%101)/100
    return .5+.48*math.sin(q.t*(2.65+.43*q.step)+q.step),center,.16-q.step*.018
end
function V.press(f)
    if not V.valid(f) or f.id~="brewery" or not f.job then return false,"没有在酿的酒" end
    local q=f.job
    if q.left or q.t<.33 then return false,"稍候再操作" end
    local cursor,c,w=V.dial(q)
    local hit=math.abs(cursor-c)<=w
    if hit then q.hits=q.hits+1 end
    q.step,q.t=q.step+1,0
    if q.step>3 then
        q.left=45
        q.trip=V.data().itinerary
    end
    commit()
    return true,(hit and "命中金区" or "偏离金区")..(q.left and " · 已封桶" or " · 下一道")
end
function V.rank(q)
    return math.min(5,1+q.hits+((q.trip and V.data().itinerary>q.trip) and 1 or 0))
end
function V.bottle(f)
    if not V.valid(f) or f.id~="brewery" then return false,"酒坊不可用" end
    local q=f.job
    if not q or not q.left or q.left>0 then return false,"尚未熟成" end
    local d=V.data()
    if #d.lots>=24 then return false,"酒窖已满，先出售一瓶" end
    local rank=V.rank(q)
    d.serial=d.serial+1
    local lot={id=d.serial,kind=q.i,rank=rank,day=S.data.dayNight.day,age=0,origin=q.origin}
    d.lots[#d.lots+1]=lot
    local k=tostring(q.i)
    d.record[k]=math.max(d.record[k] or 0,rank)
    f.job=nil
    S.AddXP(25+rank*5)
    commit()
    return true,V.titles[rank].." · "..V.flavors[q.i].name,lot
end
function V.pinIndex(id)
    for k,v in ipairs(V.data().pins) do if v==id then return k end end
end
function V.lot(id)
    for k,v in ipairs(V.data().lots) do if v.id==id then return v,k end end
end
function V.pin(f,id)
    if not V.valid(f) or f.id~="cellar" or not V.lot(id) then return false,"藏酒不可用" end
    local d=V.data()
    local i=V.pinIndex(id)
    if i then table.remove(d.pins,i);commit();return true,"已收回藏酒" end
    if #d.pins>=3 then return false,"请先撤下一瓶" end
    d.pins[#d.pins+1]=id
    commit()
    return true,"已摆入展柜"
end
function V.price(lot)
    return 14+lot.rank*12+math.floor(math.min(lot.age,900)/30)
end
function V.sell(f,id)
    if not V.valid(f) or f.id~="cellar" then return false,"酒窖不可用" end
    local lot,at=V.lot(id)
    if not lot or V.pinIndex(id) then return false,"请先撤展" end
    table.remove(V.data().lots,at)
    S.AddItem("coin",V.price(lot))
    commit()
    return true,"出售获得 "..V.price(lot).." 金"
end
function V.show(f,index)
    local s=V.suites[index]
    if not V.valid(f) or f.id~="cellar" or not s then return false,"不可展出" end
    local d=V.data()
    if d.awards[s[1]] then return false,"已获得此徽章" end
    local placed={}
    for _,id in ipairs(d.pins) do
        local lot=V.lot(id)
        if lot then placed[lot.kind]=true end
    end
    for i=2,4 do if not placed[s[i]] then return false,"展柜还缺"..V.flavors[s[i]].name end end
    d.awards[s[1]]=true
    S.AddItem("coin",120)
    S.AddItem("coral_alloy",2)
    commit()
    return true,"获得主题章 · 120金和精钢×2"
end
function V.explore(id)
    local d=V.data()
    if d.lastPort~=id then
        d.itinerary=d.itinerary+1
        d.lastPort=id
    end
end
function V.update(dt)
    local hasCellar=false
    for _,f in pairs(S.data.raft.facilities) do
        if not f.damaged then
            if f.job and f.job.left then f.job.left=math.max(0,f.job.left-dt) end
            if f.id=="cellar" then hasCellar=true end
        end
    end
    if hasCellar then
        for _,lot in ipairs(V.data().lots) do lot.age=math.min(900,lot.age+dt) end
    end
end
return V
