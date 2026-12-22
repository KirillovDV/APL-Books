-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- A single window for Books. The KOReader document and file manager remain
-- in their original lifecycle. Native forms are free to stack above it.
local Device = require("device")
local Screen = Device.screen
local Input = require("ui/widget/container/inputcontainer")
local GestureRange = require("ui/gesturerange")
local M = require("ui/uimanager")
local Canvas = require("books/canvas")
local Raster = require("books/raster")
local logger = require("logger")
local Layer = Input:extend{ name=L("Книги"), books_layer=true, stop_events_propagation=true }
local Views = {}
Layer.views = Views
require("books/ink")(Layer)

function Layer:init()
    self.ui=self.owner.ui
    self.stack={}
    self.covers_fullscreen=not self.owner.document
    self.covers_header,self.covers_footer=true,true
    self.dithered=self.covers_fullscreen
    self:resize()
    if Device:hasKeys() then
        self.key_events.BooksBack={{Device.input.group.Back}}
        self.key_events.BooksNext={{Device.input.group.PgFwd},{"Right"},{"Down"}}
        self.key_events.BooksPrev={{Device.input.group.PgBack},{"Left"},{"Up"}}
        self.key_events.BooksCenter={{"C"}}
    end
    self.hits={}
end

-- Keep at most one page while a sheet is open (about 2 MiB on PW6).
-- The reader marks a fresh page on every actual repaint. Only sheet-only
-- updates may reuse the saved pixels, before any dimming is drawn.
function Layer:clearPage()
    if self.page_image then self.page_image:free() self.page_image=nil end
    self.fresh_page=nil
end
function Layer:hasPage(bb)
    local src=self.page_image
    return src and src:getWidth()==bb:getWidth() and src:getHeight()==bb:getHeight()
        and src:getType()==bb:getType() and src:getRotation()==bb:getRotation()
        and src:getInverse()==bb:getInverse() and self.page_night==G_reader_settings:isTrue("night_mode")
        and self.page_menu==(self:f().name=="readmenu")
end
function Layer:restorePage(bb)
    if self.fresh_page then
        self:clearPage()
        if bb.stride*bb.h<=8*1024*1024 then
            local ok,copy=pcall(bb.copy,bb)
            if ok then
                self.page_image=copy
                self.page_night=G_reader_settings:isTrue("night_mode")
                self.page_menu=self:f().name=="readmenu"
            end
        end
    elseif self:hasPage(bb) then
        bb:blitFrom(self.page_image,0,0,0,0,bb:getWidth(),bb:getHeight())
    end
end
function Layer:resize()
    self:dropInk()
    self:clearPage()
    self.dimen=Screen:getSize()
    self.ges_events.BooksTouch={}
    for _,name in ipairs({"touch","tap","swipe","multiswipe","hold","pan","pan_release","hold_pan","hold_release","two_finger_swipe"}) do
        table.insert(self.ges_events.BooksTouch,GestureRange:new{ges=name,range=self.dimen})
    end
end
function Layer:onSetDimensions()
    self:resize()
    self:refresh()
end
Layer.onScreenResize=Layer.onSetDimensions

function Layer:refresh(mode, region)
    self.paint_patch=nil
    if self.closed then return end
    if self.dimen.w~=Screen:getWidth() or self.dimen.h~=Screen:getHeight() then self:resize() end
    local target=self
    if self.owner.document and not self.ai_window and not self:f().opaque and (mode=="full" or not self:hasPage(Screen.bb)) then target=self.ui end
    M:setDirty(target,mode or "ui",region)
end

function Layer:f() return self.stack[#self.stack] or {} end

function Layer:push(name,data)
    assert(Views[name],"Books: unknown view "..tostring(name))
    data=data or {}
    data.name=name
    data.page=data.page or 1
    table.insert(self.stack,data)
    self:stopDrag()
    self:refresh()
    return data
end
function Layer:replace(name,data)
    self:remove()
    return self:push(name,data)
end
function Layer:remove()
    self:stopDrag()
    local f=table.remove(self.stack)
    if f and f.leave then f.leave(f) end
end
function Layer:root(name,data)
    while #self.stack>0 do self:remove() end
    self:push(name,data)
end
function Layer:back()
    if self.closed then return true end
    if self:f().prevent_back then self:f().prevent_back() return true end
    if self:f().name=="selection" then self.ui.highlight:onClose() return true end
    if #self.stack<=1 then
        if self.ai_window or self.owner.document or self:f().name=="definition" then self:close()
        elseif self:f().name=="home" then self:push("moreMenu")
        else self:root("home") end
    else
        self:remove()
        self:refresh()
    end
    return true
end
function Layer:dismiss()
    if self.owner.document then self:close()
    else
        while #self.stack>1 do self:remove() end
        self:refresh()
    end
end
function Layer:onCloseWidget()
    if self.closed then return end
    self.closed=true
    self:dropInk()
    self:clearPage()
    if self.owner.layer==self then
        local parent=self.ai_parent
        self.owner.layer=parent and not parent.closed and parent or nil
    end
    while #self.stack>0 do self:remove() end
    self.hits={}
end
function Layer:close()
    if not self.closed then M:close(self,"ui") end
end
function Layer:onBooksNext() self:paginate(1) return true end
function Layer:onBooksPrev() self:paginate(-1) return true end
function Layer:onBooksBack() return self:back() end
function Layer:onBooksCenter()
    if self:f().name=="control" then self:back() else self:push("control") end
    return true
end
function Layer:paginate(delta)
    local f=self:f()
    if f.navigate then return f.navigate(delta) end
    local page=math.max(1,math.min(f.pages or 1,(f.page or 1)+delta))
    if f.page~=page then f.page=page self:refresh("ui") end
end
function Layer:hitAt(x,y)
    for i=#self.hits,1,-1 do
        local b=self.hits[i]
        if x>=b.x and y>=b.y and x<b.x+b.w and y<b.y+b.h then return b end
    end
end
function Layer:touch(g)
    if not g.pos or not self.scale then return true end
    local s=self.scale
    local x,y=g.pos.x/s,g.pos.y/s
    local f=self:f()
    local b=self:hitAt(x,y)
    if f.locked and g.ges~="tap" then return true end
    if g.ges=="touch" then
        self:beginContact(b)
    elseif g.ges=="multiswipe" then
        -- Moving back and forth before lifting can finish with a multiswipe.
        -- Consume it here and commit its final coordinate, just like a swipe.
        self.menu_pan=nil
        if self.drag then
            local end_pos=g.end_pos or g.pos
            self:moveDrag(end_pos.x/s,end_pos.y/s,true)
        end
    elseif g.ges=="pan" or g.ges=="hold_pan" then
        if not self.drag then
            local pos=g.start_pos
            if not pos and g.relative then
                pos={x=g.pos.x-g.relative.x,y=g.pos.y-g.relative.y}
            end
            local start=pos and self:hitAt(pos.x/s,pos.y/s) or not pos and b
            if start and start.drag then self.drag=start.drag
            elseif pos and self.owner.document and f.name=="readmenu" and g.ges=="pan" then
                self.menu_pan={x=pos.x/s,y=pos.y/s}
            end
        end
        self:moveDrag(x,y,false)
    elseif g.ges=="pan_release" or g.ges=="hold_release" then
        local pan=self.menu_pan
        self.menu_pan=nil
        if pan and not self.drag and f.name=="readmenu" and math.abs(y-pan.y)>math.max(32,math.abs(x-pan.x)*1.2) then
            if y>pan.y then self:push("control")
            elseif pan.y>=self.dimen.h/s*.8 then self.owner:home() end
        else self:moveDrag(x,y,true) end
    elseif g.ges=="swipe" then
        self.menu_pan=nil
        if self.drag or (b and b.drag) then
            local dx=({west=-1,east=1})[g.direction] or 0
            local dy=({north=-1,south=1})[g.direction] or 0
            local distance=(g.distance or 0)/s
            self.drag=self.drag or b.drag
            self:moveDrag(g.end_pos and g.end_pos.x/s or x+dx*distance,g.end_pos and g.end_pos.y/s or y+dy*distance,true)
        elseif self.owner.document and f.name=="readmenu" and g.direction=="north" and y>=self.dimen.h/self.scale*.80 then
            self.owner:home()
        elseif f.name=="crop" then f.swipe(g.direction,x,y,g.distance)
        elseif (y<=42 or self.owner.document and f.name=="readmenu") and self.owner:get("edge",true) and g.direction=="south" and f.name~="control" and f.name~="power" then
            self:push("control")
        elseif f.swipe and f.swipe(g.direction,x,y) then
            return true
        elseif g.direction=="north" or g.direction=="west" then self:paginate(1)
        elseif g.direction=="south" and (f.page or 1)==1 and (#self.stack>1 or self.owner.document) then self:back()
        elseif g.direction=="east" and (f.page or 1)==1 and (#self.stack>1 or self.owner.document) then self:back()
        else self:paginate(-1) end
    elseif g.ges=="two_finger_swipe" then
        if self.stack[1].name=="selection" then self.ui.highlight:onClose() else self:close() end
    elseif g.ges=="tap" or g.ges=="hold" then
        self:stopDrag()
        if b then
            local fn=g.ges=="tap" and b.tap or g.ges=="hold" and b.hold
            if fn then fn(x,y) end
        elseif g.ges=="tap" and f.outside then f.outside(x,y) end
    end
    return true
end
function Layer:onBooksTouch(_,ges)
    self.owner:protect(function() self:touch(ges) end)
    return true
end
function Layer:paintTo(bb)
    if self.closed then return end
    local ok,err=xpcall(function()
        local c=Canvas.new(bb,self.owner)
        local f,root=self:f(),self.stack[1]
        if not root then return end
        local patch=self.paint_patch
        self.paint_patch=nil
        if patch and patch.frame==f and bb==Screen.bb and not self.fresh_page and c.s==self.scale then
            for _,draw in pairs(patch.draw) do draw(c) end
            return
        end
        if self.owner.document and bb==Screen.bb and not self.ai_window then self:restorePage(bb) end
        if f~=root and not f.opaque and f.name~="control" and f.name~="power" then
            local under
            if self.owner.ai then
                for i=#self.stack-1,1,-1 do
                    if self.stack[i].name=="aiChat" then under=self.stack[i] break end
                end
            end
            if not under and (not self.owner.document or self.ai_window) then under=root end
            if under then
                Views[under.name](self,c,under)
                c.hits={}
            end
        end
        Views[f.name](self,c,f)
        self.hits=c.hits
        self.scale=c.s
    end,debug.traceback)
    if not ok then
        logger.err("Books: render",self:f().name,err)
        if not self.error_pending then
            self.error_pending=true
            M:nextTick(function()
                if not self.closed then self:close() self.owner:message(L("Не удалось показать экран. Попробуй ещё раз.")) end
            end)
        end
    end
end

-- Page shell and grouped list components.
function Layer:page(c,f,title)
    c:rect(0,0,c.w,c.h,c.bg)
    c:status()
    c:hit("control",0,0,c.w,42,function() self:push("control") end)
    c:text(title,30,71,c.w-191,39,"display")
    local tabs={{"home",L("Главная"),"home"},{"library",L("Библиотека"),"lib"},{"files",L("Файлы"),"folder"},{"more",L("Ещё"),"more"}}
    local left=(c.w-548)/2
    local y=c.h-84
    c:rect(left,y,466,72,c.sheet,36)
    c:border(left,y,466,72,c.line,36)
    for i,t in ipairs(tabs) do
        local x=left+5+(i-1)*114
        local active=f.name==t[1]
        if active then c:rect(x,y+5,114,62,c.control,31) end
        c:icon(t[3],x+57,y+26,25,false,active and i==1)
        c:center(t[2],x+57,y+51,111,14,active and "bold" or "body")
        c:hit("tab:"..t[1],x,y,114,72,function() self:root(t[1]) end)
    end
    c:circle("tab:search","search",left+512,y+36,function() self:root("lookup") end,
        {d=70,size=30,color=f.name=="lookup" and c.control or c.sheet})
    c:border(left+477,y+1,70,70,c.line,35)
end
function Layer:shade(c,by,limit)
    Raster.shade(c.bb,0,0,self.dimen.w,limit or self.dimen.h,c.night,by or .51)
end
function Layer:sheet(c,f,title,opts)
    opts=opts or {}
    local x=opts.floating and 14 or 0
    local y=math.max(44,opts.y or 63)
    local w=c.w-2*x
    if (not self.owner.document or f.name:match("^ai")) and not opts.floating and y<90 then
        -- The heading underneath would peek through the rounded corners.
        c:rect(0,43,c.w,y+4,c.bg)
    end
    -- Only the top strip and corners remain visible behind a docked sheet.
    self:shade(c,nil,not opts.floating and c:px(y+43) or nil)
    c:rect(x,y,w,c.h-y-(opts.floating and 13 or 0),c.sheet,42)
    if not opts.floating then c:rect(0,c.h-44,c.w,44,c.sheet) end
    local cy=y+38
    local back=function() self:back() end
    if not opts.no_back then
        c:circle("back",opts.cross and "close" or #self.stack>2 and "back" or "close",x+46,cy,back)
    end
    local space=opts.right_width or 82
    if opts.leading then c:text(title,x+86,cy,w-86-space,21,"bold")
    else c:center(title,c.w/2,cy,w-2*space,opts.size or 20,opts.serif and "display" or "bold") end
    if opts.right then opts.right(c.w-x-46,cy) end
    f.outside=function(_,ty) if ty<y then self:back() end end
    return y+88
end
function Layer:pager(c,f,x,y,w)
    if (f.pages or 1)<2 then return end
    local mid=x+w/2
    local offset=w<220 and 66 or 78
    local radius=w<220 and 25 or 40
    c:center(f.page.." / "..f.pages,mid,y,offset*2-23,16,nil,c.low)
    c:icon("back",mid-offset,y,18)
    c:icon("next",mid+offset,y,18)
    c:hit("prevPage",mid-offset-radius,y-22,radius*2,44,function() self:paginate(-1) end)
    c:hit("nextPage",mid+offset-radius,y-22,radius*2,44,function() self:paginate(1) end)
end
function Layer:range(f,n,per)
    per=math.max(1,math.floor(per))
    f.pages=math.max(1,math.ceil(n/per))
    f.page=math.min(f.page or 1,f.pages)
    return (f.page-1)*per+1,math.min(n,f.page*per)
end

-- A row has {label, action, icon, value, ...} and optional semantic flags.
-- Group breaks never cost extra taps. Variable-height rows paginate as units.
function Layer:rows(c,f,rows,y,bottom,x,width)
    x=x or 22
    width=width or (c.w-2*x)
    bottom=bottom or c.h-12
    local room=bottom-y
    local function slices(limit)
        local pages,used,first={},0,1
        for i,r in ipairs(rows) do
            local dy=(r.h or (r.sub and 77 or 62))+(r.section and 42 or 0)
            local gap=i>first and rows[i-1].sep and 18 or 0
            if used+gap+dy>limit and i>first then
                pages[#pages+1]={first,i-1}
                first,used,gap=i,0,0
            end
            used=used+gap+dy
        end
        pages[#pages+1]={first,#rows}
        return pages
    end
    local pages=slices(room)
    if #pages>1 then pages=slices(room-46) end
    f.pages=#pages
    f.page=math.min(f.page or 1,f.pages)
    local start,finish=unpack(pages[f.page])
    for i=start,finish do
        local r=rows[i]
        local h=r.h or (r.sub and 77 or 62)
        local first=i==start or rows[i-1].sep
        local last=i==finish or r.sep
        if r.section then
            c:text(r.section,x+6,y+17,width-12,18,"bold")
            y=y+42
        end
        local color=r.bg or (f.name=="more" or f.name=="lookup" or f.name=="files") and c.sheet or c.block
        c:rect(x,y,width,h,color,23)
        if not first then c:rect(x,y,width,24,color) end
        if not last then c:rect(x,y+h-24,width,24,color) end
        if not first then c:rule(x+18,y,width-18) end
        local cy=y+h/2
        local left=x+18
        local end_x=x+width-18-(r.reserve_right or 0)
        if r[3] then c:icon(r[3],x+33,cy,23,false,r.fill) left=x+60 end
        if r.draw then left=r.draw(left,y,cy,h) or left end
        local enabled=not r.disabled
        if r.check~=nil then
            if r.radio then
                if r.check then c:icon("check",end_x-14,cy,25) end
                end_x=end_x-41
            else
                if r.capture_switch then r.capture_switch(end_x-52,cy) end
                c:switch(end_x-52,cy,r.check,not enabled)
                end_x=end_x-64
            end
        elseif r[2] and r.arrow~=false then c:icon("next",end_x-7,cy,16) end_x=end_x-26 end
        if r[4] and tostring(r[4])~="" then
            local tw=c:paragraph(r[4],end_x-width*.40,cy,width*.40,17,nil,c.low,"right",2)
            end_x=end_x-tw-13
        end
        local label_face=r.face or (r.sub and "bold" or "body")
        local _,lines=c:paragraph(r[1],left,cy-(r.sub and 11 or 0),end_x-left,r.size or 19,label_face,
            enabled and c.fg or c.disabled,nil,h>=57 and 2 or 1)
        if r.sub then c:text(r.sub,left,cy+(lines==2 and 23 or 15),end_x-left,16,nil,c.low) end
        c:hit(r.id or tostring(r[1]),x,y,width,h,enabled and r[2],r.hold or function() self.owner:message(r[1]) end)
        y=y+h+(last and 18 or 0)
    end
    self:pager(c,f,x,bottom-22,width)
    return y
end
function Layer:groupSheet(c,f,title,rows,opts)
    local y=self:sheet(c,f,title,opts)
    return self:rows(c,f,rows,y)
end
return Layer
