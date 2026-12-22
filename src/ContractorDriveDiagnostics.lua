-- Temporary, contractor-only observations. Never call drive strategies twice
-- or modify their returned commands, course, collision or implement state.
local unpackValues = unpack or table.unpack
local function capture(...)
    return {n=select("#", ...), ...}
end
local function read(vehicle, name)
    if vehicle == nil or type(vehicle[name]) ~= "function" then return "unavailable" end
    local ok, value = pcall(vehicle[name], vehicle)
    return ok and tostring(value) or "error"
end
local function observe(strategy)
    if strategy.chDriveObservation ~= nil or type(strategy.getDriveData) ~= "function" then return end
    local original = strategy.getDriveData
    local sample = {}
    strategy.chDriveObservation = sample
    strategy.getDriveData = function(self, ...)
        local values = capture(original(self, ...))
        sample.at = g_time or 0
        sample.values = values
        return unpackValues(values, 1, values.n)
    end
end

function ContractorHarvesting:logContractorDriveState(job, now)
    local vehicle = job.combine
    local worker = vehicle.spec_aiFieldWorker or {}
    local params = worker.aiDriveParams or {}
    local pipe = vehicle.spec_pipe or {}
    local motor = vehicle.spec_motorized or {}
    local x, z = "unavailable", "unavailable"
    if vehicle.rootNode ~= nil and getWorldTranslation ~= nil then
        local px, _, pz = getWorldTranslation(vehicle.rootNode)
        x, z = tostring(px), tostring(pz)
    end
    Logging.info(("[ContractorHarvesting][DriveDiag] order=%s state=%s pos=%s,%s actualKmh=%s aiActive=%s nativeRunning=%s workerActive=%s blocked=%s "
        .. "valid=%s maxSpeed=%s target=%s,%s forward=%s motor=%s headerOn=%s combineOn=%s pipe=%s/%s hold=%s manoeuvre=%s fruit=%s"),
        tostring(job.operationId), tostring(job.state), x, z,
        tostring(type(vehicle.lastSpeedReal)=="number" and vehicle.lastSpeedReal*3600 or nil),
        read(vehicle,"getIsAIActive"), tostring(job.currentAIJob ~= nil and job.currentAIJob.isRunning),
        tostring(worker.isActive), tostring(worker.isBlocked), tostring(params.valid), tostring(params.maxSpeed),
        tostring(params.tX), tostring(params.tZ), tostring(params.moveForwards), tostring(motor.isMotorStarted),
        read(job.header,"getIsTurnedOn"), read(vehicle,"getIsTurnedOn"), tostring(pipe.currentState), tostring(pipe.targetState),
        tostring(job.nativeHeadlandHold), tostring(job.unloadManeuver ~= nil), tostring(job.fruitTypeIndex))
    for index, strategy in ipairs(worker.driveStrategies or {}) do
        local sample = strategy.chDriveObservation or {}
        local values = sample.values or {}
        local kind = strategy.combines ~= nil and "combine" or (strategy.fieldCourseSettings ~= nil and "fieldCourse" or "other")
        Logging.info(("[ContractorHarvesting][DriveDiag] strategy=%d kind=%s sampleAgeMs=%s target=%s,%s forward=%s speed=%s distance=%s detecting=%s "
            .. "hasCourse=%s savedCourse=%s blocked=%s staticCollision=%s collisionDistance=%s canContinue=%s fieldNotOwned=%s"),
            index, kind, tostring(sample.at ~= nil and now-sample.at or nil), tostring(values[1]), tostring(values[2]),
            tostring(values[3]), tostring(values[4]), tostring(values[5]), tostring(strategy.fieldDetectionInProgress),
            tostring(strategy.aiFieldCourse ~= nil), tostring(strategy.reconstructionData ~= nil and strategy.reconstructionData.aiFieldCourseReconstructionData ~= nil),
            tostring(strategy.isBlocked), tostring(strategy.hasStaticCollision), tostring(strategy.collisionDistance),
            tostring(strategy.lastContinueWorkState), tostring(strategy.fieldNotOwned))
    end
end

local update = ContractorHarvesting.update
function ContractorHarvesting:update(dt)
    update(self, dt)
    local job = self.activeJob
    if job == nil or job.combine == nil then return end
    local worker = job.combine.spec_aiFieldWorker
    for _, strategy in ipairs(worker ~= nil and worker.driveStrategies or {}) do observe(strategy) end
    local now = g_time or 0
    if now-(job.chLastDriveDiagnosticAt or -5000) < 5000 then return end
    job.chLastDriveDiagnosticAt = now
    local ok, err = pcall(self.logContractorDriveState, self, job, now)
    if not ok then Logging.warning("[ContractorHarvesting][DriveDiag] Observation unavailable: %s", tostring(err)) end
end
