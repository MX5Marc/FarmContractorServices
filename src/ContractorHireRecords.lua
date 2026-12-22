-- Collection executes against an explicit hire record. The manager fields remain
-- a compatibility bridge for the current one-hire UI, dispatch and save schema.
local timer = ContractorHarvesting.updateSupportReturnTimer
local collect = ContractorHarvesting.autoReturnSupportEquipment
local cleanup = ContractorHarvesting.cleanupSupportEquipment
local beginReturn = ContractorHarvesting.beginSupportReturnCountdown

function ContractorHarvesting:getSupportHireRecord(hire)
    if hire == nil then return nil end
    self.supportHireRecords = self.supportHireRecords or {}
    local record = self.supportHireRecords[hire]
    if record == nil then
        record = {equipment=hire, hireId=hire.hireId}
        self.supportHireRecords[hire] = record
    end
    record.hireId = hire.hireId
    if hire == self.hiredSupportEquipment then record.collectionState = self.supportReturnState end
    return record
end

local function context(owner, record)
    -- Nil values must stay private: after collection, lookup must not fall back
    -- to a different hire on the manager. Writes never swap manager job state.
    return setmetatable({
        autoReturnSupportEquipment=collect,
        cleanupSupportEquipment=cleanup,
        beginSupportReturnCountdown=beginReturn
    }, {
        __index=function(_, key)
            if key == "hiredSupportEquipment" then return record.equipment end
            if key == "supportReturnState" then return record.collectionState end
            if key == "restoredReturningEquipment" then return nil end
            if key == "supportHireRecords" then return nil end
            return owner[key]
        end,
        __newindex=function(target, key, value)
            if key == "hiredSupportEquipment" then record.equipment=value
            elseif key == "supportReturnState" then record.collectionState=value
            else rawset(target,key,value) end
        end
    })
end

function ContractorHarvesting:runSupportHireAction(record, action, ...)
    local hire = record ~= nil and record.equipment or nil
    if hire == nil or self.supportHireRecords == nil or self.supportHireRecords[hire] ~= record then return false end
    local result = action(context(self, record), ...)
    if self.hiredSupportEquipment == hire then
        self.hiredSupportEquipment = record.equipment
        self.supportReturnState = record.collectionState
    end
    if record.equipment == nil then self.supportHireRecords[hire] = nil end
    return result
end

function ContractorHarvesting:updateSupportHireRecord(record, dt)
    return self:runSupportHireAction(record, timer, dt)
end

function ContractorHarvesting:updateSupportReturnTimer(dt)
    if self.restoredReturningEquipment ~= nil then return end
    local record = self:getSupportHireRecord(self.hiredSupportEquipment)
    if record ~= nil then self:updateSupportHireRecord(record, dt) end
end

function ContractorHarvesting:beginSupportReturnCountdown(reason)
    local record = self:getSupportHireRecord(self.hiredSupportEquipment)
    if record == nil then self.supportReturnState=nil; return end
    return self:runSupportHireAction(record, beginReturn, reason)
end

function ContractorHarvesting:autoReturnSupportEquipment(reason)
    local record = self:getSupportHireRecord(self.hiredSupportEquipment)
    if record == nil then self.supportReturnState=nil; return true end
    return self:runSupportHireAction(record, collect, reason)
end

function ContractorHarvesting:cleanupSupportEquipment(removeVehicles)
    local record = self:getSupportHireRecord(self.hiredSupportEquipment)
    if record == nil then return true end
    return self:runSupportHireAction(record, cleanup, removeVehicles)
end

local refresh = ContractorHarvesting.refreshWorkOrders
function ContractorHarvesting:refreshWorkOrders()
    refresh(self)
    local record = self:getSupportHireRecord(self.hiredSupportEquipment)
    if record ~= nil and self.activeJob ~= nil and self:operationUsesSupport(self.activeJob) then
        self.activeJob.supportContext.hireRecord = record
    end
end

local previousLoadPersistenceFromXML = ContractorHarvesting.loadPersistenceFromXML
function ContractorHarvesting:loadPersistenceFromXML(xml, key)
    self.supportHireRecords = {}
    return previousLoadPersistenceFromXML(self, xml, key)
end

local deleteMap = ContractorHarvesting.deleteMap
function ContractorHarvesting:deleteMap()
    deleteMap(self)
    self.supportHireRecords = {}
end
