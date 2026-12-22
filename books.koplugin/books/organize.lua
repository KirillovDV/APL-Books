-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local M=require("ui/uimanager")
local tr=require("gettext")
local floor,min=math.floor,math.min
return function(Layer)
local V=Layer.views

-- Both core editors build a private working list. Retain precisely that list
-- and its save closure. Neither callback runs when the sheet is dismissed.
function Layer:arrange(create,title)
    local before=M:getTopmostVisibleWidget()
    create()
    local w=M:getTopmostVisibleWidget()
    if not w or w==before or not w.item_table or not w.sortItems or not w.callback then return end
    M:close(w,"ui")
    self:push("arrange",{items=w.item_table,title=title,apply=function() w:callback() end})
end
function Layer:arrangeDictionaries()
    self:arrange(function() self.ui.dictionary:showDictionariesMenu(function() self:refresh() end) end,L("Словари"))
end
function Layer:editorFor(item,parent)
    if item.text==tr("Arrange items in status bar") and item.callback then
        return function() self:arrange(item.callback,L("Порядок элементов")) end
    end
    if item.text_func and item.callback and item.enabled_func and self.ui.dictionary then
        local settings=self:find("dictionary_settings")
        if settings and settings.sub_item_table and settings.sub_item_table[1]==item then
            return function() self:arrangeDictionaries() end
        end
    end
    if item.text and type(item.text)=="string" and item.text:match("^%d+%-.+") and item.checked_func
        and item.hold_callback and item.callback and self:f().patches then
        return self:go("patchDetails",{item=item,phase=self:f().title})
    end
end
V.arrange=function(s,c,f)
    local items=f.items
    local function sortOptions()
        local rows={}
        for i,setting in ipairs({{L("От А до Я"),"strcoll"},{L("От Я до А"),"strcoll",true},
                {L("С учётом чисел, по возрастанию"),"natural"},{L("С учётом чисел, по убыванию"),"natural",true}}) do
            rows[i]={setting[1],function()
                local FileChooser=require("ui/widget/filechooser")
                local compare=FileChooser:getSortingFunction(FileChooser.collates[setting[2]],setting[3])
                table.sort(items,compare)
                f.page=1 s:back()
            end,"sort",id="order:"..i}
        end
        s:push("rows",{rows=rows,title=L("Сортировка"),opts={y=c.h-395,floating=true}})
    end
    local y=s:sheet(c,f,f.title,{right=function(x,cy) c:circle("sortList","sort",x,cy,sortOptions) end})
    local count=math.max(1,floor((c.h-y-140)/65))
    local a,b=s:range(f,#items,count)
    for i=a,b do
        local item=items[i]
        local top=y+65*(i-a)
        local cy=top+31
        c:rect(22,top,c.w-44,62,c.block,21)
        local width=c.w-214
        if item.checked_func then
            c:switch(39,cy,item:checked_func(),false)
            c:hit("enable:"..i,25,top,75,62,function() item:callback() s:refresh() end)
            width=width-61
        else
            c:center(i,51,cy,41,17,nil,c.low)
        end
        local x=item.checked_func and 110 or 79
        c:text(item.text,x,cy,width,18,nil,item.dim and c.low or c.fg)
        c:hit("name:"..i,x,top,width,62,function() s:detail(f.title,item.text) end)
        local function move(by)
            local target=math.min(#items,math.max(1,i+by))
            table.insert(items,target,table.remove(items,i))
            f.page=math.ceil(target/count)
            s:refresh()
        end
        if i>1 then
            c:circle("up:"..i,"up",c.w-109,cy,function() move(-1) end,
                {d=46,size=20,hold=function() move(1-i) end})
        end
        if i<#items then
            c:circle("down:"..i,"down",c.w-53,cy,function() move(1) end,
                {d=46,size=20,hold=function() move(#items-i) end})
        end
    end
    s:pager(c,f,22,c.h-112,c.w-44)
    c:pill("save",L("Сохранить"),24,c.h-81,c.w-48,54,function() f.apply() s:back() end,{primary=true})
end
V.patchDetails=function(s,c,f)
    local item=f.item
    local checked=item.checked_func()
    local filename=item.text:gsub(" ⚠$","")..".lua"
    local state=require("userpatch").execution_status[filename]
    local y=s:sheet(c,f,L("Пользовательский патч"),{floating=true,y=c.h-543})
    c:icon("terminal",c.w/2,y+36,42)
    c:center(filename,c.w/2,y+85,c.w-90,21,"bold")
    local function toggle()
        if checked~=item.checked_func() then return s:refresh() end
        s:confirm(checked and L("Отключить патч?") or L("Включить патч?"),L("Изменение вступит в силу после перезапуска."),
            checked and L("Отключить") or L("Включить"),function() item.callback() s:refresh() end)
    end
    s:rows(c,f,{
        {L("Включён"),toggle,nil,check=checked,id="toggle"},
        {L("Запуск"),nil,nil,f.phase},
        {L("В этом сеансе"),nil,nil,state==true and L("Выполнен") or state==false and L("Ошибка") or L("Нет сведений"),sep=true},
        {s.ui.texteditor and L("Открыть в редакторе") or L("Показать код"),item.hold_callback,"doc",id="editPatch"},
    },y+122,c.h-22,35)
end
end
