-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Assistant validates the JSON and builds the Anki TSV. Preview and editing
-- are regular Books sheets, with reversible edits until the user saves.
local Flashcards=require("feature/flashcards")
local M=require("ui/uimanager")
local function export(s,f)
    local path,err,warning=Flashcards.exportToAnkiDroid(s.ui.assistant,f.cards)
    if not path then
        return s:detail(L("Не удалось сохранить"),err or L("Проверь папку для заметок."))
    end
    local text=L("Файл сохранён на устройстве.\n\n")..path..
        L("\n\nВ AnkiDroid выбери тип Basic и разделитель «табуляция». Первое поле — вопрос, второе — ответ. В файле нет заголовка.")
    if warning then text=warning.."\n\n"..text end
    s:detail(L("Карточки сохранены"),text)
end
return function(A)
local V=A.Layer.views
local original=Flashcards.showPreview
function Flashcards.showPreview(a,response)
    local p=a and a.books_owner
    if not p or not p.ai or p.dead or p.detached then return original(a,response) end
    local cards,err=Flashcards.parseResponse(response)
    if not cards then return nil,err end
    local s=p.layer
    local parent=s and s:f()
    local r=parent and parent.name=="aiChat" and parent.chat
    local last=r and r.turns[#r.turns]
    if last and last.raw==response then last.cards=cards end
    if s and M:getTopmostVisibleWidget()~=s then
        M:show(A.window(p,"aiCards",{cards=cards}),"ui")
    else A.show(p,"aiCards",{cards=cards}) end
    return true
end
V.aiCards=function(s,c,f)
    local y=s:sheet(c,f,L("Карточки"))
    if #f.cards==0 then
        c:empty("cards",L("Карточек нет"),L("Для создания выбери отрывок текста."),y+180)
        return
    end
    local rows={}
    for i,v in ipairs(f.cards) do
        rows[#rows+1]={v.question,s:go("aiCard",{cards=f.cards,index=i,question=v.question,answer=v.answer}),
            "cards",id="card:"..i,sub=v.answer,h=94}
    end
    s:rows(c,f,rows,y,c.h-89)
    c:pill("export",L("Экспорт для AnkiDroid"),23,c.h-72,c.w-46,56,function() export(s,f) end,
        {primary=true,icon="share"})
end
V.aiCard=function(s,c,f)
    local y=s:sheet(c,f,L("Карточка ")..f.index,{right=function(x,cy)
        c:circle("save","check",x,cy,function()
            f.cards[f.index]={question=f.question,answer=f.answer}
            s:back()
        end,{primary=true})
    end})
    local function edit(key,label)
        s:input(label,f[key],function(value) f[key]=value s:refresh() end,{multiline=true})
    end
    local h=math.min(224,(c.h-y-115)/2)
    for i,key in ipairs({"question","answer"}) do
        local top=y+(i-1)*(h+16)
        local label=i==1 and L("Вопрос") or L("Ответ")
        c:rect(22,top,c.w-44,h,c.block,24)
        c:text(label,46,top+32,c.w-146,17,"bold",c.low)
        c:icon("edit",c.w-59,top+32,21)
        c:paragraph(f[key],46,top+h/2+23,c.w-92,20,nil,c.fg,nil,math.floor((h-61)/25))
        c:hit(key,22,top,c.w-44,h,function() edit(key,label) end,function() s:detail(label,f[key]) end)
    end
    c:pill("remove",L("Удалить карточку"),22,c.h-73,c.w-44,56,function()
        s:confirm(L("Удалить карточку?"),L("Изменится только этот набор."),L("Удалить"),function()
            table.remove(f.cards,f.index) s:back()
        end)
    end,{icon="trash"})
end
end
