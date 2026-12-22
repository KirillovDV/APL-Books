return function(t)
    local dev=require("device")
    local power=dev:getPowerDevice()
    t.wait(2.9)
    local s=t.expect("home")
    local manager=require("ui/network/manager")
    function manager:getCurrentNetwork() return {ssid="Читальный зал"} end
    t.swipe(211,14,"south")
    t.expect("control")
    t.tap(380,472) t.tap(516,568)
    local n=power:frontlightIntensity()
    local temp=power:frontlightWarmth()
    print("POWER",n,power.fl_max,temp)
    t.ok(n>power.fl_max*.72 and n<power.fl_max*.9,"brightness changes through driver")
    t.ok(temp>35 and temp<52,"warmth changes through driver")
    t.shot("control")
    t.swipe(378,472,"south",500)
    t.ok(power:frontlightIntensity()==0,"swipe clamps at zero")
    t.swipe(378,665,"north",590)
    t.ok(power:frontlightIntensity()==power.fl_max,"swipe clamps at maximum")
    local function drag(x,y,target)
        local start={x=x*s.scale,y=y*s.scale}
        t.gesture("pan",x,math.floor((y+target)/2),{start_pos=start})
        t.gesture("pan_release",x,target,{start_pos=start})
    end
    drag(376,445,570)
    t.ok(math.abs(power:frontlightIntensity()/power.fl_max-.45)<.05,"drag brightness to 45 percent")
    drag(510,593,508)
    t.ok(math.abs(power:frontlightWarmth()-69)<=5,"drag warmth to 69 percent")
    t.press("night") t.shot("controlDay") t.press("night")
    t.press("power") t.expect("power") t.shot("power")
    -- PW6 offers suspend, but the driver does not advertise a power-off action.
    local canPowerOff=dev.canPowerOff
    dev.canPowerOff=function() return false end
    s:refresh() t.wait(.20) t.shot("powerFallback")
    t.press("off") t.expect("confirm") t.shot("exitConfirm")
    t.press("cancel") t.expect("power")
    dev.canPowerOff=canPowerOff
    t.ok(t.top()==s and t.fm()==s.ui,"cancelled exit stays in original file manager")
    t.press("back") t.press("settings") t.expect("settings")
    t.press("frontlight") t.expect("light")
    t.tap(315,456) t.shot("light")
    t.press("back") t.press("back")
    t.press("rotation","hold") t.expect("rows") t.press("back")
    t.press("rotation") t.wait(.4) t.stack()
    t.shot("landscapeControl")
    t.ok(dev.screen:getWidth()>dev.screen:getHeight(),"manual rotation")
    t.press("handle") t.expect("home") t.press("control") t.expect("control")
    t.press("rotation") t.wait(.4)
    t.ok(dev.screen:getWidth()<dev.screen:getHeight(),"rotate back")
    t.swipe(229,744,"north")
    t.expect("home")
    t.tap(235,20) t.expect("control")
    t.swipe(217,9,"south",1240) t.expect("home")
    t.ok(#s.stack==1,"second edge swipe does not stack control centers")
    -- Run KOReader's actual Wi-Fi menu callback over local, synchronous driver doubles.
    local net=require("ui/network/manager")
    local hasWifi=dev.hasWifiToggle
    local orig={}
    for _,k in ipairs({"isWifiOn","queryNetworkState","toggleWifiOn","toggleWifiOff","promptWifi"}) do orig[k]=net[k] end
    local wifi,connected=net.is_wifi_on,net.is_connected
    local called=""
    dev.hasWifiToggle=function() return true end
    net.queryNetworkState=function() end
    net.isWifiOn=function(self) return self.is_wifi_on end
    net.toggleWifiOn=function(self,cb,long) self.is_wifi_on=true called=long and "long" or "on" cb() end
    net.promptWifi=function(self,cb,long) called=long and "prompt" or "short" cb() end
    net.toggleWifiOff=function(self,cb) self.is_wifi_on=false called="off" cb() end
    net.is_wifi_on,net.is_connected=false,false
    t.tap(235,20) t.expect("control")
    t.press("wifi") t.ok(called=="on" and s.owner:isWifiOn(),"Wi-Fi enable and status refresh")
    t.press("wifi","hold") t.ok(called=="prompt","Wi-Fi management on long press while disconnected")
    net.is_connected=true
    t.press("wifi") t.ok(called=="off" and not s.owner:isWifiOn(),"Wi-Fi disable and status refresh")
    for k,v in pairs(orig) do net[k]=v end
    net.is_wifi_on,net.is_connected=wifi,connected
    dev.hasWifiToggle=hasWifi
    t.press("back") t.expect("home")
end
