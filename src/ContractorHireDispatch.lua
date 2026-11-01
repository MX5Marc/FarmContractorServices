-- Leave a completed hire in its independent collection record before delivering
-- a different package. Only the dispatch slot changes; no vehicles are removed.
function ContractorHarvesting:canParkReturningSupportHire()
    local hire, state = self.hiredSupportEquipment, self.supportReturnState
    return hire ~= nil and state ~= nil and state.active == true
        and self.activeJob == nil and self.restoredActiveContractor == nil
        and self.restoredReturningEquipment == nil and self.persistenceRecoveryError == nil
        and #(self.deferredRecoveryOperations or {}) == 0
        and hire.ownerOperationId == nil and (hire.pendingLoads or 0) == 0
        and not hire.loadFailed and hire.hireId ~= nil and hire.hireId ~= ""
        and hire.tractor ~= nil and hire.trailer ~= nil
end

function ContractorHarvesting:parkReturningSupportHire(hire)
    if hire ~= self.hiredSupportEquipment or not self:canParkReturningSupportHire() then return false end
    local record = self:getSupportHireRecord(hire)
    record.collectionState = self.supportReturnState
    self.hiredSupportEquipment = nil
    self.supportReturnState = nil
    Logging.info("[ContractorHarvesting] Hire %s remains awaiting collection; dispatch slot released", tostring(hire.hireId))
    return true
end

local canDispatch = ContractorHarvesting.canDispatchWithCurrentSupport
function ContractorHarvesting:canDispatchWithCurrentSupport(booking)
    return canDispatch(self, booking) or (booking ~= nil and self:canParkReturningSupportHire())
end

local selectNext = ContractorHarvesting.selectNextBookingIndex
function ContractorHarvesting:selectNextBookingIndex(withoutSupportOnly)
    if self:canParkReturningSupportHire() then withoutSupportOnly = false end
    return selectNext(self, withoutSupportOnly)
end

local updateBooking = ContractorHarvesting.updateActiveBooking
function ContractorHarvesting:updateActiveBooking(dt)
    if self:canParkReturningSupportHire() then
        -- Update due times before selecting, just as the existing dispatcher does.
        for _, queued in ipairs(self.queuedBookings) do self:refreshBookingRemainingTime(queued) end
        local index = self.activeBooking == nil and self:selectNextBookingIndex(false) or nil
        local booking = self.activeBooking or (index ~= nil and self.queuedBookings[index] or nil)
        if booking ~= nil then
            self:refreshBookingRemainingTime(booking)
            local lead = self.SUPPORT_DELIVERY_LEAD_MS or self.MS_PER_INGAME_HOUR or 3600000
            if self:getBookingSupportId(booking) ~= "none" and (booking.remainingDelayMs or 0) <= lead
                and self:getOperationService(booking) ~= nil
                and self:canHireOnField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex), booking.farmId) then
                if self:canReuseCurrentSupport(booking) then
                    -- Retain the existing extension behavior for a matching hire.
                    self.supportReturnState = nil
                    self.hiredSupportEquipment.reservedForBookingId = booking.bookingId
                    self:getSupportHireRecord(self.hiredSupportEquipment)
                else
                    self:parkReturningSupportHire(self.hiredSupportEquipment)
                end
                -- Keep the candidate chosen while the old hire was present.
                if self.activeBooking == nil then self.activeBooking = table.remove(self.queuedBookings, index) end
            end
        end
    end
    updateBooking(self, dt)
end
