-- Observations only: no eligibility, reservation, recovery or money mutations.
local root = ContractorHarvesting
local labels = {
    RECOVERY_PENDING="Recovering saved operations/equipment",
    FIELD_ACCESS="Field access unavailable", SUPPORT_CLAIM="Hired equipment unavailable",
    SUPPORT_ADOPTION_PENDING="Recovering saved support equipment",
    SUPPORT_LOADING="Support vehicles loading", SUPPORT_LOAD_FAILED="Support vehicle load failed",
    DELIVERY_AREA_BLOCKED="Hire delivery area blocked", WAITING_APPOINTMENT="Waiting for requested appointment",
    READY="Due; attempting dispatch", SELECTED="Assigned to crew", START_REJECTED="Dispatcher rejected start",
    SUPPORT_DELIVERY_FAILED="Support delivery failed", START_FAILED="Start failed; booking left dispatch",
    DISPATCH_CONSTRAINT="Current dispatch constraints prevent this booking",
    QUEUED="Queued; see observed crew gates", NO_ELIGIBLE_CANDIDATE="No candidate selected",
    JOB_OCCUPIED="Crew has an active job", PRIMARY_NOT_WORKING="Secondary selection requires a primary job",
    SECONDARY_OCCUPIED="Secondary crew occupied", PRIMARY_SERVICE_NOT_PARALLEL="Primary service cannot run in parallel",
    NOT_REACHED="Secondary selection was not reached", NOT_OBSERVED="No decision observed yet"
}

function root:recordDispatchGate(code, booking)
    self._dispatchGate = code
    if booking ~= nil then
        local manager = self.workerOwner or self
        booking._dispatchDecision = {code=code, pass=manager._dispatchPass}
        if code == "SUPPORT_LOAD_FAILED" or code == "SUPPORT_DELIVERY_FAILED" or code == "START_FAILED" then
            manager._dispatchTerminal = manager._dispatchTerminal or {}
            manager._dispatchTerminal[booking] = {code=code, crew=self.workerOwner ~= nil and 2 or 1}
        end
    end
end

local dispatch = root.updateActiveBooking
function root:updateActiveBooking(dt)
    if self == root then
        self._dispatchPass = (self._dispatchPass or 0) + 1
        self._dispatchSecondaryGate = "NOT_REACHED"
        if self.parallelWorker ~= nil then self.parallelWorker._dispatchGate = "NOT_OBSERVED" end
    end
    self._dispatchGate = "NOT_OBSERVED"
    return dispatch(self, dt)
end

local function trace(record)
    if record._dispatchTrace == nil then
        record._dispatchTrace = {bookingId=record.bookingId, appointmentAt=record.appointmentAt}
    end
    return record._dispatchTrace
end

local start = root.startContractorFromBooking
function root:startContractorFromBooking(booking)
    local identity = booking ~= nil and trace(booking) or nil
    local result = start(self, booking)
    if not result and booking ~= nil and self.activeBooking ~= booking and self.activeJob == nil then
        self:recordDispatchGate("START_FAILED", booking)
    end
    if self.activeJob ~= nil and identity ~= nil and self.activeJob.workOrderId == booking.workOrderId then
        self.activeJob._dispatchTrace = identity
    end
    return result
end

local function slot(owner)
    if owner == nil then return "idle" end
    if owner.activeJob ~= nil then return tostring(owner.activeJob.state or "job") end
    if owner.restoredActiveContractor ~= nil or owner.restoredReturningEquipment ~= nil then return "recovering" end
    return owner.activeBooking ~= nil and "booking" or "idle"
end

local function emit(manager, entry, terminal)
    local now = g_time or 0
    local key = entry.phase .. ":" .. entry.code .. ":" .. entry.primary .. ":" .. entry.secondary .. ":" .. tostring(entry.due)
    local changed = key ~= entry.loggedKey
    if terminal or entry.lastLog == nil or
        (changed and now-entry.lastLog >= 5000) or (not changed and entry.due and now-entry.lastLog >= 60000) then
        Logging.info(("[ContractorHarvesting][Dispatch] booking=%s order=%s field=%s farm=%s crew=%s service=%s phase=%s reason=%s scheduled=%s "
            .. "gameNow=%s overdueMs=%s primaryGate=%s secondaryGate=%s slots=%s/%s"),
            tostring(entry.bookingId or "-"), tostring(entry.order or "-"), tostring(entry.field or "-"),
            tostring(entry.farm or "-"), tostring(entry.crew), entry.service, entry.phase, entry.code,
            tostring(entry.appointmentAt or "-"), tostring(entry.clock or "-"), tostring(entry.overdue or "-"),
            entry.primary, entry.secondary, slot(manager), slot(manager.parallelWorker))
        entry.lastLog, entry.loggedKey = now, key
    end
end

function root:updateDispatchDiagnostics()
    local entries = self._dispatchEntries or {}
    self._dispatchEntries = entries
    local seen = {}
    local clock = self:getAppointmentClock()
    local function observe(owner, record, phase, crew, overrideCode)
        if record == nil then return end
        local identity = trace(record)
        local key = record.workOrderId ~= nil and ("order:"..record.workOrderId) or identity
        local entry = entries[key] or {}
        entries[key], seen[key] = entry, true
        local decision = record._dispatchDecision
        local code = decision ~= nil and decision.pass == self._dispatchPass and decision.code or "QUEUED"
        code = overrideCode or code
        if phase == "JOB" then code = tostring(record.state or "UNKNOWN") end
        if phase == "RECOVERING" then code = "RECOVERY_PENDING" end
        entry.bookingId, entry.order = identity.bookingId, record.workOrderId
        entry.field, entry.farm, entry.crew = record.fieldIdOrIndex, record.farmId, crew
        local service = owner:getOperationService(record)
        entry.service = service ~= nil and tostring(service.id) or "UNKNOWN"
        entry.phase, entry.code = phase, code
        entry.appointmentAt, entry.clock = identity.appointmentAt, clock
        entry.overdue = clock ~= nil and identity.appointmentAt ~= nil and math.max(0,clock-identity.appointmentAt) or nil
        entry.due = identity.appointmentAt ~= nil and clock ~= nil and clock >= identity.appointmentAt
            or identity.appointmentAt == nil and (record.remainingDelayMs or 0) <= 0
        entry.primary = self._dispatchGate or "NOT_OBSERVED"
        entry.secondary = self._dispatchSecondaryGate or "NOT_REACHED"
        if self.parallelWorker ~= nil and self.parallelWorker._dispatchGate ~= "NOT_OBSERVED" then
            entry.secondary = self.parallelWorker._dispatchGate or entry.secondary
        end
        record._dispatchStatusText = string.format("Dispatch: %s [%s]\nObserved crew gates: %s / %s",
            labels[code] or code, code, entry.primary, entry.secondary)
        emit(self, entry, phase == "FAILED")
        return key
    end
    for _, booking in ipairs(self.queuedBookings or {}) do observe(self,booking,"QUEUED","queue") end
    for crew, owner in ipairs({self,self.parallelWorker}) do
        observe(owner,owner.activeBooking,"ASSIGNED",crew)
        observe(owner,owner.activeJob,"JOB",crew)
        observe(owner,owner.restoredActiveContractor,"RECOVERING",crew)
        for _, record in ipairs(owner.deferredRecoveryOperations or {}) do observe(owner,record,"RECOVERING",crew) end
    end
    for record, terminal in pairs(self._dispatchTerminal or {}) do
        local key = observe(self,record,"FAILED",terminal.crew,terminal.code)
        entries[key] = nil
    end
    self._dispatchTerminal = nil
    for key, entry in pairs(entries) do
        if not seen[key] then
            entry.phase, entry.code, entry.clock = "LEFT_DISPATCH", "REMOVED", clock
            emit(self,entry,true)
            entries[key] = nil
        end
    end
end

local update = root.update
function root:update(dt)
    update(self, dt)
    if self == root then self:updateDispatchDiagnostics() end
end

local delete = root.deleteMap
function root:deleteMap()
    delete(self)
    self._dispatchEntries, self._dispatchPass, self._dispatchGate, self._dispatchSecondaryGate, self._dispatchTerminal = nil,nil,nil,nil,nil
end

if ContractorOfficeScreen ~= nil then
    local screen = ContractorOfficeScreen
    local details = screen.renderDetails
    function screen:renderDetails()
        details(self)
        local row = self.selectedRow
        if self.kind ~= "hires" and row ~= nil and row.record ~= nil
            and row.record._dispatchStatusText ~= nil and self.manager ~= nil
            and self.manager.persistenceRecoveryError == nil then
            self.detailText:setText(self.detailText:getText() .. "\n\n" .. row.record._dispatchStatusText)
        end
    end
end
