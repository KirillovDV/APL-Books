-- SPDX-License-Identifier: AGPL-3.0-or-later
-- ReaderView draws fixed-layout pages to the full buffer. The Books toolbar
-- fits that image into a smaller rectangle. Keep input and anchored popovers
-- in the same coordinate space as the image actually shown to the reader.
local Geom=require("ui/geometry")
local floor,ceil=math.floor,math.ceil
local Frame={}

function Frame.attach(p)
    if not p.ui.paging then return end
    local view=p.ui.view
    local paint=view.paintTo
    local toPage=view.screenToPageTransform
    local toScreen=view.pageToScreenTransform
    local area=view.getScreenPageArea
    local painting=0
    local function current()
        return painting==0 and p.chrome and not p.detached and not p.dead and p.pdf_frame
    end
    local function fit(rect)
        local frame=current()
        if not frame or not rect then return rect end
        local x,y=floor(rect.x*frame.sx),floor(rect.y*frame.sy)
        return Geom:new{x=x+frame.x,y=y+frame.y,
            w=ceil((rect.x+rect.w)*frame.sx)-x,h=ceil((rect.y+rect.h)*frame.sy)-y}
    end
    -- ReaderView can call itself while painting. Highlights must be drawn
    -- at their native coordinates and be scaled together with the page.
    function view:paintTo(...)
        painting=painting+1
        local result=paint(self,...)
        painting=painting-1
        return result
    end
    function view:screenToPageTransform(pos)
        local frame=current()
        if frame then
            local x,y=pos.x-frame.x,pos.y-frame.y
            if x<0 or x>=frame.w or y<0 or y>=frame.h then return end
            pos=Geom:new{x=x/frame.sx,y=y/frame.sy,w=1,h=1}
        end
        return toPage(self,pos)
    end
    function view:pageToScreenTransform(page,rect)
        return fit(toScreen(self,page,rect))
    end
    function view:getScreenPageArea(page)
        return fit(area(self,page))
    end
end
return Frame
