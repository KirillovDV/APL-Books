return function(t)
    local ffi=require("ffi")
    local device=require("device")
    local screen=device.screen
    local manager=require("ui/network/manager")
    local C=require("books/canvas")
    t.wait(3)
    local p=t.reader().books
    local on=true
    local ssid="Лекторий"
    local icon=C.icon
    local icons,requests=0,0
    function device:hasWifiToggle() return true end
    function manager:isWifiOn() return true end
    function manager:isConnected() return on end
    function manager:getCurrentNetwork() requests=requests+1 return {ssid=ssid} end
    function C:icon(key,x,y,size,...)
        -- The radio tile remains visible in landscape at y=141.
        if key=="wifiOn" and size<30 then icons=icons+1 end
        return icon(self,key,x,y,size,...)
    end
    local bb=screen.bb
    local bytes=tonumber(bb.h*bb.stride)
    local refresh=screen.refreshUIImp
    local mirror,area
    screen.refreshUIImp=function(self,x,y,w,h,...)
        if mirror then
            mirror:blitFrom(self.bb,x,y,x,y,w,h)
            area=area+w*h
        end
        return refresh(self,x,y,w,h,...)
    end
    local function change(active,limit)
        icons,area,on=0,0,active
        mirror=bb:copy()
        if active then p:onNetworkConnected() else p:onNetworkDisconnected() end
        t.wait(.22)
        t.ok(ffi.string(mirror.data,bytes)==ffi.string(bb.data,bytes),"all modified Wi-Fi pixels were sent to display")
        t.ok(area>0 and area<bb:getWidth()*bb:getHeight()*limit,"regional Wi-Fi refresh")
        t.ok(icons==(active and 1 or 0),"correct reader status icon")
        mirror:free() mirror=nil
    end
    change(false,.13) t.shot("wifiPageIdle")
    change(true,.13)
    t.ok(requests==0,"reader page never reads the SSID")
    t.swipe(313,235,"south") local s=t.expect("control")
    t.ok(s:f().rendered_wifi.ssid==ssid,"SSID read only inside control centre")
    change(false,.1)
    ssid="Дома"
    change(true,.1) t.shot("wifiReader")
    t.press("rotation") t.wait(.5)
    change(false,.1) change(true,.1)
    t.shot("wifiReaderWide")
    t.press("back")
    t.ok(not t.layer(),"control centre closes to reader")
    C.icon=icon screen.refreshUIImp=refresh
end
