-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local M=require("ui/uimanager")
local Device=require("device")
local Viewer=require("dialogs/viewer")
local Prompts=require("core/prompts")
local Text=require("utils/text")
local Doc=require("utils/doc")
local Annotate=require("feature/annotate")
local titles={explain=L("Объяснить"),translate=L("Перевести"),summarize=L("Пересказать"),term_xray=L("О персонаже"),
    dictionary=L("Словарь"),quick_note=L("Быстрая заметка"),grammar=L("Грамматика"),simplify=L("Простыми словами"),
    key_points=L("Главные мысли"),historical_context=L("Исторический контекст"),wikipedia=L("Википедия"),
    flashcards=L("Карточки"),vocabulary=L("Новые слова"),identify_book=L("Узнать книгу")}
local icons={explain="sparkles",translate="globe",summarize="list",term_xray="person",
    dictionary="bookOpen",quick_note="edit",wikipedia="globe",flashcards="cards",identify_book="book"}
local function transcript(r)
    local out={}
    for _,m in ipairs(r.turns) do
        out[#out+1]="### "..(m.role=="user" and L("Я") or m.model or "AI Assistant").."\n\n"..m.text
    end
    return table.concat(out,"\n\n")
end
local function save(a,r,part)
    if not part and #r.turns==0 then return end
    local spec={assistant=a,ui=a.ui,highlighted_text=r.quote,title="AI Assistant",
        text=part or transcript(r),notebook_path=r.notebook}
    local saved=Viewer.saveToNotebook(spec)
    if not part and saved then r.saved=#r.turns end
    return saved
end
local function copy(s,text)
    if Device:hasClipboard() then
        Device.input.setClipboardText(text)
        s:back()
        s.owner:message(L("Скопировано."),1.3)
    end
end
return function(A)
local V=A.Layer.views
function A.lookup(s)
    if not A.ready(s) then return end
    s:input(L("Словарь ИИ"),"",function(v)
        A.dictionary(s,A.log.new(s.owner,v))
    end,{hint=L("Слово или выражение"),ok=L("Найти")})
end
function A.suggestions(turn)
    local list={}
    if not turn or not turn.raw then return list end
    local start=Text.findSuggestionsBlock(turn.raw)
    if not start then return list end
    for line in turn.raw:sub(start+13):gmatch("[^\r\n]+") do
        local question=line:match("^%s*%-%s*(.-)%s*$")
        if question and question:find("%S") then list[#list+1]=question end
    end
    return list
end
function A.fullText(s,r,index)
    local a=s.ui.assistant
    local turn=index and r.turns[index]
    local function render()
        if not turn then return transcript(r) end
        if turn.role=="user" then return turn.text end
        local text=turn.text
        if turn.raw and a.settings:isTrue("show_reasoning") and not a.settings:isTrue("minimalist_mode") then
            local extra=Text.splitReasoning(turn.raw)
            if extra then text=extra.."\n\n---\n\n"..text end
        end
        if a.settings:isTrue("auto_prompt_suggest") and not a.settings:isTrue("minimalist_mode") then
            for _,q in ipairs(A.suggestions(turn)) do
                text=text.."\n\n["..q.."](#q:"..require("util").urlEncode(q)..")"
            end
        end
        if a.settings:isTrue("show_source_text") and not a.settings:isTrue("minimalist_mode") and r.quote then text="> "..r.quote.."\n\n"..text end
        return text
    end
    local view
    local function close()
        view.closing=true
        M:close(view)
        return true
    end
    local buttons={{
        {text=L("Найти"),id="find",callback=function() view:findDialog() end},
        {text=L("Скопировать"),id="copy",enabled=Device:hasClipboard(),callback=function()
            Device.input.setClipboardText(render()) s.owner:message(L("Скопировано."),1.3)
        end},
        {text=L("Готово"),id="close",callback=close},
    }}
    view=A.article(s,r,{assistant=a,ui=s.ui,title=turn and (turn.role=="user" and L("Вопрос") or L("Ответ")) or L("Диалог"),
        text=render(),buttons_table=buttons,is_show_addnote=false,rebuild_text=render,books_article=true})
    view.onClose=close
    M:show(view)
end
function A.onChatLeave(s,r)
    if r.deleted then return end
    if #r.turns==0 then
        A.log.remember(s.owner,r)
        return
    end
    if s.ui.assistant.settings:isTrue("auto_save_to_notebook") and r.saved~=#r.turns then
        save(s.ui.assistant,r)
    end
end
local function sendPrompt(s,r,entry)
    if not A.ready(s) then return end
    if entry.idx=="quick_note" then return A.quickNote(s,r and r.quote,r and r.draft) end
    if not r or not r.quote then
        return s:input(L("Текст для команды"),"",function(value)
            local t=A.log.new(s.owner,value)
            sendPrompt(s,t,entry)
        end,{multiline=true})
    end
    if entry.idx=="dictionary" or entry.idx=="term_xray" then return A.dictionary(s,r,entry.idx=="term_xray") end
    if not entry.entry.user_prompt then return end
    if s:f().name=="aiPrompts" and #s.stack>1 then s:back() end
    if s:f().name=="aiPlus" then s:back() end
    if s:f().name~="aiChat" or s:f().chat~=r then A.openChat(s,r) end
    A.send(s,r,r.draft or "",entry)
end
local function promptActions(s,item)
    local a=s.ui.assistant
    local rows={}
    if item.desc and item.desc~="" then
        rows[#rows+1]={L("Как это работает"),function() s:detail(item.text,item.desc) end,"info",id="description"}
    end
    if s.ui.highlight then
        local key=string.format("showOnMain_assistant_%02d_%s",item.order,item.idx)
        local active=a.settings:isTrue(key)
        rows[#rows+1]={active and L("Убрать из выделения") or L("Добавить в выделение"),function()
            a:onAssistantSetButton({order=item.order,idx=item.idx},active and "remove" or "add")
            if not s.closed then s:back() end
        end,"pin",id="pin"}
    end
    if #rows>0 then s:push("rows",{title=item.text,rows=rows}) end
end

V.aiSelection=function(s,c,f)
    local r=f.chat
    local y=s:sheet(c,f,"AI Assistant",{floating=true,y=c.h-546,right=function(x,cy)
        c:circle("settings","gear",x,cy,s:go("aiHome"))
    end})
    y=A.quote(c,r,y,function() A.returnToPage(s,r) end,function() s:detail(L("Цитата"),r.quote) end)
    local all=A.prompts(s.ui.assistant)
    local quick={"explain","translate","summarize","term_xray"}
    local w=(c.w-84)/2
    for i,id in ipairs(quick) do
        local x=34+(i-1)%2*(w+16)
        local top=y+math.floor((i-1)/2)*72
        local entry=all[id]
        local item={idx=id,entry=entry,text=titles[id],desc=entry and entry.desc,order=entry and entry.order or 0}
        if entry and entry.visible~=false then
            c:rect(x,top,w,61,c.block,22)
            c:icon(icons[id],x+32,top+30,23)
            c:text(item.text,x+57,top+30,w-71,19,"bold")
            c:hit(id,x,top,w,61,function() sendPrompt(s,A.log.fromSelection(s.owner,r),item) end,function() promptActions(s,item) end)
        end
    end
    c:pill("ask",L("Задать вопрос"),34,y+151,c.w-68,58,function()
        local chat=A.log.fromSelection(s.owner,r)
        A.openChat(s,chat)
        A.compose(s,chat)
    end,{icon="conversation",primary=true})
    c:pill("more",L("Другие команды"),34,y+221,c.w-68,54,s:go("aiPrompts",{selection=r}),{icon="more"})
end

V.aiPrompts=function(s,c,f)
    local _,items=A.prompts(s.ui.assistant)
    local rows={}
    for _,v in ipairs(items) do
        local title=titles[v.idx] or v.text
        rows[#rows+1]={title,function() sendPrompt(s,f.selection and A.log.fromSelection(s.owner,f.selection) or f.chat,v) end,icons[v.idx] or "sparkles",
            id="prompt:"..v.idx,hold=function() promptActions(s,v) end}
    end
    s:groupSheet(c,f,L("Команды для текста"),rows)
end
V.aiPlus=function(s,c,f)
    local r=f.chat
    local a=s.ui.assistant
    local rows={
        {L("Контекст и поиск"),s:go("aiContext",{chat=r}),"book",id="context"},
        {L("Команды для текста"),s:go("aiPrompts",{chat=r}),"sparkles",id="prompts"},
        {L("Провайдеры и модели"),s:go("aiModels"),"conversation",id="models"},
        {L("Блокнот ИИ"),s:go("aiNotes"),"doc",id="notebook",sep=true},
    }
    if #r.turns>0 then
        rows[#rows+1]={L("Сохранить диалог"),function()
            if save(a,r) then s:back() s.owner:message(L("Диалог сохранён в блокнот."),1.5) end
        end,"edit",id="save"}
        rows[#rows+1]={L("Найти в диалоге"),function() A.fullText(s,r) end,"search",id="transcript"}
        if #A.suggestions(r.turns[#r.turns])>0 then
            rows[#rows+1]={L("Что ещё спросить"),s:go("aiSuggestions",{chat=r}),"sparkles",id="suggestions"}
        end
    end
    rows[#rows+1]={L("Настройки Assistant"),s:go("aiSettings"),"gear",id="settings"}
    if #r.turns>0 then
        rows[#rows+1]={L("Переименовать чат"),function() A.rename(s,r) end,"edit",id="rename"}
    end
    if #r.turns>0 or r.info or r.quote or r.context or r.web or r.draft and r.draft:find("%S") then
        rows[#rows].sep=true
        rows[#rows+1]={L("Сбросить чат"),function() A.reset(s,r) end,"trash",id="reset",arrow=false}
    end
    local h=162+#rows*62
    s:groupSheet(c,f,L("Диалог"),rows,{floating=true,y=c.h-h})
end
V.aiContext=function(s,c,f)
    local a=s.ui.assistant
    local r=f.chat
    local rows={}
    if s.owner.document then
        if f.chapter==nil then f.chapter=not not Doc.getCurrentChapterRange(s.ui) end
        rows[#rows+1]={L("Приложить прочитанный текст"),function()
            if r.context then r.context=nil else r.context="prior" end
            s:refresh()
        end,"book",id="prior",check=not not r.context,sub=L("Только для следующего сообщения")}
        rows[#rows+1]={L("Только текущая глава"),function()
            r.context=r.context=="chapter" and "prior" or "chapter"
            s:refresh()
        end,"list",id="chapter",check=r.context=="chapter",disabled=not f.chapter or not r.context}
        rows[#rows+1]={L("Настройки контекста"),function() A.config(s,3) end,"gear",id="preferences",sep=true}
    else
        rows[#rows+1]={r.info and L("Сменить книгу") or L("Выбрать книгу"),s:go("aiBooks",{chat=r}),"book",
            id="chooseBook",sub=r.info and r.info.title or L("Только название и автор")}
        if r.info then rows[#rows+1]={L("Убрать книгу"),function()
            r.info=nil A.log.update(s.owner,r) s:refresh()
        end,"close",id="unpin"} end
        rows[#rows].sep=true
    end
    local enabled=a.settings:readSetting("use_websearch","none")~="none"
    rows[#rows+1]={L("Искать в интернете"),function()
        r.web=not r.web
        s:refresh()
    end,"globe",id="web",check=not not (r.web and enabled),disabled=not enabled,sub=L("Только в этом чате")}
    rows[#rows+1]={L("Служба поиска"),function() A.webOptions(s) end,"search",id="service",sep=true}
    rows[#rows+1]={L("Копировать вопрос"),function()
        A.setting(a,"auto_copy_asked_question",not a.settings:readSetting("auto_copy_asked_question",true))
        s:refresh()
    end,"pages",id="clipboard",check=a.settings:readSetting("auto_copy_asked_question",true),disabled=not Device:hasClipboard()}
    local y=s:sheet(c,f,L("Контекст и поиск"))
    local hint=s.owner.document and L("При отправке провайдер получит вопрос, цитату, контекст и предыдущие сообщения этого диалога.") or
        L("Провайдер получит вопрос и переписку этого чата. Библиотека и текст книг остаются на устройстве.")
    c:paragraph(hint,32,y+36,c.w-64,17,nil,c.low,"left",3)
    s:rows(c,f,rows,y+92)
end
V.aiMessage=function(s,c,f)
    local r=f.chat
    local turn=r.turns[f.index]
    local rows={
        {L("Скопировать"),function() copy(s,turn.text) end,"pages",id="copy",disabled=not Device:hasClipboard()},
        {L("Читать целиком"),function() A.fullText(s,r,f.index) end,"doc",id="read"},
        {turn.role=="user" and L("Изменить и отправить") or L("Сгенерировать заново"),function()
            s:back()
            if turn.role=="user" then A.compose(s,r,turn.text) else A.regenerate(s,r,f.index) end
        end,turn.role=="user" and "edit" or "sync",id="again",sep=true},
    }
    if r.quote and r.selection and s.ui.highlight and s.ui.highlight.selected_text==r.selection then
        rows[#rows+1]={L("Заметка к цитате"),function()
            if Annotate.add_note(s.ui,turn.text) then
                A.returnToPage(s,r)
                s.owner:message(L("Заметка добавлена."),1.5)
            end
        end,"edit",id="annotate"}
    end
    rows[#rows+1]={L("Сохранить в блокнот"),function()
        if save(s.ui.assistant,r,turn.text) then s:back() s.owner:message(L("Записано в блокнот."),1.5) end
    end,"book",id="save"}
    if turn.cards then
        rows[#rows+1]={L("Карточки"),s:go("aiCards",{cards=turn.cards}),"cards",id="cards"}
    end
    if r.viewer and r.viewer.extra_buttons then
        for i,v in ipairs(r.viewer.extra_buttons) do
            rows[#rows+1]={v.text,v.callback,"bookOpen",id="extra:"..i,hold=v.hold_callback}
        end
    end
    local h=146+#rows*62
    s:groupSheet(c,f,turn.role=="user" and L("Вопрос") or L("Ответ"),rows,{floating=true,y=c.h-h})
end
V.aiSuggestions=function(s,c,f)
    local r=f.chat
    local rows={}
    for i,q in ipairs(A.suggestions(r.turns[#r.turns])) do
        rows[i]={q,function()
            s:back()
            if s:f().name=="aiPlus" then s:back() end
            A.compose(s,r,q)
        end,"conversation",id="suggestion:"..i,h=82}
    end
    s:groupSheet(c,f,L("Что ещё спросить"),rows)
end
end
