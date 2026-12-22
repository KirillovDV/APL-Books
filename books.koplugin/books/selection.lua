-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Use ReaderHighlight's own action factories, including entries registered by
-- plugins. A single-word lookup and the user's default action remain intact.
local ffi=require("ffi/util")
local M=require("ui/uimanager")
local Device=require("device")
local util=require("util")
local logger=require("logger")
local primary={
    {"02_highlight",L("Выделить")},{"04_add_note",L("Заметка")},
    {"06_dictionary",L("Словарь")},{"07_translate",L("Перевести")},
}
local icons={["01_select"]="hand",["02_highlight"]="brush",["03_copy"]="doc",["04_add_note"]="edit",
    ["05_wikipedia"]="globe",["06_dictionary"]="book",["07_translate"]="globe",
    ai_assistant="sparkles",["12_generate_qr_code"]="qr",["08_share_text"]="share",["09_view_html"]="terminal",["11_follow_link"]="arrow",["12_search"]="search"}
local function buttons(h,index)
    local list={}
    for id,build in ffi.orderedPairs(h._highlight_buttons) do
        local ok,item=pcall(build,h,index)
        if ok and item and (not item.show_in_highlight_dialog_func or item.show_in_highlight_dialog_func()) then
            list[id]=item
        end
    end
    return list
end
local function action(s,f,id,hold)
    local item=f.buttons[id]
    if not item or item.enabled==false then return end
    local fn=hold and item.hold_callback or item.callback
    if not fn then return end
    return function()
        if s:f()~=f then s:back() end
        if id=="ai_assistant" and not hold and s.owner.ai then
            local selected=s.ui.highlight.selected_text
            return s.owner.ai.enter(s.owner,selected and selected.text)
        end
        if id=="12_generate_qr_code" and not hold and s.ui.qrclipboard then
            local h=s.ui.highlight
            h:highlightFromHoldPos()
            local selection=h.selected_text
            if not selection or not selection.pos0 or not selection.pos1 then return end
            local sentence=s.ui.rolling and h.document:extendXPointersToSentenceSegment(selection.pos0,selection.pos1)
            local quote=util.cleanupSelectedText(sentence and sentence.text or selection.text)
            if Device:hasClipboard() then Device.input.setClipboardText(quote) end
            h:onClose()
            s.owner:present(s.shareQR,nil,quote)
            return
        end
        -- Same lifetime as the stock ButtonDialog. Some network actions keep
        -- it open for a retry, others close it via ReaderHighlight:onClose.
        fn()
    end
end
-- When KOReader is set to ask for a style/colour, reuse the very same
-- sheets as for editing. The draft lives only until a choice or cancel.
local function prompts(p,h)
    local original=h.showHighlightPrompt
    function h:showHighlightPrompt(callback,prompt)
        prompt=prompt or G_reader_settings:readSetting("highlight_prompt")
        if not prompt or p.dead or p.detached then return original(self,callback,prompt) end
        if self.highlight_dialog then self:onClose(true) end
        if self.hold_pos and not self.selected_text then self:highlightFromHoldPos() end
        local selected=self.selected_text
        if not selected or not selected.pos0 or not selected.pos1 then return end
        local function choose(kind)
            local data={item={
                text=selected.text,drawer=selected.drawer or self.view.highlight.saved_drawer,
                color=selected.color or self.view.highlight.saved_color,
            }}
            local layer=p:open(kind=="color" and "markColor" or "markedtext",data)
            data.leave=function()
                if not p.dead and not p.detached and self.selected_text==selected then self:clear() end
            end
            data.choose=function(value)
                if layer.closed or self.selected_text~=selected or p.detached or p.dead then return end
                data.leave=nil
                layer:back()
                if kind=="color" then selected.color=value else selected.drawer=value end
                if kind=="all" and value~="invert" then return choose("color") end
                -- CRE may extend the selection. Carry the explicit style over
                -- to the expanded range before ReaderHighlight persists it.
                if p.ui.rolling then
                    local expanded=self.document:extendXPointersToSentenceSegment(selected.pos0,selected.pos1)
                    if expanded then
                        expanded.drawer,expanded.color=selected.drawer,selected.color
                        self.selected_text=expanded
                    end
                end
                local index=self:saveHighlight(false)
                self:clear()
                if index and callback then callback(index) end
            end
        end
        choose(prompt)
    end
    local function edit(name)
        return function(_,index)
            local item=p.ui.annotation.annotations[index]
            if not item or p.dead or p.detached then return end
            p:open(name,{item=item})
            return true
        end
    end
    h.editHighlightStyle=edit("markedtext")
    h.editHighlightColor=edit("markColor")
end

local function attach(p)
    local h=p.ui.highlight
    if not h or not h._highlight_buttons then return end
    prompts(p,h)
    local stock=h.onShowHighlightMenu
    h.onShowHighlightMenu=function(self,index)
        if not self.selected_text or not p:get("reader",true) or not p:get("style",true)
            or p.layer or p.detached then return stock(self,index) end
        local ok,list=pcall(buttons,self,index)
        if not ok then logger.warn("Books: native selection",list) return stock(self,index) end
        local f={buttons=list,index=index}
        local s=p:open("selection",f)
        self.highlight_dialog=s
        f.leave=function()
            if self.highlight_dialog==s then self.highlight_dialog=nil end
        end
        f.outside=function() self:onClose() end
    end
    local function openItem(index)
        local item=type(index)=="table" and index or p.ui.annotation.annotations[index]
        if not item or p.detached or p.dead then return end
        p:open("annotation",{item=item})
        return true
    end
    h.showHighlightNoteOrDialog=function(_,index) return openItem(index) end
    h.showHighlightDialog=h.showHighlightNoteOrDialog
    h.showChooseHighlightDialog=function(_,indices)
        if #indices==1 then return openItem(indices[1]) end
        local rows={}
        for _,id in ipairs(indices) do
            local a=p.ui.annotation.annotations[id]
            if a then
                rows[#rows+1]={a.text or L("Выделение"),function() openItem(a) end,"brush",sub=a.note,id="overlap:"..id}
            end
        end
        p:open("rows",{title=L("Выбери пометку"),rows=rows})
        return true
    end
    p.ui.bookmark.showBookmarkDetails=function(_,item) return openItem(item) end
    require("books/form").attachNote(p)
end
return function(Layer)
local V=Layer.views
V.selection=function(s,c,f)
    local h=s.ui.highlight
    local x=22
    local width=c.w-44
    local y=(c.h-60)/2
    local boxes=h.selected_text and h.selected_text.sboxes
    local first=boxes and boxes[1]
    local last=boxes and boxes[#boxes]
    if s.ui.paging and first and last and h.hold_pos then
        first=s.ui.view:pageToScreenTransform(h.hold_pos.page,first)
        last=s.ui.view:pageToScreenTransform(h.hold_pos.page,last)
    end
    if first and last and first.y and last.y then
        local above=first.y/c.s-81
        local below=(last.y+(last.h or 0))/c.s+21
        if below+60<c.h-45 then y=below elseif above>45 then y=above end
    end
    c:rect(x,y,width,60,c.fg,23)
    local ai=s.owner.ai and f.buttons.ai_assistant
    local w=(width-77-(ai and 60 or 0))/4
    for i,key in ipairs(primary) do
        local left=x+(i-1)*w
        local callback=action(s,f,key[1])
        c:center(key[2],left+w/2,y+30,w-10,18,nil,callback and c.rev or c.disabled)
        c:rect(left+w,y+5,1,50,c.line)
        c:hit(key[1],left,y,w,60,callback,action(s,f,key[1],true))
    end
    if ai then
        local cx=x+width-107
        c:icon("sparkles",cx,y+30,27,true)
        c:rect(cx+30,y+5,1,50,c.line)
        c:hit("ai_assistant",cx-30,y,60,60,function()
            s.owner.ai.enter(s.owner,h.selected_text and h.selected_text.text)
        end,s:go("aiHome"))
    end
    c:icon("more",x+width-39,y+30,26,true)
    c:hit("more",x+width-77,y,77,60,s:go("selectionMore",{selection=f}))
end
V.selectionMore=function(s,c,f)
    local src=f.selection
    local h=s.ui.highlight
    local y=s:sheet(c,f,L("Выбранный текст"))
    local value=h.selected_text and h.selected_text.text or ""
    c:text(value,36,y+35,c.w-72,21,"serif")
    c:hit("excerpt",28,y,c.w-56,64,function() s.owner:message(value) end)
    local rows={}
    for id,item in ffi.orderedPairs(src.buttons) do
        local fn=action(s,src,id)
        if id=="ai_assistant" and s.owner.ai and not fn then fn=function() s:back() s.owner.ai.enter(s.owner,value) end end
        rows[#rows+1]={item.text or id,fn,icons[id] or "puzzle",id=id,
            disabled=not fn,hold=action(s,src,id,true)}
    end
    s:rows(c,f,rows,y+77)
end
return {attach=attach}
end
