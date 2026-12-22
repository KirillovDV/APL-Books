-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Paint small controls using KOReader's regional UI waveform. Kindle MTK
-- maps "fast" to 1-bit DU, which loses the greys in the track and label.
-- "ui" goes through AUTO, without partial-to-full refresh promotion.
local M=require("ui/uimanager")
local Device=require("device")
local Screen=Device.screen
local Geom=require("ui/geometry")
local time=require("ui/time")
local floor,ceil,min,max=math.floor,math.ceil,math.min,math.max
local cadence=time.s(.034)
return function(Layer)
function Layer:stopDrag()
    self.menu_pan=nil
    if self.pending_drag then M:unschedule(self.pending_drag) end
    self.pending_drag,self.last_drag,self.drag,self.drag_pos=nil,nil,nil,nil
end

-- On PW6, KOReader's ordinary threshold is 66 px. Waiting that long
-- would make short slider movements look like taps. Only the primary
-- contact that began on this control receives a lower movement threshold.
-- Nothing is written to the system detector or to the user's preferences.
function Layer:beginContact(hit)
    self:stopDrag()
    if not hit or not hit.drag then return end
    local input=Device.input
    local detector=input and input.gesture_detector
    if not detector or not detector.getContact or detector.contact_count~=1 then return end
    local finger=detector:getContact(input.main_finger_slot)
    if not finger or not finger.down or finger.ges_dec~=detector or finger.buddy_contact then return end
    local tolerance=max(3,Screen:scaleByDPI(3))
    if not detector.PAN_THRESHOLD or detector.PAN_THRESHOLD<=tolerance then return end
    -- The engine drops this reference on lift. Counts, timer operations and
    -- the active slot table must stay shared with the original detector.
    finger.ges_dec=setmetatable({PAN_THRESHOLD=tolerance},{__index=detector,__newindex=detector})
end

function Layer:moveDrag(x,y,release)
    if not self.drag then return end
    local now=time.now()
    if not release and self.last_drag and now-self.last_drag<cadence then
        self.drag_pos={x,y}
        if not self.pending_drag then
            local frame=self:f()
            self.pending_drag=function()
                self.pending_drag=nil
                local pos=self.drag_pos
                self.drag_pos=nil
                if self.closed or self:f()~=frame or not self.drag or not pos then return end
                if M:getTopmostVisibleWidget()~=self then self:stopDrag() return end
                self.last_drag=time.now()
                self.owner:protect(function() self.drag(pos[1],pos[2],false) end)
            end
            M:scheduleIn(time.to_s(cadence-now+self.last_drag),self.pending_drag)
        end
        return
    end
    local update=self.drag
    if release then self:stopDrag()
    else
        if self.pending_drag then M:unschedule(self.pending_drag) end
        self.pending_drag,self.drag_pos=nil,nil
        self.last_drag=now
    end
    update(x,y,release)
end

-- Each painter repaints its *entire* small rectangle from model state, with no
-- overlay shading or page redraw. KOReader performs the framebuffer transfer.
function Layer:patch(x,y,w,h,draw)
    if self.closed then return end
    local scale=self.scale
    if not scale or self.dimen.w~=Screen:getWidth() or self.dimen.h~=Screen:getHeight() then
        return self:refresh()
    end
    local l,t=max(0,floor(x*scale)),max(0,floor(y*scale))
    local r,b=min(self.dimen.w,ceil((x+w)*scale)),min(self.dimen.h,ceil((y+h)*scale))
    if r<=l or b<=t then return end
    if draw and (self.paint_patch or not M._dirty[self]) and M:getTopmostVisibleWidget()==self then
        local patch=self.paint_patch or {frame=self:f(),draw={}}
        -- Multiple samples (even from different controls) can precede the
        -- next framebuffer flush. Paint each control once, even when its
        -- label and moving thumb request separate display updates.
        patch.draw[draw]=draw
        self.paint_patch=patch
    else self.paint_patch=nil end
    M:setDirty(self,"ui",Geom:new{x=l,y=t,w=r-l,h=b-t},false)
end

-- The old and new positions bound the whole segment that changes colour.
-- Pad both ends for the rounded cap and physical pixel rounding.
function Layer:track(x,y,w,before,after,radius,draw)
    if before==after then return end
    local lo,hi=min(before,after),max(before,after)
    local half_height=min(17,radius)
    self:patch(x+w*lo-radius,y-half_height,(hi-lo)*w+radius*2,half_height*2,draw)
end

function Layer:dropInk()
    self:stopDrag()
    self.paint_patch=nil
    if self.meter_scratch then self.meter_scratch:free() self.meter_scratch=nil end
end
end
