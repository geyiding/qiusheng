-- Vertex-painted batches. Adapted from the local 无神之地 CustomGeometry
-- technique. Each rigid part shares one material and a 4 × 4 white texture.
local Mesh={}
Mesh.__index=Mesh
local pi,sin,cos=math.pi,math.sin,math.cos
local colorCache={}
local up,uv
function Mesh.material()
    up,uv=Vector3(0,1,0),Vector2(0,0)
    local m=Material:new()
    m:SetTechnique(0,cache:GetResource("Technique","Techniques/DiffVCol.xml"))
    m:SetShaderParameter("MatDiffColor",Variant(Color(1.88,1.84,1.91,1)))
    m.cullMode=CULL_NONE
    m.shadowCullMode=CULL_NONE
    m:SetTexture(TU_DIFFUSE,cache:GetResource("Texture2D","image/island_white.png"))
    return m
end
local function tint(c,v)
    local key=c*256+math.floor(v*100)
    if not colorCache[key] then
        local f=v/255
        colorCache[key]=Color(math.min(1,(c>>16)*f),math.min(1,((c>>8)&255)*f),math.min(1,(c&255)*f),1)
    end
    return colorCache[key]
end
function Mesh.new(root,name)
    local node=root:CreateChild(name)
    local g=node:CreateComponent("CustomGeometry")
    g:BeginGeometry(0,TRIANGLE_LIST)
    return setmetatable({node=node,g=g},Mesh)
end
local function vert(g,p,c,n)
    g:DefineVertex(p)
    g:DefineColor(c)
    g:DefineNormal(n)
    g:DefineTexCoord(uv)
end
function Mesh:face(a,b,c,d,col,k,flat)
    local g=self.g
    local n=flat and up or (c-a):CrossProduct(b-a):Normalized()
    local paint=tint(col,k or 1)
    vert(g,a,paint,n); vert(g,b,paint,n); vert(g,c,paint,n)
    if d then vert(g,a,paint,n); vert(g,c,paint,n); vert(g,d,paint,n) end
end
function Mesh:ground(a,b,c,ca,cb,cc)
    local n=(c-a):CrossProduct(b-a):Normalized()
    vert(self.g,a,tint(ca,1),n)
    vert(self.g,b,tint(cb,1),n)
    vert(self.g,c,tint(cc,1),n)
end
-- Cross sections are {height, X radius, Z radius, drift X, drift Z, colour}.
function Mesh:loft(x,y,z,n,c,levels,yaw)
    local prev
    for j,s in ipairs(levels) do
        local ring={}
        for i=1,n do
            local a=(i-1)*2*pi/n+(yaw or 0)
            ring[i]=Vector3(x+(s[4] or 0)+s[2]*sin(a),y+s[1],z+(s[5] or 0)+(s[3] or s[2])*cos(a))
        end
        if prev then
            for i=1,n do
                local k=i%n+1
                self:face(prev[i],ring[i],ring[k],prev[k],s[6] or c,.91+.04*(i%3))
            end
        end
        if j==#levels then
            for i=2,n-1 do self:face(ring[1],ring[i],ring[i+1],nil,s[6] or c,1.05,true) end
        end
        prev=ring
    end
end
function Mesh:box(x,y,z,w,h,d,c,a)
    local u,v=cos(a or 0),sin(a or 0)
    local function pt(i,j,k) return Vector3(x+i*w*u-k*d*v,y+j*h,z+k*d*u+i*w*v) end
    local p,q,r,s=pt(-.5,-.5,-.5),pt(-.5,-.5,.5),pt(.5,-.5,.5),pt(.5,-.5,-.5)
    local i,j,k,l=pt(-.5,.5,-.5),pt(-.5,.5,.5),pt(.5,.5,.5),pt(.5,.5,-.5)
    self:face(p,i,j,q,c,.95); self:face(q,j,k,r,c,.85)
    self:face(r,k,l,s,c,.84); self:face(s,l,i,p,c,.94)
    self:face(i,j,k,l,c,1.04,true)
    self:face(p,q,r,s,c,.62,true)
end
function Mesh:disc(x,y,z,r,h,c,n)
    self:loft(x,y,z,n or 8,c,{{0,r},{h,r}})
end
function Mesh:gem(x,y,z,w,h,d,c,n,a)
    self:loft(x,y,z,n or 7,c,{{-h,w*.47,d*.47},{-.1*h,w,d},{h*.72,w*.72,d*.72},{h,w*.33,d*.33}},a)
end
function Mesh:beam(x,y,z,u,v,w,r,c)
    local a,b=Vector3(x,y,z),Vector3(u,v,w)
    local dir=(b-a):Normalized()
    local side=dir:CrossProduct(math.abs(dir.y)>.95 and Vector3(1,0,0) or up):Normalized()*r
    local top=side:CrossProduct(dir)
    local corners={side+top,top-side,(side+top)*-1,side-top}
    for i=1,4 do
        local t,k=corners[i],corners[i%4+1]
        self:face(a+t,b+t,b+k,a+k,c,.84+i*.04)
    end
end
function Mesh:finish(mat,shadow)
    self.g:Commit()
    self.g:SetMaterial(0,mat)
    self.g.castShadows=shadow~=false
    return self.node
end
return Mesh
