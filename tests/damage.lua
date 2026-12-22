-- Reconstruct what would actually reach the display after UIManager merges
-- dirty regions. An excluded pixel is still the previous frame on e-ink.
return function(t)
    local ffi=require("ffi")
    local Device=require("device")
    local screen=Device.screen
    local M=require("ui/uimanager")
    local G=require("ui/geometry")
    local refresh=screen.refreshUIImp
    local mirror,count,area
    screen.refreshUIImp=function(self,x,y,w,h,...)
        if mirror then
            mirror:blitFrom(self.bb,x,y,x,y,w,h)
            count=count+1
            area=area+w*h
        end
        return refresh(self,x,y,w,h,...)
    end
    t.wait(3.15)
    local reader=t.reader()
    local p=reader.books
    local paints=0
    local original=reader.view.paintTo
    reader.view.paintTo=function(self,...)
        paints=paints+1
        return original(self,...)
    end
    local function exercise(name,key,vertical,skip_release)
        t.wait(.25)
        local s=t.layer()
        local b
        for _,v in ipairs(s.hits) do if v.id==key then b=v break end end
        assert(b,"missing control "..key)
        local bb=screen.bb
        local bytes=tonumber(bb.h*bb.stride)
        local function identical()
            return ffi.string(mirror.data,bytes)==ffi.string(bb.data,bytes)
        end
        mirror=bb:copy()
        local frames,total,peak,requests=0,0,0,0
        paints=0
        local function frame(ratio,up)
            local x,y=b.x+b.w/2,b.y+b.h/2
            local a=G:new{x=x*s.scale,y=y*s.scale}
            if vertical then y=b.y+(1-ratio)*b.h else x=b.x+b.w*ratio end
            count,area=0,0
            s:touch{ges=up and "pan_release" or "pan",start_pos=a,pos=G:new{x=x*s.scale,y=y*s.scale}}
            t.wait(.065)
            M:forceRePaint()
            if not identical() then
                local first
                for i=0,bytes-1 do
                    if ffi.cast("uint8_t*",mirror.data)[i]~=ffi.cast("uint8_t*",bb.data)[i] then first=i break end
                end
                print("DIFF",name,bb:getWidth(),bb:getHeight(),bb:getRotation(),bb.stride,first%tonumber(bb.stride),math.floor(first/tonumber(bb.stride)),area,count)
                error(name.." missed pixels at ratio "..ratio..", byte "..tostring(first))
            end
            local fraction=area/(bb:getWidth()*bb:getHeight())
            frames=frames+1 requests=requests+count
            total=total+fraction
            peak=math.max(peak,fraction)
        end
        for _,r in ipairs({.001,.18,.349,.364,.369,.37,.372,.461,.47,.825,.842,.845,.86,.905,.99,1,.982,.501,.135,0}) do
            frame(r)
        end
        if not skip_release then frame(.466,true) end
        print("PANEL",name,frames,requests,total/frames,peak,paints)
        t.ok(requests>10 and total/frames<(reader.paging and .2 or .045) and peak<(reader.paging and .32 or .095),name.." regional pixels match every frame")
        t.ok(paints==0,name.." no underlying ReaderView redraw")
        mirror:free() mirror=nil
        if skip_release then s:stopDrag() end
    end
    if reader.paging then
        t.tap(405,785) t.expect("crop")
        exercise("crop","cropSlider")
        t.press("cancel")
        t.ok(t.top()==reader,"crop closed")
        reader.view.paintTo=original
        screen.refreshUIImp=refresh
        return
    end
    p:open("control")
    exercise("brightness","brightness",true)
    exercise("warmth","warmth",true)
    t.press("brightness","hold")
    exercise("settings","brightness")
    exercise("settingWarmth","warmth")
    t.layer():close() t.wait(.2)
    p:open("themes")
    exercise("themes","brightness")
    t.press("customize") t.press("layout") t.press("leading")
    exercise("stepper","scale")
    t.layer():close() t.wait(.2)
    p:open("skim") t.wait(1.6)
    exercise("skim","scrub",false,true)
    t.layer():close() t.wait(.2)
    p:toggleNight() t.wait(.32)
    p:emit("SwapRotation") t.wait(.64)
    p:open("control")
    exercise("wide","brightness",true)
    t.press("brightness","hold")
    exercise("wideSettings","brightness")
    reader.view.paintTo=original
    screen.refreshUIImp=refresh
end
