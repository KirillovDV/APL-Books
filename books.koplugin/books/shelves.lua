-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local M=require("ui/uimanager")
local Device=require("device")
local Collections=require("readcollection")
local DocSettings=require("docsettings")
local FMUtil=require("apps/filemanager/filemanagerutil")
local lfs=require("libs/libkoreader-lfs")
local util=require("util")

local function namedCollections()
    local list={}
    for name in pairs(Collections.coll) do
        if name~="favorites" then list[#list+1]=name end
    end
    table.sort(list,function(a,b)
        local x,y=Collections.coll_settings[a].order or 0,Collections.coll_settings[b].order or 0
        return x<y or x==y and a<b
    end)
    return list
end
local function inCollection(file,name)
    return Collections.coll[name] and Collections.coll[name][file]~=nil
end
local function toggleMember(s,b,name)
    if not Collections.coll[name] then return end
    if inCollection(b.file,name) then Collections:removeItem(b.file,name)
    elseif lfs.attributes(b.file,"mode")=="file" then
        Collections:addItem(b.file,name)
        Collections:write({[name]=true})
    else s.owner:message(L("Файл больше не доступен.")) end
    s:refresh()
end
local function changeName(s,old,b)
    s:input(old and L("Изменить название") or L("Новая коллекция"),old,function(name)
        if old then Collections:renameCollection(old,name)
        else
            Collections:addCollection(name)
            if b and lfs.attributes(b.file,"mode")=="file" then Collections:addItem(b.file,name) end
        end
        Collections:write()
        s:refresh()
    end,{hint=L("Название коллекции"),validate=function(name)
        if name=="favorites" or Collections.coll[name] then return L("Такая коллекция уже есть.") end
        if name:find("[%c]") then return L("В названии есть недопустимый символ.") end
    end})
end
local function stages(s,b,change)
    local doc=s.owner.document and s.ui.document.file==b.file and s.ui.doc_settings or DocSettings:open(b.file)
    local summary=doc:readSetting("summary") or {}
    if change then
        if lfs.attributes(b.file,"mode")~="file" then return summary end
        for k,v in pairs(change) do summary[k]=v end
        FMUtil.saveSummary(doc,summary)
        s.owner:catalog():reset(b.file)
        s:refresh()
    end
    return summary
end
return function(Layer)
local V=Layer.views

function Layer:confirm(title,text,action,fn)
    self:push("confirm",{title=title,text=text,action=action,fn=fn})
end
V.confirm=function(s,c,f)
    s:shade(c,.60)
    local x,y=c.w/2-220,c.h/2-121
    c:rect(x,y,440,242,c.sheet,33)
    c:center(f.title,c.w/2,y+49,395,22,"bold")
    c:center(f.text,c.w/2,y+100,398,17,nil,c.low)
    c:pill("cancel",L("Отмена"),x+22,y+161,184,54,function() s:back() end)
    c:pill("confirm",f.action,x+220,y+161,198,54,function()
        s:back() f.fn()
    end,{primary=true})
end

V.collections=function(s,c,f)
    local data=s.owner:catalog()
    local y=s:sheet(c,f,L("Коллекции"),{no_back=true,serif=true,size=25,right_width=196,right=function(x,cy)
        c:circle("back","close",x,cy,function() s:back() end)
        c:pill("edit",f.editing and L("Готово") or L("Править"),x-145,cy-25,108,50,function() f.editing=not f.editing s:refresh() end)
    end})
    local rows={}
    local function add(title,id,icon,sep)
        local count=#data:collection(id)
        local open=s:go("collection",{title=title,id=id})
        rows[#rows+1]={title,open,icon,count,sep=sep,id="shelf:"..title}
    end
    add(L("Хочу прочитать"),"unread","want")
    add(L("Прочитано"),"read","circlecheck")
    add(L("Книги"),"books","book")
    add("PDF","pdf","doc")
    add(L("Избранное"),{name="favorites"},"heart")
    add(L("Загружено"),"all","cloud",true)
    for _,name in ipairs(namedCollections()) do
        local function edit() s:push("editCollection",{title=name}) end
        add(name,{name=name},f.editing and "edit" or "sort")
        rows[#rows].hold=edit
        if f.editing then rows[#rows][2]=edit end
    end
    rows[#rows+1]={L("Новая коллекция…"),function() changeName(s) end,"plus",arrow=false,id="newCollection"}
    if not s.owner.document then
        rows[#rows+1]={L("Управление коллекциями"),function() s.ui.collections:onShowCollList() end,"tools",id="nativeCollections"}
    end
    s:rows(c,f,rows,y+8)
end
V.editCollection=function(s,c,f)
    local name=f.title
    s:groupSheet(c,f,name,{
        {L("Переименовать"),function() s:back() changeName(s,name) end,"edit"},
        {L("Добавить или убрать книги"),s:go("members",{id={name=name},title=name}),"book"},
        {L("Удалить коллекцию"),function()
            s:confirm(L("Удалить коллекцию?"),L("Книги останутся в библиотеке."),L("Удалить"),function()
                Collections:removeCollection(name) Collections:write() s:back()
            end)
        end,"trash",id="deleteCollection"},
    },{floating=true,y=c.h-315})
end
V.collection=function(s,c,f)
    local data=s.owner:catalog()
    local books=data:collection(f.id)
    local y=s:sheet(c,f,f.title,{serif=true,size=24,right=function(x,cy)
        if type(f.id)=="table" then
            c:circle("members","plus",x,cy,s:go("members",{id=f.id,title=f.title}))
        elseif f.id=="history" and not s.owner.document then
            c:circle("fullHistory","more",x,cy,function() s.ui.history:onShowHist() end)
        end
    end})
    if #books==0 then
        c:empty("book",L("Пока нет книг"),f.id=="history" and L("Открой книгу, чтобы она появилась здесь.") or L("Добавь книгу из библиотеки."))
        return
    end
    s:bookList(c,f,books,y,c.h-12,{sheet=true})
end
V.members=function(s,c,f)
    local y=s:sheet(c,f,L("Добавить книги"),{right=function(x,cy)
        c:circle("done","check",x,cy,function() s:back() end,{primary=true})
    end})
    s:bookList(c,f,s.owner:catalog().books,y,c.h-12,{sheet=true,
        open=function(b) toggleMember(s,b,f.id.name) end,
        check=function(b) return inCollection(b.file,f.id.name) end})
end
V.chooseCollection=function(s,c,f)
    local b=f.book
    local rows={}
    local function add(name,label)
        rows[#rows+1]={label or name,function() toggleMember(s,b,name) end,"folder",
            check=inCollection(b.file,name),radio=true,id="add:"..name}
    end
    add("favorites",L("Избранное"))
    for _,name in ipairs(namedCollections()) do add(name) end
    rows[#rows+1]={L("Новая коллекция…"),function() changeName(s,nil,b) end,"plus",arrow=false,id="newCollection"}
    s:groupSheet(c,f,L("Добавить в коллекцию"),rows,{right=function(x,cy)
        c:circle("done","check",x,cy,function() s:back() end,{primary=true})
    end})
end
V.details=function(s,c,f)
    local data=s.owner:catalog()
    local b=data:hydrate(f.book)
    local y=s:sheet(c,f,"",{no_back=true,right=function(x,cy) c:circle("back","close",x,cy,function() s:back() end) end})
    local fav=inCollection(b.file,"favorites")
    local function picture() s:viewCover(b) end
    data:cover(c,b,23,y,104)
    c:hit("cover",23,y,104,156,picture)
    c:text(b.title,141,y+21,c.w-181,23,"bold")
    c:text(b.author,141,y+54,c.w-181,19)
    c:text(b.ext.." · "..data:label(b),141,y+80,c.w-181,16,nil,c.low)
    c:pill("open",L("Читать"),141,y+101,134,48,s:bookOpen(b),{primary=true})
    if s.owner.ai and not s.owner.document then
        c:pill("aiFile","AI Assistant",290,y+101,207,48,s:go("aiFile",{book=b}),{icon="sparkles"})
    end
    local function fileDialog() s:close() s:stockFile(b) end
    local rows={
        {fav and L("Убрать из избранного") or L("В избранное"),function() toggleMember(s,b,"favorites") end,"heart",fill=fav,arrow=false,id="favorite"},
        {L("Добавить в коллекцию"),s:go("chooseCollection",{book=b}),"plus",id="toCollection"},
        {b.done and L("Снова читаю") or L("Отметить прочитанной"),function()
            stages(s,b,{status=b.done and "reading" or "complete"})
        end,"circlecheck",arrow=false,id="finish"},
        {L("Сведения о книге"),s:go("info",{book=b}),"info",id="info"},
        {L("Впечатления"),s:go("review",{book=b}),"star",id="review"},
        {L("Поделиться"),s:go("share",{book=b}),"share",sep=true,id="share"},
    }
    if not s.owner.document then
        rows[#rows+1]={L("Открыть в…"),function() s.ui:showOpenWithDialog(b.file) end,nil,L("По умолчанию"),id="openWith"}
        local archive=s.ui.archiveviewer
        if archive and archive.isFileTypeSupported and archive:isFileTypeSupported(b.file) then
            rows[#rows+1]={L("Содержимое архива"),function() s:openArchive(b) end,"folder",id="archive"}
        end
        rows[#rows+1]={L("Переименовать"),function() s:renameBook(b) end,"edit",id="rename"}
        for _,mode in ipairs({"copy","move"}) do
            rows[#rows+1]={mode=="move" and L("Переместить") or L("Копировать"),function()
                s:push("folderPicker",{mode=mode,book=b,path=b.file:match("^(.+)/[^/]+$") or "/"})
            end,mode=="move" and "folder" or "pages",id=mode}
        end
        rows[#rows+1]={L("Удалить с устройства"),function()
            s.ui:showDeleteFileDialog(b.file,function()
                data:start() s:root("library")
            end)
        end,"trash",id="delete"}
        rows[#rows+1]={L("Все действия с файлом"),fileDialog,"more",id="fileDialog"}
    end
    s:rows(c,f,rows,y+178)
end
V.info=function(s,c,f)
    f.book=f.book or s:currentBook()
    local data=s.owner:catalog()
    local b=data:hydrate(f.book)
    local y=s:sheet(c,f,L("Сведения о книге"))
    local w=c.h<790 and 77 or 137
    data:cover(c,b,(c.w-w)/2,y,w)
    c:hit("cover",(c.w-w)/2,y,w,w*1.5,function() s:viewCover(b) end)
    local base=y+w*1.5
    c:center(b.title,c.w/2,base+31,c.w-54,25,"display")
    c:center(b.author,c.w/2,base+67,c.w-54,18,nil,c.low)
    local function native() s.ui.bookinfo:show(b.file) end
    s:rows(c,f,{
        {L("Формат"),nil,nil,b.ext},{L("Язык"),nil,nil,b.lang or "—"},
        {L("Страниц"),nil,nil,b.pages or "—"},{L("Прочитано"),nil,nil,data:label(b),sep=true},
        {L("Папка"),function() s.owner:message(b.file) end,"folder",b.file:match("(.+)/[^/]+$")},
        {L("Метаданные и обложка"),s:editMetadata(b),"edit",id="metadata",hold=native},
        {L("Подробные сведения"),native,"more",id="fullInfo"},
    },base+100)
end
V.review=function(s,c,f)
    f.book=f.book or s:currentBook()
    local b=f.book
    if not f.draft then
        local summary=stages(s,b)
        f.draft={rating=summary.rating or 0,note=summary.note or "",status=summary.status or "reading"}
    end
    local d=f.draft
    local y=s:sheet(c,f,L("Впечатления"))
    c:center(b.title,c.w/2,y+29,c.w-68,24,"display")
    for i=1,5 do
        local x=c.w/2+68*(i-3)
        c:icon("star",x,y+106,39,false,i<=d.rating)
        c:hit("star:"..i,x-29,y+76,58,60,function() d.rating=(d.rating==i and 0 or i) s:refresh() end)
    end
    local w=(c.w-72)/3
    for i,v in ipairs({{"reading",L("Читаю")},{"abandoned",L("Отложено")},{"complete",L("Прочитано")}}) do
        c:pill(v[1],v[2],24+(i-1)*(w+12),y+168,w,50,function() d.status=v[1] s:refresh() end,{primary=d.status==v[1]})
    end
    local function edit() s:input(L("Впечатления"),d.note,function(t) d.note=t s:refresh() end,{empty=true,multiline=true}) end
    c:rect(24,y+245,c.w-48,92,c.block,22)
    c:text(d.note~="" and d.note or L("Написать отзыв…"),45,y+290,c.w-133,18,nil,c.low)
    c:icon("edit",c.w-63,y+290,24)
    c:hit("note",24,y+245,c.w-48,92,edit)
    c:pill("save",L("Сохранить"),24,y+365,c.w-48,54,function() stages(s,b,d) s:back() end,{primary=true})
end
V.share=function(s,c,f)
    local b=f.book
    local rows={
        s:commandRow("exporter",L("Экспорт заметок"),"doc"),
        {L("QR-код книги"),function() s:shareQR(b) end,"qr",id="bookQR",
            hold=Device:hasClipboard() and function() s:shareQR() end},
        s:commandRow("cloud_storage",L("Облачные хранилища"),"cloud"),
    }
    if Device:hasClipboard() then
        rows[#rows+1]={L("Скопировать название"),function()
            Device.input.setClipboardText(b.title) s.owner:message(L("Название скопировано."),2)
        end,"pages",id="copyTitle"}
    end
    local y=s:sheet(c,f,L("Поделиться"),{floating=true,y=c.h-482})
    s.owner:catalog():cover(c,b,42,y,62)
    c:text(b.title,128,y+32,c.w-177,22,"bold")
    c:text(b.author,128,y+66,c.w-177,18,nil,c.low)
    s:rows(c,f,rows,y+115,c.h-32,36)
end
V.multiselect=function(s,c,f)
    local data=s.owner:catalog()
    local count=util.tableSize(f.selected)
    local y=s:sheet(c,f,L("Выбрать книги"),{right=function(x,cy)
        c:circle("done","check",x,cy,function() s:back() end,{primary=true})
    end})
    c:text(count==#data.books and L("Снять выделение") or L("Выбрать все"),30,y+20,240,18,"bold")
    c:hit("all",30,y-6,c.w/2-124,52,function()
        f.selected={}
        if count<#data.books then for _,b in ipairs(data.books) do f.selected[b.file]=true end end
        s:refresh()
    end)
    c:text(L("Выбрано ")..count,c.w-242,y+20,210,18,nil,c.low,"right")
    local bottom=c.h-124
    s:grid(c,f,data.books,y+60,bottom)
    local function run() s:batchMenu(f.selected) end
    c:pill("batch",L("Действия с файлами"),26,c.h-79,c.w*.54-36,54,count>0 and run or nil,{primary=true})
    c:pill("selectCollection",L("В коллекцию"),c.w*.54,c.h-79,c.w*.46-26,54,count>0 and function()
        local rows={}
        local function add(name,title)
            rows[#rows+1]={title or name,function()
                Collections:addItemsMultiple(f.selected,{[name]=true})
                Collections:write({[name]=true}) s:back() s:back()
            end,"folder"}
        end
        add("favorites",L("Избранное"))
        for _,name in ipairs(namedCollections()) do add(name) end
        s:push("rows",{title=L("В коллекцию"),rows=rows})
    end or nil)
end
V.rows=function(s,c,f) s:groupSheet(c,f,f.title,f.rows,f.opts) end
end
