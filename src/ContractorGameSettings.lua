local percentages = {65, 75, 85}

function ContractorHarvesting:setUnloadAtPercent(value)
    for _, percent in ipairs(percentages) do
        if value == percent then
            self.unloadAtPercent = percent
            self.PREVENTIVE_UNLOAD_FILL_RATIO = percent / 100
            return true
        end
    end
    return false
end

function ContractorHarvesting:getUnloadAtPercent()
    return self.unloadAtPercent or 65
end

function ContractorHarvesting:updateUnloadGameSetting(frame)
    if not self.unloadGameSettingEnabled then return end
    local layout, template = frame.gameSettingsLayout, frame.multiFuelUsage
    if layout == nil or template == nil or template.parent == nil then return end
    -- Native section headers delimit grouping and reset alternating row colours.
    if frame.chContractorSettingsHeader == nil then
        local headerTemplate
        for _, element in ipairs(layout.elements) do
            if element.name == "sectionHeader" and element.profile == "fs25_settingsSectionHeader" then
                headerTemplate = element
                break
            end
        end
        if headerTemplate == nil then return end
        local header = headerTemplate:clone(layout, false, true)
        header:setText("Farm Contractor Services")
        frame.chContractorSettingsHeader = header
    end
    local row = frame.chContractorUnloadRow
    if row == nil then
        -- Use the native settings row, including arrows, tooltip and focus
        -- handling. Exclude IDs and creation callbacks from the cloned control.
        row = template.parent:clone(layout, false, true)
        frame.chContractorUnloadRow = row
        local control = row.elements[1]
        row.elements[2]:setText("Contractor unload at")
        control.target = frame
        control.onClickCallback = function(_, index)
            if self.unloadGameSettingEnabled then self:setUnloadAtPercent(percentages[index]) end
        end
        control:setTexts({"65%", "75%", "85%"})
        local tooltip = control:getDescendantByName("ignore")
        if tooltip ~= nil then
            tooltip:setText("Tank fill level at which contractor combines request unloading. Applies to all contractor combine jobs in this save. An unload already in progress will finish normally.")
        end
        layout:invalidateLayout()
    end
    self.unloadGameSettingsFrame = frame
    local selected = 1
    for index, percent in ipairs(percentages) do
        if percent == self:getUnloadAtPercent() then selected=index end
    end
    row.elements[1]:setState(selected)
end

function ContractorHarvesting:installUnloadGameSetting()
    local class = InGameMenuSettingsFrame
    if class == nil or class.updateGameSettings == nil or self.unloadGameSettingHook ~= nil then return end
    local previous = class.updateGameSettings
    local hook = function(frame, ...)
        previous(frame, ...)
        self:updateUnloadGameSetting(frame)
    end
    self.unloadGameSettingOriginal = previous
    self.unloadGameSettingHook = hook
    class.updateGameSettings = hook
end

local loadMap = ContractorHarvesting.loadMap
function ContractorHarvesting:loadMap(name)
    loadMap(self, name)
    self.unloadGameSettingEnabled = true
    self:installUnloadGameSetting()
end

local save = ContractorHarvesting.savePersistenceToXML
function ContractorHarvesting:savePersistenceToXML(xml, key)
    local result = save(self, xml, key)
    if result then xml:setInt(key .. ".settings#unloadAtPercent", self:getUnloadAtPercent()) end
    return result
end

local previousLoadPersistenceFromXML = ContractorHarvesting.loadPersistenceFromXML
function ContractorHarvesting:loadPersistenceFromXML(xml, key)
    self:setUnloadAtPercent(65)
    local result = previousLoadPersistenceFromXML(self, xml, key)
    if xml ~= nil and key ~= nil and self.persistenceRecoveryError == nil then
        local percent = xml:getInt(key .. ".settings#unloadAtPercent", 65)
        self:setUnloadAtPercent(percent == 95 and 85 or percent)
    end
    return result
end

local deleteMap = ContractorHarvesting.deleteMap
function ContractorHarvesting:deleteMap()
    self.unloadGameSettingEnabled = false
    local frame = self.unloadGameSettingsFrame
    if frame ~= nil and frame.chContractorUnloadRow ~= nil then
        frame.chContractorUnloadRow:delete()
        frame.chContractorUnloadRow = nil
        frame.gameSettingsLayout:invalidateLayout()
    end
    if frame ~= nil and frame.chContractorSettingsHeader ~= nil then
        frame.chContractorSettingsHeader:delete()
        frame.chContractorSettingsHeader = nil
        frame.gameSettingsLayout:invalidateLayout()
    end
    self.unloadGameSettingsFrame = nil
    if InGameMenuSettingsFrame ~= nil and InGameMenuSettingsFrame.updateGameSettings == self.unloadGameSettingHook then
        InGameMenuSettingsFrame.updateGameSettings = self.unloadGameSettingOriginal
        self.unloadGameSettingHook = nil
        self.unloadGameSettingOriginal = nil
    end
    deleteMap(self)
    self:setUnloadAtPercent(65)
end
