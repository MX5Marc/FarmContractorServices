-- Runtime ownership of the existing single support hire. Saved operation/hire
-- identities remain authoritative; reload rebuilds the claim after adoption.
-- A future booking reservation is not permission to use an active job's hire.
local matchesSupport = ContractorHarvesting.operationUsesSupport

function ContractorHarvesting:claimOperationSupport(record)
    if record == nil then return false end
    if self:getBookingSupportId(record) == "none" then return true end
    local hire = self.hiredSupportEquipment
    if not matchesSupport(self, record) or (hire.pendingLoads or 0) > 0 then return false end
    self:ensureWorkOrderIdentity(record)
    if hire.ownerOperationId ~= nil and hire.ownerOperationId ~= record.operationId then return false end
    hire.ownerOperationId = record.operationId
    return true
end

function ContractorHarvesting:releaseOperationSupport(record, hire)
    if record == nil or hire == nil or hire ~= self.hiredSupportEquipment then return false end
    if record.operationId == nil or hire.ownerOperationId ~= record.operationId then return false end
    -- A stale booking or callback must not release its successor's active claim.
    if self.activeJob ~= nil and self.activeJob ~= record then return false end
    hire.ownerOperationId = nil
    return true
end

function ContractorHarvesting:operationUsesSupport(record)
    if not matchesSupport(self, record) then return false end
    if record == self.activeJob then
        return record.operationId ~= nil and self.hiredSupportEquipment.ownerOperationId == record.operationId
    end
    return true -- queued reservation view only; dispatch acquires ownership
end

local refresh = ContractorHarvesting.refreshWorkOrders
function ContractorHarvesting:refreshWorkOrders()
    refresh(self)
    if self.activeJob ~= nil then
        self:claimOperationSupport(self.activeJob)
        refresh(self)
    end
end

local dispatch = ContractorHarvesting.canDispatchWithCurrentSupport
function ContractorHarvesting:canDispatchWithCurrentSupport(booking)
    if not dispatch(self, booking) then return false end
    local hire = self.hiredSupportEquipment
    return self:getBookingSupportId(booking) == "none" or hire == nil
        or hire.ownerOperationId == nil or hire.ownerOperationId == booking.operationId
end

local start = ContractorHarvesting.startContractorFromBooking
function ContractorHarvesting:startContractorFromBooking(booking)
    if booking == nil or booking ~= self.activeBooking or self.activeJob ~= nil then return false end
    if self:getOperationService(booking) == nil then return start(self, booking) end
    if self.persistenceRecoveryError ~= nil or self.restoredActiveContractor ~= nil
        or self.restoredReturningEquipment ~= nil or #(self.deferredRecoveryOperations or {}) > 0 then return false end
    if not self:claimOperationSupport(booking) then
        self:recordDispatchGate("SUPPORT_CLAIM", booking)
        booking.blockedReason = "Waiting for hired equipment to become available"
        return false
    end
    local hire = self.hiredSupportEquipment
    local result = start(self, booking)
    if not result then self:releaseOperationSupport(booking, hire) end
    return result
end

local updateBooking = ContractorHarvesting.updateActiveBooking
function ContractorHarvesting:updateActiveBooking(dt)
    if self.activeBooking ~= nil and not self:canDispatchWithCurrentSupport(self.activeBooking) then
        self.activeBooking.blockedReason = "Waiting for hired equipment to become available"
        self:recordDispatchGate("DISPATCH_CONSTRAINT", self.activeBooking)
        return
    end
    updateBooking(self, dt)
end

local updateService = ContractorHarvesting.updateOperationService
function ContractorHarvesting:updateOperationService(job, dt)
    if job == nil or job ~= self.activeJob then return end
    if not self:claimOperationSupport(job) then
        if job.state ~= "PAUSED" then self:pauseContractorJob(job, "Hired equipment is unavailable for this job") end
        return
    end
    updateService(self, job, dt)
end

local cleanup = ContractorHarvesting.cleanupActiveJob
function ContractorHarvesting:cleanupActiveJob(removeVehicles, job)
    job = job or self.activeJob
    if job == nil or job ~= self.activeJob then return end
    self:releaseOperationSupport(job, self.hiredSupportEquipment)
    cleanup(self, removeVehicles, job)
end

local collect = ContractorHarvesting.autoReturnSupportEquipment
function ContractorHarvesting:autoReturnSupportEquipment(reason)
    local hire = self.hiredSupportEquipment
    if hire ~= nil and hire.ownerOperationId ~= nil then return false end
    return collect(self, reason)
end

local timer = ContractorHarvesting.updateSupportReturnTimer
function ContractorHarvesting:updateSupportReturnTimer(dt)
    local hire = self.hiredSupportEquipment
    if hire ~= nil and hire.ownerOperationId ~= nil then
        -- No collection or overrun billing while an operation owns the hire.
        if self.supportReturnState ~= nil then self.supportReturnState.lastDayTime = self:getCurrentDayTimeMs() end
        return
    end
    timer(self, dt)
end

local cleanupSupport = ContractorHarvesting.cleanupSupportEquipment
function ContractorHarvesting:cleanupSupportEquipment(removeVehicles)
    local hire = self.hiredSupportEquipment
    if removeVehicles ~= false and self.activeJob ~= nil and hire ~= nil and hire.ownerOperationId ~= nil then return false end
    cleanupSupport(self, removeVehicles)
    return true
end
