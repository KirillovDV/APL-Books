-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- All scheduling, suspend handling and expiry notices stay in ReadTimer.
local M=require("ui/uimanager")
return function(Layer)
local V=Layer.views
function Layer:timer()
    local plugin=self.ui.readtimer
    if not plugin or not plugin.remainingTime or not plugin.setAlarm then return self:command("read_timer") end
    self:push("timer")
end
function Layer:timePicker(alarm)
    local p=self.ui.readtimer
    local h,m
    if alarm then
        local current=os.date("*t")
        h,m=current.hour,current.min
    else
        h,m=p:remainingTime(1)
        if not h or h>17 then h=p.settings.remain_time_hours m=p.settings.remain_time_minutes end
        if (h or 0)+(m or 0)==0 then h,m=0,self.owner:get("goal",20)%60 end
    end
    self:push("timepick",{alarm=alarm,hour=h or 0,min=m or 0,repeat_timer=p.settings.auto_reschedule_interval})
end
V.timer=function(s,c,f)
    local p=s.ui.readtimer
    local y=s:sheet(c,f,L("Таймер чтения"),{right=function(x,cy)
        c:circle("more","more",x,cy,function() s:command("read_timer") end)
    end})
    local h,m,sec=p:remainingTime()
    if not f.tick then
        f.tick=function()
            if not s.closed and s:f()==f then s:refresh() end
            f.scheduled=false
        end
        f.leave=function() M:unschedule(f.tick) end
    end
    if h and not f.scheduled then
        -- Update when the minute changes, avoiding second-by-second refreshes.
        f.scheduled=true M:scheduleIn(math.max(1,sec+.1),f.tick)
    end
    c:icon("timer",c.w/2,y+44,52)
    local next_minute=h and (h*60+m+(sec>0 and 1 or 0))
    c:center(h and string.format("%02d : %02d",math.floor(next_minute/60),next_minute%60) or L("Выключен"),
        c.w/2,y+119,c.w-64,h and 49 or 32,"display")
    c:center(h and (L("Сигнал в ")..os.date("%H:%M",os.time()+math.ceil(p:remaining()))) or L("Выбери длительность или время сигнала"),
        c.w/2,y+170,c.w-66,18,nil,c.low)
    local rows={
        {L("Интервал"),function() s:timePicker(false) end,"timer",id="interval"},
        {L("Будильник"),function() s:timePicker(true) end,"clock",id="alarm"},
    }
    if h then rows[#rows+1]={L("Остановить таймер"),function()
        p:onStopTimer({updateItems=function() s:refresh() end})
    end,"close",id="stop"} end
    rows[#rows].sep=true
    local menu=s:find("read_timer")
    local items=menu and menu.sub_item_table
    for i=4,#(items or {}) do rows[#rows+1]=s:menuRow(items[i],items) end
    s:rows(c,f,rows,y+215)
end
V.timepick=function(s,c,f)
    local p=s.ui.readtimer
    local function save()
        s:back()
        if f.alarm then p:setAlarm({hour=f.hour,min=f.min},os.date("*t"))
        else
            p.settings.remain_time_hours=f.hour
            p.settings.remain_time_minutes=f.min
            p.settings.auto_reschedule_interval=f.repeat_timer or nil
            p:onStartTimer()
        end
        if not s.closed then s:refresh() end
    end
    local y=s:sheet(c,f,f.alarm and L("Время сигнала") or L("Интервал"),{floating=true,y=c.h-549,
        right=p.addAdditionalFooterContent and function(x,cy)
            c:circle("timerIndicators","gear",x,cy,s:go("timerIndicators"))
        end})
    local width=(c.w-85)/2
    local function field(i,k,label,cap)
        local x=34+(i-1)*(width+17)
        local cx=x+width/2
        local function change(by)
            f[k]=(f[k]+by)%cap s:refresh()
        end
        c:rect(x,y,width,182,c.block,26)
        c:center(label,cx,y+30,width,17,nil,c.low)
        c:center(string.format("%02d",f[k]),cx,y+86,width,48,"display")
        c:circle(k.."-","minus",cx-48,y+144,function() change(-1) end,{hold=function() change(-5) end})
        c:circle(k.."+","plus",cx+48,y+144,function() change(1) end,{hold=function() change(5) end})
    end
    field(1,"hour",L("Часы"),f.alarm and 24 or 18)
    field(2,"min",L("Минуты"),60)
    if not f.alarm then
        local w=(c.w-92)/4
        for i,n in ipairs({10,20,30,45}) do
            c:pill("preset:"..n,n..L(" мин"),34+(i-1)*(w+8),y+197,w,47,
               function() f.hour=0 f.min=n s:refresh() end,{primary=f.hour==0 and f.min==n,size=17})
        end
        s:rows(c,f,{{L("Повторять сигнал"),function() f.repeat_timer=not f.repeat_timer s:refresh() end,
            check=not not f.repeat_timer,id="repeat"}},y+259,y+340,34)
    else
        local now=os.date("*t")
        local same=now.hour*60+now.min<f.hour*60+f.min
        c:center(same and L("Сегодня") or L("Завтра"),c.w/2,y+250,c.w-76,22,"bold")
    end
    local valid=f.alarm or f.hour+f.min>0
    c:pill("save",f.alarm and L("Установить будильник") or L("Запустить таймер"),34,c.h-103,c.w-68,56,
        valid and save or nil,{primary=true})
end
V.timerIndicators=function(s,c,f)
    local timer=s.ui.readtimer
    local function option(key,label,add,remove)
        local checked=timer.settings[key]
        return {label,function()
            timer.settings[key]=not checked or nil
            if checked then remove(timer) else add(timer) end
            s:refresh()
        end,check=not not checked,id=key}
    end
    s:groupSheet(c,f,L("Показывать таймер"),{
        option("show_value_in_header",L("В верхней строке"),timer.addAdditionalHeaderContent,timer.removeAdditionalHeaderContent),
        option("show_value_in_footer",L("В строке состояния"),timer.addAdditionalFooterContent,timer.removeAdditionalFooterContent),
    },{floating=true,y=c.h-256})
end
end
