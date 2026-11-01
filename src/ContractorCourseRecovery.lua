-- GIANTS retains reconstructionData when stopping a worker. Restarting alone
-- therefore reuses a saved course that can still be stuck in preparation.
function ContractorHarvesting:updateSavedCourseRecovery(job, now)
    if job == nil or not job.recoveredFromSave then return end
    if job.state ~= "RUNNING" or job.combine == nil or job.nativeHeadlandHold or job.unloadManeuver ~= nil then
        job.savedCourseStallSince = nil
        job.savedCourseStallStrategy = nil
        return
    end
    if job.savedCourseRebuildAttempted then return end
    local vehicle = job.combine
    local worker = vehicle.spec_aiFieldWorker
    local stalled
    for _, strategy in ipairs(worker ~= nil and worker.driveStrategies or {}) do
        if strategy.fieldDetectionInProgress == true and strategy.reconstructionData ~= nil
            and strategy.reconstructionData.aiFieldCourseReconstructionData ~= nil then
            stalled = strategy
            break
        end
    end
    if stalled == nil then
        job.savedCourseStallSince = nil
        job.savedCourseStallStrategy = nil
        return
    end
    if job.savedCourseStallStrategy ~= stalled then
        job.savedCourseStallStrategy = stalled
        job.savedCourseStallSince = now
        return
    end
    if now-(job.savedCourseStallSince or now) < 30000 then return end
    job.savedCourseRebuildAttempted = true
    -- Stop first: stopFieldWorker writes reconstructionData back from its
    -- strategies. Clear only the course entry after that write has finished.
    self:stopRecoveredFieldwork(job)
    if vehicle.getIsAIActive ~= nil and vehicle:getIsAIActive() then
        self:pauseContractorJob(job, "Unable to stop the saved fieldwork route for recovery")
        return
    end
    local fresh = {}
    for key, value in pairs(worker.reconstructionData or {}) do
        if key ~= "aiFieldCourseReconstructionData" then fresh[key] = value end
    end
    worker.reconstructionData = fresh
    job.savedCourseStallStrategy = nil
    job.savedCourseStallSince = nil
    Logging.info("[ContractorHarvesting] Saved fieldwork route stuck for 30 seconds; requesting a fresh GIANTS route for farmland %s", tostring(job.fieldIdOrIndex))
    local ok, reason = self:restartFieldwork(job, "after stalled saved route")
    if not ok then self:pauseContractorJob(job, reason or "Unable to generate a fresh fieldwork route") end
end

local update = ContractorHarvesting.update
function ContractorHarvesting:update(dt)
    update(self, dt)
    self:updateSavedCourseRecovery(self.activeJob, g_time or 0)
end
