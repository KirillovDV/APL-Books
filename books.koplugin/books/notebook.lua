-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- A read-only, short-lived index. Only KOReader's reader edits annotations.
local M=require("ui/uimanager")
local BookList=require("ui/widget/booklist")
local Catalog=require("books/catalog")
local History=require("readhistory")
local lfs=require("libs/libkoreader-lfs")
local max,min,floor=math.max,math.min,math.floor

local function addBook(s,f,file)
    local data=f.data
    if file:match("%.lua$") or not data:allowed(file) or lfs.attributes(file,"mode")~="file" then return end
    local props,items
    if s.ui.document and s.ui.document.file==file then
        props=s.ui.doc_props
        items=s.ui.annotation.annotations
    elseif BookList.hasBookBeenOpened(file) then
        local sidecar=BookList.getDocSettings(file)
        if not sidecar then return end
        props=sidecar:readSetting("doc_props")
        items=sidecar:readSetting("annotations")
    end
    if type(items)~="table" or #items==0 then return end
    local book={file=file,title=props and (props.display_title or props.title) or data:get(file).title}
    for _,a in ipairs(items) do
        if type(a)=="table" and a.page then
            f.entries[#f.entries+1]={book=book,page=a.page,pos0=a.pos0,text=a.text,note=a.note,
                drawer=a.drawer,chapter=a.chapter,stamp=a.datetime,number=a.pageref or a.pageno}
        end
    end
end

local function collect(s,f)
    local files,seen={},{}
    local function append(file)
        if file and not seen[file] then files[#files+1]=file seen[file]=true end
    end
    if s.ui.document then append(s.ui.document.file) end
    for _,entry in ipairs(History.hist) do if not entry.dim then append(entry.file) end end
    local data=f.data
    local function step()
        if s.closed or f.stop then return end
        if data.closed or data:settingsChanged() then
            f.invalid=true f.entries={} f.done=true f.matches=nil s:refresh()
            return
        end
        if data.busy and f.scanned==#files then M:scheduleIn(.22,step) return end
        if not f.queued and not data.busy then
            for _,b in ipairs(data.books) do append(b.file) end
            f.queued=true
        end
        -- Reading all .sdr files in a single event blocks input on e-ink.
        local before=#f.entries
        for i=f.scanned+1,min(f.scanned+8,#files) do
            if not pcall(addBook,s,f,files[i]) then f.skipped=true end
            f.scanned=i
        end
        f.done=f.queued and f.scanned==#files
        if not f.done then M:scheduleIn(.04,step) end
        if before~=#f.entries then f.matches=nil end
        if s:f()==f and (f.done or f.scanned%80==0 or before==0 and #f.entries>0) then s:refresh() end
    end
    f.leave=function()
        f.stop=true
        M:unschedule(step)
    end
    M:nextTick(step)
end

local function filter(f)
    local q=Catalog.norm(f.q)
    if f.matches and f.key==q and f.kind==f.section then return f.matches end
    f.key,f.kind=q,f.section
    local rows={}
    for _,a in ipairs(f.entries) do
        if f.kind==1 or f.kind==2 and not a.drawer or f.kind==3 and (a.drawer or a.note) then
            if q=="" or Catalog.norm(table.concat({a.book.title,a.text or "",a.note or "",a.chapter or ""}," ")):find(q,1,true) then
                rows[#rows+1]=a
            end
        end
    end
    f.matches=rows
    return rows
end

local function follow(s,a)
    local file=a.book.file
    if not s.owner:catalog():allowed(file) or lfs.attributes(file,"mode")~="file" then
        return s.owner:message(L("Книга недоступна. Обнови библиотеку."),3)
    end
    local function jump(ui)
        ui.link:addCurrentLocationToStack()
        ui.bookmark:gotoBookmark(a.page,a.pos0)
    end
    s.owner:read(file,jump)
end
local function title(a)
    return a.note and L("Заметка") or a.drawer and L("Цитата") or L("Закладка")
end

return function(Layer,segment,queryBox)
local V=Layer.views
function Layer:collectNotes(f)
    f.section,f.entries,f.scanned,f.data=1,{},0,self.owner:catalog()
    if not f.data.scan then f.data:start() end
    collect(self,f)
end
function Layer:notebook()
    self:collectNotes(self:push("notebook"))
end

V.notebook=function(s,c,f)
    local y=s:sheet(c,f,L("Заметки и закладки"),{right=not s.owner.document and function(x,cy)
        c:circle("originalNotes","more",x,cy,function() s:command("bookmark_browser") end)
    end})
    if f.invalid or f.data.closed or f.data:settingsChanged() then
        c:empty("mark",L("Библиотека изменилась"),L("Закрой и снова открой список заметок."))
        return
    end
    segment(c,s,f,22,y,c.w-44,{L("Все"),L("Закладки"),L("Заметки")})
    queryBox(s,c,22,y+64,c.w-44,L("Заметка, цитата или книга"),f.q or "",function(q)
        f.q=q f.page=1 s:refresh()
    end)
    local rows=filter(f)
    local detail=not f.done and L("Идёт поиск…") or f.skipped and L("Не все книги доступны") or
        L("Библиотека и история")
    c:text(detail,32,y+144,c.w-165,17,nil,c.low)
    c:text(#rows,c.w-132,y+144,100,17,"bold",c.low,"right")
    y=y+169
    if #rows==0 then
        f.pages=1
        if f.done then c:empty("mark",L("Нет записей"),L("Выдели фрагмент или поставь закладку в книге."),(c.h+y)/2-30) end
        return
    end
    local first,last=s:range(f,#rows,(c.h-y-55)/92)
    for i=first,last do
        local item=rows[i]
        local text=item.note or item.text or item.chapter or title(item)
        local suffix=item.number and (L(" · с. ")..item.number) or ""
        c:rect(22,y,c.w-44,83,c.block,23)
        c:icon(item.drawer and "edit" or "mark",55,y+40,24,false,not item.drawer)
        c:paragraph(text,84,y+30,c.w-151,19,"bold",nil,nil,2)
        c:text(item.book.title..suffix,84,y+64,c.w-151,16,nil,c.low)
        c:icon("next",c.w-46,y+40,16)
        c:hit("entry:"..i,22,y,c.w-44,83,function() s:push("excerpt",{item=item}) end,
            function() follow(s,item) end)
        y=y+92
    end
    s:pager(c,f,24,c.h-35,c.w-48)
end

V.excerpt=function(s,c,f)
    local a=f.item
    local function full()
        local text={}
        for _,key in ipairs({"chapter","text","note","stamp"}) do
            if a[key] and a[key]~="" then text[#text+1]=a[key] end
        end
        M:show(require("ui/widget/textviewer"):new{title=a.book.title,text=table.concat(text,"\n\n"),text_type="bookmark"})
    end
    local y=s:sheet(c,f,title(a),{right=function(x,cy)
        c:circle("fullNote","more",x,cy,full)
    end})
    c:text(a.book.title,37,y+23,c.w-74,26,"display")
    local place=a.chapter or ""
    if a.number then place=place..(place=="" and "" or " · ")..L("с. ")..a.number end
    c:text(place,37,y+59,c.w-74,17,nil,c.low)
    y=y+92
    local height=c.h-y-156
    c:rect(22,y,c.w-44,height,c.block,28)
    local hasNote=a.note and a.note~=""
    local hasQuote=a.text and a.text~=""
    local quoteH=hasNote and hasQuote and floor(height*.54) or height
    if hasQuote then
        c:rect(43,y+18,4,quoteH-36,c.fg,2)
        c:paragraph(a.text,63,y+quoteH/2,c.w-113,21,"serif",nil,nil,max(1,floor((quoteH-26)/26)))
    end
    if hasNote then
        local top=hasQuote and quoteH or 0
        if hasQuote then c:rule(42,y+top,c.w-84) end
        c:paragraph(a.note,43,y+(top+height)/2,c.w-86,19,nil,nil,nil,max(1,floor((height-top-26)/24)))
    elseif not hasQuote then
        c:icon("mark",c.w/2,y+height/2,58,false,true)
    end
    c:hit("fullText",22,y,c.w-44,height,full)
    c:center(a.stamp or "",c.w/2,c.h-120,c.w-60,16,nil,c.low)
    c:pill("followNote",L("Открыть в книге"),26,c.h-85,c.w-52,56,function() follow(s,a) end,{primary=true,icon="book"})
end
end
