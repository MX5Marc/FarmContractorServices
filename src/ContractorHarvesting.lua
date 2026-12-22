--[[
    FS25_ContractorHarvesting
    Author: Derwen Modding
]]

ContractorHarvesting = {}
ContractorHarvesting.MOD_VERSION = "3.0.2.1"
-- Harvest algorithms are unchanged; retain their existing save-state compatibility.
ContractorHarvesting.HARVEST_STATE_VERSION = "2.2.2"
ContractorHarvesting.MOD_DIRECTORY = g_currentModDirectory or ""
ContractorHarvesting.DEBUG = false
ContractorHarvesting.VERBOSE_LOGGING = false


ContractorHarvesting.DIRECT_SPAWN_HOTKEY_ENABLED = true
ContractorHarvesting.directSpawnHotkeyDown = false

ContractorHarvesting.MONEY_TYPE_CONTRACTOR = nil

ContractorHarvesting.HARVESTER_PACKAGES = {
    small = {
        id = "small",
        title = "Small",
        combineXml = "data/vehicles/claas/evion450/evion450.xml",
        headerXml = "data/vehicles/claas/vario620/vario620.xml",
        recommendedMaxHa = 3,
        calloutFee = 1200,
        ratePerHa = 450,
        serviceType = "combine"
    },
    medium = {
        id = "medium",
        title = "Medium",
        combineXml = "data/vehicles/claas/lexion6900/lexion6900.xml",
        headerXml = "data/vehicles/claas/convioFlex1080/convioFlex1080.xml",
        recommendedMinHa = 3,
        recommendedMaxHa = 8,
        calloutFee = 2500,
        ratePerHa = 700,
        serviceType = "combine"
    },
    large = {
        id = "large",
        title = "Large",
        combineXml = "data/vehicles/claas/lexion8900/lexion8900.xml",
        headerXml = "data/vehicles/claas/convioFlex1380/convioFlex1380.xml",
        recommendedMinHa = 8,
        calloutFee = 4500,
        ratePerHa = 950,
        serviceType = "combine"
    },
    forage = {
        id = "forage",
        title = "Forage Harvester",
        combineXml = "data/vehicles/newHolland/fr780/fr780.xml",
        headerXml = "data/vehicles/kemper/plus375/plus375_newHolland.xml",
        calloutFee = 4500,
        ratePerHa = 1150,
        serviceType = "forage"
    }
}

ContractorHarvesting.DEFAULT_HARVESTER_PACKAGE = "small"
ContractorHarvesting.FORAGE_ALLOWED_FRUITS = { maize = true }
ContractorHarvesting.STRAW_SWATH_PER_HA = 200

ContractorHarvesting.SUPPORT_EQUIPMENT_PACKAGES = {
    none = {
        id = "none",
        title = "None - use own trailers",
        price = 0
    },
    cartmedium = {
        id = "cartmedium",
        title = "Medium tractor and grain trailer",
        tractorXml = "data/vehicles/newHolland/t7/t7.xml",
        trailerXml = "data/vehicles/krampe/bigBodyS750/bigBodyS750.xml",
        price = 2000
    },
    cartlarge = {
        id = "cartlarge",
        title = "Large tractor and grain trailer",
        tractorXml = "data/vehicles/newHolland/t8/t8.xml",
        trailerXml = "data/vehicles/brantner/tr34090/tr34090.xml",
        price = 3650
    }
}

ContractorHarvesting.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE = "none"

ContractorHarvesting.START_OPTIONS = {
    emergency = {
        id = "emergency",
        title = "Urgent",
        minHours = 1,
        maxHours = 3,
        premiumMultiplier = 1.50,
        daytimeStartOnly = false
    },
    priority = {
        id = "priority",
        title = "Priority",
        minHours = 4,
        maxHours = 6,
        premiumMultiplier = 1.20,
        daytimeStartOnly = false
    },
    standard = {
        id = "standard",
        title = "Standard",
        minHours = 8,
        maxHours = 10,
        premiumMultiplier = 1.00,
        daytimeStartOnly = true
    },
    flexible = {
        id = "flexible",
        title = "Flexible",
        minHours = 16,
        maxHours = 18,
        premiumMultiplier = 0.90,
        daytimeStartOnly = true
    }
}

ContractorHarvesting.DAYTIME_START_BEGIN_MS = 8 * 60 * 60 * 1000
ContractorHarvesting.DAYTIME_START_END_MS = 18 * 60 * 60 * 1000

ContractorHarvesting.DEFAULT_START_OPTION = "standard"

ContractorHarvesting.WORK_SPEED_OPTIONS = {
    realistic = {
        id = "realistic",
        title = "Realistic",
        speedKmh = 5,
        premiumMultiplier = 0.95
    },
    slow = {
        id = "slow",
        title = "Careful",
        speedKmh = 8,
        premiumMultiplier = 1.00
    },
    standard = {
        id = "standard",
        title = "Standard",
        speedKmh = 10,
        premiumMultiplier = 1.00
    },
    fast = {
        id = "fast",
        title = "Fast",
        speedKmh = 14,
        premiumMultiplier = 1.15
    }
}

ContractorHarvesting.DEFAULT_WORK_SPEED_OPTION = "standard"
ContractorHarvesting.MS_PER_INGAME_HOUR = 60 * 60 * 1000
ContractorHarvesting.MS_PER_INGAME_DAY = 24 * ContractorHarvesting.MS_PER_INGAME_HOUR

ContractorHarvesting.PREPARE_DELAY_MS = 2500

ContractorHarvesting.WAITING_GRACE_MS = 60000
ContractorHarvesting.WAITING_CHARGE_INTERVAL_MS = 60000
ContractorHarvesting.WAITING_CHARGE_PER_MINUTE = 25

ContractorHarvesting.SUPPORT_RETURN_GRACE_MS = 2 * ContractorHarvesting.MS_PER_INGAME_HOUR
ContractorHarvesting.SUPPORT_RETURN_MIN_REAL_MS = 15 * 60 * 1000
ContractorHarvesting.SUPPORT_RETURN_WARNING_ONE_HOUR_MS = 1 * ContractorHarvesting.MS_PER_INGAME_HOUR
ContractorHarvesting.SUPPORT_RETURN_WARNING_FIFTEEN_MIN_MS = 15 * 60 * 1000
ContractorHarvesting.SUPPORT_DELIVERY_LEAD_MS = 1 * ContractorHarvesting.MS_PER_INGAME_HOUR
ContractorHarvesting.SUPPORT_OVERRUN_CHARGE_INTERVAL_MS = 60000
ContractorHarvesting.SUPPORT_OVERRUN_CHARGE_PER_MINUTE = ContractorHarvesting.WAITING_CHARGE_PER_MINUTE

ContractorHarvesting.FIELD_PROGRESS_CHECK_INTERVAL_MS = 1000

ContractorHarvesting.PRE_FINISH_UNLOAD_FIELD_COMPLETION = 0.90
ContractorHarvesting.FIELD_COMPLETE_FIELD_COMPLETION = 0.999
ContractorHarvesting.PREVENTIVE_UNLOAD_FILL_RATIO = 0.65

ContractorHarvesting.FINISH_WHEN_AI_STOPS_AFTER_PRE_FINISH = false
ContractorHarvesting.FINISH_AFTER_PRE_FINISH_MIN_COMPLETION = 0.99


ContractorHarvesting.FUEL_CHARGE_MARKUP = 1.5
ContractorHarvesting.MIN_FUEL_CHARGE_LITRES = 0.1

ContractorHarvesting.activeJob = nil
ContractorHarvesting.activeBooking = nil
ContractorHarvesting.queuedBookings = {}
ContractorHarvesting.nextBookingId = 1
ContractorHarvesting.MAX_BOOKINGS = 8
ContractorHarvesting.pendingQuote = nil
ContractorHarvesting.hiredSupportEquipment = nil
ContractorHarvesting.markedContractorVehicles = ContractorHarvesting.markedContractorVehicles or {}
ContractorHarvesting.restoredActiveContractor = nil
ContractorHarvesting.customHireSpawn = nil
ContractorHarvesting.hireSpawnMarkerNode = nil
ContractorHarvesting.hireSpawnMarkerVisible = false
ContractorHarvesting.HIRE_SPAWN_MARKER_I3D = "i3d/spawnPoint.i3d"
ContractorHarvesting.HIRE_SPAWN_MARKER_SCALE = 2.75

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

function ContractorHarvesting:sendPhoneNotification(farmId, title, message, category)
    local mission = g_currentMission
    local phone = mission ~= nil and mission.derwenPhoneAPI or nil

    if phone == nil or phone.sendNotification == nil or tonumber(phone.version or 0) < 2 then
        return false
    end

    local ok, accepted = pcall(
        phone.sendNotification,
        "Contractor Service",
        tostring(title or "Contractor Update"),
        tostring(message or ""),
        {
            sourceId = "FS25_ContractorHarvesting",
            category = tostring(category or "contractor"),
            farmId = farmId
        }
    )

    if not ok then
        chLog("Mobile Phone notification failed: %s", tostring(accepted))
        return false
    end

    if accepted == true then
        chLog("Mobile Phone notification sent: %s", tostring(title or "Contractor Update"))
        return true
    end

    return false
end

function ContractorHarvesting:loadHireSpawnMarker()
    if self.hireSpawnMarkerNode ~= nil then
        return
    end

    local modDir = self.MOD_DIRECTORY or g_currentModDirectory or ""
    local relativePath = self.HIRE_SPAWN_MARKER_I3D or "i3d/spawnPoint.i3d"
    local filename = Utils.getFilename(relativePath, modDir)

    local rootNode = loadI3DFile(filename, false, false, false)
    if rootNode == nil or rootNode == 0 then
        chLog("[SpawnMarker] Failed to load marker I3D: %s", tostring(filename))

        local altFilename = Utils.getFilename("i3d/spawnPoint.i3d", g_currentModDirectory or "")
        if altFilename ~= filename then
            rootNode = loadI3DFile(altFilename, false, false, false)
            if rootNode ~= nil and rootNode ~= 0 then
                filename = altFilename
            end
        end

        if rootNode == nil or rootNode == 0 then
            return
        end
    end

    local markerNode = rootNode
    if getNumOfChildren ~= nil and getNumOfChildren(rootNode) > 0 then
        markerNode = getChildAt(rootNode, 0)
    end

    link(getRootNode(), markerNode)
    setVisibility(markerNode, false)

    local scale = self.HIRE_SPAWN_MARKER_SCALE or 2.75
    setScale(markerNode, scale, scale, scale)

    if getNumOfChildren ~= nil and getNumOfChildren(markerNode) > 0 then
        local shapeNode = getChildAt(markerNode, 0)
        if setShaderParameter ~= nil then
            pcall(setShaderParameter, shapeNode, "lightControl", 1.5, 0, 0, 0, false)
            pcall(setShaderParameter, shapeNode, "colorScale", 0.25, 0.85, 0.05, 0, false)
        end
    end

    self.hireSpawnMarkerNode = markerNode
    self.hireSpawnMarkerVisible = false
    chLog("[SpawnMarker] Visual contractor spawn marker loaded")
end

function ContractorHarvesting:deleteHireSpawnMarker()
    if self.hireSpawnMarkerNode ~= nil then
        delete(self.hireSpawnMarkerNode)
        self.hireSpawnMarkerNode = nil
    end

    self.hireSpawnMarkerVisible = false
end

function ContractorHarvesting:getShouldShowHireSpawnMarker()
    if self.customHireSpawn == nil then
        return false
    end

    if self.activeJob ~= nil then
        return false
    end

    if self.hiredSupportEquipment ~= nil then
        return false
    end

    if self.supportReturnState ~= nil then
        return false
    end

    return true
end

function ContractorHarvesting:updateHireSpawnMarker(dt)
    if self.hireSpawnMarkerNode == nil then
        self:loadHireSpawnMarker()
    end

    local markerNode = self.hireSpawnMarkerNode
    if markerNode == nil then
        return
    end

    local visible = self:getShouldShowHireSpawnMarker()
    if visible then
        local spawn = self.customHireSpawn
        local x = spawn.x or 0
        local y = spawn.y or 0
        local z = spawn.z or 0

        if g_currentMission ~= nil and g_currentMission.terrainRootNode ~= nil and getTerrainHeightAtWorldPos ~= nil then
            y = getTerrainHeightAtWorldPos(g_currentMission.terrainRootNode, x, y, z) + 0.035
        else
            y = y + 0.035
        end

        setWorldTranslation(markerNode, x, y, z)
        setRotation(markerNode, 0, spawn.angle or 0, 0)
    end

    if self.hireSpawnMarkerVisible ~= visible then
        setVisibility(markerNode, visible)
        self.hireSpawnMarkerVisible = visible
        chLog("[SpawnMarker] Visual contractor spawn marker visible=%s", tostring(visible))
    end
end

function ContractorHarvesting:refreshHireSpawnMarker()
    self:updateHireSpawnMarker(0)
end


function ContractorHarvesting:registerContractorMoneyType()
    if self.MONEY_TYPE_CONTRACTOR ~= nil then
        return self.MONEY_TYPE_CONTRACTOR
    end

    if MoneyType ~= nil then
        self.MONEY_TYPE_CONTRACTOR = MoneyType.OTHER or MoneyType.MISSIONS or MoneyType.AI
    else
        self.MONEY_TYPE_CONTRACTOR = nil
    end

    chLog("Using base-game Misc finance type for contractor charges")
    return self.MONEY_TYPE_CONTRACTOR
end
function ContractorHarvesting:getContractorMoneyType()
    if self.MONEY_TYPE_CONTRACTOR == nil then
        return self:registerContractorMoneyType()
    end

    return self.MONEY_TYPE_CONTRACTOR
end


function ContractorHarvesting:isDirectSpawnHotkeyPressed()
    if Input == nil or Input.isKeyPressed == nil then
        return false
    end

    local rShift = Input.KEY_rshift ~= nil and Input.isKeyPressed(Input.KEY_rshift)
    local rCtrl = Input.KEY_rctrl ~= nil and Input.isKeyPressed(Input.KEY_rctrl)
    local hKey = Input.KEY_h ~= nil and Input.isKeyPressed(Input.KEY_h)

    return rShift == true and rCtrl == true and hKey == true
end

function ContractorHarvesting:updateDirectSpawnHotkey()
    if self.DIRECT_SPAWN_HOTKEY_ENABLED ~= true then
        return
    end

    local pressed = self:isDirectSpawnHotkeyPressed()

    if pressed and self.directSpawnHotkeyDown ~= true then
        self.directSpawnHotkeyDown = true
        local result = self:consoleCommandSetHireSpawnHere()

        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, tostring(result))
        else
            Logging.info("[ContractorHarvesting] %s", tostring(result))
        end
    elseif not pressed and self.directSpawnHotkeyDown == true then
        self.directSpawnHotkeyDown = false
    end
end

function ContractorHarvesting:loadMap(name)
    self:refreshWorkOrders()
    self:ensureUnloadDriveHook()
    if g_messageCenter ~= nil and MessageType ~= nil and MessageType.AI_JOB_STOPPED ~= nil then
        g_messageCenter:subscribe(MessageType.AI_JOB_STOPPED, self.onContractorAIStopped, self)
    end
    self:registerContractorMoneyType()
    Logging.info("[ContractorHarvesting] Loaded v%s by Derwen Modding. PDA map button, spawn shortcut and console command available.", tostring(self.MOD_VERSION or "unknown"))
    self:loadHireSpawnMarker()
    if addConsoleCommand ~= nil then
        addConsoleCommand("chListWorkOrders", "List current work order identities", "consoleCommandListWorkOrders", self)
        addConsoleCommand("chCancelWorkOrder", "Cancel a specific work order ID", "consoleCommandCancelWorkOrder", self)
        addConsoleCommand("chRetryWorkOrder", "Retry a specific paused work order ID", "consoleCommandRetryWorkOrder", self)
        addConsoleCommand("chContractorUI", "Open interactive contractor booking menu", "consoleCommandContractorUI", self)
        addConsoleCommand("chQuoteContractor", "Open contractor quote screen for field id/index", "consoleCommandQuoteContractor", self)
        addConsoleCommand("chHireContractor", "Hire contractor combine for field id/index", "consoleCommandHireContractor", self)
        addConsoleCommand("chListHarvesterPackages", "List contractor harvester package options", "consoleCommandListHarvesterPackages", self)
        addConsoleCommand("chListStartOptions", "List contractor booking start options", "consoleCommandListStartOptions", self)
        addConsoleCommand("chListWorkSpeeds", "List contractor work-speed options", "consoleCommandListWorkSpeeds", self)
        addConsoleCommand("chListSupportEquipment", "List optional support equipment hire packages", "consoleCommandListSupportEquipment", self)
        addConsoleCommand("chReturnHireEquipment", "Return temporary hired support equipment", "consoleCommandReturnHireEquipment", self)
        addConsoleCommand("chSetHireSpawnHere", "Set custom contractor spawn point at current position", "consoleCommandSetHireSpawnHere", self)
        addConsoleCommand("chClearHireSpawn", "Clear custom contractor spawn point", "consoleCommandClearHireSpawn", self)
        addConsoleCommand("chShowHireSpawn", "Show the current contractor spawn point", "consoleCommandShowHireSpawn", self)
        addConsoleCommand("chCancelBooking", "Cancel pending contractor booking", "consoleCommandCancelBooking", self)
        addConsoleCommand("chCancelContractor", "Cancel active contractor job", "consoleCommandCancelContractor", self)
        addConsoleCommand("chEndContractor", "End an active contractor job without an additional charge", "consoleCommandEndContractor", self)
    end
end

function ContractorHarvesting:deleteMap()
    if g_messageCenter ~= nil then g_messageCenter:unsubscribeAll(self) end
    if removeConsoleCommand ~= nil then
        removeConsoleCommand("chListWorkOrders")
        removeConsoleCommand("chCancelWorkOrder")
        removeConsoleCommand("chRetryWorkOrder")
        removeConsoleCommand("chContractorUI")
        removeConsoleCommand("chQuoteContractor")
        removeConsoleCommand("chHireContractor")
        removeConsoleCommand("chListHarvesterPackages")
        removeConsoleCommand("chListStartOptions")
        removeConsoleCommand("chListWorkSpeeds")
        removeConsoleCommand("chListSupportEquipment")
        removeConsoleCommand("chReturnHireEquipment")
        removeConsoleCommand("chSetHireSpawnHere")
        removeConsoleCommand("chClearHireSpawn")
        removeConsoleCommand("chShowHireSpawn")
        removeConsoleCommand("chCancelBooking")
        removeConsoleCommand("chCancelContractor")
        removeConsoleCommand("chEndContractor")
    end

    self:deleteHireSpawnMarker()

    self:cleanupActiveJob(false)
    self:cleanupSupportEquipment(false)
    self.activeBooking = nil
    self.queuedBookings = {}
    self.nextBookingId = 1
    self.restoredReturningEquipment = nil
    self.cancelBookingId = nil
    self.pendingQuote = nil
    self.customHireSpawn = nil
    self.supportReturnState = nil
    self.restoredActiveContractor = nil
    self:resetWorkOrders()
    self.deferredRecoveryOperations = {}
    self.persistenceRecoveryError = nil
end

function ContractorHarvesting:update(dt)
    self:ensureRFFTemporaryVehicleExclusion()
    self:updateHireSpawnMarker(dt)
    self:updateDirectSpawnHotkey()
    self:updateManualAttachConnections(dt)

    self:updateRestoredActiveContractorAdoption(dt)
    self:updateReturningEquipmentAdoption()
    self:updateSupportEquipmentAdoption(dt)
    self:updateSupportReturnTimer(dt)

    self:updateActiveBooking(dt)

    self:updateOperationService(self.activeJob, dt)
end


function ContractorHarvesting:refreshBookingRemainingTime(booking)
    if booking == nil then
        return
    end

    local nowDayTime = self:getCurrentDayTimeMs()
    local lastDayTime = booking.lastDayTime or nowDayTime
    local elapsed = nowDayTime - lastDayTime
    if elapsed < 0 then
        elapsed = elapsed + self.MS_PER_INGAME_DAY
    end

    booking.lastDayTime = nowDayTime
    booking.remainingDelayMs = math.max(0, (booking.remainingDelayMs or 0) - elapsed)
end

function ContractorHarvesting:getVehiclePersistencePosition(vehicle)
    if vehicle == nil or vehicle.rootNode == nil then
        return nil
    end

    local x, y, z = getWorldTranslation(vehicle.rootNode)
    local _, ry, _ = getWorldRotation(vehicle.rootNode)
    if type(x) ~= "number" or type(z) ~= "number" then
        return nil
    end

    return {
        x = x,
        y = y or 0,
        z = z,
        angle = ry or 0
    }
end

function ContractorHarvesting:formatPersistencePosition(position)
    if position == nil then
        return "nil"
    end

    return string.format(
        "x=%.3f y=%.3f z=%.3f angle=%.4f",
        tonumber(position.x) or 0,
        tonumber(position.y) or 0,
        tonumber(position.z) or 0,
        tonumber(position.angle) or 0
    )
end

function ContractorHarvesting:debugLogSupportPersistencePosition(context, role, position)
    chLog(
        "[PersistenceDebug] %s %s position: %s",
        tostring(context or "unknown"),
        tostring(role or "unknown"),
        self:formatPersistencePosition(position)
    )
end

function ContractorHarvesting:isSupportTrailerAttachedToTractor(hire)
    if hire == nil or hire.tractor == nil or hire.trailer == nil then
        return false
    end

    if hire.trailer.getAttacherVehicle ~= nil then
        local ok, attacherVehicle = pcall(hire.trailer.getAttacherVehicle, hire.trailer)
        if ok and attacherVehicle == hire.tractor then
            return true
        end
    end

    if hire.tractor.getAttachedImplements ~= nil then
        local ok, implements = pcall(hire.tractor.getAttachedImplements, hire.tractor)
        if ok and implements ~= nil then
            for _, implement in pairs(implements) do
                if implement ~= nil and implement.object == hire.trailer then
                    return true
                end
            end
        end
    end

    return false
end


function ContractorHarvesting:normaliseVehicleXmlFilename(filename)
    if filename == nil then
        return nil
    end

    local value = tostring(filename):gsub("\\", "/")
    value = value:gsub("^%$data/", "data/")
    value = value:gsub("^dataS/", "data/")
    return string.lower(value)
end

function ContractorHarvesting:vehicleMatchesXml(vehicle, xmlFilename)
    if vehicle == nil or xmlFilename == nil then
        return false
    end

    local target = self:normaliseVehicleXmlFilename(xmlFilename)
    if target == nil then
        return false
    end

    local candidates = {
        vehicle.configFileName,
        vehicle.configFilename,
        vehicle.xmlFilename,
        vehicle.filename
    }

    for _, candidate in ipairs(candidates) do
        local current = self:normaliseVehicleXmlFilename(candidate)
        if current ~= nil then
            if current == target or current:sub(-#target) == target or target:sub(-#current) == current then
                return true
            end
        end
    end

    return false
end

function ContractorHarvesting:getSupportVehicleSearchDistanceSq(position)
    if position == nil then
        return 400
    end
    return 400
end


function ContractorHarvesting:makeContractorVehicleHireId(context, farmId, packageId)
    if context ~= nil and context.hireId ~= nil then
        return context.hireId
    end

    local fieldKey = context ~= nil and (context.fieldIdOrIndex or context.fieldName) or "unknownField"
    local packageKey = packageId or (context ~= nil and (context.supportPackageId or context.harvesterPackageId)) or "unknownPackage"
    local farmKey = farmId or (context ~= nil and context.farmId) or 0
    return string.format("CH_%s_%s_%s", tostring(farmKey), tostring(fieldKey), tostring(packageKey))
end

function ContractorHarvesting:registerMarkedContractorVehicle(vehicle)
    if vehicle == nil or vehicle.ch_contractorHarvestingVehicle ~= true then
        return
    end

    self.markedContractorVehicles = self.markedContractorVehicles or {}

    for _, existing in ipairs(self.markedContractorVehicles) do
        if existing == vehicle then
            return
        end
    end

    table.insert(self.markedContractorVehicles, vehicle)

    chLog(
        "[PersistenceDebug] VEHICLE_MARK_REGISTER role=%s group=%s hireId=%s packageId=%s xml=%s",
        tostring(vehicle.ch_contractorHarvestingRole),
        tostring(vehicle.ch_contractorHarvestingGroup),
        tostring(vehicle.ch_contractorHarvestingHireId),
        tostring(vehicle.ch_contractorHarvestingPackageId),
        tostring(vehicle.configFileName or vehicle.xmlFilename or vehicle.filename)
    )
end

function ContractorHarvesting:applyTemporaryContractorOwnership(vehicle)
    if vehicle == nil or VehiclePropertyState == nil or VehiclePropertyState.MISSION == nil then return end
    local previousState=vehicle.propertyState
    if previousState==VehiclePropertyState.OWNED and vehicle.finishedLoading==true
        and g_currentMission~=nil and g_currentMission.removeOwnedItem~=nil then
        pcall(g_currentMission.removeOwnedItem,g_currentMission,vehicle)
    elseif previousState==VehiclePropertyState.LEASED and vehicle.finishedLoading==true
        and g_currentMission~=nil and g_currentMission.removeLeasedItem~=nil then
        pcall(g_currentMission.removeLeasedItem,g_currentMission,vehicle)
    end
    vehicle.propertyState=VehiclePropertyState.MISSION
    vehicle.rffExcludeFromFarmAssets=true
    vehicle.rffIsTemporaryContractorVehicle=true
end

function ContractorHarvesting:deleteMarkedContractorVehicles(group, hireId, seedVehicles, reason)
    local candidates = {}
    local seen = {}
    local seeded = {}

    local function addVehicle(vehicle)
        if vehicle ~= nil and seen[vehicle] ~= true then
            seen[vehicle] = true
            table.insert(candidates, vehicle)
        end
    end

    for _, vehicle in ipairs(seedVehicles or {}) do
        addVehicle(vehicle)
        seeded[vehicle] = true
    end
    for _, vehicle in ipairs(self.markedContractorVehicles or {}) do
        addVehicle(vehicle)
    end

    if g_currentMission ~= nil then
        for _, vehicle in pairs(g_currentMission.vehicles or {}) do
            addVehicle(vehicle)
        end

        local vehicleSystem = g_currentMission.vehicleSystem
        if vehicleSystem ~= nil then
            for _, vehicle in pairs(vehicleSystem.vehicles or {}) do
                addVehicle(vehicle)
            end
        end
    end

    local deleted = 0
    for _, vehicle in ipairs(candidates) do
        local matches = seeded[vehicle] == true or (
            vehicle.ch_contractorHarvestingVehicle == true
            and (group == nil or vehicle.ch_contractorHarvestingGroup == group)
            and (hireId == nil or vehicle.ch_contractorHarvestingHireId == hireId)
        )

        if matches and vehicle.isDeleted ~= true and vehicle.isDeleting ~= true and vehicle.delete ~= nil then
            chLog(
                "Removing marked contractor vehicle during %s: role=%s group=%s hireId=%s xml=%s",
                tostring(reason or "cleanup"),
                tostring(vehicle.ch_contractorHarvestingRole),
                tostring(vehicle.ch_contractorHarvestingGroup),
                tostring(vehicle.ch_contractorHarvestingHireId),
                tostring(vehicle.configFileName or vehicle.xmlFilename or vehicle.filename)
            )
            vehicle:delete()
            deleted = deleted + 1
        end
    end

    if self.markedContractorVehicles ~= nil then
        for i = #self.markedContractorVehicles, 1, -1 do
            local vehicle = self.markedContractorVehicles[i]
            if vehicle == nil or seen[vehicle] == true and vehicle.ch_contractorHarvestingVehicle == true
                and (group == nil or vehicle.ch_contractorHarvestingGroup == group)
                and (hireId == nil or vehicle.ch_contractorHarvestingHireId == hireId) then
                table.remove(self.markedContractorVehicles, i)
            end
        end
    end

    chLog(
        "Marked contractor vehicle cleanup complete: reason=%s group=%s hireId=%s removed=%d candidates=%d",
        tostring(reason or "cleanup"),
        tostring(group),
        tostring(hireId),
        deleted,
        #candidates
    )
    return deleted
end

function ContractorHarvesting:markContractorVehicle(vehicle, role, context, packageId, group)
    if vehicle == nil then
        return
    end

    local hireId = self:makeContractorVehicleHireId(context, context ~= nil and context.farmId or nil, packageId)

    vehicle.ch_contractorHarvestingVehicle = true
    vehicle.ch_contractorHarvestingRole = role
    vehicle.ch_contractorHarvestingHireId = hireId
    vehicle.ch_contractorHarvestingPackageId = packageId
    vehicle.ch_contractorHarvestingGroup = group or "support"
    vehicle.ch_contractorHarvestingFarmId = context ~= nil and context.farmId or nil
    self:applyTemporaryContractorOwnership(vehicle)

    if group == "support" then
        vehicle.isContractorSupportEquipment = true
    elseif group == "harvester" then
        vehicle.isContractorHarvestingEquipment = true
        if role == "combine" then
            vehicle.isContractorHarvester = true
        elseif role == "header" then
            vehicle.isContractorHeader = true
        end
    end

    chLog(
        "[PersistenceDebug] VEHICLE_MARK role=%s group=%s hireId=%s packageId=%s xml=%s",
        tostring(role),
        tostring(vehicle.ch_contractorHarvestingGroup),
        tostring(vehicle.ch_contractorHarvestingHireId),
        tostring(packageId),
        tostring(vehicle.configFileName or vehicle.xmlFilename or vehicle.filename)
    )

    self:registerMarkedContractorVehicle(vehicle)
end

function ContractorHarvesting:markedVehicleMatches(vehicle, role, group, packageId, alreadyUsed)
    if vehicle == nil or (alreadyUsed ~= nil and alreadyUsed[vehicle] == true) then
        return false
    end

    if vehicle.ch_contractorHarvestingVehicle ~= true then
        return false
    end

    if vehicle.ch_contractorHarvestingRole ~= role then
        return false
    end

    if group ~= nil and vehicle.ch_contractorHarvestingGroup ~= group then
        return false
    end

    if packageId ~= nil and vehicle.ch_contractorHarvestingPackageId ~= nil then
        if tostring(vehicle.ch_contractorHarvestingPackageId):lower() ~= tostring(packageId):lower() then
            return false
        end
    end

    return true
end

function ContractorHarvesting:logMarkedVehicleFound(vehicle, role, group, source)
    chLog(
        "[PersistenceDebug] ADOPT_MARKED role=%s group=%s source=%s hireId=%s packageId=%s name=%s xml=%s",
        tostring(role),
        tostring(group),
        tostring(source or "unknown"),
        tostring(vehicle.ch_contractorHarvestingHireId),
        tostring(vehicle.ch_contractorHarvestingPackageId),
        tostring(vehicle.getName ~= nil and vehicle:getName() or vehicle.configFileName),
        tostring(vehicle.configFileName or vehicle.xmlFilename or vehicle.filename)
    )
end

function ContractorHarvesting:findMarkedContractorVehicle(role, group, packageId, alreadyUsed)
    if self.markedContractorVehicles ~= nil then
        for i = #self.markedContractorVehicles, 1, -1 do
            local vehicle = self.markedContractorVehicles[i]
            if vehicle == nil or vehicle.isDeleted == true or vehicle.rootNode == nil then
                table.remove(self.markedContractorVehicles, i)
            elseif self:markedVehicleMatches(vehicle, role, group, packageId, alreadyUsed) then
                self:logMarkedVehicleFound(vehicle, role, group, "registry")
                return vehicle
            end
        end
    end

    if g_currentMission == nil or g_currentMission.vehicles == nil then
        return nil
    end

    for _, vehicle in pairs(g_currentMission.vehicles) do
        if self:markedVehicleMatches(vehicle, role, group, packageId, alreadyUsed) then
            self:logMarkedVehicleFound(vehicle, role, group, "missionVehicles")
            self:registerMarkedContractorVehicle(vehicle)
            return vehicle
        end
    end

    chLog(
        "[PersistenceDebug] ADOPT_MARKED not found role=%s group=%s packageId=%s registryCount=%s",
        tostring(role),
        tostring(group),
        tostring(packageId),
        tostring(self.markedContractorVehicles ~= nil and #self.markedContractorVehicles or 0)
    )

    return nil
end

function ContractorHarvesting:findExistingSupportVehicle(xmlFilename, farmId, position, alreadyUsed)
    if g_currentMission == nil or g_currentMission.vehicles == nil or xmlFilename == nil then
        return nil
    end

    local bestVehicle = nil
    local bestDistanceSq = math.huge
    local maxDistanceSq = self:getSupportVehicleSearchDistanceSq(position)

    for _, vehicle in pairs(g_currentMission.vehicles) do
        if vehicle ~= nil and (alreadyUsed == nil or alreadyUsed[vehicle] ~= true) then
            local matchesXml = self:vehicleMatchesXml(vehicle, xmlFilename)
            local matchesFarm = true
            if farmId ~= nil then
                if vehicle.getOwnerFarmId ~= nil then
                    local okFarm, ownerFarmId = pcall(vehicle.getOwnerFarmId, vehicle)
                    matchesFarm = okFarm and ownerFarmId == farmId
                elseif vehicle.ownerFarmId ~= nil then
                    matchesFarm = vehicle.ownerFarmId == farmId
                end
            end

            if matchesXml and matchesFarm then
                local distanceSq = 0
                if position ~= nil and vehicle.rootNode ~= nil then
                    local x, _, z = getWorldTranslation(vehicle.rootNode)
                    local dx = (x or 0) - (position.x or 0)
                    local dz = (z or 0) - (position.z or 0)
                    distanceSq = dx * dx + dz * dz
                end

                if distanceSq <= maxDistanceSq and distanceSq < bestDistanceSq then
                    bestVehicle = vehicle
                    bestDistanceSq = distanceSq
                end
            end
        end
    end

    if bestVehicle ~= nil then
        chLog(
            "[PersistenceDebug] ADOPT_EXISTING support vehicle xml=%s distanceSq=%.4f name=%s",
            tostring(xmlFilename),
            tonumber(bestDistanceSq) or 0,
            tostring(bestVehicle.getName ~= nil and bestVehicle:getName() or bestVehicle.configFileName)
        )
    end

    return bestVehicle
end


function ContractorHarvesting:findExistingVehicleNearPosition(position, farmId, alreadyUsed, roleName)
    if g_currentMission == nil or g_currentMission.vehicles == nil or position == nil then
        return nil
    end

    local bestVehicle = nil
    local bestDistanceSq = math.huge
    local maxDistanceSq = self:getSupportVehicleSearchDistanceSq(position)

    for _, vehicle in pairs(g_currentMission.vehicles) do
        if vehicle ~= nil and vehicle.rootNode ~= nil and (alreadyUsed == nil or alreadyUsed[vehicle] ~= true) then
            local matchesFarm = true

            if matchesFarm then
                local x, _, z = getWorldTranslation(vehicle.rootNode)
                local dx = (x or 0) - (position.x or 0)
                local dz = (z or 0) - (position.z or 0)
                local distanceSq = dx * dx + dz * dz

                if distanceSq <= maxDistanceSq and distanceSq < bestDistanceSq then
                    bestVehicle = vehicle
                    bestDistanceSq = distanceSq
                end
            end
        end
    end

    if bestVehicle ~= nil then
        chLog(
            "[PersistenceDebug] ADOPT_EXISTING support vehicle position fallback role=%s distanceSq=%.4f name=%s xml=%s farmRelaxed=true",
            tostring(roleName or "unknown"),
            tonumber(bestDistanceSq) or 0,
            tostring(bestVehicle.getName ~= nil and bestVehicle:getName() or bestVehicle.configFileName),
            tostring(bestVehicle.configFileName or bestVehicle.xmlFilename or bestVehicle.filename)
        )
    end

    return bestVehicle
end

function ContractorHarvesting:adoptExistingSupportEquipmentForBooking(booking)
    if booking == nil or booking.supportPackage == nil or booking.supportPackage.id == "none" then
        return false
    end

    if self.hiredSupportEquipment ~= nil then
        return true
    end

    local package = booking.supportPackage
    local positions = booking.restoredSupportPositions
    if positions == nil then
        return false
    end

    local used = {}

    local tractor = self:findMarkedContractorVehicle("supportTractor", "support", package.id, used)
    if tractor ~= nil then
        used[tractor] = true
    end

    local trailer = self:findMarkedContractorVehicle("supportTrailer", "support", package.id, used)
    if trailer ~= nil then
        used[trailer] = true
    end

    if tractor == nil then
        tractor = self:findExistingSupportVehicle(package.tractorXml, booking.farmId, positions.supportTractor, used)
    end
    if tractor == nil then
        tractor = self:findExistingVehicleNearPosition(positions.supportTractor, booking.farmId, used, "supportTractor")
    end
    if tractor ~= nil then
        used[tractor] = true
    end

    if trailer == nil then
        trailer = self:findExistingSupportVehicle(package.trailerXml, booking.farmId, positions.supportTrailer, used)
    end
    if trailer == nil then
        trailer = self:findExistingVehicleNearPosition(positions.supportTrailer, booking.farmId, used, "supportTrailer")
    end
    if trailer ~= nil then
        used[trailer] = true
    end

    if tractor == nil or trailer == nil then
        chLog(
            "[PersistenceDebug] ADOPT_EXISTING support equipment incomplete tractor=%s trailer=%s; XML+position adoption failed; not recreating from contractor XML",
            tostring(tractor ~= nil),
            tostring(trailer ~= nil)
        )
        return false
    end

    self.hiredSupportEquipment = {
        packageId = package.id,
        packageTitle = package.title,
        farmId = booking.farmId,
        price = package.price or 0,
        vehicles = { tractor, trailer },
        tractor = tractor,
        trailer = trailer,
        pendingLoads = 0,
        spawnSource = "base game savegame vehicles"
    }

    self:markContractorVehicle(tractor, "supportTractor", booking, package.id, "support")
    self:markContractorVehicle(trailer, "supportTrailer", booking, package.id, "support")

    local tractorPosition = self:getVehiclePersistencePosition(tractor)
    local trailerPosition = self:getVehiclePersistencePosition(trailer)
    self:debugLogSupportPersistencePosition("ADOPT_ACTUAL", "supportTractor", tractorPosition)
    self:debugLogSupportPersistencePosition("ADOPT_ACTUAL", "supportTrailer", trailerPosition)

    if positions.supportTractor ~= nil and tractorPosition ~= nil then
        chLog(
            "[PersistenceDebug] ADOPT_DELTA role=supportTractor dx=%.3f dz=%.3f dAngle=%.4f source=base game savegame vehicles",
            (tractorPosition.x or 0) - (positions.supportTractor.x or 0),
            (tractorPosition.z or 0) - (positions.supportTractor.z or 0),
            (tractorPosition.angle or 0) - (positions.supportTractor.angle or 0)
        )
    end
    if positions.supportTrailer ~= nil and trailerPosition ~= nil then
        chLog(
            "[PersistenceDebug] ADOPT_DELTA role=supportTrailer dx=%.3f dz=%.3f dAngle=%.4f source=base game savegame vehicles",
            (trailerPosition.x or 0) - (positions.supportTrailer.x or 0),
            (trailerPosition.z or 0) - (positions.supportTrailer.z or 0),
            (trailerPosition.angle or 0) - (positions.supportTrailer.angle or 0)
        )
    end

    local attached = self:isSupportTrailerAttachedToTractor(self.hiredSupportEquipment)
    chLog("[PersistenceDebug] ADOPT_EXISTING support attachment attachedAfterBasegameLoad=%s", tostring(attached))

    if not attached and booking.restoredSupportAttachment ~= nil and booking.restoredSupportAttachment.tractorTrailerAttached then
        chLog("[PersistenceDebug] ADOPT_EXISTING expected attachment was not restored by base game; falling back to exact joint restore")
        self:restoreSupportAttachmentState(self.hiredSupportEquipment, booking.restoredSupportAttachment)
    end

    chLog("Temporary support equipment adopted from base game save: %s", tostring(package.title))
    return true
end


function ContractorHarvesting:getActiveJobPersistenceData()
    local job = self.activeJob
    if job == nil then
        return nil
    end

    local data = {
        workOrderId = job.workOrderId,
        bookingId = job.bookingId,
        rffInvoice = job.rffInvoice,
        operationId = job.operationId,
        fieldIdOrIndex = job.fieldIdOrIndex,
        pausedReason = job.pausedReason,
        initialHarvestCompletion = job.initialHarvestCompletion,
        harvestObserved = job.harvestObserved,
        fieldName = job.fieldName,
        farmId = job.farmId,
        areaHa = job.areaHa,
        price = job.price,
        basePrice = job.basePrice,
        baseHarvesting = job.baseHarvesting,
        waitingCharges = job.waitingCharges,
        strawCharge = job.strawCharge,
        startPremium = job.startPremium,
        workSpeedId = job.workSpeedId,
        workSpeedKmh = job.workSpeedKmh,
        workSpeedPremium = job.workSpeedPremium,
        supportPackageId = job.supportPackageId,
        supportCharge = job.supportCharge,
        strawMode = job.strawMode,
        harvesterPackageId = job.harvesterPackageId,
        recommendedHarvesterPackageId = job.recommendedHarvesterPackageId,
        startOptionId = job.startOptionId,
        preFinishUnloadDone = job.preFinishUnloadDone == true,
        fuelLitresUsed = job.fuelLitresUsed or 0,
        defLitresUsed = job.defLitresUsed or 0,
        fuelCharge = job.fuelCharge or 0,
        fuelChargeApplied = job.fuelChargeApplied == true,
        contractorPositions = {
            combine = self:getVehiclePersistencePosition(job.combine),
            header = self:getVehiclePersistencePosition(job.header)
        },
        supportPositions = nil,
        supportAttachment = nil
    }

    self:debugLogSupportPersistencePosition("SAVE_CAPTURE", "contractorCombine", data.contractorPositions.combine)
    self:debugLogSupportPersistencePosition("SAVE_CAPTURE", "contractorHeader", data.contractorPositions.header)

    local hire = self.hiredSupportEquipment
    if hire ~= nil then
        data.supportPositions = {
            tractor = self:getVehiclePersistencePosition(hire.tractor),
            trailer = self:getVehiclePersistencePosition(hire.trailer)
        }
        self:debugLogSupportPersistencePosition("SAVE_CAPTURE", "tractor", data.supportPositions.tractor)
        self:debugLogSupportPersistencePosition("SAVE_CAPTURE", "trailer", data.supportPositions.trailer)
        data.supportAttachment = self:getSupportAttachmentPersistenceData(hire)
    end

    return data
end

function ContractorHarvesting:createRestoredActiveJobFromAdoptedVehicles(state, combine, header)
    local package = state ~= nil and self:getHarvesterPackage(state.harvesterPackageId) or nil
    local singleMower = package ~= nil and package.serviceType == "mowing" and package.selfPropelledMower == true
    if state == nil or combine == nil or (header == nil and not singleMower) then
        return false
    end

    local field = self:getFieldByIdOrIndex(state.fieldIdOrIndex)
    if field == nil then
        chLog("[PersistenceDebug] ACTIVE_ADOPT failed: field %s not found", tostring(state.fieldIdOrIndex))
        return false
    end

    local harvesterPackage = self:getHarvesterPackage(state.harvesterPackageId) or self:getHarvesterPackage(self.DEFAULT_HARVESTER_PACKAGE)
    local startOption = self:getStartOption(state.startOptionId) or self:getStartOption(self.DEFAULT_START_OPTION)
    local workSpeedOption = self:getWorkSpeedOption(state.workSpeedId) or self:getWorkSpeedOption(self.DEFAULT_WORK_SPEED_OPTION)
    local workSpeedKmh = state.workSpeedKmh
    if type(workSpeedKmh) ~= "number" or workSpeedKmh <= 0 then
        workSpeedKmh = workSpeedOption ~= nil and workSpeedOption.speedKmh or 10
    end
    local supportPackage = self:getSupportEquipmentPackage(state.supportPackageId) or self:getSupportEquipmentPackage(self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE)

    self.activeJob = {
        state = state.pausedReason ~= nil and state.pausedReason ~= "" and "PAUSED" or "RUNNING",
        pausedReason = state.pausedReason ~= "" and state.pausedReason or nil,
        initialHarvestCompletion = state.initialHarvestCompletion,
        harvestObserved = state.harvestObserved,
        field = field,
        fieldIdOrIndex = state.fieldIdOrIndex,
        fieldName = state.fieldName,
        farmId = state.farmId,
        areaHa = state.areaHa,
        price = state.price,
        basePrice = state.basePrice or state.price,
        baseHarvesting = state.baseHarvesting,
        waitingCharges = state.waitingCharges or 0,
        strawCharge = state.strawCharge or 0,
        startPremium = state.startPremium or 0,
        workSpeedId = workSpeedOption ~= nil and workSpeedOption.id or self.DEFAULT_WORK_SPEED_OPTION,
        workSpeedOption = workSpeedOption,
        workSpeedKmh = workSpeedKmh,
        workSpeedPremium = state.workSpeedPremium or 0,
        strawMode = state.strawMode,
        harvesterPackageId = harvesterPackage ~= nil and harvesterPackage.id or state.harvesterPackageId,
        harvesterPackage = harvesterPackage,
        serviceType = harvesterPackage ~= nil and harvesterPackage.serviceType or "combine",
        recommendedHarvesterPackageId = state.recommendedHarvesterPackageId,
        startOptionId = startOption ~= nil and startOption.id or state.startOptionId,
        startOption = startOption,
        supportPackageId = supportPackage ~= nil and supportPackage.id or state.supportPackageId,
        supportPackage = supportPackage,
        supportCharge = state.supportCharge or 0,
        combine = combine,
        header = header,
        loadedVehicles = { combine, header },
        reportedFull = false,
        reportedWaitingEmpty = false,
        startAfter = nil,
        waitStartTime = nil,
        lastWaitingChargeTime = nil,
        fruitTypeIndex = nil,
        harvestProgressModifier = nil,
        harvestProgressPixels = nil,
        lastFieldProgressCheck = 0,
        lastLoggedCompletion = -1,
        preFinishUnloadDone = state.preFinishUnloadDone == true and state.persistenceVersion == self.HARVEST_STATE_VERSION,
        currentAIJob = nil,
        forcedFullWait = false,
        forcedFullWaitFillUnitIndex = nil,
        originalCropTankCapacity = nil,
        forcedCropTankCapacity = nil,
        nativeFullWaitStartedAt = nil,
        nativeResumeGraceUntil = nil,
        fuelAccountingInstalled = false,
        originalUpdateConsumers = nil,
        fuelAccountLevels = {},
        fuelLitresUsed = state.fuelLitresUsed or 0,
        defLitresUsed = state.defLitresUsed or 0,
        fuelCharge = state.fuelCharge or 0,
        fuelChargeApplied = state.fuelChargeApplied == true
    }

    self:ensureWorkOrderIdentity(self.activeJob, state)
    self.activeJob.executionGeneration = 1
    self:bindWorkOrderVehicle(self.activeJob, combine)
    self:bindWorkOrderVehicle(self.activeJob, header)
    self:refreshWorkOrders()

    combine.isContractorHarvester = true
    if header ~= nil then header.isContractorHeader = true end
    combine.isContractorHarvestingEquipment = true
    if header ~= nil then header.isContractorHarvestingEquipment = true end

    self:installFuelAccounting(self.activeJob, combine)
    self:applyStrawMode(combine, self.activeJob.strawMode)
    self:applyContractorWorkSpeed(self.activeJob)
    self:initialiseHarvestProgress(self.activeJob)

    if state.persistenceVersion ~= self.HARVEST_STATE_VERSION then
        self.activeJob.preFinishUnloadDone = false
        self.activeJob.unloadAtHeadlandRequested = nil
        chLog("[PersistenceDebug] Migrated active contractor from v%s; stale unload state cleared for v%s", tostring(state.persistenceVersion), tostring(self.MOD_VERSION))
    end

    chLog("[PersistenceDebug] ACTIVE_ADOPT contractor combine/header adopted as active contractor job for %s", tostring(self.activeJob.fieldName))
    return true
end

function ContractorHarvesting:updateRestoredActiveContractorAdoption(dt)
    local state = self.restoredActiveContractor
    if state == nil then
        return
    end

    local now = g_time or 0
    state.startedAt = state.startedAt or now
    state.lastTry = state.lastTry or 0
    if now - state.lastTry < 500 then
        return
    end
    state.lastTry = now

    if self.activeJob == nil then
        local package = self:getHarvesterPackage(state.harvesterPackageId) or self:getHarvesterPackage(self.DEFAULT_HARVESTER_PACKAGE)
        local used = {}
        local combine = nil
        local header = nil
        if package ~= nil and state.contractorPositions ~= nil then
            combine = self:findExistingSupportVehicle(package.combineXml, state.farmId, state.contractorPositions.combine, used)
            if combine ~= nil then
                used[combine] = true
            end
            header = self:findExistingSupportVehicle(package.headerXml, state.farmId, state.contractorPositions.header, used)
            if header ~= nil then
                used[header] = true
            end
        end

        if combine ~= nil and header ~= nil then
            self:createRestoredActiveJobFromAdoptedVehicles(state, combine, header)
        else
            chLog("[PersistenceDebug] ACTIVE_ADOPT waiting for basegame contractor vehicles combine=%s header=%s", tostring(combine ~= nil), tostring(header ~= nil))
        end
    end

    if self.hiredSupportEquipment == nil and state.supportPackage ~= nil and state.supportPackage.id ~= "none" and state.supportPositions ~= nil then
        local fakeBooking = {
            supportPackage = state.supportPackage,
            farmId = state.farmId,
            restoredSupportPositions = state.supportPositions,
            restoredSupportAttachment = state.supportAttachment
        }
        self:adoptExistingSupportEquipmentForBooking(fakeBooking)
    end

    local supportDone = state.supportPackage == nil or state.supportPackage.id == "none" or self.hiredSupportEquipment ~= nil or state.supportPositions == nil
    if self.activeJob ~= nil and supportDone then
        chLog("[PersistenceDebug] ACTIVE_ADOPT complete; restored contractor equipment is managed by ContractorHarvesting")
        self.restoredActiveContractor = nil
        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, "Contractor job restored and contractor equipment adopted.")
        end
        return
    end

    local timeoutMs = state.timeoutMs or 30000
    if now - state.startedAt >= timeoutMs then
        chLog("[PersistenceDebug] ACTIVE_ADOPT timeout; some contractor vehicles could not be adopted. No duplicate vehicles were spawned.")
        self.restoredActiveContractor = nil
    end
end

function ContractorHarvesting:updateSupportEquipmentAdoption(dt)
    local booking = self.activeBooking
    if booking == nil or booking.restoredSupportAdoptionPending ~= true then
        return
    end

    if self.hiredSupportEquipment ~= nil then
        booking.restoredSupportAdoptionPending = false
        booking.restoredSupportPositions = nil
        booking.restoredSupportAttachment = nil
        return
    end

    local now = g_time or 0
    booking.restoredSupportAdoptionStartedAt = booking.restoredSupportAdoptionStartedAt or now
    booking.restoredSupportAdoptionLastTry = booking.restoredSupportAdoptionLastTry or 0

    if now - booking.restoredSupportAdoptionLastTry < 500 then
        return
    end
    booking.restoredSupportAdoptionLastTry = now

    if self:adoptExistingSupportEquipmentForBooking(booking) then
        booking.restoredSupportAdoptionPending = false
        booking.restoredSupportPositions = nil
        booking.restoredSupportAttachment = nil
        chLog('[PersistenceDebug] ADOPT_DELAYED support equipment adopted after basegame vehicle load')
        return
    end

    local timeoutMs = booking.restoredSupportAdoptionTimeoutMs or 30000
    if now - booking.restoredSupportAdoptionStartedAt >= timeoutMs then
        booking.restoredSupportAdoptionPending = false
        chLog('[PersistenceDebug] ADOPT_DELAYED support equipment not found after %.1f seconds; not recreating to avoid duplicate vehicles', timeoutMs / 1000)
        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(
                FSBaseMission.INGAME_NOTIFICATION_INFO,
                'Contractor booking restored. Hired support equipment was not adopted automatically; existing saved vehicles were left untouched.'
            )
        end
    end
end

function ContractorHarvesting:getSupportAttachmentPersistenceData(hire)
    if hire == nil or hire.tractor == nil or hire.trailer == nil then
        return nil
    end

    local attached = false
    local jointDescIndex = nil
    local inputJointDescIndex = nil

    if hire.tractor.getAttachedImplements ~= nil then
        local ok, implements = pcall(hire.tractor.getAttachedImplements, hire.tractor)
        if ok and implements ~= nil then
            for _, implement in pairs(implements) do
                if implement ~= nil and implement.object == hire.trailer then
                    attached = true
                    jointDescIndex = implement.jointDescIndex
                    inputJointDescIndex = implement.inputJointDescIndex
                    break
                end
            end
        end
    end

    if not attached then
        attached = self:isSupportTrailerAttachedToTractor(hire)
    end

    chLog(
        "[PersistenceDebug] SAVE_CAPTURE support attachment tractorTrailerAttached=%s jointDescIndex=%s inputJointDescIndex=%s",
        tostring(attached),
        tostring(jointDescIndex),
        tostring(inputJointDescIndex)
    )

    return {
        tractorTrailerAttached = attached,
        jointDescIndex = jointDescIndex,
        inputJointDescIndex = inputJointDescIndex
    }
end

function ContractorHarvesting:restoreSupportAttachmentState(hire, attachmentState)
    if hire == nil or attachmentState == nil then
        return
    end

    if not attachmentState.tractorTrailerAttached then
        chLog("[PersistenceDebug] LOAD_ATTACHMENT no saved tractor/trailer attachment to restore")
        return
    end

    if hire.tractor == nil or hire.trailer == nil then
        chLog("[PersistenceDebug] LOAD_ATTACHMENT could not restore: support tractor or trailer missing")
        return
    end

    if self:isSupportTrailerAttachedToTractor(hire) then
        chLog("[PersistenceDebug] LOAD_ATTACHMENT tractor/trailer already attached after load")
        return
    end

    local ok = false
    if attachmentState.jointDescIndex ~= nil and attachmentState.inputJointDescIndex ~= nil then
        ok = self:tryAttachWithIndices(
            hire.tractor,
            hire.trailer,
            attachmentState.inputJointDescIndex,
            attachmentState.jointDescIndex,
            true
        )
    end

    if not ok then
        chLog(
            "[PersistenceDebug] LOAD_ATTACHMENT exact joint restore unavailable/failed; falling back to nearest compatible joint"
        )
        ok = self:tryAttach(hire.tractor, hire.trailer, true, true)
    end

    local attachedAfter = self:isSupportTrailerAttachedToTractor(hire)
    chLog("[PersistenceDebug] LOAD_ATTACHMENT restore tractor/trailer ok=%s attachedAfter=%s", tostring(ok), tostring(attachedAfter))

    if not attachedAfter then
        chLog("Support equipment restored, but the trailer could not be reattached automatically. It should be close enough to attach manually.")
    end
end

function ContractorHarvesting:getBookingPersistenceData(booking, includeSupport)
    if booking == nil then
        return nil
    end

    self:refreshBookingRemainingTime(booking)

    local data = {
        fieldIdOrIndex = booking.fieldIdOrIndex,
        fieldName = booking.fieldName,
        farmId = booking.farmId,
        areaHa = booking.areaHa,
        price = booking.price,
        basePrice = booking.basePrice,
        baseHarvesting = booking.baseHarvesting,
        strawCharge = booking.strawCharge,
        startPremium = booking.startPremium,
        baseDelayMs = booking.baseDelayMs,
        daytimeAdjusted = booking.daytimeAdjusted == true,
        workSpeedId = booking.workSpeedId,
        workSpeedKmh = booking.workSpeedKmh,
        workSpeedPremium = booking.workSpeedPremium,
        supportPackageId = booking.supportPackageId,
        supportCharge = booking.supportCharge,
        supportAttachment = nil,
        strawMode = booking.strawMode,
        harvesterPackageId = booking.harvesterPackageId,
        recommendedHarvesterPackageId = booking.recommendedHarvesterPackageId,
        startOptionId = booking.startOptionId,
        delayMs = booking.delayMs,
        remainingDelayMs = booking.remainingDelayMs,
        lastDayTime = self:getCurrentDayTimeMs(),
        supportPositions = nil
    }

    local hire = (includeSupport or (booking == self.activeBooking and self.activeJob == nil)) and self.hiredSupportEquipment or nil
    if hire == nil and booking.restoredSupportPositions ~= nil then
        data.supportPositions = {
            tractor = booking.restoredSupportPositions.supportTractor,
            trailer = booking.restoredSupportPositions.supportTrailer
        }
        data.supportAttachment = booking.restoredSupportAttachment
    end
    if hire ~= nil then
        data.supportPositions = {
            tractor = self:getVehiclePersistencePosition(hire.tractor),
            trailer = self:getVehiclePersistencePosition(hire.trailer)
        }
        self:debugLogSupportPersistencePosition("SAVE_CAPTURE", "tractor", data.supportPositions.tractor)
        self:debugLogSupportPersistencePosition("SAVE_CAPTURE", "trailer", data.supportPositions.trailer)
        data.supportAttachment = self:getSupportAttachmentPersistenceData(hire)
    end

    return data
end

function ContractorHarvesting:savePersistenceToXML(xmlFile, key)
    if xmlFile == nil or key == nil then
        return
    end

    self:refreshWorkOrders()
    xmlFile:setInt(key .. "#workOrderSchemaVersion", 1)
    xmlFile:setInt(key .. "#nextWorkOrderId", self.nextWorkOrderId)
    xmlFile:setString(key .. "#harvestStateVersion", self.HARVEST_STATE_VERSION)
    xmlFile:setString(key .. "#fieldIdentity", "GIANTS_FARMLAND_ID")
    xmlFile:setString(key .. "#version", self.MOD_VERSION or "2.0.2")
    if self.restoredReturningEquipment ~= nil then
        self:saveBookingToXML(xmlFile, key .. ".returningEquipment", self.restoredReturningEquipment)
    end
    if self.hiredSupportEquipment ~= nil and ((self.activeJob == nil and self.activeBooking == nil) or self.hiredSupportEquipment.reservedForBookingId ~= nil) then
        local hire = self.hiredSupportEquipment
        self:saveBookingToXML(xmlFile, key .. ".returningEquipment", {
            fieldIdOrIndex = 0, farmId = hire.farmId, supportPackageId = hire.packageId,
            fieldName = "Equipment awaiting collection", price = 0
        }, true)
    end

    if self.customHireSpawn ~= nil then
        local spawnKey = key .. ".customHireSpawn"
        xmlFile:setBool(spawnKey .. "#exists", true)
        xmlFile:setFloat(spawnKey .. "#x", self.customHireSpawn.x or 0)
        xmlFile:setFloat(spawnKey .. "#y", self.customHireSpawn.y or 0)
        xmlFile:setFloat(spawnKey .. "#z", self.customHireSpawn.z or 0)
        xmlFile:setFloat(spawnKey .. "#angle", self.customHireSpawn.angle or 0)
        xmlFile:setString(spawnKey .. "#source", self.customHireSpawn.source or "saved custom hire spawn")
    end

    self:saveBookingToXML(xmlFile, key .. ".activeBooking", self.activeBooking)
    xmlFile:setInt(key .. ".bookingQueue#nextId", self.nextBookingId)
    xmlFile:setInt(key .. ".bookingQueue#count", #self.queuedBookings)
    for i, booking in ipairs(self.queuedBookings) do
        self:saveBookingToXML(xmlFile, string.format("%s.bookingQueue.booking(%d)", key, i-1), booking)
    end

    local activeJobData = self:getActiveJobPersistenceData()
    if activeJobData ~= nil then
        local activeKey = key .. ".activeContractor"
        self:saveWorkOrderIdentity(xmlFile, activeKey, activeJobData)
        xmlFile:setBool(activeKey .. "#exists", true)
        xmlFile:setString(activeKey .. "#pausedReason", activeJobData.pausedReason or "")
        xmlFile:setFloat(activeKey .. "#initialHarvestCompletion", activeJobData.initialHarvestCompletion or -1)
        xmlFile:setBool(activeKey .. "#harvestObserved", activeJobData.harvestObserved == true)
        xmlFile:setString(activeKey .. "#fieldIdOrIndex", tostring(activeJobData.fieldIdOrIndex or ""))
        xmlFile:setString(activeKey .. "#fieldName", tostring(activeJobData.fieldName or "field"))
        xmlFile:setInt(activeKey .. "#farmId", activeJobData.farmId or FarmManager.SINGLEPLAYER_FARM_ID)
        xmlFile:setFloat(activeKey .. "#areaHa", activeJobData.areaHa or 0)
        xmlFile:setFloat(activeKey .. "#price", activeJobData.price or 0)
        xmlFile:setFloat(activeKey .. "#basePrice", activeJobData.basePrice or activeJobData.price or 0)
        xmlFile:setFloat(activeKey .. "#baseHarvesting", activeJobData.baseHarvesting or 0)
        xmlFile:setFloat(activeKey .. "#waitingCharges", activeJobData.waitingCharges or 0)
        xmlFile:setFloat(activeKey .. "#strawCharge", activeJobData.strawCharge or 0)
        xmlFile:setFloat(activeKey .. "#startPremium", activeJobData.startPremium or 0)
        xmlFile:setString(activeKey .. "#supportPackageId", tostring(activeJobData.supportPackageId or self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE))
        xmlFile:setFloat(activeKey .. "#supportCharge", activeJobData.supportCharge or 0)
        xmlFile:setString(activeKey .. "#strawMode", tostring(activeJobData.strawMode or "swath"))
        xmlFile:setString(activeKey .. "#harvesterPackageId", tostring(activeJobData.harvesterPackageId or self.DEFAULT_HARVESTER_PACKAGE))
        xmlFile:setString(activeKey .. "#recommendedHarvesterPackageId", tostring(activeJobData.recommendedHarvesterPackageId or ""))
        xmlFile:setString(activeKey .. "#startOptionId", tostring(activeJobData.startOptionId or self.DEFAULT_START_OPTION))
        xmlFile:setString(activeKey .. "#workSpeedId", tostring(activeJobData.workSpeedId or self.DEFAULT_WORK_SPEED_OPTION))
        xmlFile:setFloat(activeKey .. "#workSpeedKmh", activeJobData.workSpeedKmh or 0)
        xmlFile:setFloat(activeKey .. "#workSpeedPremium", activeJobData.workSpeedPremium or 0)
        xmlFile:setBool(activeKey .. "#preFinishUnloadDone", activeJobData.preFinishUnloadDone == true)
        xmlFile:setFloat(activeKey .. "#fuelLitresUsed", activeJobData.fuelLitresUsed or 0)
        xmlFile:setFloat(activeKey .. "#defLitresUsed", activeJobData.defLitresUsed or 0)
        xmlFile:setFloat(activeKey .. "#fuelCharge", activeJobData.fuelCharge or 0)
        xmlFile:setBool(activeKey .. "#fuelChargeApplied", activeJobData.fuelChargeApplied == true)

        local function savePosition(parentKey, role, position)
            if position == nil then
                return
            end
            local roleKey = parentKey .. ".position." .. role
            xmlFile:setBool(roleKey .. "#exists", true)
            xmlFile:setFloat(roleKey .. "#x", position.x or 0)
            xmlFile:setFloat(roleKey .. "#y", position.y or 0)
            xmlFile:setFloat(roleKey .. "#z", position.z or 0)
            xmlFile:setFloat(roleKey .. "#angle", position.angle or 0)
            self:debugLogSupportPersistencePosition("SAVE_XML", role, position)
        end

        if activeJobData.contractorPositions ~= nil then
            savePosition(activeKey, "contractorCombine", activeJobData.contractorPositions.combine)
            savePosition(activeKey, "contractorHeader", activeJobData.contractorPositions.header)
        end
        if activeJobData.supportPositions ~= nil then
            savePosition(activeKey, "supportTractor", activeJobData.supportPositions.tractor)
            savePosition(activeKey, "supportTrailer", activeJobData.supportPositions.trailer)
        end
        if activeJobData.supportAttachment ~= nil then
            local attachmentKey = activeKey .. ".supportAttachment"
            xmlFile:setBool(attachmentKey .. "#exists", true)
            xmlFile:setBool(attachmentKey .. "#tractorTrailerAttached", activeJobData.supportAttachment.tractorTrailerAttached == true)
            if activeJobData.supportAttachment.jointDescIndex ~= nil then
                xmlFile:setInt(attachmentKey .. "#jointDescIndex", activeJobData.supportAttachment.jointDescIndex)
            end
            if activeJobData.supportAttachment.inputJointDescIndex ~= nil then
                xmlFile:setInt(attachmentKey .. "#inputJointDescIndex", activeJobData.supportAttachment.inputJointDescIndex)
            end
        end

        chLog("Saved active contractor job for %s for adoption on reload", tostring(activeJobData.fieldName))
    end

    if self.supportReturnState ~= nil and self.supportReturnState.active == true then
        local returnKey = key .. ".supportReturn"
        local state = self.supportReturnState
        xmlFile:setBool(returnKey .. "#exists", true)
        xmlFile:setFloat(returnKey .. "#remainingMs", state.remainingMs or 0)
        xmlFile:setFloat(returnKey .. "#remainingRealMs", state.remainingRealMs or self.SUPPORT_RETURN_MIN_REAL_MS)
        xmlFile:setFloat(returnKey .. "#lastDayTime", state.lastDayTime or self:getCurrentDayTimeMs())
        xmlFile:setBool(returnKey .. "#warningOneHourSent", state.warningOneHourSent == true)
        xmlFile:setBool(returnKey .. "#warningFifteenMinSent", state.warningFifteenMinSent == true)
        xmlFile:setBool(returnKey .. "#overrunActive", state.overrunActive == true)
        xmlFile:setFloat(returnKey .. "#overrunChargeAccumulatorMs", state.overrunChargeAccumulatorMs or 0)
        xmlFile:setFloat(returnKey .. "#totalOverrunCharge", state.totalOverrunCharge or 0)
        xmlFile:setFloat(returnKey .. "#lastBlockedWarningDayTime", state.lastBlockedWarningDayTime or self:getCurrentDayTimeMs())
        xmlFile:setString(returnKey .. "#reason", tostring(state.reason or "harvester finished"))
        chLog("[SupportReturn] Saved support return state remaining=%s overrun=%s total=£%d", self:formatDuration(state.remainingMs or 0),
            tostring(state.overrunActive == true), math.floor((state.totalOverrunCharge or 0) + 0.5))
    end
end

function ContractorHarvesting:loadPersistenceFromXML(xmlFile, key)
    if xmlFile == nil or key == nil then
        return
    end

    self:resetWorkOrders(xmlFile:getInt(key .. "#nextWorkOrderId", 1))
    local persistenceVersion = xmlFile:getString(key .. "#harvestStateVersion", xmlFile:getString(key .. "#version", "2.0.2"))
    self.restoredReturningEquipment = self:loadBookingFromXML(xmlFile, key .. ".returningEquipment")
    self.queuedBookings = {}
    self.nextBookingId = math.max(1, xmlFile:getInt(key .. ".bookingQueue#nextId", 1))
    for i = 0, xmlFile:getInt(key .. ".bookingQueue#count", 0)-1 do
        local booking = self:loadBookingFromXML(xmlFile, string.format("%s.bookingQueue.booking(%d)", key, i))
        if booking ~= nil then
            self:ensureBookingId(booking)
            table.insert(self.queuedBookings, booking)
        end
    end
    local spawnKey = key .. ".customHireSpawn"
    if xmlFile:getBool(spawnKey .. "#exists", false) then
        self.customHireSpawn = {
            x = xmlFile:getFloat(spawnKey .. "#x", 0),
            y = xmlFile:getFloat(spawnKey .. "#y", 0),
            z = xmlFile:getFloat(spawnKey .. "#z", 0),
            angle = xmlFile:getFloat(spawnKey .. "#angle", 0),
            source = xmlFile:getString(spawnKey .. "#source", "saved custom hire spawn")
        }
        chLog("Restored custom hire equipment spawn at %.1f %.1f", self.customHireSpawn.x or 0, self.customHireSpawn.z or 0)
        self:refreshHireSpawnMarker()
    end

    local returnKey = key .. ".supportReturn"
    if xmlFile:getBool(returnKey .. "#exists", false) then
        self.supportReturnState = {
            active = true,
            reason = xmlFile:getString(returnKey .. "#reason", "harvester finished"),
            remainingMs = xmlFile:getFloat(returnKey .. "#remainingMs", self.SUPPORT_RETURN_GRACE_MS or 0),
            remainingRealMs = xmlFile:getFloat(returnKey .. "#remainingRealMs", self.SUPPORT_RETURN_MIN_REAL_MS or 900000),
            lastDayTime = self:getCurrentDayTimeMs(),
            warningOneHourSent = xmlFile:getBool(returnKey .. "#warningOneHourSent", false),
            warningFifteenMinSent = xmlFile:getBool(returnKey .. "#warningFifteenMinSent", false),
            overrunActive = xmlFile:getBool(returnKey .. "#overrunActive", false),
            overrunChargeAccumulatorMs = xmlFile:getFloat(returnKey .. "#overrunChargeAccumulatorMs", 0),
            totalOverrunCharge = xmlFile:getFloat(returnKey .. "#totalOverrunCharge", 0),
            lastBlockedWarningDayTime = self:getCurrentDayTimeMs()
        }
        chLog("[SupportReturn] Restored support return state remaining=%s overrun=%s total=£%d", self:formatDuration(self.supportReturnState.remainingMs or 0),
            tostring(self.supportReturnState.overrunActive == true), math.floor((self.supportReturnState.totalOverrunCharge or 0) + 0.5))
    end

    local activeKey = key .. ".activeContractor"
    if xmlFile:getBool(activeKey .. "#exists", false) then
        local function loadPosition(parentKey, role)
            local roleKey = parentKey .. ".position." .. role
            if not xmlFile:getBool(roleKey .. "#exists", false) then
                return nil
            end
            local position = {
                x = xmlFile:getFloat(roleKey .. "#x", 0),
                y = xmlFile:getFloat(roleKey .. "#y", 0),
                z = xmlFile:getFloat(roleKey .. "#z", 0),
                angle = xmlFile:getFloat(roleKey .. "#angle", 0)
            }
            self:debugLogSupportPersistencePosition("LOAD_XML", role, position)
            return position
        end

        local supportPackageId = xmlFile:getString(activeKey .. "#supportPackageId", self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE)
        local supportPackage = self:getSupportEquipmentPackage(supportPackageId) or self:getSupportEquipmentPackage(self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE)
        local supportAttachment = nil
        local attachmentKey = activeKey .. ".supportAttachment"
        if xmlFile:getBool(attachmentKey .. "#exists", false) then
            supportAttachment = {
                tractorTrailerAttached = xmlFile:getBool(attachmentKey .. "#tractorTrailerAttached", false),
                jointDescIndex = xmlFile:getInt(attachmentKey .. "#jointDescIndex"),
                inputJointDescIndex = xmlFile:getInt(attachmentKey .. "#inputJointDescIndex")
            }
        end

        self.restoredActiveContractor = {
            persistenceVersion = persistenceVersion,
            pausedReason = xmlFile:getString(activeKey .. "#pausedReason", ""),
            initialHarvestCompletion = xmlFile:getFloat(activeKey .. "#initialHarvestCompletion", -1),
            harvestObserved = xmlFile:getBool(activeKey .. "#harvestObserved", false),
            fieldIdOrIndex = tonumber(xmlFile:getString(activeKey .. "#fieldIdOrIndex", "")) or xmlFile:getString(activeKey .. "#fieldIdOrIndex", ""),
            fieldName = xmlFile:getString(activeKey .. "#fieldName", "field"),
            farmId = xmlFile:getInt(activeKey .. "#farmId", FarmManager.SINGLEPLAYER_FARM_ID),
            areaHa = xmlFile:getFloat(activeKey .. "#areaHa", 0),
            price = xmlFile:getFloat(activeKey .. "#price", 0),
            basePrice = xmlFile:getFloat(activeKey .. "#basePrice", 0),
            baseHarvesting = xmlFile:getFloat(activeKey .. "#baseHarvesting", 0),
            waitingCharges = xmlFile:getFloat(activeKey .. "#waitingCharges", 0),
            strawCharge = xmlFile:getFloat(activeKey .. "#strawCharge", 0),
            startPremium = xmlFile:getFloat(activeKey .. "#startPremium", 0),
            supportPackageId = supportPackage ~= nil and supportPackage.id or supportPackageId,
            supportPackage = supportPackage,
            supportCharge = xmlFile:getFloat(activeKey .. "#supportCharge", 0),
            strawMode = xmlFile:getString(activeKey .. "#strawMode", "swath"),
            harvesterPackageId = xmlFile:getString(activeKey .. "#harvesterPackageId", self.DEFAULT_HARVESTER_PACKAGE),
            recommendedHarvesterPackageId = xmlFile:getString(activeKey .. "#recommendedHarvesterPackageId", ""),
            startOptionId = xmlFile:getString(activeKey .. "#startOptionId", self.DEFAULT_START_OPTION),
            workSpeedId = xmlFile:getString(activeKey .. "#workSpeedId", self.DEFAULT_WORK_SPEED_OPTION),
            workSpeedKmh = xmlFile:getFloat(activeKey .. "#workSpeedKmh", 0),
            workSpeedPremium = xmlFile:getFloat(activeKey .. "#workSpeedPremium", 0),
            preFinishUnloadDone = xmlFile:getBool(activeKey .. "#preFinishUnloadDone", false),
            fuelLitresUsed = xmlFile:getFloat(activeKey .. "#fuelLitresUsed", 0),
            defLitresUsed = xmlFile:getFloat(activeKey .. "#defLitresUsed", 0),
            fuelCharge = xmlFile:getFloat(activeKey .. "#fuelCharge", 0),
            fuelChargeApplied = xmlFile:getBool(activeKey .. "#fuelChargeApplied", false),
            contractorPositions = {
                combine = loadPosition(activeKey, "contractorCombine"),
                header = loadPosition(activeKey, "contractorHeader")
            },
            supportPositions = nil,
            supportAttachment = supportAttachment,
            timeoutMs = 30000
        }

        self:readWorkOrderIdentity(xmlFile, activeKey, self.restoredActiveContractor)
        self:refreshWorkOrders()
        local supportTractorPosition = loadPosition(activeKey, "supportTractor")
        local supportTrailerPosition = loadPosition(activeKey, "supportTrailer")
        if supportTractorPosition ~= nil or supportTrailerPosition ~= nil then
            self.restoredActiveContractor.supportPositions = {
                supportTractor = supportTractorPosition,
                supportTrailer = supportTrailerPosition
            }
        end

        chLog("[PersistenceDebug] ACTIVE_ADOPT queued for active contractor job %s", tostring(self.restoredActiveContractor.fieldName))
        return
    end

    local bookingKey = key .. ".activeBooking"
    if not xmlFile:getBool(bookingKey .. "#exists", false) then
        self:refreshWorkOrders()
        return
    end

    if self.activeJob ~= nil or self.activeBooking ~= nil then
        chLog("Skipped restoring pending booking because another contractor state is already active")
        return
    end

    self.activeBooking = self:loadBookingFromXML(xmlFile, bookingKey)
    if self.activeBooking == nil then return end
    self:ensureBookingId(self.activeBooking)
    self:refreshWorkOrders()
    local supportPackage = self.activeBooking.supportPackage
    local restoredSupportPositions = self.activeBooking.restoredSupportPositions
    if supportPackage ~= nil and supportPackage.id ~= "none" then
        if restoredSupportPositions ~= nil then
            self.activeBooking.restoredSupportAdoptionPending = true
            self.activeBooking.restoredSupportAdoptionStartedAt = g_time or 0
            self.activeBooking.restoredSupportAdoptionLastTry = 0
            self.activeBooking.restoredSupportAdoptionTimeoutMs = 30000
            chLog("[PersistenceDebug] ADOPT_DELAYED support equipment adoption queued; waiting for basegame vehicle load")
        end
    end

    chLog("Restored pending booking for %s. Contractor due in %s", tostring(self.activeBooking.fieldName), self:formatDuration(self.activeBooking.remainingDelayMs or 0))
    if not self.silentPersistenceLoad and g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(
            FSBaseMission.INGAME_NOTIFICATION_INFO,
            string.format("Contractor booking restored. Due in %s.", self:formatDuration(self.activeBooking.remainingDelayMs or 0))
        )
    end
end

function ContractorHarvesting.saveToXMLFile()
    -- Do not replace a save whose collection could not be decoded.
    if ContractorHarvesting.persistenceRecoveryError ~= nil then return end
    if g_currentMission == nil or g_currentMission.missionInfo == nil then
        return
    end

    local savegameDirectory = g_currentMission.missionInfo.savegameDirectory
    if savegameDirectory == nil then
        return
    end

    local filename = savegameDirectory .. "/contractorHarvesting.xml"
    local key = "contractorHarvesting"
    local xmlFile = XMLFile.create("contractorHarvesting", filename, key)
    if xmlFile ~= nil then
        if ContractorHarvesting:savePersistenceToXML(xmlFile, key) ~= false then xmlFile:save() end
        xmlFile:delete()
    end
end

function ContractorHarvesting.loadFromXMLFile()
    if g_currentMission == nil or g_currentMission.missionInfo == nil then
        return
    end

    local savegameDirectory = g_currentMission.missionInfo.savegameDirectory
    if savegameDirectory == nil then
        return
    end

    local filename = savegameDirectory .. "/contractorHarvesting.xml"
    local key = "contractorHarvesting"
    local xmlFile = XMLFile.loadIfExists("contractorHarvesting", filename)
    if xmlFile ~= nil then
        ContractorHarvesting:loadPersistenceFromXML(xmlFile, key)
        xmlFile:delete()
    end
end

function ContractorHarvesting:getCurrentDayTimeMs()
    if g_currentMission ~= nil and g_currentMission.environment ~= nil and g_currentMission.environment.dayTime ~= nil then
        return g_currentMission.environment.dayTime
    end

    return g_time or 0
end

function ContractorHarvesting:bookingHasSupportPackage(booking)
    if booking == nil then
        return false
    end

    local package = booking.supportPackage or self:getSupportEquipmentPackage(booking.supportPackageId)
    return package ~= nil and package.id ~= nil and package.id ~= "none"
end

function ContractorHarvesting:deliverSupportEquipmentForBooking(booking)
    if not self:bookingHasSupportPackage(booking) then
        return true
    end

    if self.hiredSupportEquipment ~= nil then
        booking.supportDeliveryDone = true
        return true
    end

    if booking.restoredSupportAdoptionPending == true then
        return true
    end

    local ok, reason = self:spawnSupportEquipmentForBooking(booking)
    if not ok then
        return false, reason
    end

    booking.supportDeliveryDone = true

    local deliveryMessage = string.format(
        "Hired support equipment has been delivered for the contractor job on %s.",
        tostring(booking.fieldName or "your field")
    )

    if not self:sendPhoneNotification(
        booking.farmId,
        "Support Equipment Delivered",
        deliveryMessage,
        "supportDelivery"
    ) and g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(
            FSBaseMission.INGAME_NOTIFICATION_INFO,
            "Hired support equipment has been delivered for the contractor job."
        )
    end

    return true
end

function ContractorHarvesting:cancelBookingAfterSupportDeliveryFailure(booking, reason)
    if booking == nil then
        return
    end

    self:chargeFarm(booking.farmId, -(booking.price or 0), nil, booking, "refund")
    self:cleanupBookingSupportEquipment(booking)
    self.activeBooking = nil

    chLog("Support equipment delivery failed; booking cancelled and refunded: %s", tostring(reason))

    if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(
            FSBaseMission.INGAME_NOTIFICATION_CRITICAL,
            "Support equipment could not be delivered. Contractor booking cancelled and refunded."
        )
    end
end

function ContractorHarvesting:updateActiveBooking(dt)
    if self.persistenceRecoveryError ~= nil or #(self.deferredRecoveryOperations or {}) > 0 then self:recordDispatchGate("RECOVERY_PENDING"); return end
    for _, queued in ipairs(self.queuedBookings) do self:refreshBookingRemainingTime(queued) end
    if self.activeJob ~= nil or self.restoredActiveContractor ~= nil or self.restoredReturningEquipment ~= nil then
        self:recordDispatchGate(self.activeJob ~= nil and "JOB_OCCUPIED" or "RECOVERY_PENDING"); return
    end
    if self.activeBooking == nil then
        local nextIndex = self:selectNextBookingIndex(self.supportReturnState ~= nil)
        local candidate = nextIndex ~= nil and self.queuedBookings[nextIndex] or nil
        if candidate ~= nil and self:canDispatchWithCurrentSupport(candidate) then
            self.activeBooking = table.remove(self.queuedBookings, nextIndex)
            self:recordDispatchGate("SELECTED", self.activeBooking)
        end
    end
    local booking = self.activeBooking
    if booking == nil then
        self:recordDispatchGate("NO_ELIGIBLE_CANDIDATE")
        return
    end

    if self.activeJob ~= nil then
        return
    end

    if not self:canHireOnField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex), booking.farmId) then
        self:recordDispatchGate("FIELD_ACCESS", booking)
        if booking.blockedReason == nil then
            booking.blockedReason = "Field access is unavailable. Booking and queue retained; restore access or cancel this booking for a full refund."
            Logging.info("[ContractorHarvesting] Booking #%s paused: farmland=%s farm=%s access unavailable", tostring(booking.bookingId), tostring(booking.fieldIdOrIndex), tostring(booking.farmId))
            self:showContractorUiMessage(booking.blockedReason)
        end
        return
    end
    booking.blockedReason = nil
    if booking.restoredSupportAdoptionPending then self:recordDispatchGate("SUPPORT_ADOPTION_PENDING", booking); return end
    if self.hiredSupportEquipment ~= nil and self.hiredSupportEquipment.loadFailed then
        self:recordDispatchGate("SUPPORT_LOAD_FAILED", booking)
        self:cancelBookingAfterSupportDeliveryFailure(booking, "Support vehicle failed to load")
        return
    end
    if self.hiredSupportEquipment ~= nil and (self.hiredSupportEquipment.pendingLoads or 0) > 0 then self:recordDispatchGate("SUPPORT_LOADING", booking); return end
    self:refreshBookingRemainingTime(booking)
    self:recordDispatchGate((booking.remainingDelayMs or 0) > 0 and "WAITING_APPOINTMENT" or "READY", booking)

    if self:bookingHasSupportPackage(booking) and self.hiredSupportEquipment == nil and booking.restoredSupportAdoptionPending ~= true then
        local leadMs = self.SUPPORT_DELIVERY_LEAD_MS or self.MS_PER_INGAME_HOUR or 3600000
        if (booking.remainingDelayMs or 0) <= leadMs then
            local ok, reason = self:deliverSupportEquipmentForBooking(booking)
            if not ok then
                self:recordDispatchGate("SUPPORT_DELIVERY_FAILED", booking)
                self:cancelBookingAfterSupportDeliveryFailure(booking, reason)
                return
            end
        end
    end

    if booking.remainingDelayMs <= 0 then
        if self:bookingHasSupportPackage(booking) and self.hiredSupportEquipment == nil and booking.restoredSupportAdoptionPending ~= true then
            local ok, reason = self:deliverSupportEquipmentForBooking(booking)
            if not ok then
                self:recordDispatchGate("SUPPORT_DELIVERY_FAILED", booking)
                self:cancelBookingAfterSupportDeliveryFailure(booking, reason)
                return
            end
        end

        if self.hiredSupportEquipment ~= nil and (self.hiredSupportEquipment.pendingLoads or 0) > 0 then self:recordDispatchGate("SUPPORT_LOADING", booking); return end
        if self.hiredSupportEquipment ~= nil and self:bookingHasSupportPackage(booking) then
            self.hiredSupportEquipment.reservedForBookingId = nil
            self.hiredSupportEquipment.currentBookingId = booking.bookingId
        end
        if not self:startContractorFromBooking(booking) and self._dispatchGate ~= "SUPPORT_CLAIM" and self._dispatchGate ~= "START_FAILED" then
            self:recordDispatchGate("START_REJECTED", booking)
        end
    end
end

function ContractorHarvesting:formatDuration(ms)
    ms = math.max(0, ms or 0)
    local totalMinutes = math.floor((ms / 60000) + 0.5)
    local hours = math.floor(totalMinutes / 60)
    local minutes = totalMinutes % 60

    if hours > 0 and minutes > 0 then
        return string.format("%d h %02d min", hours, minutes)
    elseif hours > 0 then
        return string.format("%d h", hours)
    end

    return string.format("%d min", minutes)
end

function ContractorHarvesting:getStartOption(optionId)
    if optionId == nil then
        return self.START_OPTIONS[self.DEFAULT_START_OPTION]
    end

    local value = string.lower(tostring(optionId))
    if value == "urgent" then
        value = "emergency"
    elseif value == "cheap" or value == "discount" then
        value = "flexible"
    end

    return self.START_OPTIONS[value]
end

function ContractorHarvesting:getWorkSpeedOption(optionId)
    if optionId == nil then
        return self.WORK_SPEED_OPTIONS[self.DEFAULT_WORK_SPEED_OPTION]
    end

    local value = string.lower(tostring(optionId))
    if value == "standardspeed" or value == "normal" then
        value = "standard"
    elseif value == "real" or value == "realistic" then
        value = "realistic"
    elseif value == "careful" or value == "slow" then
        value = "slow"
    elseif value == "urgent" or value == "quick" then
        value = "fast"
    end

    return self.WORK_SPEED_OPTIONS[value]
end

function ContractorHarvesting:getWorkSpeedTitle(optionId, option)
    option = option or self:getWorkSpeedOption(optionId)
    if option == nil then
        return tostring(optionId or self.DEFAULT_WORK_SPEED_OPTION)
    end

    return string.format("%s (%d km/h)", tostring(option.title), math.floor((option.speedKmh or 0) + 0.5))
end

function ContractorHarvesting:normaliseDayTimeMs(dayTimeMs)
    local day = self.MS_PER_INGAME_DAY or 86400000
    local value = dayTimeMs or 0
    while value < 0 do
        value = value + day
    end
    while value >= day do
        value = value - day
    end
    return value
end

function ContractorHarvesting:formatDayTime(dayTimeMs)
    local value = self:normaliseDayTimeMs(dayTimeMs or 0)
    local totalMinutes = math.floor((value / 60000) + 0.5)
    local hours = math.floor(totalMinutes / 60) % 24
    local minutes = totalMinutes % 60
    return string.format("%02d:%02d", hours, minutes)
end

function ContractorHarvesting:getEstimatedStartTimeText(delayMs)
    local current = self:getCurrentDayTimeMs()
    return self:formatDayTime((current or 0) + (delayMs or 0))
end

function ContractorHarvesting:applyDaytimeStartProtection(delayMs, startOption)
    if startOption == nil or startOption.daytimeStartOnly ~= true then
        return delayMs or 0, false
    end

    local day = self.MS_PER_INGAME_DAY or 86400000
    local startWindow = self.DAYTIME_START_BEGIN_MS or (8 * 60 * 60 * 1000)
    local endWindow = self.DAYTIME_START_END_MS or (18 * 60 * 60 * 1000)
    local current = self:getCurrentDayTimeMs()
    local target = self:normaliseDayTimeMs((current or 0) + (delayMs or 0))
    local extra = 0

    if target < startWindow then
        extra = startWindow - target
    elseif target >= endWindow then
        extra = (day - target) + startWindow
    end

    return (delayMs or 0) + extra, extra > 0
end

function ContractorHarvesting:getStartOptionDelayMs(startOption, harvesterPackage)
    startOption = startOption or self.START_OPTIONS[self.DEFAULT_START_OPTION]
    local minHours = startOption.minHours or 0
    local maxHours = startOption.maxHours or minHours

    if maxHours < minHours then
        maxHours = minHours
    end

    local randomHours = minHours
    if maxHours > minHours then
        randomHours = minHours + (math.random() * (maxHours - minHours))
    end

    local packageMultiplier = 1
    if harvesterPackage ~= nil then
        if harvesterPackage.id == "small" then
            packageMultiplier = 0.85
        elseif harvesterPackage.id == "large" or harvesterPackage.id == "forage" then
            packageMultiplier = 1.20
        end
    end

    local baseDelayMs = math.max(1, randomHours * packageMultiplier * self.MS_PER_INGAME_HOUR)
    local adjustedDelayMs, daytimeAdjusted = self:applyDaytimeStartProtection(baseDelayMs, startOption)
    return adjustedDelayMs, baseDelayMs, daytimeAdjusted
end

function ContractorHarvesting:createBookingFromQuote(quote)
    if quote == nil then
        return "No contractor quote available."
    end

    local field = self:getFieldByIdOrIndex(quote.fieldIdOrIndex)
    if quote.farmId ~= g_currentMission:getFarmId() or not self:canHireOnField(field, quote.farmId) then
        return "This farm no longer has authority to hire on that field."
    end
    if self:hasBookingForField(quote.fieldIdOrIndex) then return "A contractor is already booked for this field." end
    if #self.queuedBookings + (self.activeBooking ~= nil and 1 or 0) >= self.MAX_BOOKINGS then
        return "The contractor booking queue is full."
    end
    if not self:chargeFarm(quote.farmId, quote.price or 0, nil, quote, "booking") then
        return string.format("Payment or invoice unavailable for contractor quote: £%d", math.floor((quote.price or 0) + 0.5))
    end

    local booking = {
        bookingId = self.nextBookingId,
        rffInvoice = quote.rffInvoice,
        field = self:getFieldByIdOrIndex(quote.fieldIdOrIndex),
        fieldIdOrIndex = quote.fieldIdOrIndex,
        fieldName = quote.fieldName,
        farmId = quote.farmId,
        areaHa = quote.areaHa,
        price = quote.price,
        basePrice = quote.price,
        baseHarvesting = quote.baseHarvesting,
        strawCharge = quote.strawCharge,
        startPremium = quote.startPremium,
        supportPackageId = quote.supportPackageId,
        supportPackage = quote.supportPackage,
        supportCharge = quote.supportCharge or 0,
        strawMode = quote.strawMode,
        harvesterPackageId = quote.harvesterPackageId,
        harvesterPackage = quote.harvesterPackage,
        serviceType = quote.harvesterPackage ~= nil and quote.harvesterPackage.serviceType or "combine",
        recommendedHarvesterPackageId = quote.recommendedHarvesterPackageId,
        startOptionId = quote.startOptionId,
        startOption = quote.startOption,
        workSpeedId = quote.workSpeedId,
        workSpeedOption = quote.workSpeedOption,
        workSpeedKmh = quote.workSpeedKmh,
        workSpeedPremium = quote.workSpeedPremium or 0,
        delayMs = quote.delayMs or 0,
        baseDelayMs = quote.baseDelayMs or quote.delayMs or 0,
        daytimeAdjusted = quote.daytimeAdjusted == true,
        remainingDelayMs = quote.delayMs or 0,
        lastDayTime = self:getCurrentDayTimeMs()
    }

    self.nextBookingId = self.nextBookingId + 1
    self:ensureWorkOrderIdentity(booking)
    table.insert(self.queuedBookings, booking)
    self:refreshWorkOrders()
    Logging.info("[ContractorHarvesting] Booked #%s: farmland=%s field=%s farm=%s", tostring(booking.bookingId), tostring(booking.fieldIdOrIndex),
        tostring(booking.fieldName), tostring(booking.farmId))
    local packageTitle = quote.harvesterPackage ~= nil and quote.harvesterPackage.title or tostring(quote.harvesterPackageId)
    local startTitle = quote.startOption ~= nil and quote.startOption.title or tostring(quote.startOptionId)
    local message = string.format(
        "%s contractor booked for %s. Service charge £%d. Start option: %s. Estimated arrival in %s, around %s.",
        tostring(packageTitle),
        tostring(quote.fieldName),
        math.floor((quote.price or 0) + 0.5),
        tostring(startTitle),
        self:formatDuration(quote.delayMs or 0),
        self:getEstimatedStartTimeText(quote.delayMs or 0)
    )

    if quote.supportPackage ~= nil and quote.supportPackage.id ~= nil and quote.supportPackage.id ~= "none" then
        message = message .. " Hired support equipment will arrive about 1 hour before the contractor."
    end

    chLog("Booked %s contractor for %s. Price £%d, start=%s, delay=%s, strawMode=%s",
        tostring(packageTitle),
        tostring(quote.fieldName),
        math.floor((quote.price or 0) + 0.5),
        tostring(quote.startOptionId),
        self:formatDuration(quote.delayMs or 0),
        tostring(quote.strawMode)
    )

    if quote.rffInvoice then message = message .. " RFF supplier invoice raised; pay it in Farm Business > Invoices. Fuel / DEF and waiting charges are billed separately." end
    return message .. " Booking #" .. booking.bookingId .. ". Attendance may be delayed by earlier work or equipment collection."
end

function ContractorHarvesting:startContractorFromBooking(booking)
    if self.persistenceRecoveryError ~= nil or self.restoredActiveContractor ~= nil or self.restoredReturningEquipment ~= nil
        or #(self.deferredRecoveryOperations or {}) > 0
        or booking == nil or booking ~= self.activeBooking or self.activeJob ~= nil then
        return false
    end

    local field = self:getFieldByIdOrIndex(booking.fieldIdOrIndex)
    if not self:canHireOnField(field, booking.farmId) then
        self:cleanupBookingSupportEquipment(booking)
        self:chargeFarm(booking.farmId, -(booking.price or 0), nil, booking, "refund")
        self.activeBooking = nil
        chLog("Contractor booking failed at arrival: field no longer available")
        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_CRITICAL, "Contractor booking failed; quote refunded.")
        end
        return false
    end

    self.activeJob = {
        state = "SPAWNING",
        field = field,
        fieldIdOrIndex = booking.fieldIdOrIndex,
        fieldName = booking.fieldName,
        farmId = booking.farmId,
        areaHa = booking.areaHa,
        price = booking.price,
        basePrice = booking.basePrice or booking.price,
        waitingCharges = 0,
        strawMode = booking.strawMode,
        harvesterPackageId = booking.harvesterPackageId,
        harvesterPackage = booking.harvesterPackage,
        serviceType = booking.harvesterPackage ~= nil and booking.harvesterPackage.serviceType or "combine",
        recommendedHarvesterPackageId = booking.recommendedHarvesterPackageId,
        startOptionId = booking.startOptionId,
        startOption = booking.startOption,
        startPremium = booking.startPremium or 0,
        workSpeedId = booking.workSpeedId or self.DEFAULT_WORK_SPEED_OPTION,
        workSpeedOption = booking.workSpeedOption or self:getWorkSpeedOption(booking.workSpeedId),
        workSpeedKmh = booking.workSpeedKmh,
        workSpeedPremium = booking.workSpeedPremium or 0,
        supportPackageId = booking.supportPackageId,
        supportPackage = booking.supportPackage,
        supportCharge = booking.supportCharge or 0,
        combine = nil,
        header = nil,
        loadedVehicles = {},
        reportedFull = false,
        reportedWaitingEmpty = false,
        startAfter = nil,
        waitStartTime = nil,
        lastWaitingChargeTime = nil,
        fruitTypeIndex = nil,
        harvestProgressModifier = nil,
        harvestProgressPixels = nil,
        lastFieldProgressCheck = 0,
        lastLoggedCompletion = -1,
        preFinishUnloadDone = false,
        currentAIJob = nil,
        forcedFullWait = false,
        forcedFullWaitFillUnitIndex = nil,
        originalCropTankCapacity = nil,
        forcedCropTankCapacity = nil,
        nativeFullWaitStartedAt = nil,
        nativeResumeGraceUntil = nil,
        fuelAccountingInstalled = false,
        originalUpdateConsumers = nil,
        fuelAccountLevels = {},
        fuelLitresUsed = 0,
        defLitresUsed = 0,
        fuelCharge = 0,
        fuelChargeApplied = false
    }

    self:ensureWorkOrderIdentity(self.activeJob, booking)
    self.activeJob.executionGeneration = 1
    self.activeBooking = nil
    self:refreshWorkOrders()

    local ok, reason = self:spawnContractorVehicles(self.activeJob)
    if not ok then
        self:cleanupActiveJob(true)
        self:beginOperationSupportReturn(booking, "contractor arrival failed")
        self:chargeFarm(booking.farmId, -(booking.price or 0), nil, booking, "refund")
        chLog("Failed to spawn booked contractor vehicles: %s", tostring(reason))
        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_CRITICAL, "Contractor failed to arrive; quote refunded.")
        end
        return false
    end

    local packageTitle = booking.harvesterPackage ~= nil and booking.harvesterPackage.title or tostring(booking.harvesterPackageId)
    chLog("Booked %s contractor arrived for %s", tostring(packageTitle), tostring(booking.fieldName))

    local arrivalMessage = string.format(
        "%s contractor has arrived for %s and is preparing to start work.",
        tostring(packageTitle),
        tostring(booking.fieldName)
    )

    if not self:sendPhoneNotification(
        booking.farmId,
        "Contractor Arrived",
        arrivalMessage,
        "contractorArrival"
    ) and g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(
            FSBaseMission.INGAME_NOTIFICATION_INFO,
            arrivalMessage
        )
    end

    return true
end

function ContractorHarvesting:formatMoney(amount)
    amount = tonumber(amount) or 0
    if g_i18n ~= nil and g_i18n.formatMoney ~= nil then
        local ok, result = pcall(g_i18n.formatMoney, g_i18n, amount, 0, true, true)
        if ok and result ~= nil then
            return tostring(result)
        end

        ok, result = pcall(g_i18n.formatMoney, g_i18n, amount, 0)
        if ok and result ~= nil then
            return tostring(result)
        end
    end

    return string.format("£%d", math.floor(amount + 0.5))
end


function ContractorHarvesting:getEligibleFieldsForUi()
    local fields = {}
    if g_fieldManager == nil or g_fieldManager.getFields == nil then
        return fields
    end

    local farmId = g_currentMission ~= nil and g_currentMission:getFarmId() or FarmManager.SINGLEPLAYER_FARM_ID
    local allFields = g_fieldManager:getFields()
    if allFields == nil then
        return fields
    end

    for index, field in pairs(allFields) do
        if field ~= nil then
            local owner = field.getOwner ~= nil and field:getOwner() or nil
            local canUse = self:canHireOnField(field, farmId)
            if canUse then
                local areaHa = field.getAreaHa ~= nil and field:getAreaHa() or 0
                if areaHa > 0 and self:getFieldLookupIdFromFieldObject(field) ~= nil then
                    local fieldId = self:getFieldLookupIdFromFieldObject(field)
                    local fieldName = field.getName ~= nil and field:getName() or tostring(fieldId)
                    table.insert(fields, {
                        field = field,
                        index = index,
                        fieldId = fieldId,
                        lookupId = fieldId,
                        name = fieldName,
                        areaHa = areaHa
                    })
                end
            end
        end
    end

    table.sort(fields, function(a, b)
        return tostring(a.name or a.lookupId) < tostring(b.name or b.lookupId)
    end)

    return fields
end

function ContractorHarvesting:showContractorUiMessage(message)
    if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, tostring(message))
    end
    chLog("%s", tostring(message))
end

function ContractorHarvesting:isForagePackage(package)
    return package ~= nil and package.serviceType == "forage"
end

function ContractorHarvesting:isForageJob(job)
    if job == nil then
        return false
    end
    return self:isForagePackage(job.harvesterPackage) or job.serviceType == "forage" or job.strawMode == "forage"
end

function ContractorHarvesting:getFieldFruitName(field)
    local fruitTypeIndex = self:getFieldFruitTypeIndex(field)
    if fruitTypeIndex == nil or fruitTypeIndex == FruitType.UNKNOWN then
        return nil
    end
    local fruitDesc = g_fruitTypeManager ~= nil and g_fruitTypeManager:getFruitTypeByIndex(fruitTypeIndex) or nil
    if fruitDesc ~= nil and fruitDesc.name ~= nil then
        return string.lower(tostring(fruitDesc.name))
    end
    return nil
end

function ContractorHarvesting:isForageCropAllowed(field)
    local fruitName = self:getFieldFruitName(field)
    if fruitName == nil then
        return false, "unknown"
    end
    return self.FORAGE_ALLOWED_FRUITS[fruitName] == true, fruitName
end

function ContractorHarvesting:getStrawModeTitle(strawMode)
    if strawMode == "forage" then
        return "Not applicable"
    end
    return strawMode == "chop" and "Chop straw" or "Swath straw"
end

function ContractorHarvesting:getHarvesterPackageTitle(packageId, package)
    package = package or self:getHarvesterPackage(packageId)
    return package ~= nil and tostring(package.title) or tostring(packageId or "contractor")
end

function ContractorHarvesting:getSupportPackageTitle(packageId, package)
    package = package or self:getSupportEquipmentPackage(packageId)
    return package ~= nil and tostring(package.title) or tostring(packageId or "none")
end

function ContractorHarvesting:getStartOptionTitle(optionId, option)
    option = option or self:getStartOption(optionId)
    return option ~= nil and tostring(option.title) or tostring(optionId or "standard")
end

function ContractorHarvesting:safeCall(object, functionName, ...)
    if object == nil then
        return nil
    end

    local fn = object[functionName]
    if type(fn) ~= "function" then
        return nil
    end

    local ok, result = pcall(fn, object, ...)
    if ok then
        return result
    end

    return nil
end

function ContractorHarvesting:getWeatherObject()
    local mission = g_currentMission
    local environment = mission ~= nil and mission.environment or nil
    if environment == nil then
        return nil
    end

    return environment.weather or environment.weatherSystem or environment
end

function ContractorHarvesting:getRainIntensityFromValue(value)
    if value == nil then
        return nil
    end

    if type(value) == "boolean" then
        return value and 1 or 0
    end

    if type(value) == "number" then
        return value
    end

    if type(value) == "table" then
        local keys = {
            "rain",
            "rainScale",
            "rainFactor",
            "rainIntensity",
            "precipitation",
            "precipitationIntensity",
            "precipitationScale",
            "isRaining"
        }

        for _, key in ipairs(keys) do
            local result = self:getRainIntensityFromValue(value[key])
            if result ~= nil then
                return result
            end
        end
    end

    return nil
end

function ContractorHarvesting:getCurrentRainIntensity()
    local weather = self:getWeatherObject()
    if weather == nil then
        return 0
    end

    local methodNames = {
        "getIsRaining",
        "getRainScale",
        "getRainFallScale",
        "getRainfallScale",
        "getCurrentRainScale",
        "getCurrentRain",
        "getRainIntensity",
        "getPrecipitationIntensity",
        "getPrecipitationScale"
    }

    for _, methodName in ipairs(methodNames) do
        local result = self:getRainIntensityFromValue(self:safeCall(weather, methodName))
        if result ~= nil then
            return result
        end
    end

    local valueNames = {
        "isRaining",
        "rain",
        "rainScale",
        "rainFactor",
        "rainIntensity",
        "currentRain",
        "currentRainScale",
        "currentRainFactor",
        "precipitation",
        "precipitationIntensity",
        "precipitationScale",
        "currentWeather"
    }

    for _, valueName in ipairs(valueNames) do
        local result = self:getRainIntensityFromValue(weather[valueName])
        if result ~= nil then
            return result
        end
    end

    local mission = g_currentMission
    local environment = mission ~= nil and mission.environment or nil
    if environment ~= nil and environment ~= weather then
        for _, valueName in ipairs(valueNames) do
            local result = self:getRainIntensityFromValue(environment[valueName])
            if result ~= nil then
                return result
            end
        end
    end

    return 0
end

function ContractorHarvesting:getIsRainingNow()
    return (self:getCurrentRainIntensity() or 0) > 0.01
end

function ContractorHarvesting:getBookingCancellationQuote(booking)
    if booking ~= nil and booking.blockedReason ~= nil then
        local price = booking.basePrice or booking.price or 0
        return {invoiceValue=price, cancellationFee=0, refund=price, accessBlocked=true}
    end
    local invoiceValue = 0
    if booking ~= nil then
        invoiceValue = booking.price or booking.basePrice or 0
    end

    local rainProtected = self:getIsRainingNow() == true
    local cancellationFee = rainProtected and 0 or (invoiceValue * 0.25)
    local refund = math.max(0, invoiceValue - cancellationFee)

    return {
        invoiceValue = invoiceValue,
        cancellationFee = cancellationFee,
        refund = refund,
        rainProtected = rainProtected
    }
end

function ContractorHarvesting:getWeatherCancellationText()
    if self:getIsRainingNow() then
        return "Rain detected: cancellation charge waived."
    end

    return "No rain detected: normal cancellation terms apply."
end

function ContractorHarvesting:getPendingBookingDialogText(booking, includeCancellation)
    booking = booking or self.activeBooking
    if booking == nil then
        return "No contractor booking is pending."
    end

    local cancellationQuote = self:getBookingCancellationQuote(booking)
    local invoiceValue = cancellationQuote.invoiceValue or 0
    local cancellationFee = cancellationQuote.cancellationFee or 0
    local refund = cancellationQuote.refund or 0
    local rainProtected = cancellationQuote.rainProtected == true
    local supportTitle = self:getSupportPackageTitle(booking.supportPackageId, booking.supportPackage)
    local estimatedStartText = self:getEstimatedStartTimeText(booking.remainingDelayMs or booking.delayMs or 0)
    local startPolicyText = "May start at any time"
    if booking.startOption ~= nil and booking.startOption.daytimeStartOnly == true then
        startPolicyText = string.format("Daytime start window: %s-%s", self:formatDayTime(self.DAYTIME_START_BEGIN_MS), self:formatDayTime(self.DAYTIME_START_END_MS))
        if booking.daytimeAdjusted == true then
            startPolicyText = startPolicyText .. " (rolled to next daytime slot)"
        end
    end

    local text = string.format([[
Booking status: Pending arrival

Field: %s
Area: %.2f ha
Harvester: %s
Straw mode: %s
Start option: %s
Work speed: %s
Estimated arrival: in %s, around %s
%s

Support equipment: %s

Service charge: %s
Harvesting: %s
Straw handling: %s
Start adjustment: %s
Work-speed adjustment: %s
Support hire: %s]],
        tostring(booking.fieldName or "field"),
        booking.areaHa or 0,
        self:getHarvesterPackageTitle(booking.harvesterPackageId, booking.harvesterPackage),
        self:getStrawModeTitle(booking.strawMode),
        self:getStartOptionTitle(booking.startOptionId, booking.startOption),
        self:getWorkSpeedTitle(booking.workSpeedId, booking.workSpeedOption),
        self:formatDuration(booking.remainingDelayMs or booking.delayMs or 0),
        estimatedStartText,
        startPolicyText,
        supportTitle,
        self:formatMoney(invoiceValue),
        self:formatMoney(booking.baseHarvesting or 0),
        self:formatMoney(booking.strawCharge or 0),
        self:formatMoney(booking.startPremium or 0),
        self:formatMoney(booking.workSpeedPremium or 0),
        self:formatMoney(booking.supportCharge or 0)
    )
    if booking.blockedReason ~= nil then text = "PAUSED: " .. booking.blockedReason .. "\n\n" .. text end

    if includeCancellation == true then
        text = text .. string.format([[

Cancel this booking?
%s
Cancellation charge: %s%s
Refund due: %s]],
            cancellationQuote.accessBlocked and "Field access unavailable: full refund." or (rainProtected and "Rain detected: cancellation charge waived."
                or "No rain detected: normal cancellation terms apply."),
            self:formatMoney(cancellationFee),
            cancellationQuote.accessBlocked and " (access unavailable)" or (rainProtected and " (rain protection)" or " (25% of invoice)"),
            self:formatMoney(refund)
        )
    end

    return text
end

function ContractorHarvesting:getActiveContractDialogText(job)
    job = job or self.activeJob
    if job == nil then
        return "No active contractor job."
    end

    local supportTitle = self:getSupportPackageTitle(job.supportPackageId, job.supportPackage)
    local supportText = supportTitle
    if self.hiredSupportEquipment == nil then
        supportText = "None / already collected"
    elseif self.supportReturnState ~= nil and self.supportReturnState.active == true then
        if self.supportReturnState.overrunActive == true then
            supportText = string.format("%s - awaiting collection, overrun active (%s charged)", supportTitle, self:formatMoney(self.supportReturnState.totalOverrunCharge or 0))
        else
            supportText = string.format("%s - collection in %s", supportTitle, self:formatDuration(self.supportReturnState.remainingMs or 0))
        end
    else
        supportText = string.format("%s - tied to active harvest", supportTitle)
    end

    local statusPrefix = job.pausedReason ~= nil and ("PAUSED: " .. job.pausedReason .. "\n\n") or ""
    return statusPrefix .. string.format([[
Contract details

Field: %s
Area: %.2f ha
Harvester: %s
Straw mode: %s
Start option: %s
Work speed: %s

Support equipment: %s

Service charge: %s
Waiting charges: %s
Fuel/DEF charge so far: %s

Cancel job will stop the contractor harvester and remove contractor harvesting equipment. Any hired support equipment will enter its automatic return period.

%s]],
        tostring(job.fieldName or "field"),
        job.areaHa or 0,
        self:getHarvesterPackageTitle(job.harvesterPackageId, job.harvesterPackage),
        self:getStrawModeTitle(job.strawMode),
        self:getStartOptionTitle(job.startOptionId, job.startOption),
        self:getWorkSpeedTitle(job.workSpeedId, job.workSpeedOption),
        supportText,
        self:formatMoney(job.price or job.basePrice or 0),
        self:formatMoney(job.waitingCharges or 0),
        self:formatMoney(job.fuelCharge or 0),
        self:getWeatherCancellationText()
    )
end

function ContractorHarvesting:showContractorInfoDialog(title, text)
    title = tostring(title or "Farm Contractor Services")
    text = tostring(text or "")

    if InfoDialog ~= nil and InfoDialog.show ~= nil then
        InfoDialog.show(text, function() end, self, title)
    elseif g_gui ~= nil and g_gui.showInfoDialog ~= nil then
        g_gui:showInfoDialog(text, function() end, self, title)
    elseif OptionDialog ~= nil and OptionDialog.show ~= nil then
        OptionDialog.show(function(index)
        end, title, text, { "Close" })
    else
        self:showContractorUiMessage(text)
    end
end

function ContractorHarvesting:showPendingBookingManagementUi()
    local bookings = {}
    if self.activeBooking ~= nil then table.insert(bookings, self.activeBooking) end
    for _, booking in ipairs(self.queuedBookings) do table.insert(bookings, booking) end
    local options = {"Book another field"}
    for _, booking in ipairs(bookings) do
        table.insert(options, string.format("Booking #%s - %s", booking.bookingId, booking.fieldName))
    end
    OptionDialog.show(function(index)
        if index == 1 then self.contractorUiSelection = {}; self:showContractorUiFieldStep(); return end
        local booking = index ~= nil and bookings[index-1] or nil
        if booking == nil then return end
        OptionDialog.show(function(action)
            if action == 1 then self:showContractorInfoDialog("Booking", self:getPendingBookingDialogText(booking, false)) end
            if action == 2 then self:confirmCancelBookingFromUi(booking.bookingId) end
        end, "Booking #" .. booking.bookingId, "Attendance is subject to earlier work and equipment collection.", {"View booking", "Cancel booking"})
    end, "Contractor bookings", "One harvesting contractor works at a time.", options)
end

function ContractorHarvesting:confirmCancelBookingFromUi(bookingId)
    local booking = self:findBooking(bookingId)
    if booking == nil then
        self:showContractorUiMessage("No contractor booking is pending.")
        return
    end

    self.cancelBookingId = booking.bookingId
    local text = self:getPendingBookingDialogText(booking, true)
    if YesNoDialog ~= nil and YesNoDialog.show ~= nil then
        YesNoDialog.show(self.onCancelBookingDialogYesNo, self, text, "Cancel contractor booking")
    else
        local result = self:consoleCommandCancelBooking(booking.bookingId)
        self:showContractorUiMessage(result)
    end
end

function ContractorHarvesting:onCancelBookingDialogYesNo(yes)
    if yes ~= true then
        return
    end
    if self.cancelBookingId == nil then return end
    local result = self:consoleCommandCancelBooking(self.cancelBookingId)
    self.cancelBookingId = nil
    self:showContractorUiMessage(result)
end

function ContractorHarvesting:showActiveContractManagementUi()
    local job = self.activeJob
    if job == nil then
        self:showContractorUiMessage("No active contractor job.")
        return
    end

    self:ensureWorkOrderIdentity(job)
    local workOrderId = job.workOrderId
    local options = { "View contract", "End job without charge", "Cancel job", "Bookings / book another field", "Retry paused contractor", "Pause contractor" }
    OptionDialog.show(function(index)
        if index == nil then
            return
        elseif index == 1 then
            self:showContractorInfoDialog("Active contractor job", self:getActiveContractDialogText(job))
        elseif index == 2 then
            self:confirmEndActiveJobFromUi(workOrderId)
        elseif index == 3 then
            self:confirmCancelActiveJobFromUi(workOrderId)
        elseif index == 4 then
            self:showPendingBookingManagementUi()
        elseif index == 5 then
            self:showContractorUiMessage(self:consoleCommandRetryWorkOrder(workOrderId))
        elseif index == 6 then
            self:showContractorUiMessage(self:pauseWorkOrderForRecovery(workOrderId))
        end
    end, "Contractor job", string.format("Active on %s.", tostring(job.fieldName or "field")), options)
end

function ContractorHarvesting:confirmCancelActiveJobFromUi(workOrderId)
    local job = self.activeJob
    if job == nil or (workOrderId ~= nil and job.workOrderId ~= workOrderId) then
        self:showContractorUiMessage("No active contractor job.")
        return
    end

    self:ensureWorkOrderIdentity(job)
    workOrderId = job.workOrderId
    local text = self:getActiveContractDialogText(job) .. "\n\n" .. self:getWeatherCancellationText() .. "\n\nCancel this contractor job now?"
    if YesNoDialog ~= nil and YesNoDialog.show ~= nil then
        YesNoDialog.show(function(target, yes) target:onCancelActiveJobDialogYesNo(yes, workOrderId) end, self, text, "Cancel contractor job")
    else
        local result = self:consoleCommandCancelWorkOrder(workOrderId)
        self:showContractorUiMessage(result)
    end
end

function ContractorHarvesting:onCancelActiveJobDialogYesNo(yes, workOrderId)
    if yes ~= true then
        return
    end
    local result = self:consoleCommandCancelWorkOrder(workOrderId)
    self:showContractorUiMessage(result)
end

function ContractorHarvesting:openContractorOptionUi(fieldArg)
    local recovery = self.restoredActiveContractor or self.restoredReturningEquipment
    if self.persistenceRecoveryError ~= nil then return self.persistenceRecoveryError end
    if recovery ~= nil then
        return "Contractor recovery: " .. tostring(recovery.recoveryReason or "waiting for saved equipment") .. ". Existing work is retained."
    end
    if fieldArg ~= nil and self:hasBookingForField(tonumber(fieldArg)) then
        if self.activeJob ~= nil and self:getFieldByIdOrIndex(self.activeJob.fieldIdOrIndex) == self:getFieldByIdOrIndex(tonumber(fieldArg)) then
            self:showActiveContractManagementUi()
        else
            self:showPendingBookingManagementUi()
        end
        return "Contractor management menu opened."
    end
    if OptionDialog == nil or OptionDialog.show == nil then
        if self.activeJob ~= nil then
            return "Option dialog is not available. Use chCancelContractor or chReturnHireEquipment if relevant."
        elseif self.activeBooking ~= nil then
            return "Option dialog is not available. Use chCancelBooking."
        end
        return "Option dialog is not available. Use chQuoteContractor instead."
    end

    if fieldArg == nil and self.activeJob ~= nil then
        self:showActiveContractManagementUi()
        return "Contractor management menu opened."
    end
    if fieldArg == nil and (self.activeBooking ~= nil or #self.queuedBookings > 0) then
        self:showPendingBookingManagementUi()
        return "Contractor booking menu opened."
    end

    self.contractorUiSelection = {}

    local selectedFieldId = tonumber(fieldArg)
    if selectedFieldId ~= nil then
        local field = self:getFieldByIdOrIndex(selectedFieldId)
        if field == nil then
            return string.format("No field found for id/index %s", tostring(fieldArg))
        end
        if not self:canHireOnField(field, g_currentMission:getFarmId()) then return "This field is not owned or actively tenanted by your farm." end
        self.contractorUiSelection.fieldId = selectedFieldId
        self:showContractorUiHarvesterStep()
        return "Contractor hire menu opened."
    end

    self:showContractorUiFieldStep()
    return "Contractor hire menu opened."
end

function ContractorHarvesting:showContractorUiFieldStep()
    local fields = self:getEligibleFieldsForUi()
    if #fields == 0 then
        self:showContractorUiMessage("No owned/usable fields found for contractor hire.")
        self.contractorUiSelection = nil
        return
    end

    self.contractorUiFields = fields
    local options = {}
    for _, entry in ipairs(fields) do
        table.insert(options, string.format("%s - %.2f ha", tostring(entry.name), entry.areaHa or 0))
    end

    OptionDialog.show(function(index)
        if index == nil then
            self.contractorUiSelection = nil
            return
        end
        local entry = self.contractorUiFields ~= nil and self.contractorUiFields[index] or nil
        if entry == nil then
            self:showContractorUiMessage("Could not read selected field.")
            self.contractorUiSelection = nil
            return
        end
        self.contractorUiSelection.fieldId = entry.lookupId
        self:showContractorUiHarvesterStep()
    end, "Choose field", "Contractor harvesting", options)
end

function ContractorHarvesting:getUiCurrentFieldAreaHa()
    if self.contractorUiSelection == nil then
        return 0
    end
    local field = self:getFieldByIdOrIndex(self.contractorUiSelection.fieldId)
    if field ~= nil and field.getAreaHa ~= nil then
        return field:getAreaHa()
    end
    return 0
end

function ContractorHarvesting:showContractorUiHarvesterStep()
    local areaHa = self:getUiCurrentFieldAreaHa()
    local recommendedId = self:getRecommendedHarvesterPackageId(areaHa)
    local ids = { "small", "medium", "large", "forage" }
    self.contractorUiHarvesterIds = ids
    local options = {}
    for _, id in ipairs(ids) do
        local package = self.HARVESTER_PACKAGES[id]
        local suffix = id == recommendedId and " (rec.)" or ""
        table.insert(options, string.format("%s%s - %s + %s/ha", package.title, suffix, self:formatMoney(package.calloutFee or 0), self:formatMoney(package.ratePerHa or 0)))
    end

    OptionDialog.show(function(index)
        if index == nil then
            self.contractorUiSelection = nil
            return
        end
        local id = self.contractorUiHarvesterIds ~= nil and self.contractorUiHarvesterIds[index] or nil
        if id == nil then
            self:showContractorUiMessage("Could not read selected harvester package.")
            self.contractorUiSelection = nil
            return
        end
        self.contractorUiSelection.harvesterPackageId = id
        local package = self:getHarvesterPackage(id)
        if self:isForagePackage(package) then
            self.contractorUiSelection.strawMode = "forage"
            self:showContractorUiStartStep()
        else
            self:showContractorUiStrawStep()
        end
    end, "Choose harvester package", string.format("Field area: %.2f ha", areaHa), options)
end

function ContractorHarvesting:showContractorUiStrawStep()
    self.contractorUiStrawIds = { "swath", "chop" }
    local options = {
        string.format("Swath straw - %s/ha", self:formatMoney(self.STRAW_SWATH_PER_HA or 0)),
        "Chop straw - included"
    }

    OptionDialog.show(function(index)
        if index == nil then
            self.contractorUiSelection = nil
            return
        end
        local id = self.contractorUiStrawIds ~= nil and self.contractorUiStrawIds[index] or nil
        if id == nil then
            self:showContractorUiMessage("Could not read selected straw mode.")
            self.contractorUiSelection = nil
            return
        end
        self.contractorUiSelection.strawMode = id
        self:showContractorUiStartStep()
    end, "Choose straw handling", "Select how straw should be handled", options)
end

function ContractorHarvesting:showContractorUiStartStep()
    local ids = { "emergency", "priority", "standard", "flexible" }
    self.contractorUiStartIds = ids
    local options = {}
    for _, id in ipairs(ids) do
        local option = self.START_OPTIONS[id]
        local premium = math.floor(((option.premiumMultiplier or 1) - 1) * 100 + 0.5)
        local premiumText = "no premium"
        if premium > 0 then
            premiumText = string.format("+%d%% premium", premium)
        elseif premium < 0 then
            premiumText = string.format("%d%% discount", premium)
        end
        local policyText = option.daytimeStartOnly == true and "daytime start" or "any time"
        table.insert(options, string.format("%s - %.1f to %.1f hours, %s, %s", option.title, option.minHours or 0, option.maxHours or 0, premiumText, policyText))
    end

    OptionDialog.show(function(index)
        if index == nil then
            self.contractorUiSelection = nil
            return
        end
        local id = self.contractorUiStartIds ~= nil and self.contractorUiStartIds[index] or nil
        if id == nil then
            self:showContractorUiMessage("Could not read selected start option.")
            self.contractorUiSelection = nil
            return
        end
        self.contractorUiSelection.startOptionId = id
        self:showContractorUiWorkSpeedStep()
    end, "Choose availability", "Select contractor attendance window", options)
end

function ContractorHarvesting:showContractorUiWorkSpeedStep()
    local ids = { "realistic", "slow", "standard", "fast" }
    self.contractorUiWorkSpeedIds = ids
    local options = {}
    for _, id in ipairs(ids) do
        local option = self.WORK_SPEED_OPTIONS[id]
        local premium = math.floor(((option.premiumMultiplier or 1) - 1) * 100 + 0.5)
        local premiumText
        if premium > 0 then
            premiumText = string.format("+%d%% speed premium", premium)
        elseif premium < 0 then
            premiumText = string.format("%d%% speed discount", math.abs(premium))
        else
            premiumText = "no speed premium"
        end
        table.insert(options, string.format("%s - %d km/h, %s", option.title, math.floor((option.speedKmh or 0) + 0.5), premiumText))
    end

    OptionDialog.show(function(index)
        if index == nil then
            self.contractorUiSelection = nil
            return
        end
        local id = self.contractorUiWorkSpeedIds ~= nil and self.contractorUiWorkSpeedIds[index] or nil
        if id == nil then
            self:showContractorUiMessage("Could not read selected work speed.")
            self.contractorUiSelection = nil
            return
        end
        self.contractorUiSelection.workSpeedId = id
        self:showContractorUiSupportStep()
    end, "Choose work speed", "Select contractor harvesting speed", options)
end

function ContractorHarvesting:showContractorUiSupportStep()
    local ids = { "none", "cartmedium", "cartlarge" }
    self.contractorUiSupportIds = ids
    local options = {}
    for _, id in ipairs(ids) do
        local package = self.SUPPORT_EQUIPMENT_PACKAGES[id]
        if id == "none" then
            table.insert(options, package.title)
        else
            table.insert(options, string.format("%s - %s", package.title, self:formatMoney(package.price or 0)))
        end
    end

    OptionDialog.show(function(index)
        if index == nil then
            self.contractorUiSelection = nil
            return
        end
        local id = self.contractorUiSupportIds ~= nil and self.contractorUiSupportIds[index] or nil
        if id == nil then
            self:showContractorUiMessage("Could not read selected support equipment.")
            self.contractorUiSelection = nil
            return
        end
        self.contractorUiSelection.supportPackageId = id
        self:showContractorUiQuoteStep()
    end, "Support equipment", "Optional player-operated hire equipment", options)
end

function ContractorHarvesting:showContractorUiQuoteStep()
    local selection = self.contractorUiSelection
    if selection == nil then
        return
    end

    local quote, reason = self:buildQuoteFromArgs(
        selection.fieldId,
        selection.strawMode,
        selection.harvesterPackageId,
        selection.startOptionId,
        selection.workSpeedId,
        selection.supportPackageId
    )

    if quote == nil then
        self:showContractorUiMessage(reason or "Could not build contractor quote.")
        self.contractorUiSelection = nil
        return
    end

    self.pendingQuote = quote
    self.contractorUiSelection = nil

    local text = self:getQuoteDialogText(quote)
    if YesNoDialog ~= nil and YesNoDialog.show ~= nil then
        YesNoDialog.show(self.onQuoteDialogYesNo, self, text, "Contractor Quote")
    else
        self:showContractorUiMessage(text)
    end
end

function ContractorHarvesting:consoleCommandContractorUI(fieldArg)
    return self:openContractorOptionUi(fieldArg)
end

function ContractorHarvesting:buildQuoteFromArgs(fieldArg, arg2, arg3, arg4, arg5, arg6)
    local id = tonumber(fieldArg)
    if id == nil then
        return nil, ("Usage: chQuoteContractor <fieldIdOrIndex> [swath|chop] [small|medium|large|forage] [emergency|priority|standard|flexible] "
            .. "[realistic|slow|standardSpeed|fast] [none|cartMedium|cartLarge]")
    end

    local field = self:getFieldByIdOrIndex(id)
    if field == nil then
        return nil, string.format("No field found for id/index %s", tostring(fieldArg))
    end

    local farmId = g_currentMission ~= nil and g_currentMission:getFarmId() or FarmManager.SINGLEPLAYER_FARM_ID
    local owner = field.getOwner ~= nil and field:getOwner() or nil
    if not self:canHireOnField(field, farmId) then
        return nil, "Contractors require land owned by your farm or an active RFF tenancy."
    end

    local fieldName = field.getName ~= nil and field:getName() or tostring(id)
    local areaHa = field.getAreaHa ~= nil and field:getAreaHa() or 1
    local strawMode, requestedPackageId, requestedStartOptionId, requestedWorkSpeedId, requestedSupportPackageId = self:parseHireOptions(arg2, arg3, arg4, arg5, arg6)
    local recommendedPackageId = self:getRecommendedHarvesterPackageId(areaHa)
    local harvesterPackageId = requestedPackageId or recommendedPackageId or self.DEFAULT_HARVESTER_PACKAGE
    local harvesterPackage = self:getHarvesterPackage(harvesterPackageId)
    if harvesterPackage == nil then
        return nil, string.format("Unknown harvester package '%s'. Use small, medium, large or forage.", tostring(harvesterPackageId))
    end

    local startOptionId = requestedStartOptionId or self.DEFAULT_START_OPTION
    local startOption = self:getStartOption(startOptionId)
    if startOption == nil then
        return nil, string.format("Unknown start option '%s'. Use emergency, priority, standard or flexible.", tostring(startOptionId))
    end

    local workSpeedId = requestedWorkSpeedId or self.DEFAULT_WORK_SPEED_OPTION
    local workSpeedOption = self:getWorkSpeedOption(workSpeedId)
    if workSpeedOption == nil then
        return nil, string.format("Unknown work speed option '%s'. Use realistic, slow, standardSpeed or fast.", tostring(workSpeedId))
    end

    local supportPackageId = requestedSupportPackageId or self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE
    local supportPackage = self:getSupportEquipmentPackage(supportPackageId)
    if supportPackage == nil then
        return nil, string.format("Unknown support equipment package '%s'. Use none, cartMedium or cartLarge.", tostring(supportPackageId))
    end

    if self:isForagePackage(harvesterPackage) then
        local allowed, fruitName = self:isForageCropAllowed(field)
        if not allowed then
            return nil, string.format("Forage contractor is currently limited to maize. Current field crop: %s.", tostring(fruitName or "unknown"))
        end
        strawMode = "forage"
    end

    local baseHarvesting = (harvesterPackage.calloutFee or 0) + (areaHa * (harvesterPackage.ratePerHa or 0))
    local strawCharge = (strawMode == "swath" and not self:isForagePackage(harvesterPackage)) and (areaHa * self.STRAW_SWATH_PER_HA) or 0
    local subtotal = baseHarvesting + strawCharge
    local premiumMultiplier = startOption.premiumMultiplier or 1
    local startPremium = subtotal * (premiumMultiplier - 1)
    local workSpeedMultiplier = workSpeedOption.premiumMultiplier or 1
    local workSpeedPremium = subtotal * (workSpeedMultiplier - 1)
    local supportCharge = supportPackage.price or 0
    local price = subtotal + startPremium + workSpeedPremium + supportCharge
    local delayMs, baseDelayMs, daytimeAdjusted = self:getStartOptionDelayMs(startOption, harvesterPackage)

    return {
        fieldIdOrIndex = id,
        fieldName = fieldName,
        farmId = farmId,
        areaHa = areaHa,
        strawMode = strawMode,
        harvesterPackageId = harvesterPackage.id,
        harvesterPackage = harvesterPackage,
        recommendedHarvesterPackageId = recommendedPackageId,
        startOptionId = startOption.id,
        startOption = startOption,
        workSpeedId = workSpeedOption.id,
        workSpeedOption = workSpeedOption,
        workSpeedKmh = workSpeedOption.speedKmh,
        workSpeedPremium = workSpeedPremium,
        delayMs = delayMs,
        baseDelayMs = baseDelayMs,
        daytimeAdjusted = daytimeAdjusted == true,
        baseHarvesting = baseHarvesting,
        strawCharge = strawCharge,
        startPremium = startPremium,
        supportPackageId = supportPackage.id,
        supportPackage = supportPackage,
        supportCharge = supportCharge,
        price = price
    }, nil
end

function ContractorHarvesting:getQuoteDialogText(quote)
    local package = quote.harvesterPackage
    local strawText = quote.strawMode == "forage" and "N/A" or (quote.strawMode == "chop" and "Chop" or "Swath")
    local startOption = quote.startOption or self:getStartOption(self.DEFAULT_START_OPTION)
    local startTitle = startOption ~= nil and startOption.title or tostring(quote.startOptionId)
    local estimatedStartText = self:getEstimatedStartTimeText(quote.delayMs or 0)
    local workSpeedOption = quote.workSpeedOption or self:getWorkSpeedOption(quote.workSpeedId)
    local workSpeedTitle = self:getWorkSpeedTitle(quote.workSpeedId, workSpeedOption)
    local supportPackage = quote.supportPackage or self:getSupportEquipmentPackage(self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE)
    local supportTitle = supportPackage ~= nil and supportPackage.title or tostring(quote.supportPackageId or "none")

    return string.format(
        "Field %s / %.2f ha\n%s / %s / %s\n%s / arrives %s\n\nSupport: %s\nSupport cost: %s\n\nHarvest %s / Start %s\nSpeed %s / Straw %s\nTOTAL: %s\n\nConfirm booking?",
        tostring(quote.fieldName), quote.areaHa or 0,
        package ~= nil and tostring(package.title) or tostring(quote.harvesterPackageId), tostring(workSpeedTitle), strawText,
        tostring(startTitle), tostring(estimatedStartText),
        tostring(supportTitle), self:formatMoney(quote.supportCharge or 0),
        self:formatMoney(quote.baseHarvesting or 0), self:formatMoney(quote.startPremium or 0),
        self:formatMoney(quote.workSpeedPremium or 0), self:formatMoney(quote.strawCharge or 0),
        self:formatMoney(quote.price or 0)
    )
end

function ContractorHarvesting:confirmEndActiveJobFromUi(workOrderId)
    local job = self.activeJob
    if job == nil or (workOrderId ~= nil and job.workOrderId ~= workOrderId) then
        self:showContractorUiMessage("No active contractor job.")
        return
    end

    self:ensureWorkOrderIdentity(job)
    workOrderId = job.workOrderId
    local text = string.format([[End the contractor job on %s?

Use this when the AI worker has left, contractor equipment has become stranded, or a small unworkable crop patch prevents automatic completion.

The contractor harvester and header will be removed. The existing service charge and waiting charges are unchanged. ]]
        .. [[No cancellation or final fuel/DEF charge will be added. Any crop still inside the contractor harvester will be lost.]], tostring(job.fieldName or "field"))
    if YesNoDialog ~= nil and YesNoDialog.show ~= nil then
        YesNoDialog.show(function(target, yes) target:onEndActiveJobDialogYesNo(yes, workOrderId) end, self, text, "End contractor job")
    else
        local result = self:consoleCommandEndWorkOrder(workOrderId)
        self:showContractorUiMessage(result)
    end
end

function ContractorHarvesting:onEndActiveJobDialogYesNo(yes, workOrderId)
    if yes ~= true then return end
    local result = self:consoleCommandEndWorkOrder(workOrderId)
    self:showContractorUiMessage(result)
end
function ContractorHarvesting:consoleCommandQuoteContractor(fieldArg, arg2, arg3, arg4, arg5, arg6)

    local quote, reason = self:buildQuoteFromArgs(fieldArg, arg2, arg3, arg4, arg5, arg6)
    if quote == nil then
        return reason or "Could not build contractor quote."
    end

    self.pendingQuote = quote

    local text = self:getQuoteDialogText(quote)
    if YesNoDialog ~= nil and YesNoDialog.show ~= nil then
        YesNoDialog.show(self.onQuoteDialogYesNo, self, text, "Contractor Quote")
        return "Contractor quote screen opened."
    end

    return text
end

function ContractorHarvesting:onQuoteDialogYesNo(yes)
    if not yes then
        self.pendingQuote = nil
        return
    end

    local quote = self.pendingQuote
    self.pendingQuote = nil
    if quote == nil then
        return
    end

    local result = self:createBookingFromQuote(quote)

    if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil and result ~= nil then
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, tostring(result))
    end
end

function ContractorHarvesting:consoleCommandHireContractor(fieldArg, arg2, arg3, arg4, arg5, arg6)

    local quote, reason = self:buildQuoteFromArgs(fieldArg, arg2, arg3, arg4, arg5, arg6)
    if quote == nil then
        return reason or "Could not build contractor booking."
    end

    return self:createBookingFromQuote(quote)
end

function ContractorHarvesting:consoleCommandListStartOptions()
    local lines = { "Contractor start options:" }

    for _, id in ipairs({ "emergency", "priority", "standard", "flexible" }) do
        local option = self.START_OPTIONS[id]
        if option ~= nil then
            local policyText = option.daytimeStartOnly == true and "daytime start" or "may start any time"
            table.insert(
                lines,
                string.format(
                    "%s: %s | %.1f-%.1f h | %.0f%% of quote | %s",
                    tostring(option.id),
                    tostring(option.title),
                    option.minHours or 0,
                    option.maxHours or 0,
                    (option.premiumMultiplier or 1) * 100,
                    policyText
                )
            )
        end
    end

    return table.concat(lines, "\n")
end

function ContractorHarvesting:consoleCommandCancelBooking(bookingId)
    local booking = self:findBooking(tonumber(bookingId))
    if booking == nil then
        return "No contractor booking is pending."
    end

    local cancellationQuote = self:getBookingCancellationQuote(booking)
    local invoiceValue = cancellationQuote.invoiceValue or 0
    local cancellationFee = cancellationQuote.cancellationFee or 0
    local refund = cancellationQuote.refund or 0
    local rainProtected = cancellationQuote.rainProtected == true
    local fieldName = booking.fieldName or "field"

    if refund > 0 then
        self:chargeFarm(booking.farmId, -refund, nil, booking, "refund")
    end

    if booking == self.activeBooking then
        local harvesterHireId = self:makeContractorVehicleHireId(booking, booking.farmId, booking.harvesterPackageId)
        self:deleteMarkedContractorVehicles("harvester", harvesterHireId, nil, "active booking cancellation")
        self:cleanupBookingSupportEquipment(booking)
        self.activeBooking = nil
    else
        for i, queued in ipairs(self.queuedBookings) do
            if queued == booking then table.remove(self.queuedBookings, i); break end
        end
    end

    chLog(
        "Cancelled contractor booking for %s. Invoice=%s cancellationFee=%s refund=%s",
        tostring(fieldName),
        tostring(math.floor(invoiceValue + 0.5)),
        tostring(math.floor(cancellationFee + 0.5)),
        tostring(math.floor(refund + 0.5))
    )

    if cancellationQuote.accessBlocked then return string.format("Booking cancelled because access is unavailable. Fully refunded £%d.", math.floor(refund + 0.5)) end
    if rainProtected then
        return string.format(
            "Contractor booking for %s cancelled due to rain. Cancellation charge waived. Refunded £%d.",
            tostring(fieldName),
            math.floor(refund + 0.5)
        )
    end

    return string.format(
        "Contractor booking for %s cancelled. Cancellation charge: £%d (25%% of invoice). Refunded £%d.",
        tostring(fieldName),
        math.floor(cancellationFee + 0.5),
        math.floor(refund + 0.5)
    )
end


function ContractorHarvesting:consoleCommandListWorkSpeeds()
    local lines = { "Contractor work-speed options:" }

    for _, id in ipairs({ "realistic", "slow", "standard", "fast" }) do
        local option = self.WORK_SPEED_OPTIONS[id]
        if option ~= nil then
            local premium = math.floor(((option.premiumMultiplier or 1) - 1) * 100 + 0.5)
            local premiumText
        if premium > 0 then
            premiumText = string.format("+%d%% speed premium", premium)
        elseif premium < 0 then
            premiumText = string.format("%d%% speed discount", math.abs(premium))
        else
            premiumText = "no speed premium"
        end
            table.insert(lines, string.format("%s: %s | %d km/h | %s", tostring(option.id), tostring(option.title), math.floor((option.speedKmh or 0) + 0.5), premiumText))
        end
    end

    return table.concat(lines, "\n")
end

function ContractorHarvesting:consoleCommandListSupportEquipment()
    local lines = { "Optional support equipment packages:" }

    for _, id in ipairs({ "none", "cartmedium", "cartlarge" }) do
        local package = self.SUPPORT_EQUIPMENT_PACKAGES[id]
        if package ~= nil then
            if id == "none" then
                table.insert(lines, string.format("%s: %s | £%d", tostring(package.id), tostring(package.title), math.floor((package.price or 0) + 0.5)))
            else
                table.insert(
                    lines,
                    string.format(
                        "%s: %s + %s | fixed hire £%d | player-operated",
                        tostring(package.id),
                        tostring(package.tractorXml),
                        tostring(package.trailerXml),
                        math.floor((package.price or 0) + 0.5)
                    )
                )
            end
        end
    end

    return table.concat(lines, "\n")
end

function ContractorHarvesting:consoleCommandReturnHireEquipment()
    if self.hiredSupportEquipment == nil then
        return "No temporary support equipment is currently hired."
    end

    if self.supportReturnState == nil or self.supportReturnState.active ~= true then
        return "Hired support equipment is tied to the active contractor job and will be collected automatically after the harvester leaves."
    end

    if not self:isSupportTrailerEmpty() then
        return string.format("Cannot collect hired support equipment yet. Trailer still contains %.0f L.", self:getSupportTrailerFillLevel() or 0)
    end

    local title = self.hiredSupportEquipment.packageTitle or "support equipment"
    self:autoReturnSupportEquipment("manual console return after harvest")
    return string.format("Returned hired %s.", tostring(title))
end

function ContractorHarvesting:getCurrentHireSpawnCandidate()
    if g_currentMission == nil then
        return nil, "mission unavailable"
    end

    local x, y, z = nil, nil, nil
    local angle = 0
    local source = nil

    if g_localPlayer ~= nil then
        if g_localPlayer.getCurrentVehicle ~= nil then
            local currentVehicle = g_localPlayer:getCurrentVehicle()
            if currentVehicle ~= nil and currentVehicle.rootNode ~= nil then
                x, y, z = getWorldTranslation(currentVehicle.rootNode)
                local _, ry, _ = getWorldRotation(currentVehicle.rootNode)
                angle = ry or 0
                source = "current vehicle"
            end
        end

        if x == nil and g_localPlayer.getPosition ~= nil then
            x, y, z = g_localPlayer:getPosition()
            if g_localPlayer.getCurrentFacingDirection ~= nil then
                local dx, dz = g_localPlayer:getCurrentFacingDirection()
                if type(dx) == "number" and type(dz) == "number" then
                    angle = MathUtil ~= nil and MathUtil.getYRotationFromDirection(dx, dz) or math.atan2(dx, dz)
                end
            elseif g_localPlayer.rootNode ~= nil then
                local _, ry, _ = getWorldRotation(g_localPlayer.rootNode)
                angle = ry or 0
            end
            source = "local player"
        end

        if x == nil and g_localPlayer.rootNode ~= nil then
            x, y, z = getWorldTranslation(g_localPlayer.rootNode)
            local _, ry, _ = getWorldRotation(g_localPlayer.rootNode)
            angle = ry or 0
            source = "local player root"
        end
    end

    if x == nil and g_currentMission.controlledVehicle ~= nil and g_currentMission.controlledVehicle.rootNode ~= nil then
        x, y, z = getWorldTranslation(g_currentMission.controlledVehicle.rootNode)
        local _, ry, _ = getWorldRotation(g_currentMission.controlledVehicle.rootNode)
        angle = ry or 0
        source = "mission controlled vehicle"
    end

    if x == nil and g_currentMission.player ~= nil and g_currentMission.player.rootNode ~= nil then
        x, y, z = getWorldTranslation(g_currentMission.player.rootNode)
        local _, ry, _ = getWorldRotation(g_currentMission.player.rootNode)
        angle = ry or 0
        source = "mission player"
    end

    if x == nil then
        return nil, "no local player or current vehicle position found"
    end

    if type(x) ~= "number" or type(z) ~= "number" then
        return nil, "could not read current world position"
    end

    return {
        x = x,
        y = y or 0,
        z = z,
        angle = angle or 0,
        source = source or "current position"
    }
end

function ContractorHarvesting:consoleCommandSetHireSpawnHere()
    local spawn, reason = self:getCurrentHireSpawnCandidate()
    if spawn == nil then
        return string.format("Could not set hire equipment spawn: %s", tostring(reason))
    end

    spawn.angle = (spawn.angle or 0) + math.pi
    while spawn.angle > math.pi do
        spawn.angle = spawn.angle - (math.pi * 2)
    end
    while spawn.angle < -math.pi do
        spawn.angle = spawn.angle + (math.pi * 2)
    end

    self.customHireSpawn = spawn
    self:refreshHireSpawnMarker()
    chLog("Custom hire equipment spawn set from %s at %.2f %.2f %.2f angle %.2f", tostring(spawn.source), spawn.x, spawn.y or 0, spawn.z, spawn.angle or 0)

    return string.format(
        "Hire equipment spawn set at %.1f, %.1f. A visible contractor arrival marker has been placed and will be saved with this savegame.",
        spawn.x,
        spawn.z
    )
end

function ContractorHarvesting:consoleCommandClearHireSpawn()
    self.customHireSpawn = nil
    self:refreshHireSpawnMarker()
    return "Custom hire equipment spawn cleared. Visual marker hidden. Support equipment will use the shop spawn area where available, otherwise field fallback."
end

function ContractorHarvesting:consoleCommandShowHireSpawn()
    local spawn = self.customHireSpawn
    if spawn == nil then
        return "No custom hire equipment spawn is set. Use chSetHireSpawnHere at the desired yard/shop location."
    end

    self:refreshHireSpawnMarker()
    return string.format("Custom hire equipment spawn: %.1f, %.1f from %s. Visual marker is shown when contractor equipment is not present.",
        spawn.x or 0, spawn.z or 0, tostring(spawn.source or "manual"))
end

function ContractorHarvesting:consoleCommandListHarvesterPackages()
    local lines = { "Contractor harvester packages:" }

    for _, id in ipairs({ "small", "medium", "large", "forage" }) do
        local package = self.HARVESTER_PACKAGES[id]
        if package ~= nil then
            table.insert(
                lines,
                string.format(
                    "%s: %s + %s | callout £%d | £%.2f/ha",
                    tostring(package.id),
                    tostring(package.combineXml),
                    tostring(package.headerXml),
                    math.floor((package.calloutFee or 0) + 0.5),
                    package.ratePerHa or 0
                )
            )
        end
    end

    return table.concat(lines, "\n")
end

function ContractorHarvesting:parseHireOptions(...)
    local strawMode = "swath"
    local packageId = nil
    local startOptionId = nil
    local workSpeedId = nil
    local supportPackageId = nil

    for i = 1, select("#", ...) do
        local rawArg = select(i, ...)
        local value = rawArg ~= nil and string.lower(tostring(rawArg)) or nil
        if value == "swath" or value == "chop" then
            strawMode = value
        elseif value ~= nil and self.HARVESTER_PACKAGES[value] ~= nil then
            packageId = value
        elseif value ~= nil and self:getStartOption(value) ~= nil then
            startOptionId = self:getStartOption(value).id
        elseif value ~= nil and self:getWorkSpeedOption(value) ~= nil and value ~= "standard" then
            workSpeedId = (self:getWorkSpeedOption(value)).id
        elseif value == "standardspeed" or value == "normal" then
            workSpeedId = "standard"
        elseif value ~= nil then
            local supportId = self:normaliseSupportEquipmentId(value)
            if supportId ~= nil then
                supportPackageId = supportId
            end
        end
    end

    if packageId ~= nil and self:isForagePackage(self:getHarvesterPackage(packageId)) then
        strawMode = "forage"
    end

    return strawMode, packageId, startOptionId, workSpeedId, supportPackageId
end

function ContractorHarvesting:normaliseSupportEquipmentId(value)
    if value == nil then
        return nil
    end

    value = string.lower(tostring(value))

    if value == "none" or value == "nohire" or value == "own" or value == "owntrailers" then
        return "none"
    elseif value == "cartmedium" or value == "supportmedium" or value == "equipmentmedium" or value == "mediumcart" then
        return "cartmedium"
    elseif value == "cartlarge" or value == "supportlarge" or value == "equipmentlarge" or value == "largecart" then
        return "cartlarge"
    end

    return nil
end

function ContractorHarvesting:getSupportEquipmentPackage(packageId)
    if packageId == nil then
        return nil
    end

    local normalisedId = self:normaliseSupportEquipmentId(packageId) or string.lower(tostring(packageId))
    return self.SUPPORT_EQUIPMENT_PACKAGES[normalisedId]
end

function ContractorHarvesting:getHarvesterPackage(packageId)
    if packageId == nil then
        return nil
    end

    return self.HARVESTER_PACKAGES[string.lower(tostring(packageId))]
end

function ContractorHarvesting:getRecommendedHarvesterPackageId(areaHa)
    areaHa = tonumber(areaHa) or 0

    if areaHa <= 3 then
        return "small"
    elseif areaHa <= 8 then
        return "medium"
    end

    return "large"
end

function ContractorHarvesting:consoleCommandCancelContractor()
    if self.activeJob == nil then
        return "No active contractor job."
    end

    if self.hiredSupportEquipment ~= nil then
        self:beginOperationSupportReturn(self.activeJob, "contractor job cancelled")
    end

    local rainProtected = self:getIsRainingNow() == true

    self:cleanupActiveJob(true)

    if rainProtected then
        return "Contractor job cancelled due to rain. No additional cancellation charge applied. Any hired support equipment is now awaiting collection."
    end

    return "Contractor job cancelled and contractor harvester removed. Any hired support equipment is now awaiting collection."
end

function ContractorHarvesting:consoleCommandEndContractor()
    local job = self.activeJob
    if job == nil then return "No active contractor job." end

    local completedX,completedZ=self:getSpawnPositionForField(job.field)
    if completedX~=nil and completedZ~=nil then self.lastCompletedFieldPosition={x=completedX,z=completedZ} end
    if self.hiredSupportEquipment ~= nil then
        self:beginOperationSupportReturn(job, "contractor job ended by player")
    end
    chLog("Player ended contractor job on %s without cancellation or final fuel/DEF charge",tostring(job.fieldName or "field"))
    self:cleanupActiveJob(true)
    return "Contractor job ended and contractor harvesting equipment removed. No cancellation or final fuel/DEF charge was added."
end

function ContractorHarvesting:getFieldByIdOrIndex(id)
    id = tonumber(id)
    if id == nil or g_fieldManager == nil then return nil end
    if g_fieldManager.getFieldById ~= nil then
        local field = g_fieldManager:getFieldById(id)
        if field ~= nil and self:getFieldLookupIdFromFieldObject(field) == id then return field end
    end
    if g_fieldManager.getFields ~= nil then
        for _, field in pairs(g_fieldManager:getFields() or {}) do
            if self:getFieldLookupIdFromFieldObject(field) == id then return field end
        end
    end
    return nil
end

function ContractorHarvesting:chargeFarm(farmId, amount, moneyTypeOverride, record, category)
    local env = _G.FS25_DM_RealisticFarmFinance
    local root = env and env.RFF_RealisticFarmFinance
    local service = root and root.manager and root.manager.invoices
    if service and type(service.billContractor) == "function" then
        local handled, success = service:billContractor(self, farmId, amount, record, category)
        if handled then return success end
    elseif record and record.rffInvoice and amount < 0 then
        Logging.warning("[ContractorHarvesting] Restore RFF to credit this invoiced booking; no cash refund issued.")
        return false
    end
    if g_currentMission == nil or g_currentMission.addMoney == nil then
        return true
    end

    local farm = g_farmManager ~= nil and g_farmManager:getFarmById(farmId) or nil
    if amount > 0 and farm ~= nil and farm.money ~= nil and farm.money < amount then
        return false
    end

    local moneyType = moneyTypeOverride or self:getContractorMoneyType()
    if moneyType == nil and MoneyType ~= nil then
        moneyType = MoneyType.OTHER or MoneyType.MISSIONS or MoneyType.AI
    end

    g_currentMission:addMoney(-amount, farmId, moneyType, true, true)
    return true
end

function ContractorHarvesting:getSpawnPositionForField(field)
    local x, z
    if field ~= nil and field.getTeleportPosition ~= nil then
        x, z = field:getTeleportPosition()
    end

    if type(x) ~= "number" or type(z) ~= "number" then
        if field ~= nil and field.getCenterOfFieldWorldPosition ~= nil then
            x, z = field:getCenterOfFieldWorldPosition()
        end
    end

    local angle = 0
    if field ~= nil and field.getAngle ~= nil then
        angle = field:getAngle() or 0
    end

    return x, z, angle
end

function ContractorHarvesting:normaliseAngle(angle)
    angle = tonumber(angle) or 0
    while angle > math.pi do
        angle = angle - (math.pi * 2)
    end
    while angle < -math.pi do
        angle = angle + (math.pi * 2)
    end
    return angle
end

function ContractorHarvesting:getShopSpawnBase(spawnIndex)
    if g_currentMission == nil or g_currentMission.storeSpawnPlaces == nil then
        return nil, "shop spawn places unavailable"
    end

    spawnIndex = tonumber(spawnIndex) or 1
    local storePlace = g_currentMission.storeSpawnPlaces[spawnIndex]
    if storePlace == nil then
        return nil, "shop spawn place unavailable"
    end

    local x = storePlace.startX
    local y = storePlace.startY
    local z = storePlace.startZ
    if type(x) ~= "number" or type(z) ~= "number" then
        return nil, "shop spawn place position invalid"
    end

    local angle = nil
    if type(storePlace.dirPerpX) == "number" and type(storePlace.dirPerpZ) == "number" then
        if MathUtil ~= nil and MathUtil.getYRotationFromDirection ~= nil then
            angle = MathUtil.getYRotationFromDirection(storePlace.dirPerpX, storePlace.dirPerpZ)
        else
            angle = math.atan2(storePlace.dirPerpX, storePlace.dirPerpZ)
        end
    elseif type(storePlace.dirX) == "number" and type(storePlace.dirZ) == "number" then
        if MathUtil ~= nil and MathUtil.getYRotationFromDirection ~= nil then
            angle = MathUtil.getYRotationFromDirection(storePlace.dirX, storePlace.dirZ)
        else
            angle = math.atan2(storePlace.dirX, storePlace.dirZ)
        end
    elseif type(storePlace.rotY) == "number" then
        angle = storePlace.rotY
    else
        angle = 0
    end

    return {
        x = x,
        y = y or 0,
        z = z,
        angle = self:normaliseAngle(angle),
        source = "shop spawn area",
        shopSpawnIndex = spawnIndex
    }
end

function ContractorHarvesting:getHireSpawnBase(bookingOrJob, allowFieldFallback)
    if self.customHireSpawn ~= nil then
        return {
            x = self.customHireSpawn.x,
            y = self.customHireSpawn.y,
            z = self.customHireSpawn.z,
            angle = self.customHireSpawn.angle or 0,
            source = "custom hire spawn"
        }
    end

    local shopSpawn = self:getShopSpawnBase()
    if shopSpawn ~= nil then
        return shopSpawn
    end

    if allowFieldFallback == true and bookingOrJob ~= nil and bookingOrJob.field ~= nil then
        local x, z, angle = self:getSpawnPositionForField(bookingOrJob.field)
        if type(x) == "number" and type(z) == "number" then
            return {
                x = x,
                y = nil,
                z = z,
                angle = angle or 0,
                source = "field fallback"
            }
        end
    end

    return nil
end

function ContractorHarvesting:getOffsetSpawn(base, forwardOffset, sideOffset)
    if base == nil then
        return nil
    end

    local angle = base.angle or 0
    local dirX = math.sin(angle)
    local dirZ = math.cos(angle)
    local sideX = math.cos(angle)
    local sideZ = -math.sin(angle)

    return {
        x = (base.x or 0) + dirX * (forwardOffset or 0) + sideX * (sideOffset or 0),
        y = base.y,
        z = (base.z or 0) + dirZ * (forwardOffset or 0) + sideZ * (sideOffset or 0),
        angle = angle,
        source = base.source or "spawn area"
    }
end


function ContractorHarvesting:spawnSupportEquipmentForBooking(booking)
    if booking == nil then
        return true
    end

    local package = booking.supportPackage or self:getSupportEquipmentPackage(self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE)
    if package == nil or package.id == "none" then
        return true
    end

    if self.hiredSupportEquipment ~= nil then
        return false, "support equipment is already hired"
    end

    if VehicleLoadingData == nil then
        return false, "VehicleLoadingData unavailable"
    end

    self.hiredSupportEquipment = {
        packageId = package.id,
        packageTitle = package.title,
        farmId = booking.farmId,
        price = package.price or 0,
        vehicles = {},
        tractor = nil,
        trailer = nil,
        pendingLoads = 0
    }

    local okTractor, reasonTractor = self:loadSupportVehicle(package.tractorXml, "supportTractor", booking)
    if not okTractor then
        self:cleanupSupportEquipment(true)
        return false, reasonTractor
    end

    local okTrailer, reasonTrailer = self:loadSupportVehicle(package.trailerXml, "supportTrailer", booking)
    if not okTrailer then
        self:cleanupSupportEquipment(true)
        return false, reasonTrailer
    end

    chLog("Temporary support equipment hired: %s", tostring(package.title))
    return true
end

function ContractorHarvesting:loadSupportVehicle(xmlFilename, role, booking)
    if xmlFilename == nil then
        return false, "Support equipment XML missing"
    end

    local data = VehicleLoadingData.new()
    data:setFilename(xmlFilename)
    if not data.isValid then
        return false, string.format("Invalid support equipment XML: %s", tostring(xmlFilename))
    end

    data:setPropertyState(VehiclePropertyState.MISSION)
    data:setOwnerFarmId(booking.farmId)
    if data.setIsSaved ~= nil then
        data:setIsSaved(true)
    end

    local spawnSource = nil
    local spawnX, spawnY, spawnZ, spawnAngle = nil, nil, nil, 0

    local restoredPosition = booking.restoredSupportPositions ~= nil and booking.restoredSupportPositions[role] or nil
    if restoredPosition ~= nil then
        self:debugLogSupportPersistencePosition("SPAWN_REQUEST_RESTORED", role, restoredPosition)
        spawnX = restoredPosition.x
        spawnY = restoredPosition.y
        spawnZ = restoredPosition.z
        spawnAngle = restoredPosition.angle or 0
        spawnSource = "restored support equipment position"
    else
        local base = self:getHireSpawnBase(booking, true)
        if base == nil then
            return false, "No custom, shop or field fallback spawn position available"
        end

        local spawn = nil
        if base.source == "shop spawn area" then
            if role == "supportTrailer" then
                spawn = self:getShopSpawnBase(2)
                if spawn == nil then
                    spawn = self:getOffsetSpawn(base, 0, 5)
                    spawn.source = "shop spawn area side offset"
                end
            else
                spawn = base
            end
        elseif base.source == "custom hire spawn" then
            if role == "supportTrailer" then
                spawn = self:getOffsetSpawn(base, -12, 0)
                spawn.source = "custom hire spawn trailer offset"
            else
                spawn = base
            end
        else
            spawn = self:getOffsetSpawn(base, role == "supportTrailer" and -12 or 0, 8)
        end

        spawnX = spawn.x
        spawnY = spawn.y
        spawnZ = spawn.z
        spawnAngle = spawn.angle or 0
        spawnSource = spawn.source or "spawn area"
    end

    if type(spawnX) ~= "number" or type(spawnZ) ~= "number" then
        return false, "Hire support spawn position is invalid"
    end

    data:setIgnoreShopOffset(true)
    data:setPosition(spawnX, spawnY, spawnZ, 0.45)
    data:setRotation(0, spawnAngle or 0, 0)

    if self.hiredSupportEquipment ~= nil then
        self.hiredSupportEquipment.spawnSource = spawnSource or "unknown"
    end

    if type(spawnX) == "number" and type(spawnZ) == "number" then
        chLog(
            "[PersistenceDebug] LOAD_REQUEST role=%s source=%s x=%.3f z=%.3f angle=%.4f",
            tostring(role),
            tostring(spawnSource or "unknown"),
            spawnX,
            spawnZ,
            spawnAngle or 0
        )
    else
        chLog("[PersistenceDebug] LOAD_REQUEST role=%s source=%s shopOrUnknownPosition", tostring(role), tostring(spawnSource or "unknown"))
    end

    self.hiredSupportEquipment.pendingLoads = (self.hiredSupportEquipment.pendingLoads or 0) + 1
    data:load(ContractorHarvesting.onSupportVehicleLoaded, ContractorHarvesting, {
        hire = self.hiredSupportEquipment,
        booking = booking,
        role = role,
        xmlFilename = xmlFilename,
        expectedX = spawnX,
        expectedZ = spawnZ,
        expectedAngle = spawnAngle,
        spawnSource = spawnSource
    })
    return true
end

function ContractorHarvesting:onSupportVehicleLoaded(vehicles, loadingState, args)
    local hire = self.hiredSupportEquipment
    if hire == nil or args == nil or args.hire ~= hire then
        if vehicles ~= nil then
            for _, vehicle in ipairs(vehicles) do
                if vehicle.delete ~= nil then
                    vehicle:delete()
                end
            end
        end
        return
    end

    hire.pendingLoads = math.max(0, (hire.pendingLoads or 1) - 1)

    if loadingState ~= VehicleLoadingState.OK then
        hire.loadFailed = true
        chLog("Support equipment load failed for role=%s xml=%s", tostring(args ~= nil and args.role), tostring(args ~= nil and args.xmlFilename))
        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_CRITICAL, "Support equipment failed to spawn. Use chCancelBooking if you need to refund and retry.")
        end
        return
    end

    for _, vehicle in ipairs(vehicles or {}) do
        table.insert(hire.vehicles, vehicle)

        if args ~= nil and args.role == "supportTractor" then
            hire.tractor = vehicle
        elseif args ~= nil and args.role == "supportTrailer" then
            hire.trailer = vehicle
        end

        if vehicle.setOwnerFarmId ~= nil then
            vehicle:setOwnerFarmId(hire.farmId)
        end
        self:markContractorVehicle(vehicle, tostring(args ~= nil and args.role or "support"), args.booking, hire.packageId, "support")

        local actualPosition = self:getVehiclePersistencePosition(vehicle)
        self:debugLogSupportPersistencePosition("LOAD_ACTUAL", tostring(args ~= nil and args.role), actualPosition)
        if args ~= nil and type(args.expectedX) == "number" and actualPosition ~= nil then
            chLog(
                "[PersistenceDebug] LOAD_DELTA role=%s dx=%.3f dz=%.3f dAngle=%.4f source=%s",
                tostring(args.role),
                (actualPosition.x or 0) - (args.expectedX or 0),
                (actualPosition.z or 0) - (args.expectedZ or 0),
                (actualPosition.angle or 0) - (args.expectedAngle or 0),
                tostring(args.spawnSource or "unknown")
            )
        end
    end

    if hire.pendingLoads == 0 then
        local booking = args.booking
        if booking ~= nil and booking.restoredSupportAttachment ~= nil then
            self:restoreSupportAttachmentState(hire, booking.restoredSupportAttachment)
            booking.restoredSupportAttachment = nil
        end

        chLog("Temporary support equipment spawned: %s at %s", tostring(hire.packageTitle), tostring(hire.spawnSource or "unknown spawn"))
        if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
            g_currentMission:addIngameNotification(
                FSBaseMission.INGAME_NOTIFICATION_INFO,
                string.format("Hired %s is ready (%s). It is player-operated and can be returned with chReturnHireEquipment.", tostring(hire.packageTitle), tostring(hire.spawnSource or "spawned"))
            )
        end
    end
end


function ContractorHarvesting:getElapsedDayTimeMs(lastDayTime)
    local nowDayTime = self:getCurrentDayTimeMs()
    lastDayTime = lastDayTime or nowDayTime
    local elapsed = nowDayTime - lastDayTime
    if elapsed < 0 then
        elapsed = elapsed + self.MS_PER_INGAME_DAY
    end
    return elapsed, nowDayTime
end

function ContractorHarvesting:getVehicleFillLevelTotal(vehicle)
    if vehicle == nil or vehicle.getFillUnitFillLevel == nil then
        return 0
    end

    local total = 0
    local spec = vehicle.spec_fillUnit
    if spec ~= nil and spec.fillUnits ~= nil then
        for fillUnitIndex, fillUnit in pairs(spec.fillUnits) do
            local capacity = fillUnit ~= nil and fillUnit.capacity or nil
            if type(capacity) == "number" and capacity > 1 then
                local okLevel, level = pcall(vehicle.getFillUnitFillLevel, vehicle, fillUnitIndex)
                if okLevel and type(level) == "number" and level > 0 then
                    total = total + level
                end
            end
        end
    else
        for fillUnitIndex = 1, 16 do
            local okCap, cap = false, nil
            if vehicle.getFillUnitCapacity ~= nil then
                okCap, cap = pcall(vehicle.getFillUnitCapacity, vehicle, fillUnitIndex)
            end
            if okCap and type(cap) == "number" and cap > 1 then
                local okLevel, level = pcall(vehicle.getFillUnitFillLevel, vehicle, fillUnitIndex)
                if okLevel and type(level) == "number" and level > 0 then
                    total = total + level
                end
            end
        end
    end

    return total
end

function ContractorHarvesting:getSupportTrailerFillLevel()
    local hire = self.hiredSupportEquipment
    if hire == nil or hire.trailer == nil then
        return 0
    end
    return self:getVehicleFillLevelTotal(hire.trailer)
end

function ContractorHarvesting:isSupportTrailerEmpty()
    return (self:getSupportTrailerFillLevel() or 0) <= 1
end

function ContractorHarvesting:notifySupportReturn(message)
    if message == nil then
        return
    end
    if g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO, tostring(message))
    end
    chLog("%s", tostring(message))
end

function ContractorHarvesting:beginSupportReturnCountdown(reason)
    local hire = self.hiredSupportEquipment
    if hire == nil then
        self.supportReturnState = nil
        return
    end

    local nowDayTime = self:getCurrentDayTimeMs()
    self.supportReturnState = {
        active = true,
        reason = reason or "harvester finished",
        remainingMs = self.SUPPORT_RETURN_GRACE_MS or (2 * self.MS_PER_INGAME_HOUR),
        lastDayTime = nowDayTime,
        warningOneHourSent = false,
        warningFifteenMinSent = false,
        overrunActive = false,
        overrunChargeAccumulatorMs = 0,
        totalOverrunCharge = 0,
        lastBlockedWarningDayTime = nowDayTime
    }

    self:notifySupportReturn(string.format(
        "Harvest complete. Hired %s will be collected in %s. Empty the trailer before collection.",
        tostring(hire.packageTitle or "support equipment"),
        self:formatDuration(self.supportReturnState.remainingMs)
    ))
    chLog("[SupportReturn] Countdown started reason=%s remaining=%s", tostring(reason), self:formatDuration(self.supportReturnState.remainingMs))
end

function ContractorHarvesting:autoReturnSupportEquipment(reason)
    local hire = self.hiredSupportEquipment
    if hire == nil then
        self.supportReturnState = nil
        return true
    end

    local title = hire.packageTitle or "support equipment"
    local totalOverrunCharge = self.supportReturnState ~= nil and (self.supportReturnState.totalOverrunCharge or 0) or 0
    self:cleanupSupportEquipment(true)
    self.supportReturnState = nil

    local suffix = ""
    if totalOverrunCharge > 0 then
        suffix = string.format(" Overrun charges: £%d.", math.floor(totalOverrunCharge + 0.5))
    end

    local collectionMessage = string.format("Hired %s collected.%s", tostring(title), suffix)
    if not self:sendPhoneNotification(
        hire.farmId,
        "Support Equipment Collected",
        collectionMessage,
        "supportCollection"
    ) then
        self:notifySupportReturn(collectionMessage)
    end

    chLog("[SupportReturn] Auto-returned support equipment reason=%s overrunCharge=%.2f", tostring(reason), totalOverrunCharge)
    return true
end

function ContractorHarvesting:updateSupportReturnTimer(dt)
    if self.restoredReturningEquipment ~= nil then return end
    local state = self.supportReturnState
    if state == nil or state.active ~= true then
        return
    end

    if self.hiredSupportEquipment == nil then
        self.supportReturnState = nil
        return
    end

    local elapsed, nowDayTime = self:getElapsedDayTimeMs(state.lastDayTime)
    state.remainingRealMs = math.max(0, (state.remainingRealMs or self.SUPPORT_RETURN_MIN_REAL_MS or 900000) - (dt or 0))
    state.lastDayTime = nowDayTime
    if elapsed <= 0 then
        return
    end

    if state.overrunActive == true then
        if self:isSupportTrailerEmpty() then
            self:autoReturnSupportEquipment("trailer emptied after overrun")
            return
        end

        state.overrunChargeAccumulatorMs = (state.overrunChargeAccumulatorMs or 0) + elapsed
        local interval = self.SUPPORT_OVERRUN_CHARGE_INTERVAL_MS or self.WAITING_CHARGE_INTERVAL_MS or 60000
        local chargePerMinute = self.SUPPORT_OVERRUN_CHARGE_PER_MINUTE or self.WAITING_CHARGE_PER_MINUTE or 25
        while state.overrunChargeAccumulatorMs >= interval do
            state.overrunChargeAccumulatorMs = state.overrunChargeAccumulatorMs - interval
            self:chargeFarm(self.hiredSupportEquipment.farmId or FarmManager.SINGLEPLAYER_FARM_ID, chargePerMinute, nil, self.hiredSupportEquipment, "overrun")
            state.totalOverrunCharge = (state.totalOverrunCharge or 0) + chargePerMinute
            chLog("[SupportReturn] Overrun charged £%d total=£%d", math.floor(chargePerMinute + 0.5), math.floor((state.totalOverrunCharge or 0) + 0.5))
        end

        local warnInterval = self.SUPPORT_RETURN_WARNING_FIFTEEN_MIN_MS or (15 * 60 * 1000)
        local sinceBlockedWarning = nowDayTime - (state.lastBlockedWarningDayTime or nowDayTime)
        if sinceBlockedWarning < 0 then
            sinceBlockedWarning = sinceBlockedWarning + self.MS_PER_INGAME_DAY
        end
        if sinceBlockedWarning >= warnInterval then
            state.lastBlockedWarningDayTime = nowDayTime
            self:notifySupportReturn(string.format(
                "Hired trailer still contains %.0f L. Empty it to allow collection. Overrun charges are now £%d.",
                self:getSupportTrailerFillLevel() or 0,
                math.floor((state.totalOverrunCharge or 0) + 0.5)
            ))
        end
        return
    end

    state.remainingMs = math.max(0, (state.remainingMs or 0) - elapsed)

    if state.warningOneHourSent ~= true and state.remainingMs <= (self.SUPPORT_RETURN_WARNING_ONE_HOUR_MS or self.MS_PER_INGAME_HOUR) then
        state.warningOneHourSent = true
        self:notifySupportReturn(string.format("Hired support equipment collection in %s. Please empty the trailer.", self:formatDuration(state.remainingMs)))
    end

    if state.warningFifteenMinSent ~= true and state.remainingMs <= (self.SUPPORT_RETURN_WARNING_FIFTEEN_MIN_MS or (15 * 60 * 1000)) then
        state.warningFifteenMinSent = true
        self:notifySupportReturn(string.format("Final reminder: hired support equipment collection in %s. Empty the trailer now.", self:formatDuration(state.remainingMs)))
    end

    if state.remainingMs <= 0 then
        if self:isSupportTrailerEmpty() then
            self:autoReturnSupportEquipment("grace period expired and trailer empty")
        elseif state.remainingRealMs > 0 then
            if state.realGraceWarningSent ~= true then
                state.realGraceWarningSent = true
                self:notifySupportReturn(string.format(
                    "The in-game collection window has elapsed, but overrun charges remain suspended for another %.0f real minutes so you can empty the trailer.",
                    math.ceil(state.remainingRealMs / 60000)))
            end
        else
            state.overrunActive = true
            state.overrunChargeAccumulatorMs = 0
            state.lastBlockedWarningDayTime = nowDayTime
            self:notifySupportReturn(string.format(
                "Hired trailer still contains %.0f L. Collection delayed, but overrun charges are now active at £%d per in-game minute.",
                self:getSupportTrailerFillLevel() or 0,
                math.floor((self.SUPPORT_OVERRUN_CHARGE_PER_MINUTE or self.WAITING_CHARGE_PER_MINUTE or 25) + 0.5)
            ))
            chLog("[SupportReturn] Grace expired but trailer not empty fill=%.2f; overrun active", self:getSupportTrailerFillLevel() or 0)
        end
    end
end

function ContractorHarvesting:cleanupSupportEquipment(removeVehicles)
    local hire = self.hiredSupportEquipment
    if hire == nil then
        return
    end

    for _, vehicle in ipairs(hire.vehicles or {}) do
        if vehicle ~= nil and removeVehicles ~= false and vehicle.delete ~= nil then
            vehicle:delete()
        end
    end

    self.hiredSupportEquipment = nil
    if removeVehicles ~= false then
        self.supportReturnState = nil
    end
end

function ContractorHarvesting:spawnContractorVehicles(job)
    if VehicleLoadingData == nil then
        return false, "VehicleLoadingData unavailable"
    end

    local x, z, angle = self:getSpawnPositionForField(job ~= nil and job.field or nil)
    if type(x) ~= "number" or type(z) ~= "number" then
        return false, "No valid field spawn position for contractor harvester"
    end

    local base = {
        x = x,
        y = nil,
        z = z,
        angle = angle or 0,
        source = "field spawn"
    }

    local combineSpawn = self:getOffsetSpawn(base, 0, -6)
    local headerSpawn = self:getOffsetSpawn(base, 8, -6)

    job.pendingLoads = 2

    local package = job.harvesterPackage or self.HARVESTER_PACKAGES[self.DEFAULT_HARVESTER_PACKAGE]

    local okCombine, reasonCombine = self:loadVehicle(package.combineXml, combineSpawn.x, combineSpawn.z, combineSpawn.angle, "combine", combineSpawn.y, combineSpawn.source, job)
    if not okCombine then
        job.pendingLoads = nil
        return false, reasonCombine
    end

    local okHeader, reasonHeader = self:loadVehicle(package.headerXml, headerSpawn.x, headerSpawn.z, headerSpawn.angle, "header", headerSpawn.y, headerSpawn.source, job)
    if not okHeader then
        job.pendingLoads = nil
        return false, reasonHeader
    end

    if self.VERBOSE_LOGGING then
        chLog("Contractor harvester spawn source: %s", tostring(base.source or "spawn area"))
    end

    return true
end

function ContractorHarvesting:loadVehicle(xmlFilename, x, z, yRot, role, y, spawnSource, job)
    job = job or self.activeJob
    if job == nil or job ~= self.activeJob then return false, "Contractor operation is no longer active" end
    self:ensureWorkOrderIdentity(job)
    job.executionGeneration = job.executionGeneration or 1
    local data = VehicleLoadingData.new()
    data:setFilename(xmlFilename)
    if not data.isValid then
        return false, string.format("Invalid store item/XML: %s", tostring(xmlFilename))
    end

    data:setPropertyState(VehiclePropertyState.MISSION)
    data:setOwnerFarmId(job.farmId)
    data:setIgnoreShopOffset(true)
    data:setPosition(x, y, z, 0.45)
    data:setRotation(0, yRot or 0, 0)

    data:load(ContractorHarvesting.onVehicleLoaded, ContractorHarvesting, { job = job, operationId = job.operationId, generation = job.executionGeneration,
        role = role, xmlFilename = xmlFilename, spawnSource = spawnSource })
    return true
end

function ContractorHarvesting:onVehicleLoaded(vehicles, loadingState, args)
    local job = args ~= nil and args.job or nil
    if not self:isCurrentOperationLoad(args) then
        if vehicles ~= nil then
            for _, vehicle in ipairs(vehicles) do
                if vehicle.delete ~= nil then
                    vehicle:delete()
                end
            end
        end
        return
    end

    if loadingState ~= VehicleLoadingState.OK then
        chLog("Vehicle load failed for role=%s xml=%s", tostring(args ~= nil and args.role), tostring(args ~= nil and args.xmlFilename))
        self:chargeFarm(job.farmId, -(job.price or 0), nil, job, "refund")
        self:cleanupActiveJob(true, job)
        self:beginOperationSupportReturn(job, "contractor loading failed")
        return
    end

    for _, vehicle in ipairs(vehicles or {}) do
        table.insert(job.loadedVehicles, vehicle)

        if args ~= nil and args.role == "combine" then
            job.combine = vehicle
        elseif args ~= nil and args.role == "header" then
            job.header = vehicle
        end

        self:bindWorkOrderVehicle(job, vehicle)
        if vehicle.setOwnerFarmId ~= nil then
            vehicle:setOwnerFarmId(job.farmId, true)
        end

        if args ~= nil then
            self:markContractorVehicle(vehicle, tostring(args.role), job, job.harvesterPackageId, "harvester")
        end

        if args ~= nil and args.role == "combine" then
            self:installFuelAccounting(job, vehicle)
        end
    end

    job.pendingLoads = math.max(0, (job.pendingLoads or 1) - 1)
    if job.pendingLoads == 0 then
        job.state = "LOADED"
        chLog("%s contractor vehicles loaded", tostring(job.harvesterPackage ~= nil and job.harvesterPackage.title or "Contractor"))
    end
end

function ContractorHarvesting:tryAttachHeaderAndStartAI(job)
    job = job or self.activeJob
    if job ~= self.activeJob then return end
    if job == nil or job.combine == nil or job.header == nil then
        return
    end

    local attached = self:tryAttach(job.combine, job.header)
    if not attached then
        chLog("Could not attach header automatically yet; retrying")
        return
    end

    job.state = "PREPARING"
    job.startAfter = (g_time or 0) + self.PREPARE_DELAY_MS

    chLog("Header attached; preparing harvester before AI start")
end


function ContractorHarvesting:getImplementJointIndices(attacherVehicle, attachable)
    if attacherVehicle == nil or attachable == nil or attacherVehicle.getAttachedImplements == nil then
        return nil, nil
    end

    local ok, implements = pcall(attacherVehicle.getAttachedImplements, attacherVehicle)
    if not ok or implements == nil then
        return nil, nil
    end

    for _, implement in pairs(implements) do
        if implement ~= nil and implement.object == attachable then
            return implement.jointDescIndex, implement.inputJointDescIndex
        end
    end

    return nil, nil
end

function ContractorHarvesting:prepareManualAttachForScriptedAttach(attachable)
    if attachable == nil then
        return
    end

    local ptoSpec = attachable.spec_manualAttachPowerTakeOff
    if ptoSpec ~= nil then
        ptoSpec.isBlockingInitialPtoDetach = true
    end

    local hoseSpec = attachable.spec_manualAttachConnectionHoses
    if hoseSpec ~= nil then
        hoseSpec.isBlockingInitialHoseDetach = true
    end
end

function ContractorHarvesting:queueManualAttachConnection(attacherVehicle, attachable, jointDescIndex, inputJointDescIndex)
    if attacherVehicle == nil or attachable == nil then
        return
    end

    self.pendingManualAttachConnections = self.pendingManualAttachConnections or {}
    table.insert(self.pendingManualAttachConnections, {
        attacherVehicle = attacherVehicle,
        attachable = attachable,
        jointDescIndex = jointDescIndex,
        inputJointDescIndex = inputJointDescIndex,
        attemptsLeft = 8,
        nextTry = (g_time or 0) + 150
    })
end

function ContractorHarvesting:updateManualAttachConnections(dt)
    local pending = self.pendingManualAttachConnections
    if pending == nil or #pending == 0 then
        return
    end

    local now = g_time or 0
    for i = #pending, 1, -1 do
        local entry = pending[i]
        if entry == nil or entry.attacherVehicle == nil or entry.attachable == nil then
            table.remove(pending, i)
        elseif now >= (entry.nextTry or 0) then
            self:connectManualAttachSystems(entry.attacherVehicle, entry.attachable, entry.jointDescIndex, entry.inputJointDescIndex, true)

            entry.attemptsLeft = (entry.attemptsLeft or 0) - 1
            entry.nextTry = now + 250

            local ptoOk = true
            if entry.attachable.isPtoAttached ~= nil then
                local ok, result = pcall(entry.attachable.isPtoAttached, entry.attachable)
                ptoOk = ok and result ~= false
            end

            local hosesOk = true
            if entry.attachable.hasAttachedHoses ~= nil then
                local ok, result = pcall(entry.attachable.hasAttachedHoses, entry.attachable)
                hosesOk = ok and result ~= false
            end

            if (ptoOk and hosesOk) or entry.attemptsLeft <= 0 then
                table.remove(pending, i)
            end
        end
    end
end

function ContractorHarvesting:connectManualAttachSystems(attacherVehicle, attachable, jointDescIndex, inputJointDescIndex, suppressRetryQueue)
    if attacherVehicle == nil or attachable == nil then
        return
    end

    if jointDescIndex == nil or inputJointDescIndex == nil then
        local jointIndex, inputIndex = self:getImplementJointIndices(attacherVehicle, attachable)
        jointDescIndex = jointDescIndex or jointIndex
        inputJointDescIndex = inputJointDescIndex or inputIndex
    end

    if jointDescIndex == nil or inputJointDescIndex == nil then
        return
    end

    self:prepareManualAttachForScriptedAttach(attachable)

    if g_manualAttach ~= nil then
        if g_manualAttach.attachPowerTakeOff ~= nil then
            pcall(g_manualAttach.attachPowerTakeOff, g_manualAttach, attacherVehicle, attachable, true)
        end
        if g_manualAttach.attachConnectionHoses ~= nil then
            pcall(g_manualAttach.attachConnectionHoses, g_manualAttach, attacherVehicle, attachable, true)
        end
    end

    if attacherVehicle.attachPowerTakeOff ~= nil then
        pcall(attacherVehicle.attachPowerTakeOff, attacherVehicle, attachable, inputJointDescIndex, jointDescIndex)
    end
    if attacherVehicle.handlePowerTakeOffPostAttach ~= nil then
        pcall(attacherVehicle.handlePowerTakeOffPostAttach, attacherVehicle, jointDescIndex)
    end
    if attachable.connectHosesToAttacherVehicle ~= nil then
        pcall(attachable.connectHosesToAttacherVehicle, attachable, attacherVehicle, inputJointDescIndex, jointDescIndex)
    end
    if attachable.connectCustomHosesToAttacherVehicle ~= nil then
        pcall(attachable.connectCustomHosesToAttacherVehicle, attachable, attacherVehicle, inputJointDescIndex, jointDescIndex)
    end
    if attachable.updateAttachedConnectionHoses ~= nil then
        pcall(attachable.updateAttachedConnectionHoses, attachable, attacherVehicle)
    end

    local ptoSpec = attacherVehicle.spec_attachPowerTakeOffsManually
    if ptoSpec ~= nil and attacherVehicle.togglePTOAttachState ~= nil then
        local attachedPTOs = ptoSpec.attachedPTOs
        if attachedPTOs == nil or attachedPTOs[jointDescIndex] == nil then
            pcall(attacherVehicle.togglePTOAttachState, attacherVehicle, attachable, jointDescIndex, inputJointDescIndex)
        end
    end

    local hoseSpec = attacherVehicle.spec_attachConnectionHosesManually
    if hoseSpec ~= nil and attacherVehicle.toggleConnectionHoseAttachState ~= nil then
        local attachedHoses = hoseSpec.attachedHoses
        if attachedHoses == nil or attachedHoses[jointDescIndex] == nil then
            pcall(attacherVehicle.toggleConnectionHoseAttachState, attacherVehicle, attachable, jointDescIndex, inputJointDescIndex)
        end
    end

    if suppressRetryQueue ~= true then
        self:queueManualAttachConnection(attacherVehicle, attachable, jointDescIndex, inputJointDescIndex)
    end
end

function ContractorHarvesting:tryAttachWithIndices(attacherVehicle, attachable, inputJointDescIndex, jointDescIndex, loadFromSavegame)
    if attacherVehicle == nil or attachable == nil then
        return false
    end
    if attacherVehicle.attachImplement == nil then
        return false
    end

    local inputIndex = tonumber(inputJointDescIndex)
    local jointIndex = tonumber(jointDescIndex)
    if inputIndex == nil or jointIndex == nil then
        return false
    end

    local spec = attacherVehicle.spec_attacherJoints
    local attachableSpec = attachable.spec_attachable
    if spec == nil or spec.attacherJoints == nil or spec.attacherJoints[jointIndex] == nil then
        return false
    end
    if attachableSpec == nil or attachableSpec.inputAttacherJoints == nil or attachableSpec.inputAttacherJoints[inputIndex] == nil then
        return false
    end

    local compatible = true
    if AttacherJoints ~= nil and AttacherJoints.getAttacherJointCompatibility ~= nil then
        compatible = AttacherJoints.getAttacherJointCompatibility(
            attacherVehicle,
            spec.attacherJoints[jointIndex],
            attachable,
            attachableSpec.inputAttacherJoints[inputIndex]
        )
    end

    chLog(
        "[PersistenceDebug] ATTACH_REQUEST_EXACT attacher=%s attachable=%s jointIndex=%s inputIndex=%s compatible=%s loadFromSavegame=%s",
        tostring(attacherVehicle.getName ~= nil and attacherVehicle:getName() or attacherVehicle.configFileName),
        tostring(attachable.getName ~= nil and attachable:getName() or attachable.configFileName),
        tostring(jointIndex),
        tostring(inputIndex),
        tostring(compatible),
        tostring(loadFromSavegame == true)
    )

    if not compatible then
        return false
    end

    self:prepareManualAttachForScriptedAttach(attachable)
    local ok, result = pcall(attacherVehicle.attachImplement, attacherVehicle, attachable, inputIndex, jointIndex, true, nil, false, true, loadFromSavegame == true)
    if not ok then
        chLog("[PersistenceDebug] ATTACH_REQUEST_EXACT failed: %s", tostring(result))
        return false
    end

    if result ~= false then
        self:connectManualAttachSystems(attacherVehicle, attachable, jointIndex, inputIndex)
    end

    return result ~= false
end

function ContractorHarvesting:tryAttach(attacherVehicle, attachable, loadFromSavegame, preferNearest)
    if attacherVehicle == nil or attachable == nil then
        return false
    end
    if attacherVehicle.attachImplement == nil or attachable.getInputAttacherJoints == nil then
        return false
    end

    local spec = attacherVehicle.spec_attacherJoints
    local inputJoints = attachable:getInputAttacherJoints()
    if spec == nil or spec.attacherJoints == nil or inputJoints == nil then
        return false
    end

    local bestJointIndex = nil
    local bestInputIndex = nil
    local bestDistanceSq = math.huge

    for jointIndex, attacherJoint in ipairs(spec.attacherJoints) do
        for inputIndex, inputJoint in ipairs(inputJoints) do
            local compatible = true
            if AttacherJoints ~= nil and AttacherJoints.getAttacherJointCompatibility ~= nil then
                compatible = AttacherJoints.getAttacherJointCompatibility(attacherVehicle, attacherJoint, attachable, inputJoint)
            end

            if compatible then
                local distanceSq = 0
                if preferNearest == true and attacherJoint.jointTransform ~= nil and inputJoint.node ~= nil and calcDistanceSquaredFrom ~= nil then
                    distanceSq = calcDistanceSquaredFrom(attacherJoint.jointTransform, inputJoint.node)
                end

                if preferNearest ~= true then
                    bestJointIndex = jointIndex
                    bestInputIndex = inputIndex
                    bestDistanceSq = distanceSq
                    break
                elseif distanceSq < bestDistanceSq then
                    bestJointIndex = jointIndex
                    bestInputIndex = inputIndex
                    bestDistanceSq = distanceSq
                end
            end
        end

        if bestJointIndex ~= nil and preferNearest ~= true then
            break
        end
    end

    if bestJointIndex == nil or bestInputIndex == nil then
        return false
    end

    chLog(
        "[PersistenceDebug] ATTACH_REQUEST attacher=%s attachable=%s jointIndex=%s inputIndex=%s distanceSq=%.4f loadFromSavegame=%s nearest=%s",
        tostring(attacherVehicle.getName ~= nil and attacherVehicle:getName() or attacherVehicle.configFileName),
        tostring(attachable.getName ~= nil and attachable:getName() or attachable.configFileName),
        tostring(bestJointIndex),
        tostring(bestInputIndex),
        tonumber(bestDistanceSq) or 0,
        tostring(loadFromSavegame == true),
        tostring(preferNearest == true)
    )

    self:prepareManualAttachForScriptedAttach(attachable)
    attacherVehicle:attachImplement(attachable, bestInputIndex, bestJointIndex, true, nil, false, true, loadFromSavegame == true)
    self:connectManualAttachSystems(attacherVehicle, attachable, bestJointIndex, bestInputIndex)
    return true
end

function ContractorHarvesting:debugHarvesterState(combine, header)
    local function safeCall(obj, fnName, ...)
        if obj ~= nil and obj[fnName] ~= nil then
            local ok, result = pcall(obj[fnName], obj, ...)
            if ok then
                return result
            end

            return "ERR: " .. tostring(result)
        end

        return "N/A"
    end

    chLog(
        "Combine state: canStartFieldWork=%s isTurnedOn=%s isAIActive=%s",
        tostring(safeCall(combine, "getCanStartFieldWork")),
        tostring(safeCall(combine, "getIsTurnedOn")),
        tostring(safeCall(combine, "getIsAIActive"))
    )

    chLog(
        "Header state: canStartFieldWork=%s isTurnedOn=%s isLowered=%s",
        tostring(safeCall(header, "getCanStartFieldWork")),
        tostring(safeCall(header, "getIsTurnedOn")),
        tostring(safeCall(header, "getIsLowered", false))
    )

    if header ~= nil and header.getCanAIImplementContinueWork ~= nil then
        local ok, canContinue, stopAI, reason = pcall(header.getCanAIImplementContinueWork, header, false)
        chLog(
            "Header AI continue: ok=%s canContinue=%s stopAI=%s reason=%s",
            tostring(ok),
            tostring(canContinue),
            tostring(stopAI),
            tostring(reason)
        )
    end
end

function ContractorHarvesting:applyContractorWorkSpeed(job)
    if job == nil then
        return
    end

    local option = job.workSpeedOption or self:getWorkSpeedOption(job.workSpeedId) or self:getWorkSpeedOption(self.DEFAULT_WORK_SPEED_OPTION)
    local speed = job.workSpeedKmh or (option ~= nil and option.speedKmh) or 10

    local function apply(vehicle)
        if vehicle == nil or type(speed) ~= "number" or speed <= 0 then
            return
        end

        if vehicle.ch_originalContractorSpeedLimit == nil then
            vehicle.ch_originalContractorSpeedLimit = vehicle.speedLimit
        end

        vehicle.speedLimit = speed

        if vehicle.getMotor ~= nil then
            local okMotor, motor = pcall(vehicle.getMotor, vehicle)
            if okMotor and motor ~= nil and motor.setSpeedLimit ~= nil then
                pcall(motor.setSpeedLimit, motor, speed)
            end
        end
    end

    apply(job.combine)
    apply(job.header)
end

function ContractorHarvesting:applyStrawMode(combine, strawMode)
    if combine == nil or strawMode == "forage" then
        return
    end

    local enableSwath = strawMode ~= "chop"

    if combine.setIsSwathActive ~= nil then
        pcall(combine.setIsSwathActive, combine, enableSwath)
        return
    end

    if combine.setStrawEnabled ~= nil then
        pcall(combine.setStrawEnabled, combine, enableSwath)
        return
    end

    if combine.spec_combine ~= nil then
        if combine.spec_combine.isSwathActive ~= nil then
            combine.spec_combine.isSwathActive = enableSwath
        end

        if combine.spec_combine.strawEnable ~= nil then
            combine.spec_combine.strawEnable = enableSwath
        end
    end
end


function ContractorHarvesting:disableAIJobCost(aiJob)
    if aiJob == nil then
        return
    end

    aiJob.pendingCost = 0

    aiJob.getPricePerMs = function()
        return 0
    end

    aiJob.updateCost = function(jobSelf, dt)
        jobSelf.pendingCost = 0
    end
end


function ContractorHarvesting:installFuelAccounting(job, vehicle)
    if job == nil or vehicle == nil or job.fuelAccountingInstalled then
        return
    end

    if vehicle.updateConsumers == nil then
        chLog("Fuel accounting unavailable for contractor combine: updateConsumers missing")
        return
    end

    job.originalUpdateConsumers = vehicle.updateConsumers
    job.fuelAccountingInstalled = true
    job.fuelAccountLevels = job.fuelAccountLevels or {}
    self:captureCurrentFuelLevels(job, vehicle)

    vehicle.updateConsumers = function(vehicleSelf, dt, accInput)
        local missionInfo = g_currentMission ~= nil and g_currentMission.missionInfo or nil
        local oldHelperBuyFuel = nil

        if missionInfo ~= nil then
            oldHelperBuyFuel = missionInfo.helperBuyFuel
            missionInfo.helperBuyFuel = false
        end

        local ok, err = pcall(job.originalUpdateConsumers, vehicleSelf, dt, accInput)

        if missionInfo ~= nil then
            missionInfo.helperBuyFuel = oldHelperBuyFuel
        end

        if not ok then
            error(err)
        end

        ContractorHarvesting:accountAndRestoreFuelAfterConsumerUpdate(job, vehicleSelf)
    end

    chLog("Installed contractor fuel accounting on combine")
end

function ContractorHarvesting:restoreFuelAccounting(job)
    if job == nil or not job.fuelAccountingInstalled then
        return
    end

    if job.combine ~= nil and job.originalUpdateConsumers ~= nil then
        job.combine.updateConsumers = job.originalUpdateConsumers
    end

    job.fuelAccountingInstalled = false
    job.originalUpdateConsumers = nil
end

function ContractorHarvesting:captureCurrentFuelLevels(job, vehicle)
    if job == nil or vehicle == nil or vehicle.spec_motorized == nil or vehicle.getFillUnitFillLevel == nil then
        return
    end

    job.fuelAccountLevels = job.fuelAccountLevels or {}

    local processed = {}
    for _, consumer in pairs(vehicle.spec_motorized.consumers or {}) do
        local fillUnitIndex = consumer.fillUnitIndex
        if fillUnitIndex ~= nil and not processed[fillUnitIndex] then
            local fillType = consumer.fillType
            if fillType == FillType.DIESEL or fillType == FillType.DEF then
                local okLevel, level = pcall(vehicle.getFillUnitFillLevel, vehicle, fillUnitIndex)
                if okLevel and type(level) == "number" then
                    job.fuelAccountLevels[fillUnitIndex] = {
                        level = level,
                        fillType = fillType
                    }
                    processed[fillUnitIndex] = true
                end
            end
        end
    end
end

function ContractorHarvesting:accountAndRestoreFuelAfterConsumerUpdate(job, vehicle)
    if job == nil or vehicle == nil or vehicle.spec_motorized == nil or vehicle.getFillUnitFillLevel == nil then
        return
    end

    job.fuelAccountLevels = job.fuelAccountLevels or {}

    local processed = {}
    for _, consumer in pairs(vehicle.spec_motorized.consumers or {}) do
        local fillUnitIndex = consumer.fillUnitIndex
        if fillUnitIndex ~= nil and not processed[fillUnitIndex] then
            local fillType = consumer.fillType
            if fillType == FillType.DIESEL or fillType == FillType.DEF then
                processed[fillUnitIndex] = true

                local okLevel, currentLevel = pcall(vehicle.getFillUnitFillLevel, vehicle, fillUnitIndex)
                if okLevel and type(currentLevel) == "number" then
                    local record = job.fuelAccountLevels[fillUnitIndex]
                    if record == nil then
                        job.fuelAccountLevels[fillUnitIndex] = {
                            level = currentLevel,
                            fillType = fillType
                        }
                    else
                        local previousLevel = record.level or currentLevel
                        local consumed = previousLevel - currentLevel

                        if consumed > 0.001 then
                            if fillType == FillType.DIESEL then
                                job.fuelLitresUsed = (job.fuelLitresUsed or 0) + consumed
                            elseif fillType == FillType.DEF then
                                job.defLitresUsed = (job.defLitresUsed or 0) + consumed
                            end

                            if vehicle.addFillUnitFillLevel ~= nil then
                                pcall(
                                    vehicle.addFillUnitFillLevel,
                                    vehicle,
                                    job.farmId or FarmManager.SINGLEPLAYER_FARM_ID,
                                    fillUnitIndex,
                                    consumed,
                                    fillType,
                                    ToolType ~= nil and ToolType.UNDEFINED or nil
                                )
                            end

                            record.level = previousLevel
                        elseif consumed < -0.001 then
                            record.level = currentLevel
                        else
                            record.level = currentLevel
                        end
                    end
                end
            end
        end
    end
end

function ContractorHarvesting:getContractorFuelCharge(job)
    if job == nil then
        return 0
    end

    local dieselLitres = job.fuelLitresUsed or 0
    if dieselLitres < self.MIN_FUEL_CHARGE_LITRES then
        return 0
    end

    local costPerLitre = 0
    if g_currentMission ~= nil and g_currentMission.economyManager ~= nil and g_currentMission.economyManager.getCostPerLiter ~= nil and FillType ~= nil and FillType.DIESEL ~= nil then
        local ok, cost = pcall(g_currentMission.economyManager.getCostPerLiter, g_currentMission.economyManager, FillType.DIESEL)
        if ok and type(cost) == "number" then
            costPerLitre = cost
        end
    end

    if costPerLitre <= 0 then
        costPerLitre = 1
    end

    return dieselLitres * costPerLitre * self.FUEL_CHARGE_MARKUP
end

function ContractorHarvesting:chargeContractorFuel(job)
    if job == nil or job.fuelChargeApplied then
        return 0
    end

    local amount = self:getContractorFuelCharge(job)
    job.fuelChargeApplied = true
    job.fuelCharge = amount

    if amount <= 0 then
        return 0
    end

    self:chargeFarm(job.farmId, amount, self:getContractorMoneyType(), job, "fuel")

    chLog(
        "Charged contractor fuel as lump sum: %.2f L diesel, %.2f L DEF, £%d",
        job.fuelLitresUsed or 0,
        job.defLitresUsed or 0,
        math.floor(amount + 0.5)
    )

    return amount
end

function ContractorHarvesting:finishJob(job)
    job = job or self.activeJob
    if job ~= self.activeJob then return end
    if job == nil then
        return
    end
    if not self:isForageJob(job) and not self:isCombineEmpty(job.combine) then
        self:enterUnloadWait("WAITING_UNLOAD_FINISH", job)
        return
    end
    local completedX, completedZ = self:getSpawnPositionForField(job.field)
    if completedX ~= nil and completedZ ~= nil then self.lastCompletedFieldPosition = {x=completedX, z=completedZ} end

    local fuelCharge = self:chargeContractorFuel(job)
    local basePrice = job.basePrice or job.price or 0
    local waitingCharges = job.waitingCharges or 0
    fuelCharge = fuelCharge or job.fuelCharge or 0
    local totalCharged = basePrice + waitingCharges + fuelCharge
    local packageTitle = job.harvesterPackage ~= nil and job.harvesterPackage.title or "Unknown"

    chLog(
        "Finished %s contractor job on %s. Base=£%d waiting=£%d fuel=£%d total=£%d",
        tostring(packageTitle),
        tostring(job.fieldName),
        math.floor(basePrice + 0.5),
        math.floor(waitingCharges + 0.5),
        math.floor(fuelCharge + 0.5),
        math.floor(totalCharged + 0.5)
    )

    local completionMessage = string.format(
        "%s contractor equipment collected. Job complete. Booking £%d, waiting £%d, fuel £%d.%s",
        tostring(packageTitle),
        math.floor(basePrice + 0.5),
        math.floor(waitingCharges + 0.5),
        math.floor(fuelCharge + 0.5),
        self:operationUsesSupport(job) and " Hired support equipment will be collected after the unload grace period." or ""
    )

    if not self:sendPhoneNotification(
        job.farmId,
        "Contractor Job Complete",
        completionMessage,
        "contractorComplete"
    ) and g_currentMission ~= nil and g_currentMission.addIngameNotification ~= nil then
        g_currentMission:addIngameNotification(
            FSBaseMission.INGAME_NOTIFICATION_INFO,
            completionMessage
        )
    end

    if self:operationUsesSupport(job) then
        self:beginOperationSupportReturn(job, "harvester finished")
    end

    self:cleanupActiveJob(true, job)
end

function ContractorHarvesting:cleanupActiveJob(removeVehicles, job)
    job = job or self.activeJob
    if job ~= self.activeJob then return end
    if job == nil then
        return
    end

    job.executionGeneration = (job.executionGeneration or 1) + 1
    self:restoreFuelAccounting(job)
    self:stopContractorAIJob(job)

    if removeVehicles ~= false then
        local harvesterHireId = nil
        for _, vehicle in ipairs(job.loadedVehicles or {}) do
            if vehicle ~= nil and vehicle.ch_contractorHarvestingHireId ~= nil then
                harvesterHireId = vehicle.ch_contractorHarvestingHireId
                break
            end
        end
        harvesterHireId = harvesterHireId or self:makeContractorVehicleHireId(job, job.farmId, job.harvesterPackageId)
        self:deleteMarkedContractorVehicles("harvester", harvesterHireId, job.loadedVehicles, "active job cleanup")
    end

    if self.activeJob == job then self.activeJob = nil end
    self:refreshWorkOrders()
end


ContractorHarvestingMapFrameExtension = ContractorHarvestingMapFrameExtension or {}

function ContractorHarvesting:getFieldLookupIdFromFieldObject(field, fallbackIndex)
    if field == nil then return nil end
    if field.getId ~= nil then return tonumber(field:getId()) end
    return tonumber(self:getFieldFarmlandId(field))
end

function ContractorHarvesting:getFieldFarmlandId(field)
    if field == nil then
        return nil
    end

    if field.getFarmlandId ~= nil then
        local ok, result = pcall(field.getFarmlandId, field)
        if ok and result ~= nil then
            return result
        end
    end

    if field.farmlandId ~= nil then
        return field.farmlandId
    end

    if field.farmland ~= nil then
        if type(field.farmland) == "table" and field.farmland.getId ~= nil then
            return field.farmland:getId()
        end
        if type(field.farmland) == "table" and field.farmland.id ~= nil then
            return field.farmland.id
        end
        if type(field.farmland) == "number" then
            return field.farmland
        end
    end

    if field.farmlandIndex ~= nil then
        return field.farmlandIndex
    end

    return nil
end

function ContractorHarvesting:getFieldLookupIdForFarmland(farmlandId)
    if farmlandId == nil or g_fieldManager == nil or g_fieldManager.getFields == nil then
        return nil
    end

    local fields = g_fieldManager:getFields()
    if fields == nil then
        return nil
    end

    for index, field in pairs(fields) do
        if field ~= nil then
            local fieldFarmlandId = self:getFieldFarmlandId(field)
            if fieldFarmlandId ~= nil and tonumber(fieldFarmlandId) == tonumber(farmlandId) then
                return self:getFieldLookupIdFromFieldObject(field, index)
            end
        end
    end

    return nil
end

function ContractorHarvesting:getPdaSelectedFieldLookupId(mapFrame)
    if mapFrame == nil then
        return nil
    end

    local selectedFarmland = mapFrame.selectedFarmland
    if selectedFarmland ~= nil then
        local farmlandId = selectedFarmland.id or selectedFarmland.farmlandId or selectedFarmland.index
        if farmlandId ~= nil then
            local fieldLookupId = self:getFieldLookupIdForFarmland(farmlandId)
            if fieldLookupId ~= nil then
                chDebug("PDA contractor button resolved selected farmland %s to field %s", tostring(farmlandId), tostring(fieldLookupId))
                return fieldLookupId
            end
        end
        return nil
    end

    local directFieldKeys = {
        "selectedField",
        "currentSelectedField",
        "selectedFieldInfo",
        "selectedFieldData"
    }

    for _, key in ipairs(directFieldKeys) do
        local selectedField = mapFrame[key]
        if selectedField ~= nil then
            if type(selectedField) == "number" then
                chDebug("PDA contractor button used direct numeric %s=%s", tostring(key), tostring(selectedField))
                return selectedField
            end
            if type(selectedField) == "table" then
                local lookupId = self:getFieldLookupIdFromFieldObject(selectedField, selectedField.index)
                if lookupId ~= nil then
                    chDebug("PDA contractor button used direct table %s=%s", tostring(key), tostring(lookupId))
                    return lookupId
                end
            end
        end
    end

    if mapFrame.selectedFieldIndex ~= nil then
        chDebug("PDA contractor button used selectedFieldIndex=%s", tostring(mapFrame.selectedFieldIndex))
        local fields = g_fieldManager ~= nil and g_fieldManager:getFields() or {}
        return self:getFieldLookupIdFromFieldObject(fields[mapFrame.selectedFieldIndex])
    end

    return nil
end
function ContractorHarvesting:getCanUsePdaContractorButton(mapFrame, sellFarmlandActive)
    local id = self:getPdaSelectedFieldLookupId(mapFrame)
    return self:canHireOnField(self:getFieldByIdOrIndex(id), g_currentMission:getFarmId())
end

function ContractorHarvesting:openContractorUiFromPda(mapFrame)
    local fieldLookupId = nil

    if true then
        fieldLookupId = self:getPdaSelectedFieldLookupId(mapFrame)
        if fieldLookupId == nil then
            self:showContractorUiMessage("Could not identify the selected field from the PDA map.")
            return true
        end
    end

    if InGameMenuMapUtil ~= nil and mapFrame ~= nil then
        if mapFrame.contextBox ~= nil then
            InGameMenuMapUtil.hideContextBox(mapFrame.contextBox)
        end
        if mapFrame.contextBoxPlayer ~= nil then
            InGameMenuMapUtil.hideContextBox(mapFrame.contextBoxPlayer)
        end
        if mapFrame.contextBoxFarmland ~= nil then
            InGameMenuMapUtil.hideContextBox(mapFrame.contextBoxFarmland)
        end
    end

    local result = self:openContractorOptionUi(fieldLookupId)
    if result ~= nil and result ~= "Contractor hire menu opened." then
        self:showContractorUiMessage(result)
    end

    return true
end

function ContractorHarvestingMapFrameExtension.onLoadMapFinished(self, superFunc)
    if InGameMenuMapFrame ~= nil and InGameMenuMapFrame.ACTIONS ~= nil and InGameMenuMapFrame.ACTIONS.CONTRACTOR_HARVESTING == nil then
        local count = 0
        for _ in pairs(InGameMenuMapFrame.ACTIONS) do
            count = count + 1
        end

        InGameMenuMapFrame.ACTIONS.CONTRACTOR_HARVESTING = count + 1
    end

    if InGameMenuMapFrame ~= nil and InGameMenuMapFrame.ACTIONS ~= nil and InGameMenuMapFrame.ACTIONS.CONTRACTOR_HARVESTING ~= nil then
        self.contextActions[InGameMenuMapFrame.ACTIONS.CONTRACTOR_HARVESTING] = {
            title = g_i18n ~= nil and g_i18n:getText("button_contractorHarvesting") or "Hire contractor",
            callback = ContractorHarvestingMapFrameExtension.openContractorHarvesting,
            isActive = false
        }
    end

    superFunc(self)
end

function ContractorHarvestingMapFrameExtension.setMapInputContext(self, superFunc, enterVehicleActive, resetVehicleActive, sellVehicleActive,
    visitPlaceActive, setMarkerActive, removeMarkerActive, buyFarmlandActive, sellFarmlandActive, manageActive)
    if InGameMenuMapFrame ~= nil and InGameMenuMapFrame.ACTIONS ~= nil and InGameMenuMapFrame.ACTIONS.CONTRACTOR_HARVESTING ~= nil and self.contextActions ~= nil then
        local action = self.contextActions[InGameMenuMapFrame.ACTIONS.CONTRACTOR_HARVESTING]
        if action ~= nil then
            action.isActive = ContractorHarvesting:getCanUsePdaContractorButton(self, sellFarmlandActive)
            if ContractorHarvesting:getHasActiveContractors() then
                action.title = "Manage contractor"
            elseif ContractorHarvesting.activeBooking ~= nil then
                action.title = "Manage booking"
            else
                action.title = g_i18n ~= nil and g_i18n:getText("button_contractorHarvesting") or "Hire contractor"
            end
        end
    end

    superFunc(self, enterVehicleActive, resetVehicleActive, sellVehicleActive, visitPlaceActive, setMarkerActive, removeMarkerActive, buyFarmlandActive, sellFarmlandActive, manageActive)
end

function ContractorHarvestingMapFrameExtension.openContractorHarvesting(inGameMenuMapFrame, element)
    return ContractorHarvesting:openContractorUiFromPda(inGameMenuMapFrame)
end

if InGameMenuMapFrame ~= nil and Utils ~= nil and Utils.overwrittenFunction ~= nil then
    InGameMenuMapFrame.onLoadMapFinished = Utils.overwrittenFunction(InGameMenuMapFrame.onLoadMapFinished, ContractorHarvestingMapFrameExtension.onLoadMapFinished)
    InGameMenuMapFrame.setMapInputContext = Utils.overwrittenFunction(InGameMenuMapFrame.setMapInputContext, ContractorHarvestingMapFrameExtension.setMapInputContext)
end


function ContractorHarvesting.vehicleSaveToXMLFile(vehicle, xmlFile, key, usedModNames)
    if vehicle == nil or xmlFile == nil or key == nil then
        return
    end

    if vehicle.ch_contractorHarvestingVehicle ~= true then
        return
    end

    local markerKey = key .. ".contractorHarvesting"
    if vehicle.ch_contractorWorkOrderId ~= nil then
        xmlFile:setInt(markerKey .. "#workOrderId", vehicle.ch_contractorWorkOrderId)
        xmlFile:setString(markerKey .. "#operationId", vehicle.ch_contractorOperationId or "")
    end
    xmlFile:setBool(markerKey .. "#exists", true)
    xmlFile:setString(markerKey .. "#version", ContractorHarvesting.MOD_VERSION or "2.0.2")
    xmlFile:setString(markerKey .. "#role", vehicle.ch_contractorHarvestingRole or "unknown")
    xmlFile:setString(markerKey .. "#group", vehicle.ch_contractorHarvestingGroup or "support")
    xmlFile:setString(markerKey .. "#hireId", vehicle.ch_contractorHarvestingHireId or "")
    xmlFile:setString(markerKey .. "#packageId", vehicle.ch_contractorHarvestingPackageId or "")
    if vehicle.ch_contractorHarvestingFarmId ~= nil then
        xmlFile:setInt(markerKey .. "#farmId", vehicle.ch_contractorHarvestingFarmId)
    end

    chLog(
        "[PersistenceDebug] VEHICLE_MARK_SAVE role=%s group=%s hireId=%s packageId=%s key=%s",
        tostring(vehicle.ch_contractorHarvestingRole),
        tostring(vehicle.ch_contractorHarvestingGroup),
        tostring(vehicle.ch_contractorHarvestingHireId),
        tostring(vehicle.ch_contractorHarvestingPackageId),
        tostring(key)
    )
end

function ContractorHarvesting.vehicleLoadFromXML(vehicle, vehicleLoadingData)
    if vehicle == nil or vehicle.savegame == nil then
        return
    end

    local savegame = vehicle.savegame
    local xmlFile = savegame.xmlFile
    local key = savegame.key
    if xmlFile == nil or key == nil then
        return
    end

    local markerKey = key .. ".contractorHarvesting"
    if not xmlFile:getBool(markerKey .. "#exists", false) then
        return
    end

    vehicle.ch_contractorWorkOrderId = xmlFile:getInt(markerKey .. "#workOrderId")
    vehicle.ch_contractorOperationId = xmlFile:getString(markerKey .. "#operationId")
    vehicle.ch_contractorHarvestingVehicle = true
    vehicle.ch_contractorHarvestingRole = xmlFile:getString(markerKey .. "#role", "unknown")
    vehicle.ch_contractorHarvestingGroup = xmlFile:getString(markerKey .. "#group", "support")
    vehicle.ch_contractorHarvestingHireId = xmlFile:getString(markerKey .. "#hireId", "")
    vehicle.ch_contractorHarvestingPackageId = xmlFile:getString(markerKey .. "#packageId", "")
    vehicle.ch_contractorHarvestingFarmId = xmlFile:getInt(markerKey .. "#farmId")
    ContractorHarvesting:applyTemporaryContractorOwnership(vehicle)

    if vehicle.ch_contractorHarvestingGroup == "support" then
        vehicle.isContractorSupportEquipment = true
    elseif vehicle.ch_contractorHarvestingGroup == "harvester" then
        vehicle.isContractorHarvestingEquipment = true
        if vehicle.ch_contractorHarvestingRole == "combine" then
            vehicle.isContractorHarvester = true
        elseif vehicle.ch_contractorHarvestingRole == "header" then
            vehicle.isContractorHeader = true
        end
    end

    chLog(
        "[PersistenceDebug] VEHICLE_MARK_LOAD role=%s group=%s hireId=%s packageId=%s xml=%s",
        tostring(vehicle.ch_contractorHarvestingRole),
        tostring(vehicle.ch_contractorHarvestingGroup),
        tostring(vehicle.ch_contractorHarvestingHireId),
        tostring(vehicle.ch_contractorHarvestingPackageId),
        tostring(vehicle.configFileName or vehicle.xmlFilename or vehicle.filename)
    )

    if ContractorHarvesting ~= nil and ContractorHarvesting.registerMarkedContractorVehicle ~= nil then
        ContractorHarvesting:registerMarkedContractorVehicle(vehicle)
    end
end

if FSCareerMissionInfo ~= nil and Utils ~= nil and Utils.appendedFunction ~= nil then
    FSCareerMissionInfo.saveToXMLFile = Utils.appendedFunction(FSCareerMissionInfo.saveToXMLFile, ContractorHarvesting.saveToXMLFile)
end

if Mission00 ~= nil and Utils ~= nil and Utils.appendedFunction ~= nil then
    Mission00.loadItemsFinished = Utils.appendedFunction(Mission00.loadItemsFinished, ContractorHarvesting.loadFromXMLFile)
end

if Vehicle ~= nil and Utils ~= nil and Utils.appendedFunction ~= nil then
    Vehicle.saveToXMLFile = Utils.appendedFunction(Vehicle.saveToXMLFile, ContractorHarvesting.vehicleSaveToXMLFile)
    Vehicle.load = Utils.appendedFunction(Vehicle.load, ContractorHarvesting.vehicleLoadFromXML)
end

addModEventListener(ContractorHarvesting)

function ContractorHarvesting:saveBookingToXML(xmlFile, bookingKey, booking, includeSupport)
    local bookingData = self:getBookingPersistenceData(booking, includeSupport)
    if bookingData ~= nil then
        if tonumber(booking.fieldIdOrIndex) ~= 0 then
            self:saveWorkOrderIdentity(xmlFile, bookingKey, booking)
        end
        xmlFile:setInt(bookingKey .. "#bookingId", booking.bookingId or 0)
        xmlFile:setBool(bookingKey .. "#exists", true)
        xmlFile:setString(bookingKey .. "#fieldIdOrIndex", tostring(bookingData.fieldIdOrIndex or ""))
        xmlFile:setString(bookingKey .. "#fieldName", tostring(bookingData.fieldName or "field"))
        xmlFile:setInt(bookingKey .. "#farmId", bookingData.farmId or FarmManager.SINGLEPLAYER_FARM_ID)
        xmlFile:setFloat(bookingKey .. "#areaHa", bookingData.areaHa or 0)
        xmlFile:setFloat(bookingKey .. "#price", bookingData.price or 0)
        xmlFile:setFloat(bookingKey .. "#basePrice", bookingData.basePrice or bookingData.price or 0)
        xmlFile:setFloat(bookingKey .. "#baseHarvesting", bookingData.baseHarvesting or 0)
        xmlFile:setFloat(bookingKey .. "#strawCharge", bookingData.strawCharge or 0)
        xmlFile:setFloat(bookingKey .. "#startPremium", bookingData.startPremium or 0)
        xmlFile:setString(bookingKey .. "#supportPackageId", tostring(bookingData.supportPackageId or self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE))
        xmlFile:setFloat(bookingKey .. "#supportCharge", bookingData.supportCharge or 0)
        xmlFile:setString(bookingKey .. "#strawMode", tostring(bookingData.strawMode or "swath"))
        xmlFile:setString(bookingKey .. "#harvesterPackageId", tostring(bookingData.harvesterPackageId or self.DEFAULT_HARVESTER_PACKAGE))
        xmlFile:setString(bookingKey .. "#recommendedHarvesterPackageId", tostring(bookingData.recommendedHarvesterPackageId or ""))
        xmlFile:setString(bookingKey .. "#startOptionId", tostring(bookingData.startOptionId or self.DEFAULT_START_OPTION))
        xmlFile:setString(bookingKey .. "#workSpeedId", tostring(bookingData.workSpeedId or self.DEFAULT_WORK_SPEED_OPTION))
        xmlFile:setFloat(bookingKey .. "#workSpeedKmh", bookingData.workSpeedKmh or 0)
        xmlFile:setFloat(bookingKey .. "#workSpeedPremium", bookingData.workSpeedPremium or 0)
        xmlFile:setFloat(bookingKey .. "#delayMs", bookingData.delayMs or 0)
        xmlFile:setFloat(bookingKey .. "#baseDelayMs", bookingData.baseDelayMs or bookingData.delayMs or 0)
        xmlFile:setBool(bookingKey .. "#daytimeAdjusted", bookingData.daytimeAdjusted == true)
        xmlFile:setFloat(bookingKey .. "#remainingDelayMs", bookingData.remainingDelayMs or 0)
        xmlFile:setFloat(bookingKey .. "#lastDayTime", bookingData.lastDayTime or self:getCurrentDayTimeMs())

        if bookingData.supportPositions ~= nil then
            local function saveSupportPosition(role, position)
                if position == nil then
                    return
                end
                local roleKey = bookingKey .. ".supportPosition." .. role
                xmlFile:setBool(roleKey .. "#exists", true)
                xmlFile:setFloat(roleKey .. "#x", position.x or 0)
                xmlFile:setFloat(roleKey .. "#y", position.y or 0)
                xmlFile:setFloat(roleKey .. "#z", position.z or 0)
                xmlFile:setFloat(roleKey .. "#angle", position.angle or 0)
                self:debugLogSupportPersistencePosition("SAVE_XML", role, position)
            end

            saveSupportPosition("tractor", bookingData.supportPositions.tractor)
            saveSupportPosition("trailer", bookingData.supportPositions.trailer)
        end

        if bookingData.supportAttachment ~= nil then
            local attachmentKey = bookingKey .. ".supportAttachment"
            xmlFile:setBool(attachmentKey .. "#exists", true)
            xmlFile:setBool(attachmentKey .. "#tractorTrailerAttached", bookingData.supportAttachment.tractorTrailerAttached == true)
            if bookingData.supportAttachment.jointDescIndex ~= nil then
                xmlFile:setInt(attachmentKey .. "#jointDescIndex", bookingData.supportAttachment.jointDescIndex)
            end
            if bookingData.supportAttachment.inputJointDescIndex ~= nil then
                xmlFile:setInt(attachmentKey .. "#inputJointDescIndex", bookingData.supportAttachment.inputJointDescIndex)
            end
            chLog(
                "[PersistenceDebug] SAVE_XML support attachment tractorTrailerAttached=%s jointDescIndex=%s inputJointDescIndex=%s",
                tostring(bookingData.supportAttachment.tractorTrailerAttached == true),
                tostring(bookingData.supportAttachment.jointDescIndex),
                tostring(bookingData.supportAttachment.inputJointDescIndex)
            )
        end

        chLog("Saved pending booking for %s with %s remaining", tostring(bookingData.fieldName), self:formatDuration(bookingData.remainingDelayMs or 0))
    end

end

function ContractorHarvesting:loadBookingFromXML(xmlFile, bookingKey)
    if not xmlFile:getBool(bookingKey .. "#exists", false) then return nil end
    local fieldIdOrIndexRaw = xmlFile:getString(bookingKey .. "#fieldIdOrIndex", "")
    local fieldIdOrIndex = tonumber(fieldIdOrIndexRaw) or fieldIdOrIndexRaw
    local field = self:getFieldByIdOrIndex(fieldIdOrIndex)

    local harvesterPackageId = xmlFile:getString(bookingKey .. "#harvesterPackageId", self.DEFAULT_HARVESTER_PACKAGE)
    local startOptionId = xmlFile:getString(bookingKey .. "#startOptionId", self.DEFAULT_START_OPTION)
    local workSpeedId = xmlFile:getString(bookingKey .. "#workSpeedId", self.DEFAULT_WORK_SPEED_OPTION)
    local supportPackageId = xmlFile:getString(bookingKey .. "#supportPackageId", self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE)
    local harvesterPackage = self:getHarvesterPackage(harvesterPackageId) or self:getHarvesterPackage(self.DEFAULT_HARVESTER_PACKAGE)
    local startOption = self:getStartOption(startOptionId) or self:getStartOption(self.DEFAULT_START_OPTION)
    local workSpeedOption = self:getWorkSpeedOption(workSpeedId) or self:getWorkSpeedOption(self.DEFAULT_WORK_SPEED_OPTION)
    local supportPackage = self:getSupportEquipmentPackage(supportPackageId) or self:getSupportEquipmentPackage(self.DEFAULT_SUPPORT_EQUIPMENT_PACKAGE)
    local restoredWorkSpeedKmh = xmlFile:getFloat(bookingKey .. "#workSpeedKmh", workSpeedOption ~= nil and workSpeedOption.speedKmh or 10)
    if type(restoredWorkSpeedKmh) ~= "number" or restoredWorkSpeedKmh <= 0 then
        restoredWorkSpeedKmh = workSpeedOption ~= nil and workSpeedOption.speedKmh or 10
    end

    local restoredSupportPositions = nil
    local function loadSupportPosition(role)
        local roleKey = bookingKey .. ".supportPosition." .. role
        if not xmlFile:getBool(roleKey .. "#exists", false) then
            return nil
        end

        local position = {
            x = xmlFile:getFloat(roleKey .. "#x", 0),
            y = xmlFile:getFloat(roleKey .. "#y", 0),
            z = xmlFile:getFloat(roleKey .. "#z", 0),
            angle = xmlFile:getFloat(roleKey .. "#angle", 0)
        }
        self:debugLogSupportPersistencePosition("LOAD_XML", role, position)
        return position
    end

    local tractorPosition = loadSupportPosition("tractor")
    local trailerPosition = loadSupportPosition("trailer")
    if tractorPosition ~= nil or trailerPosition ~= nil then
        restoredSupportPositions = {
            supportTractor = tractorPosition,
            supportTrailer = trailerPosition
        }
        self:debugLogSupportPersistencePosition("LOAD_MAPPED", "supportTractor", restoredSupportPositions.supportTractor)
        self:debugLogSupportPersistencePosition("LOAD_MAPPED", "supportTrailer", restoredSupportPositions.supportTrailer)
    end

    local restoredSupportAttachment = nil
    local attachmentKey = bookingKey .. ".supportAttachment"
    if xmlFile:getBool(attachmentKey .. "#exists", false) then
        restoredSupportAttachment = {
            tractorTrailerAttached = xmlFile:getBool(attachmentKey .. "#tractorTrailerAttached", false),
            jointDescIndex = xmlFile:getInt(attachmentKey .. "#jointDescIndex"),
            inputJointDescIndex = xmlFile:getInt(attachmentKey .. "#inputJointDescIndex")
        }
        chLog(
            "[PersistenceDebug] LOAD_XML support attachment tractorTrailerAttached=%s jointDescIndex=%s inputJointDescIndex=%s",
            tostring(restoredSupportAttachment.tractorTrailerAttached),
            tostring(restoredSupportAttachment.jointDescIndex),
            tostring(restoredSupportAttachment.inputJointDescIndex)
        )
    end

    local booking = {
        bookingId = xmlFile:getInt(bookingKey .. "#bookingId", 0),
        field = field,
        fieldIdOrIndex = fieldIdOrIndex,
        fieldName = xmlFile:getString(bookingKey .. "#fieldName", string.format("field %s", tostring(fieldIdOrIndexRaw))),
        farmId = xmlFile:getInt(bookingKey .. "#farmId", FarmManager.SINGLEPLAYER_FARM_ID),
        areaHa = xmlFile:getFloat(bookingKey .. "#areaHa", 0),
        price = xmlFile:getFloat(bookingKey .. "#price", 0),
        basePrice = xmlFile:getFloat(bookingKey .. "#basePrice", 0),
        baseHarvesting = xmlFile:getFloat(bookingKey .. "#baseHarvesting", 0),
        strawCharge = xmlFile:getFloat(bookingKey .. "#strawCharge", 0),
        startPremium = xmlFile:getFloat(bookingKey .. "#startPremium", 0),
        supportPackageId = supportPackage ~= nil and supportPackage.id or supportPackageId,
        supportPackage = supportPackage,
        supportCharge = xmlFile:getFloat(bookingKey .. "#supportCharge", 0),
        strawMode = xmlFile:getString(bookingKey .. "#strawMode", "swath"),
        harvesterPackageId = harvesterPackage ~= nil and harvesterPackage.id or harvesterPackageId,
        harvesterPackage = harvesterPackage,
        recommendedHarvesterPackageId = xmlFile:getString(bookingKey .. "#recommendedHarvesterPackageId", ""),
        startOptionId = startOption ~= nil and startOption.id or startOptionId,
        startOption = startOption,
        workSpeedId = workSpeedOption ~= nil and workSpeedOption.id or workSpeedId,
        workSpeedOption = workSpeedOption,
        workSpeedKmh = restoredWorkSpeedKmh,
        workSpeedPremium = xmlFile:getFloat(bookingKey .. "#workSpeedPremium", 0),
        delayMs = xmlFile:getFloat(bookingKey .. "#delayMs", 0),
        baseDelayMs = xmlFile:getFloat(bookingKey .. "#baseDelayMs", xmlFile:getFloat(bookingKey .. "#delayMs", 0)),
        daytimeAdjusted = xmlFile:getBool(bookingKey .. "#daytimeAdjusted", false),
        remainingDelayMs = xmlFile:getFloat(bookingKey .. "#remainingDelayMs", 0),
        lastDayTime = self:getCurrentDayTimeMs(),
        restoredSupportPositions = restoredSupportPositions,
        restoredSupportAttachment = restoredSupportAttachment
    }

    self:readWorkOrderIdentity(xmlFile, bookingKey, booking)
    return booking
end

