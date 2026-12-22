-- Fleet persistence uses the existing vehicle/collection codecs on isolated
-- views. Dispatch remains serial; additional records are returning hires only.
local private = {activeJob=true, activeBooking=true, restoredActiveContractor=true,
    hiredSupportEquipment=true, restoredReturningEquipment=true, supportReturnState=true,
    supportHireRecords=true, pendingSupportHires=true, customHireSpawn=true,
    persistenceRecoveryError=true, deferredRecoveryOperations=true}
local function view(owner)
    return setmetatable({queuedBookings={}, silentPersistenceLoad=true,
        refreshHireSpawnMarker=function() end}, {__index=function(_, key)
        if private[key] then return nil end
        return owner[key]
    end})
end
local function fail(owner, message)
    owner.persistenceRecoveryError = message
    Logging.error("[ContractorHarvesting] %s; contractor save and dispatch paused", message)
end

local function validState(state)
    if state==nil then return true end
    for _,name in ipairs({"remainingMs","remainingRealMs","overrunChargeAccumulatorMs","totalOverrunCharge"}) do
        local value=state[name]
        if value~=nil and (type(value)~="number" or value~=value or value<0 or value==math.huge) then return false end
    end
    return true
end

local save = ContractorHarvesting.savePersistenceToXML
function ContractorHarvesting:savePersistenceToXML(xml, key)
    if xml == nil or key == nil or self.persistenceRecoveryError ~= nil then return false end
    self:getSupportHireRecord(self.hiredSupportEquipment)
    local entries, seen, hasAdditional = {}, {}, false
    local function add(hire, saved, state, primary)
        local data = hire or saved
        if not validState(state) then return false end
        local id = data.hireId
        if id ~= nil and id ~= "" then
            if seen[id] then return false end
            seen[id] = true
        elseif not primary then return false end
        if not primary and (state == nil or state.active ~= true
            or data.ownerOperationId ~= nil or (hire ~= nil and (hire.tractor == nil or hire.trailer == nil))) then return false end
        table.insert(entries,{hire=hire,saved=saved,state=state,primary=primary})
        if not primary then hasAdditional=true end
        return true
    end
    if self.hiredSupportEquipment ~= nil then
        if not add(self.hiredSupportEquipment,nil,self.supportReturnState,true) then return false end
    elseif self.restoredReturningEquipment ~= nil then
        if not add(nil,self.restoredReturningEquipment,self.supportReturnState,true) then return false end
    end
    for hire, record in pairs(self.supportHireRecords or {}) do
        if hire ~= self.hiredSupportEquipment and record.equipment ~= nil then
            if not add(hire,nil,record.collectionState,false) then return false end
        end
    end
    for _, pending in ipairs(self.pendingSupportHires or {}) do
        if not add(nil,pending.saved,pending.state,false) then return false end
    end
    table.sort(entries,function(a,b)
        if a.primary ~= b.primary then return a.primary end
        return tostring((a.hire or a.saved).hireId)<tostring((b.hire or b.saved).hireId)
    end)
    if not save(self,xml,key) then return false end
    -- Schema 3 prevents a pre-fleet build from silently dropping additional hires.
    xml:setInt(key .. ".workOrders#schemaVersion", hasAdditional and 3 or 2)
    xml:setInt(key .. ".supportHires#schemaVersion",1)
    xml:setInt(key .. ".supportHires#count",#entries)
    for index,entry in ipairs(entries) do
        local path=string.format("%s.supportHires.hire(%d)",key,index-1)
        local snapshot=view(self)
        snapshot.hiredSupportEquipment=entry.hire
        snapshot.restoredReturningEquipment=entry.saved
        snapshot.supportReturnState=entry.state
        self.saveLegacyPersistenceToXML(snapshot,xml,path .. ".payload")
        local data=entry.hire or entry.saved
        xml:setBool(path .. "#primary",entry.primary)
        xml:setString(path .. "#hireId",data.hireId or "")
        xml:setBool(path .. "#legacyVehicleMatch",data.legacyVehicleMatch==true or data.hireId==nil)
        xml:setInt(path .. "#reservedForBookingId",data.reservedForBookingId or 0)
        xml:setInt(path .. "#currentBookingId",data.currentBookingId or 0)
        xml:setBool(path .. "#realGraceWarningSent",entry.state~=nil and entry.state.realGraceWarningSent==true)
    end
    return true
end

local previousLoadPersistenceFromXML = ContractorHarvesting.loadPersistenceFromXML
function ContractorHarvesting:loadPersistenceFromXML(xml,key)
    if xml==nil or key==nil then return end
    local schema=xml:getInt(key .. ".workOrders#schemaVersion")
    local fleetSchema=xml:getInt(key .. ".supportHires#schemaVersion")
    if fleetSchema==nil and schema~=3 then
        self.pendingSupportHires={}
        return previousLoadPersistenceFromXML(self,xml,key)
    end
    local count=xml:getInt(key .. ".supportHires#count",-1)
    if fleetSchema~=1 or (schema~=2 and schema~=3) or count<0 or count>1000 or count~=math.floor(count) then
        fail(self,"Unsupported or invalid contractor hire collection"); return
    end
    local primary, pending, seen=nil,{},{}
    for index=0,count-1 do
        local path=string.format("%s.supportHires.hire(%d)",key,index)
        local snapshot=view(self)
        self.loadLegacyPersistenceFromXML(snapshot,xml,path .. ".payload")
        local data=snapshot.restoredReturningEquipment
        local isPrimary=xml:getBool(path .. "#primary",false)
        local id=xml:getString(path .. "#hireId","")
        local state=snapshot.supportReturnState
        if data==nil or not validState(state) or (isPrimary and primary~=nil) or (id~="" and seen[id])
            or (not isPrimary and (id=="" or state==nil)) then
            fail(self,"Incomplete or duplicate contractor hire record"); return
        end
        if id~="" then seen[id]=true; data.hireId=id end
        data.legacyVehicleMatch=xml:getBool(path .. "#legacyVehicleMatch",false)
        data.reservedForBookingId=xml:getInt(path .. "#reservedForBookingId",0)
        data.currentBookingId=xml:getInt(path .. "#currentBookingId",0)
        if data.reservedForBookingId==0 then data.reservedForBookingId=nil end
        if data.currentBookingId==0 then data.currentBookingId=nil end
        if state~=nil then state.realGraceWarningSent=xml:getBool(path .. "#realGraceWarningSent",false) end
        local entry={saved=data,state=state}
        if isPrimary then primary=entry else table.insert(pending,entry) end
    end
    -- Translate only the order codec version; fleet data was validated above.
    local proxy=setmetatable({getInt=function(_,path,default)
        if path==key .. ".workOrders#schemaVersion" and schema==3 then return 2 end
        return xml:getInt(path,default)
    end},{__index=function(_,name)
        if type(xml[name])=="function" then return function(_,...) return xml[name](xml,...) end end
        return xml[name]
    end})
    previousLoadPersistenceFromXML(self,proxy,key)
    if self.persistenceRecoveryError~=nil then return end
    self.pendingSupportHires=pending
    self.restoredReturningEquipment=primary~=nil and primary.saved or nil
    self.supportReturnState=primary~=nil and primary.state or nil
    if primary~=nil then primary.saved.recoveringForActive=self.restoredActiveContractor~=nil or self.activeBooking~=nil end
end

local adopt = ContractorHarvesting.updateReturningEquipmentAdoption
function ContractorHarvesting:updateReturningEquipmentAdoption()
    if self.persistenceRecoveryError~=nil then return end
    local restoringPrimary=self.restoredReturningEquipment~=nil
    adopt(self)
    if restoringPrimary and self.restoredReturningEquipment==nil and self.supportReturnState~=nil then
        self.supportReturnState.lastDayTime=self:getCurrentDayTimeMs()
        self.supportReturnState.lastBlockedWarningDayTime=self:getCurrentDayTimeMs()
    end
    for index=#(self.pendingSupportHires or {}),1,-1 do
        local pending=self.pendingSupportHires[index]
        local now=g_time or 0
        if now-(pending.lastAttempt or -1000)>=1000 then
            pending.lastAttempt=now
            local snapshot=view(self)
            if snapshot:adoptExistingSupportEquipmentForBooking(pending.saved) then
                local record=self:getSupportHireRecord(snapshot.hiredSupportEquipment)
                record.collectionState=pending.state
                if record.collectionState~=nil then
                    record.collectionState.lastDayTime=self:getCurrentDayTimeMs()
                    record.collectionState.lastBlockedWarningDayTime=self:getCurrentDayTimeMs()
                end
                table.remove(self.pendingSupportHires,index)
            end
        end
    end
end

local updateTimer = ContractorHarvesting.updateSupportReturnTimer
function ContractorHarvesting:updateSupportReturnTimer(dt)
    if self.persistenceRecoveryError~=nil then return end
    updateTimer(self,dt)
    local records={}
    for hire,record in pairs(self.supportHireRecords or {}) do
        if hire~=self.hiredSupportEquipment and record.equipment~=nil then table.insert(records,record) end
    end
    for _,record in ipairs(records) do self:updateSupportHireRecord(record,dt) end
end

local deleteMap=ContractorHarvesting.deleteMap
function ContractorHarvesting:deleteMap()
    deleteMap(self)
    self.pendingSupportHires={}
end
