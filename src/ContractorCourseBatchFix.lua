-- The native single-segment/no-turn batch omits its terminal notification.
-- InitialSegment waits for isLast before starting its native entry turn.
function ContractorHarvesting:ensureCourseBatchFix()
    local class = AIFieldCourseSegmentOrderTask
    if class == nil or type(class.onFoundSegment) ~= "function" or class.chBatchFixInstalled then return end
    local onFoundSegment = class.onFoundSegment
    class.onFoundSegment = function(task, segment, direction, isTurn, addStraighting, nextTurn, isLast)
        local course = task.aiFieldCourse
        local entry = course ~= nil and course.initialSegment or nil
        local buffer = task.segmentBuffer
        if isLast == false and segment ~= nil and not isTurn and nextTurn == nil
            and not task.cornerCutOutInProgress and entry ~= nil and task.callbackTarget == entry
            and AIFieldCourseState ~= nil and course.state == AIFieldCourseState.INITIAL_SEGMENT_CREATION
            and buffer ~= nil and #buffer == 1 and buffer[1].adjustedSegment == segment then
            local job
            if ContractorHarvesting.getContractorJobForCourse ~= nil then
                job = ContractorHarvesting:getContractorJobForCourse(course)
            else job = ContractorHarvesting.activeJob end
            local worker = job ~= nil and job.combine ~= nil and job.combine.spec_aiFieldWorker or nil
            for _, strategy in ipairs(worker ~= nil and worker.driveStrategies or {}) do
                if strategy.aiFieldCourse == course then
                    isLast = true
                    Logging.info("[ContractorHarvesting] Completed single-segment initial route batch for operation %s", tostring(job.operationId))
                    break
                end
            end
        end
        return onFoundSegment(task, segment, direction, isTurn, addStraighting, nextTurn, isLast)
    end
    class.chBatchFixInstalled = true
end

local update = ContractorHarvesting.update
function ContractorHarvesting:update(dt)
    self:ensureCourseBatchFix()
    update(self, dt)
end
