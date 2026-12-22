-- Ploughing uses the common booking/vehicle codecs, but never the harvest runtime.
-- combine/header are compatibility slots for the powered vehicle and its tool.
local root=ContractorHarvesting
local Service={id='PLOUGHING'}
local package={id='ploughing',title='Ploughing - John Deere 7R + Pottinger 4.2 m',serviceType='ploughing',
    combineXml='data/vehicles/johnDeere/series7R/series7R.xml',headerXml='data/vehicles/poettinger/servoT6000Plus/servoT6000Plus.xml',
    calloutFee=800,ratePerHa=480}
root.HARVESTER_PACKAGES.ploughing=package
root.HARVESTER_PACKAGES.ploughinglarge={id='ploughinglarge',title='Large ploughing - John Deere 8R + Lemken 4.9 m',serviceType='ploughing',
    combineXml='data/vehicles/johnDeere/series8R/series8R.xml',headerXml='data/vehicles/lemken/titan18/titan18.xml',calloutFee=1100,ratePerHa=620}
function root:isPloughing(record) return record~=nil and (record.harvesterPackageId=='ploughing' or record.harvesterPackageId=='ploughinglarge') end
local getService=root.getOperationService
local common=getService(root,{harvesterPackageId='small'})
function root:getOperationService(record)
    if self:isPloughing(record) then return Service end
    return getService(self,record)
end
function root:canPloughField(field)
    if field==nil or field.getFieldState==nil or PlowMission==nil then return false,'Field state is unavailable for ploughing.' end
    if not PlowMission.isAvailableForField(field,nil) then
        return false,'Ploughing currently requires a harvested or withered arable field that needs ploughing. Growing crops and grass are not eligible.'
    end
    return true
end
function Service.book(self,quote)
    local ok,reason=self:canPloughField(self:getFieldByIdOrIndex(quote.fieldIdOrIndex))
    if not ok then return reason..' No payment taken.' end
    return common.book(self,quote)
end
function Service.start(self,booking)
    local ok,reason=self:canPloughField(self:getFieldByIdOrIndex(booking.fieldIdOrIndex))
    if not ok then booking.blockedReason=reason..' Booking retained; restore field eligibility or cancel.';return false end
    return common.start(self,booking)
end
-- Use the native plough-mission ground filter; this is a read-only density query.
function root:getPloughingCompletion(job)
    if job.ploughingModifier==nil then
        if job.field==nil or job.field.getDensityMapPolygon==nil or g_currentMission==nil
            or g_currentMission.fieldGroundSystem==nil or DensityMapModifier==nil then return nil end
        local id,first,count=g_currentMission.fieldGroundSystem:getDensityMapData(FieldDensityMap.GROUND_TYPE)
        local modifier=DensityMapModifier.new(id,first,count,g_terrainNode)
        local filter=DensityMapFilter.new(modifier)
        filter:setValueCompareParams(DensityValueCompareType.EQUAL, FieldGroundType.getValueByType(FieldGroundType.PLOWED))
        job.field:getDensityMapPolygon():applyToModifier(modifier)
        job.ploughingModifier=modifier;job.ploughingFilter=filter
    end
    local _,done,total=job.ploughingModifier:executeGet(job.ploughingFilter)
    if total==nil or total<=0 then return nil end
    local ratio=math.max(0,math.min(1,done/total))
    job.ploughingCompletion=ratio
    -- Reuse the existing persisted progress baseline/observation fields by service.
    if job.initialHarvestCompletion==nil or job.initialHarvestCompletion<0 then job.initialHarvestCompletion=ratio end
    if ratio>job.initialHarvestCompletion+0.001 then job.harvestObserved=true end
    return ratio
end
-- Native compatibility checks restrictions; its caller must also check joint types.
function root:attachPloughToRearLinkage(job)
    local tractor,tool=job.combine,job.header
    local spec=tractor.spec_attacherJoints
    if spec==nil or tool.getInputAttacherJoints==nil or AttacherJoints==nil then
        return false,'Plough attachment data is unavailable.'
    end
    local function valid(joint,input)
        return joint~=nil and input~=nil and joint.jointType==AttacherJoints.JOINTTYPE_IMPLEMENT
            and input.jointType==joint.jointType and joint.attacherJointDirection==-1
            and joint.allowsLowering==true
    end
    local inputs=tool:getInputAttacherJoints()
    for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            if valid(spec.attacherJoints[impl.jointDescIndex],inputs[impl.inputJointDescIndex]) then return true end
            return false,'Plough is attached to a hitch that cannot lower it. End this old booking and book a fresh plough crew with the updated attachment setup.'
        end
    end
    for jointIndex,joint in ipairs(spec.attacherJoints) do
        for inputIndex,input in ipairs(inputs) do
            if valid(joint,input) and (tractor.getImplementByJointDescIndex==nil or tractor:getImplementByJointDescIndex(jointIndex)==nil)
                and AttacherJoints.getAttacherJointCompatibility~=nil
                and AttacherJoints.getAttacherJointCompatibility(tractor,joint,tool,input) then
                self:prepareManualAttachForScriptedAttach(tool)
                tractor:attachImplement(tool,inputIndex,jointIndex,true,nil,false,true,true)
                self:connectManualAttachSystems(tractor,tool,jointIndex,inputIndex)
                for _,impl in ipairs(tractor:getAttachedImplements() or {}) do
                    if impl.object==tool and impl.jointDescIndex==jointIndex then
                        Logging.info('[ContractorHarvesting][PloughAttach] operation=%s rearJoint=%s input=%s lowerable=true',tostring(job.operationId),tostring(jointIndex),tostring(inputIndex))
                        return true
                    end
                end
                return false,'Plough attachment was not confirmed. Equipment retained.'
            end
        end
    end
    return false,'No compatible rear lowering linkage available for this plough. Equipment retained.'
end
function root:preparePloughing(job)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return false,'Ploughing equipment is missing.' end
    local attached,reason=self:attachPloughToRearLinkage(job)
    if not attached then return false,reason end
    -- Keep the hired plough within existing fields; native AI owns rotation and lowering.
    if tool.setPlowLimitToField~=nil then tool:setPlowLimitToField(true,true) end
    if tractor.startMotor~=nil then tractor:startMotor() end
    if tool.setFoldState~=nil then tool:setFoldState(tool.spec_foldable~=nil and tool.spec_foldable.turnOnFoldDirection or -1,true) end
    self:applyContractorWorkSpeed(job)
    return true
end
function root:startPloughingAI(job)
    if job~=self.activeJob then return false,'Work order is no longer active.' end
    local ok,reason=self:preparePloughing(job)
    if not ok then return false,reason end
    if job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then return false,'Plough is still unfolding. Wait for it to finish, then retry.' end
    local completion=self:getPloughingCompletion(job)
    if completion==nil then return false,'Unable to read ploughed field coverage. Equipment retained.' end
    self:stopContractorAIJob(job)
    -- Initialize native settings only after attachment, when the true tool width is known.
    local tractor,tool=job.combine,job.header
    if tractor.initializeLoadedAIModeUserSettings~=nil then tractor:initializeLoadedAIModeUserSettings() end
    local settings=tractor.getAIModeFieldCourseSettings~=nil and tractor:getAIModeFieldCourseSettings() or nil
    if settings~=nil then
        settings.headlandsFirst=false
        settings.workInitialSegment=true
        if tractor.setAIModeFieldCourseSettings~=nil then tractor:setAIModeFieldCourseSettings(settings) end
    end
    -- Prepare the implement's own lower animation; native AI still owns the hitch,
    -- start-line events and reversible-plough rotation at the beginning of work.
    if tool.getAllowsLowering~=nil and tool:getAllowsLowering() and tool.setLowered~=nil then tool:setLowered(true) end
    if tool.setIsTurnedOn~=nil then tool:setIsTurnedOn(true,true) end
    self:logPloughWorkState(job,'startup')
    ok,reason=self:startFieldworkAI(job.combine,job.field,job.farmId,job)
    if ok then job.state='RUNNING';job.pausedReason=nil;job.lastPloughingCheck=g_time or 0 end
    return ok,reason
end
-- Report state rather than treating an accepted lower command as proof of ground contact.
function root:logPloughWorkState(job,phase)
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil then return end
    local function read(object,method,...)
        if object==nil or type(object[method])~='function' then return 'n/a' end
        local ok,value=pcall(object[method],object,...)
        return ok and tostring(value) or 'error'
    end
    local joint
    for _,impl in ipairs(tractor.getAttachedImplements~=nil and tractor:getAttachedImplements() or {}) do
        if impl.object==tool then
            joint=tractor.spec_attacherJoints~=nil and tractor.spec_attacherJoints.attacherJoints[impl.jointDescIndex] or nil
            break
        end
    end
    joint=joint or {}
    local plow=tool.spec_plow or {};local attachable=tool.spec_attachable or {}
    local rotation=plow.rotationPart or {}
    Logging.info(('[ContractorHarvesting][PloughDiag] operation=%s phase=%s inLine=%s activeWork=%s lowered=%s allows=%s hitchAllows=%s moveDown=%s '
        .. 'moving=%s alpha=%s upper=%s lower=%s fold=%s lowerAnim=%s rotation=%s rotating=%s coverage=%s'),
        tostring(job.operationId),phase,read(tool,'getIsAIImplementInLine'),read(tractor,'getIsFieldWorkActive'),
        read(tool,'getIsLowered',false),read(tool,'getAllowsLowering'),tostring(joint.allowsLowering),tostring(joint.moveDown),
        tostring(joint.isMoving),tostring(joint.moveAlpha),tostring(joint.upperAlpha),tostring(joint.lowerAlpha),
        read(tool,'getFoldAnimTime'),attachable.lowerAnimation~=nil and read(tool,'getAnimationTime',attachable.lowerAnimation) or 'n/a',
        rotation.turnAnimation~=nil and read(tool,'getAnimationTime',rotation.turnAnimation) or 'n/a',
        rotation.turnAnimation~=nil and read(tool,'getIsAnimationPlaying',rotation.turnAnimation) or 'n/a',tostring(job.ploughingCompletion))
end
-- Repair a missed lower request only while native AI says this tool is in a work line.
-- Never lower during transport/turns or bypass the plough's fold/rotation interlocks.
function root:updatePloughLowering(job, now)
    if job~=self.activeJob or job.state~='RUNNING' or not self:isPloughing(job) then return end
    local tractor,tool=job.combine,job.header
    if tractor==nil or tool==nil or tractor.getIsAIActive==nil or not tractor:getIsAIActive()
        or tool.getIsAIImplementInLine==nil or not tool:getIsAIImplementInLine() then return end
    if now<(job.nextPloughLowerCheck or 0) then return end
    job.nextPloughLowerCheck=now+1000
    if tool.getIsLowered==nil or tool.getAllowsLowering==nil or not tool:getAllowsLowering()
        or (tool.getIsUnfolded~=nil and not tool:getIsUnfolded()) then return end
    local attachable=tool.spec_attachable
    if attachable~=nil and attachable.lowerAnimation~=nil and tool.getIsAnimationPlaying~=nil
        and tool:getIsAnimationPlaying(attachable.lowerAnimation) then return end
    local lowerAnimationPending=attachable~=nil and attachable.lowerAnimation~=nil
        and tool.getAnimationTime~=nil and tool:getAnimationTime(attachable.lowerAnimation)<0.999
    if tool:getIsLowered(false) and not lowerAnimationPending then return end
    if tractor.getAttachedImplements==nil or tractor.setJointMoveDown==nil then return end
    for _,implement in ipairs(tractor:getAttachedImplements() or {}) do
        if implement.object==tool and implement.jointDescIndex~=nil then
            tractor:setJointMoveDown(implement.jointDescIndex,true,false)
            -- A lowered hitch can coexist with a missed implement lower-animation event.
            if tool.setLowered~=nil then tool:setLowered(true) end
            if not job.reportedPloughLowerRecovery then
                Logging.info('[ContractorHarvesting] Requested plough lowering for operation %s in native work line',tostring(job.operationId))
                job.reportedPloughLowerRecovery=true
            end
            return
        end
    end
end
function root:finishPloughing(job)
    if job~=self.activeJob then return end
    local fuel=self:chargeContractorFuel(job) or 0
    local message=string.format('Ploughing complete on %s. Equipment collected. Invoice %s; fuel / DEF %s.',
        tostring(job.fieldName),self:formatMoney(job.price or 0),self:formatMoney(fuel))
    self:cleanupActiveJob(true,job)
    self:showContractorUiMessage(message)
end
function Service.update(self,job,dt)
    if job~=self.activeJob then return end
    if job.currentAIJob~=nil then self:disableAIJobCost(job.currentAIJob) end
    local now=g_time or 0
    if job.state=='LOADED' then
        local ok,reason=self:preparePloughing(job)
        if not ok then self:pauseContractorJob(job,reason);return end
        job.state='PREPARING';job.startAfter=now+self.PREPARE_DELAY_MS
    elseif job.state=='PREPARING' and now>=(job.startAfter or 0) then
        if job.header~=nil and job.header.getIsUnfolded~=nil and not job.header:getIsUnfolded() then
            if now-(job.startAfter or now)>30000 then self:pauseContractorJob(job,'Plough could not finish unfolding. Check clearance, then retry.') end
            return
        end
        local ok,reason=self:startPloughingAI(job)
        if not ok then self:pauseContractorJob(job,reason) end
    elseif job.state=='RUNNING' then
        if now>=(job.nextPloughDiagnostic or 0) then self:logPloughWorkState(job,'working');job.nextPloughDiagnostic=now+15000 end
        self:updatePloughLowering(job,now)
        local active=job.combine~=nil and job.combine.getIsAIActive~=nil and job.combine:getIsAIActive()
        if not active and now-(job.aiStartRequestedAt or now)<10000 and job.lastAIStopReason==nil then return end
        if not active or now-(job.lastPloughingCheck or 0)>=10000 then
            job.lastPloughingCheck=now
            local completion=self:getPloughingCompletion(job)
            if not active then
                if completion~=nil and completion>=0.98 and job.harvestObserved then self:finishPloughing(job)
                else self:pauseContractorJob(job,job.lastAIStopReason or 'Ploughing stopped before field completion was verified. Check the field and equipment, then retry.') end
            end
        end
    end
end
local spawn=root.spawnContractorVehicles
function root:spawnContractorVehicles(job)
    if not self:isPloughing(job) then return spawn(self,job) end
    local x,z,angle=self:getSpawnPositionForField(job.field)
    if x==nil or z==nil or VehicleLoadingData==nil then return false,'Ploughing spawn position or vehicle loader unavailable.' end
    local package=self:getHarvesterPackage(job.harvesterPackageId)
    local base={x=x,z=z,angle=angle or 0,source='ploughing field arrival'}
    local tractor=self:getOffsetSpawn(base,-6,0)
    local tool=self:getOffsetSpawn(base,-12,0)
    job.pendingLoads=2
    local ok,reason=self:loadVehicle(package.combineXml,tractor.x,tractor.z,tractor.angle,'combine',nil,base.source,job)
    if not ok then return false,reason end
    return self:loadVehicle(package.headerXml,tool.x,tool.z,tool.angle,'header',nil,base.source,job)
end
local restart=root.restartFieldwork
function root:restartFieldwork(job,reason)
    if self:isPloughing(job) then local owner=self.workerOwner==nil and self:getWorkerForSubject(job) or self;return owner:startPloughingAI(job) end
    return restart(self,job,reason)
end
local initialise=root.initialiseHarvestProgress
function root:initialiseHarvestProgress(job)
    if self:isPloughing(job) then return self:getPloughingCompletion(job)~=nil end
    return initialise(self,job)
end
function root:showPloughingEquipmentStep()
    local ids={'ploughing','ploughinglarge'}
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
    end,'Choose a ploughing package. Fuel / DEF is charged after work. Attendance premiums are shown later in the quote.','Ploughing equipment',labels)
end
local speedStep=root.showContractorUiWorkSpeedStep
function root:showContractorUiWorkSpeedStep()
    if self:isPloughing(self.contractorUiSelection) then self:showContractorUiQuoteStep();return end
    return speedStep(self)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:isPloughing(q) then
        local ok,why=self:canPloughField(self:getFieldByIdOrIndex(q.fieldIdOrIndex))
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
    if not self:isPloughing(q) then return quoteText(self,q) end
    local package=self:getHarvesterPackage(q.harvesterPackageId)
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Ploughing - %s / %.2f ha\n%s\nWork speed: 10 km/h\n\nAttendance: %s\nArrival: %s\nUp to two crews; arrival depends on worker '
        .. 'availability.\n\nCallout %s + %s/ha\nAttendance premium: %s\nTOTAL: %s\nFuel / DEF charged after work.\n\nConfirm booking?'),
        tostring(q.fieldName),q.areaHa or 0,package.title,q.startOption.title,arrival,self:formatMoney(package.calloutFee),self:formatMoney(package.ratePerHa),
            self:formatMoney(q.startPremium or 0),self:formatMoney(q.price))
end
local info=root.getActiveContractDialogText
function root:getActiveContractDialogText(job)
    if not self:isPloughing(job) then return info(self,job) end
    return string.format('Ploughing - %s\nStatus: %s\n%s\nEquipment: %s\nService charge: %s\nFuel / DEF so far: %s\n%s',tostring(job.fieldName),tostring(job.state),
        job.ploughingCompletion~=nil and string.format('Ploughed: %.0f%%',job.ploughingCompletion*100) or 'Coverage awaiting first reading',
        self:getHarvesterPackage(job.harvesterPackageId).title,self:formatMoney(job.price or 0),self:formatMoney(job.fuelCharge or 0),job.pausedReason or '')
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        if self.kind~='hires' and self.manager:isPloughing(row.record) then
            text=text:gsub('Harvesting','Ploughing'):gsub('Progress pending','Ploughing coverage pending')
            if row.record.ploughingCompletion~=nil then text=text:gsub('Ploughing coverage pending',string.format('Ploughed: %.0f%%%%',row.record.ploughingCompletion*100)) end
            text='Ploughing | '..text
        end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind~='hires' and self.selectedRow~=nil and self.manager:isPloughing(self.selectedRow.record) then
            local r=self.selectedRow.record
            self.detailTitle:setText('Ploughing | '..tostring(r.fieldName))
            local text=self.detailText.text:gsub('Harvesting','Ploughing'):gsub('Harvester:','Equipment:'):gsub('Progress pending','Coverage awaiting first reading')
            if r.ploughingCompletion~=nil then text=text:gsub('Coverage awaiting first reading',string.format('Ploughed: %.0f%%%%',r.ploughingCompletion*100)) end
            self.detailText:setText(text)
        end
    end
end
-- Keep management wording specific to the service while retaining existing charges.
local pendingText=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,includeCancellation)
    if not self:isPloughing(booking) then return pendingText(self,booking,includeCancellation) end
    local status=self:getAppointmentStatus(booking) or ('Due in '..self:formatDuration(booking.remainingDelayMs or 0))
    local text=string.format('Ploughing - %s\n%s\n10 km/h; no support trailer required.\n\n%s\n\nService charge: %s\nPloughing can share the two crew slots with harvesting and cultivation.',
        tostring(booking.fieldName),self:getHarvesterPackage(booking.harvesterPackageId).title,status,self:formatMoney(booking.price or 0))
    if includeCancellation then
        local q=self:getBookingCancellationQuote(booking)
        text=text..'\n\nCancellation charge: '..self:formatMoney(q.cancellationFee)..'\nRefund: '..self:formatMoney(q.refund)..'\n\nCancel this booking?'
    end
    return text
end
local confirmEnd=root.confirmEndActiveJobFromUi
function root:confirmEndActiveJobFromUi(id)
    if not self:isPloughing(self.activeJob) then return confirmEnd(self,id) end
    local order=self:getWorkOrderForCommand(id)
    if order==nil or order.operations[1].record~=self.activeJob then return end
    local text='End ploughing on '..tostring(self.activeJob.fieldName)
        ..'? The tractor and plough will be collected. The service charge remains due or paid; no cancellation or final fuel / DEF charge will be added.'
    if YesNoDialog~=nil and YesNoDialog.show~=nil then
        YesNoDialog.show(function(target,yes)target:onEndActiveJobDialogYesNo(yes,id)end,self,text,'End ploughing')
    else self:showContractorUiMessage(self:consoleCommandEndWorkOrder(id)) end
end
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local ploughing=self:isPloughing(self.activeJob)
        local text=original(self,...)
        if ploughing and type(text)=='string' then text=text:gsub('contractor harvesting equipment','tractor and plough'):gsub('contractor harvester','tractor and plough') end
        return text
    end
end
