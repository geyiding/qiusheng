-- Each hall holds real inventory units. First-exhibition rewards and ticket
-- settlement are shared by type, so rebuilding cannot mint another payout.
local C=require("Game/Config")
local State=require("Game/State")
local X={}
X.catalog={aquarium=C.Fish,museum=C.RelicPool}
X.sets={
    aquarium={
        {"浅海晨光",1,2,3},{"珊瑚乐园",3,4,6},{"夜海微光",7,8,13},
        {"远洋洄游",5,9,10},{"冰与火",11,12,13},
    },
    museum={
        {"领航者",1,2,3},{"失落王冠",5,6,7},{"大航海",4,8,10},{"王室珍酿",5,9,10},
    },
}
function X.isHall(f) return f and X.catalog[f.id]~=nil end
function X.capacity(f) return f.id=="aquarium" and 5 or 3 end
function X.ready(f)
    if not X.isHall(f) or f.damaged then return false end
    local key=(f.deck or 1)>1 and "d"..f.deck..":" or ""
    return State.data.raft.facilities[key..f.gx..","..f.gy]==f
end
function X.init(f)
    f.exhibits=f.exhibits or {}
    f.theme=f.theme or 1
    f.feedTime=f.feedTime or 0
    local d=State.data
    d.galleries=d.galleries or {}
    d.galleries[f.id]=d.galleries[f.id] or {awards={},seen={},lastDay=0}
    return d.galleries[f.id]
end
function X.index(f,id)
    for i,entry in ipairs(f.exhibits or {}) do if entry.id==id then return i end end
end
function X.transfer(f,id)
    if not X.ready(f) then return false,"展馆不可用" end
    local log=X.init(f)
    local at=X.index(f,id)
    if at then
        if not State.CanAdd(id,1) then return false,"背包和暂存箱已满" end
        table.remove(f.exhibits,at)
        local _,ok=State.AddItem(id,1)
        assert(ok,"inventory reservation lost")
        return true,State.Count(id)>0 and "已放回背包" or "已放入暂存箱"
    end
    local allowed=false
    for _,v in ipairs(X.catalog[f.id]) do if v.id==id then allowed=true;break end end
    if not allowed or State.Count(id)<1 then return false,"背包中没有这件藏品" end
    if #f.exhibits>=X.capacity(f) then return false,"请先取回一件展品" end
    f.exhibits[#f.exhibits+1]={id=id}
    log.seen[id]=log.seen[id] or 0
    State.AddItem(id,-1)
    if f.id=="aquarium" then State.data.codex.fish[id]=true else State.RecordRelic(id) end
    return true,f.id=="aquarium" and "已放入水族馆" or "已登台展出"
end
function X.food()
    if State.Count("berry")>0 then return "berry" end
    if State.Count("potato")>0 then return "potato" end
end
function X.feed(f)
    if not X.ready(f) or f.id~="aquarium" then return false,"鱼缸不可用" end
    local log=X.init(f)
    if #f.exhibits==0 then return false,"先放入海洋生物" end
    if f.feedTime>0 then return false,"鱼群已经吃饱" end
    local food=X.food()
    if not food then return false,"需要野果或土豆 ×1" end
    for _,v in ipairs(f.exhibits) do log.seen[v.id]=math.min(3,(log.seen[v.id] or 0)+1) end
    f.feedTime=120
    State.AddItem(food,-1)
    return true,"投喂成功 · 亲密度提升"
end
function X.theme(f)
    local set=X.sets[f.id][f.theme]
    local n,names,missing=0,{},nil
    for i=2,4 do
        local id=X.catalog[f.id][set[i]].id
        names[#names+1]=C.Items[id].name
        if X.index(f,id) then n=n+1 elseif not missing then missing=set[i] end
    end
    return set[1],n,table.concat(names," · "),missing
end
function X.cycle(f)
    f.theme=f.theme%#X.sets[f.id]+1
    return select(4,X.theme(f))
end
function X.value(f)
    local log=X.init(f)
    local title,n=X.theme(f)
    local first=n==3 and not log.awards[title]
    local daily=0
    if log.lastDay<(State.data.dayNight.day or 1) then
        for _,entry in ipairs(f.exhibits) do
            local def=C.Items[entry.id]
            daily=daily+4+math.floor((def.sell or 0)/18)+(log.seen[entry.id] or 0)*2
        end
        if n==3 then daily=daily+15 end
        if f.id=="aquarium" and f.feedTime>0 then daily=daily+8 end
    end
    if #f.exhibits==0 then daily=0 end
    return daily+(first and 60 or 0),first,daily
end
function X.open(f)
    if not X.ready(f) then return false,"展馆不可用" end
    local log=X.init(f)
    local coins,first,daily=X.value(f)
    if coins<=0 then return false,#f.exhibits==0 and "先布置展品" or "今日门票已结算" end
    if daily>0 then log.lastDay=State.data.dayNight.day end
    if first then log.awards[X.theme(f)]=true end
    State.AddItem("coin",coins)
    return true,(first and "主题首展" or "今日门票").." · 金币 +"..coins
end
return X
