-- Two isolated harvest runtimes. The primary manager remains the only booking,
-- settings and booking owner. Never temporarily replace its activeJob.
local root = ContractorHarvesting
root.MAX_ACTIVE_CONTRACTORS = 2
local shared = {nextWorkOrderId=true, nextBookingId=true, markedContractorVehicles=true,
    unloadAtPercent=true, PREVENTIVE_UNLOAD_FILL_RATIO=true}

function root:createParallelWorker()
    local worker = {workerOwner=self, queuedBookings={}, deferredRecoveryOperations={},
        supportHireRecords={}, pendingSupportHires={}, workOrders={}, operations={},
        operationByVehicle={}, operationByAIJob={}, equipmentReservations={},
        silentPersistenceLoad=true, refreshHireSpawnMarker=function() end,
        -- Settings belong to the primary save. Decoding a worker payload must
        -- not install a private copy of the old threshold or reset the global one.
        setUnloadAtPercent=function() end}
    return setmetatable(worker, {
        __index=function(_, name)
            local value = self[name]
            -- Everything else is private, including nil state. In particular a
            -- completed second worker must never inherit the first worker's job.
            if shared[name] or name == "customHireSpawn" or type(value) == "function"
                or name:match("^[A-Z][A-Z_0-9]*$") then return value end
            return nil
        end,
        __newindex=function(target, name, value)
            if name == "nextWorkOrderId" or name == "nextBookingId" then
                self[name] = math.max(self[name] or 1, value or 1)
            elseif name == "customHireSpawn" then return -- only the primary settings own this value
            elseif shared[name] then self[name] = value
            else rawset(target, name, value) end
        end
    })
end

local function occupied(worker)
    return worker ~= nil and (worker.activeJob ~= nil or worker.restoredActiveContractor ~= nil
        or worker.activeBooking ~= nil)
end

function root:getHasActiveContractors()
    return self.activeJob ~= nil or (self == root and self.parallelWorker ~= nil and self.parallelWorker.activeJob ~= nil)
end

function root:isParallelHarvest(record)
    local service = self:getOperationService(record)
    return record ~= nil and record.fieldIdOrIndex ~= nil and service ~= nil and service.id == "HARVEST" 
end

function root:isParallelFieldwork(record)
    local service=self:getOperationService(record)
    return record~=nil and record.fieldIdOrIndex~=nil and service~=nil
        and (service.id=='HARVEST' or service.id=='CULTIVATION' or service.id=='PLOUGHING' or service.id=='SOWING' or service.id=='FERTILISING'
            or service.id=='LIMING' or service.id=='MOWING' or service.id=='WINDROWING' or service.id=='BALING')
end

function root:getWorkerForSubject(subject)
    local worker = self.parallelWorker
    local job = worker ~= nil and worker.activeJob or nil
    if job ~= nil and subject ~= nil and (subject == job or subject == job.combine
        or subject == job.header or subject == job.currentAIJob
        or (type(subject) == "table" and subject.job == job)) then return worker end
    return self
end

-- Engine callbacks name their vehicle/job but target the global mod listener.
-- Route only these explicit operation methods; bookings/support remain global.
for _, name in ipairs({"getContractorJobForVehicle", "getContractorJobForAIJob",
    "onContractorAIStopped", "onVehicleLoaded", "isCurrentOperationLoad",
    "requestPreventiveUnload", "getCurrentPipeCropSamples", "getUnloadManeuverDriveData",
    "enterUnloadWait", "updateUnloadWait", "pauseContractorJob", "restartFieldwork",
    "stopContractorAIJob", "stopRecoveredFieldwork", "prepareHarvesterForWork",
    "startFieldworkAI", "tryAttachHeaderAndStartAI", "finishJob", "cleanupActiveJob"}) do
    local original = assert(root[name], name)
    root[name] = function(self, ...)
        local owner = self
        if self == root then
            for index=1,select("#", ...) do
                owner = self:getWorkerForSubject(select(index, ...))
                if owner ~= self then break end
            end
        end
        return original(owner, ...)
    end
end

function root:getContractorJobForCourse(course)
    if course == nil then return nil end
    for _, owner in ipairs({self, self == root and self.parallelWorker or nil}) do
        local job = owner.activeJob
        local worker = job ~= nil and job.combine ~= nil and job.combine.spec_aiFieldWorker or nil
        for _, strategy in ipairs(worker ~= nil and worker.driveStrategies or {}) do
            if strategy.aiFieldCourse == course then return job end
        end
    end
    return nil
end

local refresh = root.refreshWorkOrders
function root:refreshWorkOrders()
    refresh(self)
    if self == root and self.parallelWorker ~= nil then
        refresh(self.parallelWorker)
        for _, name in ipairs({"workOrders", "operations", "operationByVehicle", "operationByAIJob", "equipmentReservations"}) do
            for id, value in pairs(self.parallelWorker[name]) do self[name][id] = value end
        end
    end
end

local hasBooking = root.hasBookingForField
function root:hasBookingForField(id)
    return hasBooking(self, id) or (self == root and self.parallelWorker ~= nil and hasBooking(self.parallelWorker, id)) or false
end

local canDispatch = root.canDispatchWithCurrentSupport
function root:canDispatchWithCurrentSupport(booking)
    if self == root and occupied(self.parallelWorker) then
        if self.parallelWorker.restoredActiveContractor ~= nil or not self:isParallelFieldwork(booking) then return false end
    end
    return canDispatch(self, booking)
end

local start = root.startContractorFromBooking
function root:startContractorFromBooking(booking)
    if self == root and occupied(self.parallelWorker) and not self:canDispatchWithCurrentSupport(booking) then return false end
    if self.workerOwner ~= nil and (not self:isParallelFieldwork(booking)
        or self.workerOwner.persistenceRecoveryError ~= nil) then return false end
    return start(self, booking)
end

local updateBooking = root.updateActiveBooking
function root:updateActiveBooking(dt)
    updateBooking(self, dt)
    if self ~= root or self.persistenceRecoveryError ~= nil or occupied(self.parallelWorker)
        or self.activeJob == nil or not self:isParallelFieldwork(self.activeJob)
        or self.restoredActiveContractor ~= nil or self.restoredReturningEquipment ~= nil
        or #(self.deferredRecoveryOperations or {}) > 0 then
        if self == root then self._dispatchSecondaryGate = occupied(self.parallelWorker) and "SECONDARY_OCCUPIED"
            or ((self.persistenceRecoveryError ~= nil or self.restoredActiveContractor ~= nil or self.restoredReturningEquipment ~= nil
                or #(self.deferredRecoveryOperations or {}) > 0) and "RECOVERY_PENDING"
            or (self.activeJob == nil and "PRIMARY_NOT_WORKING" or "PRIMARY_SERVICE_NOT_PARALLEL")) end
        return
    end
    self._dispatchSecondaryGate = "NO_ELIGIBLE_CANDIDATE"
    -- Only due bookings occupy the second runtime. Future orders stay visible
    -- in the one shared queue and retain their existing cancellation behaviour.
    for index, booking in ipairs(self.queuedBookings) do
        if (booking.remainingDelayMs or 0) <= 0 and self:isParallelFieldwork(booking)
            and self:canHireOnField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex), booking.farmId) then
            local worker = self.parallelWorker or self:createParallelWorker()
            self.parallelWorker = worker
            worker.activeBooking = table.remove(self.queuedBookings, index)
            self._dispatchSecondaryGate = "SELECTED"
            worker:updateActiveBooking(dt)
            -- Keep an arriving booking with its private runtime while support loads.
            self:refreshWorkOrders()
            break
        end
    end
end

local update = root.update
function root:update(dt)
    update(self, dt)
    local worker = self.parallelWorker
    if worker == nil or self.persistenceRecoveryError ~= nil then return end
    worker:updateManualAttachConnections(dt)
    worker:updateRestoredActiveContractorAdoption(dt)
    worker:updateReturningEquipmentAdoption()
    worker:updateSupportEquipmentAdoption(dt)
    worker:updateSupportReturnTimer(dt)
    worker:updateActiveBooking(dt)
    worker:updateOperationService(worker.activeJob, dt)
    worker:updateSavedCourseRecovery(worker.activeJob, g_time or 0)
end

-- Work-order IDs are the authority for management actions, including dialogs
-- opened before one worker finishes. No fallback from a stale ID to another job.
function root:getWorkerForWorkOrder(id)
    local worker = self.parallelWorker
    if worker ~= nil then
        for _, record in pairs({worker.activeJob, worker.restoredActiveContractor, worker.activeBooking}) do
            if record.workOrderId == tonumber(id) then return worker end
        end
    end
    return self
end
for _, name in ipairs({"consoleCommandCancelWorkOrder", "consoleCommandRetryWorkOrder",
    "consoleCommandEndWorkOrder", "pauseWorkOrderForRecovery"}) do
    local original = root[name]
    root[name] = function(self, id)
        return original(self == root and self:getWorkerForWorkOrder(id) or self, id)
    end
end

local pendingUI = root.showPendingBookingManagementUi
function root:showPendingBookingManagementUi()
    return pendingUI(self.workerOwner or self)
end

local activeUI = root.showActiveContractManagementUi
local labels = {RUNNING="Harvesting", PAUSED="Paused", SPAWNING="Arriving", LOADED="Preparing",
    PREPARING="Preparing", WAITING_UNLOAD_CONTINUE="Waiting to unload",
    WAITING_UNLOAD_PRE_FINISH="Waiting to unload", WAITING_UNLOAD_FINISH="Final unloading"}
function root:showActiveContractManagementUi()
    if self ~= root or not occupied(self.parallelWorker) then return activeUI(self) end
    local choices, ids = {}, {}
    for _, owner in ipairs({self, self.parallelWorker}) do
        local job = owner.activeJob
        if job ~= nil then
            self:ensureWorkOrderIdentity(job)
            table.insert(ids, job.workOrderId)
            table.insert(choices, string.format("#%s - %s (%s)", tostring(job.workOrderId), tostring(job.fieldName), labels[job.state] or "Working"))
        end
    end
    table.insert(choices, "Bookings / book another field")
    OptionDialog.show(function(index)
        if index == #choices then self:showPendingBookingManagementUi()
        elseif index ~= nil and ids[index] ~= nil then
            local owner = self:getWorkerForWorkOrder(ids[index])
            if owner.activeJob ~= nil and owner.activeJob.workOrderId == ids[index] then activeUI(owner) end
        end
    end, "Contractor workers", "Select the field to manage. Two fieldwork crews can work together, each with its own equipment.", choices)
end

local openUI = root.openContractorOptionUi
function root:openContractorOptionUi(fieldArg)
    if self == root and self.persistenceRecoveryError == nil and self.parallelWorker ~= nil
        and OptionDialog ~= nil and OptionDialog.show ~= nil then
        local worker = self.parallelWorker
        local record = worker.activeJob or worker.restoredActiveContractor
        if record ~= nil and fieldArg ~= nil
            and self:getFieldByIdOrIndex(tonumber(fieldArg)) == self:getFieldByIdOrIndex(record.fieldIdOrIndex) then
            if worker.activeJob ~= nil then activeUI(worker)
            else self:showContractorUiMessage("Contractor recovery: " .. tostring(record.recoveryReason or "waiting for saved equipment")) end
            return "Contractor management menu opened."
        elseif fieldArg == nil and self:getHasActiveContractors() then
            self:showActiveContractManagementUi()
            return "Contractor management menu opened."
        end
    end
    return openUI(self, fieldArg)
end

local deleteMap = root.deleteMap
function root:deleteMap()
    if self.parallelWorker ~= nil then
        self.parallelWorker:cleanupActiveJob(false)
        self.parallelWorker:cleanupSupportEquipment(false)
    end
    self.parallelWorker = nil
    return deleteMap(self)
end
