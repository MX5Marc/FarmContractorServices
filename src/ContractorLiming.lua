-- Liming uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='LIMING'}
root.HARVESTER_PACKAGES.liming={id='liming',title='John Deere 7R + Bredal K105 (12 m lime)',serviceType='liming',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/bredal/k105/k105.xml',calloutFee=600,ratePerHa=300}
function root:isLiming(record)
    local p=record~=nil and self:getHarvesterPackage(record.harvesterPackageId) or nil
    return p~=nil and p.serviceType=='liming'
end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isLiming(record) then return Service end
    return getService(self,record)
end
function root:canLimeField(field,record)
    local mission=g_currentMission
    if field==nil or field.getFieldState==nil or mission==nil or mission.fieldGroundSystem==nil then
        return false,'Lime field data is unavailable.'
    end
    if mission.missionInfo==nil or mission.missionInfo.limeRequired==false
        or (Platform~=nil and Platform.gameplay~=nil and Platform.gameplay.useLimeCounter==false) then
        return false,'Lime requirements are disabled in this game.'
    end
    local state=field:getFieldState()
    local maximum=mission.fieldGroundSystem:getMaxValue(FieldDensityMap.LIME_LEVEL)
    if not state.isValid or type(state.limeLevel)~='number' or type(maximum)~='number' or maximum<=0 then
        return false,'This field has no usable lime condition data.'
    end
    if state.limeLevel>=maximum then return false,'This field is already fully limed; no booking or payment is needed.' end
    -- Match native lime work: bare/prepared ground, newly sown crops, or cut/withered crops.
    -- Growing/harvest-ready crops cannot receive lime through native updateLimeArea.
    if state.fruitTypeIndex~=FruitType.UNKNOWN then
        local fruit=g_fruitTypeManager:getFruitTypeByIndex(state.fruitTypeIndex)
        local growth=state.growthState
        if fruit==nil or growth==nil or (growth~=1 and not (fruit.maxHarvestingGrowthState~=nil and growth>fruit.maxHarvestingGrowthState)) then
            return false,'Lime requires bare, prepared, freshly sown, harvested or withered ground. Finish harvesting the standing crop first.'
        end
    end
    local allowed=false
    for _,ground in ipairs(Sprayer.AI_REQUIRED_GROUND_TYPES) do if state.groundType==ground then allowed=true end end
    if not allowed then return false,'This ground cannot be worked by the lime spreader.' end
    return true
end
function Service.book(self,quote)
    local ok,reason=self:canLimeField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex),quote)
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canLimeField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex),booking)
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Read native lime density; never write field completion or stage values.
function root:getLimingCompletion(job)
    if job.limingModifier==nil then
        if job.field==nil or job.field.getDensityMapPolygon==nil or g_currentMission==nil
            or g_currentMission.fieldGroundSystem==nil or DensityMapModifier==nil then return nil end
        local target=g_currentMission.fieldGroundSystem:getMaxValue(FieldDensityMap.LIME_LEVEL)
        local id,first,count=g_currentMission.fieldGroundSystem:getDensityMapData(FieldDensityMap.LIME_LEVEL)
        local modifier=DensityMapModifier.new(id,first,count,g_terrainNode)
        local filter=DensityMapFilter.new(modifier)
        filter:setValueCompareParams(DensityValueCompareType.GREATER,target-1)
        job.field:getDensityMapPolygon():applyToModifier(modifier)
        job.limingModifier=modifier;job.limingFilter=filter
    end
    local _,done,total=job.limingModifier:executeGet(job.limingFilter)
    if total==nil or total<=0 then return nil end
    local ratio=math.max(0,math.min(1,done/total))
    job.limingCompletion=ratio
    -- Reuse the existing persisted progress baseline/observation fields by service.
    if job.initialHarvestCompletion==nil or job.initialHarvestCompletion<0 then job.initialHarvestCompletion=ratio end
    if ratio>job.initialHarvestCompletion+0.001 then job.harvestObserved=true end
    return ratio
end
function root:prepareLiming(job)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return false,'Liming equipment is missing.' end
    local attached,reason=self:attachLimingSpreader(job)
    if not attached then return false,reason end
    local configured,why=self:configureLimingSpreader(job)
    if not configured then return false,why end
    -- Let native fieldwork own lowering and work-area activation.
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startLimingAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:prepareLiming(job)
    if not ok then return false,reason end
    if job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then return false,'Lime spreader is still unfolding. Wait for it to finish, then retry.' end
    local completion=self:getLimingCompletion(job)
    if completion==nil then return false,'Unable to read limed field coverage. Equipment retained.' end
    self:stopContractorAIJob(job)
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastLimingCheck=g_time or 0 end
    return ok,reason
end
function root:finishLiming(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Liming complete on %s. Equipment collected. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:prepareLiming(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        if job.header~=nil and job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Lime spreader could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startLimingAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        local supplied,why=self:topUpLimingMaterial(job)
        if not supplied then self:pauseContractorJob(job,why);return end
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active or now-(job.lastLimingCheck or 0)>=10000 then
            job.lastLimingCheck=now
            local completion=self:getLimingCompletion(job)
            if not active then
                if completion~=nil and completion>=0.98 and job.harvestObserved then self:finishLiming(job)
                else self:pauseContractorJob(job,job.lastAIStopReason or 'Liming stopped before field completion was verified. Check the field and equipment, then retry.') end
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isLiming(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Liming spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='liming field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    local tool=self:getOffsetSpawn(base,-12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isLiming(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startLimingAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isLiming(job) then return self:getLimingCompletion(job)~=nil end
    return initialise(self,job)
end
function root:showLimingStep()
    local s=self.contractorUiSelection
    if s==nil then return end
    local field=self:getFieldByIdOrIndex(s.fieldId)
    local ok,reason=self:canLimeField(field)
    if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
    s.harvesterPackageId='liming'
    s.strawMode='chop';s.workSpeedId='standardSpeed';s.supportPackageId='none'
    self:showContractorUiStartStep()
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isLiming(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isLiming(q) then
        local ok,why=self:canLimeField(self:getFieldByIdOrIndex(q.fieldIdOrIndex),q)
        if not ok then return nil,why end
        if self:getLimingMaterialPrice()==nil then return nil,'Lime price is unavailable; please retry later.' end
        q.strawMode='chop';q.strawCharge=0;q.supportPackageId='none';q.supportPackage=self:getSupportEquipmentPackage('none');q.supportCharge=0
        q.workSpeedId='standard';q.workSpeedOption=self.WORK_SPEED_OPTIONS.standard;q.workSpeedKmh=10;q.workSpeedPremium=0
        q.startPremium=q.baseHarvesting*((q.startOption.premiumMultiplier or 1)-1)
        q.price=q.baseHarvesting+q.startPremium
    end
    return q,reason
end
local quoteText=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    if not self:isLiming(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Liming - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isLiming(job) then return info(self,job) end
    return string.format('Liming - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nLime charged as used; one application per booking.\nFuel / DEF so far: %s\n%s',
        tostring(job.fieldName),tostring(job.state),
        job.limingCompletion~=nil and string.format('Limed: %.0f%%',job.limingCompletion*100) or 'Coverage awaiting first reading',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isLiming(row.record) then
            text=text:gsub('Harvesting','Liming'):gsub('Progress pending','Liming coverage pending')
            if row.record.limingCompletion~=nil then text=text:gsub('Liming coverage pending',string.format('Limed: %.0f%%%%',row.record.limingCompletion*100)) end
            text='Liming | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isLiming(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Liming | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Liming'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            if r.limingCompletion~=nil then text=text:gsub('Coverage awaiting first reading',string.format('Limed: %.0f%%%%',r.limingCompletion*100)) end
            self.detailText:setText(text)
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isLiming(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Liming - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nLiming shares the two crew slots with the other fieldwork services.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isLiming(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End liming on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and lime spreader will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End liming')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local liming=self:isLiming(self.activeJob)
        local text=original(self,...)
        if liming and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and lime spreader'):gsub('contractor harvester','tractor and lime spreader') end
        return text
    end
end

-- Match hitch types explicitly: GIANTS compatibility tests restrictions only.
function root:attachLimingSpreader(job)
    local tractor,tool=job.combine,job.header
    local spec=tractor.spec_attacherJoints
    if spec==nil or tool.getInputAttacherJoints==nil or AttacherJoints==nil then return false,'Lime spreader attachment data is unavailable.' end
    local inputs=tool:getInputAttacherJoints()
    local function valid(joint,input)
        return joint~=nil and input~=nil and joint.jointType==AttacherJoints.JOINTTYPE_TRAILERLOW
            and joint.jointType==input.jointType and joint.attacherJointDirection==-1
    end
    for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            if valid(spec.attacherJoints[impl.jointDescIndex],inputs[impl.inputJointDescIndex]) then return true end
            return false,'Lime spreader is attached to an incompatible hitch. Equipment retained.'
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
                return false,'Lime spreader attachment was not confirmed.'
            end
        end
    end
    return false,'No compatible rear hitch is available for the lime spreader.'
end
function root:getLimingMaterialPrice()
    local mission=g_currentMission
    if mission==nil or mission.economyManager==nil or FillType==nil then return nil end
    local price=mission.economyManager:getCostPerLiter(FillType.LIME)
    return type(price)=='number' and price==price and price>=0 and price<math.huge and price or nil
end
function root:topUpLimingMaterial(job)
    if self:getLimingMaterialPrice()==nil then return false,'Lime price is unavailable. Equipment retained.' end
    local tool=job.header;local spec=tool~=nil and tool.spec_sprayer or nil
    if spec==nil or tool.addFillUnitFillLevel==nil then return false,'Lime spreader fill data is unavailable.' end
    local unit=spec.fillUnitIndex
    if not tool:getFillUnitAllowsFillType(unit,FillType.LIME) then return false,'Selected fill unit cannot accept lime.' end
    local capacity,level=tool:getFillUnitCapacity(unit),tool:getFillUnitFillLevel(unit)
    if level>0 and tool:getFillUnitFillType(unit)~=FillType.LIME then return false,'Spreader contains the wrong material. Equipment retained.' end
    if capacity==nil or capacity<=0 then return false,'Lime spreader has no usable lime capacity.' end
    if level<capacity*0.25 then
        tool:addFillUnitFillLevel(job.farmId,unit,capacity-level,FillType.LIME,ToolType.UNDEFINED)
        if tool:getFillUnitFillLevel(unit)<=level then return false,'Lime supply could not be replenished. Equipment retained.' end
    end
    return true
end
function root:configureLimingSpreader(job)
    local tool=job.header;local spec=tool~=nil and tool.spec_sprayer or nil
    if spec==nil or tool.addFillUnitFillLevel==nil then return false,'Lime spreader data is unavailable.' end
    if self:getLimingMaterialPrice()==nil then return false,'Lime price is unavailable. Equipment retained.' end
    if tool.chLimingBillingJob~=job then
        local original=tool.chLimingOriginalFill or tool.addFillUnitFillLevel
        tool.chLimingOriginalFill=original;tool.chLimingBillingJob=job
        local owner=self
        tool.addFillUnitFillLevel=function(vehicle,farmId,unit,delta,fillType,...)
            local bill=owner.activeJob==job and job.state=='RUNNING' and unit==spec.fillUnitIndex
                and delta<0 and fillType==FillType.LIME and vehicle:getIsAIActive()
            local before=bill and vehicle:getFillUnitFillLevel(unit) or 0
            local result=original(vehicle,farmId,unit,delta,fillType,...)
            if bill then
                local used=math.max(0,before-vehicle:getFillUnitFillLevel(unit))
                -- Native auto-buy clears sprayVehicle and bills itself. Bill actual tank consumption
                -- immediately, so reload never re-bills paid lime or free top-ups.
                local cost=used*(owner:getLimingMaterialPrice() or 0)
                if cost>0 then g_currentMission:addMoney(-cost,job.farmId,MoneyType.PURCHASE_FERTILIZER,true,true) end
            end
            return result
        end
    end
    local supplied,reason=self:topUpLimingMaterial(job)
    if not supplied then return false,reason end
    local active=tool.getActiveSprayType~=nil and tool:getActiveSprayType() or nil
    if active==nil or active.usageScale==nil or active.usageScale.workingWidth~=12 then
        return false,'The Bredal spreader could not select its 12 m lime mode. Equipment retained.'
    end
    return true
end
local limingQuote=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    local text=limingQuote(self,q)
    if not self:isLiming(q) then return text end
    local rate=self:getLimingMaterialPrice()
    local spray=g_sprayTypeManager~=nil and g_sprayTypeManager:getSprayTypeByFillTypeIndex(FillType.LIME) or nil
    local multiplier=g_currentMission.missionInfo.helperBuyFertilizer and 1.5 or 1
    -- Native usage: litres/second * speed(km/h) * width. Area/hectare cancels
    -- speed and width at working speed; overlap/turns can increase actual use.
    local estimate=rate~=nil and spray~=nil and self:formatMoney(rate*spray.litersPerSecond*36000*(q.areaHa or 0)*multiplier) or 'unavailable'
    return text:gsub('TOTAL:', 'SERVICE TOTAL:'):gsub('Confirm booking%?',function()
        return 'Estimated lime cost: '..estimate..(' (additional)\nLime charged as used at game prices. Helper auto-buy includes the game surcharge when enabled. Actual use varies '
            .. 'with overlap and turns.\nOne application; fuel / DEF also additional.\n\nConfirm booking?')
    end)
end
local pendingLiming=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(record,cancel)
    local text=pendingLiming(self,record,cancel)
    if self:isLiming(record) then text=text..'\nLime charged as used; one application per booking.' end
    return text
end
