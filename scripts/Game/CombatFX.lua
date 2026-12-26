local Font=require("Game/NumberFont")
local F={}
local cos,sin,pi=math.cos,math.sin,math.pi
local function ink(c,a) return nvgRGBA(c>>16,(c>>8)&255,c&255,math.floor(a)) end
local function stroke(vg,col,size)
    nvgStrokeColor(vg,col);nvgStrokeWidth(vg,size);nvgStroke(vg)
end
local function dot(vg,x,y,r,col)
    nvgBeginPath(vg);nvgCircle(vg,x,y,r);nvgFillColor(vg,col);nvgFill(vg)
end
function F.render(vg,l,e,R)
    local b=e.combat
    if not b.pool then b.pool=Font.CreateFloatPool(24);b.last=e.time end
    b.pool:Update(e.time-b.last)
    b.last=e.time
    local target=e.enemy()
    if target then
        local x,y=R.project(target,l,.07)
        local size=target.elite and 36 or 28
        nvgBeginPath(vg);nvgEllipse(vg,x,y,size,size*.75)
        stroke(vg,ink(0xffce43,230),2.8)
    end
    for _,o in ipairs(b.fx) do
        local p=(e.time-o.at)/o.life
        local x,y=R.project(o,l,o.kind=="ring" and .14 or .97)
        local color=ink(o.tint,245*(1-p))
        if o.kind=="hit" then
            for j=1,8 do
                local angle=j*pi/4
                local k=9+p*29
                nvgBeginPath(vg);nvgMoveTo(vg,x+cos(angle)*k*.46,y+sin(angle)*k*.46)
                nvgLineTo(vg,x+cos(angle)*k,y+sin(angle)*k);stroke(vg,color,4*(1-p)+1)
            end
        elseif o.kind=="ring" or o.kind=="swing" then
            local a=0
            if o.to then a=math.atan(o.to.y-o.y,o.to.x-o.x) end
            local half=o.kind=="ring" and pi or 1.08
            local r=o.r*(o.kind=="ring" and (.2+.8*math.sqrt(p)) or (.72+.25*p))
            nvgBeginPath(vg)
            for i=0,24 do
                local theta=a-half+2*half*i/24
                local u,v=R.project({x=o.x+cos(theta)*r,y=o.y+sin(theta)*r},l,o.kind=="ring" and .16 or 1.13)
                if i==0 then nvgMoveTo(vg,u,v) else nvgLineTo(vg,u,v) end
            end
            stroke(vg,ink(o.tint,112*(1-p)),12)
            stroke(vg,color,3.6)
            if o.kind=="ring" then
                for i=1,18 do
                    local theta=i*pi/9+p*.52
                    local pt={x=o.x+cos(theta)*r,y=o.y+sin(theta)*r}
                    local u,v=R.project(pt,l,.15)
                    local h=(.45+.68*math.abs(sin(i*5)))*sin(pi*p)
                    local a,b=R.project(pt,l,.15+h)
                    nvgBeginPath(vg);nvgMoveTo(vg,u-5,v);nvgLineTo(vg,a+3,b);nvgLineTo(vg,u+5,v)
                    nvgClosePath(vg);nvgFillColor(vg,color);nvgFill(vg)
                    dot(vg,a,b-6,2.4,ink(0xffec92,215*(1-p)))
                end
            end
        elseif o.to then
            local u,v=R.project(o.to,l,1.03)
            if o.kind=="muzzle" then
                x,y=x+(u-x)*.18,y+(v-y)*.18
                dot(vg,x,y,12*(1-p),color)
            else
                nvgBeginPath(vg);nvgMoveTo(vg,x,y)
                if o.kind=="arc" then
                    for i=1,6 do nvgLineTo(vg,x+(u-x)*i/7+sin(i*5+e.time*35)*8,y+(v-y)*i/7+cos(i*8)*6) end
                end
                nvgLineTo(vg,u,v);stroke(vg,color,6)
                stroke(vg,ink(0xffffff,232*(1-p)),2)
            end
        end
    end
    for i,f in ipairs(b.numbers) do
        local x,y=R.project(f,l,2.15)
        local dx=math.max(-1,math.min(1,(f.x-e.player.x)*.8))
        local base=math.max(l.x+56,math.min(l.x+l.w-56,x+dx*21))
        b.pool:Spawn(f.crit and "crit" or "normal",f.n,base,y-42-((f.id+i)%2)*12,
            {height=f.crit and 27 or 23,vx=dx*44,vy=-92})
    end
    if #b.numbers>0 then b.numbers={} end
    b.pool:Render(vg)
end
return F
