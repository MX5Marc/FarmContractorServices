-- Adopt only contractor-marked vehicles. Modern saves require exact operation
-- or hire identity; legacy migration requires an unambiguous marked match.
function ContractorHarvesting:findRecoveryVehicle(record, role, group, filename, position, used)
    local seen, exact, legacy = {}, {}, {}
    local function inspect(vehicle)
        if type(vehicle) ~= "table" or seen[vehicle] then return end
        seen[vehicle] = true
        if vehicle.isDeleted == true or vehicle.isDeleting == true or vehicle.markedForDeletion == true or (used ~= nil and used[vehicle])
            or vehicle.ch_contractorHarvestingVehicle ~= true
            or vehicle.ch_contractorHarvestingRole ~= role
            or vehicle.ch_contractorHarvestingGroup ~= group
            or tonumber(vehicle.ch_contractorHarvestingFarmId) ~= tonumber(record.farmId)
            or not self:vehicleMatchesXml(vehicle, filename) then return end
        local matches
        if group == "harvester" and record.operationId ~= nil then
            matches = vehicle.ch_contractorOperationId == record.operationId
                and vehicle.ch_contractorWorkOrderId == record.workOrderId
        else
            matches = record.hireId ~= nil and vehicle.ch_contractorHarvestingHireId == record.hireId
        end
        if matches then table.insert(exact, vehicle); return end
        -- Never substitute a differently identified modern vehicle.
        if record.legacyVehicleMatch ~= true or vehicle.ch_contractorOperationId ~= nil then return end
        if record.hireId ~= nil and record.hireId ~= vehicle.ch_contractorHarvestingHireId then return end
        if position == nil or vehicle.rootNode == nil or getWorldTranslation == nil then return end
        local x, _, z = getWorldTranslation(vehicle.rootNode)
        local dx, dz = x-position.x, z-position.z
        if dx*dx+dz*dz <= 400 then table.insert(legacy, vehicle) end
    end
    local mission = g_currentMission
    for _, vehicle in pairs(mission ~= nil and mission.vehicles or {}) do inspect(vehicle) end
    for _, vehicle in pairs(mission ~= nil and mission.vehicleSystem ~= nil and mission.vehicleSystem.vehicles or {}) do inspect(vehicle) end
    for _, vehicle in pairs(self.markedContractorVehicles or {}) do inspect(vehicle) end
    local candidates = #exact > 0 and exact or legacy
    if #candidates == 1 then return candidates[1] end
    return nil, #candidates > 1 and ("Ambiguous saved " .. role) or ("Waiting for saved " .. role)
end

function ContractorHarvesting:reportRecoveryWait(record, reason)
    record.recoveryReason = reason
    local now = g_time or 0
    record.recoveryStartedAt = record.recoveryStartedAt or now
    if now-record.recoveryStartedAt >= 30000 and record.recoveryWarning ~= reason then
        record.recoveryWarning = reason
        self:showContractorUiMessage("Contractor recovery: " .. reason .. ". The job is retained; no replacement equipment has been spawned.")
    end
end

function ContractorHarvesting:adoptExistingSupportEquipmentForBooking(booking)
    local package = booking ~= nil and booking.supportPackage or nil
    if package == nil or package.id == "none" then return false end
    if self.hiredSupportEquipment ~= nil then
        return self.hiredSupportEquipment.farmId == booking.farmId
            and self.hiredSupportEquipment.packageId == package.id
            and (booking.hireId == nil or self.hiredSupportEquipment.hireId == booking.hireId)
    end
    local positions = booking.restoredSupportPositions or {}
    local tractor, reason = self:findRecoveryVehicle(booking, "supportTractor", "support", package.tractorXml, positions.supportTractor)
    local trailer, trailerReason = self:findRecoveryVehicle(booking, "supportTrailer", "support", package.trailerXml, positions.supportTrailer, tractor ~= nil and {[tractor]=true} or nil)
    if tractor == nil or trailer == nil then
        self:reportRecoveryWait(booking, reason or trailerReason)
        return false
    end
    if tractor.ch_contractorHarvestingHireId ~= trailer.ch_contractorHarvestingHireId then
        self:reportRecoveryWait(booking, "Saved support vehicles belong to different hires")
        return false
    end
    booking.hireId = tractor.ch_contractorHarvestingHireId
    self.hiredSupportEquipment = {
        hireId=booking.hireId, packageId=package.id, packageTitle=package.title,
        farmId=booking.farmId, price=package.price or 0,
        vehicles={tractor,trailer}, tractor=tractor, trailer=trailer, pendingLoads=0,
        reservedForBookingId=booking.reservedForBookingId, currentBookingId=booking.currentBookingId,
        spawnSource="base game savegame vehicles"
    }
    self:markContractorVehicle(tractor, "supportTractor", booking, package.id, "support")
    self:markContractorVehicle(trailer, "supportTrailer", booking, package.id, "support")
    if not self:isSupportTrailerAttachedToTractor(self.hiredSupportEquipment)
        and booking.restoredSupportAttachment ~= nil and booking.restoredSupportAttachment.tractorTrailerAttached then
        self:restoreSupportAttachmentState(self.hiredSupportEquipment, booking.restoredSupportAttachment)
    end
    booking.recoveryReason = nil
    return true
end

function ContractorHarvesting:updateReturningEquipmentAdoption()
    local record = self.restoredReturningEquipment
    if record == nil or self.persistenceRecoveryError ~= nil then return end
    local now = g_time or 0
    if now-(record.lastAdoptionTry or -1000) < 1000 then return end
    record.lastAdoptionTry = now
    if self:adoptExistingSupportEquipmentForBooking(record) then
        self.restoredReturningEquipment = nil
        -- A hire needed by restored work is not awaiting collection.
        if not record.recoveringForActive and self.supportReturnState == nil then self:beginSupportReturnCountdown("restored equipment") end
    end
end

function ContractorHarvesting:updateSupportEquipmentAdoption(dt)
    local booking = self.activeBooking
    if booking == nil or not booking.restoredSupportAdoptionPending or self.persistenceRecoveryError ~= nil then return end
    local now = g_time or 0
    if now-(booking.restoredSupportAdoptionLastTry or -1000) < 1000 then return end
    booking.restoredSupportAdoptionLastTry = now
    if self:adoptExistingSupportEquipmentForBooking(booking) then
        booking.restoredSupportAdoptionPending = false
        booking.restoredSupportPositions = nil
        booking.restoredSupportAttachment = nil
        booking.recoveryReason = nil
    end
    -- No timeout clears this flag: dispatch must not spawn duplicates.
end

-- Savegame field-worker state can outlive its AIJobVehicle job. In that case
-- stopCurrentAIJob has nothing to stop; retire the orphan field strategies too.
function ContractorHarvesting:stopRecoveredFieldwork(job)
    self:stopContractorAIJob(job)
    local combine = job.combine
    if combine ~= nil and combine.spec_aiFieldWorker ~= nil
        and combine.spec_aiFieldWorker.isActive and combine.stopFieldWorker ~= nil then
        combine:stopFieldWorker()
    end
end

function ContractorHarvesting:updateRestoredActiveContractorAdoption(dt)
    if self.persistenceRecoveryError ~= nil then return end
    -- Basegame may restore native AI before this mod restores its orders.
    -- Park deferred saved crews so only the selected order can run.
    for _, deferred in ipairs(self.deferredRecoveryOperations or {}) do
        local package = self:getHarvesterPackage(deferred.harvesterPackageId)
        if package ~= nil then
            local positions = deferred.contractorPositions or {}
            local vehicle = self:findRecoveryVehicle(deferred, "combine", "harvester", package.combineXml, positions.combine)
            if vehicle ~= nil and vehicle.getIsAIActive ~= nil and vehicle:getIsAIActive() then
                self:stopRecoveredFieldwork({combine=vehicle})
            end
        end
    end
    if self.activeJob ~= nil then return end
    if self.restoredActiveContractor == nil then
        self.restoredActiveContractor = table.remove(self.deferredRecoveryOperations or {}, 1)
    end
    local state = self.restoredActiveContractor
    if state == nil then return end
    local now = g_time or 0
    if now-(state.lastTry or -1000) < 1000 then return end
    state.lastTry = now
    local package = self:getHarvesterPackage(state.harvesterPackageId)
    if package == nil then self:reportRecoveryWait(state, "Saved harvester package unavailable"); return end
    local positions = state.contractorPositions or {}
    local combine, reason = self:findRecoveryVehicle(state, "combine", "harvester", package.combineXml, positions.combine)
    local singleMower = package.serviceType == "mowing" and package.selfPropelledMower == true
    local header, headerReason
    if not singleMower then
        header, headerReason = self:findRecoveryVehicle(state, "header", "harvester", package.headerXml, positions.header, combine ~= nil and {[combine]=true} or nil)
    end
    if combine ~= nil and combine.getIsAIActive ~= nil and combine:getIsAIActive()
        and ((header == nil and not singleMower) or self.restoredReturningEquipment ~= nil) then
        self:stopRecoveredFieldwork({combine=combine})
    end
    if combine == nil or (header == nil and not singleMower) then self:reportRecoveryWait(state, reason or headerReason); return end
    if header ~= nil and combine.ch_contractorHarvestingHireId ~= header.ch_contractorHarvestingHireId then
        self:reportRecoveryWait(state, "Saved combine and header belong to different hires"); return
    end
    if self.restoredReturningEquipment ~= nil then self:reportRecoveryWait(state, "Waiting for saved support equipment"); return end
    local field = self:getFieldByIdOrIndex(state.fieldIdOrIndex)
    if not self:canHireOnField(field, state.farmId) then
        self:stopRecoveredFieldwork({combine=combine})
        self:reportRecoveryWait(state, "Field access is unavailable"); return
    end
    state.hireId = combine.ch_contractorHarvestingHireId
    if not self:createRestoredActiveJobFromAdoptedVehicles(state, combine, header) then
        self:reportRecoveryWait(state, "Saved contractor could not be reconstructed"); return
    end
    local job = self.activeJob
    job.recoveredFromSave = true
    job.hireId = state.hireId
    job.recoveryReason = nil
    local nativeJob = combine.getJob ~= nil and combine:getJob() or nil
    job.currentAIJob = nativeJob
    local savedState = state.savedState
    if savedState == "WAITING_UNLOAD_PRE_FINISH" or savedState == "WAITING_UNLOAD_CONTINUE" or savedState == "WAITING_UNLOAD_FINISH" then
        self:stopRecoveredFieldwork(job)
        job.state = savedState
        job.waitStartTime = now-(state.waitElapsedMs or 0)
        job.lastWaitingChargeTime = now-(state.chargeElapsedMs or 0)
        self:openPipe(combine)
    elseif job.state == "PAUSED" or savedState == "PAUSED" then
        self:stopRecoveredFieldwork(job)
        job.state = "PAUSED"
    elseif savedState == "SPAWNING" or savedState == "LOADED" or savedState == "PREPARING" then
        self:stopRecoveredFieldwork(job)
        job.state = "LOADED"
    else
        -- Re-enter the established resume path once, even if GIANTS restored
        -- an active flag. A saved pull-out position may not have a live course.
        self:stopRecoveredFieldwork(job)
        local ok, startReason = self:restartFieldwork(job, "after save recovery")
        if not ok then self:pauseContractorJob(job, startReason or "Unable to resume restored contractor") end
    end
    self.restoredActiveContractor = nil
    self:refreshWorkOrders()
end

local markVehicle = ContractorHarvesting.markContractorVehicle
function ContractorHarvesting:markContractorVehicle(vehicle, role, context, packageId, group)
    if group == "support" and self.hiredSupportEquipment ~= nil then
        local hire = self.hiredSupportEquipment
        hire.hireId = hire.hireId or (context ~= nil and context.hireId)
            or (context ~= nil and context.workOrderId ~= nil and ("CH_SUPPORT_" .. tostring(context.workOrderId)))
            or self:makeContractorVehicleHireId(context, hire.farmId, packageId)
        local marker = {hireId=hire.hireId, farmId=hire.farmId}
        markVehicle(self, vehicle, role, marker, packageId, group)
    else
        if group == "harvester" and context ~= nil and context.operationId ~= nil then
            context.hireId = context.hireId or ("CH_OPERATION_" .. context.operationId)
        end
        markVehicle(self, vehicle, role, context, packageId, group)
    end
end

local hasBookingForField = ContractorHarvesting.hasBookingForField
function ContractorHarvesting:hasBookingForField(id)
    if hasBookingForField(self, id) then return true end
    local field = self:getFieldByIdOrIndex(id)
    if field ~= nil then
        for _, record in ipairs(self.deferredRecoveryOperations or {}) do
            if self:getFieldByIdOrIndex(record.fieldIdOrIndex) == field then return true end
        end
    end
    return false
end
