-- Recovery retires the saved native AI before restoring an unload wait. That
-- stopped driver must not bill waiting time, and its order must remain usable.
local modes = {WAITING_UNLOAD_CONTINUE="continue", WAITING_UNLOAD_PRE_FINISH="preFinish",
    WAITING_UNLOAD_FINISH="finish"}
local adopt = ContractorHarvesting.updateRestoredActiveContractorAdoption
function ContractorHarvesting:updateRestoredActiveContractorAdoption(dt)
    local saved = self.restoredActiveContractor or (self.deferredRecoveryOperations or {})[1]
    adopt(self, dt)
    local job = self.activeJob
    if saved ~= nil and job ~= nil and job.workOrderId == saved.workOrderId then
        local wait = saved.recoveredUnloadWait or saved.savedState
        if modes[wait] ~= nil and (modes[job.state] ~= nil or job.state == "PAUSED") then
            job.recoveredUnloadWait = wait
            job.waitStartTime = nil
            job.lastWaitingChargeTime = nil
            local action = job.state == "PAUSED" and "Empty the combine, then choose Retry paused contractor."
                or "Empty the combine to continue, or use Pause contractor to take control."
            self:showContractorUiMessage(string.format("Field %s: saved unloading wait restored. Waiting charges are suspended. %s", tostring(job.fieldName), action))
        end
    end
end

local retryCommand = ContractorHarvesting.consoleCommandRetryWorkOrder
function ContractorHarvesting:consoleCommandRetryWorkOrder(id)
    local owner = self.workerOwner == nil and self:getWorkerForWorkOrder(id) or self
    local job = owner.activeJob
    local result = retryCommand(self, id)
    if job ~= nil and job.workOrderId == tonumber(id) and job.recoveredUnloadWait == "WAITING_UNLOAD_FINISH"
        and owner.activeJob == nil then return "Final unloading complete; contractor job ended." end
    return result
end

local charge = ContractorHarvesting.updateWaitingCharge
function ContractorHarvesting:updateWaitingCharge(job)
    if job ~= nil and job.recoveredUnloadWait ~= nil then return end
    return charge(self, job)
end

local updateWait = ContractorHarvesting.updateUnloadWait
function ContractorHarvesting:updateUnloadWait(dt, mode, job)
    job = job or self.activeJob
    local result = updateWait(self, dt, mode, job)
    if job ~= nil and job.state == "RUNNING" then job.recoveredUnloadWait = nil end
    return result
end

local pause = ContractorHarvesting.pauseWorkOrderForRecovery
function ContractorHarvesting:pauseWorkOrderForRecovery(id)
    local owner = self.workerOwner == nil and self:getWorkerForWorkOrder(id) or self
    local order = owner:getWorkOrderForCommand(id)
    local job = owner.activeJob
    if order ~= nil and job ~= nil and order.operations[1].record == job
        and job.recoveredUnloadWait ~= nil and modes[job.state] ~= nil then
        owner:stopRecoveredFieldwork(job)
        if job.combine ~= nil and job.combine.getIsAIActive ~= nil and job.combine:getIsAIActive() then
            return "The native worker has not stopped; pause was not completed."
        end
        owner:pauseContractorJob(job, "Saved unloading wait paused by player. Empty the combine, then retry.")
        owner:refreshWorkOrders()
        return "Contractor paused. Empty the combine, then choose Retry paused contractor. Waiting charges are suspended."
    end
    return pause(self, id)
end

local retry = ContractorHarvesting.retryPausedContractor
function ContractorHarvesting:retryPausedContractor()
    local job = self.activeJob
    local mode = job ~= nil and modes[job.recoveredUnloadWait] or nil
    if job == nil or job.state ~= "PAUSED" or mode == nil then return retry(self) end
    if not self:canHireOnField(self:getFieldByIdOrIndex(job.fieldIdOrIndex), job.farmId) then
        self:showContractorUiMessage("Cannot retry: this farm no longer has access to the booked field."); return
    end
    if not self:isCombineEmpty(job.combine) then
        self:showContractorUiMessage("Empty this combine before retrying. Waiting charges remain suspended."); return
    end
    job.state = job.recoveredUnloadWait
    self:updateUnloadWait(0, mode, job)
    if self.activeJob == job and job.state ~= "RUNNING" then
        self:pauseContractorJob(job, "Unable to resume saved unloading wait. Retry when the fieldwork route is available.")
    elseif self.activeJob == job then job.pausedReason = nil end
end
