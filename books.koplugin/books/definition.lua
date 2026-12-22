-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- A compact first view of real StarDict results. DictQuickLookup is kept
-- alive with all its callbacks, buttons, dictionary order and plugin hooks.
local M=require("ui/uimanager")
local util=require("util")
local logger=require("logger")
return function(Layer)
local function preview(p,d,translation)
    local old=p.layer
    local card=Layer:new{owner=p}
    card.covers_fullscreen=false
    local paint=d.paintTo
    local f={window=d,index=d.dict_index or 1,translation=translation}
    function f.leave()
        d.paintTo=paint
        if old and not old.closed then p.layer=old end
        if p.dead then return end
        M:setDirty("all","ui")
        M:nextTick(function()
            if p.dead or M:getTopmostVisibleWidget()~=d then return end
            if not f.reveal then
                d:onClose()
            else
                if translation then
                    if type(f.action)=="function" then f.action() end
                    return
                end
                if d.dict_index~=f.index then d:changeDictionary(f.index) end
                if f.action then
                    -- Anchored native menus need the original window to have
                    -- painted at least once before inspecting button positions.
                    M:scheduleIn(.05,function()
                        if p.dead or p.detached or M:getTopmostVisibleWidget()~=d then return end
                        local action=d:_getButtonPool()[f.action]
                        if action and action.enabled~=false then action.callback() end
                    end)
                end
            end
        end)
    end
    -- Suppress the native painting only while the small preview is present.
    -- Restore the original function before any other interaction with it.
    d.paintTo=function() end
    p.layer=card
    card:push(translation and "translation" or "definition",f)
    M:show(card,"ui")
    M:setDirty("all","ui")
end
local function watchResults(p,dictionary)
    if not dictionary or not dictionary.showDict then return end
    local original=dictionary.showDict
    dictionary.showDict=function(self,word,results,...)
        original(self,word,results,...)
        local d=self.dict_window
        if not d or p.dead or not p:get("style",true) or not p:get("compactDictionary",true)
            or p.document and not p:get("reader",true) or M:getTopmostVisibleWidget()~=d
            or not results or not results[1] or results[1].no_result or results.lookup_cancelled
            or d.is_wiki and results[1].rtl_lang==nil
            or not d.is_wiki and d.images or not d._getButtonPool then return end
        local ok,err=pcall(preview,p,d)
        if not ok then logger.warn("Books: dictionary preview",err) end
    end
end

local hooked=false
local function attach(p)
    watchResults(p,p.ui.dictionary)
    watchResults(p,p.ui.wikipedia)
    if not p.document or hooked then return end
    local T=require("ui/translator")
    local show=T._showTranslation
    if not show then return end
    hooked=true
    -- Let Translator perform all its own network checks, cancellation,
    -- formatting, note creation and clipboard actions. Inspect only its
    -- resulting viewer, never the network request or login details.
    T._showTranslation=function(self,text,detailed,source,target,from_highlight,...)
        local before=M:getTopmostVisibleWidget()
        local result=show(self,text,detailed,source,target,from_highlight,...)
        local ui=require("apps/reader/readerui").instance
        local books=ui and ui.books
        local d=M:getTopmostVisibleWidget()
        if not books or books.dead or books.detached or not books:get("style",true)
            or not books:get("reader",true) or not books:get("compactDictionary",true)
            or not d or d==before or d.text_type~="lookup" or not d.text or not d.onClose then return result end
        local ok,err=pcall(function()
            local translated=d.text
            if detailed then
                translated=translated:match("\n● (.+)")
                if not translated then return end
                translated=translated:match("^(.-)\n\n") or translated
            end
            if translated=="" then return end
            local main=from_highlight and detailed and d.buttons_table and d.buttons_table[1] and d.buttons_table[1][1]
            preview(books,d,{source=text,target=translated,language=self:getLanguageName(target or self:getTargetLanguage(),"?"),
                note=main and main.callback})
        end)
        if not ok then logger.warn("Books: translation card",err) end
        return result
    end
end

Layer.views.translation=function(s,c,f)
    local d,a=f.window,f.translation
    local function reveal(fn)
        f.reveal=true f.action=fn s:close()
    end
    local function all() reveal() end
    local y=s:sheet(c,f,L("Перевод"),{floating=true,y=c.h-654,cross=true,right=function(x,cy)
        c:circle("originalTranslation","more",x,cy,all)
    end})
    local room=c.h-y-108
    local height=(room-20)/2
    for i,block in ipairs({{L("Оригинал"),a.source},{a.language,a.target}}) do
        local top=y+(i-1)*(height+16)
        c:rect(31,top,c.w-62,height,c.block,26)
        c:icon("globe",64,top+33,24)
        c:text(block[1],88,top+33,c.w-145,18,"bold")
        c:rule(52,top+61,c.w-104)
        c:paragraph(block[2],53,top+(height+60)/2,c.w-106,21,"serif",nil,nil,
            math.max(1,math.floor((height-80)/26)))
        c:hit("translation:"..i,31,top,c.w-62,height,all)
    end
    local width=a.note and (c.w-78)/2 or c.w-62
    c:pill("completeTranslation",L("Весь перевод"),31,c.h-85,width,54,all,{primary=not a.note})
    if a.note then
        c:pill("noteTranslation",L("В заметку"),47+width,c.h-85,width,54,function() reveal(a.note) end,{icon="edit",primary=true})
    end
end

Layer.views.definition=function(s,c,f)
    local d=f.window
    local entry=d.results[f.index]
    local word=entry.word or d.word
    local value=entry.definition or ""
    if entry.is_html then value=util.htmlToPlainTextIfHtml(value) end
    local function reveal(action)
        f.reveal=true f.action=action s:close()
    end
    local wiki=d.is_wiki
    local y=s:sheet(c,f,wiki and L("Википедия") or L("Словарь"),{floating=true,y=c.h-(wiki and 546 or 440),cross=true,right=function(x,cy)
        c:circle("options","more",x,cy,function() reveal() end)
    end})
    c:text(word,36,y+23,c.w-174,29,"display")
    c:text(entry.dict or "",36,y+61,c.w-70,17,nil,c.low)
    local function navigate(by)
        f.index=1+(f.index-1+by)%#d.results
        s:refresh()
    end
    if #d.results>1 then
        c:circle("prevDict","back",c.w-134,y+22,function() navigate(-1) end,{d=45})
        c:circle("nextDict","next",c.w-76,y+22,function() navigate(1) end,{d=45})
        f.navigate=navigate
    end
    if wiki then
        local full=entry.is_wiki_fullpage
        c:paragraph(value,40,y+170,c.w-80,21,"serif",c.fg,nil,6)
        c:hit("intro",32,y+81,c.w-64,176,function() reveal() end)
        local width=(c.w-84)/2
        if d:canSearch() then
            c:pill("wikiLanguage",L("Язык"),36,y+279,width,51,function() reveal("search") end,{icon="globe"})
        end
        c:pill("saveWiki",L("Сохранить EPUB"),48+width,y+279,width,51,function() reveal("save") end)
        c:pill("openCard",full and L("Читать статью") or L("Полная статья"),36,y+357,c.w-72,53,function()
            if full then reveal() else reveal("wikipedia") end
        end,{primary=true})
        return
    end
    c:paragraph(value,40,y+129,c.w-80,22,"serif",c.fg,nil,3)
    c:hit("definition",32,y+79,c.w-64,104,function() reveal() end)
    if not d:isDocless() then
        c:pill("translate",L("Перевести"),36,y+190,149,51,function() reveal("translate") end)
    end
    c:pill("wikipedia",L("Википедия"),d:isDocless() and 36 or 195,y+190,149,51,function() reveal("wikipedia") end)
    if s.owner.ai then
        c:pill("aiWord","AI Assistant",d:isDocless() and 195 or 354,y+190,c.w-(d:isDocless() and 231 or 390),51,
            s:go("aiWord",{word=word,window=d}),{icon="sparkles"})
    end
    c:pill("openCard",L("Открыть карточку"),36,y+257,c.w-72,52,function() reveal() end,{primary=true})
    f.outside=function(_,ty) if ty<y-86 then s:close() end end
end
return {attach=attach}
end
