-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local M=require("ui/uimanager")
local InputDialog=require("ui/widget/inputdialog")
local Collections=require("readcollection")
local Catalog=require("books/catalog")
local lfs=require("libs/libkoreader-lfs")
local util=require("util")
local Sorts={{"recent",L("Недавние")},{"title",L("Название")},{"author",L("Автор")},
    {"progress",L("Прогресс")},{"date",L("Дата изменения")},{"size",L("Размер")}}

return function(Layer)
local V=Layer.views

function Layer:go(name,data)
    return function() self:push(name,data) end
end
function Layer:input(title,initial,apply,opts)
    opts=opts or {}
    local dialog
    local function confirm()
        local str=dialog:getInputText()
        if not opts.password then str=util.trim(str) end
        if str=="" and not opts.empty then self.owner:message(L("Поле не должно быть пустым."),2) return end
        if opts.validate then
            local err=opts.validate(str)
            if err then self.owner:message(err,2) return end
        end
        M:close(dialog)
        self.owner:protect(function() apply(str) end)
    end
    local Form=self.owner:get("style",true) and require("books/form") or InputDialog
    dialog=Form:new{
        books_owner=self.owner,books_confirm=confirm,
        text_type=opts.password and "password" or nil,
        title=title,input=initial or "",input_hint=opts.hint,input_type=opts.input_type,
        allow_newline=opts.multiline,enter_callback=not opts.multiline and confirm or nil,
        buttons={{
            {text=L("Отмена"),callback=function() M:close(dialog) end},
            {text=opts.ok or L("Готово"),is_enter_default=true,callback=confirm},
        }},
    }
    M:show(dialog)
    dialog:onShowKeyboard()
end
function Layer:wikiLookup()
    self:input(L("Поиск в Википедии"),"",function(query)
        self.ui.wikipedia:onLookupWikipedia(query,true)
    end,{ok=L("Найти")})
end
function Layer:bookOpen(b)
    return function() self.owner:read(b.file) end
end
function Layer:bookDetails(b)
    return self:go("details",{book=b})
end
local function selectBook(s,f,b)
    if not f.selected then return s:bookOpen(b),s:bookDetails(b) end
    local function toggle()
        f.selected[b.file]=not f.selected[b.file] or nil
        s:refresh()
    end
    return toggle,toggle
end
function Layer:grid(c,f,books,y,limit,oneRow)
    local data=self.owner:catalog()
    local cols=math.max(4,math.floor((c.w-42)/145))
    local w=math.floor((c.w-60-(cols-1)*18)/cols)
    local h=w*1.5
    local step=h+54
    local rows=math.max(1,math.floor((limit-y+10)/step))
    local a,b=1,math.min(cols,#books)
    if not oneRow then a,b=self:range(f,#books,rows*cols) end
    for i=a,b do
        local book=books[i]
        local x=30+((i-a)%cols)*(w+18)
        local top=y+math.floor((i-a)/cols)*step
        local open,more=selectBook(self,f,book)
        data:cover(c,book,x,top,w)
        c:hit("book:"..i,x,top,w,h,open,more)
        c:text(data:label(book),x,top+h+21,w-33,15,"body",c.low)
        if f.selected then
            local on=f.selected[book.file]
            c:circle("details:"..i,on and "check" or "plus",x+w-18,top+h+20,more,{d=35,size=21,primary=on})
        else
            c:icon("more",x+w-15,top+h+21,22)
            c:hit("details:"..i,x+w-46,top+h,52,44,more)
        end
    end
    if not oneRow and f.pages>1 then
        self:pager(c,f,c.w/2-96,y-(f.selected and 40 or 38),192)
    end
    return step
end
function Layer:bookList(c,f,books,y,bottom,opts)
    local data=self.owner:catalog()
    opts=opts or {}
    local x=opts.x or 24
    local width=c.w-x*2
    local step=opts.h or 116
    local per=math.floor((bottom-y)/step)
    if #books>per then per=math.max(1,math.floor((bottom-y-45)/step)) end
    local a,b=self:range(f,#books,per)
    if a>b then return end
    c:rect(x,y,width,(b-a+1)*step,opts.sheet and c.block or c.sheet,23)
    for i=a,b do
        local book=books[i]
        local top=y+step*(i-a)
        local mid=top+step/2
        local open,more=selectBook(self,f,book)
        if opts.open then open=function() opts.open(book) end end
        if i>a then c:rule(x+17,top,width-17) end
        if book.dir then
            c:icon("folder",x+39,mid,31)
            c:text(book.filename,x+74,mid,width-131,21)
            open=function() self:changePath(f,book.file) end
            more=function() self:stockFile(book) end
        else
            local cw=math.floor((step-20)/1.5)
            data:cover(c,book,x+16,top+10,cw)
            local left=x+cw+34
            c:text(book.title,left,mid-24,width-cw-119,20,"bold")
            c:text(book.author,left,mid+2,width-cw-115,17,nil,c.low)
            c:text(book.ext.." · "..data:label(book),left,mid+26,width-cw-115,16,nil,c.low)
        end
        c:hit("book:"..i,x,top,width-69,step,open,more)
        if opts.check then
            c:circle("details:"..i,opts.check(book) and "check" or "plus",x+width-42,mid,open,{primary=opts.check(book)})
        else
            c:circle("details:"..i,"more",x+width-42,mid,more,{size=23})
        end
    end
    self:pager(c,f,x,bottom-21,width)
end
function Layer:today()
    local stat=self.ui.statistics
    if not stat or not stat.getTodayBookStats then return nil end
    local ok,duration,pages=pcall(stat.getTodayBookStats,stat)
    if ok then return math.floor(duration/60),pages end
end
local function avatar(s,c)
    local name=s.owner:get("initials")
    c:circle("account","person",c.w-55,72,s:go("account"),{text=name})
end

V.home=function(s,c,f)
    s:page(c,f,L("Главная"))
    local data=s.owner:catalog()
    avatar(s,c)
    c:circle("settings","gear",c.w-117,72,s:go("settings"))
    local ai=s.owner.ai
    local function open()
        if ai then return ai.resume(s) end
        s:push("aiUnavailable")
    end
    c:circle("ai",nil,c.w-179,72,open,{text="AI",size=20,hold=ai and s:go("aiHistory") or open})
    local book=data.history[1] or data.books[1]
    if not book then
        c:empty("book",data.busy and L("Ищем книги…") or L("Пока нет книг"),
            data.busy and "" or L("Выбери папку с книгами или открой каталог OPDS."))
        c:pill("chooseFolder",L("Выбрать папку"),c.w/2-207,c.h*.43+150,200,52,s:go("folderPicker"),{primary=true})
        c:pill("opds",L("Каталоги OPDS"),c.w/2+7,c.h*.43+150,200,52,function() s:catalogues() end)
        return
    end
    data:hydrate(book)
    local compact=c.h<790
    local hero_h=compact and 166 or 226
    local top=compact and 139 or 153
    local cw=(hero_h-34)/1.5
    c:text(book.opened and L("Продолжить чтение") or L("Начать чтение"),30,top-29,c.w-64,26,"display")
    c:rect(30,top,c.w-60,hero_h,c.sheet,23)
    data:cover(c,book,52,top+17,cw)
    local left=77+cw
    local width=c.w-left-52
    c:text(book.title,left,top+(compact and 29 or 41),width,29,"display")
    c:text(book.author,left,top+(compact and 55 or 75),width,19)
    local sub=data:label(book)
    local ok,minutes=pcall(s.minutesLeft,s,book)
    if ok and minutes then sub=sub..L(" · Осталось ")..minutes..L(" мин")
    elseif book.pages then sub=sub.." · "..book.pages..L(" стр.") end
    c:text(sub,left,top+(compact and 81 or 115),width,17,nil,c.low)
    c:bar(left,top+hero_h-(compact and 70 or 91),width,5,book.ratio)
    local open=s:bookOpen(book)
    c:hit("continue",30,top,c.w-60,hero_h,open,s:bookDetails(book))
    c:pill("read",L("Читать"),left,top+hero_h-(compact and 57 or 69),146,47,open,{primary=true,icon="book",size=18})
    local start_y=top+hero_h
    local shelf={}
    for _,b in ipairs(data.books) do if b.file~=book.file then shelf[#shelf+1]=b end if #shelf==6 then break end end
    local goal_y=c.h-159
    if #shelf>0 then
        local ty=start_y+(compact and 26 or 33)
        local tw=c:text(L("Недавние"),30,ty,c.w-84,26,"display")
        c:icon("next",40+tw,ty,18)
        c:hit("history",27,ty-23,228,46,s:go("collection",{id="history",title=L("Недавние")}))
        if goal_y-ty>254 then s:grid(c,f,shelf,ty+31,goal_y,true)
        else
            local w=math.min(87,math.floor((goal_y-ty-42)/1.5))
            if w>35 then
                for i,b in ipairs(shelf) do
                    local x=30+(i-1)*(w+25)
                    data:cover(c,b,x,ty+26,w)
                    c:hit("book:"..i,x,ty+26,w,w*1.5,s:bookOpen(b),s:bookDetails(b))
                end
            end
        end
    end
    c:rule(30,goal_y,c.w-60)
    local minutes=s:today()
    local goal=s.owner:get("goal",20)
    c:ring(49,goal_y+30,17,(minutes or 0)/goal)
    c:text(L("Цель на сегодня"),81,goal_y+30,c.w-332,19)
    c:text(minutes and (minutes..L(" из ")..goal..L(" мин")) or L("Статистика"),c.w-253,goal_y+30,198,17,nil,c.low,"right")
    c:icon("next",c.w-40,goal_y+30,17)
    c:hit("goal",30,goal_y,c.w-60,61,s:go("statistics"))
    f.navigate=function(delta) if delta>0 then s:root("library") end end
end

V.library=function(s,c,f)
    s:page(c,f,L("Библиотека"))
    c:circle("add","plus",c.w-117,72,s:go("import"))
    c:circle("options","more",c.w-55,72,s:go("libraryMenu"))
    local small=c.h<770
    local y=small and 132 or 146
    c:icon("folder",45,y,24)
    c:text(L("Коллекции"),74,y,189,20)
    c:icon("next",c.w-45,y,16)
    c:hit("collections",30,y-32,c.w-60,64,s:go("collections"))
    c:rule(30,y+(small and 28 or 40),c.w-60)
    local sy=y+(small and 59 or 78)
    local order=s.owner:get("sort","recent")
    local label=Sorts[1][2]
    for _,p in ipairs(Sorts) do if p[1]==order then label=p[2] end end
    local text_w=c:text(label,30,sy,248,19,"bold")
    c:icon("down",45+text_w,sy,17)
    c:hit("sort",27,sy-25,c.w/2-122,50,s:go("sort"))
    local list=s.owner:get("list",false)
    c:circle("layout",list and "grid" or "list",c.w-55,sy,function()
        s.owner:save("list",not list) f.page=1 s:refresh()
    end)
    c:text(L("Выбрать"),c.w-239,sy,146,19,"body",c.fg,"right")
    c:hit("select",c.w-220,sy-26,130,52,s:go("multiselect",{selected={}}))
    local data=s.owner:catalog()
    if #data.books==0 then
        c:empty("lib",data.busy and L("Ищем книги…") or L("В папке нет книг"),L("Выбери другую папку через «+»."))
        return
    end
    if order=="author" or order=="title" then data:indexMetadata() end
    local books=data:sort(order,nil,s.owner:get("reverse"))
    if list then s:bookList(c,f,books,sy+36,c.h-91)
    else s:grid(c,f,books,sy+38,c.h-89) end
end
V.sort=function(s,c,f)
    local rows={}
    for _,p in ipairs(Sorts) do
        rows[#rows+1]={p[2],function() s.owner:save("sort",p[1]) s:back() end,
            id="sort:"..p[1],check=s.owner:get("sort","recent")==p[1],radio=true}
    end
    rows[#rows].sep=true
    local rev=s.owner:get("reverse",false)
    rows[#rows+1]={L("В обратном порядке"),function() s.owner:save("reverse",not rev) s:refresh() end,"sort",check=rev}
    s:groupSheet(c,f,L("Сортировка"),rows,{floating=true,y=math.max(50,c.h-552)})
end
V.import=function(s,c,f)
    s:groupSheet(c,f,L("Добавить книги"),{
        {L("Выбрать папку библиотеки"),s:go("folderPicker"),"folder"},
        {L("Открыть файлы"),function() s:root("files") end,"doc",sep=true},
        {L("Обновить библиотеку"),function() s.owner:catalog():start() s:back() end,"sync"},
        s:commandRow("opds",L("Каталоги OPDS"),"globe"),
        s:commandRow("calibre","Calibre","lib"),
        s:commandRow("cloud_storage",L("Облачные хранилища"),"cloud"),
    },{floating=true,y=c.h-506})
end
V.libraryMenu=function(s,c,f)
    s:groupSheet(c,f,L("Библиотека"),{
        {L("Коллекции"),s:go("collections"),"folder"},
        {L("Недавние"),s:go("collection",{id="history",title=L("Недавние")}),"clock"},
        {L("Избранное"),s:go("collection",{id={name="favorites"},title=L("Избранное")}),"heart",sep=true},
        {L("Выбрать папку"),s:go("folderPicker"),"folder"},
        {L("Обновить библиотеку"),function() s.owner:catalog():start() s:back() end,"sync"},
        s:commandRow("filemanager_settings",L("Файловый менеджер"),"tools"),
        {L("Настройки"),s:go("settings"),"gear"},
    },{floating=true,y=c.h-571})
end
function Layer:stockFile(b)
    self.ui.file_chooser:showFileDialog{path=b.file,text=b.filename,attr=b.attr or lfs.attributes(b.file),
        is_file=not b.dir,is_go_up=false}
end
function Layer:changePath(f,path)
    if not self.owner:catalog():allowed(path) then return self.owner:message(L("Папка недоступна."),3) end
    f.path=path f.page=1 f.list=nil self:refresh()
end
local function parent(dir)
    return dir:match("^(.+)/[^/]+$") or "/"
end
V.files=function(s,c,f)
    s:page(c,f,L("Файлы"))
    local data=s.owner:catalog()
    f.path=f.path or s.ui.file_chooser.path or data.root
    if not data:allowed(f.path) then f.path=data.root f.list=nil end
    c:circle("fileSearch","search",c.w-117,72,function() s:command("file_search") end)
    c:circle("fileOptions","more",c.w-55,72,s:go("fileOptions",{path=f.path}))
    c:icon("folder",43,136,22)
    local name=f.path=="/mnt/us" and "Kindle" or f.path
    local w=c:text(name,65,136,c.w-188,19)
    c:icon("down",79+w,136,16)
    c:hit("choosePath",25,108,c.w-141,51,s:go("folderPicker",{target=f,path=f.path}))
    if data:canGoUp(f.path) then
        c:circle("parent","up",c.w-55,136,function() s:changePath(f,parent(f.path)) end,{d=46,size=19})
    end
    f.list=f.list or data:folder(f.path)
    if not f.list or #f.list==0 then c:empty("folder",f.list and L("Папка пуста") or L("Папка недоступна"),L("Вернись на уровень выше.")) return end
    s:bookList(c,f,f.list,170,c.h-93,{h=104})
end
V.folderPicker=function(s,c,f)
    local data=s.owner:catalog()
    f.path=f.path or data.root
    local action=f.mode=="copy" and L("Копировать") or f.mode=="move" and L("Переместить")
    local y=s:sheet(c,f,f.title or action and (action..L(" в папку")) or L("Выбери папку"),{right=function(x,cy)
        c:circle("newFolder","plus",x,cy,function() s:newFolder(f) end)
    end})
    c:text(f.path,32,y+23,c.w-64,17,nil,c.low)
    local rows={}
    if data:canGoUp(f.path) then
        rows[1]={L("На уровень выше"),function() s:changePath(f,parent(f.path)) end,"up",sep=true}
    end
    f.list=f.list or data:folder(f.path,true)
    for _,b in ipairs(f.list or {}) do
        if b.dir then rows[#rows+1]={b.filename,function() s:changePath(f,b.file) end,"folder"} end
    end
    s:rows(c,f,rows,y+55,c.h-105)
    c:pill("useFolder",action and (action..L(" сюда")) or f.target and L("Открыть папку") or L("Выбрать эту папку"), 30,c.h-79,c.w-60,54,
        f.list and function()
            if not s.owner:catalog():allowed(f.path) then return s.owner:message(L("Папка недоступна."),3) end
            if f.choose then f.choose(f.path) return s:back() end
            if f.mode then return s:placeBook(f) end
            if f.target then s:changePath(f.target,f.path)
            else
                s.owner:save("folder",f.path)
                data:close() s.owner.data=nil s.owner:catalog()
            end
            s:back()
        end,{primary=true})
end
V.fileOptions=function(s,c,f)
    s:groupSheet(c,f,L("Файлы"),{
        {L("Новая папка"),function() s:newFolder(f) end,"plus",id="newFolder"},
        {L("Папка библиотеки"),function() s:root("files",{path=s.owner:catalog().root}) end,"lib"},
        {L("Обновить"),function() s.owner:catalog():start() s:root("files",{path=f.path}) end,"sync"},
        {L("Операции с файлами"),function()
            s:close()
            s.ui.file_chooser:changeToPath(f.path)
            s.ui:onShowPlusMenu()
        end,"folder",sep=true},
        s:commandRow("filemanager_settings",L("Параметры списка"),"tools"),
        {L("Открыть в KOReader"),function() s:close() s.ui.file_chooser:changeToPath(f.path) end,"book"},
    },{floating=true,y=c.h-516})
end
V.lookup=function(s,c,f)
    s:page(c,f,L("Поиск"))
    c:circle("searchOptions","gear",c.w-55,72,function() s:command("search") end)
    local query=f.query or ""
    local function edit()
        s:input(L("Поиск в библиотеке"),query,function(value) f.query=value f.page=1 s:refresh() end,
            {hint=L("Книги, авторы и коллекции"),empty=true,ok=L("Найти")})
    end
    c:rect(30,115,c.w-60,54,c.control,27)
    c:icon("search",56,142,23)
    c:text(query=="" and L("Книги, авторы и коллекции") or query,80,142,c.w-175,19,nil,query=="" and c.low or c.fg)
    c:hit("search",30,115,c.w-60,54,edit)
    if query~="" then
        c:circle("clear","close",c.w-57,142,function() f.query="" f.page=1 s:refresh() end,{d=44,size=19})
        local rows={}
        local q=Catalog.norm(query)
        for name in pairs(Collections.coll) do
            if Catalog.norm(name):find(q,1,true) then rows[#rows+1]={name,s:go("collection",{id={name=name},title=name}),"folder"} end
        end
        local data=s.owner:catalog()
        local index=data:indexMetadata()
        for _,b in ipairs(data.books) do
            if Catalog.norm(b.title.." "..b.author.." "..b.filename.." "..(b.series or "")):find(q,1,true) then
                rows[#rows+1]={b.title,s:bookOpen(b),"book",b.ext,sub=b.author,hold=s:bookDetails(b)}
            end
        end
        local scanning=index or data.busy
        if #rows==0 and not scanning then c:empty("search",L("Ничего не найдено"),L("Проверь название или попробуй поиск по автору.")) end
        if scanning or data.index_failed then
            local status=index and (L("Поиск по авторам · ")..index.count..L(" из ")..#data.books) or
                data.index_failed and L("Часть данных о книгах недоступна") or L("Проверяем папки…")
            c:text(status,38,201,c.w-76,17,nil,c.low)
        end
        s:rows(c,f,rows,(scanning or data.index_failed) and 229 or 193,c.h-99,30)
    else
        local rows={}
        for _,item in ipairs({{"file_search",L("Найти файл"),"folder"},{"bookmark_browser",L("Заметки и закладки"),"mark"},
            {"dictionary_lookup",L("Словари"),"book"},{"wikipedia_lookup",L("Википедия"),"globe"},
            {"vocabbuilder",L("Словарный тренажёр"),"cards"},{"opds",L("Каталоги OPDS"),"cloud"}}) do
            rows[#rows+1]=s:commandRow(unpack(item))
        end
        rows[#rows+1]={L("Поиск настроек"),s:go("menuSearch"),"gear"}
        s:rows(c,f,rows,192,c.h-93,30)
    end
end
end
