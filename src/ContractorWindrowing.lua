-- Windrowing uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='WINDROWING'}
root.HARVESTER_PACKAGES.windrowing={id='windrowing',title='John Deere 7R + Krone Swadro TS 970 (9.7 m)',serviceType='windrowing',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/krone/swadroTS970/swadroTS970.xml',calloutFee=600,ratePerHa=300}
-- Keep the old package for existing bookings and saved Krone equipment.
root.HARVESTER_PACKAGES.windrowingcentral={id='windrowingcentral',title='John Deere 7R + SaMASZ Z2-840 H (8.4 m, centre delivery)',serviceType='windrowing',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/samasz/z2840/z2840.xml',calloutFee=600,ratePerHa=300}
function root:isWindrowing(record)
    local p=record~=nil and self:getHarvesterPackage(record.harvesterPackageId) or nil
    return p~=nil and p.serviceType=='windrowing'
end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isWindrowing(record) then return Service end
    return getService(self,record)
end
-- Ground material is measured read-only, using the native BaleMission height query.
function root:getWindrowMaterialLitres(field)
    if field==nil or field.getDensityMapPolygon==nil or g_densityMapHeightManager==nil
        or DensityMapHeightUtil==nil or DensityMapModifier==nil then return nil end
    local height=DensityMapHeightUtil
    if height.terrainDetailHeightId==nil then return nil end
    local litres=0
    for _,name in ipairs({'GRASS_WINDROW','DRYGRASS_WINDROW','STRAW'}) do
        local fill=FillType[name]
        local desc=fill~=nil and g_densityMapHeightManager:getDensityMapHeightTypeByFillTypeIndex(fill) or nil
        if desc~=nil then
            local modifier=DensityMapModifier.new(height.terrainDetailHeightId,height.heightFirstChannel,height.heightNumChannels)
            local filter=DensityMapFilter.new(height.terrainDetailHeightId,height.typeFirstChannel,height.typeNumChannels)
            filter:setValueCompareParams(DensityValueCompareType.EQUAL,desc.index)
            field:getDensityMapPolygon():applyToModifier(modifier)
            local sum=modifier:executeGet(filter)
            if type(sum)~='number' or sum~=sum then return nil end
            litres=litres+sum*g_densityMapHeightManager:getMinValidLiterValue(fill)
        end
    end
    return litres
end
function root:canWindrowField(field)
    if field==nil or field.getFieldState==nil or not field:getFieldState().isValid then return false,'Windrowing field data is unavailable.' end
    local litres=self:getWindrowMaterialLitres(field)
    if litres==nil then return false,'Unable to read loose material on this field. Please retry later.' end
    if litres<=1 then return false,'No loose grass, hay or straw was found on this field. Mow or harvest it first.' end
    return true
end
function Service.book(self,quote)
    local ok,reason=self:canWindrowField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex),quote)
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canWindrowField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex),booking)
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Windrowing has no crop-state completion percentage. Observe the native work-area
-- callback (cached by WorkArea), and require its own course-finished notification.
function root:installWindrowingObserver(job)
    local tool=job.header
    if tool==nil or tool.spec_windrower==nil or tool.spec_workArea==nil then return false,'Rake work-area data is unavailable.' end
    local found=false
    for _,area in ipairs(tool.spec_workArea.workAreas or {}) do
        if area.type==WorkAreaType.WINDROWER and type(area.processingFunction)=='function' then
            found=true
            if area.chWindrowJob~=job then
                local original=area.chWindrowOriginal or area.processingFunction
                area.chWindrowOriginal=original;area.chWindrowJob=job
                local owner=self
                area.processingFunction=function(vehicle,workArea,dt)
                    local dropped,total=original(vehicle,workArea,dt)
                    if owner.activeJob==job and job.state=='RUNNING' and vehicle==job.header
                        and vehicle:getIsAIActive() and (workArea.lastPickupLiters or 0)>0 and (dropped or 0)>0 then
                        job.windrowWorkedThisRun=true;job.harvestObserved=true
                    end
                    return dropped,total
                end
            end
        end
    end
    return found,not found and 'No native windrowing work area is available.' or nil
end
local stopped=root.onContractorAIStopped
function root:onContractorAIStopped(aiJob,message)
    local job=self:getContractorJobForAIJob(aiJob)
    if self:isWindrowing(job) and job.currentAIJob==aiJob and job.state=='RUNNING' then
        job.windrowNativeComplete=message~=nil and AIMessageSuccessFinishedJob~=nil
            and message.isa~=nil and message:isa(AIMessageSuccessFinishedJob) or false
    end
    return stopped(self,aiJob,message)
end
function root:windrowHasPendingMaterial(job)
    for _,area in ipairs(job.header.spec_workArea.workAreas or {}) do
        if area.type==WorkAreaType.WINDROWER and (area.litersToDrop or 0)>1 then return true end
    end
    return false
end
function root:prepareWindrowing(job)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return false,'Windrowing equipment is missing.' end
    local attached,reason=self:attachWindrowingRake(job)
    if not attached then return false,reason end
    local observed,why=self:installWindrowingObserver(job)
    if not observed then return false,why end
    -- Let native fieldwork own lowering and work-area activation.
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startWindrowingAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:prepareWindrowing(job)
    if not ok then return false,reason end
    if job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then return false,'Rake is still unfolding. Wait for it to finish, then retry.' end
    self:stopContractorAIJob(job)
    job.windrowNativeComplete=false;job.windrowWorkedThisRun=false
    if job.combine.initializeLoadedAIModeUserSettings~=nil then job.combine:initializeLoadedAIModeUserSettings() end
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastWindrowingCheck=g_time or 0 end
    return ok,reason
end
function root:finishWindrowing(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Windrowing complete on %s. Equipment collected. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:prepareWindrowing(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        if job.header~=nil and job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Rake could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startWindrowingAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active then
            if job.windrowNativeComplete and job.windrowWorkedThisRun then
                if self:windrowHasPendingMaterial(job) then
                    self:pauseContractorJob(job,'The rake still holds loose material. Equipment retained; reposition and retry before collection.')
                else self:finishWindrowing(job) end
            else
                local why=job.windrowNativeComplete and 'The native AI finished without observed material gathering during this run. Check the field and rake, then retry.'
                    or job.lastAIStopReason or 'Windrowing stopped without a verified native course finish. Check the rake and field, then retry.'
                self:pauseContractorJob(job,why)
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isWindrowing(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Windrowing spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='windrowing field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    local tool=self:getOffsetSpawn(base,-12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isWindrowing(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startWindrowingAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isWindrowing(job) then return true end
    return initialise(self,job)
end
function root:showWindrowingStep()
    local s=self.contractorUiSelection
    if s==nil then return end
    local field=self:getFieldByIdOrIndex(s.fieldId)
    local ok,reason=self:canWindrowField(field)
    if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
    s.harvesterPackageId='windrowingcentral'
    s.strawMode='chop';s.workSpeedId='standardSpeed';s.supportPackageId='none'
    self:showContractorUiStartStep()
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isWindrowing(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isWindrowing(q) then
        local ok,why=self:canWindrowField(self:getFieldByIdOrIndex(q.fieldIdOrIndex),q)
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
    if not self:isWindrowing(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Windrowing - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\nGrass, hay or straw gathered '
        .. 'into rows and left on the field. No collection or baling.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isWindrowing(job) then return info(self,job) end
    return string.format(('Windrowing - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nGrass, hay or straw gathered into rows and left on the field. No '
        .. 'collection or baling.\nFuel / DEF so far: %s\n%s'),tostring(job.fieldName),tostring(job.state),
        job.harvestObserved and 'Material gathering observed; waiting for native course completion' or 'Awaiting material gathering',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isWindrowing(row.record) then
            text=text:gsub('Harvesting','Windrowing'):gsub('Progress pending','Windrowing coverage pending')
            text=text:gsub('Windrowing coverage pending','Native course in progress')
            text='Windrowing | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isWindrowing(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Windrowing | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Windrowing'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            text=text:gsub('Coverage awaiting first reading','Completion requires observed gathering and a native course finish')
            self.detailText:setText(text)
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isWindrowing(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Windrowing - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nWindrowing shares the two crew slots with the other fieldwork services.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isWindrowing(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End windrowing on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and rake will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End windrowing')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local windrowing=self:isWindrowing(self.activeJob)
        local text=original(self,...)
        if windrowing and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and rake'):gsub('contractor harvester','tractor and rake') end
        return text
    end
end

-- Match hitch types explicitly: GIANTS compatibility tests restrictions only.
function root:attachWindrowingRake(job)
    local tractor,tool=job.combine,job.header
    local spec=tractor.spec_attacherJoints
    if spec==nil or tool.getInputAttacherJoints==nil or AttacherJoints==nil then return false,'Rake attachment data is unavailable.' end
    local inputs=tool:getInputAttacherJoints()
    local function valid(joint,input)
        return joint~=nil and input~=nil and joint.jointType==AttacherJoints.JOINTTYPE_IMPLEMENT
            and joint.jointType==input.jointType and joint.attacherJointDirection==-1 and joint.allowsLowering==true
    end
    for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            if valid(spec.attacherJoints[impl.jointDescIndex],inputs[impl.inputJointDescIndex]) then return true end
            return false,'Rake is attached to an incompatible hitch. Equipment retained.'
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
                return false,'Rake attachment was not confirmed.'
            end
        end
    end
    return false,'No compatible rear hitch is available for the rake.'
end
