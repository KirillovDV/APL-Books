-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Aggregate the same day-level totals that the Statistics plugin exposes to
-- its calendar. File completion comes from summary.status and summary.modified.
local BookList=require("ui/widget/booklist")
local M=require("ui/uimanager")
local History=require("readhistory")
local weekdays={L("Вс"),L("Пн"),L("Вт"),L("Ср"),L("Чт"),L("Пт"),L("Сб")}
local months={L("Январь"),L("Февраль"),L("Март"),L("Апрель"),L("Май"),L("Июнь"),L("Июль"),L("Август"),L("Сентябрь"),L("Октябрь"),L("Ноябрь"),L("Декабрь")}
local function stamp(offset,month)
    local d=os.date("*t")
    d.hour,d.min,d.sec,d.isdst=12,0,0,nil
    if month then d.day=1 d.month=d.month+month end
    d.day=d.day+(offset or 0)
    return os.time(d)
end
local function countFinished(s,f)
    local year=os.date("%Y")
    local files=s.owner.document and History.hist or s.owner:catalog().books
    local nextFile,count,seen=1,0,{}
    local function scan()
        if s.closed or s.owner.dead then return end
        for i=nextFile,math.min(nextFile+15,#files) do
            local file=files[i].file
            if file and not seen[file] and not files[i].dim and BookList.getBookStatus(file)=="complete" then
                seen[file]=true
                local summary=BookList.getDocSettings(file):readSetting("summary") or {}
                if tostring(summary.modified):sub(1,4)==year then count=count+1 end
            end
        end
        nextFile=nextFile+16
        if nextFile>#files then f.finished=count s:refresh() else M:scheduleIn(.06,scan) end
    end
    f.leave=function() M:unschedule(scan) end
    M:scheduleIn(.06,scan)
end
local function calendar(s,f)
    if f.days then return end
    local stat=s.ui.statistics
    f.days,f.streak,f.seconds,f.pagesToday={},0,0,0
    if f.name=="statistics" then countFinished(s,f) end
    if not stat then return end
    local ok,raw=pcall(stat.getReadingProgressStats,stat,370)
    if not ok then return end
    for _,v in ipairs(raw or {}) do
        if v[3] then f.days[v[3]]={duration=v[2],pages=v[1]} end
    end
    local today=f.days[os.date("%Y-%m-%d")]
    if today then f.seconds=today.duration f.pagesToday=today.pages end
    for i=today and 0 or 1,369 do
        if not f.days[os.date("%Y-%m-%d",stamp(-i))] then break end
        f.streak=f.streak+1
    end
    f.enabled=not stat.settings or stat.settings.is_enabled
end
local function period(f)
    local bins={}
    local count=f.period==3 and 12 or f.period==2 and 30 or 7
    for i=1,count do
        local t=f.period==3 and stamp(0,i-count) or stamp(i-count)
        local label=f.period==3 and os.date("%m",t) or f.period==2 and os.date("%d",t)
            or weekdays[tonumber(os.date("%w",t))+1]
        local key=os.date(f.period==3 and "%Y-%m" or "%Y-%m-%d",t)
        local duration=0
        if f.period==3 then
            for date,day in pairs(f.days) do if date:sub(1,7)==key then duration=duration+day.duration end end
        else duration=f.days[key] and f.days[key].duration or 0 end
        bins[i]={label=label,duration=duration}
    end
    return bins
end
local function chart(s,c,f,y,height)
    local bins=period(f)
    local peak=60
    for _,v in ipairs(bins) do peak=math.max(peak,v.duration) end
    local width=(c.w-44)/#bins
    local w=math.min(39,width*.62)
    for i,v in ipairs(bins) do
        local x=22+(i-.5)*width
        local h=math.max(3,height*v.duration/peak)
        c:rect(x-w/2,y+height-h,w,h,v.duration>0 and c.fg or c.line,math.min(7,w/2))
        if #bins<20 then
            c:center(math.floor(v.duration/60),x,y+height-h-16,width,15,"bold")
        end
        if #bins<20 or i==1 or i%5==0 then c:center(v.label,x,y+height+21,39,15,nil,c.low) end
    end
    c:rule(22,y+height,c.w-44)
    c:hit("chart",22,y-29,c.w-44,height+68,s:go("calendar",{days=f.days,single=f.name=="statbook"}))
end
local function gauge(c,cx,y,r,value)
    local n=math.ceil(math.pi*r/1.6)
    for i=0,n do
        local angle=math.pi*i/n
        c:disc(cx-r*math.cos(angle),y-r*math.sin(angle),9,i/n<value and c.fg or c.control)
    end
end

return function(Layer)
local V=Layer.views
local function bookStats(s)
    local original=s.owner.details_commands and s.owner.details_commands.bookStats
    if original then return original() end
    return s.ui.statistics:onShowBookStats()
end
local function history(s,name)
    return function()
        if s.ui.document then s.ui.statistics:insertDB() end
        s:push(name)
    end
end
V.statistics=function(s,c,f)
    calendar(s,f)
    local stat=s.ui.statistics
    local y=s:sheet(c,f,L("Цели чтения"),{serif=true,size=26,right=function(x,cy)
        c:circle("statMenu","list",x,cy,s:go("statMenu",{stats=f}))
    end})
    local compact=c.h<770
    local goal=s.owner:get("goal",20)
    local r=compact and 101 or 164
    local baseline=y+r+12
    gauge(c,c.w/2,baseline,r,f.seconds/(goal*60))
    c:center(L("Сегодня"),c.w/2,baseline-r*.70,240,17,"bold")
    c:center(string.format("%d:%02d",math.floor(f.seconds/60),f.seconds%60),c.w/2,baseline-r*.38,300,compact and 31 or 41,"display")
    c:center(L("из ")..goal..L(" мин  ›"),c.w/2,baseline-9,240,17,"bold",c.low)
    c:hit("goal",c.w/2-r,y,r*2,r+13,s:go("goal"))
    local data=s.owner:catalog()
    local b=data.history[1] or data.books[1]
    local function resume()
        if s.owner.document then s:close()
        elseif b then s.owner:read(b.file)
        else s:root("library") end
    end
    local label=(s.owner.document or (b and b.opened)) and L("Продолжить чтение") or b and L("Начать чтение") or L("Открыть библиотеку")
    c:pill("resume",label,22,baseline+17,c.w-44,51,resume,{primary=true})
    y=baseline+(compact and 79 or 93)
    f.period=f.period or 1
    local w=(c.w-52)/3
    c:rect(22,y,c.w-44,49,c.control,25)
    for i,name in ipairs({L("Неделя"),L("Месяц"),L("Год")}) do
        local x=26+(i-1)*w
        if i==f.period then c:rect(x,y+4,w,41,c.block,21) end
        c:center(name,x+w/2,y+25,w,17,i==f.period and "bold" or "body")
        c:hit("period:"..i,x,y,w,49,function() f.period=i s:refresh() end)
    end
    local height=compact and 53 or math.min(124,c.h-742)
    if f.enabled then chart(s,c,f,y+90,height)
    else
        c:paragraph(L("Включи статистику в меню, чтобы видеть время чтения."),35,y+99+height/2,c.w-70,19,nil,c.low,"center",2)
    end
    local complete=f.finished and (f.finished..L(" из ")..s.owner:get("yeargoal",12)) or "…"
    local rows={
        {L("Серия"),s:go("calendar",{days=f.days}),nil,f.streak..L(" дн."),id="calendar",arrow=false},
        {L("Страниц за сегодня"),stat and history(s,"timeline"),nil,f.pagesToday,arrow=false,id="today"},
        {L("Прочитано за год"),s:go("yeargoal"),nil,complete,arrow=false,id="yeargoal",
            hold=function() s.owner:message(L("По дате изменения статуса «Прочитано» в библиотеке или текущей истории.")) end},
    }
    for _,row in ipairs(rows) do row.h=compact and 48 or 55 end
    if compact then
        -- On a wide screen all three numbers fit on the same line.
        local width=(c.w-68)/3
        for i,row in ipairs(rows) do
            local x=22+(i-1)*(width+12)
            c:rect(x,c.h-85,width,69,c.block,20)
            c:center(row[1],x+width/2,c.h-66,width-8,16,nil,c.low)
            c:center(row[4],x+width/2,c.h-38,width-8,20,"bold")
            c:hit(row.id,x,c.h-85,width,69,row[2],row.hold)
        end
    else s:rows(c,f,rows,y+height+138) end
end
-- Never guess which edition a reading session belongs to. The Statistics
-- plugin keys the active book by title, author and a saved document checksum.
local function openStats()
    return require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir().."/statistics.sqlite3")
end
local function estimate(stat,id,remaining)
    local pages,seconds=stat:getPageTimeTotalStats(id)
    if pages>0 and seconds>0 and remaining>0 then
        return math.max(1,math.ceil(remaining*seconds/pages/60))
    end
end
function Layer:minutesLeft(b)
    local stat=self.ui.statistics
    if not b.opened or b.done or not b.pages or not stat or not stat.settings.is_enabled then return end
    if b.estimated then return b.minutes end
    b.estimated=true
    local settings=BookList.getDocSettings(b.file)
    local sum=settings and settings:readSetting("partial_md5_checksum")
    if not sum then return end
    local props=settings:readSetting("stats") or {}
    local conn=openStats()
    local stmt=conn:prepare("SELECT id FROM book WHERE title=? AND authors=? AND md5=? LIMIT 1")
    local result=stmt:bind(props.title or b.title,props.authors or (b.author~="" and b.author or "N/A"),sum):step()
    stmt:close()
    conn:close()
    if result then b.minutes=estimate(stat,tonumber(result[1]),b.pages*(1-b.ratio)) end
    return b.minutes
end
V.statbook=function(s,c,f)
    local stat=s.ui.statistics
    if not f.summary then
        f.book=s:currentBook()
        f.summary=stat:getStatsBookStatus() or {time=0,days=0,pages=0}
        f.days={}
        if stat.id_curr_book then
            local conn=openStats()
            local stmt=conn:prepare([[
                SELECT date(start_time,'unixepoch','localtime'), count(DISTINCT page), sum(duration)
                FROM page_stat WHERE id_book=? GROUP BY 1 ORDER BY 1 DESC LIMIT 366
            ]])
            local result,count=stmt:bind(stat.id_curr_book):resultset("i")
            stmt:close()
            conn:close()
            for i=1,count do f.days[result[1][i]]={pages=tonumber(result[2][i]),duration=tonumber(result[3][i])} end
            f.minutes=estimate(stat,stat.id_curr_book,f.book.pages-s.ui:getCurrentPage())
        end
    end
    local y=s:sheet(c,f,L("Статистика книги"),{right=function(x,cy)
        c:circle("more","more",x,cy,function() bookStats(s) end)
    end})
    local b=f.book
    local compact=c.h<770
    local width=compact and 75 or 108
    local x=47+width
    s.owner:catalog():cover(c,b,25,y,width)
    c:hit("image",25,y,width,width*1.5,function() s:viewCover(b) end)
    c:text(b.title,x,y+23,c.w-x-35,25,"display")
    c:text(b.author,x,y+59,c.w-x-35,18,nil,c.low)
    c:bar(x,y+85,c.w-x-31,5,b.ratio)
    if not compact then
        c:text(s.ui:getCurrentPage()..L(" из ")..b.pages,x,y+119,c.w-x-37,17,"bold",c.low)
    end
    y=y+width*1.5+33
    c:text(L("Неделя, мин"),25,y,c.w-54,19,"bold")
    local height=compact and 57 or 112
    chart(s,c,f,y+49,height)
    local rows={
        {L("Время чтения"),nil,nil,string.format(L("%d ч %02d мин"),math.floor(f.summary.time/3600),math.floor(f.summary.time/60)%60)},
        {L("Прочитано страниц"),nil,nil,f.summary.pages},
        {L("Дней чтения"),s:go("calendar",{days=f.days,single=true}),"clock",f.summary.days,id="calendar"},
        {L("Осталось"),nil,nil,f.minutes and ("≈ "..f.minutes..L(" мин")) or "—"},
        {L("Подробная статистика"),function() bookStats(s) end,"chart",id="nativeStats"},
    }
    s:rows(c,f,rows,y+height+101)
end
V.statMenu=function(s,c,f)
    local stat=s.ui.statistics
    local rows={
        {L("Цель на сегодня"),s:go("goal"),"clock",s.owner:get("goal",20)..L(" мин"),id="goal"},
        {L("Цель на год"),s:go("yeargoal"),"book",s.owner:get("yeargoal",12),id="yeargoal",sep=true},
        {L("Календарь"),s:go("calendar",{days=f.stats.days}),"grid",id="calendar"},
    }
    if stat then
        if s.owner.document and stat:isEnabled() then
            rows[#rows+1]={L("Об этой книге"),s:go("statbook"),"book",id="statbook",hold=function() bookStats(s) end}
        end
        rows[#rows+1]={L("Периоды чтения"),function() stat:onShowTimeRange() end,"chart",id="periods"}
        rows[#rows+1]={L("Подробный календарь"),history(s,"fullCalendar"),"grid",id="fullCalendar"}
    end
    rows[#rows+1]=s:commandRow("statistics",L("Параметры статистики"),"tools")
    s:groupSheet(c,f,L("Статистика"),rows,{floating=true,y=c.h-465-60*(#rows-5)})
end
local function dateCaption(days,month,day)
    local v=days[os.date("%Y-%m-%d",stamp(day-1,month))]
    return day.." · "..math.floor((v and v.duration or 0)/60)..L(" мин · ")..(v and v.pages or 0)..L(" стр.")
end
V.calendar=function(s,c,f)
    local stat=s.ui.statistics
    if not f.days then calendar(s,f) end
    local picking=f.name=="datepick"
    local heading=picking and L("Выбор даты") or f.single and L("Календарь книги") or L("Календарь чтения")
    local y=s:sheet(c,f,heading,{right=stat and not f.single and not picking and function(x,cy)
        c:circle("details","more",x,cy,history(s,"fullCalendar"))
    end})
    f.month=f.month or 0
    local t=stamp(0,f.month)
    local month=tonumber(os.date("%m",t))
    c:center(months[month].." "..os.date("%Y",t),c.w/2,y+32,c.w-205,27,"display")
    if not picking then
        c:icon("down",c.w/2+132,y+32,17)
        c:hit("pickDate",c.w/2-154,y+5,308,54,function()
            s:push("datepick",{month=f.month,day=f.day or (f.month==0 and tonumber(os.date("%d")) or 1),target=f,days=f.days})
        end)
    end
    local function change(n)
        f.month=math.max(-11,math.min(0,f.month+n))
        f.day=picking and math.min(f.day,tonumber(os.date("%d",stamp(-1,f.month+1)))) or nil
        s:refresh()
    end
    f.navigate=change
    if f.month>-11 then c:circle("prevMonth","back",56,y+32,function() change(-1) end) end
    if f.month<0 then c:circle("nextMonth","next",c.w-56,y+32,function() change(1) end) end
    local width=(c.w-54)/7
    local size=math.min(width,math.floor((c.h-y-(picking and 218 or 176))/6))
    local start=(tonumber(os.date("%w",t))+6)%7
    local count=tonumber(os.date("%d",stamp(-1,f.month+1)))
    local total=0
    for i=1,7 do c:center(weekdays[i%7+1],27+(i-.5)*width,y+95,width,17,nil,c.low) end
    for day=1,count do
        local index=start+day-1
        local x=27+(index%7+.5)*width
        local cy=y+119+(math.floor(index/7)+.5)*size
        local key=os.date("%Y-%m-%d",stamp(day-1,f.month))
        local v=f.days[key]
        local duration=v and v.duration or 0
        total=total+duration
        local side=size-7
        local ratio=picking and (f.day==day and 1 or 0) or math.min(1,duration/(60*s.owner:get("goal",20)))
        local shade=math.floor((c.night and 48 or 255)+(c.night and 207 or -238)*ratio)
        c:rect(x-side/2,cy-side/2,side,side,c:shade(shade),15)
        c:center(day,x,cy,side,18,"bold",ratio>.50 and c.rev or c.fg)
        if f.day==day or not f.day and key==os.date("%Y-%m-%d") then
            c:border(x-side/2-2,cy-side/2-2,side+4,side+4,c.fg,17,1.5)
        end
        c:hit("day:"..day,x-width/2,cy-size/2,width,size,function()
            f.day=day f.caption=dateCaption(f.days,f.month,day)
            s:refresh()
        end)
    end
    if picking then
        c:pill("today",L("Сегодня"),27,c.h-77,(c.w-68)/2,53,function()
            f.month=0 f.day=tonumber(os.date("%d")) s:refresh()
        end)
        c:pill("save",L("Готово"),c.w/2+7,c.h-77,(c.w-68)/2,53,function()
            local target=f.target
            target.month,target.day=f.month,f.day
            target.caption=dateCaption(f.days,f.month,f.day)
            s:back()
        end,{primary=true})
    else
        c:center(f.day and f.caption or L("За месяц · ")..math.floor(total/60)..L(" мин"),c.w/2,c.h-38,c.w-72,20,"bold")
    end
end
V.datepick=V.calendar
end
