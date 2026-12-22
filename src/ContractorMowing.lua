-- Mowing uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='MOWING'}
root.HARVESTER_PACKAGES.mowing={id='mowing',title='John Deere 7R + Vermeer TM1410 (6.3 m)',serviceType='mowing',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/vermeer/tm1410/tm1410.xml',calloutFee=700,ratePerHa=400}
-- Retain the old package for existing equipment and saved bookings.
root.HARVESTER_PACKAGES.mowingfront={id='mowingfront',title='John Deere 7R + KUHN GMD 3123 F (3.1 m, front mounted)',serviceType='mowing',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/kuhn/gmd3123F/gmd3123F.xml',
    mowerHitchDirection=1,calloutFee=700,ratePerHa=400}
root.HARVESTER_PACKAGES.mowingwide={id='mowingwide',title='Krone BiG M 450 (9.95 m, broad spreading)',serviceType='mowing',
    combineXml='data/vehicles/krone/bigM450/bigM450.xml',selfPropelledMower=true,calloutFee=700,ratePerHa=400}
function root:getMowingTool(job)
    return self:getHarvesterPackage(job.harvesterPackageId).selfPropelledMower and job.combine or job.header
end
function root:isMowing(record)
    local p=record~=nil and self:getHarvesterPackage(record.harvesterPackageId) or nil
    return p~=nil and p.serviceType=='mowing'
end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isMowing(record) then return Service end
    return getService(self,record)
end
function root:canMowField(field)
    if field==nil or field.getFieldState==nil or MowMission==nil or g_fruitTypeManager==nil then
        return false,'Mowing field data is unavailable.'
    end
    local grass=g_fruitTypeManager:getFruitTypeByName('GRASS')
    if grass==nil or field:getFieldState().fruitTypeIndex~=grass.index then
        return false,'Mowing currently requires a grass field. Other crops and roadside grass are not supported.'
    end
    if not MowMission.isAvailableForField(field,nil) then
        return false,'This grass field is not ready for mowing. Grass must be harvestable; the game does not offer mowing in winter or early/mid spring.'
    end
    return true
end
function Service.book(self,quote)
    local ok,reason=self:canMowField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex),quote)
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canMowField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex),booking)
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Match the native MowMission cut-state query. Never clear or collect dropped grass.
function root:getMowingCompletion(job)
    if job.mowingModifier==nil then
        if job.field==nil or job.field.getDensityMapPolygon==nil or DensityMapModifier==nil then return nil end
        local grass=g_fruitTypeManager~=nil and g_fruitTypeManager:getFruitTypeByName('GRASS') or nil
        if grass==nil or grass.terrainDataPlaneId==nil or grass.cutState==nil then return nil end
        local modifier=DensityMapModifier.new(grass.terrainDataPlaneId,grass.startStateChannel,grass.numStateChannels,g_terrainNode)
        local filter=DensityMapFilter.new(modifier)
        filter:setValueCompareParams(DensityValueCompareType.EQUAL,grass.cutState)
        job.field:getDensityMapPolygon():applyToModifier(modifier)
        job.mowingModifier=modifier;job.mowingFilter=filter
    end
    local _,done,total=job.mowingModifier:executeGet(job.mowingFilter)
    if total==nil or total<=0 then return nil end
    local ratio=math.max(0,math.min(1,done/total))
    job.mowingCompletion=ratio
    -- Reuse the existing persisted progress baseline/observation fields by service.
    if job.initialHarvestCompletion==nil or job.initialHarvestCompletion<0 then job.initialHarvestCompletion=ratio end
    if ratio>job.initialHarvestCompletion+0.001 then job.harvestObserved=true end
    return ratio
end
function root:prepareMowing(job)
    local tractor,tool=job.combine,self:getMowingTool(job)
    if tractor==nil or tool==nil then return false,'Mowing equipment is missing.' end
    if self:getHarvesterPackage(job.harvesterPackageId).selfPropelledMower then
        local modes=tool.spec_workMode
        if tool.spec_mower==nil or tool.setWorkMode==nil or tool.getWorkMode==nil
            or modes==nil or modes.workModes==nil or modes.workModes[1]==nil then return false,'Self-propelled mower controls unavailable.' end
        tool:setWorkMode(1) -- Native BiG M mode 1: broad spreading.
        -- GIANTS returns the mode descriptor, not its numeric state index.
        if modes.state~=1 or tool:getWorkMode()~=modes.workModes[1] then return false,'Broad-spreading mode was not accepted.' end
    else
        local attached,reason=self:attachMowingMower(job)
        if not attached then return false,reason end
    end
    -- Let native fieldwork own lowering and work-area activation.
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startMowingAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:prepareMowing(job)
    if not ok then return false,reason end
    local tool=self:getMowingTool(job)
    if tool.getIsUnfolded~=nil and not tool:getIsUnfolded() then return false,'Mower is still unfolding. Wait for it to finish, then retry.' end
    local completion=self:getMowingCompletion(job)
    if completion==nil then return false,'Unable to read mown field coverage. Equipment retained.' end
    self:stopContractorAIJob(job)
    if job.combine.initializeLoadedAIModeUserSettings~=nil then job.combine:initializeLoadedAIModeUserSettings() end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    if package.mowerHitchDirection==1 or package.selfPropelledMower then
        ok,reason=self:configureFrontMowerCourse(job)
        if not ok then return false,reason end
    end
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastMowingCheck=g_time or 0 end
    return ok,reason
end
function root:finishMowing(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Mowing complete on %s. Equipment collected. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:prepareMowing(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        local tool=self:getMowingTool(job)
        if tool~=nil and tool.getIsUnfolded~=nil and not tool:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Mower could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startMowingAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active or now-(job.lastMowingCheck or 0)>=10000 then
            job.lastMowingCheck=now
            local completion=self:getMowingCompletion(job)
            if not active then
                if completion~=nil and completion>=0.98 and job.harvestObserved then self:finishMowing(job)
                else self:pauseContractorJob(job,job.lastAIStopReason or 'Mowing stopped before field completion was verified. Check the field and equipment, then retry.') end
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isMowing(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Mowing spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='mowing field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    if package.selfPropelledMower then
        job.pendingLoads=1
        return self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    end
    local tool=self:getOffsetSpawn(base,package.mowerHitchDirection==1 and 0 or -12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isMowing(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startMowingAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isMowing(job) then return self:getMowingCompletion(job)~=nil end
    return initialise(self,job)
end
function root:showMowingStep()
    local s=self.contractorUiSelection
    if s==nil then return end
    local field=self:getFieldByIdOrIndex(s.fieldId)
    local ok,reason=self:canMowField(field)
    if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
    self:showMowingEquipmentStep(false)
end
function root:showMowingEquipmentStep(linked)
    local ids=linked and {'grassfront1','grasswide1'} or {'mowingfront','mowingwide'}
    local selection=self.contractorUiSelection
    OptionDialog.show(function(index)
        if self.contractorUiSelection~=selection then return end
        local id=index~=nil and ids[index] or nil
        if selection==nil or id==nil then self.contractorUiSelection=nil;return end
        selection.harvesterPackageId=id;selection.strawMode='chop';selection.workSpeedId='standardSpeed';selection.supportPackageId='none'
        self:showContractorUiStartStep()
    end,'Choose compact equipment for restricted fields or the wide self-propelled mower for larger fields. Both use the same quoted mowing rate; fuel / DEF is charged after work.',
        'Mowing equipment',{'Compact: front KUHN GMD 3123 F - 3.1 m','Wide: Krone BiG M 450 - 9.95 m, broad spreading'})
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isMowing(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isMowing(q) then
        local ok,why=self:canMowField(self:getFieldByIdOrIndex(q.fieldIdOrIndex),q)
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
    if not self:isMowing(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Mowing - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\nCut grass left on the field; '
        .. 'no collection or baling.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isMowing(job) then return info(self,job) end
    return string.format('Mowing - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nCut grass left on the field; no collection or baling.\nFuel / DEF so far: %s\n%s',
        tostring(job.fieldName),tostring(job.state),
        job.mowingCompletion~=nil and string.format('Mown: %.0f%%',job.mowingCompletion*100) or 'Coverage awaiting first reading',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isMowing(row.record) then
            text=text:gsub('Harvesting','Mowing'):gsub('Progress pending','Mowing coverage pending')
            if row.record.mowingCompletion~=nil then text=text:gsub('Mowing coverage pending',string.format('Mown: %.0f%%%%',row.record.mowingCompletion*100)) end
            text='Mowing | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isMowing(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Mowing | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Mowing'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            if r.mowingCompletion~=nil then text=text:gsub('Coverage awaiting first reading',string.format('Mown: %.0f%%%%',r.mowingCompletion*100)) end
            self.detailText:setText(text)
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isMowing(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Mowing - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nMowing shares the two crew slots with the other fieldwork services.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isMowing(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End mowing on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and mower will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End mowing')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local mowing=self:isMowing(self.activeJob)
        local text=original(self,...)
        if mowing and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and mower'):gsub('contractor harvester','tractor and mower') end
        return text
    end
end

-- Match hitch types explicitly: GIANTS compatibility tests restrictions only.
function root:attachMowingMower(job)
    local tractor,tool=job.combine,job.header
    local direction=self:getHarvesterPackage(job.harvesterPackageId).mowerHitchDirection or -1
    local spec=tractor.spec_attacherJoints
    if spec==nil or tool.getInputAttacherJoints==nil or AttacherJoints==nil then return false,'Mower attachment data is unavailable.' end
    local inputs=tool:getInputAttacherJoints()
    local function valid(joint,input)
        return joint~=nil and input~=nil and joint.jointType==AttacherJoints.JOINTTYPE_IMPLEMENT
            and joint.jointType==input.jointType and joint.attacherJointDirection==direction and joint.allowsLowering==true
    end
    for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            if valid(spec.attacherJoints[impl.jointDescIndex],inputs[impl.inputJointDescIndex]) then return true end
            return false,'Mower is attached to an incompatible hitch. Equipment retained.'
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
                return false,'Mower attachment was not confirmed.'
            end
        end
    end
    return false,'No compatible '..(direction==1 and 'front' or 'rear')..' hitch is available for the mower.'
end

function root:configureFrontMowerCourse(job)
    local tractor=job.combine
    local settings=tractor.getAIModeFieldCourseSettings~=nil and tractor:getAIModeFieldCourseSettings() or nil
    if settings==nil and FieldCourseSettings~=nil and FieldCourseSettings.generate~=nil then settings=FieldCourseSettings.generate(tractor) end
    if settings==nil or tractor.setAIModeFieldCourseSettings==nil then
        return false,'Unable to initialise mowing course settings. Equipment retained.'
    end
    -- Keep measured implement geometry and native turn-radius/headland sizing.
    -- Cut the turning area first; never force a smaller radius to fit a field.
    settings.headlandsFirst=true;settings.workHeadlands=true
    tractor:setAIModeFieldCourseSettings(settings)
    local effective=tractor:getAIModeFieldCourseSettings()
    if effective==nil or effective.headlandsFirst~=true or effective.workHeadlands~=true then
        return false,'Mowing headland settings were not accepted. Equipment retained.'
    end
    return true
end
