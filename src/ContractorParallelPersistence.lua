-- Schema 5 includes an arriving worker or its independent support collection. Older
-- builds reject it rather than silently discard the second active harvest.
local root = ContractorHarvesting
local save, previousLoadPersistenceFromXML = root.savePersistenceToXML, root.loadPersistenceFromXML
local function hasRecord(worker)
    return worker ~= nil and (worker.activeJob ~= nil or worker.restoredActiveContractor ~= nil
        or worker.activeBooking ~= nil or worker.hiredSupportEquipment ~= nil or worker.restoredReturningEquipment ~= nil
        or #(worker.pendingSupportHires or {}) > 0 or next(worker.supportHireRecords or {}) ~= nil)
end
local function reject(self, message)
    self.persistenceRecoveryError = message
    Logging.error("[ContractorHarvesting] %s; dispatch and contractor save writes suspended", message)
end
local function validSecond(worker)
    local record = worker.activeJob or worker.restoredActiveContractor or worker.activeBooking
    return (record == nil or worker:isParallelFieldwork(record)) and worker.persistenceRecoveryError == nil
        and not ((worker.activeJob ~= nil or worker.restoredActiveContractor ~= nil) and worker.activeBooking ~= nil)
        and #worker.queuedBookings == 0 and #(worker.deferredRecoveryOperations or {}) == 0
end
local function distinctHires(first, second)
    local seen, objects = {}, {}
    for _, owner in ipairs({first, second}) do
        local function add(hire)
            if hire == nil then return true end
            if objects[hire] then return objects[hire] == owner end
            objects[hire] = owner
            local id = hire.hireId
            if id == nil then return true end
            if seen[id] then return false end
            seen[id] = true
            return true
        end
        if not add(owner.hiredSupportEquipment) or not add(owner.restoredReturningEquipment) then return false end
        for hire,record in pairs(owner.supportHireRecords or {}) do
            if record.equipment ~= nil and not add(hire) then return false end
        end
        for _,pending in ipairs(owner.pendingSupportHires or {}) do if not add(pending.saved) then return false end end
    end
    return true
end

function root:savePersistenceToXML(xml, key)
    if self ~= root then return save(self, xml, key) end
    local worker = self.parallelWorker
    if hasRecord(worker) then
        if not validSecond(worker) or self.persistenceRecoveryError ~= nil then return false end
        local primary = self.activeJob or self.restoredActiveContractor
        local second = worker.activeJob or worker.restoredActiveContractor or worker.activeBooking
        if not distinctHires(self,worker) then return false end
        if primary ~= nil and second ~= nil and (not self:isParallelFieldwork(primary)
            or primary.workOrderId == second.workOrderId) then return false end
        if not save(self, xml, key) then return false end
        if not save(worker, xml, key .. ".parallelWorker.payload") then return false end
        xml:setInt(key .. ".parallelWorker#primarySchema", xml:getInt(key .. ".workOrders#schemaVersion"))
        xml:setInt(key .. ".workOrders#schemaVersion", 5)
        return true
    end
    return save(self, xml, key)
end

function root:loadPersistenceFromXML(xml, key)
    if self ~= root or xml == nil or key == nil then return previousLoadPersistenceFromXML(self, xml, key) end
    self.parallelWorker = nil
    local schema = xml:getInt(key .. ".workOrders#schemaVersion")
    if schema ~= 4 and schema ~= 5 then return previousLoadPersistenceFromXML(self, xml, key) end
    local primarySchema = xml:getInt(key .. ".parallelWorker#primarySchema")
    local path = key .. ".parallelWorker.payload"
    local childSchema = xml:getInt(path .. ".workOrders#schemaVersion")
    local count = xml:getInt(path .. ".workOrders#count", -1)
    local kind = xml:getString(path .. ".workOrders.order(0)#kind")
    if (primarySchema ~= 2 and primarySchema ~= 3) or (childSchema ~= 2 and childSchema ~= 3)
        or (count ~= 0 and count ~= 1) or (count == 1 and kind ~= "ACTIVE" and kind ~= "ARRIVING")
        or (schema == 4 and (count ~= 1 or kind ~= "ACTIVE" or childSchema ~= 2 or xml:getInt(path .. ".supportHires#count") ~= 0)) then
        reject(self, "Invalid parallel contractor save envelope"); return
    end
    local worker = self:createParallelWorker()
    previousLoadPersistenceFromXML(worker, xml, path)
    if not validSecond(worker) then reject(self, "Invalid second contractor record"); return end
    local proxy = setmetatable({getInt=function(_, name, default)
        if name == key .. ".workOrders#schemaVersion" then return primarySchema end
        return xml:getInt(name, default)
    end}, {__index=function(_, name)
        if type(xml[name]) == "function" then return function(_, ...) return xml[name](xml, ...) end end
        return xml[name]
    end})
    previousLoadPersistenceFromXML(self, proxy, key)
    if self.persistenceRecoveryError ~= nil then return end
    local second = worker.restoredActiveContractor or worker.activeBooking
    local primary = self.restoredActiveContractor
    if #(self.deferredRecoveryOperations or {}) > 0
        or not distinctHires(self,worker)
        or (second ~= nil and ((primary ~= nil and not self:isParallelFieldwork(primary))
            or self.workOrders[second.workOrderId] ~= nil
            or self:hasBookingForField(second.fieldIdOrIndex))) then
        reject(self, "Conflicting parallel contractor identities or services"); return
    end
    self.parallelWorker = worker
    self:refreshWorkOrders()
end
