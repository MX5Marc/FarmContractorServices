-- Dedicated forward waypoint driver for linked baling only. Native helpers still
-- own throttle/steering, collisions, implement operation and bale production.
local root=ContractorHarvesting
local P=ContractorWaypointPath
local function owner(self) return self.workerOwner or self end
local function routes(self)
    local manager=owner(self)
    manager.waypointRoutes=manager.waypointRoutes or {}
    return manager.waypointRoutes
end
local function centre(area)
    if area==nil or area.start==nil or area.width==nil then return end
    local x,_,z=getWorldTranslation(area.start)
    local x2,_,z2=getWorldTranslation(area.width)
    return (x+x2)*0.5,(z+z2)*0.5
end
local function pickup(tool)
    for _,area in ipairs(tool.spec_workArea~=nil and tool.spec_workArea.workAreas or {}) do
        if area.type==WorkAreaType.BALER then return centre(area) end
    end
end
local function appendPoint(route,pass,x,z,dx,dz,force)
    if not P.finite(x) or not P.finite(z) then return end
    local point={x=x,z=z,dx=dx,dz=dz}
    if #pass==0 or P.distance(pass[#pass],point)>=(force and 0.1 or 1) then
        if (route.pointCount or 0)>=100000 then route.error='Recorded route exceeded its waypoint limit';return end
        pass[#pass+1]=point;route.pointCount=(route.pointCount or 0)+1
    end
end
function root:recordWindrowWaypoints(job)
    if job==nil or job.harvesterPackageId~='grasscentral2' or job.state~='RUNNING' then return end
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return end
    local worker=tractor.spec_aiFieldWorker
    local course
    for _,strategy in ipairs(worker~=nil and worker.driveStrategies or {}) do
        if strategy.aiFieldCourse~=nil then course=strategy.aiFieldCourse;break end
    end
    local route=routes(self)[job.workOrderId]
    if course==nil then return end
    -- The centre-delivery SaMASZ has a single shared drop area (index 3).
    local area=tool.spec_workArea~=nil and tool.spec_workArea.workAreas[3] or nil
    local x,z=centre(area)
    if x==nil then return end
    local dx,_,dz=localDirectionToWorld(tractor:getAIDirectionNode(),0,0,1)
    if route==nil then
        route={farmId=job.farmId,fieldId=job.fieldIdOrIndex,passes={},passIndex=1,pointIndex=1,fraction=0,pointCount=0}
        routes(self)[job.workOrderId]=route
    end
    local turning=course:getActiveSegmentData()
    local segment=course:getActiveSegment()
    local working=turning==false and segment~=nil and tractor:getIsAIActive()
        and (tool.getIsAIImplementInLine==nil or tool:getIsAIImplementInLine())
        and (tool.getIsTurnedOn==nil or tool:getIsTurnedOn())
    if job.waypointRecordingPass~=nil and (not working or segment~=job.waypointRecordingSegment) then
        local last=job.waypointRecordingPass[#job.waypointRecordingPass]
        -- Do not join a manually moved/repositioned rake to its previous pass.
        if last~=nil and P.distance(last,{x=x,z=z})<3 then appendPoint(route,job.waypointRecordingPass,x,z,dx,dz,true) end
        job.waypointRecordingPass=nil
    end
    if not working then return end
    if job.waypointRecordingPass==nil then
        local pass={};route.passes[#route.passes+1]=pass
        job.waypointRecordingPass=pass;job.waypointRecordingSegment=segment
    end
    appendPoint(route,job.waypointRecordingPass,x,z,dx,dz,false)
end
local advance=root.advanceGrassChain
function root:advanceGrassChain(job)
    if job==self.activeJob and job.harvesterPackageId=='grasscentral2' then
        local route=routes(self)[job.workOrderId]
        if route~=nil then
            local valid={}
            for _,pass in ipairs(route.passes) do if #pass>=2 then valid[#valid+1]=pass end end
            route.passes=valid;route.ready=#valid>0 and route.error==nil
            Logging.info('[ContractorHarvesting][Waypoints] order=%s recorded passes=%d points=%d',tostring(job.workOrderId),#valid,route.pointCount)
        end
    end
    return advance(self,job)
end
-- Do not silently substitute regenerated coverage for a missing recording.
local install=root.installLinkedBalerRoute
function root:installLinkedBalerRoute(job)
    if job.harvesterPackageId~='grasschain3' then return install(self,job) end
    local route=routes(self)[job.workOrderId]
    if route==nil or not route.ready then return false,'No complete waypoint recording is available. Start a new linked grass order to record the windrower, or use Manual cleanup.' end
    if route.farmId~=job.farmId or route.fieldId~=job.fieldIdOrIndex then return false,'Waypoint field or farm does not match this order.' end
    if ContractorWaypointDriver==nil then return false,'Waypoint driver is unavailable.' end
    local worker=job.combine.spec_aiFieldWorker
    if worker==nil then return false,'Baler worker is unavailable.' end
    worker.reconstructionData=worker.reconstructionData or {}
    worker.reconstructionData.aiFieldCourseReconstructionData=nil
    worker.reconstructionData.chWaypoint={manager=self,job=job,route=route}
    job.waypointError=nil;job.waypointFinished=nil
    return true
end
local progress=root.hasBalingSweepProgress
function root:hasBalingSweepProgress(job)
    if job.waypointDriver~=nil then
        local serial=job.waypointDriver.progressSerial or 0
        local changed=serial~=(job.waypointLastProgress or -1)
        job.waypointLastProgress=serial
        return changed
    end
    return progress(self,job)
end
local update=root.updateOperationService
function root:updateOperationService(job,dt)
    if job~=nil and job==self.activeJob then
        self:recordWindrowWaypoints(job)
        if job.state=='RUNNING' and not job.balingCollecting then
            if job.waypointError~=nil then
                Logging.info('[ContractorHarvesting][WaypointDriver] order=%s paused: %s',tostring(job.workOrderId),job.waypointError)
                self:pauseContractorJob(job,job.waypointError);return
            end
            if job.waypointFinished then self:offerBalingFinish(job,'All recorded windrow passes have been followed.');return end
        end
    end
    return update(self,job,dt)
end
local status=root.getGrassChainStatus
function root:getGrassChainStatus(record)
    local text=status(self,record)
    local route=record~=nil and routes(self)[record.workOrderId] or nil
    if route~=nil then
        text=text..string.format('\nRecorded windrow waypoints: %d passes, %d points.',#route.passes,route.pointCount or 0)
        if route.ready then text=text..string.format('\nBaling pass: %d / %d.',math.min(route.passIndex,#route.passes),#route.passes) end
    end
    return text
end

-- Concrete coordinates and monotonic progress, separate from native route data.
local save=root.savePersistenceToXML
function root:savePersistenceToXML(xml,key)
    local result=save(self,xml,key)
    if not result or self.workerOwner~=nil then return result end
    local count=0
    for id,route in pairs(routes(self)) do
        if self.workOrders[id]~=nil then
            local path=string.format('%s.waypointRoutes.route(%d)',key,count)
            xml:setInt(path..'#orderId',id);xml:setInt(path..'#farmId',route.farmId);xml:setInt(path..'#fieldId',route.fieldId)
            xml:setBool(path..'#ready',route.ready==true);xml:setString(path..'#error',route.error or '')
            xml:setInt(path..'#passIndex',route.passIndex);xml:setInt(path..'#pointIndex',route.pointIndex)
            xml:setFloat(path..'#fraction',route.fraction or 0);xml:setInt(path..'#passCount',#route.passes)
            for i,pass in ipairs(route.passes) do
                local pk=string.format('%s.pass(%d)',path,i-1);xml:setInt(pk..'#count',#pass)
                for j,p in ipairs(pass) do
                    local k=string.format('%s.point(%d)',pk,j-1)
                    for _,name in ipairs({'x','z','dx','dz'}) do xml:setFloat(k..'#'..name,p[name]) end
                end
            end
            count=count+1
        else self.waypointRoutes[id]=nil end
    end
    xml:setInt(key..'.waypointRoutes#count',count)
    if count>0 then
        xml:setInt(key..'.waypointRoutes#baseSchema',xml:getInt(key..'.workOrders#schemaVersion'))
        xml:setInt(key..'.workOrders#schemaVersion',8)
    end
    return result
end
local previousLoadPersistenceFromXML=root.loadPersistenceFromXML
function root:loadPersistenceFromXML(xml,key)
    if xml~=nil and xml:getInt(key..'.workOrders#schemaVersion')==8 then
        local base=xml:getInt(key..'.waypointRoutes#baseSchema')
        if base~=6 and base~=7 then self.persistenceRecoveryError='Invalid waypoint save envelope';return end
        local actual=xml
        xml=setmetatable({getInt=function(_,name,default)
            if name==key..'.workOrders#schemaVersion' then return base end
            return actual:getInt(name,default)
        end},{__index=function(_,name)
            if type(actual[name])=='function' then return function(_,...)return actual[name](actual,...)end end
            return actual[name]
        end})
    end
    local result=previousLoadPersistenceFromXML(self,xml,key)
    if self.workerOwner~=nil or self.persistenceRecoveryError~=nil or xml==nil then return result end
    self.waypointRoutes={}
    local function reject() self.persistenceRecoveryError='Invalid recorded waypoint route; contractor save protected' end
    local count=xml:getInt(key..'.waypointRoutes#count',0)
    if count<0 or count>10000 then reject();return end
    for i=0,count-1 do
        local path=string.format('%s.waypointRoutes.route(%d)',key,i)
        local id=xml:getInt(path..'#orderId')
        local n=xml:getInt(path..'#passCount',-1)
        if id==nil or id<1 or n<0 or n>10000 or self.waypointRoutes[id]~=nil then reject();return end
        local route={farmId=xml:getInt(path..'#farmId'),fieldId=xml:getInt(path..'#fieldId'),passes={},pointCount=0,
            ready=xml:getBool(path..'#ready',false),passIndex=xml:getInt(path..'#passIndex',1),pointIndex=xml:getInt(path..'#pointIndex',1),fraction=xml:getFloat(path..'#fraction',0)}
        route.error=xml:getString(path..'#error','');if route.error=='' then route.error=nil end
        for j=0,n-1 do
            local pk=string.format('%s.pass(%d)',path,j);local np=xml:getInt(pk..'#count',-1)
            if np<0 or np>100000 or route.pointCount+np>100000 then reject();return end
            local pass={};route.passes[#route.passes+1]=pass
            for k=0,np-1 do
                local p={};local pointKey=string.format('%s.point(%d)',pk,k)
                for _,name in ipairs({'x','z','dx','dz'}) do p[name]=xml:getFloat(pointKey..'#'..name);if not P.finite(p[name]) then reject();return end end
                pass[#pass+1]=p
            end
            route.pointCount=route.pointCount+np
            if route.ready and np<2 then reject();return end
        end
        local pass=route.passes[route.passIndex]
        if route.farmId==nil or route.fieldId==nil or (route.ready and n==0) or route.passIndex<1 or route.passIndex>n+1
            or route.pointIndex<1 or (pass~=nil and route.pointIndex>math.max(1,#pass-1))
            or not P.finite(route.fraction) or route.fraction<0 or route.fraction>1 then reject();return end
        self.waypointRoutes[id]=route
    end
    return result
end

if AIDriveStrategyFieldCourse~=nil and AIDriveStrategy~=nil then
    ContractorWaypointDriver={}
    local D=ContractorWaypointDriver
    local mt=Class(D,AIDriveStrategy)
    function D.new(context)
        local self=AIDriveStrategy.new(nil,mt)
        self.context=context;self.route=context.route;self.job=context.job
        self.progressSerial=0;self.mode='CONNECT';self.index=1;self.fraction=0
        self.collisionHandler=AICollisionTriggerHandler.new()
        self.blocked=false;self.collisionDistance=math.huge
        return self
    end
    local nativeNew=AIDriveStrategyFieldCourse.new
    AIDriveStrategyFieldCourse.new=function(data,customMt)
        local c=data~=nil and data.chWaypoint or nil
        if c~=nil and c.manager.activeJob==c.job and c.job.harvesterPackageId=='grasschain3' then return D.new(c) end
        return nativeNew(data,customMt)
    end
    function D:setAIVehicle(vehicle)
        AIDriveStrategy.setAIVehicle(self,vehicle)
        vehicle.aiDriveDirection={0,1};vehicle.aiDriveTarget={0,0}
        self.job.waypointDriver=self
        self.collisionHandler:init(vehicle,self)
        self.collisionHandler:setIsBlockedCallback(function(v)self.blocked=v end)
        self.collisionHandler:setCollisionDistanceCallback(function(v)self.collisionDistance=v end)
        local settings=FieldCourseSettings.generate(vehicle)
        self.radius=math.max(6,(settings.minTurnRadius or 6)*1.15)
        local px,pz=pickup(self.job.header)
        local x,_,z=getWorldTranslation(vehicle:getAIDirectionNode())
        self.lead=px~=nil and math.sqrt((x-px)^2+(z-pz)^2) or 7
        self.lead=math.max(2,math.min(15,self.lead))
        if vehicle.raiseAIEvent~=nil then vehicle:raiseAIEvent('onAIFieldWorkerPrepareForWork','onAIImplementPrepareForWork') end
        self:beginPass()
        Logging.info('[ContractorHarvesting][WaypointDriver] order=%s pass=%d/%d radius=%.1f pickupLead=%.1f',
            tostring(self.job.workOrderId),self.route.passIndex,#self.route.passes,self.radius,self.lead)
    end
    function D:setWorking(working)
        if self.working==working then return end
        self.working=working
        for _,implement in ipairs(self.vehicle:getAttachedAIImplements()) do
            if working then implement.object:aiImplementStartLine() else implement.object:aiImplementEndLine() end
        end
        self.vehicle:setAIFieldWorkerIsTurning(not working)
        self.vehicle:raiseStateChange(working and VehicleStateChange.AI_START_LINE or VehicleStateChange.AI_END_LINE)
    end
    function D:beginPass()
        local pass=self.route.passes[self.route.passIndex]
        if pass==nil then self.job.waypointFinished=true;return end
        self.workPath=P.drivingPass(pass,self.lead)
        local targetIndex=math.max(1,self.route.pointIndex-1)
        self.workStart=targetIndex
        local goal=self.workPath[targetIndex]
        local x,_,z=getWorldTranslation(self.vehicle:getAIDirectionNode())
        local dx,_,dz=localDirectionToWorld(self.vehicle:getAIDirectionNode(),0,0,1)
        local boundaryData=(owner(self.context.manager).linkedWindrowRoutes or {})[self.job.workOrderId]
        local boundaries={}
        for name,value in pairs(boundaryData~=nil and boundaryData.values or {}) do
            if name=='field.boundary#positions' or name:match('^field%.island%(%d+%)#positions$') then
                local values={};for v in value:gmatch('%S+') do values[#values+1]=tonumber(v) end
                local points={};for i=1,#values,2 do points[#points+1]={values[i],values[i+1]} end
                boundaries[name]=points
            end
        end
        local rootBoundary=boundaries['field.boundary#positions']
        local function allowed(px,pz)
            -- A narrow verge allowance accommodates the rake's field-edge path.
            if rootBoundary~=nil and not P.nearBoundary(rootBoundary,px,pz,2) then
                if (px-x)^2+(pz-z)^2>16 then return false end
            end
            for name,points in pairs(boundaries) do if name~='field.boundary#positions' and P.inside(points,px,pz) then return false end end
            return true
        end
        local best,bestLength
        DubinsPath.new({sx=x,sz=z,sDirX=dx,sDirZ=dz,ex=goal.x,ez=goal.z,eDirX=goal.dx,eDirZ=goal.dz,turnRadius=self.radius}):generate(function(turn)
            local points={};local valid=true
            turn:iterate(1,function(px,pz,direction)
                if direction<0 or not allowed(px,pz) then valid=false end
                local p={x=px,z=pz}
                if #points==0 or P.distance(points[#points],p)>0.05 then points[#points+1]=p end
            end)
            local length=turn.length*self.radius
            if valid and #points>=2 and (bestLength==nil or length<bestLength) then best=points;bestLength=length end
        end)
        if P.distance({x=x,z=z},goal)<1.5 and dx*goal.dx+dz*goal.dz>0.9 then
            self.mode='WORK';self.path=self.workPath;self.index=targetIndex;self.fraction=0;self:setWorking(true)
        elseif best~=nil then
            self.mode='CONNECT';self.path=best;self.index=1;self.fraction=0;self:setWorking(false)
        else self.job.waypointError='No forward turn fits the recorded route here. Equipment retained; reposition the tractor along the next swath, then Retry.' end
        self.stallMs=0;self.lastProgress=0
        Logging.info('[ContractorHarvesting][WaypointDriver] order=%s pass=%d point=%d mode=%s connectorMetres=%s',
            tostring(self.job.workOrderId),self.route.passIndex,self.route.pointIndex,tostring(self.mode),tostring(bestLength))
    end
    function D:update(dt)
        self.collisionHandler:update(dt,1)
    end
    function D:getDriveData(dt)
        local x,y,z=getWorldTranslation(self.vehicle:getAIDirectionNode())
        if self.context.manager.activeJob~=self.job or self.job.waypointError or self.job.waypointFinished or self.path==nil then return x,z,true,0,0 end
        local i,t,target,distance=P.follow(self.path,self.index,self.fraction,x,z,self.mode=='WORK' and 3 or 3.5)
        local delta=(i-self.index)+t-self.fraction
        self.index=i;self.fraction=t
        if delta>0.0001 then
            self.progressBudget=(self.progressBudget or 0)+delta;self.stallMs=0
            if self.progressBudget>=0.5 then self.progressSerial=self.progressSerial+1;self.progressBudget=0 end
        else self.stallMs=(self.stallMs or 0)+math.max(0,dt or 0) end
        if self.mode=='WORK' then
            if i>self.route.pointIndex then self.route.pointIndex=i;self.route.fraction=t
            elseif i==self.route.pointIndex then self.route.fraction=math.max(self.route.fraction or 0,t) end
        end
        if self.stallMs>60000 then self.job.waypointError='Waypoint driver could not advance for one minute. Equipment retained; check the next turn or obstruction, then Retry.';
            return x,z,true,0,0 end
        local endDistance=P.distance({x=x,z=z},self.path[#self.path])
        if i==#self.path-1 and t>0.95 and endDistance<1.5 then
            if self.mode=='CONNECT' then
                self.mode='WORK';self.path=self.workPath;self.index=self.workStart;self.fraction=0;self:setWorking(true)
            else
                local pass=self.route.passes[self.route.passIndex]
                local px,pz=pickup(self.job.header)
                if px~=nil and P.distance({x=px,z=pz},pass[#pass])>2.5 then
                    self.job.waypointError='Baler pickup did not reach the end of this swath. Equipment retained; align it with the swath and Retry.'
                else
                    self.route.passIndex=self.route.passIndex+1;self.route.pointIndex=1;self.route.fraction=0
                    self.progressSerial=self.progressSerial+1;self:beginPass()
                end
            end
            return x,z,true,0,1
        end
        local canContinue,stopAI,reason=self.vehicle:getCanAIFieldWorkerContinueWork(self.mode~='WORK')
        if not canContinue or self.blocked or self.collisionDistance<1 then
            if stopAI then self.job.waypointError='Baler cannot continue work. Check equipment and supplies before Retry.' end
            return x,z,true,0,0
        end
        if distance>8 then self.job.waypointError='Baler moved too far from the recorded pass. Equipment retained; align it with the swath and Retry.';return x,z,true,0,0 end
        local lx,_,lz=worldToLocal(self.vehicle:getAIDirectionNode(),target.x,y,target.z)
        local speed=self.mode=='WORK' and 10 or 5
        if math.abs(lx)>math.max(1,lz)*0.5 then speed=math.min(speed,4) end
        speed=math.min(speed,math.max(0,self.collisionDistance*2))
        return target.x,target.z,true,speed,math.max(2,endDistance)
    end
    function D:fillReconstructionData(_) end -- concrete progress is saved per order
    function D:delete()
        self:setWorking(false)
        self.vehicle:setAIFieldWorkerIsTurning(false)
        if self.job.waypointDriver==self then self.job.waypointDriver=nil end
    end
end
