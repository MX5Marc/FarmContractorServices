-- Geometry only. No vehicle, mission, density-map, or finance state.
ContractorWaypointPath={}
local P=ContractorWaypointPath
function P.distance(a,b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end
function P.finite(v) return type(v)=='number' and v==v and math.abs(v)<1000000 end
function P.heading(a,b)
    local length=P.distance(a,b)
    if length<0.001 then return a.dx or 0,a.dz or 1 end
    return (b.x-a.x)/length,(b.z-a.z)/length
end
function P.drivingPass(points,lead)
    local path={}
    for i,p in ipairs(points) do
        local dx,dz
        if i<#points then dx,dz=P.heading(p,points[i+1]) else dx,dz=P.heading(points[i-1],p) end
        path[i]={x=p.x+lead*dx,z=p.z+lead*dz,dx=dx,dz=dz}
    end
    return path
end
-- Project onto the current few segments, never globally onto a nearby row.
-- Progress cannot move backwards or jump across the field at a crossing.
function P.follow(path,index,fraction,x,z,lookahead)
    local bestDistance=math.huge
    local bestIndex,bestFraction=index,fraction or 0
    for i=index,math.min(index+3,#path-1) do
        local a,b=path[i],path[i+1]
        local dx,dz=b.x-a.x,b.z-a.z
        local length2=dx*dx+dz*dz
        local t=length2>0.0001 and ((x-a.x)*dx+(z-a.z)*dz)/length2 or 1
        t=math.max(i==index and (fraction or 0) or 0,math.min(1,t))
        local distance=math.sqrt((x-a.x-t*dx)^2+(z-a.z-t*dz)^2)
        if distance<bestDistance then bestDistance=distance;bestIndex=i;bestFraction=t end
    end
    -- A far-away vehicle must re-enter the saved course, not mark passes worked.
    if bestDistance>4 then bestIndex=index;bestFraction=fraction or 0 end
    local i,t=bestIndex,bestFraction
    local remaining=lookahead
    while i<#path do
        local length=P.distance(path[i],path[i+1])
        local available=(1-t)*length
        if available>=remaining and length>0.001 then t=t+remaining/length;break end
        remaining=remaining-available;i=i+1;t=0
    end
    local target
    if i==#path then target=path[i]
    else target={x=path[i].x+(path[i+1].x-path[i].x)*t,z=path[i].z+(path[i+1].z-path[i].z)*t} end
    return bestIndex,bestFraction,target,bestDistance
end
function P.inside(points,x,z)
    local inside=false
    local j=#points
    for i=1,#points do
        local a,b=points[i],points[j]
        if (a[2]>z)~=(b[2]>z) and x<(b[1]-a[1])*(z-a[2])/(b[2]-a[2])+a[1] then inside=not inside end
        j=i
    end
    return inside
end
function P.nearBoundary(points,x,z,margin)
    if P.inside(points,x,z) then return true end
    for i=1,#points-1 do
        local a,b=points[i],points[i+1]
        local dx,dz=b[1]-a[1],b[2]-a[2]
        local length2=dx*dx+dz*dz
        local t=length2>0 and math.max(0,math.min(1,((x-a[1])*dx+(z-a[2])*dz)/length2)) or 0
        if (x-a[1]-t*dx)^2+(z-a[2]-t*dz)^2<=margin*margin then return true end
    end
    return false
end
