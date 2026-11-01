-- A full-screen native GUI over the tested Office snapshot and lifecycle APIs.
-- The native menu remains a fallback when GUI services are unavailable.
if DialogElement == nil or Class == nil then return end
ContractorOfficeScreen = {}
local Office = ContractorOfficeScreen
local Office_mt = Class(Office, DialogElement)
local NAME = "DMContractorOffice"
local PAGE_SIZE = 8
local titles = {active="Active jobs", bookings="Bookings", hires="Hired equipment"}
local states = {RUNNING="Harvesting",PAUSED="Paused",RESTORING="Recovering equipment",
    ARRIVING="Arriving",BOOKED="Booked",SPAWNING="Arriving",LOADED="Preparing",PREPARING="Preparing",
    WAITING_UNLOAD_CONTINUE="Waiting to unload",WAITING_UNLOAD_PRE_FINISH="Waiting to unload",WAITING_UNLOAD_FINISH="Final unloading"}
local function field(record)
    local name=tostring(record.fieldName or record.fieldIdOrIndex or "unknown")
    return name:lower():match("^field%s") and name or ("Field "..name)
end
local function progress(record)
    local p=record.harvestProgressPixels
    if p==nil or (p.totalArea or 0)<=0 then return "Progress pending" end
    return string.format("%.0f%% field cut (last reading)",math.max(0,math.min(100,(p.cutState or 0)/p.totalArea*100)))
end
local function key(row,kind)
    return kind=="hires" and (tostring(row.crew)..":"..row.id) or tostring(row.id)
end

function Office.new()
    local self=DialogElement.new(nil,Office_mt)
    self.kind="active";self.page=1;self.rows={};self.actions={};self.refreshElapsed=0;self.officeMessages={}
    return self
end
function Office:onOpen()
    Office:superClass().onOpen(self)
    ContractorMapPreviewLifecycle.fitPanel(self.chPanel)
    self:refresh(true)
end
function Office:onClose()
    Office:superClass().onClose(self)
    self.rows={};self.actions={};self.selectedKey=nil;self.selectedRow=nil;self.manager=nil;self.officeMessages={}
end
function Office:update(dt)
    Office:superClass().update(self,dt)
    if not self.isOpen or self.manager==nil then return end
    if g_gui.currentListener~=g_gui.guis[NAME] then return end
    if #self.officeMessages>0 and InfoDialog~=nil and InfoDialog.INSTANCE~=nil and InfoDialog.show~=nil then
        InfoDialog.show(table.remove(self.officeMessages,1))
        return
    end
    self.refreshElapsed=self.refreshElapsed+dt
    if self.refreshElapsed>=1000 then self.refreshElapsed=0;self:refresh(false) end
end
-- Handle native Back even without a footer button bound to that action.
function Office:onClickBack(forceBack,usedMenuButton)
    if not self.isOpen or g_gui.currentListener~=g_gui.guis[NAME] or (self.isCloseAllowed==false and not forceBack) then return true end
    self:close()
    return false
end
function Office:inputEvent(action,value,eventUsed)
    if not eventUsed and self.isOpen and g_gui.currentListener==g_gui.guis[NAME]
        and (action==InputAction.MENU_BACK or action==InputAction.MENU_CANCEL) then
        self:onClickBack(false,false)
        return true
    end
    return Office:superClass().inputEvent(self,action,value,eventUsed)
end
function Office:queueMessage(message)
    local text=tostring(message)
    if self.officeMessages[#self.officeMessages]~=text then table.insert(self.officeMessages,text) end
end
local showMessage=ContractorHarvesting.showContractorUiMessage
function ContractorHarvesting:showContractorUiMessage(message)
    local manager=self.workerOwner or self
    local screen=manager.officeScreen
    if screen~=nil and screen.isOpen and screen.manager==manager then screen:queueMessage(message) end
    -- Preserve normal gameplay notifications and diagnostic logging.
    return showMessage(self,message)
end
function Office:onClickActive() self:selectTab("active") end
function Office:onClickBookings() self:selectTab("bookings") end
function Office:onClickHires() self:selectTab("hires") end
function Office:selectTab(kind)
    self.kind=kind;self.page=1;self.selectedKey=nil;self:refresh(true)
end
function Office:onClickPrevious() self.page=math.max(1,self.page-1);self.selectedKey=nil;self:refresh(true) end
function Office:onClickNext() self.page=self.page+1;self.selectedKey=nil;self:refresh(true) end
function Office:onClickRefresh() self:refresh(false) end
function Office:onClickClose() self:close() end
function Office:onClickBook()
    local m=self.manager
    if m==nil then return end
    if m.persistenceRecoveryError~=nil then m:showContractorUiMessage(m.persistenceRecoveryError);return end
    -- Retain the existing eligibility checks, quote and payment confirmation.
    if self.fieldId~=nil and not m:hasBookingForField(self.fieldId)
        and m:canHireOnField(m:getFieldByIdOrIndex(self.fieldId),g_currentMission:getFarmId()) then
        m.contractorUiSelection={fieldId=self.fieldId};m:showContractorUiHarvesterStep()
    else m.contractorUiSelection={};m:showContractorUiFieldStep() end
end
function Office:onClickRow(button)
    local index=button.officeRowIndex
    local row=index~=nil and self.rows[(self.page-1)*PAGE_SIZE+index] or nil
    if row==nil then return end
    self.selectedKey=key(row,self.kind);self:refresh(false)
end
function Office:isCurrent(row,kind)
    local m=self.manager
    if m==nil or m.persistenceRecoveryError~=nil then return false end
    if kind=="hires" then
        return row.hire~=nil and g_currentMission~=nil and row.hire.farmId==g_currentMission:getFarmId()
            and row.owner.supportHireRecords[row.hire]==row.record and row.record.equipment==row.hire
    end
    local order=m:getWorkOrderForCommand(row.id)
    return order~=nil and order.operations[1].record==row.record
end
function Office:onClickAction(button)
    local action=self.actions[button.officeActionIndex]
    local row=self.selectedRow
    if action==nil or row==nil then return end
    if not self:isCurrent(row,self.kind) then
        self.manager:showContractorUiMessage("This entry changed or recovery needs attention. Select a current entry before acting.")
        self:refresh(false);return
    end
    action.run();self:refresh(false)
end
function Office:rowText(row)
    local m=self.manager
    if self.kind=="hires" then
        local h=row.hire or row.saved
        local label=string.format("Crew %d | %s",row.crew,tostring(h.packageTitle or h.packageId or h.supportPackageId or "Equipment"))
        if row.saved~=nil then return label.."\nRecovering saved equipment" end
        local state=row.record.collectionState~=nil and "Awaiting collection" or "Assigned / arriving"
        return label..string.format("\n%s | %.0f L",state,row.owner:getVehicleFillLevelTotal(h.trailer))
    end
    local r=row.record
    if self.kind=="bookings" then
        local due=(r.remainingDelayMs or 0)>0 and ("Due in "..m:formatDuration(r.remainingDelayMs)) or "Due - awaiting dispatch"
        return field(r).." | "..due.."\n"..m:getSupportPackageTitle(r.supportPackageId,r.supportPackage)
    end
    return field(r).." | "..(states[r.state or row.state] or "Recovering").."\n"..progress(r)
end
function Office:refresh(selectFirst)
    if self.manager==nil or self.summary==nil then return end
    local snapshot=self.manager:getOfficeSnapshot()
    self.summary:setText(string.format("%d active jobs     %d bookings     %d hired sets",#snapshot.active,#snapshot.bookings,#snapshot.hires))
    self.tabActive:setText("Active jobs ("..#snapshot.active..")")
    self.tabBookings:setText("Bookings ("..#snapshot.bookings..")")
    self.tabHires:setText("Hired equipment ("..#snapshot.hires..")")
    self.tabActive:setSelected(self.kind=="active");self.tabBookings:setSelected(self.kind=="bookings");self.tabHires:setSelected(self.kind=="hires")
    self.rows=snapshot[self.kind]
    local pages=math.max(1,math.ceil(#self.rows/PAGE_SIZE))
    self.page=math.max(1,math.min(self.page,pages))
    if selectFirst and self.rows[(self.page-1)*PAGE_SIZE+1]~=nil then self.selectedKey=key(self.rows[(self.page-1)*PAGE_SIZE+1],self.kind) end
    self.selectedRow=nil
    for _,row in ipairs(self.rows) do if key(row,self.kind)==self.selectedKey then self.selectedRow=row;break end end
    self.listHeading:setText(titles[self.kind]);self.pageText:setText(string.format("Page %d / %d",self.page,pages))
    self.previous:setDisabled(self.page<=1);self.next:setDisabled(self.page>=pages)
    for index=1,PAGE_SIZE do
        local button=self["row"..index];local row=self.rows[(self.page-1)*PAGE_SIZE+index]
        button.officeRowIndex=index;button:setDisabled(row==nil)
        button:setText(row~=nil and self:rowText(row) or (index==1 and "No entries in this section" or ""))
        button:setSelected(row~=nil and key(row,self.kind)==self.selectedKey)
    end
    self:renderDetails()
end
function Office:renderDetails()
    local m,row=self.manager,self.selectedRow
    self.actions={}
    local lines={}
    local function add(label,run) table.insert(self.actions,{label=label,run=run}) end
    if row==nil then
        self.detailTitle:setText("Select an entry")
        lines={#self.rows==0 and "Nothing in this section yet." or "The previous entry has ended or changed.","Select a row on the left, or book a field below."}
    elseif self.kind=="hires" then
        local h=row.hire or row.saved
        self.detailTitle:setText(string.format("Crew %d | %s",row.crew,tostring(h.packageTitle or h.packageId or h.supportPackageId or "Equipment")))
        lines={h.officeFieldName~=nil and field({fieldName=h.officeFieldName}) or "Previous field not recorded"}
        if row.saved~=nil then
            table.insert(lines,"Recovering saved equipment")
            table.insert(lines,tostring(h.recoveryReason or "Waiting for the saved vehicles. No replacements will be spawned."))
        else
            local state=row.record.collectionState
            table.insert(lines,string.format("Trailer contents: %.0f L",row.owner:getVehicleFillLevelTotal(h.trailer)))
            if (h.pendingLoads or 0)>0 then table.insert(lines,"Delivery in progress")
            elseif h.ownerOperationId~=nil then table.insert(lines,"Assigned to an active harvest")
            elseif state~=nil then
                table.insert(lines,"Awaiting collection")
                table.insert(lines,"Game-time window: "..m:formatDuration(state.remainingMs or 0))
                if (state.remainingRealMs or 0)>0 then table.insert(lines,"Real-time grace: "..m:formatDuration(state.remainingRealMs)) end
                table.insert(lines,"Overrun charges: "..m:formatMoney(state.totalOverrunCharge or 0))
            else table.insert(lines,"Reserved for booked work") end
            table.insert(lines,"");table.insert(lines,"Collection retains active hires and trailers containing crop.")
            add("Request collection",function()
                local result=row.owner:runSupportHireAction(row.record,row.owner.consoleCommandReturnHireEquipment)
                m:showContractorUiMessage(type(result)=="string" and result or "This hire is no longer available.")
            end)
        end
    else
        local r=row.record
        local owner=m:getWorkerForWorkOrder(row.id)
        self.detailTitle:setText(field(r))
        lines={states[r.state or row.state] or "Recovering equipment"}
        if self.kind=="active" then table.insert(lines,progress(r))
        else table.insert(lines,"Estimated arrival in "..m:formatDuration(r.remainingDelayMs or 0));table.insert(lines,"Arrival depends on worker availability and delivery space.") end
        table.insert(lines,"")
        table.insert(lines,"Harvester: "..m:getHarvesterPackageTitle(r.harvesterPackageId,r.harvesterPackage))
        table.insert(lines,"Support: "..m:getSupportPackageTitle(r.supportPackageId,r.supportPackage))
        table.insert(lines,"Work speed: "..m:getWorkSpeedTitle(r.workSpeedId,r.workSpeedOption))
        table.insert(lines,string.format("Field area: %.2f ha",r.areaHa or 0))
        table.insert(lines,"")
        table.insert(lines,"Service charge: "..m:formatMoney(r.price or r.basePrice or 0))
        if self.kind=="active" then
            table.insert(lines,"Waiting charges: "..m:formatMoney(r.waitingCharges or 0))
            table.insert(lines,"Fuel / DEF charge: "..m:formatMoney(r.fuelCharge or 0))
            if r.recoveredUnloadWait~=nil then table.insert(lines,"Restored unload wait: waiting charges suspended.") end
        end
        local reason=r.blockedReason or r.pausedReason or r.recoveryReason
        if reason~=nil then table.insert(lines,"");table.insert(lines,tostring(reason)) end
        if owner.activeJob==r then
            add("Full details",function() owner:showContractorInfoDialog("Contract details",owner:getActiveContractDialogText(r)) end)
            if r.state=="PAUSED" then add("Retry contractor",function() m:showContractorUiMessage(m:consoleCommandRetryWorkOrder(row.id)) end)
            elseif r.state=="RUNNING" or r.recoveredUnloadWait~=nil then add("Pause contractor",function() m:showContractorUiMessage(m:pauseWorkOrderForRecovery(row.id)) end) end
            add("End job",function() owner:confirmEndActiveJobFromUi(row.id) end)
            add("Cancel job",function() owner:confirmCancelActiveJobFromUi(row.id) end)
        elseif row.state=="BOOKED" or row.state=="ARRIVING" then
            add("Full details",function() m:showContractorInfoDialog("Booking details",m:getPendingBookingDialogText(r,false)) end)
            add("Cancel booking",function() m:confirmCancelBookingFromUi(r.bookingId) end)
        end
    end
    if m.persistenceRecoveryError~=nil then lines={"Recovery needs attention",m.persistenceRecoveryError};self.actions={} end
    self.detailText:setText(table.concat(lines,"\n"))
    for index=1,4 do
        local button=self["action"..index];button.officeActionIndex=index
        local action=self.actions[index];button:setText(action~=nil and action.label or "");button:setDisabled(action==nil)
    end
end

local oldShow=ContractorHarvesting.showContractorOffice
function ContractorHarvesting:showContractorOffice(fieldId)
    local m=self.workerOwner or self
    if g_gui==nil or g_gui.loadGui==nil or g_gui.showDialog==nil then return oldShow(m,fieldId) end
    if m.officeScreen==nil then
        local existing=g_gui.guis~=nil and g_gui.guis[NAME] or nil
        m.officeScreen=existing~=nil and existing.target or Office.new()
        if existing==nil then
            local loaded=g_gui:loadGui(m.MOD_DIRECTORY.."gui/ContractorOffice.xml",NAME,m.officeScreen)
            if loaded==nil then m.officeScreen=nil;return oldShow(m,fieldId) end
        end
    end
    m.officeScreen.manager=m;m.officeScreen.fieldId=fieldId
    g_gui:showDialog(NAME)
end
local deleteMap=ContractorHarvesting.deleteMap
function ContractorHarvesting:deleteMap()
    if self.officeScreen~=nil then
        if self.officeScreen.isOpen then self.officeScreen:close() end
        self.officeScreen.manager=nil;self.officeScreen.rows={};self.officeScreen.actions={}
        self.officeScreen=nil
    end
    return deleteMap(self)
end
