-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Build rows from the plugin's exported menu, including on-demand children.
-- Keep field access and provider configuration in Assistant.
local Registry=require("core/provider_registry")
local Settings=require("dialogs/settings_menu")
local Util=require("util")
local Notebook=require("feature/notebook")
local M=require("ui/uimanager")
local Event=require("ui/event")
local ffi=require("ffi/util")
local function menu(a)
    local top={}
    Settings.addToMainMenu(a,top)
    return top.ai_assistant.sub_item_table
end
local function branch(item)
    if item.sub_item_table_func then return item.sub_item_table_func() end
    return item.sub_item_table
end
local function pick(a,n)
    local items=menu(a)
    return items[#items-n]
end
local function group(s,title,item,kind)
    s:push("aiOptions",{title=title,parent=item,kind=kind})
end
return function(A)
local V=A.Layer.views
function A.config(s,id)
    local item=Settings.genMenuSettings(s.ui.assistant)[id]
    if item then group(s,item.text or L("Настройки"),item,id) end
end
function A.insights(s)
    local items=menu(s.ui.assistant)
    if s.owner.document then group(s,L("О книге"),items[2],"book") end
end
function A.webOptions(s)
    group(s,L("Веб-поиск"),pick(s.ui.assistant,1),"web")
end
local function noteFile(s)
    local a=s.ui.assistant
    if not s.owner.document then return Notebook.getGeneralNotebookFilePath(a) end
    local file=Notebook.getBookModeNotebookPath(a)
    if not file then file=s.ui.bookinfo:getNotebookFile(s.ui.doc_settings) end
    return file
end
local function noteView(s,path)
    local file=path or noteFile(s)
    if not file or not Util.pathExists(file) then
        return s.owner:message(L("Блокнот пока пуст. Добавь заметку или сохрани ответ."),2.5)
    end
    Notebook.openNotebookFile(s.ui.assistant,file)
end
local function manageNote(s,file)
    file=file or noteFile(s)
    if not file or not Util.pathExists(file) then return noteView(s,file) end
    local title=(file:match("([^/]+)$") or file):gsub("%.[mM][dD]$","")
    local rows={{L("Читать"),function() noteView(s,file) end,"bookOpen",id="view"}}
    if s.owner.document then
        rows[#rows+1]={L("Редактировать"),function() M:broadcastEvent(Event:new("ShowNotebookFile")) end,"edit",id="edit"}
    end
    rows[#rows+1]={L("Расположение файла"),function() s:detail(title,file) end,"folder",id="location",sep=true}
    rows[#rows+1]={L("Удалить файл"),function()
        s:confirm(L("Удалить блокнот?"),L("Файл со всеми записями исчезнет."),L("Удалить"),function()
            local ok=Util.removeFile(file)
            if ok then s:back() else s.owner:message(L("Не удалось удалить блокнот."),2) end
        end)
    end,"trash",id="delete"}
    s:push("rows",{title=title,rows=rows})
end
local captions={L("Добавить провайдера"),L("Сервисы веб-поиска"),L("Контекст книги"),L("Ответы"),L("Словарь"),
    L("Заметки ИИ"),L("Другие настройки"),L("Обновление Assistant")}
local symbols={"plus","globe","book","conversation","bookOpen","edit","gear","sync"}
V.aiSetup=function(s,c,f)
    local y=s:sheet(c,f,"AI Assistant")
    c:disc(c.w/2,y+54,90,c.control)
    c:icon("sparkles",c.w/2,y+54,43)
    c:center(L("Настрой подключение"),c.w/2,y+148,c.w-77,30,"display")
    c:paragraph(L("Выбери провайдера и модель. Настройки подключения хранит AI Assistant."),47,y+214,c.w-94,19,nil,c.low,"center",3)
    c:pill("addProvider",L("Добавить провайдера"),24,y+285,c.w-48,58,function() A.config(s,1) end,{primary=true})
    c:pill("settings",L("Настройки Assistant"),24,y+357,c.w-48,56,s:go("aiSettings"))
end
V.aiHome=function(s,c,f)
    local a=s.ui.assistant
    local m,provider=A.model(a)
    local y=s:sheet(c,f,"AI Assistant",{right=function(x,cy)
        c:circle("settings","gear",x,cy,s:go("aiSettings"))
    end})
    c:rect(22,y,c.w-44,92,c.block,24)
    c:disc(71,y+46,59,c.fg)
    c:icon("sparkles",71,y+46,29,true)
    c:text(m,120,y+32,c.w-198,21,"bold")
    c:text(provider,120,y+63,c.w-198,17,nil,c.low)
    c:icon("next",c.w-58,y+46,19)
    c:hit("models",22,y,c.w-44,92,s:go("aiModels"))
    local rows={
        {L("Новый диалог"),function() A.enter(s.owner) end,"conversation",id="ask"},
        {L("История диалогов"),s:go("aiHistory"),"chats",tostring(#A.log.list(s.owner)),id="history",sep=true},
    }
    if s.owner.document then
        rows[#rows+1]={L("О книге"),function() if A.ready(s) then A.insights(s) end end,"book",id="insights"}
        local items=menu(a)
        if #items>7 then
            rows[#rows+1]={L("Мои команды для книги"),function() group(s,L("Мои команды"),items[3],"custom") end,"sparkles",id="custom"}
        end
    end
    rows[#rows+1]={L("Словарь ИИ"),function() A.lookup(s) end,"bookOpen",id="dictionary"}
    rows[#rows+1]={L("Команды для цитат"),s:go("aiPrompts"),"list",id="prompts"}
    rows[#rows+1]={L("Быстрая заметка"),function() A.quickNote(s) end,"edit",id="note"}
    rows[#rows+1]={L("Блокнот ИИ"),s:go("aiNotes"),"doc",id="notebook",sep=true}
    rows[#rows+1]={L("Веб-поиск"),function() A.webOptions(s) end,"globe",id="web"}
    rows[#rows+1]={L("Справка"),s:go("aiHelp"),"info",id="help",hold=function() A.about(s) end}
    s:rows(c,f,rows,y+110)
end
V.aiSettings=function(s,c,f)
    local a=s.ui.assistant
    local items=Settings.genMenuSettings(a)
    local rows={{L("Провайдеры и модели"),s:go("aiModels"),"sparkles",A.model(a),id="models"}}
    for i,item in ipairs(items) do
        local row=s:menuRow(item,items,captions[i] or item.text,symbols[i] or "gear")
        row.id="setting:"..i
        if i==8 then row[2]=s:go("aiUpdate")
        elseif item.sub_item_table or item.sub_item_table_func then
            row[2]=function() group(s,row[1],item,i) end
        end
        row.sep=i==2 or i==6
        rows[#rows+1]=row
    end
    rows[#rows+1]={L("История диалогов"),s:go("aiHistory"),"chats",id="history"}
    rows[#rows+1]={L("О расширении"),function() A.about(s) end,"info",a.meta.version,id="about"}
    s:groupSheet(c,f,L("Настройки Assistant"),rows)
end
V.aiOptions=function(s,c,f)
    local items=branch(f.parent) or {}
    local rows={}
    for i,v in ipairs(items) do
        -- Keep our sheet as the return destination of book commands,
        -- even when TouchMenu would normally dismiss the entire menu.
        local command=v
        if f.kind=="book" or f.kind=="custom" then
            command=setmetatable({keep_menu_open=true},{__index=v})
        end
        local r=s:menuRow(command,items)
        r.id="option:"..i
        if f.kind==2 then
            local Search=require("core/search_registry")
            local key=require("core/search_tools").TOOL_KEYS[i]
            local profile=s.ui.assistant.config:getProvider(key)
            local checked=r[1]:find("☑",1,true)
            r[1]=r[1]:gsub("^☑ ",""):gsub("^☐ ","")
            r[3]=checked and "circlecheck" or "globe"
            r.hold=function()
                s:push("rows",{title=r[1],rows={
                    {L("Редактировать"),function() s:back() r[2]() end,"edit",id="edit"},
                    {L("Удалить сервис"),function()
                        s:confirm(L("Удалить сервис?"),r[1],L("Удалить"),function()
                            Search.deleteSearchTool(s.ui.assistant,key) s:back()
                        end)
                    end,"trash",id="delete",disabled=not Search.is_deletable(profile)},
                }})
            end
        elseif f.kind=="4/2" and i==1 then
            r[2]=function() A.textSize(s) end
        elseif f.kind==4 and i==1 then
            local edit=r[2]
            r[2]=function() A.editor(s.owner,"languages",edit) end
        end
        if (v.sub_item_table_func or v.sub_item_table) and not v.callback and not v.checkmark_callback then
            r[2]=function() group(s,r[1],v,tostring(f.kind).."/"..i) end
        end
        if f.kind=="book" or f.kind=="custom" then
            local run=r[2]
            r[2]=function()
                s:confirm(L("Отправить запрос?"),L("Провайдер получит данные книги."),L("Отправить"),run)
            end
        end
        rows[#rows+1]=r
    end
    if #rows==0 then
        local y=s:sheet(c,f,f.title)
        c:empty("gear",L("Нет параметров"),L("Проверь выбранный профиль."),y+140)
    else s:groupSheet(c,f,f.title,rows) end
end

local function changeModel(s,q,value)
    if s.ui.assistant.querier~=q or not q.provider_name then return end
    A.setting(s.ui.assistant,"selected_model_"..q.provider_name,value)
    q.handler:SyncOptions(q)
    s:back()
end
local function models(s)
    if not A.ready(s) then return end
    local q=s.ui.assistant.querier
    local f=s:push("aiModelList",{models={},q=q,id=q.provider_name})
    if not q.handler.can_fetch_models then return end
    f.reload=function()
        A.online(s,function()
            local result,err=q.handler:FetchModels()
            if s.closed or f~=s:f() or q.provider_name~=f.id then return end
            if err==q.handler.CODE_CANCELLED and err~=nil then return end
            if err or not result or #result==0 then
                return s:push("aiError",{message=L("Не удалось получить список моделей. Можно ввести название вручную."),retry=f.reload})
            end
            f.models=result
            f.page=1
            local active=q:getEffectiveModel()
            for i,v in ipairs(result) do if v.id==active then f.current=i break end end
            s:refresh()
        end)
    end
    f.reload()
end
V.aiModels=function(s,c,f)
    local a=s.ui.assistant
    local q=a.querier
    local rows={}
    local active=q and q.provider_name
    if q and q.handler and a.config:getProvider(active) then
        rows[#rows+1]={L("Модель"),function() models(s) end,"conversation",A.model(a),id="browse",hold=function()
            s:push("aiModelList",{models={},q=q,id=active})
        end}
        local current=a.config:getProvider(active)
        if current and Registry.hasReasoningOptions(active,current) then
            rows[#rows+1]={L("Параметры рассуждения"),s:go("aiReasoning",{provider=active}),"tools",id="reasoning"}
        end
        if current and Registry.is_editable(current) then
            rows[#rows+1]={L("Изменить профиль"),function()
                Registry.showProviderDialog(a,nil,nil,nil,nil,active)
            end,"edit",id="edit"}
        end
        rows[#rows].sep=true
        for id,profile in ffi.orderedPairs(a.config:getProviderSettings()) do
            if q:is_valid_provider(id,profile) and profile.visible~=false then
                local label=q:getProviderLabel(profile,id)
                local model=a.settings:readSetting("selected_model_"..id) or profile.model
                rows[#rows+1]={label,function()
                    if q.provider_name==id then return end
                    local ok=q:load_model(id)
                    if not ok then return s:push("aiError",{message=L("Профиль недоступен. Проверь параметры соединения.")}) end
                    A.setting(a,"provider",id)
                    s:refresh()
                end,"sparkles",sub=model,id="profile:"..id,radio=true,check=active==id}
            end
        end
        rows[#rows].sep=true
    end
    rows[#rows+1]={L("Добавить провайдера"),function() A.config(s,1) end,"plus",id="addProvider"}
    rows[#rows+1]={L("Настройки Assistant"),s:go("aiSettings"),"gear",id="settings"}
    s:groupSheet(c,f,L("Провайдеры и модели"),rows)
end
V.aiModelList=function(s,c,f)
    local q=f.q
    if not f.selection and q.provider_name~=f.id then
        s:sheet(c,f,L("Выбор модели"))
        c:empty("sparkles",L("Профиль изменился"),L("Открой список моделей заново."))
        return
    end
    local y=s:sheet(c,f,L("Выбор модели"),{right=f.reload and function(x,cy) c:circle("reload","sync",x,cy,f.reload) end})
    local selected=q and q:getEffectiveModel() or ""
    local function choose(str)
        if f.selection then
            s:close()
            f.selection(str or "")
        else changeModel(s,q,str) end
    end
    c:rect(22,y,c.w-44,54,c.block,27)
    c:icon("search",51,y+27,23)
    c:text(f.search and f.search~="" and f.search or L("Поиск моделей"),79,y+27,c.w-160,19,nil,c.low)
    c:hit("filter",22,y,c.w-112,54,function()
        s:input(L("Поиск моделей"),f.search,function(v) f.search=v f.page=1 s:refresh() end,{empty=true})
    end)
    if f.search and f.search~="" then c:circle("clear","close",c.w-52,y+27,function()
        f.search="" f.page=1 s:refresh()
    end,{d=34,size=19}) end
    local rows={}
    for i,v in ipairs(f.models) do
        if type(v.id)=="string" and (not f.search or v.id:lower():find(f.search:lower(),1,true)
            or v.name and v.name:lower():find(f.search:lower(),1,true)) then
            rows[#rows+1]={v.id,function() choose(v.id) end,nil,check=v.id==selected,radio=true,id="model:"..i}
        end
    end
    if #rows==0 then
        c:empty("search",#f.models==0 and L("Список недоступен") or L("Нет совпадений"),L("Название можно ввести вручную."),y+169)
    else s:rows(c,f,rows,y+75,c.h-92) end
    local w=(c.w-61)/2
    c:pill("reset",f.selection and L("Отмена") or L("По умолчанию"),22,c.h-68,w,51,function()
        if f.selection then s:close() else choose(nil) end
    end)
    c:pill("manual",L("Ввести вручную"),38+w,c.h-68,w,51,function()
        s:input(L("Название модели"),selected,choose)
    end,{primary=true})
end
V.aiReasoning=function(s,c,f)
    local a=s.ui.assistant
    local provider=a.config:getProvider(f.provider)
    local key=Registry.resolveCatalogKey(f.provider,provider)
    local catalog=Registry.PARAM_CATALOG[key] or {}
    if not f.selected then
        f.selected={}
        local current=Registry.getReasoningOverlay(a.settings,f.provider)
        for i,item in ipairs(catalog) do
            local v=current[item.key]
            f.selected[i]=type(v)==type(item.value) and (v==item.value or type(v)=="table" and Util.tableEquals(v,item.value))
        end
    end
    local function build()
        local options={}
        for i,item in ipairs(catalog) do
            if f.selected[i] then options[item.key]=Util.tableDeepCopy(item.value) end
        end
        return options
    end
    local rows={}
    for i,v in ipairs(catalog) do
        rows[i]={v.desc,function()
            local selected=not f.selected[i]
            for j,item in ipairs(catalog) do
                if v.key==item.key then f.selected[j]=false end
            end
            f.selected[i]=selected
            s:refresh()
        end,nil,
            check=not not f.selected[i],id="param:"..i,h=74}
    end
    local y=s:sheet(c,f,L("Параметры рассуждения"))
    s:rows(c,f,rows,y,c.h-92)
    local w=(c.w-61)/2
    c:pill("test",L("Проверить"),22,c.h-68,w,51,function() Registry.testReasoningOptions(a,f.provider,build()) end)
    c:pill("save",L("Применить"),38+w,c.h-68,w,51,function()
        local opts=build()
        A.setting(a,Registry.getReasoningKey(f.provider),next(opts) and opts or nil)
        if a.querier.provider_name==f.provider then a.querier.handler:SyncOptions(a.querier) end
        s:back()
    end,{primary=true})
end
V.aiNotes=function(s,c,f)
    local a=s.ui.assistant
    local rows={{L("Новая заметка"),function() A.quickNote(s) end,"edit",id="note"},
        {L("Открыть блокнот"),function() noteView(s) end,"doc",id="open",hold=function() manageNote(s) end,sep=true}}
    if not s.owner.document and Notebook.isEnabled(a) then
        local current=Notebook.getActive(a)
        local books=Notebook.list(a) or {}
        for i,v in ipairs(books) do
            rows[#rows+1]={v.name or v.filename,function()
                Notebook.setActive(a,v)
                s:refresh()
            end,"book",id="notebook:"..i,check=current and current.filename==v.filename or false,radio=true,
                hold=function() manageNote(s,v.path) end}
        end
        rows[#rows+1]={L("Создать блокнот"),function()
            s:input(L("Название блокнота"),"",function(value)
                local created=Notebook.create(a,value)
                if created then Notebook.setActive(a,created) s:refresh() else s.owner:message(L("Не удалось создать блокнот."),2) end
            end)
        end,"plus",id="create"}
    end
    rows[#rows+1]={L("Настройки заметок"),function() A.config(s,6) end,"gear",id="settings"}
    s:groupSheet(c,f,L("Блокнот ИИ"),rows,{right=function(x,cy)
        c:circle("options","more",x,cy,function() manageNote(s) end)
    end})
end
end
