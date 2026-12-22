-- Fertilising uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='FERTILISING'}
-- Stage encoded in the stable package ID survives the existing public codecs.
for stage=1,7 do
    local id='fertilising_'..stage
    root.HARVESTER_PACKAGES[id]={id=id,title='John Deere 7R + Amazone ZA-TS 3200 (42 m)',serviceType='fertilising',targetSprayLevel=stage,
        combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/amazone/zats3200/zats3200.xml',calloutFee=600,ratePerHa=250}
end
function root:isFertilising(record)
    local p=record~=nil and self:getHarvesterPackage(record.harvesterPackageId) or nil
    return p~=nil and p.serviceType=='fertilising'
end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isFertilising(record) then return Service end
    return getService(self,record)
end
function root:canFertiliseField(field,record)
    if field==nil or field.getFieldState==nil or FertilizeMission==nil or g_currentMission==nil
        or g_currentMission.fieldGroundSystem==nil then return false,'Fertilising field data is unavailable.' end
    if not FertilizeMission.isAvailableForField(field,nil) then
        return false,'This field is not ready for fertilising. It needs an eligible growing crop, an available fertiliser stage and no recent application. Winter spreading is unavailable.'
    end
    local state=field:getFieldState()
    local target=state.sprayLevel~=nil and state.sprayLevel+1 or nil
    if target==nil or target<1 or target>7 or target~=math.floor(target) then return false,'This field uses an unsupported fertiliser stage.' end
    if record~=nil then
        local package=self:getHarvesterPackage(record.harvesterPackageId)
        if package.targetSprayLevel~=target then
            return false,'The field fertiliser stage has changed since booking. Cancel and rebook for its current stage.'
        end
    end
    return true
end
function Service.book(self,quote)
    local ok,reason=self:canFertiliseField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex),quote)
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canFertiliseField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex),booking)
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Read native fertiliser density; never write field completion or stage values.
function root:getFertilisingCompletion(job)
    if job.fertilisingModifier==nil then
        if job.field==nil or job.field.getDensityMapPolygon==nil or g_currentMission==nil
            or g_currentMission.fieldGroundSystem==nil or DensityMapModifier==nil then return nil end
        local target=self:getHarvesterPackage(job.harvesterPackageId).targetSprayLevel
        local id,first,count=g_currentMission.fieldGroundSystem:getDensityMapData(FieldDensityMap.SPRAY_LEVEL)
        local modifier=DensityMapModifier.new(id,first,count,g_terrainNode)
        local filter=DensityMapFilter.new(modifier)
        filter:setValueCompareParams(DensityValueCompareType.GREATER,target-1)
        job.field:getDensityMapPolygon():applyToModifier(modifier)
        job.fertilisingModifier=modifier;job.fertilisingFilter=filter
    end
    local _,done,total=job.fertilisingModifier:executeGet(job.fertilisingFilter)
    if total==nil or total<=0 then return nil end
    local ratio=math.max(0,math.min(1,done/total))
    job.fertilisingCompletion=ratio
    -- Reuse the existing persisted progress baseline/observation fields by service.
    if job.initialHarvestCompletion==nil or job.initialHarvestCompletion<0 then job.initialHarvestCompletion=ratio end
    if ratio>job.initialHarvestCompletion+0.001 then job.harvestObserved=true end
    return ratio
end
function root:prepareFertilising(job)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return false,'Fertilising equipment is missing.' end
    local attached,reason=self:attachFertilisingSpreader(job)
    if not attached then return false,reason end
    local configured,why=self:configureFertilisingSpreader(job)
    if not configured then return false,why end
    -- Let native fieldwork own lowering and work-area activation.
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startFertilisingAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:prepareFertilising(job)
    if not ok then return false,reason end
    if job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then return false,'Fertiliser spreader is still unfolding. Wait for it to finish, then retry.' end
    local completion=self:getFertilisingCompletion(job)
    if completion==nil then return false,'Unable to read fertilised field coverage. Equipment retained.' end
    self:stopContractorAIJob(job)
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastFertilisingCheck=g_time or 0 end
    return ok,reason
end
function root:finishFertilising(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Fertilising complete on %s. Equipment collected. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:prepareFertilising(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        if job.header~=nil and job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Fertiliser spreader could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startFertilisingAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        local supplied,why=self:topUpFertilisingMaterial(job)
        if not supplied then self:pauseContractorJob(job,why);return end
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active or now-(job.lastFertilisingCheck or 0)>=10000 then
            job.lastFertilisingCheck=now
            local completion=self:getFertilisingCompletion(job)
            if not active then
                if completion~=nil and completion>=0.98 and job.harvestObserved then self:finishFertilising(job)
                else self:pauseContractorJob(job,job.lastAIStopReason or 'Fertilising stopped before field completion was verified. Check the field and equipment, then retry.') end
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isFertilising(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Fertilising spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='fertilising field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    local tool=self:getOffsetSpawn(base,-12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isFertilising(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startFertilisingAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isFertilising(job) then return self:getFertilisingCompletion(job)~=nil end
    return initialise(self,job)
end
function root:showFertilisingStep()
    local s=self.contractorUiSelection
    if s==nil then return end
    local field=self:getFieldByIdOrIndex(s.fieldId)
    local ok,reason=self:canFertiliseField(field)
    if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
    s.harvesterPackageId='fertilising_'..tostring(field:getFieldState().sprayLevel+1)
    s.strawMode='chop';s.workSpeedId='standardSpeed';s.supportPackageId='none'
    self:showContractorUiStartStep()
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isFertilising(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isFertilising(q) then
        local ok,why=self:canFertiliseField(self:getFieldByIdOrIndex(q.fieldIdOrIndex),q)
        if not ok then return nil,why end
        if self:getFertilisingMaterialPrice()==nil then return nil,'Fertiliser price is unavailable; please retry later.' end
        q.strawMode='chop';q.strawCharge=0;q.supportPackageId='none';q.supportPackage=self:getSupportEquipmentPackage('none');q.supportCharge=0
        q.workSpeedId='standard';q.workSpeedOption=self.WORK_SPEED_OPTIONS.standard;q.workSpeedKmh=10;q.workSpeedPremium=0
        q.startPremium=q.baseHarvesting*((q.startOption.premiumMultiplier or 1)-1)
        q.price=q.baseHarvesting+q.startPremium
    end
    return q,reason
end
local quoteText=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    if not self:isFertilising(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Fertilising - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isFertilising(job) then return info(self,job) end
    return string.format('Fertilising - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nSolid fertiliser charged as used; one application per booking.\nFuel / DEF so far: %s\n%s',
        tostring(job.fieldName),tostring(job.state),
        job.fertilisingCompletion~=nil and string.format('Fertilised: %.0f%%',job.fertilisingCompletion*100) or 'Coverage awaiting first reading',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isFertilising(row.record) then
            text=text:gsub('Harvesting','Fertilising'):gsub('Progress pending','Fertilising coverage pending')
            if row.record.fertilisingCompletion~=nil then text=text:gsub('Fertilising coverage pending',string.format('Fertilised: %.0f%%%%',row.record.fertilisingCompletion*100)) end
            text='Fertilising | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isFertilising(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Fertilising | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Fertilising'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            if r.fertilisingCompletion~=nil then text=text:gsub('Coverage awaiting first reading',string.format('Fertilised: %.0f%%%%',r.fertilisingCompletion*100)) end
            self.detailText:setText(text)
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isFertilising(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Fertilising - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nFertilising shares the two crew slots with the other fieldwork services.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isFertilising(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End fertilising on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and fertiliser spreader will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End fertilising')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local fertilising=self:isFertilising(self.activeJob)
        local text=original(self,...)
        if fertilising and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and fertiliser spreader'):gsub('contractor harvester',
            'tractor and fertiliser spreader') end
        return text
    end
end

-- Match hitch types explicitly: GIANTS compatibility tests restrictions only.
function root:attachFertilisingSpreader(job)
    local tractor,tool=job.combine,job.header
    local spec=tractor.spec_attacherJoints
    if spec==nil or tool.getInputAttacherJoints==nil or AttacherJoints==nil then return false,'Fertiliser spreader attachment data is unavailable.' end
    local inputs=tool:getInputAttacherJoints()
    local function valid(joint,input)
        return joint~=nil and input~=nil and joint.jointType==AttacherJoints.JOINTTYPE_IMPLEMENT
            and joint.jointType==input.jointType and joint.attacherJointDirection==-1
    end
    for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            if valid(spec.attacherJoints[impl.jointDescIndex],inputs[impl.inputJointDescIndex]) then return true end
            return false,'Fertiliser spreader is attached to an incompatible hitch. Equipment retained.'
        end
    end
    for j,joint in ipairs(spec.attacherJoints) do
        for i,input in ipairs(inputs) do
            if valid(joint,input) and tractor:getImplementByJointDescIndex(j)==nil
                and AttacherJoints.getAttacherJointCompatibility(tractor,joint,tool,input) then
                self:prepareManualAttachForScriptedAttach(tool)
                tractor:attachImplement(tool,i,j,true,nil,false,true,true)
                self:connectManualAttachSystems(tractor,tool,j,i)
                for _,impl in ipairs(tractor:getAttachedImplements() or {}) do if impl.object==tool and impl.jointDescIndex==j then return true end end
                return false,'Fertiliser spreader attachment was not confirmed.'
            end
        end
    end
    return false,'No compatible rear hitch is available for the fertiliser spreader.'
end
function root:getFertilisingMaterialPrice()
    local mission=g_currentMission
    if mission==nil or mission.economyManager==nil or FillType==nil then return nil end
    local price=mission.economyManager:getCostPerLiter(FillType.FERTILIZER)
    return type(price)=='number' and price==price and price>=0 and price<math.huge and price or nil
end
function root:topUpFertilisingMaterial(job)
    if self:getFertilisingMaterialPrice()==nil then return false,'Fertiliser price is unavailable. Equipment retained.' end
    local tool=job.header;local spec=tool~=nil and tool.spec_sprayer or nil
    if spec==nil or tool.addFillUnitFillLevel==nil then return false,'Fertiliser spreader fill data is unavailable.' end
    local unit=spec.fillUnitIndex
    if not tool:getFillUnitAllowsFillType(unit,FillType.FERTILIZER) then return false,'Selected fill unit cannot accept solid fertiliser.' end
    local capacity,level=tool:getFillUnitCapacity(unit),tool:getFillUnitFillLevel(unit)
    if level>0 and tool:getFillUnitFillType(unit)~=FillType.FERTILIZER then return false,'Spreader contains the wrong material. Equipment retained.' end
    if capacity==nil or capacity<=0 then return false,'Fertiliser spreader has no usable fertiliser capacity.' end
    if level<capacity*0.25 then
        tool:addFillUnitFillLevel(job.farmId,unit,capacity-level,FillType.FERTILIZER,ToolType.UNDEFINED)
        if tool:getFillUnitFillLevel(unit)<=level then return false,'Fertiliser supply could not be replenished. Equipment retained.' end
    end
    return true
end
function root:configureFertilisingSpreader(job)
    local tool=job.header;local spec=tool~=nil and tool.spec_sprayer or nil
    if spec==nil or tool.addFillUnitFillLevel==nil then return false,'Fertiliser spreader data is unavailable.' end
    if self:getFertilisingMaterialPrice()==nil then return false,'Fertiliser price is unavailable. Equipment retained.' end
    if tool.chFertilisingBillingJob~=job then
        local original=tool.chFertilisingOriginalFill or tool.addFillUnitFillLevel
        tool.chFertilisingOriginalFill=original;tool.chFertilisingBillingJob=job
        local owner=self
        tool.addFillUnitFillLevel=function(vehicle,farmId,unit,delta,fillType,...)
            local bill=owner.activeJob==job and job.state=='RUNNING' and unit==spec.fillUnitIndex
                and delta<0 and fillType==FillType.FERTILIZER and vehicle:getIsAIActive()
            local before=bill and vehicle:getFillUnitFillLevel(unit) or 0
            local result=original(vehicle,farmId,unit,delta,fillType,...)
            if bill then
                local used=math.max(0,before-vehicle:getFillUnitFillLevel(unit))
                -- Native auto-buy clears sprayVehicle and bills itself. Bill actual tank consumption
                -- immediately, so reload never re-bills paid fertiliser or free top-ups.
                local cost=used*(owner:getFertilisingMaterialPrice() or 0)
                if cost>0 then g_currentMission:addMoney(-cost,job.farmId,MoneyType.PURCHASE_FERTILIZER,true,true) end
            end
            return result
        end
    end
    return self:topUpFertilisingMaterial(job)
end
local fertilisingQuote=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    local text=fertilisingQuote(self,q)
    if not self:isFertilising(q) then return text end
    local rate=self:getFertilisingMaterialPrice()
    local spray=g_sprayTypeManager~=nil and g_sprayTypeManager:getSprayTypeByFillTypeIndex(FillType.FERTILIZER) or nil
    local multiplier=g_currentMission.missionInfo.helperBuyFertilizer and 1.5 or 1
    -- Native usage: litres/second * speed(km/h) * width. Area/hectare cancels
    -- speed and width at working speed; overlap/turns can increase actual use.
    local estimate=rate~=nil and spray~=nil and self:formatMoney(rate*spray.litersPerSecond*36000*(q.areaHa or 0)*multiplier) or 'unavailable'
    return text:gsub('TOTAL:', 'SERVICE TOTAL:'):gsub('Confirm booking%?',function()
        return 'Estimated fertiliser cost: '..estimate..(' (additional)\nSolid fertiliser charged as used at game prices. Helper auto-buy includes the game surcharge when enabled. Actual '
            .. 'use varies with overlap and turns.\nOne application; fuel / DEF also additional.\n\nConfirm booking?')
    end)
end
local pendingFertilising=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(record,cancel)
    local text=pendingFertilising(self,record,cancel)
    if self:isFertilising(record) then text=text..'\nSolid fertiliser charged as used; one application per booking.' end
    return text
end
