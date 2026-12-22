-- Baling uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='BALING'}
root.HARVESTER_PACKAGES.baling={id='baling',title='John Deere 7R + KUHN SB 1290 iD (square-baling test)',serviceType='baling',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml=root.MOD_DIRECTORY..'vehicles/contractorSquareBaler.xml',calloutFee=900,ratePerHa=500}
function root:isBaling(record)
    local p=record~=nil and self:getHarvesterPackage(record.harvesterPackageId) or nil
    return p~=nil and p.serviceType=='baling'
end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isBaling(record) then return Service end
    return getService(self,record)
end
function root:getBalingMaterial(field)
    local best,largest=nil,0
    local h=DensityMapHeightUtil
    if h==nil or g_densityMapHeightManager==nil then return nil end
    for _,name in ipairs({'GRASS_WINDROW','DRYGRASS_WINDROW','STRAW'}) do
        local fill=FillType[name]
        local desc=fill~=nil and g_densityMapHeightManager:getDensityMapHeightTypeByFillTypeIndex(fill) or nil
        if desc~=nil then
            local modifier=DensityMapModifier.new(h.terrainDetailHeightId,h.heightFirstChannel,h.heightNumChannels)
            local filter=DensityMapFilter.new(h.terrainDetailHeightId,h.typeFirstChannel,h.typeNumChannels)
            filter:setValueCompareParams(DensityValueCompareType.EQUAL,desc.index)
            field:getDensityMapPolygon():applyToModifier(modifier)
            local sum=modifier:executeGet(filter)
            if type(sum)=='number' and sum>largest then best=fill;largest=sum end
        end
    end
    return best
end
function root:canBaleField(field)
    return self:canWindrowField(field)
end
function Service.book(self,quote)
    local ok,reason=self:canBaleField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex),quote)
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canBaleField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex),booking)
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Separate pickup nodes leave the original AI markers and 2.2 m pass width
-- intact. Native Baler.processBalerArea reads these nodes on every pickup.
function root:widenContractorBalerPickup(tool)
    if tool.chWidePickup then return true end
    if tool.spec_workArea==nil then return false end
    local areas={}
    for _,area in ipairs(tool.spec_workArea.workAreas or {}) do
        if area.type==WorkAreaType.BALER then
            if area.start==nil or area.width==nil or area.height==nil then return false end
            areas[#areas+1]=area
        end
    end
    if #areas==0 then return false end
    for _,area in ipairs(areas) do
        for _,item in ipairs({{'start',0.4},{'width',-0.4},{'height',0.4}}) do
            local original=area[item[1]]
            local x,y,z=getTranslation(original)
            local node=createTransformGroup('contractorBalerPickup_'..item[1])
            link(getParent(original),node)
            setTranslation(node,x+item[2],y,z)
            area[item[1]]=node
        end
    end
    tool.chWidePickup=true
    return true
end
function root:installBalingObserver(job)
    local tool=job.header
    if tool==nil or tool.spec_baler==nil or tool.spec_workArea==nil then return false,'Baler data is unavailable.' end
    if tool.spec_baler.hasUnloadingAnimation or (tool.spec_baler.buffer~=nil and tool.spec_baler.buffer.fillUnitIndex~=nil) then return false,'This test supports square balers only.' end
    -- Bales belong to the hiring farm, including eligible rented fields.
    tool.getBalerBaleOwnerFarmId=function()return job.farmId end
    if not self:widenContractorBalerPickup(tool) then return false,'Baler pickup geometry unavailable; equipment retained.' end
    local found=false
    for _,area in ipairs(tool.spec_workArea.workAreas or {}) do
        if area.type==WorkAreaType.BALER and type(area.processingFunction)=='function' then
            found=true
            if area.chBalingJob~=job then
                local original=area.chBalingOriginal or area.processingFunction
                area.chBalingOriginal=original;area.chBalingJob=job
                local owner=self
                area.processingFunction=function(vehicle,workArea,dt)
                    local picked,total=original(vehicle,workArea,dt)
                    if owner.activeJob==job and job.state=='RUNNING' and vehicle==job.header
                        and vehicle:getIsAIActive() and (picked or 0)>0 then
                        job.balingWorkedThisRun=true;job.harvestObserved=true;job.balingIdleMs=0
                    end
                    return picked,total
                end
            end
        end
    end
    return found,not found and 'No native baler pickup area is available.' or nil
end
local stopped=root.onContractorAIStopped
function root:onContractorAIStopped(aiJob,message)
    local job=self:getContractorJobForAIJob(aiJob)
    if self:isBaling(job) and job.currentAIJob==aiJob and job.state=='RUNNING' then
        job.balingNativeComplete=message~=nil and AIMessageSuccessFinishedJob~=nil
            and message.isa~=nil and message:isa(AIMessageSuccessFinishedJob) or false
    end
    return stopped(self,aiJob,message)
end
function root:balerHasPayload(job)
    local tool=job.header;local spec=tool~=nil and tool.spec_baler or nil
    return spec~=nil and (tool:getFillUnitFillLevel(spec.fillUnitIndex)>0.001 or #spec.bales>0 or spec.isBaleUnloading==true)
end
function root:collectBalingEquipment(job)
    local tool=job.header;local spec=tool~=nil and tool.spec_baler or nil
    if spec==nil then self:pauseContractorJob(job,'Baler is missing; equipment retained.');return end
    if job.balingPartialError then self:pauseContractorJob(job,job.balingPartialError);return end
    if tool.setIsTurnedOn~=nil then tool:setIsTurnedOn(false,true) end
    if (g_time or 0)-(job.balingCollectionAt or g_time or 0)>120000 then
        self:pauseContractorJob(job,'Baler unloading did not finish. Equipment retained; clear the outlet and retry.');return
    end
    if spec.isBaleUnloading then return end
    if #spec.bales>0 then
        if tool:isUnloadingAllowed() then tool:handleUnloadingBaleEvent() end
    else
        local litres=tool:getFillUnitFillLevel(spec.fillUnitIndex)
        if litres>0.001 then
            local fill=tool:getFillUnitFillType(spec.fillUnitIndex)
            -- Create only the real residual quantity, then remove that exact quantity.
            -- Native baler saves attached bales and unloads them with its normal animation.
            if not tool:createBale(fill,litres,nil,nil,nil,job.farmId) then
                self:pauseContractorJob(job,'The final partial bale could not be created. Material and equipment retained.');return
            end
            tool:addFillUnitFillLevel(job.farmId,spec.fillUnitIndex,-litres,fill,ToolType.UNDEFINED)
            if tool:getFillUnitFillLevel(spec.fillUnitIndex)>0.001 then
                job.balingPartialError='Partial bale created but chamber did not empty. Stop and inspect before retrying.'
                self:pauseContractorJob(job,job.balingPartialError)
            end
            return
        end
        if job.balingEndRequested then
            job.balingCollecting=false
            self:showContractorUiMessage(self:consoleCommandEndContractor())
        else self:finishBaling(job) end
    end
    if (g_time or 0)-(job.balingCollectionAt or g_time or 0)>60000 then
        self:pauseContractorJob(job,'Baler unloading did not finish. Equipment and bales retained; clear the outlet and retry.')
    end
end
function root:offerBalingFinish(job,reason)
    if job~=self.activeJob then return end
    self:stopRecoveredFieldwork(job)
    self:pauseContractorJob(job,reason..' Material may remain near or outside the field edge. Choose Finish and unload, Manual cleanup, or Retry contractor in the Office.')
end
function root:manageBalingFinish(id,manual)
    local order=self:getWorkOrderForCommand(id)
    local job=self.activeJob
    if order==nil or job==nil or order.operations[1].record~=job or not self:isBaling(job) then
        return 'Baling job changed; no action taken.'
    end
    if job.balingCollecting and job.state=='RUNNING' then return 'Baler unloading is already in progress.' end
    if job.state~='PAUSED' and job.state~='RUNNING' then return 'Wait for baling equipment to finish loading.' end
    self:stopRecoveredFieldwork(job)
    if job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive() then
        return 'Worker has not stopped yet. Equipment retained; try again.'
    end
    if manual then
        job.balingCollecting=false
        self:pauseContractorJob(job,'Manual cleanup: equipment retained. Enter the tractor to collect remaining material, then choose Finish and unload. Retry contractor resumes AI work.')
        return 'Equipment retained for manual cleanup. Close the Office and enter the tractor. Use Finish and unload when ready.'
    end
    self:beginBalingCollection(job,false)
    return 'Finishing baling: unloading all bales and the actual partial load before equipment collection. Loose material left on the ground will remain. Fuel / DEF will be charged normally.'
end
function root:beginBalingCollection(job,ending)
    self:stopContractorAIJob(job)
    job.state='RUNNING';job.balingCollecting=true;job.balingEndRequested=ending==true;job.balingCollectionAt=g_time or 0
end
function root:prepareBaling(job)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return false,'Baling equipment is missing.' end
    local attached,reason=self:attachBalingBaler(job)
    if not attached then return false,reason end
    local observed,why=self:installBalingObserver(job)
    if not observed then return false,why end
    -- Native course pruning must see the field, not only narrow windrows.
    -- The pickup itself still uses real loose material through native Baler.
    if tool.clearAIDensityHeightTypeRequirements==nil or tool.addAIGroundTypeRequirements==nil
        or tool.clearAITerrainDetailRequiredRange==nil or FieldGroundType==nil then
        return false,'Baler field-sweep checks are unavailable. Equipment retained.'
    end
    tool:clearAIDensityHeightTypeRequirements()
    tool:clearAITerrainDetailRequiredRange()
    local types={}
    for _,name in ipairs({'STUBBLE_TILLAGE','CULTIVATED','SEEDBED','PLOWED','ROLLED_SEEDBED','RIDGE','SOWN','DIRECT_SOWN','PLANTED','RIDGE_SOWN',
        'ROLLER_LINES','HARVEST_READY','HARVEST_READY_OTHER','GRASS','GRASS_CUT'}) do
        if FieldGroundType[name]~=nil then types[#types+1]=FieldGroundType[name] end
    end
    if #types==0 then return false,'Field ground types unavailable; equipment retained.' end
    tool:addAIGroundTypeRequirements(types)
    local fill=self:getBalingMaterial(job.field)
    if fill~=nil and tool.setTestAreaRequirements~=nil then tool:setTestAreaRequirements(nil,fill,nil) end
    -- Let native fieldwork own lowering and work-area activation.
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startBalingAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:prepareBaling(job)
    if not ok then return false,reason end
    if job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then return false,'Baler is still unfolding. Wait for it to finish, then retry.' end
    self:stopContractorAIJob(job)
    -- stop first: native stop writes the route back into reconstructionData.
    -- Only discard this hired baler's course; keep other strategy recovery data.
    if job.combine.getIsAIActive~=nil and job.combine:getIsAIActive() then
        return false,'Baler worker has not stopped; equipment retained.'
    end
    local worker=job.combine.spec_aiFieldWorker
    if worker~=nil then
        local fresh={}
        for key,value in pairs(worker.reconstructionData or {}) do
            if key~='aiFieldCourseReconstructionData' then fresh[key]=value end
        end
        worker.reconstructionData=fresh
    end
    job.balingNativeComplete=false;job.balingWorkedThisRun=false;job.balingCollecting=false;job.balingIdleMs=0;job.balingSweepProgress={}
    local remaining=self:getWindrowMaterialLitres(job.field)
    if remaining~=nil and remaining<=1 and job.harvestObserved and job.harvesterPackageId~='grasschain3' then self:offerBalingFinish(job,'No material detected inside the field.');return true end
    if job.combine.initializeLoadedAIModeUserSettings~=nil then job.combine:initializeLoadedAIModeUserSettings() end
    local settings=job.combine.getAIModeFieldCourseSettings~=nil and job.combine:getAIModeFieldCourseSettings() or nil
    -- New hired tractors have no loaded user settings. The native initializer
    -- does not generate settings in that case, so explicitly create them here.
    if settings==nil and FieldCourseSettings~=nil and FieldCourseSettings.generate~=nil then
        settings=FieldCourseSettings.generate(job.combine)
    end
    if settings==nil or job.combine.setAIModeFieldCourseSettings==nil then
        return false,'Unable to initialise baler coverage settings. Equipment retained.'
    end
    do
        -- Match the proven ploughing order: interior first, headlands last.
        -- Keep native turning-space calculations for this articulated outfit.
        settings.headlandsFirst=false
        settings.workHeadlands=true
        settings.skipNumLines=0
        settings.implementWidth=2.2
        settings.workDirection=-1
        settings.workInitialSegment=true
        job.combine:setAIModeFieldCourseSettings(settings)
        local effective=job.combine:getAIModeFieldCourseSettings()
        if effective==nil or effective.headlandsFirst~=false or effective.workHeadlands~=true
            or effective.skipNumLines~=0 or math.abs((effective.implementWidth or 0)-2.2)>0.001 then
            return false,'Baler coverage settings were not accepted. Equipment retained.'
        end
        Logging.info('[ContractorHarvesting][BalerCoverage] order=%s width=2.2 pickup=3.0 interiorFirst=true workHeadlands=true skipLines=0 headlands=%s turnRadius=%s',
            tostring(job.workOrderId),tostring(settings.numHeadlands),tostring(settings.minTurnRadius))
    end
    if self.installLinkedBalerRoute~=nil then
        ok,reason=self:installLinkedBalerRoute(job)
        if not ok then return false,reason end
    end
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastBalingCheck=g_time or 0 end
    return ok,reason
end
function root:finishBaling(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Baling finished on %s. Bales unloaded and equipment collected. Loose material may remain at field edges. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
-- Remember the furthest position on each segment. Returning to the same
-- segment or oscillating in place cannot indefinitely reset the watchdog.
function root:hasBalingSweepProgress(job)
    local worker=job.combine~=nil and job.combine.spec_aiFieldWorker or nil
    job.balingSweepProgress=job.balingSweepProgress or {}
    for _,strategy in ipairs(worker~=nil and worker.driveStrategies or {}) do
        local course=strategy.aiFieldCourse
        local segment=course~=nil and course.getActiveSegment~=nil and course:getActiveSegment() or nil
        local position=course~=nil and course.segmentPosition or nil
        -- GIANTS reports a 0..1 fraction, not metres along the segment.
        if type(position)=='number' then position=position*(course.segmentLength or 0) end
        if segment~=nil and type(position)=='number' and position==position and math.abs(position)<math.huge then
            local best=job.balingSweepProgress[segment]
            if best==nil or position>=best+2 then
                job.balingSweepProgress[segment]=position
                return true
            end
        end
    end
    return false
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:prepareBaling(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        if job.header~=nil and job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Baler could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startBalingAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        if job.balingCollecting then self:collectBalingEquipment(job);return end
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active then
            self:offerBalingFinish(job,'The baler has stopped searching.')
        else
            local spec=job.header~=nil and job.header.spec_baler or nil
            if (spec~=nil and spec.isBaleUnloading) or self:hasBalingSweepProgress(job) then job.balingIdleMs=0
            else job.balingIdleMs=(job.balingIdleMs or 0)+math.max(0,dt or 0) end
            if (job.balingIdleMs or 0)>=180000 then
                self:offerBalingFinish(job,'No pickup or new route progress for three minutes.')
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isBaling(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Baling spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='baling field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    local tool=self:getOffsetSpawn(base,-12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isBaling(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startBalingAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isBaling(job) then return true end
    return initialise(self,job)
end
function root:showBalingStep()
    local s=self.contractorUiSelection
    if s==nil then return end
    local field=self:getFieldByIdOrIndex(s.fieldId)
    local ok,reason=self:canBaleField(field)
    if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
    s.harvesterPackageId='baling'
    s.strawMode='chop';s.workSpeedId='standardSpeed';s.supportPackageId='none'
    self:showContractorUiStartStep()
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isBaling(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isBaling(q) then
        local ok,why=self:canBaleField(self:getFieldByIdOrIndex(q.fieldIdOrIndex),q)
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
    if not self:isBaling(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Baling - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\nTEST: 3.0 m pickup; interior '
        .. 'passes first, then headlands, at 2.2 m spacing, not row following. Square bales left on the field. Starter twine included; no wrapping.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isBaling(job) then return info(self,job) end
    return string.format(('Baling - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nTEST: 3.0 m pickup; interior passes first, then headlands, at 2.2 m '
        .. 'spacing, not row following. Square bales left on the field. Starter twine included; no wrapping.\nFuel / DEF so far: %s\n%s'),tostring(job.fieldName),tostring(job.state),
        job.harvestObserved and 'Pickup observed; choose Finish and unload when ready' or 'Awaiting material pickup',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isBaling(row.record) then
            text=text:gsub('Harvesting','Baling'):gsub('Progress pending','Baling coverage pending')
            text=text:gsub('Baling coverage pending','Native course in progress')
            text='Baling | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isBaling(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Baling | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Baling'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            text=text:gsub('Coverage awaiting first reading','Completion requires field clearance and safe bale unloading')
            self.detailText:setText(text)
            local owner=self.manager:getWorkerForWorkOrder(self.selectedRow.id)
            if self.kind=='active' and owner~=nil and owner.activeJob==r and self.manager.persistenceRecoveryError==nil then
                local id=self.selectedRow.id
                if r.balingCollecting and r.state=='RUNNING' then
                    self.actions={}
                    self.detailText:setText(text..'\nUnloading bales before collection. Please wait.')
                elseif r.state=='PAUSED' or r.state=='RUNNING' then
                    self.actions={
                        {label='Full details',run=function()owner:showContractorInfoDialog('Baling',owner:getActiveContractDialogText(r))end},
                        {label=r.state=='PAUSED' and 'Retry contractor' or 'Pause contractor',run=function()
                            local m=self.manager
                            m:showContractorUiMessage(r.state=='PAUSED' and m:consoleCommandRetryWorkOrder(id) or m:pauseWorkOrderForRecovery(id))
                        end},
                        {label='Manual cleanup',run=function()self.manager:showContractorUiMessage(owner:manageBalingFinish(id,true))end},
                        {label='Finish and unload',run=function()owner:confirmBalingFinish(id)end}}
                end
                for index=1,4 do
                    local action=self.actions[index];local button=self['action'..index]
                    button:setText(action~=nil and action.label or '');button:setDisabled(action==nil)
                end
            end
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isBaling(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Baling - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nBaling shares the two crew slots with the other fieldwork services.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isBaling(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End baling on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and baler will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End baling')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local baling=self:isBaling(self.activeJob)
        local text=original(self,...)
        if baling and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and baler'):gsub('contractor harvester','tractor and baler') end
        return text
    end
end

-- Match hitch types explicitly: GIANTS compatibility tests restrictions only.
function root:attachBalingBaler(job)
    local tractor,tool=job.combine,job.header
    local spec=tractor.spec_attacherJoints
    if spec==nil or tool.getInputAttacherJoints==nil or AttacherJoints==nil then return false,'Baler attachment data is unavailable.' end
    local inputs=tool:getInputAttacherJoints()
    local function valid(joint,input)
        return joint~=nil and input~=nil and joint.jointType==AttacherJoints.JOINTTYPE_TRAILERLOW
            and joint.jointType==input.jointType and joint.attacherJointDirection==-1
    end
    for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            if valid(spec.attacherJoints[impl.jointDescIndex],inputs[impl.inputJointDescIndex]) then return true end
            return false,'Baler is attached to an incompatible hitch. Equipment retained.'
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
                return false,'Baler attachment was not confirmed.'
            end
        end
    end
    return false,'No compatible rear hitch is available for the baler.'
end

-- Never remove a hired baler while its chamber or outlet contains crop/bales.
for _,name in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[name]
    root[name]=function(self,...)
        local job=self.activeJob
        if self:isBaling(job) and self:balerHasPayload(job) then
            self:beginBalingCollection(job,true)
            return 'Baler collection requested. Unloading existing bales and the final partial bale before collecting equipment.'
        end
        return original(self,...)
    end
end

function root:confirmBalingFinish(id)
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob or not self:isBaling(self.activeJob) then return end
    local text=('Finish baling and collect the equipment? All bales and the remaining partial load will unload first. Loose material on the ground '
        .. 'will remain. The service charge remains due or paid and normal fuel / DEF charges apply.')
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)if yes then target:showContractorUiMessage(target:manageBalingFinish(id,false))end end,self,text,'Finish and unload')
    else self:showContractorUiMessage(self:manageBalingFinish(id,false)) end
end
