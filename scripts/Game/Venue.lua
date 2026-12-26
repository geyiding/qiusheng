-- Full-screen ship interiors. Drawing and hit testing share the same logical
-- coordinates, including the moving fish. A sheet replaces the whole hit list.
local UI=require("urhox-libs/UI")
local Kit=require("Game/UIKit")
local Icons=require("Game/Icons")
local Sound=require("Game/Audio")
local Scene=UI.Widget:Extend("ShipInterior")
local min,max=math.min,math.max
local names={aquarium="海洋水族馆",museum="海洋博物馆",brewery="海风酿酒坊",botany="奇花暖房",cellar="珍酿酒窖"}
local signs={brewery=0,museum=1,botany=2}
local function fill(v,c)
    nvgFillColor(v,c);nvgFill(v)
end
function Scene:hit(id,x,y,w,h)
    local i=self.count_+1
    local a=self.regions_[i] or {}
    a.id,a.x,a.y,a.w,a.h=id,x,y,w,h
    self.regions_[i],self.count_=a,i
end
function Scene:tap(e)
    if e.StopPropagation then e:StopPropagation() end
    if not self.owner_.f or self.count_==0 then return end
    local x,y=(e.x-self.left_)/self.scale_,(e.y-self.top_)/self.scale_
    for i=self.count_,1,-1 do
        local a=self.regions_[i]
        if math.abs(a.x-x)<=a.w/2 and math.abs(a.y-y)<=a.h/2 then
            local id=a.id
            self.count_=0 -- discard stale controls during transitions
            if id=="close" then self.owner_.popup.close();return end
            if id=="manage" then self.open_("facility");return end
            self.owner_.press(id,x,y)
            return
        end
    end
end
function Scene:Init(p)
    p.width,p.height,p.flexShrink="100%","100%",0
    p.onClick=function(_,e) if e then self:tap(e) end end
    UI.Widget.Init(self,p)
    self.regions_,self.count_={},0
end
function Scene:txt(x,y,str,size,width,ink)
    local v=self.vg_
    nvgFontFace(v,UI.Theme.FontFace and UI.Theme.FontFace("sans",size>=18 and "bold" or "normal") or "sans")
    nvgTextAlign(v,(NVG_ALIGN_CENTER or 2)+(NVG_ALIGN_MIDDLE or 16))
    nvgFontSize(v,size)
    local measure=rawget(_G,"nvgTextBounds")
    if width and measure then
        local w=measure(v,0,0,str)
        if type(w)=="number" and w>width then nvgFontSize(v,size*width/w) end
    end
    if not ink then
        nvgFillColor(v,nvgRGBA(30,13,5,240))
        nvgText(v,x+1,y+1.6,str);nvgText(v,x-1,y-.6,str)
    end
    nvgFillColor(v,ink and nvgRGBA(69,32,12,255) or nvgRGBA(255,237,182,255))
    nvgText(v,x,y,str)
end
function Scene:art(key,x,y,w,h,a)
    h=h or w
    Kit.Draw(self.vg_,key,x-w/2,y-h/2,w,h,a or 1)
end
function Scene:item(key,x,y,s,a)
    Icons.Draw(self.vg_,key,x-s/2,y-s/2,s,s,a)
end
function Scene:glow(x,y,r)
    local v=self.vg_
    nvgBeginPath(v);nvgCircle(v,x,y,r)
    nvgFillPaint(v,nvgRadialGradient(v,x,y,1,r,nvgRGBA(255,216,88,155),nvgRGBA(255,174,40,0)))
    nvgFill(v)
end
function Scene:pill(x,y,w,label,size)
    local v=self.vg_
    local h=(size or 14)+12
    nvgBeginPath(v);nvgRoundedRect(v,x-w/2,y-h/2,w,h,h/2)
    fill(v,nvgRGBA(9,26,34,217))
    nvgStrokeWidth(v,1);nvgStrokeColor(v,nvgRGBA(241,184,84,220));nvgStroke(v)
    self:txt(x,y,label,size or 14,w-12)
end
function Scene:btn(id,x,y,w,label,style,h)
    local primary=style=="gold"
    h=h or (primary and 46 or 38)
    if not primary or not Kit.DrawSpriteFrame(self.vg_,"venue_trim",3,x-w/2,y-h/2,w,h) then
        Kit.Nine(self.vg_,"btn_"..(style or "wood"),x-w/2,y-h/2,w,h,1)
    end
    self:txt(x,y-1,label,primary and 18 or 15,w-17,primary)
    self:hit(id,x,y,w,max(42,h))
end
function Scene:tool(id,x,y,key,label,w,s)
    self:art("venue_"..key,x,y-12,s or 56)
    self:pill(x,y+20,w,label,15)
    self:hit(id,x,y,w,79)
end
function Scene:arrows(y,prev,nextId)
    for i=1,2 do
        local x,dir=i==1 and 23 or 337,i==1 and -1 or 1
        local v=self.vg_
        nvgBeginPath(v);nvgMoveTo(v,x+dir*9,y);nvgLineTo(v,x-dir*6,y-13);nvgLineTo(v,x-dir*6,y+13);nvgClosePath(v)
        fill(v,nvgRGBA(255,207,80,255))
        nvgStrokeWidth(v,2);nvgStrokeColor(v,nvgRGBA(88,39,6,255));nvgStroke(v)
        self:hit(i==1 and prev or nextId,x,y,45,62)
    end
end
function Scene:shade()
    local v=self.vg_
    nvgBeginPath(v);nvgRect(v,0,0,360,self.h_)
    fill(v,nvgRGBA(2,14,22,207))
    self.count_=0
    self:hit("back",180,self.h_/2,360,self.h_)
end
function Scene:sheet(title,height)
    self:shade()
    local y=(self.h_-height)/2
    Kit.Nine(self.vg_,"panel_bamboo",9,y,342,height,1)
    self:hit("paper",180,y+height/2,342,height)
    self:txt(180,y+36,title,22,235,true)
    self:art("close_btn",321,y+30,31)
    self:hit("back",321,y+30,45,45)
    return y
end
function Scene:Render(vg)
    local owner=self.owner_
    if not owner or not owner.f then return end
    local l=self:GetAbsoluteLayout()
    if l.h<=0 or l.w<=0 then return end
    local s=min(l.w/360,l.h/640)
    local h=l.h/s
    local x=l.x+(l.w-360*s)/2
    self.left_,self.top_,self.scale_,self.h_=x,l.y,s,h
    self.vg_,self.count_=vg,0
    nvgSave(vg);nvgScissor(vg,l.x,l.y,l.w,l.h)
    local id=owner.f.id
    if l.w>360*s+1 then
        Kit.Draw(vg,"venue_"..id,l.x,l.y,l.w,l.h,1)
        nvgBeginPath(vg);nvgRect(vg,l.x,l.y,l.w,l.h);fill(vg,nvgRGBA(4,12,19,205))
    end
    nvgTranslate(vg,x,l.y);nvgScale(vg,s,s)
    self:art("venue_"..id,180,h/2,360,h)
    owner.draw(self,h)
    if not owner.page then
        local y=id=="cellar" and h*.087 or 39
        if signs[id] then
            Kit.DrawSpriteFrame(vg,"venue_trim",signs[id],71,5,224,66)
            y=id=="botany" and 45 or 48
        end
        self:txt(182,y,names[id],24,153)
        self:pill(36,36,56,"管理")
        self:hit("manage",36,36,64,46)
        self:art("close_btn",331,35,34)
        self:hit("close",331,35,48,49)
    end
    nvgRestore(vg)
end
local M={}
function M.attach(owner,make,open,name,init,exit)
    local view=Scene({id=name.."Scene"})
    view.owner_,view.open_=owner,open
    owner.view=view
    owner.popup=make(name,"",{view},{venue=true,noClose=true,width="100%",height="100%",
        paddingHorizontal=0,paddingTop=0,paddingBottom=0,gap=0,
        onOpen=function() owner.page=nil;view.count_=0;init() end,
        onClose=function() view.count_=0;if exit then exit() end;owner.f=nil end})
end
function M.click() Sound.Play("click",.45) end
return M
