-- Compare the complete BB8 screen against KOReader's unmodified rendering
-- path, including the backing bytes after rotation, before drawing overlays.
return function(t)
    local Device=require("device")
    local BB=require("ffi/blitbuffer")
    local M=require("ui/uimanager")
    local time=require("ui/time")
    local ffi=require("ffi")
    local Raster=require("books/raster")
    t.wait(3.15)
    local ui=t.reader()
    local p=ui.books
    local doc=ui.document
    t.ok(p.restore_raster and BB:getUseCBB(),"grayscale CRE transfer available")
    local function timeDraw(label,fn)
        local start=time.now()
        for i=1,4 do fn() end
        print("TIMES",label,time.to_ms(time.now()-start)/4)
    end
    local function reference()
        local bb=Device.screen.bb
        local w,h=bb:getWidth(),bb:getHeight()
        local inverse=bb:getInverse()
        print("BUFFER",inverse,bb:getType(),doc.buffer:getType(),bb:getRotation(),w,h)
        local rect=ui.view.visible_area
        local plain=bb:copy()
        local function equal()
            return ffi.string(plain.data,plain.h*plain.stride)==ffi.string(bb.data,bb.h*bb.stride)
        end
        local function original() doc:drawCurrentView(plain,0,0,rect,ui.view.state.pos) end
        local function fast() doc:drawCurrentView(bb,0,0,rect,ui.view.state.pos) end
        fast() original()
        t.ok(equal(),"CRE page bytes match for "..w.."x"..h.." inverse "..inverse)
        timeDraw("original page",original)
        timeDraw("Books page",fast)
        t.ok(equal(),"repeated draws do not compound inversion")
        local height=math.floor(h*.35)
        plain:lightenRect(0,0,w,height,.51)
        Raster.shade(bb,0,0,w,height,true,.51)
        t.ok(equal(),"top dimming matches exactly")
        plain:darkenRect(0,h-height,w,height,.23)
        Raster.shade(bb,0,h-height,w,height,false,.23)
        t.ok(equal(),"lower band matches exactly")
        timeDraw("original shade",function() plain:lightenRect(0,0,w,h,.51) end)
        timeDraw("Books shade",function() Raster.shade(bb,0,0,w,h,true,.51) end)
        t.ok(equal() and bb:getInverse()==inverse,"same pixels and original display flags")
        plain:free()
        M:setDirty(ui,"ui") t.wait(.2)
    end
    reference()
    p:emit("GotoRelativePage",1) t.wait(.29)
    t.ok(ui:getCurrentPage()>1,"new page actually rendered")
    p:emit("SwapRotation") t.wait(.6)
    reference()
    p:emit("SwapRotation") t.wait(.5)
    p:toggleNight() t.wait(.45)
    reference()
    p:home() t.wait(1)
    t.ok(not p.restore_raster and t.top()==t.layer(),"per-document optimisations uninstalled")
end
