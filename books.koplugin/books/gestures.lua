-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Use Gestures:genMenu rather than editing gestures.lua directly. This keeps
-- multi-action order, profile inheritance, conditions and reset semantics.
local Dispatcher=require("dispatcher")
local Catalog=require("books/catalog")
local Device=require("device")
local corners={
    {L("Левый верхний угол"),"tap_top_left_corner","hold_top_left_corner"},
    {L("Правый верхний угол"),"tap_top_right_corner","hold_top_right_corner"},
    {L("Левый нижний угол"),"tap_left_bottom_corner","hold_bottom_left_corner"},
    {L("Правый нижний угол"),"tap_right_bottom_corner","hold_bottom_right_corner"},
}
local function zone(g,c)
    local item=g:genSubItem(c)
    return not item.enabled_func or item.enabled_func()
end
return function(Layer)
local V=Layer.views
function Layer:gesturesMenu()
    local g=self.ui.gestures
    if g and g.genMenu and g.genSubItem then self:push("gestures")
    else self:command("gesture_manager") end
end
V.gestures=function(s,c,f)
    local g=s.ui.gestures
    local y=s:sheet(c,f,L("Жесты"),{right=function(x,cy)
        c:circle("more","more",x,cy,function() s:command("gesture_manager") end)
    end})
    f.kind=f.kind or 2
    local w=c.w-44
    local span=(w-8)/2
    c:rect(22,y,w,54,c.control,27)
    for i,label in ipairs({L("Касание"),L("Удержание")}) do
        local x=26+(i-1)*span
        if i+1==f.kind then c:rect(x,y+4,span,46,c.block,24) end
        c:center(label,x+span/2,y+27,span,18,i+1==f.kind and "bold" or nil)
        c:hit("kind:"..i,x,y,span,54,function() f.kind=i+1 f.page=1 s:refresh() end)
    end
    y=y+72
    local h=c.h<770 and 85 or 111
    for i,corner in ipairs(corners) do
        local id=corner[f.kind]
        local active=zone(g,id)
        local x=22+((i-1)%2)*(w+12)/2
        local width=(w-12)/2
        local top=y+math.floor((i-1)/2)*(h+12)
        local ink=active and c.fg or c.disabled
        c:rect(x,top,width,h,c.block,22)
        local lx=i%2==1 and x+18 or x+width-38
        local ly=i<=2 and top+15 or top+h-34
        c:rect(lx,i<=2 and ly or ly+16,20,3,ink,1.5)
        c:rect(i%2==1 and lx or lx+17,ly,3,19,ink,1.5)
        c:center(corner[1],x+width/2,top+h*.40,width-61,17,"bold",ink)
        local label=active and Dispatcher:menuTextFunc(g.gestures[id]) or L("Только при чтении")
        c:center(label,x+width/2,top+h*.67,width-73,16,nil,c.low)
        c:hit(id,x,top,width,h,function()
            if not active then s.owner:message(L("Эта зона настраивается в открытой книге."),2) return end
            s:push("assign",{title=corner[1],key=id,items=g:genMenu(id)})
        end)
    end
    y=y+2*h+27
    local rows={}
    if s.owner.document then rows[#rows+1]={L("Зоны касания"),s:go("tapzones"),"hand",id="tapzones"} end
    local item=s:find("gesture_manager")
    if item then
        for i,sub in ipairs(item.sub_item_table or {}) do
            if i~=4 and i~=5 then
                local row=s:menuRow(sub,item.sub_item_table)
                row.id="gestures:"..i
                rows[#rows+1]=row
            end
        end
    end
    rows[#rows+1]=s:commandRow("gesture_overview",L("Все назначения"),"list")
    rows[#rows+1]=s:commandRow("gesture_intervals",L("Интервалы касаний"),"clock")
    s:rows(c,f,rows,y)
end
V.assign=function(s,c,f)
    local y=s:sheet(c,f,f.title,{right=function(x,cy)
        c:circle("done","check",x,cy,function() s.ui.gestures:onFlushSettings() s:back() end,{primary=true})
    end})
    local chosen=s.ui.gestures.gestures[f.key]
    c:text(Dispatcher:menuTextFunc(chosen),29,y+20,c.w-66,18,"bold")
    c:rect(22,y+51,c.w-44,52,c.control,26)
    c:icon("search",50,y+77,22)
    c:text(f.q and f.q~="" and f.q or L("Поиск действия"),78,y+77,c.w-160,18,nil,c.low)
    c:hit("findAction",22,y+51,c.w-44,52,function()
        s:input(L("Поиск действия"),f.q,function(q) f.q=q f.page=1 s:refresh() end,{empty=true,ok=L("Найти")})
    end)
    local rows={}
    if f.q and f.q~="" then
        c:circle("clear","close",c.w-50,y+77,function() f.q=nil f.page=1 s:refresh() end,{d=42,size=17})
        local term=Catalog.norm(f.q)
        for _,group in ipairs(f.items) do
            if group.sub_item_table then
                for _,item in ipairs(group.sub_item_table) do
                    local row=s:menuRow(item,group.sub_item_table)
                    if Catalog.norm(row[1]):find(term,1,true) then
                        row.sub=group.text rows[#rows+1]=row
                    end
                end
            end
        end
        if #rows==0 then c:empty("search",L("Действие не найдено"),L("Попробуй другое название."),y+147) end
    else rows=s:treeRows(f.items) end
    s:rows(c,f,rows,y+121)
end
V.tapzones=function(s,c,f)
    local y=s:sheet(c,f,L("Зоны касания"))
    local forward,backward=s.ui.view:getTapZones()
    local h=c.h<770 and 202 or 302
    local x,width=22,c.w-44
    c:rect(x,y,width,h,c.block,24)
    local function box(zone,label)
        local cx=x+(zone.ratio_x+zone.ratio_w/2)*width
        local cy=y+(zone.ratio_y+zone.ratio_h/2)*h
        local w=zone.ratio_w*width-10
        c:rect(cx-w/2,cy-zone.ratio_h*h/2+5,w,zone.ratio_h*h-10,c.control,18)
        if zone.ratio_w>.80 then
            cy=cy<y+h/2 and y+h*.18 or y+h*.82
        else
            cx=zone.ratio_x>.10 and x+width*.85 or x+width*.15
        end
        c:center(label,cx,cy,math.max(1,math.min(w-18,width*.24)),18,"bold")
    end
    box(forward,L("Вперёд")) box(backward,L("Назад"))
    local center=s.owner:get("center",42)
    c:rect(c.w/2-width*center/200,y+h/2-31,width*center/100,62,c.fg,24)
    c:center(L("Панели"),c.w/2,y+h/2,width*center/100-8,18,"bold",c.rev)
    local function size()
        local rows={}
        for _,n in ipairs({25,32,42,50,60}) do
            rows[#rows+1]={n.." %",function() s.owner:save("center",n) s:back() end,
                radio=true,check=n==center,id="width:"..n}
        end
        s:push("rows",{title=L("Ширина центральной зоны"),rows=rows,opts={floating=true,y=c.h-438}})
    end
    local rows={
        {L("Ширина центральной зоны"),size,"hand",center.." %",id="centerWidth"},
        {L("Обратный порядок чтения"),function() s.owner:emit("ToggleReadingOrder") s:refresh() end,
            check=not not s.ui.view.inverse_reading_order,id="inverse"},
        {L("Свайп вниз"),nil,"down",L("Пункт управления"),id="edge"},
        {L("Свайп от нижнего края вверх"),nil,"up",L("На главную"),id="homeGesture"},
        s:commandRow("page_turns",L("Настройки перелистывания"),"paper"),
        s:commandRow("taps_and_gestures",L("Касания и жесты KOReader"),"hand"),
    }
    s:rows(c,f,rows,y+h+19)
end
end
