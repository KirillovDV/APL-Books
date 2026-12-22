-- Stress the event queue and verify actual screen bytes in SDL's 8-bit buffer.
return function(t)
    local M=require("ui/uimanager")
    local dev=require("device")
    local bb=dev.screen.bb
    local ffi=require("ffi")
    local G=require("ui/geometry")
    t.wait(3.25)
    local ui=t.reader()
    local p=ui.books
    local power=dev:getPowerDevice()
    local function locate(s,key)
        for _,b in ipairs(s.hits) do if b.id==key then return b end end
        error("missing "..key)
    end
    local function direct(s,kind,b,progress,vertical)
        local x,y=b.x+b.w/2,b.y+b.h/2
        local u,v=x,y
        if vertical then v=b.y+(1-progress)*b.h else u=b.x+b.w*progress end
        s:touch({ges=kind,pos=G:new{x=u*s.scale,y=v*s.scale},
            relative={x=(u-x)*s.scale,y=(v-y)*s.scale}})
    end
    local function bytes(x,y,w,h)
        local result={}
        for i=0,h-1 do result[#result+1]=ffi.string(bb:getPixelP(x,y+i),w) end
        return table.concat(result)
    end
    local function bytesExcept(l,t,r,b)
        local w,h=bb:getWidth(),bb:getHeight()
        return bytes(0,0,w,t)..bytes(0,t,l,b-t)..bytes(r,t,w-r,b-t)..bytes(0,b,w,h-b)
    end
    t.swipe(320,18,"south")
    local s=t.expect("control")
    local light=locate(s,"brightness")
    local warm=locate(s,"warmth")
    local before=bytesExcept(650,856,1174,1372)
    local old=bytes(650,856,524,516)
    local calls=0
    local orig=p.emit
    p.emit=function(self,name,...)
        if name=="SetFlIntensity" then calls=calls+1 end
        return orig(self,name,...)
    end
    for i=1,240 do direct(s,"pan",light,i/268,true) end
    t.ok(s.pending_drag and s.drag_pos,"coalesced outstanding event")
    direct(s,"pan_release",light,.71,true)
    t.ok(not s.pending_drag and not s.drag,"release cancels pending update")
    direct(s,"pan",warm,.21,true)
    direct(s,"pan_release",warm,.33,true)
    t.ok(s.paint_patch and require("util").tableSize(s.paint_patch.draw)==2,"both dirty controls retained in one frame")
    t.wait(.22)
    t.ok(power:frontlightIntensity()==math.floor(power.fl_max*.71+.5),"release wins over queued samples")
    t.ok(calls<15,"limited writes during burst")
    t.ok(bytesExcept(650,856,1174,1372)==before,"no pixel change outside the controls")
    local moved=bytes(650,856,524,516)
    t.ok(old~=moved,"control pixels changed")
    t.shot("rapid")
    s:refresh() t.wait(.15)
    t.ok(bytes(650,856,524,516)==moved,"regional rendering and clean render agree")
    p.emit=orig
    light=locate(s,"brightness")
    direct(s,"pan",light,.11,true)
    direct(s,"pan",light,.86,true)
    t.wait(.23)
    t.ok(power:frontlightIntensity()==math.floor(power.fl_max*.86+.5) and s.drag,"last queued position painted before lift")
    direct(s,"pan",light,.19,true)
    direct(s,"pan",light,.95,true)
    s:back() local saved=power:frontlightIntensity() t.wait(.21)
    t.ok(not s.drag and not s.pending_drag and not s.paint_patch and power:frontlightIntensity()==saved,"no writes after leaving")
    p:open("light") t.wait(.31)
    s=t.expect("light")
    local lamp=locate(s,"brightness")
    local function toggleBytes()
        local toggle=s:f().toggle
        return bytes(toggle[1]*2,toggle[2]*2-32,104,64)
    end
    local on=toggleBytes()
    direct(s,"pan",lamp,0,false) t.wait(.15)
    t.ok(not power:isFrontlightOn() and toggleBytes()~=on,"switch follows zero before release")
    t.shot("lightOff")
    direct(s,"pan_release",lamp,.58,false) t.wait(.15)
    t.ok(power:isFrontlightOn() and toggleBytes()==on,"switch follows frontlight on release")
    s:close() t.wait()
    p:toggleNight() t.wait(.46)
    p:emit("SwapRotation") t.wait(.55)
    p:onBooksControl() t.wait(.45)
    s=t.expect("control")
    light=locate(s,"brightness")
    direct(s,"pan",light,.85,true) t.wait(.07)
    direct(s,"pan",light,.37,true) t.wait(.09)
    t.ok(power:frontlightIntensity()==math.floor(power.fl_max*.37+.5),"daytime landscape drag")
    t.shot("liveWide")
    direct(s,"pan_release",light,.53,true)
    s:push("light") t.wait()
    local bar=locate(s,"brightness")
    direct(s,"pan",bar,.25,false) t.wait()
    local a=power:frontlightIntensity()
    direct(s,"pan",bar,.71,false) t.wait()
    t.ok(power:frontlightIntensity()>a,"landscape settings follow finger")
    t.shot("lightWide")
    p:emit("SwapRotation") t.wait(.65)
    t.ok(not s.drag and not s.pending_drag,"rotation discards active gesture")
    t.shot("lightDay")
end
