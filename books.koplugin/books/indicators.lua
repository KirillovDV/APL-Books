-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- CRE's optional header normally becomes part of the rasterised page.
-- Keep the user's preference and the plugin-provided text, but reserve
-- only the Books header and let ReaderView paint it once.
local Device=require("device")
local Screen=Device.screen
local M=require("ui/uimanager")
local Geom=require("ui/geometry")
local Event=require("ui/event")
local min,max=math.min,math.max
local Indicators={}

function Indicators.prepare(p)
    local doc=p.document
    if not doc.setStatusLineProp or not doc.setPageInfoOverride or p.ui.paging then return end
    local status,info=doc.setStatusLineProp,doc.setPageInfoOverride
    doc.setStatusLineProp=function(d,value)
        if not p.dead and not p.detached then value=1 end
        return status(d,value)
    end
    doc.setPageInfoOverride=function(d,text)
        p.header_text=text
        return info(d,text)
    end
    p.restore_indicators=function()
        doc.setStatusLineProp,doc.setPageInfoOverride=status,info
    end
end

local function region(top)
    local w,h=Screen:getWidth(),Screen:getHeight()
    local band=math.ceil(min(w,h)/636*(top and 99 or 74))
    return Geom:new{x=0,y=top and 0 or h-band,w=w,h=band}
end
function Indicators.refreshTop(p)
    if not p.dead and not p.detached and p.chrome and not p.layer then
        M:setDirty(p.ui,"ui",region(true))
    end
end
function Indicators.attach(p)
    local ui=p.ui
    local header=ui.crelistener
    if header and p.restore_indicators then
        if ui.document:getHeaderHeight()>0 then
            ui.document:setStatusLineProp(1)
            header:updatePageInfoOverride(ui:getCurrentPage())
        end
        header.updateHeader=function() Indicators.refreshTop(p) end
    end
    local footer=ui.view.footer
    local original=footer.updateFooterText
    -- KOReader normally updates its text and then directly paints the footer
    -- over any content. Reuse the text generator, without that extra paint.
    footer.updateFooterText=function(f,force,full)
        if p.detached or p.dead then return original(f,force,full) end
        original(f,false,false)
        if force and f.visibility_change then
            f.visibility_change=nil
            ui:handleEvent(Event:new("ReaderFooterVisibilityChange"))
        end
        if force and not p.layer and p.chrome and p:get("indicators",false) then
            M:setDirty(ui,"ui",region(false))
        end
    end
    local toggle=footer.onToggleFooterMode
    footer.onToggleFooterMode=function(f,...)
        if not p.detached and not p.dead and not p:get("indicators",false) then
            p:save("indicators",true)
            if ui.view.footer_visible then
                if not p.layer and p.chrome then M:setDirty(ui,"ui",region(false)) end
                return true
            end
        end
        return toggle(f,...)
    end
end

function Indicators.top(p,c,page,total,remaining)
    local ui=p.ui
    local header=ui.crelistener
    if not header or ui.config.configurable.status_line~=0 or ui.view.view_mode~="page" then
        c:status()
        c:center(remaining,c.w/2,70,c.w-195,18,nil,c.low)
        return
    end
    -- The listener already knows about page labels, hidden flows, plugin
    -- content, precision and battery percentage.
    c:status(nil,nil,nil,nil,header)
    local info=p.header_text or ""
    local size=math.max(13,math.min(21,G_reader_settings:readSetting("cre_header_status_font_size",20)*.8))
    c:center(info,c.w/2,23,c.w-258,size,"bold")
    local parts={}
    local props=ui.doc_props
    if header.title==1 then parts[#parts+1]=props.display_title or props.title end
    if header.author==1 and props.authors then parts[#parts+1]=props.authors end
    c:center(#parts>0 and table.concat(parts," · ") or remaining,c.w/2,66,c.w-162,size+1,nil,c.low)
    if header.chapter_marks==1 then
        local width=c.w-96
        c:bar(48,90,width,3,page/total,c.line,c.fg)
        local previous=-10
        for _,n in ipairs(ui.toc:getTocTicksFlattened()) do
            local x=48+width*n/total
            if x-previous>=5 then c:disc(x,91.5,5,c.fg) previous=x end
        end
    end
end

function Indicators.bottom(p,c,page,total)
    if not p:get("indicators",false) or not p.ui.view.footer_visible then return false end
    local f=p.ui.view.footer
    local settings=f.settings
    if not settings or not f.genFooterText then return false end
    local ok,str=pcall(f.genFooterText,f)
    if not ok then return false end
    local bar=not settings.disable_progress_bar
    local text=str or ""
    local pdf=p.ui.paging
    if not pdf and text=="" then text=page..L(" из ")..total end
    if pdf and (text==page.." / "..total or text==page.."/"..total) then text="" end
    local cy=c.h-(pdf and 114 or 45)
    local width=c.w-(pdf and 106 or 222)
    local x=(c.w-width)/2
    local pos=settings.progress_bar_position
    if bar and not pdf and pos=="above" then cy=cy+4 end
    if text~="" then
        local align=settings.align
        local fontSize=max(13,min(pdf and 16 or 19,settings.text_font_size or 16))
        c:text(text,x,cy,width,fontSize,settings.text_font_bold and "bold" or "body",c.low,align or "center")
    end
    if bar then
        local portion=settings.chapter_progress_bar and f:getChapterProgress(true) or f.percent_finished or page/total
        local ty=cy+(pdf and 14 or pos=="above" and -20 or 20)
        local thickness=settings.progress_style_thin and 2 or 4
        if f.progress_bar and f.progress_bar.invert_direction then
            c:bar(x,ty,width,thickness,1-portion,c.fg,c.line)
        else c:bar(x,ty,width,thickness,portion,c.line,c.fg) end
    end
    return true
end
return Indicators
