-- An operation keeps its own support handle through cleanup. Collection remains
-- attached to the hire, so a subsequent operation cannot reset an older hire.
local claim = ContractorHarvesting.claimOperationSupport
function ContractorHarvesting:claimOperationSupport(record)
    local ok = claim(self, record)
    if ok and record ~= nil and self:getBookingSupportId(record) ~= "none" then
        local hire = self.hiredSupportEquipment
        if record.supportContext == nil or record.supportContext.hire ~= hire
            or record.supportContext.operationId ~= record.operationId then
            record.supportContext = {hire=hire, operationId=record.operationId}
        end
        hire.lastOwnerOperationId = record.operationId
    end
    return ok
end

function ContractorHarvesting:getOperationSupportContext(record)
    local context = record ~= nil and record.supportContext or nil
    if context == nil or context.hire ~= self.hiredSupportEquipment
        or context.operationId ~= record.operationId then return nil end
    local hire = context.hire
    if hire.lastOwnerOperationId ~= record.operationId then return nil end
    if hire.ownerOperationId ~= nil and (hire.ownerOperationId ~= record.operationId
        or (self.activeJob ~= nil and self.activeJob ~= record)) then return nil end
    return context
end

function ContractorHarvesting:beginOperationSupportReturn(record, reason)
    local context = self:getOperationSupportContext(record)
    if context == nil then return false end
    self:beginSupportReturnCountdown(reason)
    return true
end

function ContractorHarvesting:cleanupBookingSupportEquipment(booking)
    local hire = self.hiredSupportEquipment
    -- Arrival/cancellation paths must still name the current booking. Equipment
    -- selected as None never grants authority over an earlier returning hire.
    if booking == nil or booking ~= self.activeBooking or hire == nil
        or self:getBookingSupportId(booking) == "none"
        or not self:canReuseCurrentSupport(booking)
        or (hire.ownerOperationId ~= nil and hire.ownerOperationId ~= booking.operationId) then return false end
    return self:cleanupSupportEquipment(true)
end
