-- Drive the *real* detector one physical slot at a time, before Gesture
-- dispatch. A fake high-level pan cannot catch a dead zone or multiswipe.
return function(t)
    local Device=require("device")
    local input=Device.input
    local detector=input.gesture_detector
    local screen=Device.screen
    local power=Device:getPowerDevice()
    local time=require("ui/time")
    local Event=require("ui/event")
    local M=require("ui/uimanager")
    t.wait(3.05)
    local ui=t.reader()
    local slot=input.main_finger_slot
    local threshold=detector.PAN_THRESHOLD
    local tev={slot=slot}
    local function send(id,x,y)
        -- Pass the same slot object on every SYN_REPORT as in device/input.
        local angle=screen:getTouchRotation()
        if angle==1 then x,y=y,screen:getWidth()-x
        elseif angle==2 then x,y=screen:getWidth()-x,screen:getHeight()-y
        elseif angle==3 then x,y=screen:getHeight()-y,x end
        tev.id,tev.x,tev.y,tev.timev=id,x,y,time.now()
        local kind
        for _,g in ipairs(detector:feedEvent({tev})) do
            kind=g.ges
            M:sendEvent(Event:new("Gesture",detector:adjustGesCoordinate(g)))
        end
        return kind
    end
    local function locate(s,name)
        for _,v in ipairs(s.hits) do
            if v.id==name then
                return math.floor((v.x+v.w/2)*s.scale),math.floor((v.y+v.h/2)*s.scale)
            end
        end
        error(name)
    end
    local function lift(x,y)
        local kind=send(-1,x,y)
        t.ok(detector.contact_count==0 and not detector:getContact(slot),"contact and timer released")
        return kind
    end
    print("SENSITIVITY",threshold,detector.MULTISWIPE_THRESHOLD)
    t.ok(send(12,626,424)=="touch","first contact reported")
    t.ok(not send(12,627,436) and detector.PAN_THRESHOLD==threshold,"normal page has original tap tolerance")
    send(12,628,760)
    t.ok(lift(628,760)=="swipe","swipe detected on lift")
    t.wait(.16)
    local s=t.expect("control")
    local x,y=locate(s,"brightness")
    send(13,x,y)
    t.ok(not send(13,x+1,y+1),"ignore contact jitter")
    local fine=send(13,x,y-14)
    print("SHORT",fine)
    t.ok(fine=="pan" and s.drag and detector.PAN_THRESHOLD==threshold,"14 px adjustment starts live tracking")
    local a=power:frontlightIntensity()
    send(13,x,y+205)
    send(13,x,y-188)
    local kind=lift(x,y-159)
    t.ok(kind=="multiswipe" and not s.drag and not s.pending_drag,"reversal ends drag without leaking a multiswipe")
    t.wait(.14)
    t.ok(power:frontlightIntensity()>a and t.top()==s,"final coordinates from real swipe")
    t.shot("finger")
    t.press("brightness","hold")
    t.expect("light")
    local function slider()
        local cx,cy=locate(s,"brightness")
        send(14,cx,cy)
        t.ok(send(14,cx+15,cy)=="pan","small move in settings")
        local before=power:frontlightIntensity()
        t.wait(.08)
        send(14,cx-140,cy)
        t.wait(.14)
        t.ok(power:frontlightIntensity()<before and s.drag,"before lift in light settings")
        t.wait(.41)
        t.ok(lift(cx-150,cy)=="pan_release" and not s.drag,"slow gesture terminates")
    end
    slider()
    ui.books:emit("SwapRotation") t.wait(.65)
    slider()
    ui.books:emit("SwapRotation") t.wait(.55)
    s:close() t.wait(.18)
    t.ok(detector.PAN_THRESHOLD==threshold,"other widgets keep the system threshold")
    send(16,553,1682) send(16,553,1380) lift(553,894)
    t.wait(1.35)
    t.expect("home")
end
