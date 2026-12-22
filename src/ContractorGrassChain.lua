-- Stage identity is encoded in registered package IDs, using the existing
-- booking/active/secondary-worker persistence codecs without a second queue.
local root=ContractorHarvesting
local stages={'mowing','windrowing','baling'}
local names={'Mowing','Windrowing','Baling'}
for index,id in ipairs(stages) do
    local package={}
    for key,value in pairs(root.HARVESTER_PACKAGES[id]) do package[key]=value end
    package.id='grasschain'..index
    package.title='Grass baling '..index..'/3 - '..package.title
    package.grassChainStage=index
    root.HARVESTER_PACKAGES[package.id]=package
end
-- Existing stage-2 saves retain their Krone identity. New handovers use
-- the centre-delivery rake through the same tested windrowing service.
local central={}
for key,value in pairs(root.HARVESTER_PACKAGES.windrowingcentral) do central[key]=value end
central.id='grasscentral2';central.grassChainStage=2
central.title='Grass baling 2/3 - '..central.title
root.HARVESTER_PACKAGES.grasscentral2=central
local front={}
for key,value in pairs(root.HARVESTER_PACKAGES.mowingfront) do front[key]=value end
front.id='grassfront1';front.grassChainStage=1
front.title='Grass baling 1/3 - '..front.title
root.HARVESTER_PACKAGES.grassfront1=front
local wide={}
for key,value in pairs(root.HARVESTER_PACKAGES.mowingwide) do wide[key]=value end
wide.id='grasswide1';wide.grassChainStage=1
wide.title='Grass baling 1/3 - '..wide.title
root.HARVESTER_PACKAGES.grasswide1=wide
function root:getGrassChainStage(record)
    local package=record~=nil and self:getHarvesterPackage(record.harvesterPackageId) or nil
    return package~=nil and package.grassChainStage or nil
end
function root:getGrassChainBase(record,first)
    local total=0
    for i=first,3 do
        local p=self.HARVESTER_PACKAGES[stages[i]]
        total=total+p.calloutFee+p.ratePerHa*(record.areaHa or 0)
    end
    return total
end
function root:getGrassChainUnusedValue(record)
    local stage=self:getGrassChainStage(record)
    if stage==nil or stage==3 then return 0 end
    return (record.price or record.basePrice or 0)*self:getGrassChainBase(record,stage+1)/self:getGrassChainBase(record,stage)
end
local identity=root.ensureWorkOrderIdentity
function root:ensureWorkOrderIdentity(record,source)
    identity(self,record,source)
    local stage=self:getGrassChainStage(record)
    if stage~=nil then record.operationId=string.format('%d:%d',record.workOrderId,stage) end
end
function root:showGrassChainStep()
    local s=self.contractorUiSelection
    if s==nil then return end
    local ok,reason=self:canMowField(self:getFieldByIdOrIndex(s.fieldId))
    if not ok then self:showContractorUiMessage(reason);self.contractorUiSelection=nil;return end
    self:showMowingEquipmentStep(true)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local q,reason=build(self,...)
    if self:getGrassChainStage(q)==1 then
        q.baseHarvesting=self:getGrassChainBase(q,1)
        q.startPremium=q.baseHarvesting*((q.startOption.premiumMultiplier or 1)-1)
        q.price=q.baseHarvesting+q.startPremium
    end
    return q,reason
end
local quote=root.getQuoteDialogText
function root:getQuoteDialogText(q)
    if self:getGrassChainStage(q)==nil then return quote(self,q) end
    local now=self:getAppointmentClock()
    local arrival=q.appointmentAt~=nil and self:getAppointmentLabel(q.appointmentAt) or (now~=nil and self:getAppointmentLabel(now+(q.delayMs or 0)) or self:getEstimatedStartTimeText(q.delayMs))
    return string.format(('Grass baling - %s / %.2f ha\n%s\nMowing > Windrowing > Square baling\n\nFirst arrival: %s\nAttendance: %s\nAll three stages: '
        .. '%s\nAttendance premium: %s\nTOTAL PAID NOW: %s\n\nEquipment changes automatically after each successful stage. One crew slot is used '
        .. 'throughout. Fuel / DEF is charged after each stage.\nUnstarted later stages are refunded if you end early.\n\nBaling follows '
        .. 'recorded windrow waypoints, with progress saved between sessions. At the end choose Manual cleanup or Finish and unload. Bales stay '
        .. 'on the field; no wrapping, collection or tedding.\n\nConfirm booking?'),tostring(q.fieldName),q.areaHa or 0,
        self:getHarvesterPackage(q.harvesterPackageId).title,arrival,q.startOption.title,self:formatMoney(q.baseHarvesting),self:formatMoney(q.startPremium),self:formatMoney(q.price))
end
function root:advanceGrassChain(job)
    local stage=self:getGrassChainStage(job)
    if stage==nil or stage>=3 or job~=self.activeJob or self.activeBooking~=nil then return false end
    local nextId=stage==1 and 'grasscentral2' or 'grasschain3'
    local p=self:getHarvesterPackage(nextId)
    local remaining=self:getGrassChainUnusedValue(job)
    -- A new record prevents callbacks from the old fleet claiming the new stage.
    local booking={}
    for _,key in ipairs({'bookingId','workOrderId','fieldIdOrIndex','fieldName','farmId','areaHa','startOptionId','startOption'}) do booking[key]=job[key] end
    booking.bookingId=self.nextBookingId;self.nextBookingId=self.nextBookingId+1
    booking.field=job.field;booking.harvesterPackageId=nextId;booking.harvesterPackage=p;booking.serviceType=p.serviceType
    booking.price=remaining;booking.basePrice=remaining;booking.baseHarvesting=self:getGrassChainBase(job,stage+1)
    booking.startPremium=remaining-booking.baseHarvesting
    booking.strawMode='chop';booking.strawCharge=0;booking.supportPackageId='none';booking.supportPackage=self:getSupportEquipmentPackage('none');booking.supportCharge=0
    booking.workSpeedId='standard';booking.workSpeedOption=self:getWorkSpeedOption('standard');booking.workSpeedKmh=10;booking.workSpeedPremium=0
    booking.delayMs=0;booking.baseDelayMs=0;booking.remainingDelayMs=0;booking.lastDayTime=self:getCurrentDayTimeMs()
    self:ensureWorkOrderIdentity(booking)
    local fuel=self:chargeContractorFuel(job) or 0
    self:cleanupActiveJob(true,job)
    self.activeBooking=booking
    self:refreshWorkOrders()
    self:showContractorUiMessage(string.format('Grass baling - %s: %s finished. %s is next. Remaining prepaid work: %s. Fuel / DEF for this stage: %s.',
        tostring(job.fieldName),names[stage],names[stage+1],self:formatMoney(remaining),self:formatMoney(fuel)))
    return true
end
-- Old builds must reject a linked order, including stage 1, rather than load
-- its unknown package as harvesting and silently drop the remaining stages.
local save=root.savePersistenceToXML
function root:savePersistenceToXML(xml,key)
    local result=save(self,xml,key)
    if not result then return result end
    self:refreshWorkOrders()
    for _,order in pairs(self.workOrders or {}) do
        if self:getGrassChainStage(order.operations[1].record)~=nil then
            xml:setInt(key..'.grassChain#baseSchema',xml:getInt(key..'.workOrders#schemaVersion'))
            xml:setInt(key..'.workOrders#schemaVersion',6)
            break
        end
    end
    return result
end
local previousLoadPersistenceFromXML=root.loadPersistenceFromXML
function root:loadPersistenceFromXML(xml,key)
    if xml==nil or key==nil or xml:getInt(key..'.workOrders#schemaVersion')~=6 then return previousLoadPersistenceFromXML(self,xml,key) end
    local base=xml:getInt(key..'.grassChain#baseSchema')
    if base~=2 and base~=3 and base~=5 then self.persistenceRecoveryError='Invalid grass-work save envelope';return end
    local proxy=setmetatable({getInt=function(_,name,default)
        if name==key..'.workOrders#schemaVersion' then return base end
        return xml:getInt(name,default)
    end},{__index=function(_,name)
        if type(xml[name])=='function' then return function(_,...)return xml[name](xml,...)end end
        return xml[name]
    end})
    return previousLoadPersistenceFromXML(self,proxy,key)
end
for _,method in ipairs({'confirmEndActiveJobFromUi','confirmCancelActiveJobFromUi'}) do
    local original=root[method]
    local command=method=='confirmEndActiveJobFromUi' and 'consoleCommandEndContractor' or 'consoleCommandCancelContractor'
    root[method]=function(self,id)
        local record=self.activeJob
        if self:getGrassChainStage(record)==nil then return original(self,id) end
        local order=self:getWorkOrderForCommand(id)
        if order==nil or order.operations[1].record~=record then return end
        local function act(target,yes)
            if yes and target.activeJob==record then target:showContractorUiMessage(target[command](target)) end
        end
        local text='End this grass-baling order? No later stages will start. Unstarted later stages refunded: '..self:formatMoney(self:getGrassChainUnusedValue(record))
            ..'. The current stage stays paid. Baling equipment unloads before collection.'
        if YesNoDialog~=nil and YesNoDialog.show~=nil then YesNoDialog.show(act,self,text,'End grass-baling order')
        else act(self,true) end
    end
end
for _,method in ipairs({'finishMowing','finishWindrowing'}) do
    local original=root[method]
    root[method]=function(self,job)
        if self:getGrassChainStage(job)~=nil then return self:advanceGrassChain(job) end
        return original(self,job)
    end
end
-- Only explicit player end/cancel refunds later stages. Arrival failures already
-- refund the remaining prepaid balance through the existing booking lifecycle.
for _,method in ipairs({'consoleCommandEndContractor','consoleCommandCancelContractor'}) do
    local original=root[method]
    root[method]=function(self,...)
        local job=self.activeJob
        local refund=self:getGrassChainUnusedValue(job)
        local text=original(self,...)
        if refund>0 and self.activeJob~=job then
            self:chargeFarm(job.farmId,-refund,nil,job,"refund")
            text=text..' Unstarted grass-work stages refunded: '..self:formatMoney(refund)..'.'
        end
        return text
    end
end
local cancellation=root.getBookingCancellationQuote
function root:getBookingCancellationQuote(booking)
    local result=cancellation(self,booking)
    if self:getGrassChainStage(booking)~=nil then
        local unused=self:getGrassChainUnusedValue(booking)
        -- Normal cancellation terms apply only to the next stage, never stages
        -- which cannot yet begin. Blocked bookings retain the full-refund rule.
        if result.cancellationFee>0 then
            result.cancellationFee=math.max(0,(result.invoiceValue-unused)*0.25)
            result.refund=result.invoiceValue-result.cancellationFee
        end
    end
    return result
end
function root:getGrassChainStatus(record)
    local stage=self:getGrassChainStage(record)
    if stage==nil then return '' end
    return string.format(('Grass baling | Stage %d/3: %s\nMowing > Windrowing > Baling\nCurrent and later work prepaid: %s\nUnstarted later stages refundable: '
        .. '%s\nFuel / DEF charged separately per stage.'),stage,names[stage],self:formatMoney(record.price or 0),self:formatMoney(self:getGrassChainUnusedValue(record)))
end
for _,method in ipairs({'getActiveContractDialogText','getPendingBookingDialogText'}) do
    local original=root[method]
    root[method]=function(self,record,...)
        local text=original(self,record,...)
        if self:getGrassChainStage(record)~=nil then text=self:getGrassChainStatus(record)..'\n\n'..text end
        return text
    end
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        local text=rowText(self,row)
        local stage=self.kind~='hires' and self.manager:getGrassChainStage(row.record) or nil
        if stage~=nil then text='Grass chain '..stage..'/3 | '..text end
        return text
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        local row=self.selectedRow
        if self.kind~='hires' and row~=nil and self.manager:getGrassChainStage(row.record)~=nil then
            self.detailTitle:setText('Grass baling | '..tostring(row.record.fieldName))
            self.detailText:setText(self.manager:getGrassChainStatus(row.record)..'\n\n'..self.detailText.text)
        end
    end
end
