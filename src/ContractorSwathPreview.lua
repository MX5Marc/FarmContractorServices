-- Diagnostic map only: the existing baler driver remains the driving authority.
if DialogElement==nil or Class==nil then return end
ContractorSwathPreview={}
local P=ContractorSwathPreview
local S=ContractorSwathScan
local NAME='DMContractorSwathPreview'
local mt=Class(P,DialogElement)
function P.new() return DialogElement.new(nil,mt) end
function P:valid()
    return self.owner~=nil and self.owner.activeJob==self.record
        and self.owner:getFieldByIdOrIndex(self.record.fieldIdOrIndex)==self.field
        and self.owner:canHireOnField(self.field,self.record.farmId or g_currentMission:getFarmId())
end
function P:onOpen()
    P:superClass().onOpen(self)
    ContractorMapPreviewLifecycle.fitPanel(self.chPanel)
    ContractorMapPreviewLifecycle.bind(self.fieldMap,self.statusText)
    self.fieldMap:setIngameMap(self.map);self.fieldMap.drawHotspots=false;self.fieldMap:onOpen()
    self:onClickRescan()
end
function P:onClose()
    if self.map~=nil then
        self.fieldMap:onClose();self.map.currentFilter=self.previousFilter
        self.map:setMapClipArea(unpack(self.previousClip,1,4));self.map.clipHotspots=self.previousClipHotspots
        self.map:setCustomLayout(self.previousLayout)
    end
    self.scan=nil;self.map=nil;self.owner=nil;self.record=nil;self.field=nil
    P:superClass().onClose(self)
end
function P:onClickBack()
    if self.isOpen and g_gui.currentListener==g_gui.guis[NAME] then self:close();return false end
    return true
end
function P:inputEvent(action,value,used)
    if not used and (action==InputAction.MENU_BACK or action==InputAction.MENU_CANCEL)
        and self.isOpen and g_gui.currentListener==g_gui.guis[NAME] then self:onClickBack();return true end
    return P:superClass().inputEvent(self,action,value,used)
end
function P:onClickRescan()
    self.scan=nil
    if not self:valid() then self.statusText:setText('Job or field access changed. Close this preview.');return end
    if DensityMapHeightUtil==nil or DensityMapHeightUtil.getFillLevelAtArea==nil
        or g_densityMapHeightManager==nil or not g_densityMapHeightManager:getIsValid() then
        self.statusText:setText('Ground material data is not available yet. Retry shortly.');return
    end
    local types={}
    for _,name in ipairs({'GRASS_WINDROW','DRYGRASS_WINDROW','STRAW'}) do
        local id=FillType[name]
        if id~=nil and g_densityMapHeightManager:getDensityMapHeightTypeByFillTypeIndex(id)~=nil then types[#types+1]={id=id} end
    end
    local reason
    self.scan,reason=S.new(self.field,types)
    if not self.scan then self.statusText:setText(reason);return end
    local b=self.scan.bounds
    self.fieldMap:fitToBoundary(b[1]-5,b[2]+5,b[3]-5,b[4]+5,0.2)
    self.selectionText:setText('Field '..tostring(self.record.fieldName or self.record.fieldIdOrIndex)..' | Loose material survey')
    self.statusText:setText('Scanning grass, hay and straw...')
end
function P:update(dt)
    P:superClass().update(self,dt)
    if not self.isOpen or g_gui.currentListener~=g_gui.guis[NAME] or self.scan==nil then return end
    if not self:valid() then self.scan=nil;self.statusText:setText('Job or field access changed. Close this preview.');return end
    local s=self.scan
    if not s.done and not s.error then S.step(s,DensityMapHeightUtil.getFillLevelAtArea,150,300) end
    if s.error then self.statusText:setText(s.error)
    elseif s.done then
        self.statusText:setText((s.occupied>0 and 'Scan complete. Rescan to refresh the ground preview.' or 'Scan complete. No loose grass, hay or straw detected.'))
    else self.statusText:setText(string.format('Scanning ground: %d%%',math.floor((s.index-1)/s.total*100))) end
end
function P:onDrawFieldMap(element,map)
    local s=self.scan;local layout=element.layout
    if s==nil or layout==nil or map.worldSizeX==nil or map.worldSizeZ==nil or drawLine2D==nil then return end
    local left,bottom=element.absPosition[1],element.absPosition[2]
    local right,top=left+element.absSize[1],bottom+element.absSize[2]
    local function project(x,z)
        return layout:getMapObjectPosition((x+map.worldCenterOffsetX)/map.worldSizeX*map.mapExtensionScaleFactor+map.mapExtensionOffsetX,
            (z+map.worldCenterOffsetZ)/map.worldSizeZ*map.mapExtensionScaleFactor+map.mapExtensionOffsetZ,0,0,0,false)
    end
    local function line(x,z,u,v,r,g,b)
        local a,c=project(x,z);local d,e=project(u,v)
        if a~=nil and d~=nil and a>=left and a<=right and d>=left and d<=right
            and c>=bottom and c<=top and e>=bottom and e<=top then
            drawLine2D(a,c,d,e,2/(g_screenHeight or 1080),r,g,b,1)
        end
    end
    -- Display bins are bounded (96 x 96); retain faint samples rather than discarding them.
    -- Orange = >=10% of scan peak, grey = faint. These are material marks, not driving paths.
    local b=s.bounds;local dx=(b[2]-b[1])/s.displayCols;local dz=(b[4]-b[3])/s.displayRows
    for key,value in pairs(s.display) do
        local col=(key-1)%s.displayCols;local row=math.floor((key-1)/s.displayCols)
        local x,z=b[1]+col*dx,b[3]+(row+0.5)*dz
        if value>=s.peak*0.1 then line(x,z,x+dx,z,1,0.65,0.1)
        else line(x,z,x+dx,z,0.55,0.55,0.55) end
    end
    for i,p in ipairs(s.polygon) do
        local q=s.polygon[i%#s.polygon+1];line(p.x,p.z,q.x,q.z,0.1,0.9,1)
    end
end
function ContractorOfficeScreen:onClickSwathPreview()
    local row=self.selectedRow
    if self.kind~='active' or row==nil or self.manager==nil then return end
    local owner=self.manager:getWorkerForWorkOrder(row.id);local record=row.record
    if owner==nil or owner.activeJob~=record or not (owner:isBaling(record) or owner:isWindrowing(record)) then return end
    local field=owner:getFieldByIdOrIndex(record.fieldIdOrIndex)
    local hud=g_currentMission and g_currentMission.hud
    local map=hud and hud:getIngameMap()
    if map==nil or field==nil then self.manager:showContractorUiMessage('Field map unavailable.');return end
    local dialog=g_gui.guis[NAME]
    if dialog==nil then
        if g_gui:loadGui(self.manager.MOD_DIRECTORY..'gui/ContractorSwathPreview.xml',NAME,P.new())==nil then
            self.manager:showContractorUiMessage('Unable to open swath preview.');return
        end
        dialog=g_gui.guis[NAME]
    end
    local screen=dialog.target
    screen.owner=owner;screen.record=record;screen.field=field;screen.map=map
    screen.previousLayout=map.layout;screen.previousFilter=map.currentFilter
    screen.previousClip={map.clipX1,map.clipY1,map.clipX2,map.clipY2};screen.previousClipHotspots=map.clipHotspots
    g_gui:showDialog(NAME)
end
local details=ContractorOfficeScreen.renderDetails
function ContractorOfficeScreen:renderDetails()
    details(self)
    if self.swathPreviewButton==nil then return end
    local row=self.selectedRow
    local owner=row and self.manager and self.manager:getWorkerForWorkOrder(row.id)
    self.swathPreviewButton:setDisabled(self.kind~='active' or owner==nil or owner.activeJob~=row.record
        or not (owner:isBaling(row.record) or owner:isWindrowing(row.record)))
end
local deleteMap=ContractorHarvesting.deleteMap
function ContractorHarvesting:deleteMap()
    local dialog=g_gui and g_gui.guis and g_gui.guis[NAME]
    if dialog~=nil and dialog.target.owner~=nil then
        if dialog.target.isOpen then dialog.target:close() end
        dialog.target.scan=nil;dialog.target.owner=nil;dialog.target.record=nil;dialog.target.field=nil;dialog.target.map=nil
    end
    return deleteMap(self)
end
