-- Scheduling, shared equipment extensions and crop-safe unload positioning.
function ContractorHarvesting:getBookingSupportId(booking)
    local package = booking ~= nil and (booking.supportPackage or self:getSupportEquipmentPackage(booking.supportPackageId)) or nil
    return package ~= nil and package.id or "none"
end

function ContractorHarvesting:canReuseCurrentSupport(booking)
    local hire = self.hiredSupportEquipment
    return hire ~= nil and booking ~= nil and tonumber(hire.farmId) == tonumber(booking.farmId)
        and tostring(hire.packageId) == tostring(self:getBookingSupportId(booking))
end

function ContractorHarvesting:canDispatchWithCurrentSupport(booking)
    if self.hiredSupportEquipment == nil then return true end
    local required = self:getBookingSupportId(booking)
    return required == "none" or self:canReuseCurrentSupport(booking)
end

function ContractorHarvesting:findSupportExtensionBooking()
    local hire = self.hiredSupportEquipment
    if hire == nil then return nil end
    if self.activeBooking ~= nil and self:canReuseCurrentSupport(self.activeBooking) then return self.activeBooking end
    for _, booking in ipairs(self.queuedBookings) do
        if self:canReuseCurrentSupport(booking) then return booking end
    end
    return nil
end

function ContractorHarvesting:selectNextBookingIndex(withoutSupportOnly)
    if #self.queuedBookings == 0 then return nil end
    local bestIndex, bestScore = nil, -math.huge
    local origin = self.lastCompletedFieldPosition
    for index, booking in ipairs(self.queuedBookings) do
        if (not withoutSupportOnly or self:getBookingSupportId(booking) == "none") and self:canDispatchWithCurrentSupport(booking) then
            local due = (booking.remainingDelayMs or 0) <= 0
            local score = due and 1000000 or -(booking.remainingDelayMs or 0)
            if self:canReuseCurrentSupport(booking) then score = score + 500000 end
            local field = self:getFieldByIdOrIndex(booking.fieldIdOrIndex)
            local x, z = self:getSpawnPositionForField(field)
            if origin ~= nil and x ~= nil and z ~= nil then
                local dx, dz = x-origin.x, z-origin.z
                score = score - math.sqrt(dx*dx+dz*dz)
            end
            if score > bestScore then bestIndex, bestScore = index, score end
        end
    end
    return bestIndex
end

local originalBeginSupportReturnCountdown = ContractorHarvesting.beginSupportReturnCountdown
function ContractorHarvesting:beginSupportReturnCountdown(reason)
    local extension = self:findSupportExtensionBooking()
    if extension ~= nil then
        self.supportReturnState = nil
        self.hiredSupportEquipment.reservedForBookingId = extension.bookingId
        Logging.info("[ContractorHarvesting] Hired %s extended to booking #%s on farmland %s; collection and overrun charges suspended",
            tostring(self.hiredSupportEquipment.packageId), tostring(extension.bookingId), tostring(extension.fieldIdOrIndex))
        self:notifySupportReturn(string.format("Hired %s retained for booking #%s on field %s. No collection countdown or overrun charges while the extension is active.",
            tostring(self.hiredSupportEquipment.packageTitle or "support equipment"), tostring(extension.bookingId), tostring(extension.fieldName)))
        return
    end
    originalBeginSupportReturnCountdown(self, reason)
    if self.supportReturnState ~= nil then
        self.supportReturnState.remainingRealMs = self.SUPPORT_RETURN_MIN_REAL_MS
        self:notifySupportReturn("Collection and overrun charges cannot begin until at least 15 real minutes have elapsed.")
    end
end

function ContractorHarvesting:getUnloadLaneWidth(job)
    local header = job ~= nil and job.header or nil
    if header ~= nil and header.getAIMarkers ~= nil then
        local _, _, _, _, width = header:getAIMarkers()
        if type(width) == "number" and width > 2 then return math.min(18, width + 1.5) end
    end
    return 9
end

function ContractorHarvesting:getCombineFillRatio(vehicle)
    if vehicle == nil or vehicle.getFillUnitFillLevel == nil or vehicle.getFillUnitCapacity == nil then return 0 end
    local index = self:getCombineCropFillUnitIndex(vehicle)
    if index == nil then return 0 end
    local okLevel, level = pcall(vehicle.getFillUnitFillLevel, vehicle, index)
    local okCapacity, capacity = pcall(vehicle.getFillUnitCapacity, vehicle, index)
    if not okLevel or not okCapacity or type(level) ~= "number" or type(capacity) ~= "number" or capacity <= 0 or capacity == math.huge then return 0 end
    return math.max(0, math.min(1, level / capacity))
end

function ContractorHarvesting:requestPreventiveUnload(job)
    if job == nil or job.state ~= "RUNNING" or job.unloadAtHeadlandRequested or job.unloadManeuver or job.nativeHeadlandHold then return end
    local ratio = self:getCombineFillRatio(job.combine)
    local now = g_time or 0
    if now - (job.lastTankDiagnosticAt or -5000) >= 5000 then
        job.lastTankDiagnosticAt = now
        Logging.info("[ContractorHarvesting] Tank monitor: fillUnit=%s ratio=%.1f%% state=%s farmland=%s", tostring(self:getCombineCropFillUnitIndex(job.combine)),
            ratio*100, tostring(job.state), tostring(job.fieldIdOrIndex))
    end
    if ratio >= (self.PREVENTIVE_UNLOAD_FILL_RATIO or 0.65) then
        job.unloadAtHeadlandRequested = true
        Logging.info("[ContractorHarvesting] Preventive unload requested at %.1f%% tank fill on farmland %s; preparing controlled pull-out from current row", ratio*100, tostring(job.fieldIdOrIndex))
    end
end

function ContractorHarvesting:getHarvestableCropAt(job, x, z)
    local fruitDesc = job.fruitTypeIndex ~= nil and g_fruitTypeManager ~= nil and g_fruitTypeManager:getFruitTypeByIndex(job.fruitTypeIndex) or nil
    if fruitDesc == nil or FSDensityMapUtil == nil then return false end
    -- Use the same harvest-state filtered area query as GIANTS cutter test areas. The point lookup can
    -- identify harvested stubble as the original fruit type and caused visually clear lanes to score 15/15.
    if FSDensityMapUtil.getFruitArea ~= nil then
        local radius = 0.4
        local area, pixels = FSDensityMapUtil.getFruitArea(
            job.fruitTypeIndex,
            x-radius, z-radius,
            x+radius, z-radius,
            x-radius, z+radius,
            nil, false)
        return (type(area) == "number" and area > 0.05) or (type(pixels) == "number" and pixels > 0)
    end
    if FSDensityMapUtil.getFruitTypeIndexAtWorldPos == nil then return false end
    local fruitIndex, growthState = FSDensityMapUtil.getFruitTypeIndexAtWorldPos(x, z)
    return fruitIndex == job.fruitTypeIndex and growthState ~= nil
        and growthState >= fruitDesc.minHarvestingGrowthState and growthState <= fruitDesc.maxHarvestingGrowthState
end

function ContractorHarvesting:getCurrentPipeCropSamples(job)
    local vehicle = job ~= nil and job.combine or nil
    if vehicle == nil or vehicle.getCurrentDischargeNode == nil or vehicle.getAIDirectionNode == nil then return nil end
    local dischargeNode = vehicle:getCurrentDischargeNode()
    local directionNode = vehicle:getAIDirectionNode()
    if dischargeNode == nil or dischargeNode.node == nil or directionNode == nil then return nil end
    local pipeX, _, pipeZ = getWorldTranslation(dischargeNode.node)
    local fx, _, fz = localDirectionToWorld(directionNode, 0, 0, 1)
    local rx, _, rz = localDirectionToWorld(directionNode, 1, 0, 0)
    local fLength = math.max(0.001, math.sqrt(fx*fx+fz*fz)); fx,fz=fx/fLength,fz/fLength
    local rLength = math.max(0.001, math.sqrt(rx*rx+rz*rz)); rx,rz=rx/rLength,rz/rLength
    local cropPoints = 0
    for _, along in ipairs({-8, -4, 0, 4, 8}) do
        for _, across in ipairs({-2, 0, 2}) do
            if self:getHarvestableCropAt(job, pipeX+fx*along+rx*across, pipeZ+fz*along+rz*across) then
                cropPoints = cropPoints + 1
            end
        end
    end
    return cropPoints
end

function ContractorHarvesting:scoreUnloadPosition(job, cx, cz, fx, fz, rx, rz, pipeLateral, pipeForward)
    local bookedFarmlandId = job.field ~= nil and self:getFieldFarmlandId(job.field) or job.fieldIdOrIndex
    if g_farmlandManager ~= nil and g_farmlandManager.getFarmlandIdAtWorldPosition ~= nil then
        local farmlandId = g_farmlandManager:getFarmlandIdAtWorldPosition(cx, cz)
        if farmlandId == nil or tonumber(farmlandId) ~= tonumber(bookedFarmlandId) then return 100000, 99 end
    end
    local pipeX = cx + rx * pipeLateral + fx * pipeForward
    local pipeZ = cz + rz * pipeLateral + fz * pipeForward
    local cropPoints = 0
    -- The high-weight samples cover the outlet and the length of a trailer beside it.
    for _, along in ipairs({-8, -4, 0, 4, 8}) do
        for _, across in ipairs({-2, 0, 2}) do
            local px = pipeX + fx * along + rx * across
            local pz = pipeZ + fz * along + rz * across
            if self:getHarvestableCropAt(job, px, pz) then cropPoints = cropPoints + 1 end
        end
    end
    local bodyCrop = 0
    for _, along in ipairs({-4, 0, 4}) do
        for _, across in ipairs({-2, 0, 2}) do
            if self:getHarvestableCropAt(job, cx + fx*along + rx*across, cz + fz*along + rz*across) then bodyCrop = bodyCrop + 1 end
        end
    end
    return cropPoints * 1000 + bodyCrop * 50, cropPoints
end

function ContractorHarvesting:planUnloadReposition(job)
    local vehicle = job ~= nil and job.combine or nil
    if vehicle == nil or vehicle.getAIDirectionNode == nil then return false end
    local node = vehicle:getAIDirectionNode()
    if node == nil then return false end
    local ox, _, oz = getWorldTranslation(node)
    local fx, _, fz = localDirectionToWorld(node, 0, 0, 1)
    local rx, _, rz = localDirectionToWorld(node, 1, 0, 0)
    local fLength = math.max(0.001, math.sqrt(fx*fx+fz*fz)); fx,fz=fx/fLength,fz/fLength
    local rLength = math.max(0.001, math.sqrt(rx*rx+rz*rz)); rx,rz=rx/rLength,rz/rLength
    local pipeLateral, pipeForward = -self:getUnloadLaneWidth(job), 0
    if vehicle.getCurrentDischargeNode ~= nil then
        local dischargeNode = vehicle:getCurrentDischargeNode()
        if dischargeNode ~= nil and dischargeNode.node ~= nil then
            local px, _, pz = getWorldTranslation(dischargeNode.node)
            local dx, dz = px-ox, pz-oz
            pipeLateral, pipeForward = dx*rx+dz*rz, dx*fx+dz*fz
        end
    end
    -- Search a local grid of harvested ground. The ideal remains one cutter width away from the pipe
    -- and one and a half combine lengths behind, but field edges and irregular headlands can require
    -- a different clear cell.
    local workWidth = math.max(6, self:getUnloadLaneWidth(job) - 1.5)
    local vehicleLength = vehicle.size ~= nil and tonumber(vehicle.size.length) or nil
    vehicleLength = math.max(7, math.min(16, vehicleLength or 10))
    local preferredSide = pipeLateral >= 0 and -1 or 1
    local idealLateral=preferredSide*workWidth
    local idealForward=-vehicleLength*1.5
    local lateralSpacing=workWidth*0.5
    local forwardSpacing=vehicleLength*0.5
    local best
    local scanned,valid,clear=0,0,0
    for lateralStep=-6,6 do
        for forwardStep=-12,4 do
            local lateral=lateralStep*lateralSpacing
            local forward=forwardStep*forwardSpacing
            local cx,cz=ox+rx*lateral+fx*forward,oz+rz*lateral+fz*forward
            local score,pipeCrop=self:scoreUnloadPosition(job,cx,cz,fx,fz,rx,rz,pipeLateral,pipeForward)
            scanned=scanned+1
            local isLaneChange=lateral*preferredSide >= workWidth*0.75
            if score < 100000 and isLaneChange then
                valid=valid+1
                if pipeCrop == 0 then clear=clear+1 end
                local idealError=math.sqrt((lateral-idealLateral)^2+(forward-idealForward)^2)
                local travelDistance=math.sqrt(lateral*lateral+forward*forward)
                score=score+idealError*4+travelDistance*0.5
                if pipeCrop == 0 and (best == nil or score < best.score) then
                    best={x=cx,z=cz,score=score,pipeCrop=pipeCrop,lateral=lateral,forward=forward,widths=math.abs(lateral)/workWidth,
                        lengths=math.abs(forward)/vehicleLength,side=lateral >= 0 and 1 or -1}
                end
            end
        end
    end
    Logging.info("[ContractorHarvesting][UnloadTrace] grid scanned=%d validLaneChange=%d cropFree=%d lateralRange=%.1fm forwardRange=%.1f/%.1fm",
        scanned,valid,clear,6*lateralSpacing,-12*forwardSpacing,4*forwardSpacing)
    if best == nil or best.score >= 100000 or best.pipeCrop ~= 0 then
        Logging.warning("[ContractorHarvesting] No crop-free pipe corridor found in %d-cell harvested-ground grid",scanned)
        return false
    end
    -- Build a proper reverse S-course instead of asking GIANTS driveToPoint to chase three remote
    -- points. Two equal and opposite constant-radius arcs move the combine into the adjacent lane
    -- and return it to the original heading. Closely spaced points let the native steering helper
    -- follow the curve without ever having to recover a target that is behind the vehicle.
    local minRadius=tonumber(vehicle.maxTurningRadius) or 8
    if vehicle.getAITurningRadius ~= nil then
        local ok,radius=pcall(vehicle.getAITurningRadius,vehicle,minRadius)
        if ok and type(radius)=="number" and radius>0 then minRadius=radius end
    end
    minRadius=math.max(6,math.min(20,minRadius))
    local lateral=math.abs(best.lateral)
    local desiredBack=math.max(vehicleLength,best.forward<0 and -best.forward or vehicleLength*1.5)
    -- Radius that would make the two-arc S finish at the requested lateral/back offset.
    local fittedRadius=(lateral*lateral+desiredBack*desiredBack)/(4*lateral)
    local turnRadius=math.max(minRadius,fittedRadius)
    local turnAngle=math.acos(math.max(-1,math.min(1,1-lateral/(2*turnRadius))))
    local arcBack=2*turnRadius*math.sin(turnAngle)
    local straightBack=math.max(0,desiredBack-arcBack)
    local spacing=1.5
    local localX,localZ,heading=0,0,0
    local waypoints={}
    local function addLocalPoint(distance,curvature)
        local steps=math.max(1,math.ceil(math.abs(distance)/spacing))
        local ds=distance/steps
        for _=1,steps do
            local nextHeading=heading+curvature*ds
            local middleHeading=(heading+nextHeading)*0.5
            localX=localX+math.sin(middleHeading)*ds
            localZ=localZ+math.cos(middleHeading)*ds
            heading=nextHeading
            table.insert(waypoints,{x=ox+rx*localX+fx*localZ,z=oz+rz*localX+fz*localZ})
        end
    end
    if straightBack>0.1 then addLocalPoint(-straightBack,0) end
    local side=best.lateral>=0 and 1 or -1
    addLocalPoint(-turnRadius*turnAngle,side/turnRadius)
    addLocalPoint(-turnRadius*turnAngle,-side/turnRadius)
    job.unloadManeuver.phase="COURSE"
    job.unloadManeuver.originX,job.unloadManeuver.originZ=ox,oz
    job.unloadManeuver.waypoints=waypoints
    job.unloadManeuver.waypointIndex=1
    job.unloadManeuver.parkX,job.unloadManeuver.parkZ=waypoints[#waypoints].x,waypoints[#waypoints].z
    job.unloadManeuver.originalForwardX,job.unloadManeuver.originalForwardZ=fx,fz
    job.unloadManeuver.originalRightX,job.unloadManeuver.originalRightZ=rx,rz
    Logging.info(("[ContractorHarvesting] Reverse S-course unload target: right=%.2f widths (%.1fm) behind=%.2f lengths (%.1fm) combineLength=%.1fm "
        .. "outletOffset=%.1f/%.1fm pipeCropSamples=%d score=%.1f farmland=%s"), best.widths,best.lateral,best.lengths,-best.forward,vehicleLength,
        pipeLateral,pipeForward,best.pipeCrop,best.score,tostring(job.fieldIdOrIndex))
    Logging.info("[ContractorHarvesting][UnloadTrace] S-course origin=(%.1f,%.1f) park=(%.1f,%.1f) radius=%.1fm angle=%.1fdeg straight=%.1fm arcBack=%.1fm waypoints=%d",
        ox,oz,job.unloadManeuver.parkX,job.unloadManeuver.parkZ,turnRadius,math.deg(turnAngle),straightBack,arcBack,#waypoints)
    return true
end

function ContractorHarvesting:logUnloadManeuverDiagnostic(job, x, z, tx, tz, forwards, commandSpeed, distance)
    local move = job ~= nil and job.unloadManeuver or nil
    local vehicle = job ~= nil and job.combine or nil
    if move == nil or vehicle == nil then return end
    local now = g_time or 0
    if now - (move.lastTraceAt or -2000) < 2000 then return end
    move.lastTraceAt = now
    local node = vehicle.getAIDirectionNode ~= nil and vehicle:getAIDirectionNode() or nil
    local heading, bearing, headingError = 0, 0, 0
    if node ~= nil then
        local fx, _, fz = localDirectionToWorld(node,0,0,1)
        local getDirectionAngle = MathUtil ~= nil and MathUtil.getYRotationFromDirection or math.atan2
        heading = math.deg(getDirectionAngle(fx,fz))
        bearing = math.deg(getDirectionAngle(tx-x,tz-z))
        headingError = (bearing-heading+540)%360-180
    end
    local pipeX,pipeZ,pipeState = nil,nil,vehicle.spec_pipe ~= nil and vehicle.spec_pipe.currentState or nil
    if vehicle.getCurrentDischargeNode ~= nil then
        local dischargeNode=vehicle:getCurrentDischargeNode()
        if dischargeNode ~= nil and dischargeNode.node ~= nil then pipeX,_,pipeZ=getWorldTranslation(dischargeNode.node) end
    end
    local combineFarmland,pipeFarmland=nil,nil
    if g_farmlandManager ~= nil and g_farmlandManager.getFarmlandIdAtWorldPosition ~= nil then
        combineFarmland=g_farmlandManager:getFarmlandIdAtWorldPosition(x,z)
        if pipeX ~= nil then pipeFarmland=g_farmlandManager:getFarmlandIdAtWorldPosition(pipeX,pipeZ) end
    end
    local actualSpeed = type(vehicle.lastSpeedReal)=="number" and vehicle.lastSpeedReal*3600 or -1
    local turning = vehicle.getAIFieldWorkerIsTurning ~= nil and vehicle:getAIFieldWorkerIsTurning() or false
    Logging.info(("[ContractorHarvesting][UnloadTrace] phase=%s elapsed=%.1fs pos=(%.1f,%.1f) heading=%.1f target=(%.1f,%.1f) bearing=%.1f error=%.1f "
        .. "distance=%.1f forwards=%s cmd=%.1fkm/h actual=%.1fkm/h pipe=(%s,%s) pipeState=%s crop=%s farmland=%s/%s turning=%s"), tostring(move.phase),
        (now-(move.startedAt or now))/1000,x,z,heading,tx,tz,bearing,headingError,distance,tostring(forwards),commandSpeed,actualSpeed,
        pipeX ~= nil and string.format("%.1f",pipeX) or "nil",pipeZ ~= nil and string.format("%.1f",pipeZ) or "nil",tostring(pipeState),
        tostring(self:getCurrentPipeCropSamples(job)),tostring(combineFarmland),tostring(pipeFarmland),tostring(turning))
end

function ContractorHarvesting:startUnloadReposition(job)
    local vehicle = job ~= nil and job.combine or nil
    if vehicle == nil or vehicle.getAIDirectionNode == nil then return false end
    local node = vehicle:getAIDirectionNode()
    if node == nil then return false end
    job.unloadManeuver = {
        phase="PREPARE", startedAt=g_time or 0, prepareUntil=(g_time or 0)+2500
    }
    if vehicle.aiImplementEndLine ~= nil then vehicle:aiImplementEndLine() end
    for _, implement in ipairs(vehicle.getAttachedAIImplements ~= nil and vehicle:getAttachedAIImplements() or {}) do
        if implement.object ~= nil and implement.object.aiImplementEndLine ~= nil then implement.object:aiImplementEndLine() end
    end
    Logging.info("[ContractorHarvesting] Opening pipe before searching for a crop-free unloading position on farmland %s", tostring(job.fieldIdOrIndex))
    return true
end

function ContractorHarvesting:restoreUnloadSteering(job, move)
    local vehicle=job ~= nil and job.combine or nil
    local aiSpec=vehicle ~= nil and vehicle.spec_aiJobVehicle or nil
    if aiSpec ~= nil and move ~= nil and move.originalAISteeringSpeed ~= nil then
        aiSpec.aiSteeringSpeed=move.originalAISteeringSpeed
        move.originalAISteeringSpeed=nil
    end
end

function ContractorHarvesting:getUnloadManeuverDriveData(job, x, z)
    local move = job ~= nil and job.unloadManeuver or nil
    if move == nil then return nil end
    if move.phase == "PREPARE" then
        if (g_time or 0) < move.prepareUntil then return 0,1,true,0,math.huge end
        if not self:planUnloadReposition(job) then
            self:restoreUnloadSteering(job,move)
            job.unloadManeuver=nil; job.nativeHeadlandHold=true
            job.unloadResumeNeedsRestart=true
            Logging.warning("[ContractorHarvesting] No valid pipe-safe unload target found; holding current position")
            return 0,1,true,0,math.huge
        end
        move=job.unloadManeuver
    end
    if (g_time or 0) - move.startedAt > 90000 then
        self:restoreUnloadSteering(job,move)
        job.unloadManeuver = nil; job.nativeHeadlandHold = true
        job.unloadResumeNeedsRestart = true
        Logging.warning("[ContractorHarvesting] Unload manoeuvre timed out; holding current safe position")
        return 0, 1, true, 0, math.huge
    end
    local waypoints=move.waypoints or {}
    local index=move.waypointIndex or 1
    while index<=#waypoints do
        local waypoint=waypoints[index]
        local dx,dz=x-waypoint.x,z-waypoint.z
        local distance=math.sqrt(dx*dx+dz*dz)
        local previous=index>1 and waypoints[index-1] or {x=move.originX or x,z=move.originZ or z}
        local segmentX,segmentZ=waypoint.x-previous.x,waypoint.z-previous.z
        local segmentLength=math.max(0.001,math.sqrt(segmentX*segmentX+segmentZ*segmentZ))
        local passed=((x-waypoint.x)*segmentX+(z-waypoint.z)*segmentZ)/segmentLength>0.35
        if distance<=1.0 or passed then
            index=index+1
            move.waypointIndex=index
        else
            self:logUnloadManeuverDiagnostic(job,x,z,waypoint.x,waypoint.z,false,4,distance)
            return waypoint.x,waypoint.z,false,4,distance
        end
    end
    local finalCrop=self:getCurrentPipeCropSamples(job)
    self:restoreUnloadSteering(job,move)
    job.unloadManeuver=nil
    job.nativeHeadlandHold=true
    Logging.info("[ContractorHarvesting] Reverse S-course complete at harvested lane; finalPipeCropSamples=%s",tostring(finalCrop))
    return 0,1,true,0,math.huge
end
