-- Foundation stage: one harvest operation per order, one active contractor.
-- Existing booking/job objects remain the lifecycle source of truth. This
-- registry exposes them by stable identity without duplicating harvest state.
ContractorHarvesting.MAX_ACTIVE_CONTRACTORS = 1

local function validId(value)
    return type(value) == "number" and value >= 1 and value < 2147483647
        and value == math.floor(value)
end

function ContractorHarvesting:resetWorkOrders(nextId)
    self.nextWorkOrderId = validId(nextId) and nextId or 1
    self.workOrders = {}
    self.operations = {}
    self.operationByVehicle = {}
    self.operationByAIJob = {}
end

function ContractorHarvesting:ensureWorkOrderIdentity(record, source)
    if record == nil then return end
    if source ~= nil then
        self:ensureWorkOrderIdentity(source)
        record.bookingId = source.bookingId
        record.rffInvoice = source.rffInvoice
        record.workOrderId = source.workOrderId
        record.operationId = source.operationId
    end
    self.nextWorkOrderId = self.nextWorkOrderId or 1
    if not validId(record.workOrderId) then
        record.workOrderId = self.nextWorkOrderId
        self.nextWorkOrderId = self.nextWorkOrderId + 1
    end
    self.nextWorkOrderId = math.max(self.nextWorkOrderId, record.workOrderId + 1)
    -- This stage has exactly one operation per order. Chains come later.
    record.operationId = string.format("%d:1", record.workOrderId)
end

function ContractorHarvesting:saveWorkOrderIdentity(xmlFile, key, record)
    self:ensureWorkOrderIdentity(record)
    xmlFile:setBool(key .. "#rffInvoice", record.rffInvoice == true)
    if record.bookingId then xmlFile:setInt(key .. "#invoiceBookingId", record.bookingId) end
    xmlFile:setInt(key .. "#workOrderId", record.workOrderId)
    xmlFile:setString(key .. "#operationId", record.operationId)
end

function ContractorHarvesting:readWorkOrderIdentity(xmlFile, key, record)
    record.rffInvoice = xmlFile:getBool(key .. "#rffInvoice", false)
    record.bookingId = record.bookingId or xmlFile:getInt(key .. "#invoiceBookingId")
    record.workOrderId = xmlFile:getInt(key .. "#workOrderId")
    record.operationId = xmlFile:getString(key .. "#operationId")
    -- Legacy records acquire IDs together during refresh, after reserving all
    -- IDs already present in the save. Do not allocate while parsing XML.
end

function ContractorHarvesting:refreshWorkOrders()
    local records = {}
    local function add(record, state)
        if record ~= nil then table.insert(records, {record=record, state=state}) end
    end
    add(self.activeJob, self.activeJob ~= nil and self.activeJob.state or nil)
    if self.activeJob == nil then add(self.restoredActiveContractor, "RESTORING") end
    for _, record in ipairs(self.deferredRecoveryOperations or {}) do add(record, "RESTORING") end
    add(self.activeBooking, "ARRIVING")
    for _, booking in ipairs(self.queuedBookings or {}) do add(booking, "BOOKED") end
    local nextId = self.nextWorkOrderId or 1
    for _, entry in ipairs(records) do
        local id = entry.record.workOrderId
        if validId(id) then nextId = math.max(nextId, id + 1) end
    end
    self:resetWorkOrders(nextId)
    for _, entry in ipairs(records) do
        local record = entry.record
        if validId(record.workOrderId) and self.workOrders[record.workOrderId] ~= nil then
            Logging.warning("[ContractorHarvesting] Duplicate work order ID %s; assigning a separate identity", tostring(record.workOrderId))
            record.workOrderId = nil
        end
        self:ensureWorkOrderIdentity(record)
        local operation = {
            id=record.operationId, workOrderId=record.workOrderId,
            serviceType=(record.harvesterPackageId == "forage" or record.serviceType == "forage") and "FORAGE" or "HARVEST",
            state=entry.state, record=record
        }
        self.operations[operation.id] = operation
        self.workOrders[record.workOrderId] = {
            id=record.workOrderId, farmId=record.farmId,
            -- The existing field lookup is a GIANTS farmland ID in this mod.
            -- Keep that meaning explicit instead of inventing a field index.
            farmlandId=record.fieldIdOrIndex, fieldName=record.fieldName,
            operations={operation}, state=entry.state
        }
        if record == self.activeJob then
            if record.combine ~= nil then self.operationByVehicle[record.combine] = operation end
            if record.header ~= nil then self.operationByVehicle[record.header] = operation end
            if record.currentAIJob ~= nil then self.operationByAIJob[record.currentAIJob] = operation end
        end
    end
end

function ContractorHarvesting:getContractorJobForVehicle(vehicle)
    if vehicle == nil then return nil end
    -- Single-contractor compatibility stage: unrelated native workers must
    -- pass through without rebuilding the registry every drive-strategy tick.
    local active = self.activeJob
    if active == nil or (active.combine ~= vehicle and active.header ~= vehicle) then return nil end
    local cached = self.operationByVehicle[vehicle]
    if cached ~= nil and cached.record == self.activeJob
        and (cached.record.combine == vehicle or cached.record.header == vehicle) then return cached.record end
    self:refreshWorkOrders()
    local operation = self.operationByVehicle[vehicle]
    return operation ~= nil and operation.record or nil
end

function ContractorHarvesting:getContractorJobForAIJob(aiJob)
    if aiJob == nil then return nil end
    if self.activeJob == nil or self.activeJob.currentAIJob ~= aiJob then return nil end
    local cached = self.operationByAIJob[aiJob]
    if cached ~= nil and cached.record == self.activeJob
        and cached.record.currentAIJob == aiJob then return cached.record end
    self:refreshWorkOrders()
    local operation = self.operationByAIJob[aiJob]
    return operation ~= nil and operation.record or nil
end

function ContractorHarvesting:isCurrentOperationLoad(args)
    if args == nil or args.job == nil then return false end
    self:refreshWorkOrders()
    local operation = self.operations[args.operationId]
    return operation ~= nil and operation.record == args.job
        and args.job == self.activeJob
        and args.generation == args.job.executionGeneration
end

function ContractorHarvesting:bindWorkOrderVehicle(job, vehicle)
    if job == nil or vehicle == nil then return end
    self:ensureWorkOrderIdentity(job)
    vehicle.ch_contractorWorkOrderId = job.workOrderId
    vehicle.ch_contractorOperationId = job.operationId
end

function ContractorHarvesting:getWorkOrderForCommand(id)
    id = tonumber(id)
    if not validId(id) then return nil end
    self:refreshWorkOrders()
    local order = self.workOrders[id]
    if order == nil or g_currentMission == nil
        or order.farmId ~= g_currentMission:getFarmId() then return nil end
    return order
end

function ContractorHarvesting:consoleCommandListWorkOrders()
    if self.persistenceRecoveryError ~= nil then return self.persistenceRecoveryError end
    self:refreshWorkOrders()
    local ids, rows = {}, {}
    for id, order in pairs(self.workOrders) do
        if g_currentMission ~= nil and order.farmId == g_currentMission:getFarmId() then
            table.insert(ids, id)
        end
    end
    table.sort(ids)
    for _, id in ipairs(ids) do
        local order = self.workOrders[id]
        table.insert(rows, string.format("#%d | %s | %s | %s", id,
            tostring(order.fieldName), order.operations[1].serviceType, tostring(order.state)))
    end
    return #rows > 0 and table.concat(rows, "\n") or "No current work orders."
end

function ContractorHarvesting:consoleCommandCancelWorkOrder(id)
    local order = self:getWorkOrderForCommand(id)
    if order == nil then return "Work order not found for this farm; no action taken." end
    local record = order.operations[1].record
    if record == self.activeJob then return self:consoleCommandCancelContractor() end
    if record == self.restoredActiveContractor then
        return "Work order is restoring equipment; wait for recovery before cancelling."
    end
    if record.bookingId == nil then return "Booking identity unavailable; no action taken." end
    return self:consoleCommandCancelBooking(record.bookingId)
end

function ContractorHarvesting:consoleCommandRetryWorkOrder(id)
    local order = self:getWorkOrderForCommand(id)
    if order == nil or order.operations[1].record ~= self.activeJob then
        return "Active work order not found for this farm; no action taken."
    end
    if self.activeJob.state ~= "PAUSED" then return "This work order is not paused." end
    self:retryPausedContractor()
    return self.activeJob ~= nil and self.activeJob.state == "RUNNING"
        and "Contractor resumed." or "Contractor remains paused; see the displayed reason."
end

function ContractorHarvesting:consoleCommandEndWorkOrder(id)
    local order = self:getWorkOrderForCommand(id)
    if order == nil or order.operations[1].record ~= self.activeJob then
        return "Active work order not found for this farm; no action taken."
    end
    return self:consoleCommandEndContractor()
end

ContractorHarvesting:resetWorkOrders()
