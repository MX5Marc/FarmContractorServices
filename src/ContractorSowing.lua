-- Sowing uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='SOWING'}
local cropNames={'WHEAT','BARLEY','OAT','CANOLA','SOYBEAN','SORGHUM','GRASS','OILSEEDRADISH'}
for _,crop in ipairs(cropNames) do
    local id='sowing_'..crop:lower()
    root.HARVESTER_PACKAGES[id]={id=id,title='Sowing '..crop..' - John Deere 7R + Lemken Solitair 12 m',serviceType='sowing',cropName=crop,
        combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/lemken/solitair12/solitair12.xml',calloutFee=900,ratePerHa=500}
end
function root:isSowing(record)
    local p=record~=nil and self:getHarvesterPackage(record.harvesterPackageId) or nil
    return p~=nil and p.serviceType=='sowing'
end
function root:getSowingFruit(record)
    local p=self:getHarvesterPackage(record.harvesterPackageId)
    return p~=nil and g_fruitTypeManager~=nil and g_fruitTypeManager:getFruitTypeByName(p.cropName) or nil
end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isSowing(record) then return Service end
    return getService(self,record)
end
function root:canSowField(field,record)
    if field==nil or field.getFieldState==nil or SowMission==nil then return false,'Sowing field data is unavailable.' end
    -- Native bare-field check; selected crop replaces the NPC's planned crop.
    if not SowMission.isAvailableForField(field,{}) then return false,'Sowing requires prepared ground without a standing crop. Cultivate or plough the field first.' end
    local state=field:getFieldState()
    if field.grassMissionOnly or FieldGroundType==nil or (state.groundType~=FieldGroundType.CULTIVATED
        and state.groundType~=FieldGroundType.PLOWED and state.groundType~=FieldGroundType.STUBBLE_TILLAGE
        and state.groundType~=FieldGroundType.SEEDBED and state.groundType~=FieldGroundType.ROLLED_SEEDBED
        and state.groundType~=FieldGroundType.RIDGE) then
        return false,'This seed drill requires cultivated or ploughed ground.'
    end
    local fruit=record~=nil and self:getSowingFruit(record) or nil
    if fruit==nil or fruit.allowsSeeding==false then return false,'This crop is not available for sowing.' end
    local supported=false
    for _,id in ipairs(g_fruitTypeManager:getFruitTypeIndicesByCategoryNames('sowingMachine') or {}) do if id==fruit.index then supported=true end end
    if not supported then return false,'This crop is not supported by the seed drill.' end
    local mission=g_currentMission
    if mission==nil or mission.missionInfo==nil or mission.environment==nil or fruit.getIsPlantableInPeriod==nil
        or not fruit:getIsPlantableInPeriod(mission.missionInfo.growthMode,mission.environment.currentPeriod) then
        return false,'This crop cannot be sown in the current planting season.'
    end
    return true
end
function Service.book(self,quote)
    local ok,reason=self:canSowField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex),quote)
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canSowField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex),booking)
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Read the selected crop layer; include germination after save/reload, not just initial state 1.
function root:getSowingCompletion(job)
    if job.sowingModifier==nil then
        if job.field==nil or job.field.getDensityMapPolygon==nil or g_currentMission==nil
            or g_currentMission.fieldGroundSystem==nil or DensityMapModifier==nil then return nil end
        local fruit=self:getSowingFruit(job)
        if fruit==nil or fruit.terrainDataPlaneId==nil then return nil end
        local modifier=DensityMapModifier.new(fruit.terrainDataPlaneId,fruit.startStateChannel,fruit.numStateChannels,g_terrainNode)
        local filter=DensityMapFilter.new(modifier)
        filter:setValueCompareParams(DensityValueCompareType.GREATER,0)
        job.field:getDensityMapPolygon():applyToModifier(modifier)
        job.sowingModifier=modifier;job.sowingFilter=filter
    end
    local _,done,total=job.sowingModifier:executeGet(job.sowingFilter)
    if total==nil or total<=0 then return nil end
    local ratio=math.max(0,math.min(1,done/total))
    job.sowingCompletion=ratio
    -- Reuse the existing persisted progress baseline/observation fields by service.
    if job.initialHarvestCompletion==nil or job.initialHarvestCompletion<0 then job.initialHarvestCompletion=ratio end
    if ratio>job.initialHarvestCompletion+0.001 then job.harvestObserved=true end
    return ratio
end
function root:prepareSowing(job)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return false,'Sowing equipment is missing.' end
    local attached,reason=self:attachSowingDrill(job)
    if not attached then return false,reason end
    local configured,why=self:configureSowingDrill(job)
    if not configured then return false,why end
    -- Let native fieldwork own lowering and work-area activation.
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startSowingAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:prepareSowing(job)
    if not ok then return false,reason end
    if job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then return false,'Seed drill is still unfolding. Wait for it to finish, then retry.' end
    local completion=self:getSowingCompletion(job)
    if completion==nil then return false,'Unable to read sown field coverage. Equipment retained.' end
    self:stopContractorAIJob(job)
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastSowingCheck=g_time or 0 end
    return ok,reason
end
function root:finishSowing(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Sowing complete on %s. Equipment collected. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:prepareSowing(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        if job.header~=nil and job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Seed drill could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startSowingAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        local supplied,why=self:topUpSowingSeeds(job)
        if not supplied then self:pauseContractorJob(job,why);return end
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active or now-(job.lastSowingCheck or 0)>=10000 then
            job.lastSowingCheck=now
            local completion=self:getSowingCompletion(job)
            if not active then
                if completion~=nil and completion>=0.98 and job.harvestObserved then self:finishSowing(job)
                else self:pauseContractorJob(job,job.lastAIStopReason or 'Sowing stopped before field completion was verified. Check the field and equipment, then retry.') end
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isSowing(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Sowing spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='sowing field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    local tool=self:getOffsetSpawn(base,-12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isSowing(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startSowingAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isSowing(job) then return self:getSowingCompletion(job)~=nil end
    return initialise(self,job)
end
function root:showSowingCropStep()
    local s=self.contractorUiSelection
    if s==nil then return end
    local ids,labels={},{}
    for _,name in ipairs(cropNames) do
        local id='sowing_'..name:lower();local record={harvesterPackageId=id}
        if self:canSowField(self:getFieldByIdOrIndex(s.fieldId),record) then
            local fruit=self:getSowingFruit(record)
            ids[#ids+1]=id;labels[#labels+1]=fruit.fillType~=nil and fruit.fillType.title or name
        end
    end
    if #ids==0 then self:showContractorUiMessage('No supported crops can be sown here now. Prepare the field and check the planting calendar.');self.contractorUiSelection=nil;return end
    OptionDialog.show(function(index)
        if self.contractorUiSelection~=s then return end
        local id=index~=nil and ids[index] or nil
        if id==nil then self.contractorUiSelection=nil;return end
        s.harvesterPackageId=id;s.strawMode='chop';s.workSpeedId='standardSpeed';s.supportPackageId='none'
        self:showContractorUiStartStep()
    end,'John Deere 7R + Lemken Solitair 12 m. Seed-only sowing on prepared ground. Seed cost is shown separately in the quote; fertiliser is not applied.','Choose crop',labels)
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isSowing(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isSowing(q) then
        local ok,why=self:canSowField(self:getFieldByIdOrIndex(q.fieldIdOrIndex),q)
        if not ok then return nil,why end
        if self:getSowingSeedPrice()==nil then return nil,'Seed price is unavailable; please retry later.' end
        q.strawMode='chop';q.strawCharge=0;q.supportPackageId='none';q.supportPackage=self:getSupportEquipmentPackage('none');q.supportCharge=0
        q.workSpeedId='standard';q.workSpeedOption=self.WORK_SPEED_OPTIONS.standard;q.workSpeedKmh=10;q.workSpeedPremium=0
        q.startPremium=q.baseHarvesting*((q.startOption.premiumMultiplier or 1)-1)
        q.price=q.baseHarvesting+q.startPremium
    end
    return q,reason
end
local quoteText=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    if not self:isSowing(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Sowing - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isSowing(job) then return info(self,job) end
    return string.format('Sowing - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nSeeds charged as used; fertiliser not applied.\nFuel / DEF so far: %s\n%s',
        tostring(job.fieldName),tostring(job.state),
        job.sowingCompletion~=nil and string.format('Sown: %.0f%%',job.sowingCompletion*100) or 'Coverage awaiting first reading',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isSowing(row.record) then
            text=text:gsub('Harvesting','Sowing'):gsub('Progress pending','Sowing coverage pending')
            if row.record.sowingCompletion~=nil then text=text:gsub('Sowing coverage pending',string.format('Sown: %.0f%%%%',row.record.sowingCompletion*100)) end
            text='Sowing | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isSowing(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Sowing | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Sowing'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            if r.sowingCompletion~=nil then text=text:gsub('Coverage awaiting first reading',string.format('Sown: %.0f%%%%',r.sowingCompletion*100)) end
            self.detailText:setText(text)
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isSowing(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Sowing - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nSowing can share the two crew slots with harvesting, cultivation or ploughing.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isSowing(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End sowing on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and seed drill will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End sowing')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local sowing=self:isSowing(self.activeJob)
        local text=original(self,...)
        if sowing and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and seed drill'):gsub('contractor harvester','tractor and seed drill') end
        return text
    end
end

-- Match hitch types explicitly: GIANTS compatibility tests restrictions only.
function root:attachSowingDrill(job)
    local tractor,tool=job.combine,job.header
    local spec=tractor.spec_attacherJoints
    if spec==nil or tool.getInputAttacherJoints==nil or AttacherJoints==nil then return false,'Seed drill attachment data is unavailable.' end
    local inputs=tool:getInputAttacherJoints()
    local function valid(joint,input)
        return joint~=nil and input~=nil and joint.jointType==input.jointType and joint.attacherJointDirection==-1
    end
    for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            if valid(spec.attacherJoints[impl.jointDescIndex],inputs[impl.inputJointDescIndex]) then return true end
            return false,'Seed drill is attached to an incompatible hitch. Equipment retained.'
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
                return false,'Seed drill attachment was not confirmed.'
            end
        end
    end
    return false,'No compatible rear hitch is available for the seed drill.'
end
function root:getSowingSeedPrice()
    local mission=g_currentMission
    if mission==nil or mission.economyManager==nil or FillType==nil then return nil end
    local price=mission.economyManager:getCostPerLiter(FillType.SEEDS)
    return type(price)=='number' and price==price and price>=0 and price<math.huge and price or nil
end
function root:topUpSowingSeeds(job)
    if self:getSowingSeedPrice()==nil then return false,'Seed price is unavailable. Equipment retained.' end
    local tool=job.header;local spec=tool~=nil and tool.spec_sowingMachine or nil
    if spec==nil or tool.addFillUnitFillLevel==nil then return false,'Seed drill fill data is unavailable.' end
    local unit=spec.fillUnitIndex
    if not tool:getFillUnitAllowsFillType(unit,FillType.SEEDS) then return false,'Selected fill unit cannot accept seeds.' end
    local capacity,level=tool:getFillUnitCapacity(unit),tool:getFillUnitFillLevel(unit)
    if capacity==nil or capacity<=0 then return false,'Seed drill has no usable seed capacity.' end
    if level<capacity*0.25 then
        tool:addFillUnitFillLevel(job.farmId,unit,capacity-level,FillType.SEEDS,ToolType.UNDEFINED)
        if tool:getFillUnitFillLevel(unit)<=level then return false,'Seed supply could not be replenished. Equipment retained.' end
    end
    return true
end
function root:configureSowingDrill(job)
    local tool=job.header;local spec=tool~=nil and tool.spec_sowingMachine or nil
    local fruit=self:getSowingFruit(job)
    if spec==nil or fruit==nil or tool.setSeedFruitType==nil then return false,'Sowing crop or drill data is unavailable.' end
    local supported=false
    for _,id in ipairs(spec.seeds or {}) do if id==fruit.index then supported=true end end
    if not supported then return false,'The delivered drill does not support the booked crop. Equipment retained.' end
    if self:getSowingSeedPrice()==nil then return false,'Seed price is unavailable. Equipment retained.' end
    tool:setSeedFruitType(fruit.index,true)
    if spec.seeds[spec.currentSeed]~=fruit.index then return false,'The drill could not select the booked crop.' end
    if tool.setIsSeedChangeAllowed~=nil then tool:setIsSeedChangeAllowed(false) end
    if tool.chSowingBillingJob~=job then
        local original=tool.chSowingOriginalFill or tool.addFillUnitFillLevel
        tool.chSowingOriginalFill=original;tool.chSowingBillingJob=job
        local owner=self
        tool.addFillUnitFillLevel=function(vehicle,farmId,unit,delta,fillType,...)
            local bill=owner.activeJob==job and job.state=='RUNNING' and unit==spec.fillUnitIndex
                and delta<0 and fillType==FillType.SEEDS and vehicle:getIsAIActive()
                and not g_currentMission.missionInfo.helperBuySeeds
            local before=bill and vehicle:getFillUnitFillLevel(unit) or 0
            local result=original(vehicle,farmId,unit,delta,fillType,...)
            if bill then
                local used=math.max(0,before-vehicle:getFillUnitFillLevel(unit))
                -- Native auto-buy bills itself. With it off, bill actual seed consumption
                -- immediately, so reload never re-bills paid seed or free top-ups.
                local cost=used*(owner:getSowingSeedPrice() or 0)
                if cost>0 then g_currentMission:addMoney(-cost,job.farmId,MoneyType.PURCHASE_SEEDS,true,true) end
            end
            return result
        end
    end
    return self:topUpSowingSeeds(job)
end
local sowingQuote=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    local text=sowingQuote(self,q)
    if not self:isSowing(q) then return text end
    local fruit=self:getSowingFruit(q);local rate=self:getSowingSeedPrice()
    local usage=fruit~=nil and fruit.seedUsagePerSqm or nil
    local multiplier=g_currentMission.missionInfo.helperBuySeeds and 1.5 or 1
    local estimate=rate~=nil and usage~=nil and self:formatMoney(rate*usage*10000*(q.areaHa or 0)*multiplier) or 'unavailable'
    return text:gsub('TOTAL:', 'SERVICE TOTAL:'):gsub('Confirm booking%?',
        'Estimated seed cost: '..estimate..(' (additional)\nSeeds billed as used at game prices; helper auto-buy surcharge applies when enabled.\nFertiliser: not applied / '
            .. 'no charge.\nFuel / DEF also additional.\n\nConfirm booking?'))
end
local pendingSowing=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(record,cancel)
    local text=pendingSowing(self,record,cancel)
    if self:isSowing(record) then text=text..'\nSeeds charged as used; fertiliser not applied.' end
    return text
end
