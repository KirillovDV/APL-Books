-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local Render=require("ui/renderimage")
local function dispose(f)
    if f.scaled and f.scaled~=f.src then f.scaled:free() end
    if f.src then f.src:free() end
    f.src,f.scaled=nil,nil
end
return function(Layer)
function Layer:viewCover(b,force_orig)
    local src=self.ui.bookinfo:getCoverImage(self.ui.document,b.file,force_orig)
    if not src then return self.owner:message(L("У этой книги нет обложки."),2) end
    self:viewImage(src)
end
function Layer:viewImage(src)
    self:push("image",{src=src,leave=dispose,opaque=true,zoom=1,x=.5,y=.5})
end
Layer.views.image=function(s,c,f)
    local sw,sh=c.bb:getWidth(),c.bb:getHeight()
    local iw,ih=f.src:getWidth(),f.src:getHeight()
    local zoom=math.min(sw/iw,sh/ih)*f.zoom
    local w,h=math.max(1,math.floor(iw*zoom)),math.max(1,math.floor(ih*zoom))
    if not f.scaled or f.scaled:getWidth()~=w or f.scaled:getHeight()~=h then
        if f.scaled and f.scaled~=f.src then f.scaled:free() end
        f.scaled=Render:scaleBlitBuffer(f.src,w,h,false)
    end
    local x,y=math.floor((sw-w)*f.x),math.floor((sh-h)*f.y)
    c:rect(0,0,c.w,c.h,c.bg)
    if c.night and s.owner:get("keepCovers",true) then
        c.bb:invertblitFrom(f.scaled,x,y,0,0,w,h)
    else c.bb:blitFrom(f.scaled,x,y,0,0,w,h) end
    local function magnify()
        if f.zoom==1 then f.zoom=1.75 else f.zoom=1 f.x=.5 f.y=.5 end
        s:refresh("partial")
    end
    c:hit("picture",0,0,c.w,c.h,function() f.hide=not f.hide s:refresh() end,magnify)
    if not f.hide then
        c:circle("back","close",c.w-49,50,function() s:back() end,{color=c.sheet})
        c:circle("zoom",f.zoom==1 and "plus" or "minus",c.w-49,c.h-50,magnify,{color=c.sheet})
    end
    f.swipe=function(direction)
        if f.zoom==1 then s:back() return true end
        local function shift(orig,inc) return math.max(0,math.min(1,orig+inc)) end
        f.x=shift(f.x,({east=-.5,west=.5})[direction] or 0)
        f.y=shift(f.y,({south=-.5,north=.5})[direction] or 0)
        s:refresh("partial")
        return true
    end
end
end
