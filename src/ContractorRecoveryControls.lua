function ContractorHarvesting:pauseWorkOrderForRecovery(id)
    local order = self:getWorkOrderForCommand(id)
    local job = self.activeJob
    if order == nil or job == nil or order.operations[1].record ~= job then
        return "Active work order not found for this farm; no action taken."
    end
    if job.state == "PAUSED" then return "Contractor is already paused." end
    if job.state ~= "RUNNING" then
        return "Pause is available while fieldwork is running. Finish the current arrival or unloading stage first."
    end
    self:stopRecoveredFieldwork(job)
    if job.combine ~= nil and job.combine.getIsAIActive ~= nil and job.combine:getIsAIActive() then
        return "The native worker has not stopped. Pause was not completed; no equipment has been removed."
    end
    job.unloadAtHeadlandRequested = nil
    job.savedCourseStallSince = nil
    job.savedCourseStallStrategy = nil
    self:pauseContractorJob(job, "Paused by player")
    self:refreshWorkOrders()
    return "Contractor paused. The work order and equipment are retained. Use Retry paused contractor when ready."
end

-- Observe the native entry generator's result, scoped to our active combine.
-- A false result can leave the native course waiting without its callback.
function ContractorHarvesting:ensureCourseEntryObservation()
    local class = AIFieldCourseInitialSegment
    if class == nil or type(class.generate) ~= "function" or class.chEntryObservationInstalled then return end
    local generate = class.generate
    class.generate = function(segment, ...)
        local function pack(...) return {n=select("#",...),...} end
        local result = pack(generate(segment, ...))
        local job
        if ContractorHarvesting.getContractorJobForCourse ~= nil then
            job = ContractorHarvesting:getContractorJobForCourse(segment.aiFieldCourse)
        else job = ContractorHarvesting.activeJob end
        local worker = job ~= nil and job.combine ~= nil and job.combine.spec_aiFieldWorker or nil
        for _, strategy in ipairs(worker ~= nil and worker.driveStrategies or {}) do
            if strategy.aiFieldCourse ~= nil and strategy.aiFieldCourse == segment.aiFieldCourse then
                segment.chEntryGenerateResult = tostring(result[1])
                Logging.info("[ContractorHarvesting][CourseDiag] Initial entry generate returned %s at %s,%s", tostring(result[1]), tostring(segment.startX), tostring(segment.startZ))
                break
            end
        end
        return (unpack or table.unpack)(result,1,result.n)
    end
    class.chEntryObservationInstalled = true
end

local logState = ContractorHarvesting.logContractorDriveState
function ContractorHarvesting:logContractorDriveState(job, now)
    logState(self, job, now)
    local worker = job.combine.spec_aiFieldWorker or {}
    for _, strategy in ipairs(worker.driveStrategies or {}) do
        local course = strategy.aiFieldCourse
        if course ~= nil then
            local entry = course.initialSegment or {}
            local turn = entry.turnGenerator or {}
            local label = tostring(course.state)
            for name,value in pairs(AIFieldCourseState or {}) do
                if type(value)=="number" and value==course.state then label=name;break end
            end
            Logging.info(("[ContractorHarvesting][CourseDiag] phase=%s initIndex=%s initFrames=%s headlandIndex=%s segments=%s queued=%s entry=%s "
                .. "entryResult=%s turnState=%s start=%s,%s heading=%s callbackPending=%s"),
                label,tostring(course.segmentInitializeIndex),tostring(course.segmentInitializeFrames),tostring(course.headlandTailAvoidanceIndex),
                tostring(course.fieldCourse ~= nil and course.fieldCourse.segments ~= nil and #course.fieldCourse.segments or nil),
                tostring(course.segmentQueue ~= nil and #course.segmentQueue or nil),tostring(course.initialSegment ~= nil),
                tostring(entry.chEntryGenerateResult),tostring(turn.state),tostring(course.startX),tostring(course.startZ),
                tostring(course.startYRot),tostring(course.finalizeCallback ~= nil))
        end
    end
end

local update = ContractorHarvesting.update
function ContractorHarvesting:update(dt)
    self:ensureCourseEntryObservation()
    update(self, dt)
end
