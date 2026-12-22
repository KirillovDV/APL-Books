-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Routes which originate outside Assistant's own menu.
local M=require("ui/uimanager")
local Net=require("utils/net")
local Trapper=require("ui/trapper")
local Hooks=require("core/hooks")
local Actions=require("feature/book_actions")
local Lookup=require("feature/lookup")
local Canvas=require("books/canvas")
local Quick=require("dialogs/translate_quick").QuickTranslate
local Notes=require("dialogs/quicknote")
local function active(a)
    local p=a and a.books_owner
    if p and p.ai and not p.dead and not p.detached then return p end
end
return function(A)
local V=A.Layer.views
local oldInit=Quick.init
function Quick:init(...)
    oldInit(self,...)
    local p=active(self.assistant)
    if not p then return end
    local c=Canvas.new(nil,p)
    self.frame.radius=c:px(22)
    self.frame.background=c.sheet
    self.frame.color=c.line
    for _,w in ipairs(self.frame[1]) do
        if w.text and w._updateLayout then
            w.bgcolor=c.sheet
            w:_updateLayout()
        end
    end
    self.books_translation=true
end

local oldNote=Notes.createNoteInputDialog
function Notes:createNoteInputDialog(callback,quote)
    local p=active(self.assistant)
    if not p then return oldNote(self,callback,quote) end
    p:present(function(s)
        s:input(L("Быстрая заметка"),"",callback,{multiline=true,empty=quote and quote~="",hint=L("Текст заметки")})
    end)
end

local route=Lookup.showTranslateOrDictionary
function Lookup.showTranslateOrDictionary(a,text,annotate)
    local p=active(a)
    if not p or Lookup.resolve_translate_route(a.settings:readSetting("ai_smart_dictionary"),
        Lookup.lookup_mode_for_selection(text))~="ask" then
        return route(a,text,annotate)
    end
    local function choose(dict)
        A.setting(a,"ai_smart_dictionary",dict)
        Net.runWhenOnlineFast(function()
            if not p.dead and not p.detached then Trapper:wrap(function() route(a,text,annotate) end) end
        end)
    end
    M:show(A.window(p,"aiTranslateChoice",{choose=choose}),"ui")
end
V.aiTranslateChoice=function(s,c,f)
    local y=s:sheet(c,f,L("Короткие фразы"),{floating=true,y=c.h-364})
    c:paragraph(L("Как обрабатывать слова и короткие фразы? Выбор можно изменить в настройках Assistant."),
        44,y+53,c.w-88,19,nil,nil,"center",3)
    local function choose(value) s:close() f.choose(value) end
    c:pill("translate",L("Переводить"),36,y+122,c.w-72,54,function() choose(false) end,{icon="globe"})
    c:pill("lookup",L("Открывать словарь ИИ"),36,y+189,c.w-72,54,function() choose(true) end,{primary=true,icon="bookOpen"})
end

V.aiWord=function(s,c,f)
    local a=s.ui.assistant
    local rows={}
    for _,btn in ipairs(Hooks.buildAssistantDictButtons(a,f.window,true)) do
        if not btn.show_func or btn.show_func() then
            local label=btn.text_func and btn.text_func() or btn.text or btn.menu_text
            rows[#rows+1]={label,function()
                if A.ready(s) then btn.callback(f.window) end
            end,btn.id=="assistant_dictionary" and "bookOpen" or "sparkles",id=btn.id,hold=btn.hold_callback}
        end
    end
    rows[#rows+1]={L("Настроить кнопки"),function() A.config(s,5) end,"gear",id="buttons"}
    local y=s:sheet(c,f,L("Словарь ИИ"),{floating=true,y=c.h-214-#rows*62})
    c:text(f.word,36,y+22,c.w-72,24,"display")
    s:rows(c,f,rows,y+58)
end
V.aiFile=function(s,c,f)
    local a=s.ui.assistant
    local b=f.book
    local y=s:sheet(c,f,"AI Assistant")
    c:text(b.title,32,y+24,c.w-64,24,"display")
    c:text(b.author,32,y+61,c.w-64,17,nil,c.low)
    local rows={{L("Спросить о книге"),function()
        if not A.ready(s) then return end
        local r=A.log.new(s.owner)
        r.info={title=b.title,author=b.author or ""}
        A.openChat(s,r)
    end,"conversation",sub=L("В чате будут только название и автор"),id="chat",sep=true}}
    local actions=Actions.buildFileDialogAIRow(a,b.file,true,{title=b.title,authors=b.author})
    local names={L("Обзор и рекомендации"),L("Напомнить сюжет"),L("Распознать книгу")}
    local hints={L("Провайдер получит сведения о книге."),L("Будет учтён прогресс чтения."),L("Провайдер получит начало книги.")}
    for i,v in ipairs(actions or {}) do
        rows[#rows+1]={names[i] or v.text,function()
            if A.ready(s) then s:confirm(L("Отправить запрос?"),hints[i],L("Отправить"),v.callback) end
        end,({"book","clock","search"})[i],id="file:"..i,disabled=v.enabled==false}
    end
    s:rows(c,f,rows,y+106)
end
end
