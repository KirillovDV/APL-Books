-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Adapter for Assistant 1.22. The real Querier retains provider handling,
-- SSE parsing, timeouts, retry, tools, search and cancellation.
local M=require("ui/uimanager")
local Device=require("device")
local Trapper=require("ui/trapper")
local Net=require("utils/net")
local Text=require("utils/text")
local Base=require("utils/base")
local Prompts=require("core/prompts")
local Conversation=require("core/conversation")
local Doc=require("utils/doc")
local util=require("util")
local function list(t,n)
    local out={}
    for i=1,n or #t do out[i]=t[i] end
    return out
end
local function system(a,prompt)
    local default=Prompts.assistant_prompts.default
    local msg=prompt and prompt.system_prompt or (not prompt and a.config:getFeature("system_prompt")) or default.system_prompt
    if Prompts.isSuggestionsEnabled(a.settings,prompt or default) then
        msg=msg..Prompts.assistant_prompts.suggestions_prompt
    end
    return {role="system",content=Prompts.withResponseLanguage(msg,a.settings:readSetting("response_language") or a.ui_language)}
end
local function withContext(a,r,text)
    if not a.ui.document or not r.context then return text end
    local chapter=r.context=="chapter"
    local excerpt
    if chapter then excerpt=Doc.extractCurrentChapterText(a)
    else excerpt=Doc.extractBookTextForAnalysis(a) end
    if not excerpt or excerpt=="" then return nil end
    local kind=chapter and "the text of the current chapter I am reading" or "the book text up to my current position"
    return text.."\n\n [! IMPORTANT !] Here is "..kind..", only consider this text for your response, and answer in language of previous part of the question:\n [BOOK TEXT BEGIN]\n"..excerpt.."\n[BOOK TEXT END]"
end
local function body(answer)
    local _,text=Text.splitReasoning(answer)
    return util.trim(Text.stripSuggestions(text))
end

return function(A)
local V=A.Layer.views
function A.online(s,fn,failed)
    local p=s.owner
    local frame=s:f()
    -- Wifi reconnection can complete after a reset, a switch or another
    -- tap on Send. Never deliver a stale callback or run a request twice.
    local token={}
    frame.online=token
    local function run()
        if p.dead or p.detached or s.closed or frame~=s:f() or frame.online~=token then return end
        frame.online=nil
        Trapper:wrap(function()
            local ok=pcall(fn)
            if not ok and not s.closed and not p.dead then
                if failed then failed() end
                s:push("aiError",{message=L("Не удалось выполнить команду Assistant. Проверь модель и параметры запроса.")})
            end
        end)
    end
    Net.runWhenOnlineFast(run)
end

-- Keep intermediate content off the reader framebuffer. Throttle publication
-- to a small live area, with no animation timer while the model is waiting.
local function stream(q,p,bg,title,identity)
    q.user_interrupted=false
    q.stream_phase=nil
    local f={model=identity.model,provider=identity.label,title=title or "",locked=true,
        automatic=q.settings:readSetting("stream_mode_auto_scroll",true),
        large=q.settings:readSetting("large_stream_dialog",true),text="",phase="waiting"}
    local win=A.window(p,"aiStream",f)
    local closed=false
    local scheduled=false
    local pending={}
    local channel
    local function flush()
        scheduled=false
        if closed or win.closed or win:f()~=f then return end
        local phase=channel or "waiting"
        local delta=table.concat(pending)
        pending={}
        if phase==f.phase and delta=="" then return end
        if f.phase=="reasoning" and phase=="answer" then f.text="" end
        f.phase=phase
        if phase~="reasoning" or q.settings:isTrue("show_reasoning") then
            f.text=f.text..delta
        end
        if f.redraw then f.redraw() else win:refresh() end
    end
    f.cancel=function()
        if not closed and not q.user_interrupted then
            q.user_interrupted=true
            if q.interrupt_stream then q.interrupt_stream() end
        end
    end
    f.prevent_back=f.cancel
    f.leave=function()
        if scheduled then M:unschedule(flush) end
        if not closed then M:nextTick(f.cancel) end
    end
    f.scroll=function()
        f.automatic=not f.automatic
        A.setting(q.assistant,"stream_mode_auto_scroll",f.automatic)
        if f.redraw then f.redraw() end
    end
    M:show(win,"ui")
    local ok,content,tool_or_error,details=pcall(q.processStream,q,bg,function(part)
        if win.closed or closed then return end
        local phase=q.stream_phase
        if phase~="reasoning" and phase~="answer" then return end
        -- A single pipe read can finish reasoning and start the answer
        -- before the next E-Ink update. Never mix those two text buffers.
        if phase~=channel then
            pending={}
            channel=phase
        end
        if part and part~="" then pending[#pending+1]=part end
        if not scheduled then scheduled=true M:scheduleIn(.42,flush) end
    end)
    closed=true
    if scheduled then M:unschedule(flush) end
    q.interrupt_stream=nil
    win:close()
    if q.user_interrupted then return nil,q.handler.CODE_CANCELLED end
    if not ok then return nil,"stream" end
    if type(tool_or_error)=="table" then return true,content,tool_or_error end
    if tool_or_error then return nil,tool_or_error,details end
    return true,content
end

function A.hookQuery(q,p)
    if q.books_owner==p then return end
    q.books_owner=p
    local query,show,err=q.query,q.showStremDialog,q.showError
    function q:showStremDialog(bg,title,identity)
        if p.dead or p.detached then return show(self,bg,title,identity) end
        return stream(self,p,bg,title,identity)
    end
    function q:query(history,title,opts)
        if p.dead or p.detached then return query(self,history,title,opts) end
        self.user_interrupted=false
        p.ai_last=nil
        local answer,problem=query(self,history,title,opts)
        if answer and not self.books_own then
            -- Feature and dictionary requests construct their own histories.
            -- Keep the original table for their viewer, never render raw
            -- context/tool records as user messages.
            local request={wire=history,title=title,answer=answer}
            p.ai_last=request
            M:nextTick(function() if p.ai_last==request then p.ai_last=nil end end)
        end
        return answer,problem
    end
    function q:showError(reason,history)
        if p.dead or p.detached then return err(self,reason,history) end
        if not self.user_interrupted then A.show(p,"aiError",{message=A.describeError(reason)}) end
    end
end

local function restore(a,r,count,prompt)
    if r.wire then return list(r.wire) end
    local wire={system(a,prompt)}
    for i=1,count do
        local m=r.turns[i]
        wire[#wire+1]={role=m.role,content=m.text}
    end
    return wire
end
local function build(s,r,question,action)
    local a=s.ui.assistant
    local d=a.assistant_dialog
    local prompt=action and action.entry
    local wire=restore(a,r,#r.turns,prompt)
    local before=#wire
    local extended=withContext(a,r,question)
    if not extended then return end
    local label=action and action.text or question
    local web=action and prompt.use_websearch or (not action and r.web)
    if action then
        if prompt.use_book_context and a.settings:readSetting("prepend_book_metadata",true) then
            wire[#wire+1]=d:_buildBookContextMessage(r.quote)
        end
        local msg={role="user",content=d:_formatUserPrompt(prompt.user_prompt,r.quote or "",extended)}
        Base.set_attr(msg,"prompt_title",action.text)
        Base.set_attr(msg,"user_input",question)
        Base.set_attr(msg,"highlight_text",r.quote)
        Base.set_attr(msg,"use_websearch",not not web)
        Base.set_attr(msg,"show_suggestions",Prompts.isSuggestionsEnabled(a.settings,prompt))
        wire[#wire+1]=msg
        if question~="" then label=label.." · "..question end
    else
        local useBook=r.includeBook~=false and (s.owner.document~=nil or r.quote~=nil)
        d:_prepareMessageHistoryForUserQuery(wire,r.quote,extended,web,useBook)
    end
    -- Explicit excerpts are single-use. Keep the prompt without its
    -- attached chapter for follow-ups and regeneration.
    local clean
    if extended~=question then
        clean=action and d:_formatUserPrompt(prompt.user_prompt,r.quote or "",question) or question
    end
    return {wire=wire,before=before,question=label,web=web,typed=question,original=#r.turns,clean=clean,
        suggested=Base.get_attr(wire[#wire],"show_suggestions"),action=action and action.idx}
end

local function publish(s,r,request)
    local a=s.ui.assistant
    local q=a.querier
    local wire=list(request.wire)
    local first=wire[1]
    if r.info and not s.owner.document and first and first.role=="system" then
        -- Bind this visible metadata only for this request. Never store
        -- a file path or a copy of the library in the model history.
        local meta=L("Название книги: ")..r.info.title
        if r.info.author~="" then meta=meta..L("\nАвтор: ")..r.info.author end
        local last=wire[#wire]
        wire[#wire]=setmetatable({role="user",content=last.content.."\n\n"..meta},getmetatable(last))
    end
    local opts={use_websearch=request.web and a.settings:readSetting("use_websearch","none") or "none"}
    q.books_own=true
    local ok,answer,err=pcall(q.query,q,wire,request.question,opts)
    q.books_own=nil
    if s.closed or s.owner.dead then return end
    if not ok or err or type(answer)~="string" or answer=="" then
        if not request.regeneration then r.draft=request.typed end
        if q.user_interrupted then
            s:refresh()
            return
        end
        s:push("aiError",{message=A.describeError(err),retry=function()
            A.send(s,r,nil,nil,request)
        end})
        return
    end
    -- Commit after success only. A cancelled regeneration leaves the
    -- previous answer and any later messages intact.
    local user=request.wire[#request.wire]
    if request.clean then
        user=setmetatable({role="user",content=request.clean},getmetatable(user))
    end
    wire[#request.wire]=user
    Conversation.append_answer(wire,answer,request.suggested)
    r.wire=wire
    if not request.regeneration then
        r.draft=nil
        r.context=nil
    end
    r.turns=list(r.turns,request.original)
    local model=A.model(a)
    r.turns[#r.turns+1]={role="user",text=request.question,model=model,start=request.before,
        last=#request.wire,web=request.web,action=request.action}
    r.turns[#r.turns+1]={role="assistant",text=body(answer),model=model,raw=answer}
    A.log.remember(s.owner,r)
    local f=s:f()
    if f.name~="aiChat" or f.chat~=r then f=A.openChat(s,r) end
    f.layout=nil
    f.last=true
    s:refresh()
    if request.action=="flashcards" then
        local saved=require("feature/flashcards").showPreview(a,answer)
        if not saved then s.owner:message(L("Не удалось разобрать карточки. Сохранён исходный ответ."),3) end
    end
end
function A.send(s,r,question,action,retry)
    if not A.ready(s) or r.busy then return end
    if not action and not retry and (not question or not question:find("%S")) then return A.compose(s,r) end
    local a=s.ui.assistant
    local function finish() r.busy=nil a.querier.books_own=nil end
    A.online(s,function()
        if r.busy then return end
        r.busy=true
        local request=retry or build(s,r,question,action)
        if not request then
            finish()
            return s:push("aiError",{message=L("Не удалось извлечь текст. Отключи контекст или выбери другую главу.")})
        end
        if request.typed and request.typed~="" and a.settings:readSetting("auto_copy_asked_question",true)
            and Device:hasClipboard() then Device.input.setClipboardText(request.typed) end
        publish(s,r,request)
        finish()
    end,finish)
end
function A.regenerate(s,r,index)
    if not A.ready(s) then return end
    if r.turns[index].role=="assistant" then index=index-1 end
    local user=r.turns[index]
    if not user then return end
    local request={question=user.text,typed="",original=index-1,web=user.web,action=user.action}
    if r.wire and user.last then
        request.wire=list(r.wire,user.last)
        request.before=user.start
        request.suggested=Base.get_attr(request.wire[#request.wire],"show_suggestions")
    else
        local draft={quote=r.quote,turns=list(r.turns,index-1),web=r.web}
        request=build(s,draft,user.text)
    end
    if index<#r.turns-1 then
        local fork=A.log.fromSelection(s.owner,r)
        fork.turns=list(r.turns,index-1)
        fork.info=r.info
        r=fork
        A.openChat(s,r)
    end
    request.regeneration=true
    A.send(s,r,nil,nil,request)
end
function A.dictionary(s,r,term)
    if not A.ready(s) then return end
    local function run()
        if #r.turns>0 then
            r=A.log.fromSelection(s.owner,r)
        end
        s.owner.ai_next=r
        require("dialogs/dict")(s.ui.assistant,r.quote,nil,term and "term_xray" or nil)
        s.owner.ai_next=nil
    end
    A.online(s,run,function() s.owner.ai_next=nil end)
end
-- Results originating from the plugin's own gestures, dictionary and book
-- tools are built by its original controllers. Keep their callbacks, source
-- notebook and vocabulary actions; render their responses as a Books chat.
local Viewer=require("dialogs/viewer")
local new=Viewer.new
function Viewer:new(spec)
    local a=spec and spec.assistant
    local p=a and a.books_owner
    local record=p and p.ai_last
    if not record or p.dead or p.detached or not p.ai or spec.books_article then return new(self,spec) end
    p.ai_last=nil
    local r=p.ai_next or A.log.new(p,spec.highlighted_text)
    local text=spec.title or record.title or L("Вопрос")
    local wire=record.wire
    local last=#wire
    if wire[last] and wire[last].role=="assistant" then last=last-1
    else Conversation.append_answer(wire,record.answer,false) end
    local model=A.model(a)
    local user=wire[last]
    if user and user.role=="user" and not Base.get_attr(user,"is_context") then
        text=Base.get_attr(user,"prompt_title") or Base.get_attr(user,"user_input") or text
    end
    r.wire=wire
    r.includeBook=false
    r.turns={{role="user",text=text,model=model,start=1,last=last},
        {role="assistant",text=body(record.answer),model=model,raw=record.answer}}
    r.viewer=spec
    r.notebook=spec.notebook_path
    if r.quote and not r.selection and a.ui.highlight then r.selection=a.ui.highlight.selected_text end
    A.log.remember(p,r)
    return A.window(p,"aiChat",{chat=r,last=true})
end
V.aiError=function(s,c,f)
    local y=s:sheet(c,f,L("Нет ответа"),{floating=true,y=c.h-345})
    c:paragraph(f.message,44,y+48,c.w-88,20,nil,c.fg,"center",3)
    if f.retry then c:pill("retry",L("Повторить"),39,y+108,c.w-78,54,function() s:back() f.retry() end,{primary=true}) end
    c:pill("models",L("Провайдеры и модели"),39,y+174,c.w-78,54,s:go("aiModels"))
end
end
