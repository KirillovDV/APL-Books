-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Custom headings are stored only in ReaderHandMade's sidecar. Always retain
-- existing precise XPointers when editing text without moving the heading.
local function active(h)
    return h:isHandmadeTocEnabled() and h:isHandmadeTocEditEnabled()
end
local function indexOf(h,entry)
    for i,value in ipairs(h.toc) do if entry==value then return i end end
end
return function(Layer)
local V=Layer.views
V.chapters=function(s,c,f)
    local h=s.ui.handmade
    local function edit(item)
        if not active(h) then return end
        s:push("tocedit",{item=item,title=item and item.title or "",number=item and item.page or s.ui:getCurrentPage()})
    end
    local y=s:sheet(c,f,L("Своё оглавление"),{right=function(x,cy)
        if active(h) then c:circle("add","plus",x,cy,function() edit() end) end
    end})
    local rows={
        {L("Показывать своё оглавление"),function() h:onToggleHandmadeToc() s:refresh() end,
            check=not not h:isHandmadeTocEnabled(),id="enableToc"},
        s:commandRow("handmade_settings",L("Параметры редактирования"),"gear"),
    }
    rows[2].sep=true
    for i,entry in ipairs(h.toc) do
        rows[#rows+1]={entry.title~="" and entry.title or L("Без названия"),function() edit(entry) end,
            "list",entry.page,id="heading:"..i,disabled=not active(h)}
    end
    if #h.toc==0 then
        c:empty("list",active(h) and L("Добавь первую главу") or L("Своих глав пока нет"),
            L("Исходное оглавление останется в книге."),y+237)
    end
    s:rows(c,f,rows,y)
end
V.tocedit=function(s,c,f)
    local h=s.ui.handmade
    local count=s.ui.document:getPageCount()
    local function finish()
        s.owner:emit("UpdateToc")
        s:back()
    end
    local function save()
        if not active(h) or f.number<1 or f.number>count or f.title=="" then
            s.owner:message(L("Укажи название главы и страницу от 1 до ")..count..".",3)
            return
        end
        local old=f.item and indexOf(h,f.item)
        if f.item and not old then return s:back() end
        if f.item and f.item.page==f.number then
            f.item.title=f.title
        else
            local at,found=h:_getItemIndex(h.toc,f.number)
            if found then
                return s.owner:message(L("На этой странице уже есть глава."),2)
            end
            local xp=s.ui.rolling and s.ui.document:getPageXPointer(f.number) or nil
            if old then
                table.remove(h.toc,old)
                if old<at then at=at-1 end
            end
            table.insert(h.toc,at,{title=f.title,page=f.number,xpointer=xp,depth=1})
        end
        finish()
    end
    local y=s:sheet(c,f,L("Редактор оглавления"))
    local rows={
        {L("Заголовок главы"),function()
            s:input(L("Заголовок главы"),f.title,function(value) f.title=value s:refresh() end)
        end,"edit",sub=f.title~="" and f.title or L("Введи название"),id="title"},
        {L("Страница"),function()
            s:input(L("Страница"),tostring(f.number),function(value) f.number=tonumber(value) s:refresh() end,
                {input_type="number",validate=function(value)
                    if not value:match("^%d+$") or tonumber(value)<1 or tonumber(value)>count then
                        return L("Введи число от 1 до ")..count.."."
                    end
                end})
        end,"pages",f.number,id="number",sep=true},
        s:commandRow("toc_items_with_dots",L("Точки до номера страницы")),
        s:commandRow("toc_items_show_chapter_length",L("Длина глав")),
    }
    if f.item then
        rows[#rows+1]={L("Удалить главу"),function()
            s:confirm(L("Удалить главу из оглавления?"),f.item.title,L("Удалить"),function()
                local old=indexOf(h,f.item)
                if old and active(h) then table.remove(h.toc,old) end
                finish()
            end)
        end,"trash",id="delete"}
    end
    s:rows(c,f,rows,y,c.h-105)
    c:pill("save",L("Сохранить главу"),23,c.h-84,c.w-46,55,save,{primary=true})
end
end
