return function(t)
    local M=require("ui/uimanager")
    local dev=require("device")
    local power=dev:getPowerDevice()
    local G=require("ui/geometry")
    t.wait(3.1)
    local ui=t.reader()
    local p=ui.books
    local paints,frames,trace=0,0,{}
    local prev=M._refresh
    local draw=ui.view.paintTo
    ui.view.paintTo=function(self,...)
        paints=paints+1
        return draw(self,...)
    end
    M._refresh=function(self,kind,region,...)
        if kind then trace[#trace+1]={kind,region} end
        return prev(self,kind,region,...)
    end
    local function begin()
        t.wait(.2) paints=0 frames=0 trace={}
    end
    local function regions(label,limit)
        local w,h=dev.screen:getWidth(),dev.screen:getHeight()
        local area=0
        for _,row in ipairs(trace) do
            local k,r=row[1],row[2]
            if k~="ui" or not r then error(label..": unexpected "..k.." "..tostring(r)) end
            area=math.max(area,r.w*r.h/(w*h))
        end
        print("REGION",label,#trace,area,paints)
        t.ok(#trace>0 and area<limit,label.." only regional UI refresh")
        t.ok(paints==0,label.." no book repaint")
    end
    local function sample(x,y,u,v)
        t.gesture("pan",u,v,{start_pos=G:new{x=x*2,y=y*2},relative={x=(u-x)*2,y=(v-y)*2}})
    end
    local function lift(x,y) t.gesture("pan_release",x,y) end
    t.swipe(310,24,"south")
    local s=t.expect("control")
    local scratch=s.meter_scratch
    begin()
    sample(380,518,380,480)
    local a=power:frontlightIntensity()
    sample(380,518,380,620)
    local b=power:frontlightIntensity()
    t.ok(a>b and b>0,"hardware changes before release")
    t.shot("adjusting")
    lift(380,664)
    t.ok(power:frontlightIntensity()<b and not s.drag,"final coordinate applied")
    t.ok(s.meter_scratch==scratch,"fill buffer reused")
    regions("brightness",.035)
    begin()
    sample(520,487,520,576)
    a=power:frontlightWarmth()
    sample(520,487,520,470)
    t.ok(power:frontlightWarmth()>a,"warmth follows the finger")
    t.shot("warmDrag")
    lift(520,456)
    regions("warmth",.035)
    t.press("brightness","hold") t.expect("light")
    begin()
    sample(200,452,142,452)
    a=power:frontlightIntensity()
    sample(200,452,440,452)
    t.ok(power:frontlightIntensity()>a,"light settings track pan")
    lift(455,452)
    regions("settings",.028)
    t.press("back") t.press("back")
    t.ok(not s.meter_scratch,"scratch freed at close")
    t.tap(577,803) t.press("themes")
    s=t.expect("themes")
    begin()
    sample(173,451,150,452)
    a=power:frontlightIntensity()
    sample(173,451,452,451)
    t.ok(power:frontlightIntensity()>a,"themes slider updates before release")
    t.shot("tone")
    lift(480,452)
    regions("themes",.028)
    t.press("customize") t.press("layout") t.press("leading") t.expect("stepper")
    begin()
    sample(186,711,149,712)
    a=s:f().value
    sample(186,711,452,712)
    t.ok(s:f().value>a,"spacing responds to pan")
    t.shot("liveSize")
    lift(480,711)
    regions("stepper",.05)
    s:close() t.wait()
    t.gesture("hold",318,805) s=t.expect("skim") t.wait(1.4)
    begin()
    sample(146,690,170,690)
    a=s:f().selected
    sample(146,690,437,690)
    t.ok(s:f().selected>a,"scrubber follows a moving finger")
    t.shot("liveSkim")
    regions("skim",.065)
    lift(510,690)
    t.ok(not s:f().pending and s:f().selected>1,"preview updated on release")
    s:close() t.wait()
    ui.view.paintTo=draw M._refresh=prev
end
