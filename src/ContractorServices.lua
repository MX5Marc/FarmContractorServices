-- Service selection boundary. New services must supply their own booking and
-- execution implementation; unsupported packages never fall through to harvest.
local harvestStart = ContractorHarvesting.startContractorFromBooking
local harvestBook = ContractorHarvesting.createBookingFromQuote
local services = {
    HARVEST={id="HARVEST", update=ContractorHarvestService.update, start=harvestStart, book=harvestBook},
    FORAGE={id="FORAGE", update=ContractorHarvestService.update, start=harvestStart, book=harvestBook}
}

function ContractorHarvesting:getOperationService(record)
    if record == nil then return nil end
    local package = record.harvesterPackage or self:getHarvesterPackage(record.harvesterPackageId)
    local kind = record.serviceType or (package ~= nil and package.serviceType) or nil
    if kind == nil then kind = record.harvesterPackageId == "forage" and "forage" or "combine" end
    if kind == "combine" or kind == "HARVEST" then return services.HARVEST end
    if kind == "forage" or kind == "FORAGE" then return services.FORAGE end
    return nil
end

function ContractorHarvesting:createBookingFromQuote(quote)
    local service = self:getOperationService(quote)
    if service == nil then return "This fieldwork service is not available; no booking or charge was made." end
    return service.book(self, quote)
end

function ContractorHarvesting:startContractorFromBooking(booking)
    local service = self:getOperationService(booking)
    if service == nil then
        if booking ~= nil then booking.blockedReason = "Fieldwork service is not available" end
        return false
    end
    return service.start(self, booking)
end

function ContractorHarvesting:updateOperationService(job, dt)
    if job == nil or job ~= self.activeJob then return end
    local service = self:getOperationService(job)
    if service == nil then
        if job.state ~= "PAUSED" then self:pauseContractorJob(job, "Fieldwork service is not available") end
        return
    end
    service.update(self, job, dt)
end

function ContractorHarvesting:operationUsesSupport(record)
    local hire = self.hiredSupportEquipment
    return record ~= nil and hire ~= nil and self:getBookingSupportId(record) ~= "none"
        and tonumber(record.farmId) == tonumber(hire.farmId)
        and tostring(self:getBookingSupportId(record)) == tostring(hire.packageId)
end

local refresh = ContractorHarvesting.refreshWorkOrders
function ContractorHarvesting:refreshWorkOrders()
    refresh(self)
    -- Rebuilt from persisted identities and the existing single shared hire.
    -- No parallel ownership is inferred: these views are valid only under the
    -- current one-active-operation policy, not a concurrent reservation pool.
    self.equipmentReservations = {}
    for id, operation in pairs(self.operations or {}) do
        local record = operation.record
        local service = self:getOperationService(record)
        operation.serviceType = service ~= nil and service.id or "UNSUPPORTED"
        local reservation = {operationId=id, workOrderId=record.workOrderId, farmId=record.farmId,
            primaryHireId=record.hireId, vehicles={}}
        if record == self.activeJob then
            reservation.combine=record.combine
            reservation.header=record.header
            for _, vehicle in ipairs(record.loadedVehicles or {}) do table.insert(reservation.vehicles,vehicle) end
            if self:operationUsesSupport(record) then
                reservation.supportHireId=self.hiredSupportEquipment.hireId
                reservation.supportState="IN_USE"
            end
        else
            local hire=self.hiredSupportEquipment
            if hire ~= nil and record.bookingId ~= nil and hire.reservedForBookingId==record.bookingId
                and self:operationUsesSupport(record) then
                reservation.supportHireId=hire.hireId
                reservation.supportState="RESERVED"
            end
        end
        operation.equipmentReservation=reservation
        self.equipmentReservations[id]=reservation
    end
end
