-- Read-only ground survey. No driving, material removal or persisted job changes.
-- Independently implemented against the GIANTS density-height area query.
ContractorSwathScan={}
local S=ContractorSwathScan
function S.finite(v) return type(v)=='number' and v==v and math.abs(v)<math.huge end
function S.boundary(field)
    local points=field and field.getPolygonPoints and field:getPolygonPoints()
    local out={};local b={math.huge,-math.huge,math.huge,-math.huge}
    for _,p in ipairs(type(points)=='table' and points or {}) do
        local x,z
        if type(p)=='number' and p~=0 and getWorldTranslation then
            local ok,wx,_,wz=pcall(getWorldTranslation,p);if ok then x,z=wx,wz end
        elseif type(p)=='table' then x,z=p.x or p[1],p.z or p[2] end
        if S.finite(x) and S.finite(z) then
            out[#out+1]={x=x,z=z};b[1]=math.min(b[1],x);b[2]=math.max(b[2],x);b[3]=math.min(b[3],z);b[4]=math.max(b[4],z)
        end
    end
    if #out<3 or b[1]>=b[2] or b[3]>=b[4] then return nil,'Field boundary unavailable.' end
    return out,b
end
function S.inside(points,x,z)
    local inside=false;local j=#points
    for i,p in ipairs(points) do
        local q=points[j]
        if (p.z>z)~=(q.z>z) and x<(q.x-p.x)*(z-p.z)/(q.z-p.z)+p.x then inside=not inside end
        j=i
    end
    return inside
end
function S.new(field,types)
    local polygon,b=S.boundary(field)
    if not polygon then return nil,b end
    if #types==0 then return nil,'No supported loose-material types available.' end
    local width,depth=b[2]-b[1],b[4]-b[3]
    local pitch=1
    -- Hard allocation/work cap, including unusually long narrow fields.
    while math.ceil(width/pitch)*math.ceil(depth/pitch)>60000 do pitch=pitch+0.5 end
    local cols,rows=math.ceil(width/pitch),math.ceil(depth/pitch)
    return {polygon=polygon,bounds=b,pitch=pitch,cols=cols,rows=rows,total=cols*rows,
        index=1,typeIndex=1,types=types,cells={},peak=0,occupied=0,done=false,
        display={},displayCols=math.min(cols,96),displayRows=math.min(rows,96)}
end
function S.step(s,read,budget,visits)
    if s.done or s.error then return 0 end
    local used,visited=0,0
    while s.index<=s.total and used<budget and visited<visits do
        local col=(s.index-1)%s.cols;local row=math.floor((s.index-1)/s.cols)
        local x,z=s.bounds[1]+col*s.pitch,s.bounds[3]+row*s.pitch
        local w,h=math.min(s.pitch,s.bounds[2]-x),math.min(s.pitch,s.bounds[4]-z)
        if s.typeIndex==1 then s.inField=S.inside(s.polygon,x+w/2,z+h/2);s.value=0 end
        if s.inField then
            local ok,value=pcall(read,s.types[s.typeIndex].id,x,z,x+w,z,x,z+h)
            used=used+1
            if not ok or not S.finite(value) or value<0 then s.error='Ground scan failed. Close and retry the preview.';return used end
            s.value=s.value+value;s.typeIndex=s.typeIndex+1
        end
        if not s.inField or s.typeIndex>#s.types then
            if s.inField and s.value>0 then
                -- Litres per sampled square metre; boundary pixels may straddle the outline.
                local density=s.value/(w*h)
                s.cells[s.index]=density;s.peak=math.max(s.peak,density);s.occupied=s.occupied+1
                local dc=math.min(s.displayCols-1,math.floor(col/s.cols*s.displayCols))
                local dr=math.min(s.displayRows-1,math.floor(row/s.rows*s.displayRows))
                local key=dr*s.displayCols+dc+1
                s.display[key]=math.max(s.display[key] or 0,density)
            end
            s.index=s.index+1;s.typeIndex=1;visited=visited+1
        end
    end
    s.done=s.index>s.total
    return used
end
