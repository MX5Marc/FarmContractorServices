-- GuiElement closes the dialog callback BEFORE its child elements. Our dialog
-- callback closes the preview and restores the borrowed PDA map immediately
-- (before a following booking dialog opens). Ignore the subsequent child close
-- so it cannot reset that restored layout to the player's small/hidden HUD map.
ContractorMapPreviewLifecycle={}
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end

-- Fit the complete panel, including its controls and fonts, in screen space.
-- Reuse the original metrics on reopening, so scaling never compounds.
function ContractorMapPreviewLifecycle.fitPanel(panel)
    if panel==nil then return end
    local aspect=g_screenAspectRatio or 16/9
    if not finite(aspect) or aspect<=0 then aspect=16/9 end
    if panel.chMetrics==nil then
        panel.chMetrics={}
        local function capture(e)
            local m={element=e,x=e.position[1],y=e.position[2],w=e.size[1],h=e.size[2]}
            for _,k in ipairs({'textSize','defaultTextSize','textMinSize','textMaxWidth'}) do m[k]=e[k] end
            table.insert(panel.chMetrics,m)
            for _,child in ipairs(e.elements or {}) do capture(child) end
        end
        capture(panel)
    end
    local original=panel.chMetrics[1]
    local h=math.min(0.86,0.94*aspect/(1600/900))
    local w=h*(1600/900)/aspect
    local sx,sy=w/original.w,h/original.h
    panel.pivot={0.5,0.5};panel.anchors={0.5,0.5,0.5,0.5}
    for _,m in ipairs(panel.chMetrics) do
        local e=m.element
        e.size[1],e.size[2]=m.w*sx,m.h*sy
        e.position[1],e.position[2]=m.x*sx,m.y*sy
        if e==panel then e.position[1],e.position[2]=0,0 end
        for _,k in ipairs({'textSize','defaultTextSize','textMinSize','textMaxWidth'}) do
            if type(m[k])=='number' then e[k]=m[k]*(k=='textMaxWidth' and sx or sy) end
        end
        e:updateAnchorDeltas()
    end
    panel:updateAbsolutePosition()
end

function ContractorMapPreviewLifecycle.bind(element,statusText)
    if element.chMapLifecycleBound then return end
    element.chMapLifecycleBound=true
    local open,close=element.onOpen,element.onClose
    element.onOpen=function(self,...)
        self.chMapPreviewOpen=true
        self.chPreviewFailed=false
        return open(self,...)
    end
    element.onClose=function(self,...)
        if not self.chMapPreviewOpen then return end
        self.chMapPreviewOpen=false
        return close(self,...)
    end
    -- Scope the fix to this preview. Never replace the shared PDA/HUD class.
    if element.layout~=nil then
        element.layout.getMapPosition=function(layout)
            local w,h=layout:getMapSize()
            local function axis(pos,size,mapSize,offset)
                if not finite(pos) or not finite(size) or not finite(mapSize) or mapSize<=0
                    or not finite(offset) then error('Invalid contractor map dimensions') end
                local centered=pos+(size-mapSize)*0.5
                -- A zoomed-out map may be smaller than its viewport. Centre it
                -- instead of passing reversed limits into native math.clamp.
                if mapSize<=size then return centered end
                return math.max(pos+size-mapSize,math.min(pos,centered+mapSize*offset))
            end
            return axis(layout.posX,layout.width,w,layout.centerOffsetXFactor),
                axis(layout.posY,layout.height,h,layout.centerOffsetYFactor)
        end
    end
    local draw=element.draw
    if draw~=nil then
        element.draw=function(self,...)
            if self.chPreviewFailed then return end
            local ok,reason=pcall(draw,self,...)
            if not ok then
                self.chPreviewFailed=true
                if statusText~=nil then statusText:setText('Map preview unavailable. Other controls remain available; close and reopen to retry.') end
                Logging.warning('[ContractorHarvesting] Map preview disabled: %s',tostring(reason))
            end
        end
    end
end
