-- Feedback is presentation-only. Inventory and one-shot chest flags are
-- committed by the interaction before this module receives the result.
local Config=require("Game/Config")
local Icons=require("Game/Icons")
local Audio=require("Game/Audio")
local F={active={}}
local rare={reef_gem=true,anchor_medal=true,deep_pearl=true,obsidian=true,ice_crystal=true,chart_piece=true,glow_kelp=true,
    steam_core=true,coral_alloy=true,sunstone=true,royal_compass=true,abyssal_relic=true,lighthouse_lens=true}
function F.grade(items,source)
    if source.strongbox or source.kind=="vault" then return 3 end
    for _,it in ipairs(items) do if rare[it[1]] then return 2 end end
    return source.isChest and 2 or 1
end
function F.show(items,source,grade,showCard)
    if not items or not items[1] then return end
    grade=grade or F.grade(items,source)
    if grade>=3 then
        local best,score=1,-1
        for i,v in ipairs(items) do
            local def=Config.Items[v[1]]
            local price=(def.sell or 0)+(rare[v[1]] and 40 or 0)
            if price>score then best,score=i,price end
        end
        local top=items[best]
        local note={}
        for i,v in ipairs(items) do
            if i~=best then note[#note+1]=Config.Items[v[1]].name.."×"..v[2] end
        end
        local def=Config.Items[top[1]]
        Audio.Play("vault",.82)
        local polar=top[1]=="icebreaker_kit" and (source.box=="frozen" or source.name=="冰封科考箱")
        showCard({tier=4,stars=5,polar=polar,ribbon=polar and "获得装备" or source.name or "群岛秘藏",iconKind=def.icon,
            name=def.name.." ×"..top[2],note=table.concat(note,"   "),rgb={255,198,70}})
        return
    end
    Audio.Play(grade==2 and "rare" or "collect",grade==2 and .67 or .46)
    local list=F.active
    if #list>=3 then table.remove(list,1) end
    list[#list+1]={x=source.x,y=source.y,age=0,items=items,grade=grade,duration=grade==2 and 1.65 or 1.18}
end
function F.update(dt)
    for i=#F.active,1,-1 do
        local a=F.active[i]
        a.age=a.age+dt
        if a.age>a.duration then table.remove(F.active,i) end
    end
end
function F.draw(vg,l,project,text,glow,color)
    local min,max=math.min,math.max
    for index,a in ipairs(F.active) do
        local x,y=project(a,l,1)
        local p=a.age/a.duration
        local rareDrop=a.grade==2
        local rgb=rareDrop and 0x80efff or 0xffec98
        local lift=1-(1-min(1,p*3))^3
        nvgSave(vg)
        nvgGlobalAlpha(vg,min(1,p*15,(1-p)*5))
        if rareDrop then
            local radius=28+66*lift
            nvgBeginPath(vg);nvgCircle(vg,x,y,radius)
            nvgFillPaint(vg,nvgRadialGradient(vg,x,y,3,radius,color(0x22dfff,145),color(0x0dd4fb,0)))
            nvgFill(vg)
            nvgBeginPath(vg);nvgEllipse(vg,x,y,radius,.64*radius)
            nvgStrokeColor(vg,color(rgb,math.floor(215*(1-p))));nvgStrokeWidth(vg,2.8);nvgStroke(vg)
            for i=1,12 do
                local angle=i*math.pi/6+p*.6
                glow(vg,x+math.cos(angle)*radius,y+.74*math.sin(angle)*radius-23*p,5*(1-p))
            end
        end
        x=max(l.x+75,min(x,l.x+l.w-75))
        y=y-43*lift-51*p-42*(#F.active-index)
        for i,it in ipairs(a.items) do
            local def=Config.Items[it[1]]
            local size=rareDrop and 33 or 26
            local u,v=x-57,y-(#a.items-i)*34
            Icons.Draw(vg,def.icon,u-size/2,v-size/2,size,size)
            text(vg,x+16,v,def.name.." +"..it[2],rareDrop and 19 or 17,rgb,0x291d19)
        end
        nvgRestore(vg)
    end
end
return F
