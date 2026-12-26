local Mesh=require("Game/PalmMesh")
local Art=require("Game/IslandArt")
local A={}
local sin,cos,pi=math.sin,math.cos,math.pi
local bark,wood,oak,rope=0x75402c,0xb66a36,0xdb9651,0xffd783
local ink,steel,gold,coral,ivory=0x253348,0x466071,0xffbb32,0xe7492d,0xffedbf
local jade,mint=0x087c68,0x58f6cf
local function pennant(m,x,h,z,s)
    m:disc(x,h,z,.065,s,wood,6)
    local y=h+s
    m:face(Vector3(x,y,z),Vector3(x+1.45,y-.24,z+.16),Vector3(x,y-.64,z),nil,coral,1,true)
    m:face(Vector3(x+.05,y-.15,z-.02),Vector3(x+.62,y-.27,z+.04),Vector3(x+.05,y-.38,z-.02),nil,ivory,1,true)
end
local function palm(m,s,a)
    local dx,dz=cos(a)*s*.58,sin(a)*s*.58
    local t=3.45*s
    local levels={{-.38,.36*s}}
    for i=1,8 do
        local k=i/8
        levels[#levels+1]={k*t,(.28-k*.13)*s,nil,dx*k*k,dz*k*k,i%2==0 and 0xb7723d or 0x97532e}
    end
    m:loft(0,0,0,7,wood,levels)
    for i=1,11 do
        local b=a+i*2.4
        local u,v=cos(b),sin(b)
        local high=i>7
        local len=(high and 1.68 or 2.42)*s*(.89+.13*sin(i*3.5+a))
        local color=high and (i%2==1 and 0x9bd635 or 0x78c535) or (i%2==1 and 0x369e42 or 0x138b55)
        local function p(k,w,y)
            return Vector3(dx+len*u*k-v*w*s,t+s*(sin(k*2.76)*(high and 1.04 or .64)+k*(high and .35 or -.89)+y),dz+len*v*k+u*w*s)
        end
        local l,r,bone=p(0,0,0),p(0,0,0),p(0,0,.07)
        for j=1,4 do
            local k=j*.25
            local wid=({.31,.43,.32,.012})[j]*(high and .86 or 1)
            local q,w,f=p(k,-wid,0),p(k,wid,0),p(k,0,.18*(1-k))
            m:face(bone,l,q,f,color,.98,true)
            m:face(bone,r,w,f,color,.79,true)
            if j==2 or j==3 then q,w=p(k+.09,-wid*.65,0),p(k+.08,wid*.69,0) end
            l,r,bone=q,w,f
        end
    end
    for i=1,3 do
        m:gem(dx+cos(i*2.1)*.27*s,t-.24*s,dz+sin(i*2.1)*.27*s,.22*s,.28*s,.22*s,0xbb6625,5)
    end
end
local function tree(m,s,a)
    m:loft(0,0,0,6,bark,{{-.42,.5*s},{.7*s,.28*s},{2.6*s,.19*s,.17*s,.2*s}})
    for i=1,4 do
        local b=a+i*2.1
        m:gem(cos(b)*.81*s,(2.1+i*.22)*s,sin(b)*.81*s,1.26*s,1.04*s,1.25*s,({0x12735b,0x1b9657,0x40ad52,0x71bb3c})[i],7,b)
    end
end
local function dock(m)
    for _,x in ipairs({-1.1,1.1}) do m:box(x,.49,.5,.27,.35,11,bark) end
    for i=0,18 do
        m:box(.025*sin(i),.71,-4.65+i*.55,2.96+.11*cos(i*1.71),.2,.529,({0xcb803e,0xe49e54,0xd68d49})[1+i%3],.016*sin(i))
        for _,x in ipairs({-1.15,1.15}) do m:disc(x,.815,-4.65+i*.55,.049,.018,steel,5) end
    end
    for _,x in ipairs({-1.47,1.47}) do
        for i=0,4 do
            local z=-4.6+i*2.56
            m:disc(x,-.5,z,.17,1.96,bark)
            m:disc(x,1.46,z,.16,.03,oak)
            for j=1,3 do m:disc(x,1.11+j*.063,z,.19,.046,rope) end
            if i<4 then
                m:beam(x,1.24,z,x,.98,z+1.28,.037,rope)
                m:beam(x,.98,z+1.28,x,1.24,z+2.56,.037,rope)
            end
        end
    end
    pennant(m,-1.48,1.48,5.64,1.55)
    for i=-3,3 do m:box(i*.49,.21,-6.88,.46,.34,3.4,oak) end
    for _,z in ipairs({-5.7,-8}) do m:box(0,.42,z,3.65,.17,.19,bark) end
    m:disc(-.7,.4,-7.2,.09,2.65,bark)
    m:face(Vector3(-.67,2.97,-7.2),Vector3(1.15,1.32,-7.05),Vector3(-.67,1.27,-7.2),nil,ivory,1,true)
    m:face(Vector3(-.67,1.63,-7.24),Vector3(.74,1.64,-7.13),Vector3(1,1.4,-7.12),Vector3(-.67,1.4,-7.23),coral,1,true)
end
local function chest(m,open,rich)
    local w=rich and 1.95 or 1.34
    m:box(0,.31,0,w,.65,.94,rich and 0x176c71 or wood)
    m:box(0,.05,0,w+.07,.13,.99,bark)
    m:box(0,.655,0,w-.1,.04,.86,ink)
    local band=rich and gold or 0xffca59
    for _,i in ipairs({-1,1}) do
        m:box(i*w*.35,.35,0,.15,.68,.99,band)
        m:box(i*w*.35,open and .91 or .79,open and .49 or 0,.15,open and .62 or .31,open and .27 or 1,band)
    end
    m:box(0,open and .91 or .79,open and .49 or 0,w,open and .58 or .28,open and .22 or .98,rich and jade or oak)
    m:box(0,.57,-.515,.27,.29,.09,band)
    m:box(0,.58,-.574,.07,.13,.04,ink)
    if rich and not open then m:gem(0,1.09,0,.31,.29,.23,mint,5) end
end
local function camp(m,built)
    for i=1,10 do
        local a=i*.6283
        m:gem(cos(a)*.73,.095,sin(a)*.73,.23,.18,.2,i%2==0 and 0x788083 or 0x575964,5,a)
    end
    for _,i in ipairs({-1,1}) do m:box(0,.2,0,1.32,.19,.23,bark,i*.74) end
    if not built then
        for i=1,3 do m:box(-1.2,.16*i,1,.21,.21,1.72,oak,i*.13) end
        pennant(m,-1.2,.3,1,1.9)
        return
    end
    local z=2.25
    m:box(0,.14,z,3.44,.23,2.52,bark)
    for _,i in ipairs({-1,1}) do
        local x=i*1.86
        local top,back=Vector3(0,2.62,z-1.5),Vector3(0,2.62,z+1.4)
        m:face(top,back,Vector3(x,.12,z+1.4),Vector3(x,.12,z-1.5),i<0 and 0xffb635 or 0xde602d,.95,true)
        m:face(top,Vector3(i*.82,.22,z-1.47),Vector3(x,.12,z-1.5),nil,ivory,.94,true)
        m:beam(x,.12,z-1.5,0,2.62,z-1.5,.055,oak)
    end
    m:box(0,.31,z,.95,.14,1.86,0x228983)
    m:box(0,.42,z+.7,.88,.18,.42,ivory)
    m:box(0,2.64,z,.12,.12,3.28,wood)
    pennant(m,0,2.6,z,1.08)
end
local function ship(m)
    for i=-5,5 do
        local k=1-(i/6)^2*.64
        m:box(0,.34,i*.88,3.85*k,.42,.86,i%2==1 and wood or oak)
        for _,v in ipairs({-1,1}) do
            local x=v*1.88*k
            m:box(x,.77,i*.88,.23,1.48+.88*sin(i*5+v),.92,bark,i*v*.11)
            m:box(x*.87,1.1,i*.88,.18,1.62+cos(i*3),.25,wood)
        end
    end
    m:beam(0,.25,1,-.9,6.74,1,.15,bark)
    m:box(-.57,5.46,1,5,.18,.17,wood)
    for i=0,6 do
        local x=-2.89+i*.64
        local y=3.6+.65*sin(i*2.2)
        m:face(Vector3(x,5.39,1),Vector3(x+.65,5.39,1),Vector3(x+.53,y,.48),Vector3(x,y+.32,.48),i%2==0 and ivory or 0xb73b25,.91,true)
    end
    for _,v in ipairs({-1,1}) do m:beam(-.9,6.47,1,v*1.53,1.37,-2.58,.039,rope) end
    pennant(m,-.91,6.45,1,1.02)
end
local function tower(m)
    for _,i in ipairs({-1,1}) do for _,j in ipairs({-1,1}) do
        m:beam(i*1.48,-.6,j*1.48,i,5,j,.15,bark)
        m:beam(i*1.35,.45,j*1.35,-i,3.64,j,.088,oak)
        m:beam(i*1.35,.45,j*1.35,i,3.64,-j,.088,wood)
    end end
    m:box(0,4.1,0,3.77,.34,3.77,wood)
    for i=-1,1,2 do
        for j=-1,1,2 do m:box(i*1.45,5.1,j*1.45,.14,2,.14,bark) end
        m:box(0,4.94,i*1.48,3.24,.12,.13,oak)
        m:box(i*1.48,4.94,0,.13,.12,3.24,oak)
    end
    for i=1,9 do m:box(0,i*.43,-1.48,1.12,.11,.18,oak) end
    for i=-1,1,2 do m:box(i*.5,2,-1.49,.11,4.8,.12,bark) end
    m:disc(0,4.32,0,.57,1.71,gold)
    m:loft(0,5.94,0,8,coral,{{0,2.78},{.24,2.74},{1.54,.19}})
    m:loft(0,6.2,0,8,ivory,{{0,2.77},{.17,2.46}})
    pennant(m,0,7.4,0,1.67)
end
local function ruins(m)
    for _,i in ipairs({-1,1}) do
        for j,z in ipairs({-5,0,4}) do
            local x=i*3.5
            local h=j==3 and 5.1 or (i==1 and j==1 and 1.2 or 3.8)
            m:box(x,0,z,1.75,1.67,1.75,steel)
            m:loft(x,.7,z,7,0x69928c,{{0,.79},{h,.67}})
            for _,u in ipairs({.78,h+.45}) do m:disc(x,u,z,.83,.23,0xf2c264,7) end
            m:box(x,h+.84,z,1.8,.52,1.8,j==3 and jade or 0x547d71)
            m:box(x,h+.65,-.75+z,.23,.41,.22,mint)
        end
    end
    m:box(0,6.42,4,9.5,.75,1.38,steel)
    m:box(0,6.87,4,9.87,.22,1.63,0x4c9882)
    m:gem(0,6.48,3.27,.91,1.01,.35,gold,5)
    m:gem(0,6.51,3.04,.53,.72,.34,mint,5)
    for i=-3,3 do
        m:box(i*1.19,6.4,3.28,.53,.32,.18,i==0 and jade or gold)
    end
end
function A.object(root,mat,o,taken,built,lit)
    local m=Mesh.new(root,o.kind)
    local k,s,a=o.kind,o.s or 1,o.a or (o.id or 0)*2.41
    if Art.prop(m,o,s,a,lit or taken) then return m:finish(mat) end
    if k=="fir" then
        m:disc(0,-.35,0,.23*s,2*s,bark,6)
        for i=1,3 do m:loft(0,(i-.35)*s,0,7,i==1 and 0x175554 or i==2 and 0x267365 or 0x439376,{{0,(1.65-i*.26)*s},{2.1*s,.05}},a) end
    elseif k=="coral" then
        local c=a<2 and 0xea5970 or a<4 and 0xfe8d42 or 0x9867bc
        for i=-2,2 do
            m:beam(0,-.13,0,i*.34*s,.72*s,0,.1*s,c)
            m:beam(i*.34*s,.72*s,0,i*.34*s,(1.15+.25*sin(i+a))*s,.11,.09*s,c)
        end
    elseif k=="obelisk" then
        m:loft(0,-.45,0,5,steel,{{0,.62*s},{2.5*s,.41*s},{3.3*s,.01}},a)
        m:disc(0,1.65*s,0,.53*s,.14,mint,5)
    elseif o.device=="wind" or k=="brazier" then
        m:loft(0,-.3,0,8,steel,{{0,.87},{1.6,.44},{1.89,1.07}})
        m:disc(0,1.59,0,1.08,.14,gold)
        m:disc(0,1.74,0,.94,.05,ink)
        pennant(m,-1,0,0,3)
    elseif o.device=="reef" then
        for i=-3,3 do m:gem(i*.24,.29,.32,.25,.83-.04*i*i,.28,i%2==0 and 0xff887d or ivory,6) end
        m:gem(0,.16,-.2,1,.24,.75,0xce5c94,8)
        if not taken then m:gem(0,.69,-.28,.37,.39,.37,ivory,9) end
    elseif o.device=="cache" then
        m:disc(0,0,0,1.2,.65,steel,12)
        m:disc(0,.65,0,1.24,.1,gold,12)
        for i=1,8 do m:box(0,.8,0,2,.1,.08,mint,i*pi/8) end
        m:gem(0,1.38,0,.37,.61,.37,mint,6)
    elseif k=="dock" then dock(m)
    elseif k=="palm" then
        if taken then m:loft(0,0,0,7,bark,{{-.25,.39},{.43,.28},{.46,.25,nil,0,0,oak}})
        else palm(m,s,a) end
    elseif k=="tree" then tree(m,s,a)
    elseif k=="boulder" or k=="rock" then
        if taken then s=.32 end
        m:gem(0,.38*s,0,s,1.02*s,.88*s,k=="rock" and 0x53617a or 0x828894,6,a)
        m:gem(-.65*s,.16*s,.19*s,.56*s,.54*s,.62*s,0x9c9e9c,6,a*.4)
        if k=="rock" and not taken then
            for i=-1,1 do m:gem(i*.36,.91+.23*cos(i*2),-.47,.22,.52,.19,Art.tint(o,i==0 and mint or 0x3ad2d1),5) end
        end
    elseif k=="bush" then
        for i=1,5 do
            local u,v=cos(i*2.5),sin(i*2.5)
            m:gem(u*.46,.42,v*.45,.6,.42,.54,i%2==0 and 0x4f9a28 or 0x2c8748,6)
            if not taken then m:gem(u*.73,.78,v*.73,.16,.19,.16,Art.tint(o,coral),6) end
        end
    elseif o.box then Art.box(m,o,taken)
    elseif k=="chest" or k=="vault" then chest(m,taken,k=="vault")
    elseif k=="camp" then camp(m,built)
    elseif k=="seal" then
        m:disc(0,-.23,0,.87,.55,steel)
        m:disc(0,.32,0,.72,.16,gold)
        m:disc(0,.48,0,.56,.56,jade,7)
        m:disc(0,1.05,0,.72,.15,gold)
        if not taken then m:gem(0,1.97,0,.48,.7,.48,mint,5) end
    elseif k=="spring" then
        for i=1,6 do m:gem(cos(i*1.047)*.56,.12,sin(i*1.047)*.56,.27,.31,.29,0x6c9899,6) end
        m:disc(0,.29,0,.57,.075,0x4ce3ef,10)
        m:gem(0,.87,0,.18,.34,.18,mint,6)
    elseif k=="log" then
        for i=1,3 do m:box(.04,.13+.085*i,i*.21-.35,1.89-i*.18,.24,.24,i==2 and oak or bark,i*.24) end
        m:box(0,.38,0,.12,.11,.88,rope,.51)
    elseif k=="clue" or k=="sand" then
        m:gem(0,.04,0,.77,.28,.55,0xf2b566,7)
        m:disc(0,.3,0,.19,.02,bark,7)
        if k=="clue" then
            for i=1,3 do m:gem(cos(i*2)*.16,.35+.17*i,0,.095,.11,.09,0x70f9ff,5) end
        end
    elseif k=="sign" then
        m:box(0,.7,0,.16,1.9,.18,bark)
        for i=0,1 do
            m:box(0,1.49-i*.5,0,1.63,.37,.18,i==0 and coral or jade)
            for j=0,1 do m:beam((i-.5)*1.34,1.5-i*.5,-.127,(i-.5)*.8,1.37-i*.5+j*.25,-.127,.05,ivory) end
        end
    elseif k=="wreck" then ship(m)
    elseif k=="tower" then tower(m)
    elseif k=="ruins" then ruins(m)
    end
    return m:finish(mat)
end
function A.gull(root,mat)
    local m=Mesh.new(root,"Tern")
    m:gem(0,0,0,.12,.14,.35,0xfff6dd,6)
    m:gem(0,.11,.21,.125,.12,.14,ivory,5)
    m:gem(0,.07,.39,.059,.061,.14,gold,5)
    local body=m:finish(mat)
    local wings={}
    for i=1,2 do
        local s=i==1 and -1 or 1
        m=Mesh.new(body,"Wing")
        m:face(Vector3(0,.02,-.19),Vector3(0,.02,.19),Vector3(.54*s,.22,.12),Vector3(.54*s,.19,-.14),ivory,1,true)
        m:face(Vector3(.54*s,.22,.12),Vector3(s,.09,-.21),Vector3(.54*s,.19,-.14),nil,steel,.97,true)
        wings[i]=m:finish(mat)
    end
    return {body=body,wings=wings}
end
function A.hero(root,mat)
    local body=root:CreateChild("Navigator")
    local m=Mesh.new(body,"Sunhat")
    m:loft(0,.5,0,8,0x0e8899,{{0,.39,.26},{.58,.42,.32},{.75,.32,.26}})
    m:box(0,.64,0,.82,.15,.58,0x163762)
    m:box(0,.65,.31,.18,.115,.056,gold)
    m:gem(0,1.51,0,.48,.49,.43,0x713323,9)
    m:gem(0,1.47,.18,.41,.375,.37,0xffbc7b,9)
    for _,i in ipairs({-1,1}) do
        m:box(i*.17,1.47,.534,.085,.144,.053,ink)
        m:gem(i*.4,1.36,0,.13,.32,.17,0x743321,6)
        m:box(i*.29,1.02,-.23,.09,.47,.23,bark)
    end
    m:disc(0,1.17,0,.445,.16,coral,9)
    m:box(0,.9,-.35,.63,.58,.31,0x873e21)
    m:box(0,.93,-.52,.54,.43,.13,oak)
    m:box(0,.95,-.6,.15,.14,.07,gold)
    m:box(0,1.24,-.45,.78,.16,.19,0x64c7b2)
    m:loft(0,1.76,0,13,0xf6b747,{{0,.71},{.062,.73},{.14,.46},{.33,.38},{.39,.29}})
    m:disc(0,1.89,0,.466,.10,coral,13)
    m:gem(.45,1.94,.1,.12,.12,.12,ivory,5)
    m:finish(mat)
    local legs,arms={},{}
    for i=1,2 do
        local x=(i==1 and -1 or 1)
        m=Mesh.new(body,"Boot")
        m:box(0,-.21,0,.27,.41,.31,ink)
        m:box(0,-.49,.076,.32,.24,.48,bark)
        legs[i]=m:finish(mat)
        legs[i].position=Vector3(x*.19,.63,0)
        m=Mesh.new(body,"Sleeve")
        m:gem(0,-.12,0,.166,.22,.2,ivory,6)
        m:gem(0,-.39,.07,.15,.19,.15,0xffb978,6)
        if i==2 then
            m:beam(0,-.55,-.16,0,-.26,.52,.048,bark)
            m:box(0,-.2,.53,.12,.38,.25,0x9ebfc7)
        end
        arms[i]=m:finish(mat)
        arms[i].position=Vector3(x*.46,1.09,0)
    end
    return {body=body,arms=arms,legs=legs}
end
function A.crab(root,mat)
    local m=Mesh.new(root,"ReefCrab")
    m:gem(0,.45,0,.72,.4,.56,0xf04822,8)
    for _,i in ipairs({-1,1}) do
        for j=-1,1 do m:beam(i*.44,.35,j*.21,i*.96,.06,j*.49,.09,0xb32520) end
        m:gem(i*.76,.55,.53,.32,.32,.34,coral,6)
        m:gem(i*.73,.75,.83,.12,.21,.15,0xff882e,5)
        m:gem(i*.23,.84,.24,.14,.18,.15,ivory,6)
        m:gem(i*.23,.86,.37,.09,.12,.08,ink,6)
    end
    return m:finish(mat)
end
function A.fire(root,mat)
    local m=Mesh.new(root,"Embers")
    for i=1,6 do
        local x,z=cos(i*2.4)*.24,sin(i*2.4)*.24
        m:loft(x,.23,z,5,i%2==0 and 0xff5014 or 0xffc018,{{0,.22},{.34,.23},{.7+i*.08,.01,nil,.095}})
    end
    m:gem(0,.56,-.34,.16,.36,.16,0xffed65,6)
    local node=m:finish(mat,false)
    local light=node:CreateChild("Firelight")
    light.position=Vector3(0,1.56,0)
    local l=light:CreateComponent("Light")
    l.lightType=LIGHT_POINT
    l.color=Color(1,.43,.12)
    l.brightness=1.65
    l.range=6.2
    return node
end
return A
