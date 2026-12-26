-- Species share steering and wind-up indicators. The impact area belongs to
-- the attack, so the preview remains in place when a player dodges.
local W={}
local types={
 crab={name="岩蟹",hp=2,attack="bite",radius=2.35,damage=11,speed=2.15,drop="coin",color=0xee5231},
 boar={name="山猪",hp=3,attack="rush",radius=1.45,damage=16,speed=2.5,drop="cloth",color=0x924827},
 jelly={name="电水母",hp=2,attack="pulse",radius=3.6,damage=8,speed=1.3,drop="glow_kelp",color=0x54defb},
 idol={name="星石卫",hp=4,attack="shot",radius=2.2,damage=16,speed=1.1,drop="glass",color=0x36f8ca},
 bat={name="礁翼蝠",hp=2,attack="rush",radius=1.2,damage=10,speed=3.4,drop="cloth",color=0x755297},
 viper={name="红树蝮",hp=2,attack="bite",radius=2.7,damage=9,speed=3.1,drop="herb",color=0x8bb838},
 bee={name="守巢蜂",hp=1,attack="shot",radius=1.6,damage=8,speed=3.25,drop="honey",color=0xffb320},
 ember={name="熔甲蟹",hp=3,attack="pulse",radius=3.1,damage=14,speed=1.9,drop="sulfur",color=0xff6224},
 wolf={name="霜狼",hp=3,attack="rush",radius=1.5,damage=15,speed=3.5,drop="frost_berry",color=0xafdef4},
 wraith={name="雷石灵",hp=3,attack="shot",radius=2.6,damage=13,speed=1.6,drop="abyssal_relic",color=0xc899ff},
}
local habitats={near_1="crab",wind="boar",reef="jelly",cache="idol",calm_lighthouse="bat",
    near_2="jelly",kelp_mangrove="viper",mid_1="bee",deep_bazaar="bat",volcano_1="ember",glacier_1="wolf",storm_1="wraith"}
function W.spawn(m,i,dead)
    local a=m.crabs[i]
    local k=habitats[m.id]
    local s=types[k]
    local elite=i==#m.crabs
    local hp=s.hp*(elite and 20 or 10)
    return {x=a[1],y=a[2],id=i,hp=hp,maxHp=hp,elite=elite,cd=.7,dead=dead,kind=k,spec=s,radius=s.radius}
end
function W.tick(m,c,p,dt,move,hit)
    local s=c.spec
    local home=m.crabs[c.id]
    local dx,dz=p.x-c.x,p.y-c.y
    local dist=math.sqrt(dx*dx+dz*dz)
    c.cd=math.max(0,c.cd-dt)
    if c.dash then
        local step=math.min(c.dash,dt*17)
        move(c,c.ux*step,c.uz*step)
        c.dash=c.dash-step
        if m.dist(c,p)<s.radius then hit(s.damage,s.name,c.kind); c.dash=0 end
        if c.dash<=0 then c.dash=nil end
    elseif c.wind then
        c.wind=c.wind-dt
        if c.wind<=0 then
            c.wind,c.cd=nil,2
            if s.attack=="rush" then c.dash=c.range
            elseif m.dist(c.aim,p)<s.radius then hit(s.damage,s.name,c.kind) end
        end
    else
        local reach=({rush=5.8,shot=6.6,pulse=3,bite=1.95})[s.attack]
        local chase=dist<8 and (p.x-home[1])^2+(p.y-home[2])^2<144
        if chase and dist<reach and c.cd<=0 then
            c.wind=s.attack=="bite" and .68 or 1.05
            c.face=math.atan(dx,dz)
            c.ux,c.uz=math.sin(c.face),math.cos(c.face)
            c.range=math.min(7,dist+1.45)
            c.aim=s.attack=="shot" and {x=p.x,y=p.y} or {x=c.x,y=c.y}
        else
            if not chase then dx,dz=home[1]-c.x,home[2]-c.y end
            local r=math.sqrt(dx*dx+dz*dz)
            if r>(chase and 1.28 or .25) then
                c.face=math.atan(dx,dz)
                move(c,dx*dt*s.speed/r,dz*dt*s.speed/r)
            end
        end
    end
end
return W
