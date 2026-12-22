-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- The extension is optional. No Assistant import or initialization on
-- devices without it. Never open its configuration or persist its keys.
local M=require("ui/uimanager")
local Device=require("device")
local Log=require("books/ailog")
local A={log=Log}
local installed=false

function A.model(a)
    local q=a.querier
    if not q or not q.handler or not a.config:getProvider(q.provider_name) then return L("Нет модели"),"AI Assistant" end
    local model=q:getEffectiveModel()
    return model~="" and model or L("По умолчанию"),q:getProviderLabel() or "AI Assistant"
end
function A.configured(a)
    return a and a.config and not a.config:getLoadError() and a.querier and a.querier.handler and a.config:getProvider(a.querier.provider_name) and a.assistant_dialog
end
function A.setting(a,k,v)
    if v==nil then a.settings:delSetting(k) else a.settings:saveSetting(k,v) end
    a.updated=true
end
function A.show(p,name,data)
    if p.dead or p.detached then return end
    return p:open(name,data)
end
function A.ready(s)
    if A.configured(s.ui.assistant) then return true end
    if s:f().name~="aiSetup" then s:push("aiSetup") end
end
function A.enter(p,quote)
    local a=p.ui.assistant
    if not A.configured(a) then return A.show(p,"aiSetup") end
    local r=Log.new(p,quote)
    if r.quote then
        r.selection=p.ui.highlight and p.ui.highlight.selected_text
        return A.show(p,"aiSelection",{chat=r})
    end
    Log.activate(p,r)
    return A.show(p,"aiChat",{chat=r,opaque=true})
end
function A.returnToPage(s,r)
    local p=s.owner
    if not p.document or p.document.file~=r.source then return end
    local ui=p.ui
    if s.ai_window then s:close() end
    if ui.highlight and ui.highlight.selected_text then ui.highlight:onClose() end
    if p.layer then p.layer:close() end
    if r.anchor and ui.rolling then p:emit("GotoXPointer",r.anchor)
    elseif r.page then p:emit("GotoPage",math.min(r.page,p.document:getPageCount())) end
end
function A.openChat(s,r,replace)
    -- History is a picker. Switching never stacks one conversation on
    -- another, so Back returns to the original home, book or selection.
    if replace then
        -- History can also be entered via + → Settings → History.
        -- Pop every intervening menu in the current window, but leave
        -- the screen which originally launched the conversation in place.
        local prior
        for i=#s.stack,1,-1 do
            if s.stack[i].name=="aiChat" then prior=i break end
        end
        if prior then
            while #s.stack>prior do s:remove() end
            if s:f().chat==r then s:refresh() return s:f() end
            s:remove()
        elseif s:f().name=="aiHistory" then s:remove() end
    end
    r=r or Log.new(s.owner)
    Log.activate(s.owner,r)
    return s:push("aiChat",{chat=r,opaque=true})
end
function A.resume(s)
    if A.ready(s) then A.openChat(s,Log.current(s.owner)) end
end
function A.prompts(a)
    local prompts=require("core/prompts")
    local all=prompts.getMergedPrompts(a.config:getFeature("prompts"))
    local list={}
    for id,entry in pairs(all or {}) do
        if type(entry)=="table" and entry.visible~=false then
            list[#list+1]={idx=id,order=entry.order or 1000,text=entry.text or id,desc=entry.desc,entry=entry}
        end
    end
    table.sort(list,function(x,y) return x.order==y.order and x.idx<y.idx or x.order<y.order end)
    return all,list
end

function A.quickNote(s,quote,initial)
    local a=s.ui.assistant
    s:input(L("Быстрая заметка"),initial or "",function(text)
        if not a.quicknote then a.quicknote=require("dialogs/quicknote"):new(a) end
        a.quicknote:saveNote(text,quote)
    end,{multiline=true,empty=quote and quote~="",hint=L("Текст заметки")})
end
-- Views created by the extension itself are shown with UIManager:show().
-- Use a real separate top-level widget in this case, so closing it restores
-- the dictionary, selection or reader which initiated the command.
function A.window(p,name,fields)
    local s=A.Layer:new{owner=p,ai_window=true,ai_parent=p.layer,covers_fullscreen=true}
    s.covers_fullscreen=true
    p.layer=s
    fields.opaque=true
    if name=="aiChat" then Log.activate(p,fields.chat) end
    s:push(name,fields)
    return s
end
function A.describeError(err)
    -- Upstream errors may contain request details. Whitelist categories,
    -- never interpolate the exception, request headers, or provider URL.
    local msg=tostring(err or ""):lower()
    if msg:find("401") or msg:find("403") or msg:find("unauthorized") then
        return L("Провайдер отклонил доступ. Проверь выбранный профиль и права на модель.")
    elseif msg:find("402") or msg:find("balance") then
        return L("Недостаточно средств у провайдера. Проверь баланс профиля.")
    elseif msg:find("429") then return L("Слишком много запросов. Повтори попытку позже.")
    elseif msg:find("timeout") or msg:find("network") or msg:find("connect") then
        return L("Нет ответа от сервера. Проверь Wi-Fi и доступ к провайдеру.")
    elseif msg:find("404") or msg:find("model") then return L("Модель недоступна. Выбери другую модель.")
    elseif msg:find("context") or msg:find("413") then return L("Запрос слишком длинный. Сократи цитату или контекст.") end
    return L("Не удалось получить ответ. Проверь соединение и настройки модели.")
end
local function adapt(a,p)
    local d=a.assistant_dialog
    if d and d.books_owner~=p then
        d.books_owner=p
        local ask=d.showAskDialog
        function d:showAskDialog(quote)
            if p.dead or p.detached then return ask(self,quote) end
            A.enter(p,quote)
            return true
        end
    end
    if a.querier then A.hookQuery(a.querier,p) end
    if a.books_owner==p then return end
    a.books_owner=p
    function a:onAskAIQuestion()
        A.enter(p)
        return true
    end
    function a:onAskAIQuickNote()
        p:present(A.quickNote)
        return true
    end
end
function A.attach(p)
    local a=p.ui.assistant
    if not a or not a.meta or a.meta.version~="1.22" or not a.settings or not a.config or p.dead or p.detached then return end
    if not installed then
        require("books/aiquery")(A)
        require("books/aichat")(A)
        require("books/aiprefs")(A)
        require("books/aidialogs")(A)
        require("books/aisessions")(A)
        require("books/aieditor")(A)
        require("books/aicards")(A)
        require("books/aiarticle")(A)
        require("books/ainotebook")(A)
        require("books/aihelp")(A)
        require("books/aiextras")(A)
        installed=true
    end
    p.ai=A
    adapt(a,p)
    return A
end
function A.detach(p)
    if p.ai then
        Log.detach(p)
        p.ai_last=nil
        p.ai_next=nil
        while p.layer and p.layer.ai_window do
            local current=p.layer
            current:close()
            if p.layer==current then break end
        end
    end
end
function A.init(Layer)
    A.Layer=Layer
    Layer.views.aiUnavailable=function(s,c,f)
        local y=s:sheet(c,f,"AI Assistant")
        c:disc(c.w/2,y+60,92,c.control)
        c:icon("sparkles",c.w/2,y+60,43)
        c:center(L("Подключи Assistant"),c.w/2,y+150,c.w-80,30,"display")
        c:paragraph(L("Для чата нужен плагин AI Assistant 1.22. Установи его в папку plugins, включи и перезапусти KOReader."),49,y+236,c.w-98,20,nil,c.low,"center",4)
        c:pill("plugins",L("Управление плагинами"),24,y+338,c.w-48,55,s:go("plugins"),{primary=true})
    end
end
return A
