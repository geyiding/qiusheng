local Mesh=require("Game/PalmMesh")
local Art={}
local sin,cos,pi=math.sin,math.cos,math.pi
local dark,ivory,amber,red,wood,slate=0x263445,0xffedc6,0xffb32d,0xcf3929,0x8c4829,0x52627a
local colors={signal=0xb8382c,shell=0xff83ab,roots=0x438047,hive=0xed9422,bank=0x265eae,forge=0x4b3a48,frozen=0x94e4ff,storm=0x7440ae}
local minerals={glass=0xbdeae8,metal=0x98bddb,clay=0xd46c39,straw=0xf5bb38,scrap=0xde7334,obsidian=0x41315a,ice_crystal=0x70dfff,sulfur=0xffd712,
    herb=0xbbf686,glow_kelp=0x26fac3,honey=0xffb320,egg=ivory,frost_berry=0x85acff,pumpkin=0xff7621,bud1=0xff6e87,bud2=0x45d6fe}
function Art.tint(o,default) return minerals[o.material] or default end
function Art.box(m,o,open)
    local c=colors[o.box]
    local edge=o.strongbox and amber or ivory
    if o.box=="shell" then
        for i=-3,3 do
            m:gem(.23*i,.36,.35,.26,open and .93-.037*i*i or .48,.25,i%2==0 and c or edge,6)
        end
        m:gem(0,.24,0,1,.32,.89,c,9)
        if not open then m:gem(0,.62,-.21,.39,.4,.39,ivory,10) end
        return
    end
    local round=o.box=="hive" or o.box=="storm" or o.box=="roots"
    if round then
        m:loft(0,-.12,0,8,c,{{0,.64},{.4,.85},{.96,.7}})
        for i=1,3 do m:disc(0,.25*i,0,.875-i*.04,.065,edge) end
        m:disc(0,.85,0,.7,.06,open and dark or edge)
        if not open then m:loft(0,.9,0,8,c,{{0,.74},{.34,.3}}) end
    else
        m:box(0,.38,0,1.67,.86,1.15,c)
        m:box(0,.83,0,1.58,.05,1.02,dark)
        m:box(0,open and 1.25 or .99,open and .55 or 0,1.74,open and .93 or .27,open and .19 or 1.21,c)
        for i=-1,1,2 do m:box(i*.62,.42,0,.13,.91,1.23,edge) end
        m:box(0,.09,0,1.78,.14,1.24,slate)
        if not open then m:box(0,.89,0,1.78,.1,1.25,edge) end
        if o.box=="frozen" and not open then
            for i=-2,2 do m:gem(i*.31,1.16,0,.2,.27+cos(i)*.25,.2,0xb9faff,5) end
        end
    end
    if not open then
        m:gem(0,.68,-.74,.23,.3,.12,edge,5)
        if o.strongbox then m:gem(0,1.62,0,.31,.41,.31,amber,6) end
    end
end
local function booth(m,c)
    m:box(0,.46,0,2.9,1,1.65,wood)
    m:box(0,1,0,3.1,.12,1.85,0xd98e51)
    for i=-1,1,2 do m:box(i*1.29,1.7,.56,.15,2.4,.15,dark) end
    for i=-3,3 do
        local tint=i%2==0 and c or ivory
        m:box(i*.48,2.68,0,.48,.16,2.62,tint)
        m:box(i*.48,2.41,-1.25,.48,.46,.13,tint)
        m:gem(i*.36,1.23,-.31,.19,.21,.22,i%2==0 and amber or red,6)
    end
end
function Art.prop(m,o,s,a,lit)
    local k=o.structure or o.kind
    if o.hall and not lit then
        if o.hall=="reef_gem" then
            for i=-3,3 do
                m:beam(0,.1,0,i*.34,.84+.36*cos(i),.3,.13,0xee5473)
                m:gem(i*.23,.89,.05,.26,1.21-.20*math.abs(i),.34,i%2==0 and 0x53fafa or 0x009acf,5)
            end
        else
            Art.box(m,{box="bank",strongbox=true},false)
            m:disc(0,1.25,0,.66,.17,amber,12)
            m:disc(0,1.43,0,.44,.12,0x16bbad,8)
        end
    elseif o.task=="harvest" then
        for i=-1,1 do
            m:box(i*1.23,.08,0,1,.15,3.2,0x8d5230)
            for j=-1,1 do
                local x=i*1.23+j*.13
                m:gem(x,.23,j,.48,.2,.41,0x537d26,6)
                if not lit then
                    m:gem(x,.51,j,.41,.36,.41,0xf58a13,9)
                    m:disc(x,.8,j,.085,.16,0x467125,5)
                end
            end
        end
    elseif o.task=="bud1" or o.task=="bud2" then
        m:disc(0,.05,0,1.17,.14,0x5baaa1,10)
        local s=lit and 1.25 or .48
        for i=-2,2 do
            local color=o.task=="bud1" and 0xff654d or 0x43ddea
            m:beam(0,.16,0,i*.37,.16+s*.63,.1,.13,color)
            m:beam(i*.37,.16+s*.63,.1,i*.38,.16+s*(1.45+.21*sin(i)),.1,.096,color)
        end
    elseif k=="mangrove" or k=="orchard" then
        for i=1,5 do
            local b=a+i*1.256
            if k=="mangrove" then m:beam(cos(b)*s,-.18,sin(b)*s,0,1.57*s,0,.1*s,wood)
            else m:beam(0,.9*s,0,cos(b)*.8*s,1.87*s,sin(b)*.8*s,.12*s,wood) end
            m:gem(.68*cos(b)*s,(2.4+.32*sin(i))*s,.68*sin(b)*s,1.09*s,.92*s,1.04*s,k=="mangrove" and 0x137762 or 0x85b934,7,b)
            if k=="orchard" then m:gem(1.4*cos(b)*s,2.28*s,1.4*sin(b)*s,.19,.22,.2,0xff8128,6) end
        end
        m:disc(0,-.25*s,0,.27*s,2.85*s,wood)
    elseif k=="ice" or k=="basalt" then
        for i=-1,1 do
            local c=k=="ice" and (i==0 and 0x78cfed or 0x3c9bd1) or 0x3b3041
            local h=s*(2.3+cos(i*2+a))
            m:loft(i*.48*s,-.35,0,6,c,{{0,.51*s},{h,.39*s,nil,.2*i},{h+.72,.05,nil,.26*i,0,k=="ice" and 0xddffff or 0xe55029}},a)
        end
    elseif k=="awning" then
        if a<1.1 then booth(m,a<.6 and red or 0x008981); return true end
        m:disc(0,-.15,0,.44*s,1.1*s,wood)
        m:disc(0,.7*s,0,.47*s,.12,dark)
        m:disc(0,.95*s,0,.44*s,.1,amber)
    elseif k=="lighthouse" then
        m:loft(0,-.4,0,12,ivory,{{0,1.85},{1,1.65},{2.4,1.46,nil,0,0,red},{3.7,1.25},{5,1.12,nil,0,0,red},{6,.98}})
        m:disc(0,5.6,0,1.57,.32,dark,12)
        m:disc(0,5.93,0,.98,1.5,lit and amber or 0x63b4cb,10)
        for i=1,8 do m:disc(cos(i*pi/4),5.9,sin(i*pi/4),.075,1.56,dark,5) end
        m:loft(0,7.42,0,10,red,{{0,1.49},{1.02,.12}})
        m:box(0,.81,-1.58,.78,1.62,.22,wood)
    elseif k=="windmill" then
        m:loft(0,-.25,0,8,ivory,{{0,1.73},{4.3,1.24}})
        m:loft(0,4,0,8,red,{{0,1.85},{1.67,.22}})
        m:box(0,.75,-1.46,.81,1.56,.3,wood)
    elseif k=="bazaar_shop" or k=="bazaar_tavern" then
        booth(m,k=="bazaar_shop" and 0x2369b7 or red)
    elseif k=="bazaar_dock" then
        for i=-3,3 do m:box(i*.44,.16,0,.43,.29,2.8,0xac6934) end
        m:box(-1,1.98,0,.36,4,.42,wood)
        m:beam(-1,3.9,0,2,4.9,0,.14,amber)
        m:beam(1.9,4.86,0,1.9,1.8,0,.046,dark)
        m:box(1.9,1.42,0,1,.86,1,wood)
    elseif k=="hotspring" then
        m:disc(0,.06,0,2.3,.15,0x3de3e1,16)
        for i=1,12 do m:gem(2.16*cos(i*pi/6),.22,2.16*sin(i*pi/6),.59,.44,.51,slate,7) end
    elseif k=="obsidian_forge" then
        m:loft(0,-.32,0,10,slate,{{0,2.1},{.68,2},{1.09,1.63}})
        m:disc(0,.81,0,1.63,.1,0xff5222,12)
        m:disc(0,.94,0,1.18,.1,amber,10)
        for i=-1,1,2 do
            m:box(1.48*i,1.52,.5,.7,3.26,.94,dark)
            for j=1,3 do m:box(1.48*i,j,.5,.8,.15,1.02,0xe97c27) end
        end
        m:box(0,3.42,.5,4.2,.5,.91,slate)
        m:box(0,2.83,.5,.52,.88,.53,wood)
        m:box(0,2.36,.5,1.58,.69,.91,dark)
        m:box(0,2.04,.5,1.63,.12,.94,red)
        for j=1,7 do m:gem(cos(j*2)*.9,1.25+.27*sin(j),sin(j*2)*.9,.2,.3,.19,0xff7320,5) end
    elseif k=="cryo_tower" then
        local c=lit and amber or 0x4ddfff
        m:loft(0,-.2,0,8,dark,{{0,1.51},{2,1.28},{2.46,.81},{4,.78}})
        for i=1,4 do m:disc(0,2.3+i*.42,0,.9,.22,c) end
        m:box(0,1.1,-1.28,1.5,1.31,.31,slate)
        m:box(0,1.1,-1.48,1.14,.96,.14,c)
        m:disc(0,4.2,0,1.13,.19,ivory)
    elseif k=="coral_altar" then
        m:disc(0,.02,0,1.85,.32,0x2c989e,12)
        for i=-4,4 do
            m:gem(i*.4,1.34,.45,.44,1.82-.065*i*i,.47,i%2==0 and 0xff888e or ivory)
        end
        m:gem(0,.39,-.43,1.79,.31,1.28,0xda5490)
        m:gem(0,1.22,-.62,.78,.78,.78,lit and amber or 0x8dfcff,12)
    elseif k=="totem" or k=="storm_pillar" then
        local c=lit and 0xffd846 or k=="totem" and 0x46dda4 or k=="storm_pillar" and 0xc473ff or 0xff7284
        m:disc(0,0,0,1.48,.33,slate)
        m:loft(0,.31,0,6,dark,{{0,1},{.66,.73},{2.86,.6},{3.2,.94}})
        for i=1,3 do m:disc(0,.97*i,0,.84,.16,c,6) end
        m:gem(0,4.2,0,.65,1,.65,c,6)
        if k=="totem" then
            for i=-1,1,2 do
                m:box(i*.4,2.42,-.6,.37,.3,.18,c)
                m:beam(i*.68,1.7,0,i*1.9,2.58,0,.18,wood)
            end
        end
    else return false end
    return true
end
function Art.rotor(root,mat)
    local m=Mesh.new(root,"Blades")
    for i=0,3 do
        local a=i*pi/2
        m:beam(0,0,0,cos(a)*2.86,sin(a)*2.86,0,.09,wood)
        for j=1,6 do
            local d=.78+j*.34
            m:beam(cos(a)*d,sin(a)*d,0,cos(a)*d-sin(a)*.64,sin(a)*d+cos(a)*.64,0,.14,ivory)
        end
    end
    m:gem(0,0,-.17,.37,.37,.32,amber)
    local n=m:finish(mat)
    n.position=Vector3(0,3.8,-1.94)
    return n
end
function Art.animal(root,mat,c)
    local m=Mesh.new(root,c.kind)
    local k,col=c.kind,c.spec.color
    local y,z=.91,.58
    if k=="wolf" or k=="boar" then
        local wolf=k=="wolf"
        m:gem(0,.73,0,.56,.54,.97,col,8)
        m:gem(0,1,.77,.51,.49,.5,col,7)
        m:gem(0,.89,1.2,.32,.21,.29,wolf and dark or 0xde9478)
        for i=-1,1,2 do
            for j=-1,1,2 do m:box(i*.34,.35,j*.56,.24,.68,.28,dark) end
            m:loft(i*.32,1.26,.71,5,col,{{0,.24},{.42,.02,nil,.09*i}})
            if not wolf then m:beam(.29*i,.71,1.19,.5*i,1.14,1.43,.073,ivory) end
        end
        m:beam(0,.73,-.77,0,1.16,wolf and -1.69 or -1.16,.12,col)
        y,z=1.15,1.21
    elseif k=="viper" then
        for j=0,10 do
            local t=j*.59
            m:gem(.62*cos(t),.22+j*.04,.52*sin(t),.31,.27,.26,j%2==0 and col or 0x377443,6)
        end
        m:beam(.54,.57,0,0,1.24,.28,.23,col)
        m:gem(0,1.3,.5,.53,.31,.46,col)
        m:beam(0,1.23,.85,0,1.19,1.4,.026,red)
        y,z=1.38,.9
    elseif k=="jelly" then
        m:loft(0,.67,0,10,col,{{0,.98},{.48,.89},{.88,.53},{.98,.26}})
        m:disc(0,.66,0,1,.14,0xe289fa,10)
        for i=1,7 do m:beam(.62*cos(i),.7,.62*sin(i),.81*cos(i+.48),.11,.81*sin(i+.48),.065,0xcd8bfa) end
        y,z=1.08,.91
    elseif k=="bee" or k=="bat" then
        m:gem(0,.83,0,.43,.48,.65,col)
        for i=-1,1,2 do
            if k=="bee" then
                m:gem(i*.6,1.22,-.12,.55,.15,.61,ivory)
                m:gem(0,.82,i*.23,.46,.47,.14,dark)
            else
                m:face(Vector3(i*.25,1,.38),Vector3(i*1.46,1.51,.06),Vector3(i*1.12,1.05,-.76),Vector3(i*.25,.84,-.4),col,1,true)
                m:loft(i*.23,1.11,.23,4,dark,{{0,.16},{.38,.01}})
            end
        end
    elseif k=="ember" then
        m:gem(0,.64,0,.85,.49,.66,dark)
        for i=-1,1,2 do
            m:gem(i*.93,.72,.68,.39,.37,.42,col,6)
            for j=-1,1 do m:beam(i*.5,.46,j*.34,i*1.12,.04,j*.48,.1,col) end
        end
        m:gem(0,1.1,0,.42,.45,.42,col,5)
    else
        m:gem(0,.85,0,.79,.75,.65,slate,6)
        m:gem(0,.87,.65,.26,.41,.16,col,5)
        m:gem(0,1.73,0,.59,.49,.49,dark,6)
        for i=-1,1,2 do
            m:gem(i*.95,1.04,0,.31,.47,.38,slate,6)
            m:gem(i,1.58,0,.22,.38,.22,col,5)
        end
        y,z=1.83,.42
    end
    for i=-1,1,2 do
        m:gem(i*.195,y,z,.131,.14,.088,ivory,6)
        m:gem(i*.195,y,z+.076,.065,.082,.046,dark,5)
    end
    return m:finish(mat)
end
return Art
