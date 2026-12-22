-- Appointments extend booking time and presentation only. Harvest execution is unchanged.
local root=ContractorHarvesting
local DAY,HOUR=86400000,3600000
function root:getAppointmentClock()
    local env=g_currentMission~=nil and g_currentMission.environment or nil
    if env==nil or env.currentMonotonicDay==nil then return nil end
    return env.currentMonotonicDay*DAY+(env.dayTime or 0)
end
function root:getAppointmentLabel(at)
    local now=self:getAppointmentClock()
    local days=now~=nil and math.floor(at/DAY)-math.floor(now/DAY) or 0
    local day=days==0 and 'Today' or (days==1 and 'Tomorrow' or (days>0 and ('In '..days..' days') or (math.abs(days)..' days ago')))
    local minute=math.floor((at%DAY)/60000)
    return string.format('%s at %02d:%02d',day,math.floor(minute/60),minute%60)
end
function root:getAppointmentStatus(booking)
    local at,now=booking.appointmentAt,self:getAppointmentClock()
    if at==nil or now==nil then return nil end
    local text=self:getAppointmentLabel(at)
    if now>=at then
        text=text..' | '..(now-at>=60000 and ('Overdue '..self:formatDuration(now-at)) or 'Due now')
        text=text..'\n'..(booking.blockedReason or (booking.restoredSupportAdoptionPending and 'Recovering saved equipment') or 'Awaiting worker / equipment availability')
    else text=text..' | Scheduled' end
    return text
end
function root:showContractorUiStartStep()
    if self.contractorUiSelection==nil then return end
    self.contractorUiSelection.appointmentAt=nil
    self:showAppointmentDayStep()
end
function root:showAppointmentDayStep()
    local now=self:getAppointmentClock()
    if now==nil then self:showContractorUiMessage('Game calendar is unavailable. Please reopen booking once the game has finished loading.');self.contractorUiSelection=nil;return end
    local start=math.floor(now/DAY)*DAY
    local labels={}
    for day=0,7 do labels[#labels+1]=day==0 and 'Today' or (day==1 and 'Tomorrow' or ('In '..day..' game days')) end
    OptionDialog.show(function(index)
        if index==nil or index<1 or index>8 or self.contractorUiSelection==nil then self.contractorUiSelection=nil;return end
        if index==1 then self:showAppointmentTodayStep(start) else self:showAppointmentHourStep(start+(index-1)*DAY) end
    end,'Choose today or up to 7 game days ahead, then select an arrival time. Attendance windows need one game hour of notice. Today also offers Urgent and Priority.','Appointment day',labels)
end
function root:showAppointmentTodayStep(day)
    local s=self.contractorUiSelection
    if s==nil then return end
    local package=self:getHarvesterPackage(s.harvesterPackageId)
    local multiplier=package~=nil and (package.id=='small' and 0.85 or ((package.id=='large' or package.id=='forage') and 1.20 or 1)) or 1
    local labels={}
    for _,id in ipairs({'emergency','priority'}) do
        local option=self.START_OPTIONS[id]
        labels[#labels+1]=string.format('%s - about %.1f to %.1f game hours (+%d%%)',option.title,option.minHours*multiplier,option.maxHours*multiplier,
            math.floor((option.premiumMultiplier-1)*100+0.5))
    end
    labels[3]='Choose a two-hour attendance window (standard rate)'
    OptionDialog.show(function(index)
        if self.contractorUiSelection~=s then return end
        if index==1 or index==2 then
            s.appointmentAt=nil;s.startOptionId=index==1 and 'emergency' or 'priority'
            self:showContractorUiWorkSpeedStep()
        elseif index==3 then self:showAppointmentHourStep(day)
        else self.contractorUiSelection=nil end
    end,('Urgent and Priority include a promised attendance window and an urgency premium. Contractor-controlled lateness refunds that '
        .. 'premium; weather/access exceptions apply. The quote shows the window and charge before payment.'),'Today - arrival options',labels)
end
function root:showAppointmentHourStep(day)
    local now=self:getAppointmentClock()
    if now==nil or self.contractorUiSelection==nil then return end
    local labels,times={},{}
    for hour=6,20 do
        local at=day+hour*HOUR
        if at>=now+HOUR then times[#times+1]=at;labels[#labels+1]=string.format('%02d:00',hour) end
    end
    if #times==0 then self:showContractorUiMessage('No appointment slots remain on that day. Choose a later day.');self:showAppointmentDayStep();return end
    OptionDialog.show(function(index)
        local at=index~=nil and times[index] or nil
        if at==nil or self.contractorUiSelection==nil then self.contractorUiSelection=nil;return end
        self.contractorUiSelection.appointmentAt=at
        self.contractorUiSelection.startOptionId='standard'
        self:showContractorUiWorkSpeedStep()
    end,'Choose the beginning of a two-hour attendance window. Hired support may be delivered up to one hour beforehand.','Appointment time',labels)
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
    local quote,reason=build(self,...)
    local selection=self.contractorUiSelection
    if quote~=nil and selection~=nil and selection.appointmentAt~=nil then
        local now=self:getAppointmentClock()
        if now==nil or selection.appointmentAt<now+HOUR then return nil,'That slot is now too close. Please choose a new appointment with at least one hour of notice.' end
        quote.appointmentAt=selection.appointmentAt
        quote.delayMs=quote.appointmentAt-now;quote.baseDelayMs=quote.delayMs;quote.daytimeAdjusted=false
    end
    return quote,reason
end
local quoteText=root.getQuoteDialogText
function root:getQuoteDialogText(quote)
    local text=quoteText(self,quote)
    if quote.appointmentAt~=nil then text='Requested appointment: '..self:getAppointmentLabel(quote.appointmentAt)
        ..'\nStandard rate. Start may be delayed by worker or equipment availability.\n\n'..text end
    return text
end
local book=root.createBookingFromQuote
function root:createBookingFromQuote(quote)
    if quote~=nil and quote.appointmentAt~=nil then
        local now=self:getAppointmentClock()
        if now==nil or quote.appointmentAt<now+HOUR then return 'Appointment is now too close. No payment taken; please choose a new slot.' end
        quote.delayMs=quote.appointmentAt-now;quote.baseDelayMs=quote.delayMs
    end
    local nextId=self.nextBookingId
    local result=book(self,quote)
    if quote~=nil and quote.appointmentAt~=nil and self.nextBookingId~=nextId then
        local booking=self:findBooking(nextId)
        if booking~=nil then booking.appointmentAt=quote.appointmentAt end
    end
    return result
end
local refresh=root.refreshBookingRemainingTime
function root:refreshBookingRemainingTime(booking)
    if booking~=nil and booking.appointmentAt~=nil then
        local now=self:getAppointmentClock()
        if now~=nil then booking.remainingDelayMs=math.max(0,booking.appointmentAt-now);booking.lastDayTime=self:getCurrentDayTimeMs();return end
    end
    return refresh(self,booking)
end
local save=root.saveBookingToXML
function root:saveBookingToXML(xml,key,booking,...)
    save(self,xml,key,booking,...)
    if booking~=nil and booking.appointmentAt~=nil then xml:setString(key..'#appointmentAt',string.format('%.0f',booking.appointmentAt)) end
end
local previousLoadBookingFromXML=root.loadBookingFromXML
function root:loadBookingFromXML(xml,key)
    local booking=previousLoadBookingFromXML(self,xml,key)
    if booking~=nil then
        local at=tonumber(xml:getString(key..'#appointmentAt',''))
        if at~=nil and at==at and at>0 and at<math.huge then booking.appointmentAt=at;self:refreshBookingRemainingTime(booking) end
    end
    return booking
end
-- Do not reserve an idle worker days early. Preserve legacy selection when there
-- are no appointments; mixed queues choose the earliest eligible arrival.
local selectNext=root.selectNextBookingIndex
function root:selectNextBookingIndex(withoutSupportOnly)
    local appointments=false
    for _,b in ipairs(self.queuedBookings) do if b.appointmentAt~=nil then appointments=true;break end end
    if not appointments then return selectNext(self,withoutSupportOnly) end
    local best,delay
    for i,b in ipairs(self.queuedBookings) do
        self:refreshBookingRemainingTime(b)
        local left=b.remainingDelayMs or 0
        local eligible=b.appointmentAt==nil or left<=(self:bookingHasSupportPackage(b) and (self.SUPPORT_DELIVERY_LEAD_MS or HOUR) or 0)
        if eligible and (not withoutSupportOnly or self:getBookingSupportId(b)=='none') and self:canDispatchWithCurrentSupport(b) then
            if delay==nil or left<delay then best=i;delay=left end
        end
    end
    return best
end
local pending=root.getPendingBookingDialogText
function root:getPendingBookingDialogText(booking,...)
    local text=pending(self,booking,...)
    local status=self:getAppointmentStatus(booking)
    return status~=nil and ('Appointment: '..status..'\n\n'..text) or text
end
if ContractorOfficeScreen~=nil then
    local screen=ContractorOfficeScreen
    local rowText=screen.rowText
    function screen:rowText(row)
        if self.kind=='bookings' and row.record.appointmentAt~=nil then
            local now=self.manager:getAppointmentClock()
            local state=now~=nil and now>=row.record.appointmentAt and ' | Due / delayed' or ' | Scheduled'
            return tostring(row.record.fieldName or ('Field '..tostring(row.record.fieldIdOrIndex)))..'\n'..self.manager:getAppointmentLabel(row.record.appointmentAt)..state
        end
        return rowText(self,row)
    end
    local details=screen.renderDetails
    function screen:renderDetails()
        details(self)
        if self.kind=='bookings' and self.selectedRow~=nil and self.manager.persistenceRecoveryError==nil then
            local status=self.manager:getAppointmentStatus(self.selectedRow.record)
            if status~=nil then self.detailText:setText('Appointment: '..status..'\n\n'..self.detailText:getText()) end
        end
    end
end
