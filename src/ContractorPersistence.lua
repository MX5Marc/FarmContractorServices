-- Collection schema 2. Reuse the tested field codecs through isolated views;
-- never swap the live manager's activeJob while serializing another record.
local legacySave = ContractorHarvesting.savePersistenceToXML
local legacyLoad = ContractorHarvesting.loadPersistenceFromXML
ContractorHarvesting.saveLegacyPersistenceToXML = legacySave
ContractorHarvesting.loadLegacyPersistenceFromXML = legacyLoad

local privateState = {
    activeJob=true, activeBooking=true, restoredActiveContractor=true,
    restoredReturningEquipment=true, hiredSupportEquipment=true,
    supportHireRecords=true, supportReturnState=true, customHireSpawn=true, deferredRecoveryOperations=true
}
local function view(owner)
    return setmetatable({queuedBookings={}, nextBookingId=owner.nextBookingId or 1,
        nextWorkOrderId=owner.nextWorkOrderId or 1,
        silentPersistenceLoad=true,
        refreshHireSpawnMarker=function() end}, {__index=function(_, key)
        if privateState[key] then return nil end
        return owner[key]
    end})
end
local function copy(record)
    local result = {}
    for key, value in pairs(record or {}) do result[key] = value end
    return result
end
local function vehicleHire(vehicle)
    return vehicle ~= nil and vehicle.ch_contractorHarvestingHireId or nil
end
local function saveExtra(xml, key, record)
    xml:setString(key .. "#runtimeState", record.savedState or record.state or "RUNNING")
    xml:setString(key .. "#hireId", record.hireId or vehicleHire(record.combine) or "")
    xml:setString(key .. "#recoveryReason", record.recoveryReason or "")
    xml:setBool(key .. "#legacyVehicleMatch", record.legacyVehicleMatch == true)
    xml:setString(key .. "#recoveredUnloadWait", record.recoveredUnloadWait or "")
    local now = g_time or 0
    xml:setFloat(key .. "#waitElapsedMs", record.waitElapsedMs or (record.waitStartTime ~= nil and math.max(0, now-record.waitStartTime) or 0))
    xml:setFloat(key .. "#chargeElapsedMs", record.chargeElapsedMs or (record.lastWaitingChargeTime ~= nil and math.max(0, now-record.lastWaitingChargeTime) or 0))
end
local function loadExtra(xml, key, record)
    local wait = xml:getString(key .. "#recoveredUnloadWait", "")
    if wait == "WAITING_UNLOAD_CONTINUE" or wait == "WAITING_UNLOAD_PRE_FINISH" or wait == "WAITING_UNLOAD_FINISH" then record.recoveredUnloadWait = wait end
    record.savedState = xml:getString(key .. "#runtimeState", "RUNNING")
    record.hireId = xml:getString(key .. "#hireId", "")
    if record.hireId == "" then record.hireId = nil end
    record.recoveryReason = xml:getString(key .. "#recoveryReason", "")
    record.legacyVehicleMatch = xml:getBool(key .. "#legacyVehicleMatch", false)
    record.waitElapsedMs = xml:getFloat(key .. "#waitElapsedMs", 0)
    record.chargeElapsedMs = xml:getFloat(key .. "#chargeElapsedMs", 0)
end

function ContractorHarvesting:savePersistenceToXML(xml, key)
    if xml == nil or key == nil or self.persistenceRecoveryError ~= nil then return false end
    self:refreshWorkOrders()
    xml:setInt(key .. ".workOrders#schemaVersion", 2)
    xml:setString(key .. "#version", self.MOD_VERSION)
    xml:setInt(key .. "#nextWorkOrderId", self.nextWorkOrderId)
    xml:setInt(key .. "#nextBookingId", self.nextBookingId)

    -- Support hire has its own lifetime and may outlive the harvesting order.
    local shared = view(self)
    shared.customHireSpawn = self.customHireSpawn
    shared.supportReturnState = self.supportReturnState
    shared.restoredReturningEquipment = self.restoredReturningEquipment
    shared.hiredSupportEquipment = self.hiredSupportEquipment
    legacySave(shared, xml, key .. ".shared")
    local hire = self.hiredSupportEquipment or self.restoredReturningEquipment
    if hire ~= nil then
        local hireKey = key .. ".shared.returningEquipment"
        xml:setString(hireKey .. "#hireId", hire.hireId or vehicleHire(hire.tractor) or vehicleHire(hire.trailer) or "")
        xml:setBool(hireKey .. "#legacyVehicleMatch", hire.legacyVehicleMatch == true)
        xml:setInt(hireKey .. "#reservedForBookingId", hire.reservedForBookingId or 0)
        xml:setInt(hireKey .. "#currentBookingId", hire.currentBookingId or 0)
    end
    local entries = {}
    local function add(kind, record) if record ~= nil then table.insert(entries, {kind=kind, record=record}) end end
    add("ACTIVE", self.activeJob or self.restoredActiveContractor)
    for _, record in ipairs(self.deferredRecoveryOperations or {}) do add("ACTIVE", record) end
    add("ARRIVING", self.activeBooking)
    for _, record in ipairs(self.queuedBookings) do add("QUEUED", record) end
    xml:setInt(key .. ".workOrders#count", #entries)
    for index, entry in ipairs(entries) do
        local orderKey = string.format("%s.workOrders.order(%d)", key, index-1)
        xml:setString(orderKey .. "#kind", entry.kind)
        local record = entry.record
        local snapshot = view(self)
        if entry.kind == "ACTIVE" then
            local data
            if record == self.activeJob then
                data = self:getActiveJobPersistenceData()
            else
                data = copy(record)
                if record.supportPositions ~= nil then
                    data.supportPositions = {tractor=record.supportPositions.supportTractor, trailer=record.supportPositions.supportTrailer}
                end
            end
            -- Shared hire is authoritative; no duplicated fleet inside an order.
            data.supportPositions = nil
            data.supportAttachment = nil
            snapshot.getActiveJobPersistenceData = function() return data end
            legacySave(snapshot, xml, orderKey .. ".payload")
            saveExtra(xml, orderKey, record)
        else
            snapshot.activeBooking = record
            legacySave(snapshot, xml, orderKey .. ".payload")
        end
    end
    return true
end

function ContractorHarvesting:prepareLegacyRecovery()
    if self.restoredActiveContractor ~= nil then
        self.restoredActiveContractor.legacyVehicleMatch = true
    end
    if self.restoredReturningEquipment ~= nil then self.restoredReturningEquipment.legacyVehicleMatch = true end
    if self.activeBooking ~= nil and self.activeBooking.restoredSupportPositions ~= nil then
        self.activeBooking.legacyVehicleMatch = true
    end
    -- Older active saves stored support positions on the active contractor.
    local active = self.restoredActiveContractor
    if self.restoredReturningEquipment == nil and active ~= nil and active.supportPositions ~= nil then
        self.restoredReturningEquipment = {
            fieldIdOrIndex=active.fieldIdOrIndex, farmId=active.farmId,
            supportPackageId=active.supportPackageId, supportPackage=active.supportPackage,
            restoredSupportPositions=active.supportPositions,
            restoredSupportAttachment=active.supportAttachment, legacyVehicleMatch=true,
            recoveringForActive=true
        }
    end
end

function ContractorHarvesting:loadPersistenceFromXML(xml, key)
    if xml == nil or key == nil then return end
    self.persistenceRecoveryError = nil
    self.deferredRecoveryOperations = {}
    local schema = xml:getInt(key .. ".workOrders#schemaVersion")
    if schema == nil and xml:getInt(key .. ".workOrders#count") == nil then
        legacyLoad(self, xml, key)
        self:prepareLegacyRecovery()
        self:refreshWorkOrders()
        return
    end
    local function reject(message)
        self.persistenceRecoveryError = message
        Logging.error("[ContractorHarvesting] %s; dispatch and contractor save writes suspended", message)
        self:showContractorUiMessage(message .. " Contractor bookings are paused and the existing contractor save is protected.")
    end
    if schema ~= 2 then reject("Unsupported contractor save schema " .. tostring(schema)); return end
    local count = xml:getInt(key .. ".workOrders#count", -1)
    if count < 0 or count > 10000 then reject("Invalid contractor order count"); return end
    local shared = view(self)
    legacyLoad(shared, xml, key .. ".shared")
    local queued, active, arriving, seen = {}, {}, nil, {}
    local nextId = math.max(1, xml:getInt(key .. "#nextWorkOrderId", 1))
    local nextBooking = math.max(1, xml:getInt(key .. "#nextBookingId", 1))
    for index=0,count-1 do
        local orderKey = string.format("%s.workOrders.order(%d)", key, index)
        local kind = xml:getString(orderKey .. "#kind", "")
        local snapshot = view(self)
        local identityKey = orderKey .. ".payload." .. (kind == "ACTIVE" and "activeContractor" or "activeBooking")
        local savedId = xml:getInt(identityKey .. "#workOrderId")
        local savedPackage = self:getHarvesterPackage(xml:getString(identityKey .. "#harvesterPackageId", ""))
        local savedStage = savedPackage ~= nil and savedPackage.grassChainStage or 1
        if type(savedId) ~= "number" or savedId < 1 or savedId ~= math.floor(savedId)
            or xml:getString(identityKey .. "#operationId") ~= string.format("%d:%d", savedId, savedStage) then
            reject("Invalid contractor operation identity"); return
        end
        legacyLoad(snapshot, xml, orderKey .. ".payload")
        local record = kind == "ACTIVE" and snapshot.restoredActiveContractor or snapshot.activeBooking
        if record == nil or (kind ~= "ACTIVE" and kind ~= "ARRIVING" and kind ~= "QUEUED") then
            reject("Incomplete contractor order " .. tostring(index)); return
        end
        local id = record.workOrderId
        if type(id) ~= "number" or id < 1 or seen[id] then reject("Invalid or duplicated contractor order identity"); return end
        seen[id] = true
        nextId = math.max(nextId, id+1)
        nextBooking = math.max(nextBooking, (record.bookingId or 0)+1)
        if kind == "ACTIVE" then
            loadExtra(xml, orderKey, record)
            table.insert(active, record)
        elseif kind == "ARRIVING" then
            if arriving ~= nil then reject("Multiple arriving contractors are not supported in this build"); return end
            arriving = record
        else
            table.insert(queued, record)
        end
    end
    self.activeJob = nil
    self.activeBooking = arriving
    self.queuedBookings = queued
    self.restoredActiveContractor = table.remove(active, 1)
    self.deferredRecoveryOperations = active
    self.hiredSupportEquipment = nil
    self.customHireSpawn = shared.customHireSpawn
    self.supportReturnState = shared.supportReturnState
    self.restoredReturningEquipment = shared.restoredReturningEquipment
    if self.restoredReturningEquipment ~= nil then
        local record = self.restoredReturningEquipment
        local hireKey = key .. ".shared.returningEquipment"
        record.hireId = xml:getString(hireKey .. "#hireId", "")
        if record.hireId == "" then record.hireId = nil end
        record.legacyVehicleMatch = xml:getBool(hireKey .. "#legacyVehicleMatch", false)
        record.reservedForBookingId = xml:getInt(hireKey .. "#reservedForBookingId", 0)
        record.currentBookingId = xml:getInt(hireKey .. "#currentBookingId", 0)
        if record.reservedForBookingId == 0 then record.reservedForBookingId = nil end
        if record.currentBookingId == 0 then record.currentBookingId = nil end
        record.recoveringForActive = self.restoredActiveContractor ~= nil or arriving ~= nil
    end
    self.nextBookingId = nextBooking
    self:resetWorkOrders(nextId)
    self:refreshWorkOrders()
    self:refreshHireSpawnMarker()
    if count > 0 and g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO,
            string.format("Restored %d contractor work orders. Saved equipment will be recovered before dispatch.", count))
    end
end
