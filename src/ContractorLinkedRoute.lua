-- Retain native course geometry per linked order, never a live strategy/vehicle.
-- The native XML codecs make the detached snapshot identical across save/reload.
local root=ContractorHarvesting
local function owner(self) return self.workerOwner or self end
local function snapshot(settings,field)
    local values={}
    local writer={setValue=function(_,key,value) values[key]=value end}
    settings:saveToXML(writer,'settings')
    field:saveToXML(writer,'field')
    return values
end
local function reader(values)
    local xml={}
    function xml:getValue(key,default) local v=values[key];if v==nil then return default end;return v end
    function xml:hasProperty(key)
        for name in pairs(values) do if name:sub(1,#key)==key then return true end end
        return false
    end
    function xml:iterator(key)
        local index=-1
        return function()
            index=index+1
            local path=string.format('%s(%d)',key,index)
            if self:hasProperty(path) then return index,path end
        end
    end
    return xml
end
function root:captureLinkedWindrowRoute(job)
    if job==nil or job.harvesterPackageId~='grasscentral2' then return end
    local worker=job.combine~=nil and job.combine.spec_aiFieldWorker or nil
    for _,strategy in ipairs(worker~=nil and worker.driveStrategies or {}) do
        local course=strategy.aiFieldCourse
        local fieldCourse=course~=nil and course.fieldCourse or nil
        if fieldCourse~=nil and fieldCourse~=job.linkedCapturedCourse and #fieldCourse.segments>0 then
            local manager=owner(self)
            manager.linkedWindrowRoutes=manager.linkedWindrowRoutes or {}
            manager.linkedWindrowRoutes[job.workOrderId]={farmId=job.farmId,fieldId=job.fieldIdOrIndex,
                values=snapshot(fieldCourse.fieldCourseSettings,fieldCourse.courseField)}
            job.linkedCapturedCourse=fieldCourse
            Logging.info('[ContractorHarvesting][LinkedRoute] captured order=%s segments=%d width=%s',
                tostring(job.workOrderId),#fieldCourse.segments,tostring(fieldCourse.fieldCourseSettings.implementWidth))
        end
    end
end
local update=root.updateOperationService
function root:updateOperationService(job,dt)
    if job==self.activeJob then self:captureLinkedWindrowRoute(job) end
    return update(self,job,dt)
end
-- Called after the old baler worker has stopped and before the new one starts.
function root:installLinkedBalerRoute(job)
    if job.harvesterPackageId~='grasschain3' then return true end
    local routes=owner(self).linkedWindrowRoutes or {}
    local route=routes[job.workOrderId]
    if route==nil then return true end -- older saves did not retain a rake route
    if route.farmId~=job.farmId or route.fieldId~=job.fieldIdOrIndex then
        return false,'Saved windrow route belongs to another field or farm. Equipment retained.'
    end
    local xml=reader(route.values)
    local settings=FieldCourseSettings.loadFromXML(xml,'settings')
    if settings==nil then return false,'Saved windrow route settings are unavailable.' end
    local field=FieldCourseField.new(settings)
    if not field:loadFromXML(xml,'field') then return false,'Saved windrow boundary is unavailable.' end
    local worker=job.combine.spec_aiFieldWorker
    if worker==nil then return false,'Baler worker is unavailable.' end
    local controller=self
    -- Use the native reconstruction entry point, but this is a new machine:
    -- the old tractor's last-position/25m recovery limit must not reject it.
    local replay={}
    job.linkedReplayToken=replay
    function replay:apply(strategy,callback)
        local generator=FieldCourseSegmentGenerator.new(settings,function(segments,_,direction)
            -- Generation is asynchronous. Never attach a late route to a new job.
            if controller.activeJob~=job or job.combine.isDeleted or job.combine.isDeleting
                or job.linkedReplayToken~=replay then return end
            local current=false
            for _,activeStrategy in ipairs(job.combine.spec_aiFieldWorker.driveStrategies or {}) do
                if activeStrategy==strategy then current=true;break end
            end
            if not current then return end
            if #segments==0 then callback(strategy,nil);return end
            local course=FieldCourse.new(settings,field,direction)
            course:addSegments(segments)
            -- Generate with the rake's width and headland layout first. Only
            -- afterwards substitute the baler's physical turn/tool dimensions.
            local driving=strategy.fieldCourseSettings
            driving.headlandsFirst=settings.headlandsFirst
            driving.numHeadlands=settings.numHeadlands
            driving.workHeadlands=true
            driving.skipNumLines=0
            course.fieldCourseSettings=driving
            field.fieldCourseSettings=driving
            callback(strategy,AIFieldCourse.new(course))
            Logging.info('[ContractorHarvesting][LinkedRoute] replay order=%s segments=%d rakeWidth=%s',
                tostring(job.workOrderId),#segments,tostring(settings.implementWidth))
        end)
        generator:setFieldData(field)
        generator:generate()
        return true
    end
    worker.reconstructionData=worker.reconstructionData or {}
    worker.reconstructionData.aiFieldCourseReconstructionData=replay
    return true
end
local status=root.getGrassChainStatus
function root:getGrassChainStatus(record)
    local text=status(self,record)
    local route=record~=nil and (owner(self).linkedWindrowRoutes or {})[record.workOrderId] or nil
    if route~=nil then text=text..'\nWindrow route saved for linked baling.' end
    return text
end
local save=root.savePersistenceToXML
function root:savePersistenceToXML(xml,key)
    self:captureLinkedWindrowRoute(self.activeJob)
    if self.parallelWorker~=nil then self.parallelWorker:captureLinkedWindrowRoute(self.parallelWorker.activeJob) end
    local result=save(self,xml,key)
    if not result or self.workerOwner~=nil then return result end
    self:refreshWorkOrders()
    local index=0
    for id,route in pairs(self.linkedWindrowRoutes or {}) do
        if self.workOrders[id]~=nil then
            local path=string.format('%s.linkedRoutes.route(%d)',key,index)
            xml:setInt(path..'#orderId',id);xml:setInt(path..'#farmId',route.farmId);xml:setInt(path..'#fieldId',route.fieldId)
            for name,value in pairs(route.values) do
                if type(value)=='boolean' then xml:setBool(path..'.'..name,value)
                elseif type(value)=='number' then xml:setFloat(path..'.'..name,value)
                elseif type(value)=='string' then xml:setString(path..'.'..name,value) end
            end
            index=index+1
        else self.linkedWindrowRoutes[id]=nil end
    end
    xml:setInt(key..'.linkedRoutes#count',index)
    if index>0 then
        xml:setInt(key..'.linkedRoutes#baseSchema',xml:getInt(key..'.workOrders#schemaVersion'))
        xml:setInt(key..'.workOrders#schemaVersion',7)
    end
    return result
end
-- The contractor save uses typed XML accessors without a registered schema.
-- Adapt only the native route codecs, whose getValue calls require a schema.
local function routeReader(xml,settingsKey)
    local types={}
    for _,setting in ipairs(FieldCourseSettings.SETTINGS) do
        types[settingsKey..'#'..setting.name]=setting.xmlValueType
    end
    return setmetatable({getValue=function(_,path,default)
        local kind=types[path]
        if kind==XMLValueType.BOOL then return xml:getBool(path,default) end
        if kind==XMLValueType.INT then return xml:getInt(path,default) end
        if kind==XMLValueType.FLOAT then return xml:getFloat(path,default) end
        return xml:getString(path,default)
    end},{__index=function(_,name)
        if type(xml[name])=='function' then return function(_,...)return xml[name](xml,...)end end
        return xml[name]
    end})
end
local function restoreRoute(xml,path)
    local typed=routeReader(xml,path..'.settings')
    local settings=FieldCourseSettings.loadFromXML(typed,path..'.settings')
    if settings==nil then return nil end
    local angle=settings.segmentSplitAngle
    if type(angle)~='number' or angle~=angle or math.abs(angle)==math.huge then return nil end
    local field=FieldCourseField.new(settings)
    if not field:loadFromXML(typed,path..'.field') then return nil end
    return snapshot(settings,field)
end
local previousLoadPersistenceFromXML=root.loadPersistenceFromXML
function root:loadPersistenceFromXML(xml,key)
    if xml~=nil and xml:getInt(key..'.workOrders#schemaVersion')==7 then
        local base=xml:getInt(key..'.linkedRoutes#baseSchema')
        if base~=6 then self.persistenceRecoveryError='Invalid linked-route save envelope';return end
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
    self.linkedWindrowRoutes={}
    local count=xml:getInt(key..'.linkedRoutes#count',0)
    if count<0 or count>10000 then self.persistenceRecoveryError='Invalid linked-route count';return end
    for index=0,count-1 do
        local path=string.format('%s.linkedRoutes.route(%d)',key,index)
        local id=xml:getInt(path..'#orderId')
        local ok,values=pcall(restoreRoute,xml,path)
        if id==nil or not ok or values==nil then
            self.persistenceRecoveryError='Unable to restore linked windrow route; contractor save protected';return
        end
        self.linkedWindrowRoutes[id]={farmId=xml:getInt(path..'#farmId'),fieldId=xml:getInt(path..'#fieldId'),values=values}
    end
    return result
end
