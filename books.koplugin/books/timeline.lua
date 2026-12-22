-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Long-term history and individual days use Statistics' database methods.
-- Calendar dates are advanced as local dates, including at DST boundaries.
local M=require("ui/uimanager")
local floor,min,max=math.floor,math.min,math.max
local weekdays={L("Вс"),L("Пн"),L("Вт"),L("Ср"),L("Чт"),L("Пт"),L("Сб")}
local months={L("Январь"),L("Февраль"),L("Март"),L("Апрель"),L("Май"),L("Июнь"),L("Июль"),L("Август"),L("Сентябрь"),L("Октябрь"),L("Ноябрь"),L("Декабрь")}
local function date(ts,delta,month,first)
    local d=os.date("*t",ts)
    return os.time{year=d.year,month=d.month+(month or 0),day=(first and 1 or d.day)+(delta or 0),hour=12}
end
local function dayBegin(ts,settings)
    local d=os.date("*t",ts)
    return os.time{year=d.year,month=d.month,day=d.day,hour=settings.calendar_day_start_hour or 0,
        min=settings.calendar_day_start_minute or 0,sec=0}
end
local function today(settings)
    local now=os.time()
    return date(now,now<dayBegin(now,settings) and -1 or 0)
end
local function header(s,c,f,title,center,move,prior,next_day,extra)
    local y=s:sheet(c,f,title,{right=extra})
    c:center(center,c.w/2,y+32,c.w-177,26,"display")
    if prior then c:circle("earlier","back",53,y+31,function() move(-1) end) end
    if next_day then c:circle("later","next",c.w-53,y+31,function() move(1) end) end
    f.swipe=function(dir)
        if dir=="east" or dir=="west" then
            if dir=="east" and prior then move(-1)
            elseif dir=="west" and next_day then move(1) end
            return true
        end
    end
    return y+78
end
local function histogram(c,hours,x,y,w,h,ink)
    local unit=w/24
    c:rule(x,y+h,w)
    for i=1,24 do
        local value=hours and tonumber(hours[i])
        if value and value>0 then
            local height=max(1.5,min(1,value)*h)
            c:rect(x+(i-1)*unit,y+h-height,max(1,unit*.8),height,ink,unit*.15)
        end
    end
end

return function(Layer)
local V=Layer.views
V.fullCalendar=function(s,c,f)
    local stat=s.ui.statistics
    local settings=stat.settings
    local now=date(os.time(),0,0,true)
    f.first=f.first or date(stat:getFirstTimestamp() or os.time(),0,0,true)
    f.month=f.month or now
    local function gotoMonth(target)
        f.month=target
        s:refresh()
    end
    if f.loaded~=f.month then
        local key=os.date("%Y-%m",f.month)
        f.hours=settings.calendar_show_histogram and stat:getReadingRatioPerHourByDay(key) or nil
        f.titles=stat:getReadBookByDay(key)
        f.loaded=f.month
    end
    local d=os.date("*t",f.month)
    local y=header(s,c,f,L("История чтения"),months[d.month].." "..d.year,
        function(by) gotoMonth(date(f.month,0,by,true)) end,
        f.month>f.first,f.month<now or settings.calendar_browse_future_months,
        function(x,cy) c:circle("day","clock",x,cy,s:go("timeline")) end)
    local origin=settings.calendar_start_day_of_week or 2
    local skip=(d.wday-origin+7)%7
    local count=os.date("*t",date(f.month,-1,1,true)).day
    local columns=(c.w-44)/7
    local height=(c.h-y-104)/6
    local limit=math.min(settings.calendar_nb_book_spans or 3,max(1,floor((height-(f.hours and 46 or 32))/15)))
    for i=0,6 do
        c:center(weekdays[(origin+i-1)%7+1],22+(i+.5)*columns,y+10,columns,16,"bold",c.low)
    end
    local current=date(os.time())
    for i=1,count do
        local day=date(f.month,i-1)
        local key=os.date("%Y-%m-%d",day)
        local index=skip+i-1
        local x,top=22+(index%7)*columns+2,y+29+floor(index/7)*height
        local w,h=columns-4,height-4
        local books=f.titles[key] or {}
        c:rect(x,top,w,h,#books>0 and c.control or c.block,13)
        if day==current then c:border(x,top,w,h,c.fg,13,2) end
        c:text(i,x+8,top+14,w-14,16,"bold",day>current and c.disabled or c.fg)
        if height>63 and #books>limit then c:text("+"..(#books-limit),x+w-39,top+14,31,13,"bold",c.low,"right") end
        if height>63 then
            for n=1,min(limit,#books) do
                c:text(books[n].title,x+6,top+33+(n-1)*15,w-12,13)
            end
        elseif #books>0 then c:text(#books,x+w-32,top+14,23,14,"bold",c.low,"right") end
        if f.hours and f.hours[key] then histogram(c,f.hours[key],x+7,top+h-16,w-14,10,c.fg) end
        if day<=current then
            c:hit("day:"..i,x,top,w,h,function()
                s:push("timeline",{date=day,leave=function() f.loaded=nil end})
            end)
        end
    end
    local w=(c.w-60)/2
    c:pill("oldest",L("В начало"),22,c.h-64,w,49,function() gotoMonth(f.first) end)
    c:pill("today",L("Текущий месяц"),38+w,c.h-64,w,49,function() gotoMonth(now) end,{primary=true})
end

local function intervals(f)
    local hours,seconds={},0
    for _,book in ipairs(f.books) do
        if book.checked then
            seconds=seconds+book.duration
            for _,p in ipairs(book.periods or {}) do
                for i=max(0,floor(p.start/3600)),min(23,floor(p.finish/3600)) do
                    local n=min((i+1)*3600,p.finish)-max(i*3600,p.start)
                    hours[i+1]=(hours[i+1] or 0)+n/3600
                end
            end
        end
    end
    return hours,seconds
end
local function summary(sec)
    if sec<60 then return sec..L(" с") end
    if sec<3600 then return floor(sec/60)..L(" мин") end
    return floor(sec/3600)..L(" ч ")..floor(sec%3600/60)..L(" мин")
end
V.timeline=function(s,c,f)
    local stat=s.ui.statistics
    local settings=stat.settings
    f.date=f.date or today(settings)
    if f.loaded~=f.date then
        f.start=dayBegin(f.date,settings)
        local periods=stat:getReadingDurationBySecond(f.start)
        -- The upstream query adds 1 to its lower bound and includes both
        -- endpoints. Use local midnight (or the user's chosen hour) exactly
        -- once, including on a 23- or 25-hour day.
        f.last=dayBegin(date(f.date,1),settings)-1
        f.books=stat:getBooksFromPeriod(f.start-1,f.last)
        for _,book in ipairs(f.books) do
            local spans=periods[book.book_id]
            book.periods=spans and spans.periods or {}
            book.checked=true
        end
        table.sort(f.books,function(a,b) return a.duration>b.duration end)
        f.loaded=f.date
        f.page=1
    end
    local function move(by)
        f.date=date(f.date,by)
        s:refresh()
    end
    f.first=f.first or date(stat:getFirstTimestamp() or f.date,0,0,true)
    local y=header(s,c,f,L("Чтение за день"),os.date("%d.%m.%Y",f.date),move,
        f.date>f.first,f.date<date(os.time()),function(x,cy)
            c:circle("today","clock",x,cy,function() f.date=today(settings) s:refresh() end)
        end)
    local hours,seconds=intervals(f)
    f.seconds=seconds
    local compact=c.h<770
    local h=compact and 65 or 118
    c:rect(22,y,c.w-44,h+132,c.block,24)
    c:center(summary(seconds),c.w/2,y+36,c.w-80,31,"display")
    local w=c.w-105
    histogram(c,hours,52,y+80,w,h,c.fg)
    for i=0,4 do
        c:center(os.date("%H:%M",f.start+i*21600),52+w*i/4,y+102+h,69,14,nil,c.low)
    end
    if #f.books==0 then
        c:empty("book",L("Нет записей"),L("В этот день чтение не зарегистрировано."),y+h+213)
        return
    end
    local rows={}
    for _,book in ipairs(f.books) do
        local function detail()
            s:push("dayBook",{book=book,source=f})
        end
        rows[#rows+1]={book[1],function(x)
            if x and x>=c.w-114 then book.checked=not book.checked s:refresh()
            else detail() end
        end,"book",id="book:"..book.book_id,sub=book[2],check=book.checked,hold=detail}
    end
    s:rows(c,f,rows,y+h+149)
end
V.dayBook=function(s,c,f)
    local book=f.book
    local day=f.source
    local stat=s.ui.statistics
    local rows={{L("Статистика книги"),function()
        stat.kv=require("ui/widget/keyvaluepage"):new{
            title=book[1],kv_pairs=stat:getBookStat(book.book_id),value_align="right",single_page=true,
            close_callback=function() stat.kv=nil end,
        }
        M:show(stat.kv)
    end,"chart",id="report",sep=true}}
    for i,v in ipairs(book.periods) do
        rows[#rows+1]={os.date("%H:%M",day.start+v.start).." – "..os.date("%H:%M",day.start+v.finish),
            nil,"clock",summary(v.finish-v.start),id="period:"..i}
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("Сбросить статистику за день"),function()
        stat:resetStatsForBookForPeriod(book.book_id,day.start,day.last,os.date("%d.%m.%Y",day.date),function()
            day.loaded=nil
            for _,frame in ipairs(s.stack) do
                if frame.name=="statistics" then frame.days=nil end
                if frame.name=="fullCalendar" then frame.loaded=nil end
            end
            if not s.closed and s:f()==f then s:back() end
        end)
    end,"trash",id="reset"}
    local y=s:sheet(c,f,L("Сеансы чтения"))
    c:text(book[1],28,y+27,c.w-56,24,"display")
    c:text(os.date("%d.%m.%Y",day.date).." · "..book[2],28,y+64,c.w-56,17,nil,c.low)
    s:rows(c,f,rows,y+102)
end
end
