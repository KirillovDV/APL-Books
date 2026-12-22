-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- ReaderCropping owns the view mode, persisted odd/even boxes, coordinates
-- and restoration. Replace its temporary controls before the first paint.
local Device=require("device")
local Screen=Device.screen
local M=require("ui/uimanager")
local Canvas=require("books/canvas")
local Geom=require("ui/geometry")
local floor,ceil,min,max=math.floor,math.ceil,math.min,math.max
local function bound(n,a,b) return max(a,min(b,n)) end
local function round(n) return floor(n+.5) end
local Crop={}
local function viewport(c) return Screen:getHeight()-c:px(162) end
function Crop.attach(p)
    local ui=p.ui
    local crop=ui.cropping
    if not crop or not Device:isTouchDevice() then return end
    local start,exit=crop.onPageCrop,crop.exitPageCrop
    local rotate=ui.view.onSetRotationMode
    function ui.view:onSetRotationMode(mode)
        -- BBoxWidget stores physical coordinates and the original portrait
        -- viewport. Restore that viewport before ReaderView changes axes.
        if crop.books_panel and mode and mode~=Screen:getRotationMode() then crop:onCancelPageCrop() end
        return rotate(self,mode)
    end
    function crop:onPageCrop(mode)
        if mode=="auto" or mode=="none" or p.detached then return start(self,mode) end
        if self.books_panel then return true end
        if not p.before_crop then p:startBookCrop() end
        if p.layer then p.layer:close() end
        local handled=start(self,mode)
        if not handled or not self.crop_dialog then return handled end
        M:close(self.crop_dialog,"ui")
        p:emit("SetDimensions",Geom:new{w=Screen:getWidth(),h=viewport(Canvas.new(nil))})
        local f={box=self.bbox_widget}
        local panel=p:open("crop",f)
        self.crop_dialog=panel
        self.books_panel=panel
        f.cancel=function() if self.books_panel==panel then self:onCancelPageCrop() end end
        f.apply=function() if self.books_panel==panel then self:onConfirmPageCrop() end end
        -- Include a close requested by a key or by another widget. The two
        -- callbacks above already close via UIManager and call exitPageCrop.
        panel.close=f.cancel
        panel.back=f.cancel
        panel.onBooksCenter=function() return true end
        return true
    end
    function crop:exitPageCrop(confirmed)
        self.books_panel=nil
        local old=p.before_crop
        p.before_crop=nil
        if old then
            if not confirmed then ui.config.configurable.trim_page=old.trim end
            p.chrome=old.chrome
        end
        return exit(self,confirmed)
    end
end

-- Mark only the four strips containing the old and new frame and the bottom
-- controls. UIManager normally combines even rectangles that only touch
-- at an edge. Use its strict intersection test on these strips alone, so
-- meeting at a corner doesn't turn four edges into a refresh of the page.
local Band=Geom:new{openIntersectWith=Geom.intersectWith}
local function dirty(s,c,a,b,previous,next_percent)
    local pad=c:px(11)
    local function band(l,t,r,bt)
        l,t,r,bt=floor(l),floor(t),ceil(r),ceil(bt)
        if r>l and bt>t then M:setDirty(s,"ui",Band:new{x=l,y=t,w=r-l,h=bt-t},false) end
    end
    local function perimeter(old,new)
        local x0=max(0,min(old.x0,new.x0)-pad)
        local x1=min(Screen:getWidth(),max(old.x1,new.x1)+pad)
        local y0=max(0,min(old.y0,new.y0)-pad)
        local y1=min(viewport(c),max(old.y1,new.y1)+pad)
        -- Clamp the corner handles inside the visible page just like paint.
        local tx0=min(x1,ceil(max(old.x0,new.x0,c:px(9))+pad))
        local tx1=max(tx0,floor(min(old.x1,new.x1,Screen:getWidth()-c:px(9))-pad))
        local ty0=min(y1,ceil(max(old.y0,new.y0,c:px(9))+pad))
        local ty1=max(ty0,floor(min(old.y1,new.y1,viewport(c)-c:px(9))-pad))
        band(x0,y0,x1,ty0) band(x0,ty1,x1,y1)
        band(x0,ty0,tx0,ty1) band(tx1,ty0,x1,ty1)
    end
    -- A tap may jump from a small detected text box to an almost full
    -- page. In that case none of the intervening pixels needs refreshing.
    if max(math.abs(a.x0-b.x0),math.abs(a.x1-b.x1),math.abs(a.y0-b.y0),math.abs(a.y1-b.y1))>pad*4 then
        perimeter(a,a)
        perimeter(b,b)
    else
        perimeter(a,b)
    end
    local left=(c.w-418)/2
    local start,finish=0,20
    if previous and next_percent then start,finish=min(previous,next_percent),max(previous,next_percent) end
    local top=c.h-162
    band(c:px(left+418*start/20-18),c:px(top+45),c:px(left+418*finish/20+18),c:px(top+83))
    if not previous or not next_percent or round(previous)~=round(next_percent) then
        band(c:px(left+181),c:px(top+93),c:px(left+435),c:px(top+148))
    end
end

function Crop.view(s,c,f)
    local widget=f.box
    local v=widget.view
    local x0,y0=v.state.offset.x,v.state.offset.y
    local pw,ph=v.page_area.w,v.page_area.h
    if not pw or pw<1 or not ph or ph<1 then return end
    local x1=min(x0+pw,Screen:getWidth())
    local y1=min(y0+ph,viewport(c))
    pw,ph=x1-x0,y1-y0
    local least=min(c:px(18),floor(min(pw,ph)/4))
    local function clamp(box)
        local l=bound(round(box.x0),x0,x1-least)
        local t=bound(round(box.y0),y0,y1-least)
        return {x0=l,y0=t,x1=bound(round(box.x1),l+least,x1),y1=bound(round(box.y1),t+least,y1)}
    end
    if not widget.screen_bbox then
        widget.screen_bbox=clamp(widget:getScreenBBox(widget.page_bbox))
        f.initial=widget.screen_bbox
    end
    local a=widget.screen_bbox
    local function change(box,percent)
        local before=widget.screen_bbox
        local b=clamp(box)
        if before.x0==b.x0 and before.x1==b.x1 and before.y0==b.y0 and before.y1==b.y1 and f.percent==percent then return end
        widget.screen_bbox=b
        local previous=f.percent
        f.percent=percent
        dirty(s,c,before,b,previous,percent)
    end
    local function inset(tx,_,release)
        local ratio=bound((tx-(c.w-418)/2)/418,0,1)
        local pct=ratio*20
        if release then pct=round(pct) end
        local dx,dy=pw*pct/100,ph*pct/100
        change({x0=x0+dx,y0=y0+dy,x1=x1-dx,y1=y1-dy},pct)
    end
    local l,t,r,b=a.x0/c.s,a.y0/c.s,a.x1/c.s,a.y1/c.s
    local function stroke(color,k)
        c:rect(l,t,r-l,k,color) c:rect(l,b-k,r-l,k,color)
        c:rect(l,t,k,b-t,color) c:rect(r-k,t,k,b-t,color)
    end
    stroke(c.rev,3) stroke(c.fg,1.5)
    -- A tap by an edge moves only that edge, a drag takes the nearest corner
    -- or side along with the finger. Do not let the handles cross.
    local function drag(col,row)
        return function(x,y)
            local rect=widget.screen_bbox
            local nextbox={x0=rect.x0,y0=rect.y0,x1=rect.x1,y1=rect.y1}
            if col==1 then nextbox.x0=min(c:px(x),rect.x1-least)
            elseif col==3 then nextbox.x1=max(c:px(x),rect.x0+least) end
            if row==1 then nextbox.y0=min(c:px(y),rect.y1-least)
            elseif row==3 then nextbox.y1=max(c:px(y),rect.y0+least) end
            change(nextbox)
        end
    end
    local function adjust(x,y)
        local dx,dy=(x-l)/max(1,r-l),(y-t)/max(1,b-t)
        local col=dx<.25 and 1 or dx>.75 and 3 or 2
        local row=dy<.25 and 1 or dy>.75 and 3 or 2
        if col==2 and row==2 then return end
        drag(col,row)(x,y)
    end
    c:hit("area",0,0,c.w,c.h-162,adjust)
    for col=1,3 do
        for row=1,3 do
            if col~=2 or row~=2 then
                local x=col==1 and l or col==2 and (l+r)/2 or r
                local y=row==1 and t or row==2 and (t+b)/2 or b
                if col~=2 and row~=2 then
                    local cx=bound(x,9,c.w-9)
                    local cy=bound(y,9,c.h-171)
                    c:disc(cx,cy,17,c.rev) c:disc(cx,cy,12,c.fg)
                end
                local move=drag(col,row)
                c:hit("corner:"..col..":"..row,x-28,y-28,56,56,move,nil,move)
            end
        end
    end
    local left=(c.w-418)/2
    local top=c.h-162
    c:rect(0,top,c.w,162,c.bg)
    local pct=f.percent
    if not pct then pct=bound(100*min((a.x0-x0)/pw,(a.y0-y0)/ph,(x1-a.x1)/pw,(y1-a.y1)/ph),0,20) end
    c:center(L("Поля обрезки"),c.w/2,top+28,350,18,"bold")
    c:bar(left,top+61,418,6,pct/20)
    c:disc(left+418*pct/20,top+64,31,c.fg)
    c:hit("cropSlider",left-17,top+37,452,53,function(x) inset(x,nil,true) end,nil,inset)
    c:circle("resetCrop","back",left-47,top+64,function() change(f.initial) end,{d=42,size=21})
    c:pill("cancel",L("Отмена"),left-16,top+94,184,53,f.cancel)
    c:pill("apply",L("Применить")..(f.percent and " · "..round(pct).." %" or ""),
        left+182,top+94,252,53,f.apply,{primary=true})
    f.swipe=function(dir,x,y,distance)
        if dir=="south" and y<42 then f.cancel() return true end
        if not distance or y>top then return true end
        -- Fine adjustment away from a handle uses BBoxWidget's sensitivity.
        -- Dragging the handle itself continues to track the finger 1:1.
        local d=distance/c.s/(widget.fine_factor or 10)
        if dir=="west" or dir=="east" then
            local edge=x<(l+r)/2 and 1 or 3
            drag(edge,2)((edge==1 and l or r)+(dir=="west" and -d or d),y)
        elseif dir=="north" or dir=="south" then
            local edge=y<(t+b)/2 and 1 or 3
            drag(2,edge)(x,(edge==1 and t or b)+(dir=="north" and -d or d))
        end
        return true
    end
end
return Crop
