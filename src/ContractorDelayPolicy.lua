-- Save-owned promises and receipts. No scheduler changes or invented ETA.
local root=ContractorHarvesting
local HOUR,MINUTE=3600000,60000
local function finite(n) return type(n)=='number' and n==n and math.abs(n)<math.huge end
local function manager(self) return self.workerOwner or self end
local function round(n) return math.floor(n*100+0.5)/100 end
local function authoritative(farm)
 local m=g_currentMission
 return m and m.getIsServer and m:getIsServer() and m.addMoney
  and not (m.missionDynamicInfo and m.missionDynamicInfo.isMultiplayer)
  and finite(farm) and farm>0 and g_farmManager and g_farmManager:getFarmById(farm)~=nil
end
local function invoiceAvailable(record)
 if not record.rffInvoice then return true end
 local env=_G.FS25_DM_RealisticFarmFinance
 local r=env and env.RFF_RealisticFarmFinance
 local invoices=r and r.manager and r.manager.invoices
 return invoices and invoices.alive and type(invoices.billContractor)=='function'
end
local function records(self)
 local result={}
 for _,owner in ipairs({self,self.parallelWorker}) do
  for _,b in ipairs(owner.queuedBookings or {}) do if b.workOrderId then result[b.workOrderId]={record=b,owner=owner,pending=true} end end
  if owner.activeBooking and owner.activeBooking.workOrderId then result[owner.activeBooking.workOrderId]={record=owner.activeBooking,owner=owner,pending=true} end
  for _,b in ipairs(owner.deferredRecoveryOperations or {}) do if b.workOrderId then result[b.workOrderId]={record=b,owner=owner,recovery=true} end end
  if owner.restoredActiveContractor and owner.restoredActiveContractor.workOrderId then result[owner.restoredActiveContractor.workOrderId]={record=owner.restoredActiveContractor,
      owner=owner,recovery=true} end
  if owner.activeJob and owner.activeJob.workOrderId then result[owner.activeJob.workOrderId]={record=owner.activeJob,owner=owner,job=true} end
 end
 return result
end
function root:getDelayPolicy(record)
 local m=manager(self)
 return record and m.delayPolicies and m.delayPolicies[record.workOrderId] or nil
end
local function newPolicy(self,record,offer)
 local p=offer or {legacy=true,deadline=(self:getAppointmentClock() or 0)+(record.remainingDelayMs or 0)}
 p.workOrderId,p.bookingId,p.farmId=record.workOrderId,record.bookingId,record.farmId
 p.fieldName,p.fieldIdOrIndex=tostring(record.fieldName or 'field'),tostring(record.fieldIdOrIndex or '')
 p.rffInvoice=record.rffInvoice==true
 p.originalPrice=math.max(0,record.price or 0)
 p.premium=math.max(0,record.startPremium or 0)
 p.baseFee=math.max(0,(record.baseHarvesting or 0)+(record.strawCharge or 0))
 p.eligibleMs,p.excludedMs,p.unknownMs,p.paidTotal,p.noticeSeq=0,0,0,0,0
 p.creditState='NONE';p.lastClock=nil;p.lastCause=nil
 return p
end
function root:delayNotice(p,title,text,key)
 p.notice=text
 if not authoritative(p.farmId) then return false end
 local phone=g_currentMission.derwenPhoneAPI
 if phone and type(phone.sendNotification)=='function' and tonumber(phone.version or 0)>=2 then
  local ok,accepted=pcall(phone.sendNotification,'Contractor Service',title,text,
   {sourceId='FS25_ContractorHarvesting',category='contractor',farmId=p.farmId,dedupKey=key})
  if ok and accepted==true then return true end
 end
 if g_currentMission:getFarmId()==p.farmId and g_currentMission.addIngameNotification then
  g_currentMission:addIngameNotification(FSBaseMission.INGAME_NOTIFICATION_INFO,text)
 end
 -- Office receipt remains available even without an on-screen/Phone delivery.
 return true
end
local function cause(self,item)
 local b,owner=item.record,item.owner
 if item.recovery or self.persistenceRecoveryError or owner.persistenceRecoveryError
  or owner.restoredActiveContractor or owner.restoredReturningEquipment
  or #(owner.deferredRecoveryOperations or {})>0 or b.restoredSupportAdoptionPending then return 'RECOVERY',false end
 if not owner:canHireOnField(owner:getFieldByIdOrIndex(b.fieldIdOrIndex),b.farmId) then return 'FIELD_ACCESS',false end
 if b.supportAreaBlocked then return 'DELIVERY_OBSTRUCTION',false end
 if self:getIsRainingNow() then return 'RAIN',false end
 -- A free-form reason is insufficient evidence to award money.
 if b.blockedReason then return 'UNRESOLVED_HOLD',false end
 if owner.activeBooking==b and owner.hiredSupportEquipment and (owner.hiredSupportEquipment.pendingLoads or 0)>0 then
  return 'SUPPORT_LOADING',true
 end
 for _,crew in ipairs({self,self.parallelWorker}) do
  local job=crew.activeJob
  if job and (job.pausedReason or job.state=='PAUSED' or tostring(job.state):find('WAITING_UNLOAD',1,true)) then return 'PLAYER_HOLD',false end
 end
 if item.pending and ((self.activeJob and self.activeJob~=b) or
  (self.parallelWorker and self.parallelWorker.activeJob and self.parallelWorker.activeJob~=b)) then
  return 'CREW_CAPACITY',true
 end
 return 'UNKNOWN',false
end
local reasons={CREW_CAPACITY='crews committed to earlier work',SUPPORT_LOADING='support equipment is loading',
 PLAYER_HOLD='earlier work is paused or awaiting unloading',RECOVERY='saved equipment is being recovered',FIELD_ACCESS='field access is unavailable',
 DELIVERY_OBSTRUCTION='the delivery area is obstructed',RAIN='rain is affecting attendance',
 UNRESOLVED_HOLD='a dispatch hold needs attention',UNKNOWN='the dispatch cause is not yet established'}
local function notify(self,p,now)
 if p.cancelled or p.arrivedAt or not p.deadline then return end
 local reason=reasons[p.lastCause] or reasons.UNKNOWN
 local atRisk=now>=p.deadline-30*MINUTE and now<p.deadline and p.lastEligible
 local late=now>=p.deadline+30*MINUTE
 local kind=atRisk and 'risk' or (late and 'late' or nil)
 if not kind then return end
 local changed=p.lastNoticeCause~=p.lastCause and now-(p.lastNoticeAt or 0)>=HOUR
 if (kind=='risk' and p.riskNotified) or (kind=='late' and p.lateNotified and not changed) then return end
 if p.noticeSeq>=4 then return end
 local text=string.format('Booking #%s, %s: %s. %s. ETA unavailable; the original attendance window is unchanged.',
  tostring(p.bookingId),p.fieldName,kind=='risk' and 'attendance window at risk' or 'attendance window missed',reason)
 local sequence=p.noticeSeq+1
 if self:delayNotice(p,'Contractor delay',text,'delay:'..p.workOrderId..':'..sequence) then
  p.noticeSeq=sequence;p.lastNoticeAt=now;p.lastNoticeCause=p.lastCause
  if kind=='risk' then p.riskNotified=true else p.lateNotified=true end
 end
end
local function creditRecord(p)
 return {bookingId=p.bookingId,workOrderId=p.workOrderId,farmId=p.farmId,fieldName=p.fieldName,
  fieldIdOrIndex=tonumber(p.fieldIdOrIndex) or p.fieldIdOrIndex,rffInvoice=p.rffInvoice}
end
local charge=root.chargeFarm
function root:chargeFarm(farm,amount,moneyType,record,category)
 local p=self:getDelayPolicy(record)
 if amount<0 and not p and record and record.workOrderId then
  local m=manager(self);m.delayPolicies=m.delayPolicies or {}
  p=newPolicy(self,record);m.delayPolicies[record.workOrderId]=p
 end
 if amount<0 and p then
  if record._delayRefundCovered then return true end
  if p.creditState=='REVIEW' or not authoritative(farm) or not invoiceAvailable(record) then return false end
  amount=-round(math.min(-amount,math.max(0,p.originalPrice-p.paidTotal)))
  if amount==0 then return true end
  local previous=p.creditState;p.creditState='REVIEW'
  local ok,result=pcall(charge,self,farm,amount,moneyType,record,category)
  if not ok or result~=true then p.notice='Refund needs financial review. No automatic replay.';return false end
  p.paidTotal=round(p.paidTotal-amount);p.creditState=previous
  return true
 end
 return charge(self,farm,amount,moneyType,record,category)
end
local function settle(self,p,record)
 if not p.creditDue or p.creditDue<=0 or p.creditState~='NONE' or p.cancelled then return end
 local bill=record or creditRecord(p)
 if not authoritative(p.farmId) or not invoiceAvailable(bill) then return end
 local value=round(math.min(p.creditDue,math.max(0,p.originalPrice-p.paidTotal)))
 if value<=0 then return end
 p.creditState='REVIEW' -- reserve before financial callbacks; ambiguous failures are never replayed
 local ok,success=pcall(charge,self,p.farmId,-value,nil,bill,'refund')
 if not ok or success~=true then
  p.notice='Lateness credit needs financial review. No automatic replay.';return
 end
 p.creditState='PAID';p.paidTotal=round(p.paidTotal+value)
 if record then
  record.price=math.max(0,(record.price or 0)-value)
  record.basePrice=math.max(0,(record.basePrice or record.price+value)-value)
 end
 self:delayNotice(p,'Contractor credit',string.format('Booking #%s, %s: lateness credit %.2f applied (%s).',
  tostring(p.bookingId),p.fieldName,value,p.creditKind),'credit:'..p.workOrderId)
end
function root:updateDelayPolicies(dt)
 if self~=root or not g_currentMission or not g_currentMission.getIsServer or not g_currentMission:getIsServer() then return end
 local now=self:getAppointmentClock();if not finite(now) then return end
 self.delayPolicies=self.delayPolicies or {}
 local current=records(self)
 local scale=g_currentMission.getEffectiveTimeScale and g_currentMission:getEffectiveTimeScale() or nil
 for id,item in pairs(current) do
  local b=item.record
  local p=self.delayPolicies[id]
  if not p and item.pending then p=newPolicy(self,b);self.delayPolicies[id]=p end
  if p and not p.cancelled and not p.arrivedAt then
   local code,eligible=cause(self,item)
   local delta=p.lastClock and now-p.lastClock or 0
   if self._delayClockReady and delta>=0 and finite(scale) and delta<=(dt or 0)*scale+100 then
    local late=math.max(0,now-math.max(p.lastClock or now,p.deadline))
    if code==p.lastCause and eligible and p.lastEligible then p.eligibleMs=p.eligibleMs+late
    elseif code==p.lastCause and code~='UNKNOWN' and not eligible then p.excludedMs=p.excludedMs+late
    else p.unknownMs=p.unknownMs+late end
   elseif delta>0 then p.unknownMs=p.unknownMs+math.max(0,now-math.max(p.lastClock,p.deadline)) end
   p.lastClock,p.lastCause,p.lastEligible=now,code,eligible
   if item.job and (b.state=='LOADED' or b.state=='PREPARING' or b.state=='RUNNING') then
    p.arrivedAt=now
    local goodwill=not p.legacy and p.goodwill and (p.eligibleMs>=4*HOUR and .10 or (p.eligibleMs>=2*HOUR and .05 or 0)) or 0
    local premium=not p.legacy and p.eligibleMs>0 and p.premium or 0
    p.creditDue=round(math.max(premium,p.baseFee*goodwill))
    p.creditKind=premium>=p.baseFee*goodwill and 'urgency premium' or 'goodwill reduction'
   else notify(self,p,now) end
  end
 end
 for id,p in pairs(self.delayPolicies) do
  settle(self,p,current[id] and current[id].record)
  -- Retain unresolved financial claims; prune ordinary finished receipts.
  if not current[id] and p.creditState~='REVIEW' and (p.cancelled or p.creditState=='PAID' or not p.arrivedAt or (p.creditDue or 0)==0) then
   self.delayPolicies[id]=nil
  end
 end
 self._delayClockReady=true
end
local build=root.buildQuoteFromArgs
function root:buildQuoteFromArgs(...)
 local q,err=build(self,...);if not q then return q,err end
 local now=self:getAppointmentClock();if not finite(now) then return nil,'Calendar unavailable; reopen the quote.' end
 local option=q.startOption or self:getStartOption(q.startOptionId)
 local package=q.harvesterPackage or self:getHarvesterPackage(q.harvesterPackageId)
 local multiplier=package and (package.id=='small' and .85 or ((package.id=='large' or package.id=='forage') and 1.2 or 1)) or 1
 local startAt=q.appointmentAt or now+(q.delayMs or 0)
 local deadline=q.appointmentAt and startAt+2*HOUR or startAt+2*HOUR
 if q.startOptionId=='emergency' or q.startOptionId=='priority' then
  startAt=now+(option.minHours or 0)*multiplier*HOUR
  deadline=now+(option.maxHours or 0)*multiplier*HOUR
 end
 q._delayOffer={startAt=startAt,deadline=deadline,quotedAt=now,goodwill=manager(self).delayGoodwill==true}
 return q,err
end
local quoteText=root.getQuoteDialogText
function root:getQuoteDialogText(q)
 local text=quoteText(self,q);local p=q and q._delayOffer
 if not p then return text end
 return text..'\n\nAttendance window: '..self:getAppointmentLabel(p.startAt)..' to '..self:getAppointmentLabel(p.deadline)..
  '\nOriginal window retained if ETA changes. Contractor-controlled lateness refunds the urgency premium. '..
  (p.goodwill and 'Goodwill: 5% after 2 eligible late hours; 10% after 4 (base service only).' or 'Optional goodwill discounts: off.')..
  ('\nGreater credit only; no stacking. Weather, access, obstruction, recovery and unknown delays excluded. Cancel unstarted service '
      .. 'without normal penalty after 4 eligible late hours; delivered support remains chargeable.')
end
local book=root.createBookingFromQuote
function root:createBookingFromQuote(q)
 local now=self:getAppointmentClock()
 if q and q._delayOffer and now and now>q._delayOffer.deadline then return 'Quoted attendance window expired. Reopen the quote; no payment taken.' end
 local id=self.nextBookingId;local result=book(self,q)
 if q and q._delayOffer and self.nextBookingId~=id then
  local b=self:findBooking(id)
  if b then
   local offer={};for k,v in pairs(q._delayOffer) do offer[k]=v end
   local m=manager(self);m.delayPolicies=m.delayPolicies or {};m.delayPolicies[b.workOrderId]=newPolicy(self,b,offer)
  end
 end
 return result
end
local cancellation=root.getBookingCancellationQuote
function root:getBookingCancellationQuote(b)
 local p=self:getDelayPolicy(b)
 if p and not p.legacy and not p.arrivedAt and p.eligibleMs>=4*HOUR then
  local owner=self
  if self==root and self.parallelWorker and self.parallelWorker.activeBooking==b then owner=self.parallelWorker end
  local hire=owner.hiredSupportEquipment
  local delivered=owner.activeBooking==b and hire and hire.reservedForBookingId==b.bookingId
   and (hire.pendingLoads or 0)==0 and hire.tractor and hire.trailer
   and owner:operationUsesSupport(b)
  local retained=delivered and (b.supportCharge or 0) or 0
  local price=b.price or 0
  return {invoiceValue=price,cancellationFee=0,refund=math.max(0,price-retained),delayWaiver=true,supportRetained=retained}
 end
 return cancellation(self,b)
end
local cancel=root.consoleCommandCancelBooking
function root:consoleCommandCancelBooking(id)
 local b=self:findBooking(tonumber(id));if not b then return cancel(self,id) end
 local m=manager(self);m.delayPolicies=m.delayPolicies or {}
 local p=self:getDelayPolicy(b)
 if not p then p=newPolicy(self,b);m.delayPolicies[b.workOrderId]=p end
 if p.creditState=='REVIEW' then return 'Booking retained: its refund needs financial review; no automatic replay.' end
 local q=self:getBookingCancellationQuote(b);local refund=q.refund or 0
 if not p.cancelPaid and refund>0 then
  if not self:chargeFarm(b.farmId,-refund,nil,b,'refund') then return 'Booking retained: refund unavailable or needs financial review.' end
 end
 p.cancelPaid=true;b._delayRefundCovered=true
 local ok,result=pcall(cancel,self,id)
 b._delayRefundCovered=nil
 if not ok then p.creditState='REVIEW';b.blockedReason='Cancellation cleanup needs financial review';p.notice='Refund recorded; cancellation cleanup needs review.';return p.notice end
 p.cancelled=true
 if q.delayWaiver then return string.format('Booking cancelled: lateness penalty waived. Refunded %.2f; delivered support retained %.2f.',refund,q.supportRetained or 0) end
 return result
end
local update=root.update
function root:update(dt)
 update(self,dt)
 if self==root then self:updateDelayPolicies(dt) end
end
local numberFields={'workOrderId','bookingId','farmId','startAt','deadline','quotedAt','originalPrice','premium','baseFee',
 'eligibleMs','excludedMs','unknownMs','paidTotal','noticeSeq','lastNoticeAt','lastClock','arrivedAt','creditDue'}
local stringFields={'fieldName','fieldIdOrIndex','creditState','creditKind','notice','lastCause','lastNoticeCause'}
local boolFields={'legacy','goodwill','rffInvoice','riskNotified','lateNotified','lastEligible','cancelPaid','cancelled'}
local save=root.savePersistenceToXML
function root:savePersistenceToXML(xml,key)
 local result=save(self,xml,key);if self~=root or not result then return result end
 xml:setInt(key..'.delayPolicy#version',1);xml:setBool(key..'.delayPolicy#goodwill',self.delayGoodwill==true)
 local ids={};for id in pairs(self.delayPolicies or {}) do ids[#ids+1]=id end;table.sort(ids)
 xml:setInt(key..'.delayPolicy#count',#ids)
 for i,id in ipairs(ids) do
  local p=self.delayPolicies[id];local path=key..'.delayPolicy.record('..(i-1)..')'
  for _,name in ipairs(numberFields) do if p[name]~=nil then xml:setString(path..'#'..name,string.format('%.3f',p[name])) end end
  for _,name in ipairs(stringFields) do if p[name]~=nil then xml:setString(path..'#'..name,p[name]) end end
  for _,name in ipairs(boolFields) do xml:setBool(path..'#'..name,p[name]==true) end
 end
 return result
end
local previousLoadPersistenceFromXML=root.loadPersistenceFromXML
function root:loadPersistenceFromXML(xml,key)
 local result=previousLoadPersistenceFromXML(self,xml,key);if self~=root or not xml or not key then return result end
 self.delayPolicies={};self.delayGoodwill=xml:getBool(key..'.delayPolicy#goodwill',false);self._delayClockReady=false
 local count=xml:getInt(key..'.delayPolicy#count',0)
 if count<0 or count>10000 or (count>0 and xml:getInt(key..'.delayPolicy#version')~=1) then self.persistenceRecoveryError='Invalid delay policy save';return result end
 for i=0,count-1 do
  local p={};local path=key..'.delayPolicy.record('..i..')'
  for _,name in ipairs(numberFields) do
   local raw=xml:getString(path..'#'..name);local n=raw and tonumber(raw)
   if raw and (not finite(n) or n<0 or n>1e12) then self.persistenceRecoveryError='Invalid delay policy number';return result end
   p[name]=n
  end
  for _,name in ipairs(stringFields) do p[name]=xml:getString(path..'#'..name) end
  for _,name in ipairs(boolFields) do p[name]=xml:getBool(path..'#'..name,false) end
  if not p.workOrderId or p.workOrderId<=0 or p.workOrderId%1~=0 or not p.farmId or p.farmId<=0 or p.farmId%1~=0
   or (not p.legacy and (not p.startAt or not p.deadline or p.startAt>p.deadline)) or not p.deadline or not p.originalPrice or
   not p.paidTotal or p.paidTotal>p.originalPrice+.01 or not p.eligibleMs or not p.excludedMs or not p.unknownMs or
   not p.premium or not p.baseFee or not p.noticeSeq or not p.fieldName or
   (p.creditState~='NONE' and p.creditState~='PAID' and p.creditState~='REVIEW') or self.delayPolicies[p.workOrderId] then
   self.persistenceRecoveryError='Invalid delay policy record';return result
  end
  self.delayPolicies[p.workOrderId]=p
 end
 return result
end
local settings=root.updateUnloadGameSetting
function root:updateUnloadGameSetting(frame)
 settings(self,frame)
 if not self.unloadGameSettingEnabled or not frame.gameSettingsLayout or not frame.multiFuelUsage or not frame.multiFuelUsage.parent then return end
 local row=frame.chContractorGoodwillRow
 if not row then
  row=frame.multiFuelUsage.parent:clone(frame.gameSettingsLayout,false,true);frame.chContractorGoodwillRow=row
  row.elements[2]:setText('Contractor goodwill (new bookings)')
  local control=row.elements[1];control.target=frame
  control:setTexts({'Off','On (5% / 10%)'})
  control.onClickCallback=function(_,index) manager(self).delayGoodwill=index==2 end
  local tooltip=control:getDescendantByName('ignore')
  if tooltip then tooltip:setText('Optional base-service goodwill for new bookings: 5% after 2 contractor-controlled late hours, 10% after 4. Never stacks with urgency-premium refunds.') end
  frame.gameSettingsLayout:invalidateLayout()
 end
 row.elements[1]:setState(manager(self).delayGoodwill and 2 or 1)
end
if ContractorOfficeScreen then
 local screen=ContractorOfficeScreen;local details=screen.renderDetails
 function screen:renderDetails()
  details(self)
  local reviews={}
  for _,claim in pairs(self.manager and self.manager.delayPolicies or {}) do
   if claim.creditState=='REVIEW' then reviews[#reviews+1]='Booking #'..tostring(claim.bookingId)..': '..(claim.notice or 'Financial review required; no automatic replay.') end
  end
  if #reviews>0 then table.sort(reviews);self.detailText:setText(self.detailText:getText()..'\n\nFinancial review required:\n'..table.concat(reviews,'\n')) end
  local b=self.selectedRow and self.selectedRow.record
  local p=self.manager and self.manager:getDelayPolicy(b)
  if p and self.kind~='hires' then
   local text=p.legacy and 'Legacy booking: advisory delays only.' or
    ('Attendance window: '..self.manager:getAppointmentLabel(p.startAt)..' to '..self.manager:getAppointmentLabel(p.deadline))
   text=text..string.format('\nEligible lateness: %s | credit status: %s | credited: %.2f',self.manager:formatDuration(p.eligibleMs),p.creditState,p.paidTotal)
   if p.notice then text=text..'\n'..p.notice end
   self.detailText:setText(self.detailText:getText()..'\n\n'..text)
  end
 end
end
local delete=root.deleteMap
function root:deleteMap()
 local frame=self.unloadGameSettingsFrame
 if frame and frame.chContractorGoodwillRow then frame.chContractorGoodwillRow:delete();frame.chContractorGoodwillRow=nil end
 delete(self);self.delayPolicies=nil;self.delayGoodwill=false;self._delayClockReady=false
end
