-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- The controls report the drivers' actual values, including after resume.
local Device=require("device")
local M=require("ui/uimanager")
local Network=require("ui/network/manager")
local Event=require("ui/event")
local BB=require("ffi/blitbuffer")
local floor,min,max=math.floor,math.min,math.max
local function clamp(v) return max(0,min(v,1)) end
local function pct(v) return floor(v*100+.5).."%" end

-- A one-shot handle avoids keeping a LIPC subscription across suspend.
-- BTenable takes a string and is write-only. Read BTstate for confirmation.
local function bluetooth(request)
    if not Device:isKindle() then return end
    local ok,lipc=pcall(require,"liblipclua")
    if not ok then return end
    local opened,h=pcall(lipc.init,"com.github.koreader.books")
    if not opened or not h then return end
    local valid,result=pcall(function()
        local service="com.lab126.btfd"
        local state=h:get_int_property(service,"BTstate")
        if state~=0 and state~=1 then return end
        if request~=nil and request~=(state==1) then
            h:set_string_property(service,"BTenable",request and "1:1" or "0:1")
        end
        return state==1
    end)
    pcall(h.close,h)
    if valid then return result end
end

local function toggleBluetooth(s,f)
    if f.waiting then return end
    local state=bluetooth()
    if state==nil then return s.owner:message(L("Служба Bluetooth недоступна на этом устройстве."),3) end
    local desired=not state
    if bluetooth(desired)==nil then return s.owner:message(L("Не удалось переключить Bluetooth."),3) end
    f.waiting=true s:refresh()
    local retry=0
    local function check()
        if s.closed or f~=s:f() then f.waiting=false return end
        retry=retry+1
        f.bt=bluetooth()
        if f.bt~=desired and retry<5 then M:scheduleIn(.8,check) return end
        f.waiting=false
        s:refresh()
        if f.bt~=desired then s.owner:message(L("Kindle не подтвердил изменение Bluetooth."),3) end
    end
    M:scheduleIn(.6,check)
end

local function network(s,hold)
    if not Device:hasWifiToggle() then return s:command("network") end
    local item=Network:getWifiToggleMenuTable()
    local function update()
        if s.closed then return end
        s.owner.wifi=nil
        s.owner:refreshWifi()
    end
    local cb=hold and item.hold_callback or item.callback
    cb({updateItems=update})
    update()
end

-- Both controls convert the fill to native hardware steps once. Avoid repeated
-- I/O on slow e-ink screens while a finger is still in the same step.
local function channel(s,warm)
    if not Device:hasFrontlight() or warm and not Device:hasNaturalLight() then return end
    local p=Device:getPowerDevice()
    local lo=warm and p.fl_warmth_min or 0
    local hi=warm and p.fl_warmth_max or p.fl_max
    local n=warm and p:toNativeWarmth(p:frontlightWarmth()) or p:frontlightIntensity()
    if not n or not hi or hi<=lo then return end
    local ratio=clamp((n-lo)/(hi-lo))
    local function set(value,released)
        local step=floor(lo+clamp(value)*(hi-lo)+.5)
        if step~=n then
            n=step
            -- The original footer is not visible in Books. Its optional
            -- frontlight indicator must not invalidate the page as we drag.
            s.owner.adjusting_light=true
            local ok,err=pcall(s.owner.emit,s.owner,warm and "SetFlWarmth" or "SetFlIntensity",n)
            s.owner.adjusting_light=nil
            if not ok then error(err) end
        end
        if released then
            local actual=warm and p:toNativeWarmth(p:frontlightWarmth()) or p:frontlightIntensity()
            n=actual or n
        end
        return released and clamp((n-lo)/(hi-lo)) or clamp(value)
    end
    return ratio,set,1/(hi-lo)
end

local function meter(s,c,x,y,height,warm)
    local key=warm and "warmth" or "brightness"
    local icon=warm and "warm" or "sun"
    local label=warm and L("Теплота") or L("Яркость")
    local ratio,set=channel(s,warm)
    local function caption(cut)
        return cut<40 and max(25,cut+14) or min(27,cut-17)
    end
    local function paint(c)
        -- Reset antialiased contour pixels before repainting. Drawing the
        -- rounded border over itself otherwise darkens its edge on BB8.
        c:rect(x-1,y-1,116,height+2,c.veil)
        local cut=height*(1-(ratio or 0))
        local cy=caption(cut)
        local function draw(filled)
            c:rect(x,y,114,height,filled and c.fg or c.block,57)
            c:center(ratio and pct(ratio) or "—",x+57,y+cy,98,21,"bold",filled and c.rev or c.fg)
            c:icon(icon,x+57,y+height-55,48,filled,warm==false)
        end
        draw(false)
        if cut<height then
            local top=c:px(y+cut)-c:px(y)
            local w=c:px(x+114)-c:px(x)
            local h=c:px(y+height)-c:px(y)
            if top>0 then
                local tmp=s.meter_scratch
                if not tmp or tmp:getWidth()<w or tmp:getHeight()<h or tmp:getType()~=c.bb:getType() then
                    if tmp then tmp:free() end
                    tmp=BB.new(w,h,c.bb:getType())
                    s.meter_scratch=tmp
                end
                tmp:setInverse(c.bb:getInverse())
                tmp:blitFrom(c.bb,0,0,c:px(x),c:px(y),w,top)
            end
            draw(true)
            if top>0 then c.bb:blitFrom(s.meter_scratch,c:px(x),c:px(y),0,0,w,top) end
        end
        c:border(x,y,114,height,ratio==1 and c.fg or c.line,57,1)
    end
    paint(c)
    c:center(label,x+57,y+height+24,135,17,"bold",set and c.fg or c.disabled)
    local function change(_,ty,release)
        if not set then return s.owner:message(label..L(" недоступна на этом устройстве."),2) end
        local next_ratio=set((y+height-ty)/height,release)
        if ratio==next_ratio then return end
        local previous=ratio
        ratio=next_ratio
        -- At 100% the border changes too. Otherwise send just the moving
        -- fill edge and (when necessary) the old and new caption area.
        if previous==1 or ratio==1 then
            s:patch(x-1,y-1,116,height+2,paint)
            return
        end
        local a,b=height*(1-previous),height*(1-ratio)
        local old,new=caption(a),caption(b)
        if c:px(y+a)~=c:px(y+b) then
            s:patch(x-1,y+min(a,b)-1,116,math.abs(a-b)+2,paint)
        end
        if pct(previous)~=pct(ratio) or c:px(y+old)~=c:px(y+new) then
            s:patch(x+5,y+min(old,new)-18,104,math.abs(old-new)+36,paint)
        end
    end
    c:hit(key,x,y,114,height,function(a,b) change(a,b,true) end,s:go("light"),set and change)
end

local function wireless(c,id,label,icon,x,y,active,available,busy,fn,hold,detail)
    c:rect(x,y,252,114,c.glass,57)
    c:border(x,y,252,114,c.line,57,1.4)
    c:disc(x+54,y+57,72,active and c.fg or c.control)
    c:icon(icon,x+54,y+57,37,active)
    c:text(label,x+106,y+(detail and 37 or 43),132,21,"bold")
    if detail then
        c:paragraph(detail,x+106,y+73,127,16,nil,c.low,"left",2)
    else
        c:text(busy and L("Ожидание") or not available and L("Недоступно") or active and L("Вкл.") or L("Выкл."),x+106,y+71,132,17,nil,c.low)
    end
    c:hit(id,x,y,252,114,fn,hold)
end

local function card(s,c,x,y)
    local data=s.owner:catalog()
    local reading=s.owner.document
    local b=reading and data:get(s.ui.document.file) or data.history[1] or data.books[1]
    c:rect(x,y,252,252,c.glass,54)
    c:border(x,y,252,252,c.line,54,1.4)
    if not b then
        c:icon("lib",x+126,y+90,55)
        c:center(L("Библиотека"),x+126,y+162,226,22,"bold")
        c:hit("ccBook",x,y,252,252,function() s:root("library") end)
        return
    end
    data:hydrate(b)
    if reading then data:setMeta(b,s.ui.doc_props) end
    data:cover(c,b,x+26,y+21,54)
    local current=reading and s.ui:getCurrentPage()
    local pages=reading and s.ui.document:getPageCount()
    local text=current and (current..L(" из ")..pages) or data:label(b)
    c:text(text,x+83,y+48,91,16,nil,c.low,"right")
    local function run(event,arg)
        local function perform(ui)
            if event then ui:handleEvent(Event:new(event,arg)) end
        end
        if reading then
            if not event then s:close() return end
            perform(s.ui)
            s:refresh()
        else s.owner:read(b.file,perform) end
    end
    c:hit("ccBook",x,y,252,183,function() run() end)
    c:circle("ccMark","mark",x+206,y+48,function() run("ToggleBookmark") end,
        {d=47,size=24,solid=reading and s.ui.bookmark:isPageBookmarked()})
    c:text(b.title,x+24,y+135,204,21,"bold")
    c:text(b.author,x+24,y+160,204,17,nil,c.low)
    for i,d in ipairs({"prev","bookOpen","forward"}) do
        local cx=x+51+(i-1)*75
        c:icon(d,cx,y+214,i==2 and 38 or 28)
        c:hit("cc:"..d,cx-35,y+184,70,61,function()
            if i==2 then run()
            elseif not current or i==1 and current>1 or i==3 and current<pages then run("GotoRelativePage",i-2) end
        end)
    end
end

return function(Layer)
local V=Layer.views
function Layer:rotate()
    if Device:hasGSensor() then self.owner:emit("ToggleGSensor") self:refresh()
    else self.owner:emit("SwapRotation") end
end
function Layer:rotationMenu()
    local rows={}
    for i,label in ipairs({L("Книжная"),L("Альбомная"),L("Книжная, 180°"),L("Альбомная, 180°")}) do
        rows[#rows+1]={label,function()
            self.owner:emit("SetRotationMode",i-1) self:back()
        end,check=Device.screen:getRotationMode()==i-1,radio=true,id="rotate:"..(i-1)}
    end
    if self:find("screen_rotation") then rows[#rows+1]=self:commandRow("screen_rotation",L("Настройки ориентации"),"gear") end
    self:push("rows",{title=L("Поворот экрана"),rows=rows})
end
-- A change of access point does not always trigger NetworkConnected.
-- Watch only while this panel is open. No redraw on an unchanged link,
-- no network queries during a drag or while the device is suspended.
local function watchWifi(s,f,state)
    f.rendered_wifi=state
    if not state.on or f.pollWifi then return end
    local function check()
        f.pollWifi=nil
        if s.closed or s.owner.dead or s.owner.suspended or s:f()~=f then return end
        if s.drag or M:getTopmostVisibleWidget()~=s then
            watchWifi(s,f,f.rendered_wifi)
            return
        end
        local shown=f.rendered_wifi
        local next_state=s.owner:wifiState(true)
        if shown.on~=next_state.on or shown.connected~=next_state.connected or shown.ssid~=next_state.ssid then
            f.redrawWifi()
        else watchWifi(s,f,next_state) end
    end
    f.pollWifi=check
    M:scheduleIn(3,check)
end
V.control=function(s,c,f)
    f.opaque=true
    if not f.initialized then
        f.initialized=true
        s.owner.wifi=nil
        f.bt=bluetooth()
        local leave=f.leave
        f.leave=function(frame)
            if f.pollWifi then M:unschedule(f.pollWifi) f.pollWifi=nil end
            if leave then leave(frame) end
        end
    end
    local x=(c.w-528)/2
    local compact=c.h<775
    local y=compact and 84 or 155+(c.h-848)*.35
    local row=y+276
    local height=compact and math.min(210,c.h-row-62) or 252
    local function back() s:back() end
    f.swipe=function(dir)
        if dir=="north" or dir=="south" then back() return true end
    end
    c:rect(0,0,c.w,c.h,c.veil)
    c:circle("back","close",x+14,compact and 40 or y-96,back,{d=52,color=c.glass})
    c:circle("power","power",x+514,compact and 40 or y-96,s:go("power"),{d=52,size=29,color=c.glass})
    local margin,cy=compact and 66 or 12,compact and 40 or y-31
    local function drawWifi(ctx)
        local wifi=s.owner:wifiState(true)
        local detail=wifi.on and (wifi.connected and (wifi.ssid or L("Подключено")) or L("Не подключено"))
        ctx:rect(x+margin-4,cy-19,536-2*margin,38,ctx.veil)
        ctx:status(x+margin,cy,x+528-margin,21)
        ctx:rect(x-1,y-1,254,116,ctx.veil)
        wireless(ctx,"wifi","Wi-Fi","wifiOn",x,y,wifi.on,Device:hasWifiToggle(),false,
            function() network(s,false) end,function() network(s,true) end,detail)
        watchWifi(s,f,wifi)
    end
    drawWifi(c)
    f.redrawWifi=function()
        s:patch(x+margin-5,cy-20,538-2*margin,40,drawWifi)
        s:patch(x-2,y-2,256,118,drawWifi)
    end
    wireless(c,"bt","Bluetooth","bluetooth",x,y+138,f.bt,f.bt~=nil,f.waiting,function() toggleBluetooth(s,f) end)
    card(s,c,x+276,y)
    local on=Device:hasGSensor() and G_reader_settings:nilOrFalse("input_ignore_gsensor")
        or not Device:hasGSensor() and Device.screen:getRotationMode()%2==1
    local label=Device:hasGSensor() and (on and L("Автоповорот") or L("Заблокирован")) or L("Поворот")
    local function toggle(id,icon,cx,title,active,fn,hold)
        local cy=row+48
        c:circle(id,icon,cx,cy,fn,{d=96,size=47,primary=active,hold=hold,solid=icon=="contrast"})
        c:center(title,cx,cy+67,136,17,"bold")
    end
    toggle("rotation","rotation",x+57,label,on,function() s:rotate() end,function() s:rotationMenu() end)
    toggle("night","contrast",x+195,L("Тёмная тема"),c.night,function() s.owner:toggleNight() end)
    local sy=row+height-(compact and 70 or 98)
    local sh=compact and 70 or 98
    c:rect(x,sy,252,sh,c.glass,sh/2)
    c:border(x,sy,252,sh,c.line,sh/2,1.25)
    c:icon("gear",x+46,sy+sh/2,38)
    c:text(L("Настройки"),x+81,sy+sh/2,131,21,"bold")
    c:icon("next",x+223,sy+sh/2,15)
    c:hit("settings",x,sy,252,sh,s:go("settings"),s:go("preferences"))
    meter(s,c,x+276,row,height,false)
    meter(s,c,x+414,row,height,true)
    c:rect(c.w/2-83,c.h-(compact and 15 or 33),166,7,c.fg,4)
    local handle_h=compact and 41 or 65
    c:hit("handle",0,c.h-handle_h,c.w,handle_h,back)
end
V.power=function(s,c,f)
    f.opaque=true
    local x,y=c.w/2-199,c.h*.15
    c:rect(0,0,c.w,c.h,c.veil)
    local function key(id,icon,top,label,fn,enabled)
        c:rect(x,top,398,96,c.glass,48)
        c:border(x,top,398,96,c.line,48,1.4)
        c:circle(id.."_symbol",icon,x+48,top+48,fn,{d=80,size=39,primary=enabled,solid=icon=="moon"})
        c:icon("next",x+120,top+48,22)
        c:text(label,x+147,top+48,234,22,"bold",enabled and c.fg or c.disabled)
        c:hit(id,x,top,398,96,fn)
    end
    key("off","power",y,Device:canPowerOff() and L("Выключить ридер") or L("Выйти из KOReader"),function()
        if Device:canPowerOff() then M:askForPowerOff()
        else s:confirm(L("Выйти из KOReader?"),L("Позиция чтения сохранится."),L("Выйти"),function()
            s:close() M:broadcastEvent(Event:new("Exit"))
        end) end
    end,true)
    key("sleep","moon",y+122,L("Режим сна"),function()
        if Device:canSuspend() then s:back() M:suspend()
        else s.owner:message(L("Устройство не поддерживает режим сна."),2) end
    end,Device:canSuspend())
    c:pill("sleepSettings",L("Настроить экран сна"),c.w/2-164,y+244,328,57,s:go("sleepsettings"),{icon="gear",color=c.glass})
    local back=function() s:back() end
    c:circle("back","close",c.w/2,c.h*.797,back,{d=86,size=38,color=c.glass})
    c:center(L("Отмена"),c.w/2,c.h*.797+65,195,18)
    f.swipe=function(dir) if dir=="north" then back() return true end end
end
function Layer:lightBar(c,x,y,width,warm,with_number,state_changed)
    local ratio,set,step=channel(self,warm)
    local id=warm and "warmth" or "brightness"
    local icon=warm and "warm" or "sun"
    c:icon(icon,x+13,y,21)
    c:icon(icon,x+width-16,y,30)
    local left,w=x+40,width-85
    local start,span=left+15,w-30
    local function paint(c)
        c:rect(left-7,y-17,w+14,34,c.sheet)
        c:bar(left,y-3.5,w,7,ratio,c.line,ratio and c.fg or c.disabled)
        if set then c:rect(start+span*ratio-21,y-14,42,28,c.fg,14) end
        if with_number then
            c:rect(c.w-177,y-69,137,36,c.sheet)
            c:text(ratio and pct(ratio) or L("Недоступно"),c.w-175,y-51,127,18,nil,c.low,"right")
        end
    end
    paint(c)
    if not set then return end
    local function change(value,released)
        local next_ratio=set(value,released)
        if state_changed then state_changed() end
        if next_ratio==ratio then return end
        local previous=ratio
        ratio=next_ratio
        self:track(start,y,span,previous,ratio,23,paint)
        if with_number and pct(previous)~=pct(ratio) then
            self:patch(c.w-178,y-70,139,38,paint)
        end
    end
    local function update(tx,_,released) change((tx-start)/span,released) end
    c:hit(id,x,y-26,width,52,function(tx)
        if tx<left-7 then change(ratio-step,true)
        elseif tx>left+w+7 then change(ratio+step,true)
        else update(tx,nil,true) end
    end,nil,update)
end
V.light=function(s,c,f)
    local y=s:sheet(c,f,L("Яркость и теплота"),{y=c.h-554,floating=true})
    local available=Device:hasFrontlight()
    local power=available and Device:getPowerDevice()
    local on=not not (power and power:isFrontlightOn())
    local function stateChanged()
        local active=not not power:isFrontlightOn()
        if on==active then return end
        on=active
        if not f.toggle then return end
        local x,cy=f.toggle[1],f.toggle[2]
        s:patch(x-2,cy-18,56,36,function(ctx)
            ctx:rect(x-2,cy-18,56,36,ctx.block)
            ctx:switch(x,cy,on)
        end)
    end
    for i,title in ipairs({L("Яркость"),L("Теплота")}) do
        local ty=y+20+(i-1)*122
        s:lightBar(c,49,ty+51,c.w-98,i==2,true,i==1 and stateChanged or nil)
        c:text(title,47,ty,326,19,"bold")
    end
    f.toggle=nil
    s:rows(c,f,{{L("Подсветка"),function()
        s.owner:emit("ToggleFrontlight")
        s:refresh()
    end,"sun",id="toggleLight",disabled=not available,check=on,
        capture_switch=function(x,cy) f.toggle={x,cy} end},
        s:commandRow("autowarmth",L("Автоматическая теплота"),"warm")},y+260,c.h-37,34)
end
end
