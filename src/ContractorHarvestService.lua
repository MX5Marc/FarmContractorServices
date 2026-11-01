-- Harvesting runtime extracted from the user-tested 3.0.0.8 build.
-- Methods receive the existing manager as self during the serial transition.
-- They own no global job state; compatibility aliases keep hooks/callers intact.
-- The service passes explicit jobs; serial manager boundaries still gate dispatch.
ContractorHarvestService = {id="harvest", methods={}}

local function chLog(fmt, ...)
    if ContractorHarvesting.DEBUG or ContractorHarvesting.VERBOSE_LOGGING then
        Logging.info("[ContractorHarvesting] " .. tostring(fmt), ...)
    end
end

local function chDebug(fmt, ...)
    if ContractorHarvesting.DEBUG then
        Logging.info("[ContractorHarvesting DEBUG] " .. tostring(fmt), ...)
    end
end

function ContractorHarvestService.update(self, job, dt)
    -- Reject a stale/different operation without borrowing the active context.
    if job ~= self.activeJob then return end
    if job == nil then
        return
    end

    if job.currentAIJob ~= nil then
        self:disableAIJobCost(job.currentAIJob)
    end

    if job.state == "RUNNING" and job.combine ~= nil then
        self:requestPreventiveUnload(job)
        local now = g_time or 0
        if not job.preFinishUnloadDone
            and now - (job.lastFieldProgressCheck or 0) >= self.FIELD_PROGRESS_CHECK_INTERVAL_MS then

            self:updateHarvestContractProgress(job)

            if job.state ~= "RUNNING" then
                return
            end
        end

        if job.combine.getIsAIActive ~= nil and not job.combine:getIsAIActive() then
            if job.nativeResumeGraceUntil ~= nil and (g_time or 0) < job.nativeResumeGraceUntil then
                return
            end
            job.nativeResumeGraceUntil = nil

            if job.aiStartRequestedAt ~= nil and now - job.aiStartRequestedAt < 10000 and job.lastAIStopReason == nil then return end
            if self:isCombineProbablyFull(job.combine) then
                self:enterUnloadWait("WAITING_UNLOAD_CONTINUE", job)
            else
                local completion = self:getHarvestFieldCompletion(job)
                if completion ~= nil and completion >= self.FIELD_COMPLETE_FIELD_COMPLETION
                    and (job.harvestObserved == true or job.preFinishUnloadDone == true) then
                    self:finishJob(job)
                else
                    self:pauseContractorJob(job, job.lastAIStopReason or "The AI stopped before a completed harvest was verified. Check crop readiness and the starting position, then retry.")
                end
            end
        else
            job.reportedFull = false
        end

    elseif job.state == "LOADED" then
        self:tryAttachHeaderAndStartAI(job)

    elseif job.state == "PREPARING" then
        if (g_time or 0) >= (job.startAfter or 0) then
            self:prepareHarvesterForWork(job.combine, job.header, job)
            self:applyStrawMode(job.combine, job.strawMode)
            self:applyContractorWorkSpeed(job)
            if self.DEBUG then
                self:debugHarvesterState(job.combine, job.header)
            end

            local ok, reason = self:startFieldworkAI(job.combine, job.field, job.farmId, job)
            if ok then
                job.state = "RUNNING"
                chLog("Started AI fieldwork for contractor combine")

                self:initialiseHarvestProgress(job)
                self:updateHarvestContractProgress(job)

                if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
                    g_currentMission:addIngameNotification(
                        FSBaseMission.INGAME_NOTIFICATION_INFO,
                        "Contractor harvester has started work."
                    )
                end
            else
                self:pauseContractorJob(job, "Unable to start fieldwork: " .. tostring(reason))
            end
        end

    elseif job.state == "WAITING_UNLOAD_CONTINUE" then
        self:updateUnloadWait(dt, "continue", job)

    elseif job.state == "WAITING_UNLOAD_PRE_FINISH" then
        self:updateUnloadWait(dt, "preFinish", job)

    elseif job.state == "WAITING_UNLOAD_FINISH" then
        self:updateUnloadWait(dt, "finish", job)
    end
end


function ContractorHarvestService.methods:initialiseHarvestProgress(job)
    if job == nil or job.field == nil then
        return false
    end

    if job.harvestProgressModifier ~= nil then
        return true
    end

    local fruitTypeIndex = self:getFieldFruitTypeIndex(job.field)
    if fruitTypeIndex == nil or fruitTypeIndex == FruitType.UNKNOWN then
        chLog("Unable to determine field fruit type for contract-style progress calculation")
        return false
    end

    local fruitDesc = g_fruitTypeManager ~= nil and g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex) or nil
    if fruitDesc == nil or fruitDesc.terrainDataPlaneId == nil then
        chLog("No fruit density map available for fruitTypeIndex=%s", tostring(fruitTypeIndex))
        return false
    end

    local modifier = DensityMapModifier.new(
        fruitDesc.terrainDataPlaneId,
        fruitDesc.startStateChannel,
        fruitDesc.numStateChannels,
        g_terrainNode
    )

    local filter = DensityMapFilter.new(modifier)
    local multiModifier = DensityMapMultiModifier.new()

    if fruitDesc.cutStates ~= nil then
        for cutState, _ in pairs(fruitDesc.cutStates) do
            filter:setValueCompareParams(DensityValueCompareType.EQUAL, cutState)
            multiModifier:addExecuteGet("cutState", modifier, filter)
        end
    end

    filter:setValueCompareParams(DensityValueCompareType.GREATER, 0)
    multiModifier:addExecuteGet("totalArea", modifier, filter)

    if job.field.getDensityMapPolygon ~= nil then
        job.field:getDensityMapPolygon():applyToModifier(multiModifier)
    else
        chLog("Field density map polygon unavailable for progress calculation")
        return false
    end

    job.fruitTypeIndex = fruitTypeIndex
    job.harvestProgressModifier = multiModifier
    job.harvestProgressPixels = {}
    job.lastLoggedCompletion = -1

    local fruitName = fruitDesc.name or tostring(fruitTypeIndex)
    chLog("Initialised contract-style harvest progress for fruit=%s", tostring(fruitName))

    return true
end

function ContractorHarvestService.methods:getFieldFruitTypeIndex(field)
    if field == nil then
        return nil
    end

    if field.getFieldState ~= nil then
        local fieldState = field:getFieldState()
        if fieldState ~= nil and fieldState.fruitTypeIndex ~= nil and fieldState.fruitTypeIndex ~= FruitType.UNKNOWN then
            return fieldState.fruitTypeIndex
        end
    end

    if field.getPlannedFruitTypeIndex ~= nil then
        local plannedFruit = field:getPlannedFruitTypeIndex()
        if plannedFruit ~= nil and plannedFruit ~= FruitType.UNKNOWN then
            return plannedFruit
        end
    end

    return nil
end

function ContractorHarvestService.methods:updateHarvestContractProgress(job)
    if job == nil or job.field == nil then
        return nil
    end

    job.lastFieldProgressCheck = g_time or 0

    if job.harvestProgressModifier == nil then
        if not self:initialiseHarvestProgress(job) then
            return nil
        end
    end

    local modifier = job.harvestProgressModifier
    local pixels = job.harvestProgressPixels or {}
    job.harvestProgressPixels = pixels

    modifier:resetStats()
    modifier:execute(nil, pixels, nil)

    local cutStatePixels = pixels.cutState or 0
    local totalAreaPixels = pixels.totalArea or 0

    if totalAreaPixels <= 0 then
        chLog("Contract-style harvest progress unavailable: totalArea=0")
        return nil
    end

    local fieldCompletion = cutStatePixels / totalAreaPixels
    if job.initialHarvestCompletion == nil or job.initialHarvestCompletion < 0 then
        job.initialHarvestCompletion = fieldCompletion
    elseif fieldCompletion > job.initialHarvestCompletion + 0.001 then
        job.harvestObserved = true
    end

    local logBucket = math.floor(fieldCompletion * 20)
    if logBucket ~= job.lastLoggedCompletion then
        job.lastLoggedCompletion = logBucket
        chDebug(
            "Contract-style harvest progress: %.2f%% cutState=%d totalArea=%d",
            fieldCompletion * 100,
            cutStatePixels,
            totalAreaPixels
        )
    end

    if job.state == "RUNNING"
        and not self:isForageJob(job)
        and not job.unloadAtHeadlandRequested
        and fieldCompletion >= self.PRE_FINISH_UNLOAD_FIELD_COMPLETION
        and not self:isCombineEmpty(job.combine) then

        chLog(
            "Field completion %.2f%% reached pre-finish threshold %.2f%%; pausing contractor for final unload",
            fieldCompletion * 100,
            self.PRE_FINISH_UNLOAD_FIELD_COMPLETION * 100
        )
        job.unloadAtHeadlandRequested = true
    end

    return fieldCompletion
end

function ContractorHarvestService.methods:getHarvestFieldCompletion(job)
    if job == nil then
        return nil
    end

    return self:updateHarvestContractProgress(job)
end

function ContractorHarvestService.methods:stopContractorAIJob(job)
    if job == nil then
        return
    end
    if job.currentAIJob ~= nil and job.currentAIJob.isRunning == false then
        job.currentAIJob = nil
        return
    end

    if job.currentAIJob ~= nil and g_currentMission ~= nil and g_currentMission.aiSystem ~= nil then
        local ok, err = pcall(
            g_currentMission.aiSystem.stopJob,
            g_currentMission.aiSystem,
            job.currentAIJob,
            AIMessageSuccessStoppedByUser.new()
        )
        chLog("Stopped stored AI job: ok=%s err=%s", tostring(ok), tostring(err))
        job.currentAIJob = nil
        return
    end

    if job.combine ~= nil then
        if job.combine.stopCurrentAIJob ~= nil then
            local ok, err = pcall(job.combine.stopCurrentAIJob, job.combine, AIMessageSuccessStoppedByUser.new())
            chLog("Stopped combine AI job via vehicle: ok=%s err=%s", tostring(ok), tostring(err))
        elseif job.combine.stopAIJob ~= nil then
            local ok, err = pcall(job.combine.stopAIJob, job.combine)
            chLog("Stopped combine AI job via fallback: ok=%s err=%s", tostring(ok), tostring(err))
        end
    end
end

function ContractorHarvestService.methods:restartFieldwork(job, reason)
    if job == nil or job.combine == nil then
        return false, "No active job/combine"
    end


    if job.currentAIJob ~= nil then
        self:stopContractorAIJob(job)
    end

    chLog("Restarting contractor fieldwork%s", reason ~= nil and (" " .. tostring(reason)) or "")

    self:prepareHarvesterForWork(job.combine, job.header, job)
    self:applyStrawMode(job.combine, job.strawMode)
    self:applyContractorWorkSpeed(job)

    local ok, restartReason = self:startFieldworkAI(job.combine, job.field, job.farmId, job)
    if ok then
        job.state = "RUNNING"
        job.reportedFull = false
        job.reportedWaitingEmpty = false
        job.lastFieldProgressCheck = g_time or 0
        return true
    end

    return false, restartReason
end

function ContractorHarvestService.methods:enterUnloadWait(waitState, job)
    if job == nil or job.combine == nil then
        return
    end

    if job.state == waitState then
        return
    end

    job.state = waitState
    job.waitStartTime = g_time or 0
    job.lastWaitingChargeTime = g_time or 0
    job.reportedWaitingEmpty = false

    if waitState == "WAITING_UNLOAD_PRE_FINISH" then
        job.nativeHeadlandHold = nil
        self:openPipe(job.combine)
        if job.unloadPositionAlreadySafe then
            job.unloadPositionAlreadySafe = nil
            job.nativeHeadlandHold = true
            local cropSamples = self:getCurrentPipeCropSamples(job)
            Logging.info("[ContractorHarvesting] Holding for unload with pipe corridor clear; cropSamples=%s farmland=%s", tostring(cropSamples), tostring(job.fieldIdOrIndex))
        elseif not self:startUnloadReposition(job) then
            job.nativeHeadlandHold = true
        end
    else
        self:stopContractorAIJob(job)
    end

    self:openPipe(job.combine)

    if waitState == "WAITING_UNLOAD_PRE_FINISH" then
        chLog("Contractor positioned on a harvested lane for preventative unloading")

        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(
                FSBaseMission.INGAME_NOTIFICATION_INFO,
                "Contractor has moved onto harvested ground. Empty the combine before it resumes."
            )
        end

    elseif waitState == "WAITING_UNLOAD_FINISH" then
        chLog("Fieldwork complete; contractor waiting to unload final grain before leaving")

        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(
                FSBaseMission.INGAME_NOTIFICATION_INFO,
                "Contractor has finished cutting. Empty the combine so it can leave."
            )
        end
    else
        chLog("Contractor combine is full and waiting to unload")

        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(
                FSBaseMission.INGAME_NOTIFICATION_INFO,
                "Contractor combine is full and waiting to unload."
            )
        end
    end
end

function ContractorHarvestService.methods:updateUnloadWait(dt, mode, job)
    if job == nil or job.combine == nil then
        return
    end
    if mode == "preFinish" and job.unloadManeuver ~= nil then return end

    if mode == "preFinish" and job.nativeHeadlandHold and self:isCombineEmpty(job.combine) then
        job.nativeHeadlandHold = nil
        job.unloadAtHeadlandRequested = nil
        job.unloadTurnSeen = nil
        job.unloadPulloutAttempted = nil
        job.preFinishUnloadDone = true
        job.state = "RUNNING"
        job.waitStartTime = nil
        job.lastWaitingChargeTime = nil
        if job.unloadResumeNeedsRestart then
            -- A failed/timed-out pull-out ended the implement work line but
            -- never reached its planned handoff. Re-enter normal fieldwork.
            job.unloadResumeNeedsRestart = nil
            Logging.info("[ContractorHarvesting] Failed unload manoeuvre emptied; restarting fieldwork on farmland %s", tostring(job.fieldIdOrIndex))
            local ok, reason = self:restartFieldwork(job, "after failed unload manoeuvre")
            if not ok then self:pauseContractorJob(job, reason or "Unable to resume after unloading") end
        end
        return
    end
    self:openPipe(job.combine)

    self:updateWaitingCharge(job)

    if not self:isCombineEmpty(job.combine) then
        if not job.reportedWaitingEmpty then
            job.reportedWaitingEmpty = true
            chLog("Contractor combine is waiting to be emptied")
        end
        return
    end

    job.reportedFull = false
    job.reportedWaitingEmpty = false
    job.unloadTurnSeen = nil
    job.unloadPulloutAttempted = nil
    job.waitStartTime = nil
    job.lastWaitingChargeTime = nil

    if mode == "finish" then
        chLog("Final grain emptied; contractor leaving")
        self:finishJob(job)

    elseif mode == "preFinish" then
        chLog("Preventative unload complete; contractor resuming fieldwork")

        job.preFinishUnloadDone = true
        job.lastFieldProgressCheck = g_time or 0

        local ok, reason = self:restartFieldwork(job, "after pre-finish unload")
        if not ok then
            chLog("Failed to resume contractor: %s", tostring(reason))
            job.state = "WAITING_UNLOAD_PRE_FINISH"
        end

    else
        chLog("Contractor combine emptied; restarting AI fieldwork")

        local ok, reason = self:restartFieldwork(job, "after unloading")
        if ok then
            if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
                g_currentMission:addIngameNotification(
                    FSBaseMission.INGAME_NOTIFICATION_INFO,
                    "Contractor combine has resumed work."
                )
            end
        else
            chLog("Failed to restart AI fieldwork after unloading: %s", tostring(reason))
            job.state = "WAITING_UNLOAD_CONTINUE"
        end
    end
end

function ContractorHarvestService.methods:getFillUnitTable(vehicle, fillUnitIndex)
    if vehicle == nil or fillUnitIndex == nil then
        return nil
    end

    local spec = vehicle.spec_fillUnit
    if spec ~= nil and spec.fillUnits ~= nil then
        return spec.fillUnits[fillUnitIndex]
    end

    return nil
end

function ContractorHarvestService.methods:openPipe(combine)
    if combine == nil then
        return
    end

    if combine.setPipeState ~= nil then
        -- GIANTS Pipe has no STATE_OPEN constant. Standard combine XML uses state 2 as the unfolded unloading state.
        pcall(combine.setPipeState, combine, 2)
        return
    end

    if combine.setPipeUnloadingState ~= nil then
        pcall(combine.setPipeUnloadingState, combine, true)
    end
end

function ContractorHarvestService.methods:updateWaitingCharge(job)
    if job == nil or job.farmId == nil then
        return
    end

    local now = g_time or 0
    local waitStart = job.waitStartTime or now
    local lastCharge = job.lastWaitingChargeTime or waitStart

    if now - waitStart < self.WAITING_GRACE_MS then
        return
    end

    if now - lastCharge < self.WAITING_CHARGE_INTERVAL_MS then
        return
    end

    job.lastWaitingChargeTime = now

    local amount = self.WAITING_CHARGE_PER_MINUTE
    self:chargeFarm(job.farmId, amount, nil, job, "waiting")
    job.waitingCharges = (job.waitingCharges or 0) + amount

    chLog("Charged contractor waiting time: £%d", amount)

    if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(
            FSBaseMission.INGAME_NOTIFICATION_INFO,
            string.format("Contractor waiting time charged: £%d", amount)
        )
    end
end


function ContractorHarvestService.methods:prepareHarvesterForWork(combine, header, job)
    if combine == nil then
        return
    end

    if job == nil or job.combine ~= combine or job.header ~= header then return end

    if job ~= nil then
        if combine.setOwnerFarmId ~= nil then
            pcall(combine.setOwnerFarmId, combine, job.farmId, true)
        end

        if header ~= nil and header.setOwnerFarmId ~= nil then
            pcall(header.setOwnerFarmId, header, job.farmId, true)
        end
    end

    if combine.setFoldState ~= nil then
        pcall(combine.setFoldState, combine, 1, true)
    end

    if header ~= nil and header.setFoldState ~= nil then
        pcall(header.setFoldState, header, 1, true)
    end

    if combine.getAttachedImplements ~= nil and combine.setJointMoveDown ~= nil then
        for _, impl in ipairs(combine:getAttachedImplements() or {}) do
            if impl ~= nil and impl.jointDescIndex ~= nil then
                pcall(combine.setJointMoveDown, combine, impl.jointDescIndex, true, false)
            end
        end
    end

    if combine.setIsTurnedOn ~= nil then
        pcall(combine.setIsTurnedOn, combine, true, true)
    end

    if header ~= nil and header.setIsTurnedOn ~= nil then
        pcall(header.setIsTurnedOn, header, true, true)
    end

    if combine.aiImplementStartLine ~= nil then
        pcall(combine.aiImplementStartLine, combine)
    end

    if header ~= nil and header.aiImplementStartLine ~= nil then
        pcall(header.aiImplementStartLine, header)
    end

    chLog("Prepared harvester for work")
end

function ContractorHarvestService.methods:startFieldworkAI(vehicle, field, farmId, operationJob)
    if operationJob == nil or operationJob.combine ~= vehicle or operationJob.field ~= field or operationJob.farmId ~= farmId
        or self:getContractorJobForVehicle(vehicle) ~= operationJob then
        return false, "Contractor operation context does not match vehicle, field or farm"
    end
    if operationJob == nil then return false, "Contractor operation not found for vehicle" end
    if g_currentMission == nil or g_currentMission.aiJobTypeManager == nil or g_currentMission.aiSystem == nil then
        return false, "AI system unavailable"
    end

    if AIJobType == nil or AIJobType.FIELDWORK == nil then
        return false, "AIJobType.FIELDWORK unavailable"
    end

    local job = g_currentMission.aiJobTypeManager:createJob(AIJobType.FIELDWORK)
    if job == nil then
        return false, "Could not create AI job"
    end

    if job.applyCurrentState ~= nil then
        job:applyCurrentState(vehicle, g_currentMission, farmId, true)
    end

    if job.vehicleParameter == nil or job.positionAngleParameter == nil then
        return false, "AI job parameters unavailable"
    end

    job.vehicleParameter:setVehicle(vehicle)

    local x, z = self:getSpawnPositionForField(field)
    if type(x) ~= "number" or type(z) ~= "number" then
        x, _, z = getWorldTranslation(vehicle.rootNode)
    end

    job.positionAngleParameter:setPosition(x, z)

    local dirX, _, dirZ = localDirectionToWorld(vehicle.rootNode, 0, 0, 1)
    job.positionAngleParameter:setAngle(MathUtil.getYRotationFromDirection(dirX, dirZ))
    job:setValues()

    self:disableAIJobCost(job)

    local success, errorMessage = job:validate(farmId)
    if not success then
        return false, errorMessage
    end

    if operationJob ~= nil then
        operationJob.currentAIJob = job
        operationJob.lastAIStopReason = nil
        operationJob.aiStartRequestedAt = g_time or 0
    end
    Logging.info("[ContractorHarvesting] Starting native AI: farmland=%s farm=%s", tostring(self:getFieldLookupIdFromFieldObject(field)), tostring(farmId))
    g_currentMission.aiSystem:startJob(job, farmId)
    self:disableAIJobCost(job)

    if operationJob ~= nil then
        operationJob.currentAIJob = job
        if not operationJob.reportedAIWageSuppressed then
            operationJob.reportedAIWageSuppressed = true
            chLog("Suppressed vanilla GIANTS AI wage for contractor fieldwork job")
        end
    end

    return true
end

function ContractorHarvestService.methods:getCombineCropFillUnitIndex(vehicle)
    if vehicle == nil then
        return nil
    end

    if vehicle.spec_combine ~= nil and vehicle.spec_combine.fillUnitIndex ~= nil then
        return vehicle.spec_combine.fillUnitIndex
    end

    if vehicle.getFillUnitCapacity ~= nil then
        local okCap, cap = pcall(vehicle.getFillUnitCapacity, vehicle, 1)
        if okCap and type(cap) == "number" and cap > 0 then
            return 1
        end
    end

    return nil
end

function ContractorHarvestService.methods:getCombineCropFillLevel(vehicle)
    if vehicle == nil or vehicle.getFillUnitFillLevel == nil then
        return 0
    end

    local fillUnitIndex = self:getCombineCropFillUnitIndex(vehicle)
    if fillUnitIndex == nil then
        return 0
    end

    local okLevel, level = pcall(vehicle.getFillUnitFillLevel, vehicle, fillUnitIndex)
    if okLevel and type(level) == "number" then
        return level
    end

    return 0
end

function ContractorHarvestService.methods:isCombineEmpty(vehicle)
    if vehicle == nil or vehicle.getFillUnitFillLevel == nil then
        return false
    end

    local fillUnitIndex = self:getCombineCropFillUnitIndex(vehicle)
    if fillUnitIndex == nil then
        chLog("Could not determine combine crop fill unit; keeping contractor until fill level is available")
        return false
    end

    local okLevel, level = pcall(vehicle.getFillUnitFillLevel, vehicle, fillUnitIndex)
    if okLevel and type(level) == "number" then
        return level <= 1
    end

    return false
end

function ContractorHarvestService.methods:isCombineProbablyFull(vehicle)
    if vehicle == nil or vehicle.getFillUnitFillLevel == nil or vehicle.getFillUnitCapacity == nil then
        return false
    end

    local fillUnitIndex = self:getCombineCropFillUnitIndex(vehicle)
    if fillUnitIndex == nil then
        return false
    end

    local okLevel, level = pcall(vehicle.getFillUnitFillLevel, vehicle, fillUnitIndex)
    local okCap, cap = pcall(vehicle.getFillUnitCapacity, vehicle, fillUnitIndex)

    if okLevel and okCap and type(level) == "number" and type(cap) == "number" and cap > 0 then
        return level >= cap * 0.995
    end

    return false
end

-- Direct aliases preserve the manager API and later module overrides.
for name, method in pairs(ContractorHarvestService.methods) do
    ContractorHarvesting[name] = method
end

-- Defaults are resolved only at compatibility entry points, never inside the
-- service. Vehicle-based calls resolve their owning operation, not activeJob.
function ContractorHarvesting:enterUnloadWait(state, job)
    return ContractorHarvestService.methods.enterUnloadWait(self, state, job or self.activeJob)
end
function ContractorHarvesting:updateUnloadWait(dt, mode, job)
    return ContractorHarvestService.methods.updateUnloadWait(self, dt, mode, job or self.activeJob)
end
function ContractorHarvesting:prepareHarvesterForWork(combine, header, job)
    return ContractorHarvestService.methods.prepareHarvesterForWork(self, combine, header, job or self:getContractorJobForVehicle(combine))
end
function ContractorHarvesting:startFieldworkAI(vehicle, field, farmId, job)
    return ContractorHarvestService.methods.startFieldworkAI(self, vehicle, field, farmId, job or self:getContractorJobForVehicle(vehicle))
end
