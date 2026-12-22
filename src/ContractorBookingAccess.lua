-- Optional RFF API follows the authoritative GIANTS owner check.
function ContractorHarvesting:canHireOnField(field, farmId)
    farmId = tonumber(farmId)
    if field == nil or farmId == nil or farmId <= 0 then return false end
    local farmlandId = tonumber(self:getFieldFarmlandId(field))
    if farmlandId == nil or farmlandId <= 0 then return false end
    if g_farmlandManager ~= nil and g_farmlandManager.getFarmlandOwner ~= nil
        and g_farmlandManager:getFarmlandOwner(farmlandId) == farmId then return true end
    local environment = _G.FS25_DM_RealisticFarmFinance
    local api = _G.RFF_TenancyAPI or (environment ~= nil and environment.RFF_TenancyAPI)
    if type(api) ~= "table" or (tonumber(api.VERSION) or 0) < 1 or type(api.canFarmUseFarmland) ~= "function" then return false end
    local ok, allowed = pcall(api.canFarmUseFarmland, farmId, farmlandId)
    return ok and allowed == true
end

function ContractorHarvesting:canContractorWorkAtPosition(farmId,x,z)
    if g_farmlandManager==nil or g_farmlandManager.getFarmlandIdAtWorldPosition==nil then return false end
    local farmlandId=g_farmlandManager:getFarmlandIdAtWorldPosition(x,z)
    if farmlandId==nil then return false end
    if g_farmlandManager.getFarmlandOwner~=nil and g_farmlandManager:getFarmlandOwner(farmlandId)==farmId then return true end
    local environment=_G.FS25_DM_RealisticFarmFinance
    local api=_G.RFF_TenancyAPI or (environment~=nil and environment.RFF_TenancyAPI)
    if type(api)~="table" or (tonumber(api.VERSION) or 0)<1 or type(api.canFarmUseFarmland)~="function" then return false end
    local ok,allowed=pcall(api.canFarmUseFarmland,farmId,farmlandId)
    return ok and allowed==true
end

function ContractorHarvesting.contractorWorkAreaAccess(vehicle,superFunc,farmId,x,z,workAreaType)
    local accessible,landOwner,isBuyable=superFunc(vehicle,farmId,x,z,workAreaType)
    if accessible or vehicle==nil or vehicle.ch_contractorHarvestingVehicle~=true then return accessible,landOwner,isBuyable end
    if ContractorHarvesting:canContractorWorkAtPosition(farmId,x,z) then
        local farmlandId=g_farmlandManager:getFarmlandIdAtWorldPosition(x,z)
        return true,g_farmlandManager:getFarmlandOwner(farmlandId),true
    end
    return accessible,landOwner,isBuyable
end

function ContractorHarvesting.contractorCanBeSold(vehicle,superFunc)
    if vehicle~=nil and vehicle.ch_contractorHarvestingVehicle==true then return false end
    return superFunc(vehicle)
end

if WorkArea~=nil and WorkArea.getIsAccessibleAtWorldPosition~=nil and Utils~=nil and Utils.overwrittenFunction~=nil
    and WorkArea.dmContractorOwnershipHook~=true then
    WorkArea.getIsAccessibleAtWorldPosition=Utils.overwrittenFunction(WorkArea.getIsAccessibleAtWorldPosition,ContractorHarvesting.contractorWorkAreaAccess)
    WorkArea.dmContractorOwnershipHook=true
end
if Vehicle~=nil and Vehicle.getCanBeSold~=nil and Utils~=nil and Utils.overwrittenFunction~=nil
    and Vehicle.dmContractorSaleHook~=true then
    Vehicle.getCanBeSold=Utils.overwrittenFunction(Vehicle.getCanBeSold,ContractorHarvesting.contractorCanBeSold)
    Vehicle.dmContractorSaleHook=true
end

function ContractorHarvesting:ensureRFFTemporaryVehicleExclusion()
    local service=_G.RFF_BusinessAdministrationService
    if service==nil or service.getOwnedCounts==nil or service.dmContractorVehicleExclusion==true or Utils==nil then return end
    service.getOwnedCounts=Utils.overwrittenFunction(service.getOwnedCounts,function(rffService,superFunc,farmId)
        local counts=superFunc(rffService,farmId)
        if counts~=nil and g_currentMission~=nil and g_currentMission.vehicleSystem~=nil then
            local excluded=0
            for _,vehicle in pairs(g_currentMission.vehicleSystem.vehicles or {}) do
                local owner=vehicle.getOwnerFarmId~=nil and vehicle:getOwnerFarmId() or vehicle.ownerFarmId
                if owner==farmId and vehicle.ch_contractorHarvestingVehicle==true then excluded=excluded+1 end
            end
            counts.vehicles=math.max(0,(counts.vehicles or 0)-excluded)
        end
        return counts
    end)
    service.dmContractorVehicleExclusion=true
    Logging.info("[ContractorHarvesting] RFF temporary contractor vehicle exclusion active")
end

function ContractorHarvesting:ensureBookingId(booking)
    if (booking.bookingId or 0) < 1 then booking.bookingId = self.nextBookingId end
    self.nextBookingId = math.max(self.nextBookingId, booking.bookingId + 1)
end

function ContractorHarvesting:findBooking(id)
    if id == nil then return self.activeBooking or self.queuedBookings[1] end
    if self.activeBooking ~= nil and self.activeBooking.bookingId == id then return self.activeBooking end
    for _, booking in ipairs(self.queuedBookings) do
        if booking.bookingId == id then return booking end
    end
    return nil
end

function ContractorHarvesting:hasBookingForField(id)
    local function matches(record)
        return record ~= nil and self:getFieldByIdOrIndex(record.fieldIdOrIndex) == self:getFieldByIdOrIndex(id)
    end
    if matches(self.activeJob) or matches(self.restoredActiveContractor) or matches(self.activeBooking) then return true end
    for _, booking in ipairs(self.queuedBookings) do if matches(booking) then return true end end
    return false
end

function ContractorHarvesting:onContractorAIStopped(aiJob, aiMessage)
    local job = self:getContractorJobForAIJob(aiJob)
    if job == nil or job.currentAIJob ~= aiJob then return end
    local reason = "Native AI stopped without a reason."
    if aiMessage ~= nil and aiMessage.getMessage ~= nil then
        local ok, message = pcall(aiMessage.getMessage, aiMessage, aiJob)
        if ok and message ~= nil then reason = tostring(message) end
    end
    job.lastAIStopReason = reason
    Logging.info("[ContractorHarvesting] Native AI stopped: farmland=%s state=%s reason=%s", tostring(job.fieldIdOrIndex), tostring(job.state), reason)
end

function ContractorHarvesting:pauseContractorJob(job, reason)
    if job == nil or job ~= self.activeJob then return end
    if job.currentAIJob ~= nil and job.currentAIJob.isRunning == true then self:stopContractorAIJob(job) end
    job.state = "PAUSED"
    job.pausedReason = tostring(reason)
    Logging.info("[ContractorHarvesting] Contractor paused: farmland=%s reason=%s; queued bookings retained=%d", tostring(job.fieldIdOrIndex), job.pausedReason, #self.queuedBookings)
    self:showContractorUiMessage("Contractor paused: " .. job.pausedReason .. " Your queued bookings are retained. Use Manage contractor to retry or cancel.")
end

function ContractorHarvesting:retryPausedContractor()
    local job = self.activeJob
    if job == nil or job.state ~= "PAUSED" then return end
    local field = self:getFieldByIdOrIndex(job.fieldIdOrIndex)
    if not self:canHireOnField(field, job.farmId) then
        self:showContractorUiMessage("Cannot retry: this farm does not currently have access to the booked field.")
        return
    end
    job.field = field
    local ok, reason = self:restartFieldwork(job, "after player retry")
    if ok then job.pausedReason = nil else self:pauseContractorJob(job, reason) end
end

-- Recover the previous fleet before dispatching anything from the new queue.
function ContractorHarvesting:updateReturningEquipmentAdoption()
    local booking = self.restoredReturningEquipment
    if booking == nil then return end
    local now = g_time or 0
    booking.adoptionStartedAt = booking.adoptionStartedAt or now
    if now - (booking.lastAdoptionTry or -1000) < 1000 then return end
    booking.lastAdoptionTry = now
    if self:adoptExistingSupportEquipmentForBooking(booking) then
        self.restoredReturningEquipment = nil
        if self.supportReturnState == nil then self:beginSupportReturnCountdown("restored equipment") end
    elseif now - booking.adoptionStartedAt >= 30000 and not booking.adoptionWarningShown then
        booking.adoptionWarningShown = true
        self:showContractorUiMessage("Booking queue paused: saved hired equipment could not be found. Check the savegame vehicles before proceeding.")
    end
end

-- AIDriveStrategyCombine uses a zero-speed drive result for its own unload wait.
-- Scope this hold to our contractor and let the original strategy run first.
function ContractorHarvesting.headlandUnloadDriveData(strategy, superFunc, dt, x, y, z)
    local tx, tz, forwards, speed, distance = superFunc(strategy, dt, x, y, z)
    local mod = ContractorHarvesting
    local job = mod:getContractorJobForVehicle(strategy.vehicle)
    if job == nil or strategy.vehicle ~= job.combine or mod:isForageJob(job) then
        return tx, tz, forwards, speed, distance
    end
    local vehicle = job.combine
    mod:requestPreventiveUnload(job)
    if job.state == "RUNNING" and job.unloadAtHeadlandRequested then
        mod:openPipe(vehicle)
        local isTurning = vehicle.getAIFieldWorkerIsTurning ~= nil and vehicle:getAIFieldWorkerIsTurning()
        local isCornerCut = vehicle.getAIFieldWorkerIsCornerCutOutActive ~= nil and vehicle:getAIFieldWorkerIsCornerCutOutActive()
        local pipeReady = vehicle.spec_pipe == nil or vehicle.spec_pipe.currentState == 2
        local cropSamples = pipeReady and mod:getCurrentPipeCropSamples(job) or nil
        local now = g_time or 0
        if now - (job.lastPipeCorridorLogAt or -5000) >= 5000 then
            job.lastPipeCorridorLogAt = now
            Logging.info("[ContractorHarvesting] Pipe corridor scan: ready=%s cropSamples=%s turning=%s farmland=%s", tostring(pipeReady),
                tostring(cropSamples), tostring(isTurning), tostring(job.fieldIdOrIndex))
        end
        if pipeReady and cropSamples == 0 and not isTurning and not isCornerCut then
            job.unloadPositionAlreadySafe = true
            mod:enterUnloadWait("WAITING_UNLOAD_PRE_FINISH", job)
        elseif not isTurning and not isCornerCut and not job.unloadPulloutAttempted then
            job.unloadPulloutAttempted = true
            Logging.info("[ContractorHarvesting] Unload threshold reached in current row; starting measured pull-out pipeReady=%s cropSamples=%s", tostring(pipeReady), tostring(cropSamples))
            mod:enterUnloadWait("WAITING_UNLOAD_PRE_FINISH", job)
        end
    end
    if job.nativeHeadlandHold then
        mod:openPipe(vehicle)
        return 0, 1, true, 0, math.huge
    end
    if job.unloadManeuver ~= nil then
        return mod:getUnloadManeuverDriveData(job, x, z)
    end
    return tx, tz, forwards, speed, distance
end

function ContractorHarvesting:ensureUnloadDriveHook()
    if AIDriveStrategyCombine == nil or Utils == nil or AIDriveStrategyCombine.getDriveData == nil then return false end
    if AIDriveStrategyCombine.dmContractorUnloadHook ~= true then
        AIDriveStrategyCombine.getDriveData = Utils.overwrittenFunction(AIDriveStrategyCombine.getDriveData, ContractorHarvesting.headlandUnloadDriveData)
        AIDriveStrategyCombine.dmContractorUnloadHook = true
        Logging.info("[ContractorHarvesting] Installed pipe-safe combine drive hook")
    end
    return true
end
