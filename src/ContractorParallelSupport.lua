-- Support fleets stay private to their worker, even after harvesting ends.
local root = ContractorHarvesting
local loaded = root.onSupportVehicleLoaded
function root:onSupportVehicleLoaded(vehicles, state, args)
    local worker = self == root and self.parallelWorker or nil
    if worker ~= nil and args ~= nil and args.hire ~= nil and args.hire == worker.hiredSupportEquipment then
        return loaded(worker, vehicles, state, args)
    end
    return loaded(self, vehicles, state, args)
end

local find = root.findBooking
function root:findBooking(id)
    local result = find(self, id)
    if result ~= nil or self ~= root or self.parallelWorker == nil then return result end
    return find(self.parallelWorker, id)
end
local cancel = root.consoleCommandCancelBooking
function root:consoleCommandCancelBooking(id)
    local worker = self == root and self.parallelWorker or nil
    local booking = worker ~= nil and worker.activeBooking or nil
    if booking ~= nil and tonumber(id) == booking.bookingId then return cancel(worker, id) end
    -- Do not let the broad lookup send the primary cancel path a child booking.
    if id == nil and self.activeBooking == nil and #self.queuedBookings == 0 and booking ~= nil then
        return cancel(worker, booking.bookingId)
    end
    return cancel(self, id)
end
local book = root.createBookingFromQuote
function root:createBookingFromQuote(quote)
    if self == root and self.parallelWorker ~= nil and self.parallelWorker.activeBooking ~= nil
        and #self.queuedBookings + (self.activeBooking ~= nil and 1 or 0) + 1 >= self.MAX_BOOKINGS then
        return "The contractor booking queue is full."
    end
    return book(self, quote)
end

function root:isSupportDeliveryAreaBlocked(booking)
    local manager = self.workerOwner or self
    if manager.parallelWorker == nil then return false end
    if self:getBookingSupportId(booking) == "none" or self:canReuseCurrentSupport(booking)
        or booking.restoredSupportAdoptionPending then return false end
    -- Vehicle loading is asynchronous: reserve the delivery area until both
    -- previous vehicles exist, before testing their actual world positions.
    for _, owner in ipairs({manager, manager.parallelWorker}) do
        local hire = owner.hiredSupportEquipment
        if owner ~= self and hire ~= nil and (hire.pendingLoads or 0) > 0 then return true end
    end
    local base = self:getHireSpawnBase(booking, true)
    if base == nil or getWorldTranslation == nil then return false end
    local tractor, trailer
    if base.source == "shop spawn area" then
        tractor = base
        trailer = self:getShopSpawnBase(2) or self:getOffsetSpawn(base, 0, 5)
    elseif base.source == "custom hire spawn" then
        tractor, trailer = base, self:getOffsetSpawn(base, -12, 0)
    else
        tractor, trailer = self:getOffsetSpawn(base, 0, 8), self:getOffsetSpawn(base, -12, 8)
    end
    local seen = {}
    local function blocked(vehicle)
        if vehicle == nil or seen[vehicle] or vehicle.isDeleted or vehicle.isDeleting or vehicle.markedForDeletion then return false end
        seen[vehicle] = true
        if vehicle.rootNode == nil then return false end
        local x, _, z = getWorldTranslation(vehicle.rootNode)
        if type(x) ~= "number" or type(z) ~= "number" then return false end
        for _, position in ipairs({tractor, trailer}) do
            if (x-position.x)^2+(z-position.z)^2 < 18^2 then return true end
        end
        return false
    end
    for _, vehicle in pairs(g_currentMission ~= nil and g_currentMission.vehicles or {}) do if blocked(vehicle) then return true end end
    for _, vehicle in pairs(g_currentMission ~= nil and g_currentMission.vehicleSystem ~= nil and g_currentMission.vehicleSystem.vehicles or {}) do if blocked(vehicle) then return true end end
    for _, vehicle in pairs(manager.markedContractorVehicles or {}) do if blocked(vehicle) then return true end end
    return false
end

local updateBooking = root.updateActiveBooking
function root:updateActiveBooking(dt)
    if self.activeJob == nil and self.restoredActiveContractor == nil and self.restoredReturningEquipment == nil then
        for _, queued in ipairs(self.queuedBookings) do self:refreshBookingRemainingTime(queued) end
        local index = self.activeBooking == nil and self:selectNextBookingIndex(self.supportReturnState ~= nil) or nil
        local booking = self.activeBooking or (index ~= nil and self.queuedBookings[index] or nil)
        if booking ~= nil then
            self:refreshBookingRemainingTime(booking)
            if (booking.remainingDelayMs or 0) <= (self.SUPPORT_DELIVERY_LEAD_MS or 3600000) then
                local now = g_time or 0
                if now >= (booking.supportAreaNextCheck or 0) then
                    booking.supportAreaBlocked = self:isSupportDeliveryAreaBlocked(booking)
                    booking.supportAreaNextCheck = now + 1000
                end
                if booking.supportAreaBlocked then
                    local message = "Move vehicles away from the hire delivery point to allow this equipment to arrive."
                    if booking.blockedReason ~= message then self:showContractorUiMessage(message) end
                    booking.blockedReason = message
                    self:recordDispatchGate("DELIVERY_AREA_BLOCKED", booking)
                    return
                end
            end
        end
    end
    return updateBooking(self, dt)
end

function root:showSupportFleetManagementUi()
    local manager = self.workerOwner or self
    local rows, choices = {}, {}
    for number, owner in ipairs({manager, manager.parallelWorker}) do
        owner:getSupportHireRecord(owner.hiredSupportEquipment)
        for _, record in pairs(owner.supportHireRecords or {}) do
            local hire = record.equipment
            if hire ~= nil and g_currentMission ~= nil and hire.farmId == g_currentMission:getFarmId() then
                table.insert(rows, {owner=owner, record=record})
                local status = record.collectionState ~= nil and "Awaiting collection" or "In use / arriving"
                table.insert(choices, string.format("Crew %d - %s - %s", number, tostring(hire.packageTitle or hire.packageId), status))
            end
        end
    end
    if #rows == 0 then self:showContractorUiMessage("No hired equipment is currently available. Saved equipment may still be recovering."); return end
    OptionDialog.show(function(index)
        local row = index ~= nil and rows[index] or nil
        if row == nil then return end
        local message = row.owner:runSupportHireAction(row.record, row.owner.consoleCommandReturnHireEquipment)
        manager:showContractorUiMessage(type(message) == "string" and message or "This hire is no longer available.")
    end, "Hired equipment", "Select equipment to request collection. Active hires and trailers containing crop will be retained.", choices)
end

function root:showPendingBookingManagementUi()
    local manager = self.workerOwner or self
    local bookings = {}
    if manager.activeBooking ~= nil then table.insert(bookings, manager.activeBooking) end
    if manager.parallelWorker ~= nil and manager.parallelWorker.activeBooking ~= nil then table.insert(bookings, manager.parallelWorker.activeBooking) end
    for _, booking in ipairs(manager.queuedBookings) do table.insert(bookings, booking) end
    local choices = {"Book another field"}
    for _, booking in ipairs(bookings) do table.insert(choices, string.format("Booking #%s - %s", booking.bookingId, booking.fieldName)) end
    table.insert(choices, "Hired equipment / request collection")
    OptionDialog.show(function(index)
        if index == 1 then manager.contractorUiSelection={};manager:showContractorUiFieldStep();return end
        if index == #choices then manager:showSupportFleetManagementUi();return end
        local booking = index ~= nil and bookings[index-1] or nil
        if booking == nil then return end
        OptionDialog.show(function(action)
            if action == 1 then manager:showContractorInfoDialog("Booking", manager:getPendingBookingDialogText(booking,false)) end
            if action == 2 then manager:confirmCancelBookingFromUi(booking.bookingId) end
        end, "Booking #" .. booking.bookingId, "Arrival depends on worker availability and a clear equipment delivery point.", {"View booking", "Cancel booking"})
    end, "Contractor bookings", "Up to two fieldwork crews can work together. Each has its own hired equipment.", choices)
end

local openUI = root.openContractorOptionUi
function root:openContractorOptionUi(fieldArg)
    if self == root and fieldArg == nil and not self:getHasActiveContractors() and self.parallelWorker ~= nil
        and OptionDialog ~= nil and OptionDialog.show ~= nil and self.persistenceRecoveryError == nil then
        self:showPendingBookingManagementUi();return "Contractor booking menu opened."
    end
    return openUI(self, fieldArg)
end
