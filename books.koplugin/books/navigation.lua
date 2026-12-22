-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local M=require("ui/uimanager")
local Trapper=require("ui/trapper")
local Info=require("ui/widget/infomessage")
local Catalog=require("books/catalog")
local util=require("util")
local max,min,floor,ceil=math.max,math.min,math.floor,math.ceil

local function contents(s)
    s.ui.toc:fillToc()
    return s.ui.toc.toc or {}
end
local function chapterName(s,i)
    return s.ui.toc:cleanUpTocTitle(i.title,true)
end
local function current(s) return s.ui:getCurrentPage() end
local function total(s) return s.ui.document:getPageCount() end
local function history(s)
    if s.ui.link then s.ui.link:addCurrentLocationToStack() end
end
local function jump(s,n,xp)
    if not n or n<1 or n>total(s) then
        s.owner:message(L("Введи номер от 1 до ")..total(s)..".",2)
        return
    end
    s:close()
    history(s)
    if xp and s.ui.rolling then s.ui.rolling:onGotoXPointer(xp,xp)
    else s.owner:emit("GotoPage",n) end
end
local function builtin(s,event)
    return function() s:close() s.owner:emit(event) end
end
local function openSection(s,idx)
    return function() s:push("toc",{section=idx}) end
end
local function navigation(s)
    return {
        {L("Страницы"),s:go("pages"),"grid",id="pages"},
        {L("Карта книги"),s:go("map"),"map",id="map"},
        {L("Перейти к странице"),s:go("jump"),"pages",id="jump"},
        {L("Быстрый просмотр"),s:go("skim"),"cards",id="skim"},
        {L("Инструменты чтения"),s:go("readerTools"),"tools",id="readerTools"},
    }
end

local function segment(c,s,f,x,y,width,labels)
    c:rect(x,y,width,52,c.control,26)
    local w=(width-8)/#labels
    for i,label in ipairs(labels) do
        local tx=x+4+(i-1)*w
        if f.section==i then c:rect(tx,y+4,w,44,c.sel,22) end
        c:center(label,tx+w/2,y+26,w-8,18,f.section==i and "bold" or "body")
        c:hit("section:"..i,tx,y,w,52,function()
            f.section=i f.page=1 f.q=nil s:refresh()
        end)
    end
end

local function noteRows(s,f)
    local rows={}
    local bookmarks=s.ui.bookmark
    for i,item in ipairs(s.ui.annotation.annotations) do
        local include=f.section==2 and not item.drawer or f.section==3 and (item.drawer or item.note)
        local query=Catalog.norm(f.q)
        if include and (query=="" or Catalog.norm((item.text or "").." "..(item.note or "")):find(query,1,true)) then
            local page=bookmarks:getBookmarkPageNumber(item)
            local function follow() jump(s,page,item.page) end
            local function detail()
                s:push("annotation",{item=item})
            end
            rows[#rows+1]={f.section==2 and (L("Страница ")..page) or item.text or item.note or L("Пометка"),
                f.section==2 and follow or detail,item.drawer and "edit" or "mark",
                f.section==2 and floor(100*page/total(s)+.5).." %" or page,
                id="item:"..i,sub=item.note or item.chapter or s.ui.toc:getTocTitleByPage(item.page),
                hold=f.section==2 and detail or follow,fill=not item.drawer}
        end
    end
    return rows
end

local function queryBox(s,c,x,y,width,label,value,fn)
    c:rect(x,y,width,52,c.block,26)
    c:icon("search",x+28,y+26,24)
    c:text(value~="" and value or label,x+54,y+26,width-102,19,nil,value~="" and c.fg or c.low)
    c:hit("query",x,y,width,52,function() s:input(label,value,fn,{ok=L("Найти"),empty=true}) end)
    if value~="" then c:circle("clear","close",x+width-27,y+26,function() fn("") end,{d=32,size=18}) end
end

return function(Layer)
local V=Layer.views
require("books/notebook")(Layer,segment,queryBox)
V.toc=function(s,c,f)
    local ui=s.ui
    f.section=f.section or 1
    local book=ui.doc_props.display_title or ui.doc_props.title or L("Оглавление")
    local y=s:sheet(c,f,book,{serif=true,size=23,right=function(cx,cy)
        c:circle("tools","more",cx,cy,s:go("readerTools"))
    end})
    segment(c,s,f,22,y,c.w-44,{L("Оглавление"),L("Закладки"),L("Заметки")})
    y=y+70
    local rows={}
    if f.section==1 then
        local entries=contents(s)
        local active=ui.toc:getTocIndexByPage(current(s))
        for i,v in ipairs(entries) do
            local prefix=string.rep(" ",min(4,max(0,(v.depth or 1)-1)))
            rows[#rows+1]={prefix..chapterName(s,v),function() jump(s,v.page,v.xpointer) end,
                active==i and "book" or nil,v.page,id="chapter:"..i,arrow=false,hold=function() s:detail(L("Оглавление"),chapterName(s,v)..L("\n\nСтраница ")..v.page) end}
        end
        if #rows==0 then rows[1]={L("Оглавление не найдено"),nil,"list",disabled=true} end
    else
        if f.section==3 then
            queryBox(s,c,22,y,c.w-44,L("Искать в заметках"),f.q or "",function(value)
                f.q=value f.page=1 s:refresh()
            end)
            y=y+68
        end
        rows=noteRows(s,f)
        if #rows==0 then
            local marks=f.section==2
            rows[1]={marks and L("Пока нет закладок") or L("Нет пометок"),nil,marks and "mark" or "edit",
                sub=marks and L("Нажми на закладку в меню чтения.") or L("Выдели фрагмент на странице или измени запрос.")}
        end
    end
    rows[#rows].sep=true
    for _,r in ipairs(navigation(s)) do rows[#rows+1]=r end
    s:rows(c,f,rows,y)
end

V.annotation=function(s,c,f)
    local index
    for i,a in ipairs(s.ui.annotation.annotations) do if a==f.item then index=i break end end
    local item=f.item
    local y=s:sheet(c,f,item.note and L("Заметка") or L("Пометка"))
    if not index then
        c:empty("mark",L("Пометка удалена"),L("Закрой панель, чтобы вернуться к списку."))
        return
    end
    local page=s.ui.bookmark:getBookmarkPageNumber(item)
    local function edit()
        s.ui.bookmark:setBookmarkNote(index,false,nil,function() s:refresh() end)
    end
    local function details()
        local parts={item.chapter or (L("Страница ")..page)}
        if item.text then parts[#parts+1]=item.text end
        if item.note then parts[#parts+1]=item.note end
        if item.datetime then parts[#parts+1]=item.datetime end
        s:detail(L("Страница ")..page,table.concat(parts,"\n\n"))
    end
    local rows={
        {item.text or L("Страница ")..page,details,"book",sub=item.chapter or L("Страница ")..page,id="excerpt"},
        {item.note or L("Написать заметку"),edit,"edit",sep=true,id="editNote"},
        {L("Перейти к странице"),function() jump(s,page,item.page) end,"pages",page,id="follow"},
        {L("Читать полностью"),details,"more",id="detail"},
    }
    if item.drawer then
        local function changed()
            s.owner:emit("AnnotationsModified",{item})
            s:refresh()
        end
        rows[#rows+1]={L("Стиль выделения"),s:go("markedtext",{item=item}),"brush",
            s.ui.highlight:getHighlightStyleString(item.drawer),id="style"}
        rows[#rows+1]={L("Изменить цитату"),function()
            s:input(L("Текст пометки"),item.text,function(text)
                s.ui.bookmark:setHighlightedText(index,text,changed)
            end,{multiline=true})
        end,"edit",id="quote"}
        rows[#rows+1]={L("Цвет выделения"),s:go("markColor",{item=item}),"contrast",
            s.ui.highlight:getHighlightColorString(item.color),disabled=item.drawer=="invert",id="markColor"}
        rows[#rows+1]={L("Границы выделения"),s:go("markBounds",{item=item}),"hand",
            disabled=item.text_edited,id="markBounds"}
        rows[#rows+1]={L("Действия с текстом"),function()
            s:close()
            s.ui.highlight.selected_text=util.tableDeepCopy(item)
            s.ui.highlight:onShowHighlightMenu(index)
        end,"more",id="markActions"}
        if item.text_edited then
            rows[#rows+1]={L("Вернуть текст из книги"),function()
                s.ui.bookmark:setHighlightedText(index,nil,changed)
            end,"back",id="resetQuote"}
        end
    end
    if item.note then
        rows[#rows+1]={L("Удалить заметку"),function()
            s:confirm(L("Удалить заметку?"),L("Выделение в книге сохранится."),L("Удалить"),function()
                s.ui.bookmark:deleteItemNote(item) s:back()
            end)
        end,"trash",id="deleteNote"}
    end
    rows[#rows+1]={item.drawer and L("Удалить выделение") or L("Удалить закладку"),function()
        local what=item.drawer and L("Удалить выделение?") or L("Удалить закладку?")
        s:confirm(what,item.note and L("Заметка к нему тоже будет удалена.") or L("Страница ")..page,L("Удалить"),function()
            if s.ui.annotation.annotations[index]~=item then return s:back() end
            if item.drawer then s.ui.highlight:deleteHighlight(index)
            else
                s.ui.bookmark:removeItemByIndex(index)
                s.ui.bookmark:setDogearVisibility(s.ui.paging and current(s) or s.ui.document:getXPointer())
            end
            s:back()
        end)
    end,"trash",id="deleteMark"}
    s:rows(c,f,rows,y)
end

V.markBounds=function(s,c,f)
    local h=s.ui.highlight
    local rows={}
    local function move(side,dir,by_char)
        return function()
            for i,a in ipairs(s.ui.annotation.annotations) do
                if a==f.item and not a.text_edited then
                    h:updateHighlight(i,side,dir,by_char)
                    s:clearPage()
                    s:refresh()
                    break
                end
            end
        end
    end
    local y=s:sheet(c,f,L("Границы выделения"))
    c:paragraph(f.item.text,35,y+56,c.w-70,20,"serif",c.fg,nil,4)
    for side=0,1 do
        for _,dir in ipairs({-1,1}) do
            local name=side==0 and L("Начало") or L("Конец")
            rows[#rows+1]={name..(dir==-1 and L(" влево") or L(" вправо")),move(side,dir,false),dir==-1 and "back" or "next",
                id="move:"..side..":"..dir,hold=not s.ui.paging and move(side,dir,true),arrow=false,sep=dir==1}
        end
    end
    if not s.ui.paging then
        rows[#rows+1]={L("Касание сдвигает на слово, удержание — на один символ."),nil,"hand",size=17}
    end
    s:rows(c,f,rows,y+144)
end

V.markColor=function(s,c,f)
    local h=s.ui.highlight
    local rows={}
    for _,v in ipairs(h.highlight_colors) do
        local color=v[2]
        rows[#rows+1]={v[1],function()
            if f.choose then return f.choose(color) end
            local a=f.item
            if a.color~=color and util.arrayContains(s.ui.annotation.annotations,a) then
                h:writePdfAnnotation("delete",a)
                a.color=color
                if s.ui.paging then
                    h:writePdfAnnotation("save",a)
                    if a.note then h:writePdfAnnotation("content",a,a.note) end
                end
                s.owner:emit("AnnotationsModified",{a}) s:clearPage()
            end
            s:back()
        end,id="color:"..color,check=f.item.color==color,radio=true,draw=function(left,top,cy)
            c:disc(left+15,cy,30,h:getHighlightColor(color))
            c:border(left,cy-15,30,30,c.line,15,1)
            return left+46
        end}
    end
    s:groupSheet(c,f,L("Цвет выделения"),rows)
end
V.markedtext=function(s,c,f)
    local ui=s.ui
    local h=ui.highlight
    local item=f.item
    local y=s:sheet(c,f,L("Стиль выделения"))
    local function choose(style)
        if f.choose then return f.choose(style) end
        if item.drawer~=style and util.arrayContains(ui.annotation.annotations,item) then
            -- Same mutation order as ReaderHighlight:editHighlightStyle.
            h:writePdfAnnotation("delete",item)
            item.drawer=style
            if ui.paging then
                h:writePdfAnnotation("save",item)
                if item.note then h:writePdfAnnotation("content",item,item.note) end
            end
            s.owner:emit("AnnotationsModified",{item})
        end
        s:back()
    end
    local rows={}
    for _,style in ipairs({"lighten","underscore","strikeout","invert"}) do
        rows[#rows+1]={h:getHighlightStyleString(style),function() choose(style) end,
            id="drawer:"..style,radio=true,check=item.drawer==style,draw=function(left,top,cy)
                if style=="lighten" or style=="invert" then
                    c:rect(left,cy-15,46,30,style=="lighten" and c.control or c.fg,3)
                else c:rect(left,cy+(style=="strikeout" and 0 or 13),46,2,c.fg) end
                c:center(L("Аа"),left+23,cy,44,20,"serif",style=="invert" and c.rev or c.fg)
                return left+62
            end}
    end
    rows[#rows].sep=true
    rows[#rows+1]=s:commandRow("highlight_options",L("Настройки выделения"),"brush")
    c:paragraph(item.text,33,y+50,c.w-66,20,"serif",c.fg,nil,3)
    s:rows(c,f,rows,y+116)
end

V.touchlock=function(s,c,f)
    f.locked=true
    s:shade(c)
    local y=c.h/2-140
    c:rect(c.w/2-232,y,464,280,c.sheet,34)
    c:icon("lock",c.w/2,y+61,44)
    c:center(L("Касания заблокированы"),c.w/2,y+123,417,25,"display")
    c:pill("unlock",L("Разблокировать"),c.w/2-206,y+186,412,57,function() s:close() end,{primary=true})
end

V.readerTools=function(s,c,f)
    local rows={
        {L("Все функции KOReader"),s:go("allMenus"),"list",id="allMenus"},
        {L("Настройки"),s:go("settings"),"gear",id="settings"},
        {L("Параметры документа"),s:go("options"),"tools",id="options"},
        {L("Статистика"),s:go("statistics"),"chart",id="statistics",sep=true},
        {L("Оглавление"),openSection(s,1),"list",id="toc"},
        {L("Закладки и заметки"),openSection(s,2),"mark",id="marks"},
        {L("Поиск в книге"),s:go("searchBook"),"search",id="searchBook"},
        {L("Предыдущее место"),builtin(s,"GoBackLink"),"back",id="previous"},
        {L("Следующее место"),builtin(s,"GoForwardLink"),"next",id="next",sep=true},
        {L("На главную"),function() s.owner:home() end,"home",id="home"},
    }
    rows[#rows+1]={L("Заблокировать касания"),s:go("touchlock"),"lock",id="touchlock"}
    if s.ui.handmade and s:find("handmade_toc") then
        rows[#rows+1]={L("Своё оглавление"),s:go("chapters"),"list",id="chapters"}
    end
    for _,id in ipairs({"table_of_contents","bookmarks","page_browser","book_map","go_to","skim_to","book_info",
            "book_status","dictionary_lookup","wikipedia_lookup","progress_sync","exporter","highlight_options"}) do
        local item,parent=s:find(id)
        if item then rows[#rows+1]=s:menuRow(item,parent) end
    end
    s:groupSheet(c,f,L("Инструменты чтения"),rows)
end

V.jump=function(s,c,f)
    local n=total(s)
    local y=s:sheet(c,f,L("Номер страницы"),{y=c.h-410,right=function(x,cy)
        c:circle("other","more",x,cy,s:go("locations"))
    end})
    f.value=f.value or tostring(current(s))
    local function go() jump(s,tonumber(f.value)) end
    c:rect(22,y,c.w-44,54,c.control,27)
    c:text(f.value,42,y+27,c.w-200,21)
    c:text(L("из ")..n,c.w-188,y+27,143,18,nil,c.low,"right")
    c:hit("gotoInput",22,y,c.w-44,54,function() f.value="" f.typed=true s:refresh() end)
    local w=(c.w-64)/3
    for i,label in ipairs({"1","2","3","4","5","6","7","8","9","←","0","✓"}) do
        local x=22+((i-1)%3)*(w+10)
        local top=y+70+floor((i-1)/3)*57
        local function press()
            if i==12 then go() return end
            if i==10 then f.value=f.value:sub(1,-2)
            elseif not f.typed then f.value=label
            elseif #f.value<8 then f.value=f.value..label end
            f.typed=true
            s:refresh()
        end
        c:rect(x,top,w,47,c.block,15)
        if i==12 then c:icon("check",x+w/2,top+23,23)
        else c:center(label,x+w/2,top+23,w-10,21,"bold") end
        c:hit("key:"..label,x,top,w,47,press)
    end
end
V.locations=function(s,c,f)
    local go=s.ui.gotopage
    local pin=go:getPinnedPageNumber()
    local labelled=s.ui.pagemap and s.ui.pagemap:wantsPageLabels()
    local function percent()
        s:input(L("Процент книги"),"",function(text)
            local n=tonumber((text:gsub(",",".")))
            history(s) s:close() s.owner:emit("GotoPercent",n)
        end,{hint=L("От 0 до 100"),input_type="number",ok=L("Перейти"),validate=function(text)
            local n=tonumber((text:gsub(",",".")))
            if not n or n<0 or n>100 then return L("Введи значение от 0 до 100.") end
        end})
    end
    local function address()
        local hint=labelled and L("Обозначение страницы в издании") or (L("Например, +5 или −3")..(s.ui.document:hasHiddenFlows() and ", [2]1" or ""))
        s:input(L("Перейти к странице"),"",function(text)
            local target=text:gsub("−","-")
            local proxy=setmetatable({goto_dialog={getInputText=function() return target end},
                close=function() s:close() end},{__index=go})
            proxy:gotoPage()
            if not s.closed then s.owner:message(L("Страница не найдена."),2) end
        end,{hint=hint,ok=L("Перейти")})
    end
    local function pinPage(remove)
        go:onPinPage(nil,remove)
        s:refresh()
    end
    local rows={
        {L("Процент книги"),percent,"pages",id="percent"},
        {labelled and L("Метка страницы") or L("Номер или смещение"),address,"arrow",id="address",sep=true},
        {L("В начало"),builtin(s,"GoToBeginning"),"back",id="begin"},
        {L("В конец"),builtin(s,"GoToEnd"),"next",id="endPage"},
        {L("Случайная страница"),builtin(s,"GoToRandomPage"),"cards",id="random",sep=true},
        {L("Закрепить эту страницу"),function()
            if pin then s:confirm(L("Заменить закрепление?"),L("Сейчас закреплена страница ")..pin,L("Заменить"),function() pinPage() end)
            else pinPage() end
        end,"pin",id="pin"},
    }
    if pin then
        rows[#rows+1]={L("К закреплённой странице"),builtin(s,"GoToPinnedPage"),"pages",pin,id="pinned"}
        rows[#rows+1]={L("Снять закрепление"),function()
            s:confirm(L("Снять закрепление?"),L("Страница ")..pin,L("Снять"),function() pinPage(true) end)
        end,"trash",id="unpin"}
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("Предыдущее место"),builtin(s,"GoBackLink"),"back",id="previous"}
    rows[#rows+1]={L("Следующее место"),builtin(s,"GoForwardLink"),"next",id="next"}
    for _,row in ipairs(navigation(s)) do rows[#rows+1]=row end
    s:groupSheet(c,f,L("Переходы"),rows)
end

-- ReaderThumbnail generates actual page images out of process. A layer owns
-- just the visible, bounded set of copies, never the reader's shared LRU tiles.
local function batch(s,f,tag)
    if f.tag==tag then return end
    if f.leave then f.leave() end
    local module=s.ui.thumbnail
    local id="books:"..tostring(f)..":"..tag
    local cache={}
    local function repaint()
        if not s.closed and s:f()==f then s:refresh() end
    end
    f.tag=tag f.tiles=cache f.batch_id=id
    f.leave=function()
        M:unschedule(repaint)
        module:cancelPageThumbnailRequests(id)
        for _,image in pairs(cache) do if image then image:free() end end
        f.batch_id=nil
    end
    f.tile=function(page,w,h)
        if cache[page]==nil then
            cache[page]=false
            module:getPageThumbnail(page,w,h,id,function(tile,request,async)
                if f.batch_id~=request or s.closed then return end
                if tile and tile.bb then cache[page]=tile.bb:copy() end
                if async then M:unschedule(repaint) M:scheduleIn(.13,repaint) end
            end)
        end
        return cache[page]
    end
end
local function mini(s,c,f,n,x,y,w,h,active,fn)
    local b=f.tile(n,c:px(w-10),c:px(h-10))
    c:rect(x,y,w,h,c.block,8)
    if b then
        c.bb:blitFrom(b,c:px(x+w/2)-floor(b:getWidth()/2),c:px(y+h/2)-floor(b:getHeight()/2),
            0,0,b:getWidth(),b:getHeight())
    else c:center("…",x+w/2,y+h/2,w,22,"bold",c.low) end
    c:border(x,y,w,h,active and c.fg or c.line,8,active and 3 or 1)
    c:center(n,x+w/2,y+h+18,w,16,active and "bold" or "body",active and c.fg or c.low)
    c:hit("page:"..n,x,y,w,h+34,fn or function() jump(s,n) end)
end
V.pages=function(s,c,f)
    local y=s:sheet(c,f,L("Страницы"),{right=function(x,cy)
        c:circle("map","map",x,cy,s:go("map"))
    end})
    local cols=c.w>720 and 5 or 4
    local rows=c.h<760 and 2 or 3
    local per=cols*rows
    if not f.init then f.page=ceil(current(s)/per) f.init=true end
    local a,b=s:range(f,total(s),per)
    local w=floor((c.w-46-(cols-1)*16)/cols)
    local h=floor((c.h-y-57)/rows)-39
    batch(s,f,a.."-"..b.."-"..c.w)
    for n=a,b do
        local x=23+((n-a)%cols)*(w+16)
        local top=y+floor((n-a)/cols)*(h+39)
        mini(s,c,f,n,x,top,w,h,n==current(s))
    end
    s:pager(c,f,26,c.h-32,c.w-52)
end

V.skim=function(s,c,f)
    local y=s:sheet(c,f,L("Быстрый просмотр"),{y=c.h-505,floating=true,right=function(x,cy)
        c:circle("other","more",x,cy,s:go("locations"))
    end})
    local n=total(s)
    f.selected=f.selected or current(s)
    local center=y+259
    local function slider(c)
        local ratio=f.finger or (f.selected-1)/max(1,n-1)
        c:rect(63,center-18,c.w-126,36,c.sheet)
        c:bar(80,center-3,c.w-160,6,ratio)
        c:disc(80+(c.w-160)*ratio,center,30,c.fg)
        c:pill("go",L("К странице ")..f.selected,42,y+313,c.w-84,54,function() jump(s,f.selected) end,{primary=true})
    end
    local function choose(page,now,ratio)
        local previous=f.finger or (f.selected-1)/max(1,n-1)
        local old=f.selected
        f.selected=max(1,min(n,page))
        f.pending=not now
        f.finger=not now and ratio or nil
        if now then s:patch(27,y-4,c.w-54,384)
        else
            s:track(80,center,c.w-160,previous,f.finger,17,slider)
            if f.selected~=old then s:patch(41,y+312,c.w-82,56,slider) end
        end
    end
    f.navigate=function(dir) choose(f.selected+dir,true) end
    if not f.pending or not f.start then f.start=max(1,min(n-3,f.selected-1)) end
    local w=floor((c.w-109)/4)
    local h=188
    batch(s,f,f.start.."-"..c.w)
    for i=0,3 do
        local page=f.start+i
        if page<=n then mini(s,c,f,page,35+i*(w+13),y,w,h,page==f.selected,function()
            choose(page,true)
        end) end
    end
    local function position(tx,_,release)
        local ratio=max(0,min(1,(tx-80)/(c.w-160)))
        choose(1+floor((n-1)*ratio+.5),release,ratio)
    end
    c:icon("back",48,center,24) c:icon("next",c.w-48,center,24)
    slider(c)
    c:hit("scrub",72,center-28,c.w-144,56,function(tx) position(tx,nil,true) end,nil,position)
    c:hit("prev",22,center-28,50,56,function() f.navigate(-1) end)
    c:hit("next",c.w-72,center-28,50,56,function() f.navigate(1) end)
end

V.map=function(s,c,f)
    local y=s:sheet(c,f,L("Карта книги"),{right=function(x,cy)
        c:circle("pages","grid",x,cy,s:go("pages"))
    end})
    local n=total(s)
    local list=contents(s)
    local groups={}
    local cols=floor((c.w-60)/39)
    local per=floor((c.h-y-62)/95)
    local function add(title,a,b)
        for first=a,b,cols do
            groups[#groups+1]={title,first,min(first+cols-1,b)}
        end
    end
    if #list==0 or list[1].page>1 then add(L("Начало"),1,#list==0 and n or list[1].page-1) end
    for i,entry in ipairs(list) do
        add(chapterName(s,entry),max(1,entry.page),min(n,list[i+1] and list[i+1].page-1 or n))
    end
    local cur=current(s)
    if not f.init then
        for i,g in ipairs(groups) do if g[2]<=cur and g[3]>=cur then f.page=ceil(i/per) end end
        f.init=true
    end
    local a,b=s:range(f,#groups,per)
    local marks={}
    for _,bm in ipairs(s.ui.annotation.annotations) do marks[s.ui.bookmark:getBookmarkPageNumber(bm)]=true end
    for i=a,b do
        local g,ty=groups[i],y+(i-a)*95
        c:text(g[1],31,ty+13,c.w-189,18,"bold")
        c:text(g[2].." – "..g[3],c.w-168,ty+13,136,16,nil,c.low,"right")
        for page=g[2],g[3] do
            local x=30+(page-g[2])*39
            c:rect(x,ty+36,35,41,page<cur and c.sel or c.block,6)
            c:border(x,ty+36,35,41,page==cur and c.fg or c.line,6,page==cur and 3 or 1)
            if marks[page] then c:icon("mark",x+17,ty+56,21,false,true) end
            c:hit("page:"..page,x,ty+32,39,51,function() jump(s,page) end)
        end
    end
    s:pager(c,f,28,c.h-29,c.w-56)
end

-- Isolate full-book searches with KOReader's own dismissible subprocess.
function Layer:searchText(f,q)
    local doc=self.ui.document
    q=require("ffi/utf8proc").normalize_NFC(util.trim(q))
    f.query=q f.results=nil f.page=1
    if q=="" then self:refresh() return end
    local search=self.ui.search
    local mode=self.ui.rolling and (f.mode or search.default_search_type) or {regex=false,flags=0}
    if mode.regex and doc:checkRegex(q)~=0 then
        self:refresh()
        self.owner:message(L("Проверь регулярное выражение. Скобки и знаки должны быть парными."),3)
        return
    end
    local case=not f.exact
    local limit=search.findall_max_hits or 1000
    local context=search.findall_nb_context_words or 5
    self.ui.doc_settings:saveSetting("fulltext_search_last_search_text",q)
    search.last_search_text,search.case_insensitive,search.current_search_type=q,case,mode
    search.start_page=self.ui.paging and current(self) or doc:getXPointer()
    search.last_search_hash=nil
    Trapper:wrap(function()
        local info=Info:new{text=L("Поиск по книге…\nКоснись экрана для отмены.")}
        M:show(info) M:forceRePaint()
        local completed,hits=Trapper:dismissableRunInSubprocess(function()
            return doc:findAllText(q,case,context,limit,mode.regex,mode.flags)
        end,info)
        if completed then
            M:close(info)
            if self.closed then return end
            f.results=hits or {}
            f.limit=limit
            f.origin=current(self)
            search.findall_results=hits
            search.findall_results_item_index=nil
        end
        self:refresh()
    end)
end

local function gotoHit(s,item)
    local ui=s.ui
    s:close()
    if ui.rolling then
        history(s)
        ui.rolling:onGotoXPointer(item.start,item.start)
        if item["end"] then
            ui.document:getTextFromXPointers(item.start,item["end"],true)
            s.owner.search_highlight=ui.highlight:getClearId()
        end
    else
        ui.link:onGotoLink({page=item.start-1})
        local boxes={}
        for i,box in ipairs(item.boxes or {}) do
            boxes[i]=ui.document:nativeToPageRectTransform(item.start,box)
        end
        ui.view.highlight.temp[item.start]=boxes
        s.owner.search_highlight=ui.highlight:getClearId()
        s.owner.chrome=false
    end
    M:setDirty(ui,"partial")
end
V.searchOptions=function(s,c,f)
    local a=f.target
    local search=s.ui.search
    local rows={
        {L("Учитывать регистр"),function() f.exact=not f.exact s:refresh() end,check=not not f.exact,id="case",sep=true}
    }
    local function mode(v,label,id)
        rows[#rows+1]={label,function() f.mode=v s:refresh() end,radio=true,
            check=f.mode==v,id=id,hold=v.regex and function()
                s:detail(L("Регулярные выражения"),L("Синтаксис ECMAScript\n\nНочь|ночь — любой из двух вариантов.\n\n[0-9]+ — одна или больше цифр.\n\n. — один произвольный знак.\n\n.* — последовательность знаков.\n\nСложное выражение может замедлить поиск."))
            end}
    end
    if s.ui.rolling then
        mode(search.default_search_type,L("Обычный поиск"),"normal")
        for i,v in ipairs(search.search_types) do
            mode(v,v.regex and L("Регулярное выражение") or v.text,"searchType:"..i)
        end
        rows[#rows].sep=true
    end
    for i,title in ipairs({L("Вся книга"),L("Отсюда вперёд"),L("Отсюда назад")}) do
        rows[#rows+1]={title,function() f.scope=i s:refresh() end,radio=true,check=f.scope==i,id="scope:"..i}
    end
    rows[#rows].sep=true
    rows[#rows+1]=s:commandRow("fulltext_search_settings",L("Ещё параметры поиска"),"tools")
    local y=s:sheet(c,f,L("Параметры поиска"))
    s:rows(c,f,rows,y,c.h-96)
    c:pill("applySearch",L("Применить"),26,c.h-80,c.w-52,53,function()
        a.exact,a.mode,a.scope=f.exact,f.mode,f.scope
        s:back()
        s:searchText(a,a.query or "")
    end,{primary=true})
end

V.searchBook=function(s,c,f)
    local function advanced()
        s:push("searchOptions",{target=f,mode=f.mode or s.ui.search.default_search_type,scope=f.scope or 1,exact=f.exact})
    end
    local y=s:sheet(c,f,L("Поиск в книге"),{right=function(x,cy)
        c:circle("advanced","gear",x,cy,advanced)
    end})
    queryBox(s,c,22,y,c.w-44,L("Слово или фраза"),f.query or "",function(q) s:searchText(f,q) end)
    local rows={}
    local hits=f.results
    if hits and f.scope and f.scope~=1 then
        local matches={}
        local backward=f.scope==3
        for idx=1,#hits do
            local item=hits[backward and (#hits-idx+1) or idx]
            local page=s.ui.rolling and s.ui.document:getPageFromXPointer(item.start) or item.start
            if backward and page<=f.origin or not backward and page>=f.origin then matches[#matches+1]=item end
        end
        hits=matches
    end
    if not hits or #hits==0 then
        rows={
            {L("Учитывать регистр"),function() f.exact=not f.exact s:searchText(f,f.query or "") end,check=f.exact or false,id="case"},
            {L("Поиск в заметках"),openSection(s,3),"edit",id="notes"},
            {L("Параметры поиска"),advanced,"tools",id="searchOptions"},
        }
        if hits then c:empty("search",L("Ничего не найдено"),L("Попробуй изменить запрос или регистр."),y+358) end
    else
        c:text(L("Найдено · ")..#hits..(#hits>=f.limit and "+" or ""),27,y+86,c.w-54,18,"bold")
        y=y+42
        for i,item in ipairs(hits) do
            local page=s.ui.rolling and s.ui.document:getPageFromXPointer(item.start) or item.start
            local text=(item.prev_text or "").." "..(item.matched_text or f.query).." "..(item.next_text or "")
            rows[i]={text,function() gotoHit(s,item) end,nil,page,sub=s.ui.toc:getTocTitleByPage(item.start) or " ",id="result:"..i,
                hold=function() s:detail(L("Страница ")..page,text) end}
        end
    end
    s:rows(c,f,rows,y+68)
end
end
