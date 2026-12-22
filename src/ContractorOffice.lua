-- Native-dialog office. Presentation reads snapshots; actions resolve current
-- identities and invoke the existing lifecycle controls. No field scans on open.
local root = ContractorHarvesting
local oldOpen = root.openContractorOptionUi
local states = {RUNNING="Harvesting", PAUSED="Paused", RESTORING="Recovering equipment",
    SPAWNING="Arriving", LOADED="Preparing", PREPARING="Preparing", ARRIVING="Arriving",
    BOOKED="Booked", WAITING_UNLOAD_CONTINUE="Waiting to unload",
    WAITING_UNLOAD_PRE_FINISH="Waiting to unload", WAITING_UNLOAD_FINISH="Final unloading"}
local function manager(self) return self.workerOwner or self end
local function dialog(title, body, labels, actions)
    -- GIANTS signature is callback, body text, title, options.
    OptionDialog.show(function(index)
        if index ~= nil and index > 0 and actions[index] ~= nil then actions[index]() end
    end, body, title, labels)
end
local function field(record)
    local name=tostring(record.fieldName or record.fieldIdOrIndex or "unknown")
    return name:lower():match("^field%s") and name or ("Field "..name)
end
local function progress(record)
    local pixels = record.harvestProgressPixels
    if pixels == nil or (pixels.totalArea or 0) <= 0 then return "Progress pending" end
    local percent = math.max(0, math.min(100, (pixels.cutState or 0)/pixels.totalArea*100))
    return string.format("%.0f%% field cut (last reading)", percent)
end
local function status(record, fallback) return states[record.state or fallback] or "Recovering equipment" end

function root:getOfficeSnapshot()
    local m = manager(self)
    local farm = g_currentMission ~= nil and g_currentMission:getFarmId() or nil
    local result = {active={}, bookings={}, hires={}}
    m:refreshWorkOrders()
    for id, order in pairs(m.workOrders) do
        if order.farmId == farm then
            local record = order.operations[1].record
            local row = {id=id, record=record, state=order.state}
            table.insert((order.state == "BOOKED" or order.state == "ARRIVING") and result.bookings or result.active, row)
        end
    end
    for crew, owner in ipairs({m, m.parallelWorker}) do
        owner:getSupportHireRecord(owner.hiredSupportEquipment)
        for _, record in pairs(owner.supportHireRecords or {}) do
            local hire = record.equipment
            if hire ~= nil and hire.farmId == farm then
                table.insert(result.hires,{owner=owner, record=record, hire=hire, crew=crew, id=tostring(hire.hireId or "")})
            end
        end
        -- Saved fleets are also visible while exact-vehicle recovery is pending.
        local function recovering(saved)
            if saved ~= nil and saved.farmId == farm then
                table.insert(result.hires,{owner=owner, saved=saved, crew=crew, id=tostring(saved.hireId or "")})
            end
        end
        recovering(owner.restoredReturningEquipment)
        for _, pending in ipairs(owner.pendingSupportHires or {}) do recovering(pending.saved) end
    end
    for _, rows in pairs(result) do table.sort(rows, function(a,b) return a.id < b.id end) end
    return result
end

function root:showContractorOffice(fieldId)
    local m = manager(self)
    local rows = m:getOfficeSnapshot()
    local text = string.format("Active jobs: %d   Bookings: %d   Hired sets: %d\nTwo fieldwork crews can work together. Select a section to manage your farm's work.",
        #rows.active,#rows.bookings,#rows.hires)
    if m.persistenceRecoveryError ~= nil then text = "Recovery needs attention: " .. m.persistenceRecoveryError end
    dialog("Contractor Office", text,
        {"Active jobs ("..#rows.active..")", "Bookings ("..#rows.bookings..")", "Hired equipment ("..#rows.hires..")", "Book a field", "Refresh", "Close"},
        {function() m:showOfficeList("active",1) end, function() m:showOfficeList("bookings",1) end,
        function() m:showOfficeList("hires",1) end, function()
            if m.persistenceRecoveryError ~= nil then m:showContractorUiMessage(m.persistenceRecoveryError);return end
            if fieldId ~= nil and not m:hasBookingForField(fieldId) then oldOpen(m,fieldId)
            else m.contractorUiSelection={};m:showContractorUiFieldStep() end
        end, function() m:showContractorOffice(fieldId) end, function() end})
end

function root:showOfficeList(kind, page)
    local m = manager(self)
    local rows = m:getOfficeSnapshot()[kind]
    if rows == nil then return end
    local pages = math.max(1, math.ceil(#rows/5))
    page = math.max(1, math.min(page or 1,pages))
    local labels, actions = {}, {}
    local function add(label, action) table.insert(labels,label);table.insert(actions,action) end
    for index=(page-1)*5+1,math.min(page*5,#rows) do
        local row = rows[index]
        if kind == "hires" then
            local data = row.hire or row.saved
            add(string.format("Crew %d - %s%s",row.crew,tostring(data.packageTitle or data.packageId or data.supportPackageId or "Equipment"),
                row.saved ~= nil and " (recovering)" or ""), function() m:showOfficeHire(row,page) end)
        else
            local label = field(row.record).." - "..status(row.record,row.state)
            if kind == "active" then label=label.." - "..progress(row.record)
            else label=field(row.record).." - due in "..m:formatDuration(row.record.remainingDelayMs or 0) end
            add(label,function() m:showOfficeOrder(row.id,kind,page) end)
        end
    end
    if page > 1 then add("Previous page",function() m:showOfficeList(kind,page-1) end) end
    if page < pages then add("Next page",function() m:showOfficeList(kind,page+1) end) end
    add("Refresh",function() m:showOfficeList(kind,page) end)
    add("Office",function() m:showContractorOffice() end)
    local titles={active="Active jobs",bookings="Bookings",hires="Hired equipment"}
    dialog("Contractor Office - "..titles[kind],#rows==0 and "Nothing in this section. Use Office to book a field."
        or string.format("Page %d of %d. Select an entry for details and controls.",page,pages),labels,actions)
end

function root:showOfficeOrder(id, kind, page)
    local m = manager(self)
    local order = m:getWorkOrderForCommand(id)
    if order == nil then m:showContractorUiMessage("That work order has ended or is no longer available.");m:showOfficeList(kind,page);return end
    local record = order.operations[1].record
    local owner = m:getWorkerForWorkOrder(id)
    local active = owner.activeJob == record
    local booked = order.state == "BOOKED" or order.state == "ARRIVING"
    local text = field(record).."\n"..status(record,order.state)
    if active then text=text.."\n"..progress(record)
    elseif booked then text=text.."\nEstimated arrival in "..m:formatDuration(record.remainingDelayMs or 0).." (subject to worker and equipment availability)." end
    text=text.."\nSupport: "..m:getSupportPackageTitle(record.supportPackageId,record.supportPackage)
    if record.blockedReason or record.pausedReason or record.recoveryReason then text=text.."\n"..tostring(record.blockedReason or record.pausedReason or record.recoveryReason) end
    local labels, actions = {}, {}
    local function add(label, action) table.insert(labels,label);table.insert(actions,action) end
    local function current(action)
        local latest=m:getWorkOrderForCommand(id)
        if latest==nil or latest.operations[1].record~=record then m:showContractorUiMessage("This work order changed; reopen it before acting.");return end
        if m.persistenceRecoveryError~=nil then m:showContractorUiMessage(m.persistenceRecoveryError);return end
        action(m:getWorkerForWorkOrder(id))
    end
    if active then
        add("Full contract details",function() current(function(o) o:showContractorInfoDialog("Contract details",o:getActiveContractDialogText(record)) end) end)
        if record.state=="PAUSED" then add("Retry contractor",function() current(function() m:showContractorUiMessage(m:consoleCommandRetryWorkOrder(id)) end) end)
        elseif record.state=="RUNNING" or record.recoveredUnloadWait~=nil then add("Pause contractor",
            function() current(function() m:showContractorUiMessage(m:pauseWorkOrderForRecovery(id)) end) end) end
        add("End job without charge",function() current(function(o) o:confirmEndActiveJobFromUi(id) end) end)
        add("Cancel job",function() current(function(o) o:confirmCancelActiveJobFromUi(id) end) end)
    elseif booked then
        add("Booking details",function() current(function() m:showContractorInfoDialog("Booking details",m:getPendingBookingDialogText(record,false)) end) end)
        add("Cancel booking",function() current(function() m:confirmCancelBookingFromUi(record.bookingId) end) end)
    end
    add("Refresh",function() m:showOfficeOrder(id,kind,page) end)
    add("Back",function() m:showOfficeList(kind,page) end)
    add("Office",function() m:showContractorOffice() end)
    dialog("Contractor Office - "..field(record),text,labels,actions)
end

function root:showOfficeHire(row, page)
    local m = manager(self)
    if row.saved ~= nil then
        local latest
        for _, candidate in ipairs(m:getOfficeSnapshot().hires) do
            if candidate.owner==row.owner and candidate.id==row.id then latest=candidate;break end
        end
        if latest==nil then m:showOfficeList("hires",page);return end
        row=latest
    end
    local data = row.hire or row.saved
    if g_currentMission==nil or data.farmId~=g_currentMission:getFarmId() then return end
    local label = data.officeFieldName ~= nil and field({fieldName=data.officeFieldName}) or "Previous field not recorded"
    local text = string.format("Crew %d - %s\n%s",row.crew,tostring(data.packageTitle or data.packageId or data.supportPackageId or "Equipment"),label)
    local labels, actions = {}, {}
    if row.saved ~= nil then
        text=text.."\nRecovering saved equipment. "..tostring(data.recoveryReason or "Waiting for saved vehicles.")
    elseif row.owner.supportHireRecords[row.hire] ~= row.record or row.record.equipment ~= row.hire then
        m:showContractorUiMessage("This hire has already been collected.");m:showOfficeList("hires",page);return
    else
        local state=row.record.collectionState
        text=text..string.format("\nTrailer contents: %.0f L",row.owner:getVehicleFillLevelTotal(row.hire.trailer))
        if (row.hire.pendingLoads or 0)>0 then text=text.."\nEquipment arriving"
        elseif row.hire.ownerOperationId~=nil then text=text.."\nAssigned to active harvest"
        elseif state~=nil then text=text.."\nAwaiting collection - "..m:formatDuration(state.remainingMs or 0).." game time remaining"
            if state.overrunActive then text=text.."\nOverrun charges: "..m:formatMoney(state.totalOverrunCharge or 0) end
        else text=text.."\nReserved for booked work" end
        table.insert(labels,"Request collection")
        table.insert(actions,function()
            if m.persistenceRecoveryError~=nil then m:showContractorUiMessage(m.persistenceRecoveryError);return end
            if g_currentMission==nil or row.hire.farmId~=g_currentMission:getFarmId() then return end
            local result=row.owner:runSupportHireAction(row.record,row.owner.consoleCommandReturnHireEquipment)
            m:showContractorUiMessage(type(result)=="string" and result or "This hire is no longer available.")
        end)
    end
    table.insert(labels,"Refresh");table.insert(actions,function() m:showOfficeHire(row,page) end)
    table.insert(labels,"Back");table.insert(actions,function() m:showOfficeList("hires",page) end)
    table.insert(labels,"Office");table.insert(actions,function() m:showContractorOffice() end)
    dialog("Contractor Office - Equipment",text,labels,actions)
end

-- Remember field association as presentation metadata, independently of claims.
local hireRecord = root.getSupportHireRecord
function root:getSupportHireRecord(hire)
    local result=hireRecord(self,hire)
    local job=self.activeJob or self.activeBooking
    if hire~=nil and hire==self.hiredSupportEquipment and job~=nil
        and self:getBookingSupportId(job)==hire.packageId then hire.officeFieldName=tostring(job.fieldName or job.fieldIdOrIndex) end
    return result
end
local save = root.savePersistenceToXML
function root:savePersistenceToXML(xml,key)
    local ok=save(self,xml,key)
    if ok and self==root then
        local index=0
        for _,row in ipairs(self:getOfficeSnapshot().hires) do
            local data=row.hire or row.saved
            if data.hireId~=nil and data.officeFieldName~=nil then
                local path=string.format("%s.office.hire(%d)",key,index)
                xml:setString(path.."#id",data.hireId);xml:setString(path.."#field",data.officeFieldName);index=index+1
            end
        end
        xml:setInt(key..".office#count",index)
    end
    return ok
end
local previousLoadPersistenceFromXML = root.loadPersistenceFromXML
function root:loadPersistenceFromXML(xml,key)
    previousLoadPersistenceFromXML(self,xml,key)
    if self~=root or xml==nil or key==nil or self.persistenceRecoveryError~=nil then return end
    local names={}
    for index=0,math.min(1000,math.max(0,xml:getInt(key..".office#count",0)))-1 do
        local path=string.format("%s.office.hire(%d)",key,index)
        local id=xml:getString(path.."#id");if id~=nil then names[id]=xml:getString(path.."#field") end
    end
    for _,row in ipairs(self:getOfficeSnapshot().hires) do local data=row.hire or row.saved;data.officeFieldName=names[data.hireId] end
end
local adopt = root.adoptExistingSupportEquipmentForBooking
function root:adoptExistingSupportEquipmentForBooking(booking)
    local ok=adopt(self,booking)
    if ok and self.hiredSupportEquipment~=nil then self.hiredSupportEquipment.officeFieldName=booking.officeFieldName end
    return ok
end

function root:openContractorOptionUi(fieldArg)
    if OptionDialog==nil or OptionDialog.show==nil then return oldOpen(self,fieldArg) end
    manager(self):showContractorOffice(tonumber(fieldArg))
    return nil -- Successful navigation needs no notification.
end
