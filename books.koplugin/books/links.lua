-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Preserve ReaderLink's handling of URI schemes, callback visibility,
-- navigation history, footnote detection, highlighting and link highlights.
local M=require("ui/uimanager")
local util=require("util")
local function attach(p)
    local links=p.ui.link
    if not links or not links.getButtonsForExternalLinkDialog then return end
    local function canPreview()
        return not p.dead and not p.detached and not p.layer and p:get("reader",true) and p:get("style",true)
    end
    local native=links.onGoToExternalLink
    links.onGoToExternalLink=function(self,url)
        if not canPreview() then return native(self,url) end
        local buttons,title=self:getButtonsForExternalLinkDialog(url)
        local f={url=url,title=title,buttons=buttons}
        local layer=p:open("link",f)
        self.external_link_dialog=layer
        f.leave=function() if self.external_link_dialog==layer then self.external_link_dialog=nil end end
        return true
    end
    local popup=links.showAsFootnotePopup
    links.showAsFootnotePopup=function(self,...)
        local shown=popup(self,...)
        if not shown or not canPreview() then return shown end
        local w=M:getTopmostVisibleWidget()
        if not w or not w.htmlwidget or not w.html or not w.onFollow or w.html:find("<img") then return shown end
        local ok,text=pcall(util.htmlToPlainText,w.html)
        if not ok or not text or util.trim(text)=="" then return shown end
        local paint=w.paintTo
        local f={text=util.trim(text:gsub("\194\173",""))}
        f.leave=function()
            w.paintTo=paint
            M:setDirty("all","ui")
            M:nextTick(function()
                if p.dead or M:getTopmostVisibleWidget()~=w then return end
                if f.follow then w:onFollow()
                elseif not f.full then w:onClose() end
            end)
        end
        w.paintTo=function() end
        p:open("footnote",f)
        M:setDirty("all","ui")
        return shown
    end
end
return function(Layer)
local V=Layer.views
V.link=function(s,c,f)
    local function full() s:detail(L("Внешняя ссылка"),f.title or f.url) end
    local y=s:sheet(c,f,L("Внешняя ссылка"),{floating=true,y=c.h-516,cross=true,right=function(x,cy)
        c:circle("linkInfo","info",x,cy,full)
    end})
    c:paragraph(f.url,38,y+62,c.w-76,18,"body",c.fg,nil,4)
    c:hit("fullURL",35,y,c.w-70,127,full)
    local rows={}
    for _,group in ipairs(f.buttons) do
        for _,button in ipairs(group) do
            rows[#rows+1]={button.text,button.callback,nil,id="link:"..(#rows+1),
                disabled=button.enabled==false,hold=button.hold_callback}
        end
    end
    s:rows(c,f,rows,y+143,c.h-31,35)
end
V.footnote=function(s,c,f)
    local function full() f.full=true s:close() end
    local function follow() f.follow=true s:close() end
    local y=s:sheet(c,f,L("Сноска"),{y=c.h-430,floating=true,cross=true,right=function(x,cy)
        c:circle("richNote","more",x,cy,full)
    end})
    c:paragraph(f.text,42,y+106,c.w-84,22,"serif",c.fg,nil,7)
    c:hit("text",38,y,c.w-76,216,full)
    c:pill("follow",L("Перейти к сноске"),36,c.h-93,c.w-72,54,follow,{primary=true})
    f.swipe=function(direction) if direction=="west" then follow() return true end end
end
return {attach=attach}
end
