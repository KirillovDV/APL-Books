-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Explicitly separate the general (Home) conversation from document chats.
-- A book pinned in Home shares exactly the two displayed fields.
return function(A)
local V=A.Layer.views
local Log=A.log

function A.bookInfo(s,c,r,y)
    local info=r.info
    c:rect(23,y,c.w-46,80,c.sheet,21)
    c:icon("book",57,y+40,27)
    c:text(info.title,91,y+27,c.w-202,20,"bold")
    c:text(info.author~="" and info.author or L("Только название"),91,y+55,c.w-202,17,nil,c.low)
    c:hit("bookInfo",23,y,c.w-122,80,function()
        s:push("aiContext",{chat=r})
    end)
    c:circle("unpin","close",c.w-61,y+40,function()
        r.info=nil Log.update(s.owner,r) s:refresh()
    end,{d=40,size=19})
    return y+100
end
V.aiBooks=function(s,c,f)
    local r=f.chat
    local data=s.owner:catalog()
    local y=s:sheet(c,f,L("Контекст из библиотеки"))
    c:paragraph(L("С вопросами в этом чате будут отправляться только название и автор выбранной книги."),
        33,y+31,c.w-66,18,nil,c.low,"left",3)
    local rows={}
    for i,b in ipairs(data.books) do
        rows[#rows+1]={b.title,function()
            data:hydrate(b)
            r.info={title=b.title,author=b.author or ""}
            Log.update(s.owner,r)
            s:back()
            if s:f().name=="aiContext" then s:back() end
            if s:f().name=="aiPlus" then s:back() end
        end,"book",id="book:"..i,sub=b.author~="" and b.author or b.ext,
            radio=true,check=not not (r.info and r.info.title==b.title and r.info.author==b.author)}
    end
    if #rows==0 then c:empty("book",L("Пока нет книг"),L("Добавь книги в библиотеку."),y+236) end
    s:rows(c,f,rows,y+84)
end

local function title(r)
    return r.label or r.turns[1] and r.turns[1].text or r.draft or L("Новый диалог")
end
local function forget(s,r)
    if not Log.forget(s.owner,r) then return end
    -- Never reveal deleted messages by going back from History, even if
    -- it was opened through the settings over a current conversation.
    for _,f in ipairs(s.stack) do
        if f.chat and f.chat.deleted then
            f.chat=Log.current(s.owner) or Log.new(s.owner)
            f.leave,f.layout,f.key,f.last=nil,nil,nil,true
        end
    end
    s:refresh()
end

function A.reset(s,r)
    s:confirm(L("Сбросить чат?"),L("Переписка и контекст будут удалены."),L("Сбросить"),function()
        if not Log.forget(s.owner,r) then return end
        local fresh=Log.new(s.owner)
        fresh.web=false
        A.openChat(s,fresh,true)
    end)
end
V.aiHistory=function(s,c,f)
    local items=Log.list(s.owner)
    local current=Log.current(s.owner)
    local y=s:sheet(c,f,s.owner.document and L("Диалоги по книге") or L("Общие диалоги"),{right=function(x,cy)
        c:circle("newChat","edit",x,cy,function() if A.ready(s) then A.openChat(s,nil,true) end end)
    end})
    local store=s.owner:get("aiHistory",false)
    local rows={{L("Сохранять на устройстве"),function()
        local function change() Log.persist(s.owner,not store) s:refresh() end
        if store then s:confirm(L("Отключить запись?"),L("Файл всех диалогов будет удалён."),L("Отключить"),change)
        else s:confirm(L("Сохранять диалоги?"),L("Локальный файл без шифрования."),L("Включить"),change) end
    end,"clock",sub=store and L("До 20 чатов • черновики в памяти") or L("Только до выхода из KOReader"),
        id="persist",check=store,sep=true}}
    for i,r in ipairs(items) do
        local function remove()
            s:confirm(L("Удалить диалог?"),L("Записи в блокноте сохранятся."),L("Удалить"),function() forget(s,r) end)
        end
        local last=r.turns[#r.turns]
        local draft=r.draft and r.draft:find("%S")
        local desc=os.date("%d.%m · %H:%M",r.when).."   "..(draft and L("Черновик") or last and last.model or L("Черновик"))
        if r==current then desc=L("Открыт  ·  ")..desc end
        rows[#rows+1]={title(r),function(x)
            if x and x>=c.w-90 then remove() return end
            A.openChat(s,r,true)
        end,r==current and "check" or "conversation",id="chat:"..i,sub=desc,
            arrow=false,hold=remove,reserve_right=48,draw=function(left,_,cy,_)
                c:icon("trash",c.w-54,cy,20)
                return left
            end}
    end
    if #items==0 then
        c:empty("chats",L("Пока нет диалогов"),L("Создай первый чат кнопкой с карандашом."),y+265)
    end
    s:rows(c,f,rows,y,c.h-88)
    if #items>0 then
        c:pill("clear",L("Очистить историю"),22,c.h-72,c.w-44,54,function()
            s:confirm(L("Очистить историю?"),s.owner.document and L("Только диалоги этой книги.") or L("Только общие диалоги."),L("Очистить"),function() forget(s) end)
        end)
    end
end
function A.rename(s,r)
    s:input(L("Название диалога"),title(r),function(value)
        r.label=value~="" and value or nil
        Log.update(s.owner,r)
        s:back()
    end,{empty=true})
end
end
