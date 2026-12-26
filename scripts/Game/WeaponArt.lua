-- Rigid parts in right-hand space. Local +Z is the direction of attack.
local Mesh=require("Game/PalmMesh")
local A=require("Game/Arsenal")
local Art={}
local sin,cos,pi=math.sin,math.cos,math.pi
local steel,oak,iron,gold,ivory=0xbce6f4,0x9b5527,0x283854,0xffbc37,0xfff2cc
local palette={fire=0xff4815,shock=0xa865ff,ice=0x20dafa,drain=0x42efae,poison=0x78e027}
local function model(hero,mat,w)
    local m=Mesh.new(hero.arms[2],"Gear_"..w.id)
    local k=w.kind
    local c=palette[w.element] or (w.id=="claw" and 0xff4723 or w.id=="tusk" and ivory or steel)
    local band=w.tier>=3 and gold or iron
    local function shaft(length,width,color)
        m:beam(0,0,-.3,0,0,length,width,color)
        m:box(0,0,.18,.16,.16,.11,band)
    end
    local function point(x,z,width,len,tint)
        local a=Vector3(x-width,0,z)
        local b=Vector3(x+width,0,z)
        local tip=Vector3(x,0,z+len)
        local top=Vector3(x,width*.6,z+.08)
        local under=Vector3(x,-width*.6,z+.08)
        m:face(a,top,tip,nil,tint,1.13,true)
        m:face(b,top,tip,nil,tint,.72,true)
        m:face(a,under,tip,nil,tint,.77,true)
        m:face(b,under,tip,nil,tint,.86,true)
    end
    if k=="knife" then
        shaft(.34,.072,oak)
        m:box(0,0,.33,.57,.14,.11,band)
        point(0,.37,.21,1.1,c)
    elseif k=="spear" or k=="trident" then
        shaft(1.49,.062,w.tier>=4 and iron or oak)
        m:box(0,0,1.42,.21,.18,.25,band)
        point(0,1.5,.17,.78,c)
        if k=="trident" then
            for _,s in ipairs({-1,1}) do
                m:beam(0,0,1.31,.36*s,0,1.61,.07,band)
                point(.36*s,1.58,.127,.54,c)
            end
            m:gem(0,.09,1.46,.145,.13,.16,w.id=="star" and 0x2966ef or c,6)
        end
    elseif k=="axe" or k=="hammer" then
        local wide=w.id=="lava"
        shaft(1.24,.075,oak)
        if k=="hammer" then
            m:box(0,0,1.14,1.16,.51,.54,iron)
            for _,s in ipairs({-1,1}) do
                m:box(s*.49,0,1.14,.19,.56,.63,c)
                m:box(s*.27,0,1.14,.1,.54,.6,band)
            end
        else
            m:box(0,0,1.02,.39,.26,.39,iron)
            for i=1,wide and 2 or 1 do
                local s=i==1 and 1 or -1
                m:beam(0,0,1,.47*s,0,1,.15,wide and iron or steel)
                m:beam(.44*s,0,.61,.59*s,0,1,.083,c)
                m:beam(.59*s,0,1,.44*s,0,1.4,.083,c)
            end
        end
        m:gem(0,.23,1.03,.15,.11,.15,band,6)
    elseif k=="bow" or k=="crossbow" then
        local b=k=="bow"
        local len=b and 1.11 or .82
        if not b then shaft(1.28,.13,oak);m:box(0,.11,.71,.33,.18,.6,band) end
        local z=b and .21 or 1
        for _,s in ipairs({-1,1}) do
            m:beam(0,0,z,len*.62*s,0,z-.12,.068,b and (w.element and c or oak) or steel)
            m:beam(len*.62*s,0,z-.12,len*s,0,z-.51,.055,band)
            m:beam(len*s,0,z-.51,0,0,z-.63,.014,ivory)
        end
        m:beam(0,.09,z-.63,0,.09,z+.44,.026,ivory)
        point(0,z+.37,.108,.32,c)
    elseif k=="whip" then
        shaft(.5,.068,iron)
        for i=1,10 do
            m:beam(sin(i-1)*.19,0,.5+(i-1)*.147,sin(i)*.19,0,.5+i*.147,.044,i%2==0 and steel or c)
        end
    elseif k=="staff" then
        shaft(1.46,.074,iron)
        m:box(0,0,1.35,.28,.26,.23,gold)
        m:gem(0,0,1.76,.28,.25,.49,c,5)
        point(0,1.94,.18,.52,ivory)
    else
        shaft(.72,.105,oak)
        for i=1,k=="shotgun" and 2 or 1 do
            local x=(i-1)*.21
            m:box(x,.15,.8,.185,.19,1.27,iron)
            m:box(x,.15,1.36,.21,.215,.16,gold)
            m:box(x,.15,1.444,.135,.135,.025,iron)
        end
    end
    local n=m:finish(mat)
    n.position=Vector3(0,-.39,.09)
    return n
end
function Art.update(R,e,step)
    local hero,b=R.hero,e.combat
    local w=A.current()
    if hero.weaponId~=w.id then
        if hero.gear then hero.gear:Remove() end
        hero.gear=model(hero,R.mat,w)
        hero.weaponId=w.id
    end
    local motion=b.motion
    local swing=motion and math.min(1,(e.time-motion.at)/motion.duration) or 0
    local k=sin(swing*pi)
    local facing=motion and motion.dir or e.player.face
    local roll=b.evade>0 and (1-b.evade/.32) or 0
    local rollAngle=360*roll
    local sweep=motion and (motion.combo%2==0 and -1 or 1) or 1
    local slash=(w.kind=="axe" or w.kind=="knife" or w.kind=="whip")
    local yaw=slash and k*60*sweep or 0
    if motion and motion.skill and w.kind=="axe" then yaw=360*swing end
    hero.body.rotation=Quaternion(0,90-facing*180/pi+yaw+sin(e.swing*8)*32,0)*Quaternion(rollAngle,0,step*3)
    local fall=sin(roll*pi)
    local pos=hero.body.position
    if fall>0 then
        local z=sin(rollAngle*pi/180)
        hero.body.position=pos+Vector3(-cos(facing)*z,1-cos(rollAngle*pi/180)-.24*fall,-sin(facing)*z)
    end
    local lift=w.ranged and -26 or -12
    local armPitch=lift+step*14-sin(e.swing*8)*84
    if motion then
        if w.ranged then armPitch=lift-k*14
        elseif w.kind=="hammer" then armPitch=-15-72*sin(swing*2*pi)*(1-swing)
        else armPitch=lift-k*33 end
    end
    hero.arms[2].rotation=Quaternion(armPitch,slash and -k*42*sweep or 0,0)
    hero.gear.rotation=Quaternion(w.ranged and 17 or -5,w.ranged and -9 or 5,0)
    if w.ranged then hero.arms[1].rotation=Quaternion(-52-k*14,0,0) end
    R.missiles=R.missiles or {}
    for i,s in ipairs(b.shots) do
        local v=R.missiles[i]
        if not v or v.color~=s.a.tint then
            if v then v.node:Remove() end
            local m=Mesh.new(R.scene,"Projectile")
            m:box(0,0,0,.075,.08,.76,s.a.tint)
            m:gem(0,0,.38,.123,.11,.19,s.a.tint,5)
            v={node=m:finish(R.mat,false),color=s.a.tint}
            R.missiles[i]=v
        end
        v.node.enabled=true
        v.node.position=Vector3(s.x,e.map.floor(s.x,s.y)+1.1,s.y)
        v.node.rotation=Quaternion(0,math.atan(s.dx,s.dy)*180/pi,0)
    end
    for i=#b.shots+1,#R.missiles do R.missiles[i].node.enabled=false end
end
return Art
