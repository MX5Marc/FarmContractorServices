-- Native map preview for the existing booking wizard. No payment or fieldwork here.
if DialogElement==nil or Class==nil then return end
ContractorFieldPicker={}
local Picker=ContractorFieldPicker
local mt=Class(Picker,DialogElement)
local NAME='DMContractorFieldPicker'
local oldFieldStep=ContractorHarvesting.showContractorUiFieldStep
function Picker.new() return DialogElement.new(nil,mt) end
local function boundary(field)
    local points=field~=nil and field.getPolygonPoints~=nil and field:getPolygonPoints() or {}
    local out={};local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
    for _,p in ipairs(type(points)=='table' and points or {}) do
        local x,z
        if type(p)=='number' and p~=0 and getWorldTranslation~=nil then
            -- Field:getPolygonPoints returns scene nodes, not coordinate records.
            local ok,worldX,_,worldZ=pcall(getWorldTranslation,p)
            if ok then x,z=worldX,worldZ end
        elseif type(p)=='table' then
            x,z=p.x or p[1],p.z or p[2]
        end
        if type(x)=='number' and type(z)=='number' then
            out[#out+1]={x=x,z=z};minX=math.min(minX,x);maxX=math.max(maxX,x);minZ=math.min(minZ,z);maxZ=math.max(maxZ,z)
        end
    end
    return out,#out>=3 and {minX,maxX,minZ,maxZ} or nil
end
function Picker:onOpen()
    Picker:superClass().onOpen(self)
    ContractorMapPreviewLifecycle.fitPanel(self.chPanel)
    self.page=1;self.selected=nil;self.confirmed=false
    ContractorMapPreviewLifecycle.bind(self.fieldMap,self.statusText)
    self.fieldMap:setIngameMap(self.map)
    self.fieldMap.drawHotspots=false -- Draw field numbers explicitly, independent of PDA filters.
    self.fieldMap:onOpen()
    for i,entry in ipairs(self.fields) do
        entry.mapPoints,entry.mapBounds=boundary(entry.field)
        if entry.lookupId==self.preferredId then self.selected=i;self.page=math.ceil(i/8) end
    end
    self.selected=self.selected or (#self.fields>0 and 1 or nil)
    self:onClickOverview();self:refresh()
end
function Picker:onClose()
    if self.map~=nil then
        self.fieldMap:onClose()
        self.map.currentFilter=self.previousFilter
        self.map:setMapClipArea(unpack(self.previousClip,1,4));self.map.clipHotspots=self.previousClipHotspots
        self.map:setCustomLayout(self.previousLayout)
    end
    if not self.confirmed and self.manager~=nil then self.manager.contractorUiSelection=nil end
    self.map=nil;self.manager=nil;self.fields={}
    Picker:superClass().onClose(self)
end
function Picker:onClickBack()
    if self.isOpen and g_gui.currentListener==g_gui.guis[NAME] then self:close();return false end
    return true
end
function Picker:inputEvent(action,value,used)
    if not used and (action==InputAction.MENU_BACK or action==InputAction.MENU_CANCEL)
        and self.isOpen and g_gui.currentListener==g_gui.guis[NAME] then self:onClickBack();return true end
    return Picker:superClass().inputEvent(self,action,value,used)
end
function Picker:refresh()
    local pages=math.max(1,math.ceil(#self.fields/8));self.page=math.max(1,math.min(pages,self.page))
    self.pageText:setText(string.format('Page %d / %d',self.page,pages))
    self.prevButton:setDisabled(self.page==1);self.nextButton:setDisabled(self.page==pages)
    for i=1,8 do
        local index=(self.page-1)*8+i;local entry=self.fields[index];local button=self['fieldRow'..i]
        button.fieldIndex=index;button:setDisabled(entry==nil);button:setSelected(index==self.selected)
        button:setText(entry~=nil and string.format('%s | %.2f ha%s',tostring(entry.name),entry.areaHa or 0,
            self.manager:hasBookingForField(entry.lookupId) and '\nAlready booked' or '') or '')
    end
    local entry=self.fields[self.selected or 0]
    self.selectionText:setText(entry~=nil and string.format('Field %s  |  %.2f ha',tostring(entry.name),entry.areaHa or 0) or 'No usable fields')
    local booked=entry~=nil and self.manager:hasBookingForField(entry.lookupId)
    self.continueButton:setDisabled(entry==nil or booked)
    self.statusText:setText(booked and 'This field already has a booking. Select another field.' or 'Choose a field, then continue to service, equipment and arrival time.')
end
function Picker:onClickField(button) self.selected=button.fieldIndex;self:refresh() end
function Picker:onClickPrevious() self.page=self.page-1;self:refresh() end
function Picker:onClickNext() self.page=self.page+1;self:refresh() end
function Picker:onClickOverview()
    local a,b,c,d=math.huge,-math.huge,math.huge,-math.huge
    for _,entry in ipairs(self.fields) do
        local box=entry.mapBounds
        if box~=nil then a=math.min(a,box[1]);b=math.max(b,box[2]);c=math.min(c,box[3]);d=math.max(d,box[4]) end
    end
    if a<b and c<d then self.fieldMap:fitToBoundary(a,b,c,d,0.2) else self.fieldMap:setMapZoom(1) end
end
function Picker:onClickZoom()
    local entry=self.fields[self.selected or 0];local box=entry~=nil and entry.mapBounds or nil
    if box~=nil then self.fieldMap:fitToBoundary(box[1]-20,box[2]+20,box[3]-20,box[4]+20,0.2)
    else self.statusText:setText('Boundary unavailable for this field; use the overview and field name.') end
end
function Picker:onClickContinue()
    local m=self.manager;local entry=self.fields[self.selected or 0]
    if entry==nil or m==nil then return end
    local field=m:getFieldByIdOrIndex(entry.lookupId)
    if m.persistenceRecoveryError~=nil or m:hasBookingForField(entry.lookupId)
        or field~=entry.field or not m:canHireOnField(field,g_currentMission:getFarmId()) then
        self.statusText:setText('This field is no longer available. Select another field or reopen the field list.');return
    end
    self.confirmed=true
    self:close() -- Restore the map before the next modal takes focus.
    m.contractorUiSelection={fieldId=entry.lookupId}
    m:showContractorUiHarvesterStep()
end
function Picker:onDrawFieldMap(element,map)
    local layout=element.layout
    if layout==nil or map.worldSizeX==nil or map.worldSizeZ==nil then return end
    local left,bottom=element.absPosition[1],element.absPosition[2]
    local right,top=left+element.absSize[1],bottom+element.absSize[2]
    local function project(x,z)
        local px,py=layout:getMapObjectPosition((x+map.worldCenterOffsetX)/map.worldSizeX*map.mapExtensionScaleFactor+map.mapExtensionOffsetX,
            (z+map.worldCenterOffsetZ)/map.worldSizeZ*map.mapExtensionScaleFactor+map.mapExtensionOffsetZ,0,0,0,false)
        if px~=nil and py~=nil and px>=left and px<=right and py>=bottom and py<=top then return px,py end
    end
    local selected=self.fields[self.selected or 0]
    if selected~=nil and drawLine2D~=nil then
        for i,p in ipairs(selected.mapPoints or {}) do
            local q=selected.mapPoints[i%#selected.mapPoints+1]
            local x,y=project(p.x,p.z);local u,v=project(q.x,q.z)
            if x~=nil and u~=nil then drawLine2D(x,y,u,v,2/(g_screenHeight or 1080),0.1,0.9,1,1) end
        end
    end
    if renderText~=nil then
        setTextAlignment(RenderText.ALIGN_CENTER);setTextBold(true)
        for i,entry in ipairs(self.fields) do
            local b=entry.mapBounds
            if b~=nil then
                local x,y=project((b[1]+b[2])*0.5,(b[3]+b[4])*0.5)
                if x~=nil and x>left+0.02 and x<right-0.02 and y>bottom+0.02 and y<top-0.02 then
                    setTextColor(0,0,0,1);renderText(x+0.001,y-0.001,0.018,tostring(entry.name))
                    if i==self.selected then setTextColor(0.1,0.9,1,1) else setTextColor(1,1,1,1) end
                    renderText(x,y,0.018,tostring(entry.name))
                end
            end
        end
        setTextColor(1,1,1,1);setTextBold(false);setTextAlignment(RenderText.ALIGN_LEFT)
    end
end
function ContractorHarvesting:showContractorUiFieldStep()
    local hud=g_currentMission~=nil and g_currentMission.hud or nil
    local map=hud~=nil and hud.getIngameMap~=nil and hud:getIngameMap() or nil
    if map==nil or g_gui==nil or g_gui.loadGui==nil then return oldFieldStep(self) end
    local fields=self:getEligibleFieldsForUi()
    if #fields==0 then return oldFieldStep(self) end
    local dialog=g_gui.guis[NAME]
    if dialog==nil then
        local screen=Picker.new()
        if g_gui:loadGui(self.MOD_DIRECTORY..'gui/ContractorFieldPicker.xml',NAME,screen)==nil then return oldFieldStep(self) end
        dialog=g_gui.guis[NAME]
    end
    local screen=dialog.target
    screen.manager=self;screen.fields=fields;screen.map=map
    screen.previousLayout=map.layout;screen.previousFilter=map.currentFilter
    screen.previousClip={map.clipX1,map.clipY1,map.clipX2,map.clipY2};screen.previousClipHotspots=map.clipHotspots
    screen.preferredId=self.contractorUiSelection~=nil and self.contractorUiSelection.fieldId or nil
    g_gui:showDialog(NAME)
end
if ContractorOfficeScreen~=nil then
    function ContractorOfficeScreen:onClickBook()
        local m=self.manager
        if m==nil then return end
        if m.persistenceRecoveryError~=nil then m:showContractorUiMessage(m.persistenceRecoveryError);return end
        m.contractorUiSelection={fieldId=self.fieldId};m:showContractorUiFieldStep()
    end
end

local deleteMap=ContractorHarvesting.deleteMap
if deleteMap~=nil then
    function ContractorHarvesting:deleteMap()
        local dialog=g_gui~=nil and g_gui.guis~=nil and g_gui.guis[NAME] or nil
        if dialog~=nil and dialog.target.manager==self then
            if dialog.target.isOpen then dialog.target:close() end
            dialog.target.manager=nil;dialog.target.map=nil;dialog.target.fields={}
        end
        return deleteMap(self)
    end
end
