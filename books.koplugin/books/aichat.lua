-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- A paged conversation. TextBoxWidget shapes once per layout; never split
-- messages at arbitrary byte boundaries, even when they span several pages.
local M=require("ui/uimanager")
local Font=require("ui/font")
local Form=require("books/form")
local Geom=require("ui/geometry")
local TextBox=require("ui/widget/textboxwidget")
local util=require("util")
local min,max,floor=math.min,math.max,math.floor

local function lines(c,text,width,size,face)
    local box=TextBox:new{text=text,width=c:px(width),height=c:px(48),
        face=Font:getFace(face or "cfont",size*c.scale_font),line_height=.25,auto_para_direction=true}
    local out={}
    for i,ln in ipairs(box.vertical_string_list) do
        local str=""
        if ln.end_offset and ln.end_offset>=ln.offset then
            if box._xtext then str=box._xtext:getText(ln.offset,ln.end_offset)
            else str=table.concat(box.charlist,"",ln.offset,ln.end_offset) end
        end
        out[i]={text=str,width=ln.width/c.s}
    end
    box:free()
    return out
end
local function screenText(value)
    -- Preserve raw Markdown for copy, notes and the rich document viewer.
    return value:gsub("!%[([^%]]*)%]%([^%)]*%)","%1"):gsub("%[([^%]]+)%]%([^%)]*%)","%1")
        :gsub("%*%*([^%*]+)%*%*","%1"):gsub("__([^_]+)__","%1"):gsub("^#+ ","")
        :gsub("\n#+ ","\n"):gsub("\n\n\n+","\n\n")
end
local function layout(c,r,room,size,face)
    local pages={{}}
    local dy=floor(size*1.35+.5)
    local maxWidth=min(c.w*.79,c.w-104)
    local used=0
    local function nextPage()
        pages[#pages+1]={}
        used=0
    end
    for i,v in ipairs(r.turns) do
        local content=v.cards and L("Карточки готовы. Нажми, чтобы посмотреть.") or screenText(v.text)
        local values=lines(c,content,maxWidth-42,size,face)
        local offset=1
        if used>0 and #values*dy+30<=room and #values*dy+30+used>room then nextPage() end
        while offset<=#values do
            local count=min(#values-offset+1,floor((room-used-30)/dy))
            if count<1 or count<2 and #values-offset>0 then nextPage()
            else
                local part={idx=i,dy=dy,y=used,lines={},w=50,h=count*dy+26}
                for k=offset,offset+count-1 do
                    local line=values[k]
                    part.lines[#part.lines+1]=line.text
                    part.w=max(part.w,min(maxWidth,line.width+42))
                end
                offset=offset+count
                part.last=offset>#values
                local page=pages[#pages]
                page[#page+1]=part
                used=used+part.h+19
                if not part.last then nextPage() end
            end
        end
    end
    return pages
end
local function bubble(c,r,item,top,size,face)
    local v=r.turns[item.idx]
    local right=v.role=="user"
    local x=right and c.w-29-item.w or 29
    local y=top+item.y
    local color=c:shade(right and (c.night and 61 or 33) or (c.night and 209 or 231))
    local ink=c:shade(right and 255 or 15)
    if item.last then
        local cx=right and x+item.w or x
        local sign=right and 1 or -1
        c:disc(cx-7*sign,y+item.h-16,31,color)
        c:disc(cx+13*sign,y+item.h-20,36,c.bg)
    end
    c:rect(x,y,item.w,item.h,color,26)
    for n,str in ipairs(item.lines) do
        c:text(str,x+19,y+13+(n-.5)*item.dy,item.w-36,size,face,ink)
    end
    return x,y
end
local function attachment(s,r)
    local web=r.web and s.ui.assistant.settings:readSetting("use_websearch","none")~="none"
    if not r.context and not web then return end
    local label=r.context=="chapter" and L("Глава на один запрос") or r.context and L("Прочитанное на один запрос")
    if web then label=label and (label..L("  ·  Веб-поиск")) or L("Веб-поиск в этом чате") end
    return label
end
local function drawComposer(d,c,input,bottom,h)
    local y=(bottom-h)/c.s-30
    if d.books_empty then
        local top=d.books_empty
        if y>top then c:rect(0,top,c.w,y-top,c.bg) end
    end
    d.dialog_frame.dimen=Geom:new{x=0,y=c:px(y),w=c:px(c.w),h=bottom-c:px(y)}
    c:rect(0,y,c.w,c.h-y,c.bg)
    c:rule(0,y,c.w)
    local cy=bottom/c.s-42
    c:circle("attachments","plus",41,cy,d.books_more,{d=49,color=c.control})
    c:circle("send","send",c.w-41,cy,d.books_confirm,{primary=true,d=49})
    local frame=input._frame_textwidget
    frame.background=c.sheet frame.color=c.line frame.radius=c:px(24)
    local box=input.text_widget
    if box and box.text_widget then box=box.text_widget end
    if box and box.bgcolor~=c.sheet then
        box.bgcolor=c.sheet
        if box._updateLayout then box:_updateLayout() end
    end
    input:paintTo(c.bb,floor((c:px(c.w)-input:getSize().w)/2),c:px(y+14))
    d.books_hits=c.hits d.books_s=c.s
end
return function(A)
local V=A.Layer.views
function A.compose(s,r,text)
    if not A.ready(s) then return end
    local dialog
    local function close()
        r.draft=dialog:getInputText()
        if #r.turns==0 and not r.deleted then A.log.remember(s.owner,r) end
        M:close(dialog)
        if not s.closed then s:refresh() end
    end
    local function send()
        local value=util.trim(dialog:getInputText())
        if value=="" then s.owner:message(L("Введи вопрос."),1.5) return end
        close()
        A.send(s,r,value)
    end
    local function more()
        close()
        s:push("aiPlus",{chat=r})
    end
    dialog=Form:new{title=L("Сообщение"),input=text or r.draft or "",input_hint=L("Сообщение"),
        books_chat=drawComposer,books_empty=#r.turns==0 and ((r.quote and 248 or r.info and 238 or 138)+(attachment(s,r) and 63 or 0)) or nil,
        books_owner=s.owner,books_cancel=close,books_more=more,books_confirm=send,
        allow_newline=true,input_multiline=true,
        buttons={{{text=L("Отмена"),id="close",callback=close},{text=L("Отправить"),callback=send,is_enter_default=true}}}}
    M:show(dialog)
    dialog:onShowKeyboard()
    return dialog
end

function A.quote(c,r,top,act,hold)
    local h=88
    c:rect(23,top,c.w-46,h,c.sheet,21)
    c:rect(39,top+15,4,h-30,c.fg,2)
    local title=r.page and (L("Цитата · Страница ")..r.page) or L("Цитата")
    c:text(title,58,top+26,c.w-147,16,"bold",c.low)
    c:text(r.quote,58,top+58,c.w-147,20,"serif")
    c:icon(r.page and "bookOpen" or "doc",c.w-57,top+45,24)
    c:hit("quote",23,top,c.w-46,h,r.page and act or hold,hold)
    return top+h+22
end
local function heading(s,c,r)
    c:rect(0,0,c.w,c.h,c.bg)
    c:status()
    local m,provider=A.model(s.ui.assistant)
    c:circle("back","back",46,77,function() s:back() end,{color=c.sheet})
    c:circle("newChat","edit",c.w-46,77,function() A.openChat(s,nil,true) end,{color=c.sheet})
    c:circle("history","chats",c.w-109,77,s:go("aiHistory"),{color=c.sheet})
    local w=c.w-312
    local width=c:center(m,c.w/2-9,64,w-21,21,"bold")
    c:icon("down",c.w/2+width/2+7,64,16)
    local subtitle=r.label and (r.label.."  ·  "..provider) or provider
    c:center(subtitle,c.w/2,91,w+18,15,nil,c.low)
    c:hit("models",149,43,w,67,s:go("aiModels"),s:go("aiSettings"))
    c:rule(0,119,c.w)
    local y=138
    if r.info then
        y=A.bookInfo(s,c,r,y)
    elseif r.quote then
        y=A.quote(c,r,y,function() A.returnToPage(s,r) end,function() s:detail(L("Цитата"),r.quote) end)
    end
    local label=attachment(s,r)
    if label then
        c:rect(23,y,c.w-46,48,c.sheet,24)
        c:icon(r.context and "book" or "globe",54,y+24,21)
        c:text(label,79,y+24,c.w-178,17,"bold",c.low)
        c:hit("attachment",23,y,c.w-109,48,s:go("aiContext",{chat=r}))
        c:circle("removeAttachment","close",c.w-52,y+24,function()
            r.context,r.web=nil,false
            s:refresh()
        end,{d=36,size=18})
        y=y+63
    end
    return y
end

V.aiChat=function(s,c,f)
    local r=f.chat
    f.leave=f.leave or function() A.onChatLeave(s,r) end
    local top=heading(s,c,r)
    local bottom=c.h-124
    local a=s.ui.assistant
    local size=min(32,max(12,a.settings:readSetting("response_font_size",20)))
    local family=a.settings:readSetting("response_font_face","")
    local face=(family=="serif" or family=="Noto Serif") and "NotoSerif-Regular.ttf" or "cfont"
    if type(family)=="string" and family~="" then
        local ok,path=pcall(function() return require("document/credocument"):engineInit().getFontFaceFilenameAndFaceIndex(family,false,false) end)
        if ok and path and path~="" then face=path end
    end
    local key=table.concat({c.w,c.h,c.s,top,#r.turns,size,face},"-")
    if not f.layout or f.key~=key then
        local following=not f.layout or f.page==f.pages or f.last
        f.layout=layout(c,r,bottom-top,size,face)
        f.pages=#f.layout
        f.page=following and f.pages or min(f.page,f.pages)
        f.key=key f.last=nil
    end
    local first=f.layout[f.page]
    if #r.turns==0 then
        local center=top+(bottom-top)*.43
        c:disc(c.w/2,center-40,78,c.sheet)
        c:icon("sparkles",c.w/2,center-40,39)
        c:center(r.quote and L("Вопрос о цитате") or r.info and L("Вопрос о книге") or L("Новый диалог"),c.w/2,center+34,c.w-54,29,"display")
        local hint=r.quote and L("К вопросу будет приложен выделенный текст.") or
            r.info and L("К вопросу добавятся только название и автор.") or
            s.owner.document and L("Спроси о книге или добавь контекст через «+».") or
            L("Задай вопрос или выбери книгу через «+».")
        c:paragraph(hint,51,center+84,c.w-102,18,nil,c.low,"center",2)
    else
        for _,b in ipairs(first) do
            local x,y=bubble(c,r,b,top,size,face)
            local function actions() s:push("aiMessage",{chat=r,index=b.idx}) end
            c:hit("message:"..b.idx,x-7,y,b.w+14,b.h,function()
                local message=r.turns[b.idx]
                if message.cards then s:push("aiCards",{cards=message.cards})
                else A.fullText(s,r,b.idx) end
            end,actions)
        end
    end
    if f.pages>1 then
        s:pager(c,f,22,c.h-105,c.w-44)
    elseif #r.turns>0 then
        local answer=r.turns[#r.turns]
        local suggestions=A.suggestions(answer)
        if #suggestions>0 and a.settings:isTrue("auto_prompt_suggest") then
            c:pill("suggestions",L("Что ещё спросить"),c.w/2-117,c.h-124,234,40,s:go("aiSuggestions",{chat=r}),{size=16,color=c.sheet})
        end
    end
    local cy=c.h-48
    c:circle("plus","plus",47,cy,s:go("aiPlus",{chat=r}),{d=55,color=c.sheet,hold=s:go("aiSettings")})
    c:rect(87,cy-29,c.w-108,58,c.sheet,29)
    c:border(87,cy-29,c.w-108,58,c.line,29)
    local value=r.draft and r.draft:find("%S") and r.draft
    c:text(value or L("Сообщение"),
        108,cy,c.w-213,20,nil,value and c.fg or c.low)
    c:hit("input",87,cy-29,c.w-175,58,function() A.compose(s,r) end)
    c:circle("send","send",c.w-52,cy,function()
        if value then A.send(s,r,value) else A.compose(s,r) end
    end,{d=46,primary=true})
    f.swipe=function(dir)
        if dir=="north" or dir=="west" then s:paginate(1) return true end
        if dir=="south" then s:paginate(-1) return true end
    end
end

V.aiStream=function(s,c,f)
    c:rect(0,0,c.w,c.h,c.bg) c:status()
    c:icon("sparkles",46,77,30)
    c:center(f.model,c.w/2,67,c.w-183,21,"bold")
    c:center(f.provider,c.w/2,94,c.w-154,15,nil,c.low)
    c:circle("cancel","close",c.w-46,77,f.cancel,{color=c.sheet})
    c:rule(0,119,c.w)
    local y=142
    if f.title~="" then
        c:rect(c.w*.21,y,c.w*.79-24,62,c:shade(c.night and 61 or 33),26)
        c:text(f.title,c.w*.21+20,y+31,c.w*.79-62,19,nil,c:shade(255))
        y=y+86
    end
    local width=c.w-112
    local h=min(c.h-y-116,f.large and 370 or 194)
    local count=max(1,floor((h-74)/26))
    local function content(ctx)
        ctx:rect(24,y,width,h,ctx.sheet,26)
        local label=f.phase=="answer" and L("Пишет ответ") or f.phase=="reasoning" and L("Обдумывает вопрос") or L("Готовит ответ")
        ctx:text(label,48,y+31,width-44,18,"bold",ctx.low)
        if f.text=="" then
            for i=1,3 do ctx:disc(34+i*22,y+76,11,ctx.low) end
        else
            -- A bounded suffix keeps long streams cheap to repaint.
            local text=f.text
            if #text>5000 then
                if f.automatic then text=text:sub(-5000):gsub("^[\128-\191]+","")
                else text=text:sub(1,5000):gsub("[\192-\255][\128-\191]*$","") end
            end
            local parts=lines(ctx,screenText(text),width-48,19)
            local first=f.automatic and max(1,#parts-count+1) or 1
            for i=first,min(#parts,first+count-1) do
                ctx:text(parts[i].text,48,y+72+(i-first)*26,width-45,19)
            end
        end
    end
    content(c)
    local w=(c.w-60)/2
    local function scroll(ctx)
        ctx:rect(22,ctx.h-82,w,57,ctx.control,28)
        ctx:center(f.automatic and L("Автопрокрутка вкл.") or L("Автопрокрутка выкл."),22+w/2,ctx.h-54,w-26,18,"bold")
    end
    scroll(c)
    c:hit("scroll",22,c.h-82,w,57,function()
        f.scroll()
        s:patch(21,c.h-84,w+2,61,scroll)
    end)
    c:pill("stop",L("Остановить"),38+w,c.h-82,w,57,f.cancel,{icon="stop",primary=true})
    f.redraw=function() s:patch(21,y-1,width+6,h+2,content) end
end
end
