return function(t)
    local dev=require("device")
    local manager=require("ui/network/manager")
    local C=require("books/canvas")
    local time=require("ui/time")
    t.wait(3.2)
    local s=t.expect("home")
    local p=s.owner
    local on,connected,ssid=true,false,"Старая сеть"
    local queries=0
    function dev:hasWifiToggle() return true end
    function manager:isWifiOn() return on end
    function manager:isConnected() return connected end
    function manager:getCurrentNetwork()
        queries=queries+1
        if ssid==false then error("test driver error") end
        return {ssid=ssid}
    end
    function manager:isOnline() error("status must not require the internet") end
    function manager:getNetworkList() error("no scan in the status bar") end
    local icons,texts=0,{}
    local icon,text=C.icon,C.text
    function C:icon(key,x,y,size,...)
        -- The radio tile remains visible in landscape at y=141.
        if key=="wifiOn" and size<30 then icons=icons+1 end
        return icon(self,key,x,y,size,...)
    end
    function C:text(value,...)
        if type(value)=="string" then texts[value]=true end
        return text(self,value,...)
    end
    local function paint()
        icons,texts=0,{}
        s:refresh() t.wait(.22)
    end
    p:onNetworkDisconnected() paint()
    t.ok(p:isWifiOn() and not p:isWifiConnected() and icons==0 and queries==0,"no status icon at Home with only radio enabled")
    t.shot("wifiHomeOffline")
    t.press("control") paint()
    t.ok(icons==0 and texts["Не подключено"] and not texts["Старая сеть"] and queries==0,"panel shows disconnected without a stale network or status glyph")
    t.shot("wifiIdle")
    connected,ssid=true,"Читальный зал"
    p:onNetworkConnected() paint()
    t.ok(icons==1 and texts[ssid] and queries==1,"connected indicator and actual SSID on the panel")
    t.shot("wifiNamed")
    paint() paint()
    t.ok(queries==1,"panel repaints use the same SSID snapshot")
    ssid="Домашняя сеть"
    texts={}
    t.wait(3.18)
    t.ok(texts[ssid] and p:wifiState(true).ssid==ssid,"roaming updates the SSID without a network event")
    ssid="Библиотека_у_набережной_5GHz"
    p:onNetworkConnected() paint() t.shot("wifiLongName")
    t.ok(icons==1 and p:wifiState(true).ssid==ssid,"long SSID remains intact in the state")
    ssid="Test\n\255"
    p:onNetworkConnected() paint()
    t.ok(p:wifiState(true).ssid=="Test �","unsafe control and malformed bytes sanitized for drawing")
    ssid=false
    p:onNetworkConnected() paint()
    t.ok(icons==1 and texts["Подключено"] and not texts["Вкл."],"local link confirmed even when SSID read fails")
    p:onNetworkDisconnected() paint()
    t.ok(icons==0 and texts["Не подключено"],"disconnect event clears a stale link immediately")
    connected=false
    p:onSuspend() p:onResume() paint()
    t.ok(icons==0 and not p:wifiState(true).ssid,"no stale state after resume")
    on=false
    p:onNetworkDisconnected() paint()
    t.ok(icons==0 and texts["Выкл."],"powered off is distinct from enabled without connection")
    t.shot("wifiOff")
    on,connected,ssid=true,true,"Читальный зал"
    p:onNetworkConnected() paint()
    local panel=s:f()
    t.press("back") paint()
    t.ok(not panel.pollWifi and icons==1,"leaving the control centre stops polling and shows the connected Home icon")
    local n=queries
    t.wait(3.15)
    t.ok(queries==n,"Home does not poll the network name")
    C.icon,C.text=icon,text
end
