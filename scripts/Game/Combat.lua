local S=require("Game/State")
local C=require("Game/Config")
local A=require("Game/Arsenal")
local Audio=require("Game/Audio")
local M=require("Game/PalmMap")
local D={}
local min,max,abs,sin,cos,sqrt=math.min,math.max,math.abs,math.sin,math.cos,math.sqrt
local function trace(a,b)
    local n=math.ceil(M.dist(a,b)*4)
    for j=1,n-1 do
        local t=j/n
        if M.blockedShot(a.x+(b.x-a.x)*t,a.y+(b.y-a.y)*t,S.data.island.nodes) then return false end
    end
    return true
end
function D.enter(e)
    e.combat={shots={},fx={},numbers={},cd=0,skill=0,roll=0,evade=0,streak=0,combo=0}
end
function D.target(e,range)
    local best,r=nil,range or A.current().range
    for _,c in ipairs(e.crabs) do
        if not c.dead then
            local distance=M.dist(e.player,c)
            if distance<=r and trace(e.player,c) then best,r=c,distance end
        end
    end
    return best
end
local function effect(e,kind,p,tint,duration,other,r)
    local list=e.combat.fx
    if #list>=32 then table.remove(list,1) end
    list[#list+1]={kind=kind,x=p.x,y=p.y,tint=tint,at=e.time,life=duration,to=other,r=r}
end
local function kill(e,c)
    c.dead=true
    e.data().defeated[tostring(c.id)]=S.data.dayNight.day
    local loot={}
    local function give(id,n)
        S.AddItem(id,n)
        loot[#loot+1]={id,n}
    end
    local mat=A.parts[c.kind]
    local first=mat and A.sites[mat] and not A.data().learned[mat]
    if mat and A.sites[mat] then
        A.data().learned[mat]=true
        give(mat,c.elite and 2 or 1)
    end
    local id=c.spec.drop
    if not S.CanAdd(id,1) then id="coin" end
    give(id,id=="coin" and 4 or 1)
    if c.elite then give("coin",18) end
    S.AddXP(c.elite and 24 or 8)
    S.Emit("islandLoot",loot,c,(c.elite or first) and 2 or 1)
    S.Emit("palmNotice",first and ("新图纸 · "..C.Items[mat].name) or ("击退"..(c.elite and "精英" or "")..c.spec.name),"coin")
    S.Emit("palmSave")
end
local function damage(e,c,amount,crit,tint)
    if c.dead then return end
    amount=max(1,math.floor(amount+.5))
    c.hp=max(0,c.hp-amount)
    c.flash=.15
    local numbers=e.combat.numbers
    local merged=false
    for _,num in ipairs(numbers) do
        if num.id==c.id and num.at==e.time then
            num.n=num.n+amount
            num.crit=num.crit or crit
            merged=true
            break
        end
    end
    if not merged and #numbers<32 then numbers[#numbers+1]={id=c.id,x=c.x,y=c.y,n=amount,crit=crit,at=e.time} end
    effect(e,"hit",c,tint,.25)
    if c.hp<=0 then kill(e,c) end
end
local colors={fire=0xff632b,shock=0xadefff,ice=0x58e3ff,drain=0x70ffad,poison=0x99ee42}
local impacts={fire="flame",ice="frost",shock="spark",drain="drain",poison="venom"}
local function onHit(e,c,a,mult)
    if c.dead then return end
    local w,skill=a.weapon,a.skill
    local crit=a.crit
    local power=a.power*mult*(crit and 1.7 or 1)
    local armor=(c.kind=="idol" or c.kind=="ember" or c.elite) and 3 or 0
    if w.kind=="hammer" or w.id=="claw" and skill then c.broken=4 end
    if not c.broken and not (skill and w.kind=="pistol") then power=power-armor end
    local function has(k) return w.element==k or a.rune==k or a.ammo==k end
    if has("fire") and (c.kind=="wolf" or c.kind=="viper") or has("ice") and c.kind=="ember" then power=power*1.4 end
    if has("drain") then
        local d=S.data
        d.hp=min(C.Survival.max,d.hp+max(1,math.floor(min(c.hp,power)*.18)))
        S.Emit("stats")
    end
    damage(e,c,power,crit,a.tint)
    -- A volley shares a single attack record. Each knife strike has a
    -- different flurry index, but a volley or sweep only lands once audibly.
    local beat=a.flurryBeat or 1
    if a.heardBeat~=beat then
        a.heardBeat=beat
        local element=impacts[a.ammo] or impacts[w.element] or impacts[a.rune]
        Audio.Play(crit and "crit" or "hit",crit and .73 or .42)
        if element then Audio.Play(element,skill and .54 or .38) end
    end
    local stun=skill and (w.kind=="hammer" or w.id=="star") and 2 or .13
    if has("ice") then stun=skill and 2.4 or .65 end
    if has("shock") or skill and w.id=="harpoon_steel" then stun=max(stun,.82) end
    if not c.dead then
        c.stun=max(c.stun or 0,stun)
        if stun>.25 or not c.elite then c.wind,c.dash,c.cd=nil,nil,.54 end
        if has("fire") or has("poison") then
            c.dotLeft=has("poison") and 4 or 3
            c.dotPower=math.ceil(a.power*.2)
            c.dotTint=colors[has("poison") and "poison" or "fire"]
            c.dotTime=c.dotTime or .5
        end
        if skill and (w.id=="tusk" or w.kind=="shotgun") then
            local dir=math.atan(c.y-e.player.y,c.x-e.player.x)
            for j=1,6 do
                local x,y=c.x+.27*cos(dir),c.y+.27*sin(dir)
                if not M.walkable(x,y,S.data.island.nodes) then break end
                c.x,c.y=x,y
            end
        end
    end
    if has("shock") and not a.chained then
        a.chained=true
        for _,other in ipairs(e.crabs) do
            if other~=c and not other.dead and M.dist(c,other)<(skill and 6 or 3.8) and trace(c,other) then
                effect(e,"arc",c,colors.shock,.32,other)
                damage(e,other,a.power*.65,false,colors.shock)
                other.stun=max(other.stun or 0,.6)
                other.wind,other.dash=nil,nil
                if not skill then break end
            end
        end
    end
end
local function fire(e,a,angle)
    local p=e.player
    local shot={x=p.x,y=p.y,dx=cos(angle),dy=sin(angle),left=a.weapon.range+.75,
        speed=a.weapon.kind=="staff" and 11 or a.weapon.ammo=="round" and 29 or 19,
        a=a,hit={},pierce=a.skill and a.weapon.kind=="bow"}
    table.insert(e.combat.shots,shot)
end
function D.attack(e,skill)
    local b=e.combat
    if not e.player or S.data.dead or b.evade>0 or b.cd>0 or (skill and b.skill>0) then return false,"cooldown" end
    local w=A.current()
    local c=D.target(e,w.range)
    if not c then return false,"far" end
    local d=A.data()
    local ammo=A.magazine(w)
    if ammo then
        if d.ammo[ammo]<1 then return false,"empty" end
        d.ammo[ammo]=d.ammo[ammo]-1
    end
    local p=e.player
    local dir=math.atan(c.y-p.y,c.x-p.x)
    p.face=dir
    b.cd=w.delay
    if skill then b.skill=6 end
    b.combo=b.streak>0 and b.combo%3+1 or 1
    b.streak=.92
    local a={weapon=w,power=A.power(w),crit=(skill and (w.kind=="pistol" or w.kind=="knife")) or math.random(100)<=w.crit,
        rune=d.runes[w.id],skill=skill,ammo=ammo,dir=dir}
    a.tint=colors[w.element] or colors[a.rune] or colors[ammo] or (skill and 0xffce45 or 0xffefba)
    b.motion={at=e.time,duration=min(w.delay,.44),dir=dir,kind=w.kind,combo=b.combo,skill=skill}
    Audio.Play(w.kind,skill and .78 or .63)
    if w.ranged then
        local count=w.kind=="shotgun" and (skill and 7 or 3) or (skill and w.kind=="crossbow" and (w.id=="repeater" and 5 or 3) or 1)
        for j=1,count do fire(e,a,dir+(j-(count+1)*.5)*.135) end
        effect(e,"muzzle",p,a.tint,.18,c)
    else
        local circle=skill and (w.kind=="axe" or w.kind=="hammer" or w.id=="star")
        local radius=w.range+(circle and 1.1 or 0)
        local pierce=w.kind=="spear" or w.kind=="trident"
        local sweep=w.kind=="hammer" or w.kind=="axe"
        effect(e,circle and "ring" or pierce and "thrust" or "swing",p,a.tint,.32,{x=p.x+cos(dir)*radius,y=p.y+sin(dir)*radius},radius)
        for _,o in ipairs(e.crabs) do
            if not o.dead and M.dist(p,o)<=radius and trace(p,o) then
                local dx,dy=o.x-p.x,o.y-p.y
                local forward=dx*cos(dir)+dy*sin(dir)
                local side=abs(dx*sin(dir)-dy*cos(dir))
                if o==c or circle or (pierce and forward>0 and side<(skill and 1.35 or .65)) or (sweep and forward>.42*M.dist(p,o)) then
                    if skill and w.kind=="knife" then
                        a.crit=false
                        onHit(e,o,a,.89)
                        if not o.dead then b.flurry={target=o,attack=a,at=e.time,next=2} end
                    else
                        onHit(e,o,a,skill and 1.85 or (b.combo==3 and w.kind=="knife" and 1.3 or 1))
                    end
                end
            end
        end
    end
    return true
end
function D.dodge(e,mx,my)
    if not e.player or S.data.dead then return false end
    local b=e.combat
    if b.roll>0 then return false end
    local a=mx*mx+my*my>.04 and math.atan(my,mx) or e.player.face
    b.roll,b.evade,b.rollAngle=2.35,.32,a
    b.motion,b.flurry=nil,nil
    Audio.Play("roll",.61)
    return true
end
function D.rollMove(e,dt,move)
    local b=e.combat
    local a=b.rollAngle
    local step=min(dt,b.evade)*10.5
    for i=1,math.ceil(step/.15) do
        local d=min(.15,step)
        move(e.player,cos(a)*d,sin(a)*d)
        step=step-d
    end
    e.player.face=a
end
local function projectile(e,s,dt)
    local distance=min(s.left,s.speed*dt)
    local n=math.ceil(distance/.22)
    for j=1,n do
        local step=distance/n
        s.x,s.y=s.x+s.dx*step,s.y+s.dy*step
        s.left=s.left-step
        if M.blockedShot(s.x,s.y,S.data.island.nodes) then return true end
        for _,o in ipairs(e.crabs) do
            if not o.dead and not s.hit[o] and M.dist(o,s)<.82 then
                s.hit[o]=true
                local a=s.a
                onHit(e,o,a,a.skill and 1.65 or 1)
                if a.skill and a.weapon.kind=="staff" then
                    effect(e,"ring",o,colors.ice,.45,nil,3.8)
                    for _,v in ipairs(e.crabs) do
                        if v~=o and not v.dead and M.dist(o,v)<3.8 and trace(o,v) then onHit(e,v,a,1.2) end
                    end
                end
                if not s.pierce then return true end
            end
        end
    end
    return s.left<.001
end
function D.tick(e,dt)
    local b=e.combat
    for _,key in ipairs({"cd","skill","roll","evade","streak"}) do b[key]=max(0,b[key]-dt) end
    local combo=b.flurry
    if combo then
        local target=combo.target
        while b.flurry and e.time-combo.at>=(combo.next-1)*.085 do
            if target.dead or M.dist(e.player,target)>combo.attack.weapon.range+.45 or not trace(e.player,target) then
                b.flurry=nil
                break
            end
            combo.attack.crit=combo.next==3
            combo.attack.flurryBeat=combo.next
            onHit(e,target,combo.attack,.89)
            combo.next=combo.next+1
            if combo.next>3 then b.flurry=nil end
        end
    end
    if b.motion and e.time-b.motion.at>b.motion.duration then b.motion=nil end
    for i=#b.shots,1,-1 do if projectile(e,b.shots[i],dt) then table.remove(b.shots,i) end end
    for i=#b.fx,1,-1 do
        local fx=b.fx[i]
        if e.time-fx.at>fx.life then table.remove(b.fx,i) end
    end
    for _,c in ipairs(e.crabs) do
        if not c.dead then
            c.stun=max(0,(c.stun or 0)-dt)
            c.flash=max(0,(c.flash or 0)-dt)
            if c.broken then c.broken=c.broken-dt;if c.broken<=0 then c.broken=nil end end
            if c.dotTime then
                c.dotTime=c.dotTime-dt
                if c.dotTime<=0 then
                    damage(e,c,c.dotPower,false,c.dotTint)
                    c.dotLeft=c.dotLeft-1
                    c.dotTime=c.dotLeft>0 and .5 or nil
                end
            end
        end
    end
end
return D
