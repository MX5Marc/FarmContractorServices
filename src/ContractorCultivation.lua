-- Cultivation uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='CULTIVATION'}
local package={id='cultivation',title='Cultivation - Fendt 700 + Lemken 5 m',serviceType='cultivation',
    combineXml='data/vehicles/fendt/vario700/vario700.xml',headerXml='data/vehicles/lemken/smaragd9_500k/smaragd9_500k.xml',
    calloutFee=600,ratePerHa=360}
root.HARVESTER_PACKAGES.cultivation=package
root.HARVESTER_PACKAGES.cultivationlarge={id='cultivationlarge',title='Large cultivation - John Deere 7R + Kuhn 7.5 m',serviceType='cultivation',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/kuhn/prolander7500/prolander7500.xml',calloutFee=900,ratePerHa=480}
function root:isCultivation(record) return record~=nil and (record.harvesterPackageId=='cultivation' or record.harvesterPackageId=='cultivationlarge') end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isCultivation(record) then return Service end
    return getService(self,record)
end
function root:canCultivateField(field)
    if field==nil or field.getFieldState==nil or CultivateMission==nil then return false,'Field state is unavailable for cultivation.' end
    if not CultivateMission.isAvailableForField(field,nil) then
        return false,'Cultivation currently requires a harvested or withered arable field. Growing crops and grass are not eligible.'
    end
    return true
end
function Service.book(self,quote)
    local ok,reason=self:canCultivateField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex))
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canCultivateField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex))
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Use the native cultivate-mission ground filter; this is a read-only density query.
function root:getCultivationCompletion(job)
    if job.cultivationModifier==nil then
        if job.field==nil or job.field.getDensityMapPolygon==nil or g_currentMission==nil
            or g_currentMission.fieldGroundSystem==nil or DensityMapModifier==nil then return nil end
        local id,first,count=g_currentMission.fieldGroundSystem:getDensityMapData(FieldDensityMap.GROUND_TYPE)
        local modifier=DensityMapModifier.new(id,first,count,g_terrainNode)
        local filter=DensityMapFilter.new(modifier)
        filter:setValueCompareParams(DensityValueCompareType.BETWEEN,
            FieldGroundType.getValueByType(FieldGroundType.STUBBLE_TILLAGE),FieldGroundType.getValueByType(FieldGroundType.CULTIVATED))
        job.field:getDensityMapPolygon():applyToModifier(modifier)
        job.cultivationModifier=modifier;job.cultivationFilter=filter
    end
    local _,done,total=job.cultivationModifier:executeGet(job.cultivationFilter)
    if total==nil or total<=0 then return nil end
    local ratio=math.max(0,math.min(1,done/total))
    job.cultivationCompletion=ratio
    -- Reuse the existing persisted progress baseline/observation fields by service.
    if job.initialHarvestCompletion==nil or job.initialHarvestCompletion<0 then job.initialHarvestCompletion=ratio end
    if ratio>job.initialHarvestCompletion+0.001 then job.harvestObserved=true end
    return ratio
end
function root:prepareCultivation(job)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return false,'Cultivation equipment is missing.' end
    if not self:tryAttach(tractor,tool,true,true) then return false,'Tractor and cultivator could not be attached. Reposition them and retry.' end
    -- Let native fieldwork own lowering and work-area activation.
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startCultivationAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:prepareCultivation(job)
    if not ok then return false,reason end
    if job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then return false,'Cultivator is still unfolding. Wait for it to finish, then retry.' end
    local completion=self:getCultivationCompletion(job)
    if completion==nil then return false,'Unable to read cultivated field coverage. Equipment retained.' end
    self:stopContractorAIJob(job)
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastCultivationCheck=g_time or 0 end
    return ok,reason
end
function root:finishCultivation(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Cultivation complete on %s. Equipment collected. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:prepareCultivation(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        if job.header~=nil and job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Cultivator could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startCultivationAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active or now-(job.lastCultivationCheck or 0)>=10000 then
            job.lastCultivationCheck=now
            local completion=self:getCultivationCompletion(job)
            if not active then
                if completion~=nil and completion>=0.98 and job.harvestObserved then self:finishCultivation(job)
                else self:pauseContractorJob(job,job.lastAIStopReason or 'Cultivation stopped before field completion was verified. Check the field and equipment, then retry.') end
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isCultivation(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Cultivation spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='cultivation field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    local tool=self:getOffsetSpawn(base,-12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isCultivation(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startCultivationAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isCultivation(job) then return self:getCultivationCompletion(job)~=nil end
    return initialise(self,job)
end
-- Service choice precedes equipment selection. Harvest keeps its tested wizard.
local equipmentStep=root.showContractorUiHarvesterStep
function root:showContractorUiHarvesterStep()
    OptionDialog.show(function(index)
        if self.contractorUiSelection==nil then return end
        if index==1 then equipmentStep(self)
        elseif index==2 then
            local ok,reason=self:canCultivateField(self:getFieldByIdOrIndex(self.contractorUiSelection.fieldId))
            if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
            self:showCultivationEquipmentStep()
        elseif index==3 then
            local ok,reason=self:canPloughField(self:getFieldByIdOrIndex(self.contractorUiSelection.fieldId))
            if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
            self:showPloughingEquipmentStep()
        elseif index==4 then self:showSowingCropStep()
        elseif index==5 then self:showFertilisingStep()
        elseif index==6 then self:showLimingStep()
        elseif index==7 then self:showMowingStep()
        elseif index==8 then self:showWindrowingStep()
        elseif index==9 then self:showBalingStep()
        elseif index==10 then self:showGrassChainStep()
        else self.contractorUiSelection=nil end
    end,'Choose the work for this field. Up to two fieldwork crews can work on separate fields.','Fieldwork service',{'Harvesting','Cultivation',
        'Ploughing','Sowing','Fertiliser spreading','Lime spreading','Mowing','Windrowing','Square baling (test)','Grass baling: mow > windrow > bale'})
end
function root:showCultivationEquipmentStep()
    local ids={'cultivation','cultivationlarge'}
    local labels={}
    for _,id in ipairs(ids) do
        local p=self:getHarvesterPackage(id)
        labels[#labels+1]=p.title..' - '..self:formatMoney(p.calloutFee)..' + '..self:formatMoney(p.ratePerHa)..'/ha'
    end
    OptionDialog.show(function(index)
        local s=self.contractorUiSelection
        local id=index~=nil and ids[index] or nil
        if s==nil or id==nil then self.contractorUiSelection=nil;return end
        s.harvesterPackageId=id;s.strawMode='chop';s.workSpeedId='standardSpeed';s.supportPackageId='none'
        self:showContractorUiStartStep()
    end,'Choose a cultivation package. Fuel / DEF is charged after work. Attendance premiums are shown later in the quote.','Cultivation equipment',labels)
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isCultivation(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isCultivation(q) then
        local ok,why=self:canCultivateField(self:getFieldByIdOrIndex(q.fieldIdOrIndex))
        if not ok then return nil,why end
        q.strawMode='chop';q.strawCharge=0;q.supportPackageId='none';q.supportPackage=self:getSupportEquipmentPackage('none');q.supportCharge=0
        q.workSpeedId='standard';q.workSpeedOption=self.WORK_SPEED_OPTIONS.standard;q.workSpeedKmh=10;q.workSpeedPremium=0
        q.startPremium=q.baseHarvesting*((q.startOption.premiumMultiplier or 1)-1)
        q.price=q.baseHarvesting+q.startPremium
    end
    return q,reason
end
local quoteText=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    if not self:isCultivation(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Cultivation - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isCultivation(job) then return info(self,job) end
    return string.format('Cultivation - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nFuel / DEF so far: %s\n%s',tostring(job.fieldName),tostring(job.state),
        job.cultivationCompletion~=nil and string.format('Cultivated: %.0f%%',job.cultivationCompletion*100) or 'Coverage awaiting first reading',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isCultivation(row.record) then
            text=text:gsub('Harvesting','Cultivating'):gsub('Progress pending','Cultivation coverage pending')
            if row.record.cultivationCompletion~=nil then text=text:gsub('Cultivation coverage pending',string.format('Cultivated: %.0f%%%%',row.record.cultivationCompletion*100)) end
            text='Cultivation | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isCultivation(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Cultivation | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Cultivating'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            if r.cultivationCompletion~=nil then text=text:gsub('Coverage awaiting first reading',string.format('Cultivated: %.0f%%%%',r.cultivationCompletion*100)) end
            self.detailText:setText(text)
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isCultivation(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Cultivation - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nCultivation can share the two crew slots with harvesting.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isCultivation(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End cultivation on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and cultivator will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End cultivation')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local cultivation=self:isCultivation(self.activeJob)
        local text=original(self,...)
        if cultivation and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and cultivator'):gsub('contractor harvester','tractor and cultivator') end
        return text
    end
end
