-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Reuse the text shaper (including BiDi, line breaking and fallback fonts).
-- A page turn replaces only the current text buffer, even for large notes.
local Font=require("ui/font")
local TextBox=require("ui/widget/textboxwidget")
local Device=require("device")
return function(Layer)
local V=Layer.views
function Layer:detail(title,text,more)
    return self:push("detail",{title=title,text=text or "",more=more})
end
V.detail=function(s,c,f)
    local function options()
        local rows={}
        if Device:hasClipboard() then
            rows[1]={L("Скопировать"),function()
                Device.input.setClipboardText(f.text) s:back() s.owner:message(L("Текст скопирован."),1.5)
            end,"pages",id="copy"}
        end
        for _,v in ipairs(f.more or {}) do rows[#rows+1]=v end
        s:push("rows",{title=f.title,rows=rows})
    end
    local y=s:sheet(c,f,f.title,{serif=true,size=24,right=function(x,cy)
        if Device:hasClipboard() or f.more and #f.more>0 then c:circle("textOptions","more",x,cy,options) end
    end})
    local w,ht=c:px(c.w-89),c:px(c.h-y-111)
    if f.width~=w or f.height~=ht or f.night~=c.night then
        if f.box then f.box:free() end
        f.width,f.height,f.night=w,ht,c.night
        f.box=TextBox:new{text=f.text,width=w,height=ht,face=Font:getFace("NotoSerif-Regular.ttf",20*c.scale_font),
            fgcolor=c.fg,bgcolor=c.block,line_height=.35,auto_para_direction=true,scroll_force_to_page=true}
        f.pages=math.max(1,math.ceil(f.box:getAllLineCount()/math.max(1,f.box:getVisLineCount())))
        f.page=math.min(f.pages,f.page)
        f.leave=function() f.box:free() f.box=nil end
    end
    c:rect(22,y,c.w-44,c.h-y-64,c.block,24)
    if f.pages>1 then
        f.box:scrollToRatio((f.page-1)/(f.pages-1),true)
        c:hit("earlier",20,y,c.w/2-20,c.h-y-70,function() s:paginate(-1) end)
        c:hit("later",c.w/2,y,c.w/2-20,c.h-y-70,function() s:paginate(1) end)
    end
    f.box:paintTo(c.bb,c:px(44),c:px(y+21))
    s:pager(c,f,22,c.h-31,c.w-44)
end
end
