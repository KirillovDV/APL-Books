return function(t)
    t.wait(3)
    local dev=require("device")
    local M=require("ui/uimanager")
    local ui=t.reader()
    local p=ui.books
    local pdf=not not ui.paging
    local function clean(label)
        t.ok(not ui.menu.menu_container and not ui.config.config_dialog and (t.top()==ui or t.top()==p.layer),label)
    end
    local function pan(x,y,b,c)
        local dx,dy=(b-x)*2,(c-y)*2
        t.gesture("pan",b,c,{direction=dy<0 and "north" or "south",relative={x=dx,y=dy},
            distance=math.abs(dy),start_pos={x=x*2,y=y*2}})
    end
    for _,b in ipairs(p.reader_hits) do assert(b.id~="exit") end
    t.shot("pageNoCross")
    for _,pair in ipairs({{580,70},{315,144},{316,704},{44,110},{463,748},{559,818}}) do
        t.tap(pair[1],pair[2])
        clean("no classic bars at "..pair[1].."x"..pair[2])
        if p.layer then p.layer:close() t.wait() end
    end
    if not p.chrome then t.tap(315,424) end
    for _,pos in ipairs({{20,8},{330,140},{615,35},{316,388}}) do
        t.swipe(pos[1],pos[2],"south",420)
        t.expect("control")
        clean("downward swipe from "..pos[1].."x"..pos[2])
        t.press("back")
    end
    pan(329,15,330,154) pan(329,15,330,273)
    clean("no transient bars during downward pan")
    t.gesture("pan_release",330,283)
    t.expect("control") t.shot("gestureCenter")
    t.swipe(274,728,"north",390)
    t.ok(t.top()==ui,"swipe closes control center only")
    pan(200,10,200,68) t.swipe(200,10,"south",512)
    t.ok(#t.expect("control").stack==1,"pan plus swipe opens a single panel")
    t.press("back")
    t.tap(317,411) t.ok(not p.chrome,"reader panels hidden")
    t.swipe(317,436,"south",508) t.expect("control") t.press("back")
    t.tap(317,411)
    t.gesture("hold",570,801)
    t.expect("allMenus") clean("hold reading button opens full Books settings")
    t.layer():close() t.wait(.15)
    t.tap(570,801) t.expect("readmenu")
    local gear
    for _,hit in ipairs(t.layer().hits) do
        assert(hit.id~="focus")
        if hit.id=="readerSettings" then gear=hit end
    end
    t.ok(gear and gear.x>380 and gear.x<410,"gear occupies the third position")
    t.press("readerSettings") local s=t.expect("allMenus")
    t.shot("readingPrefs")
    local ids={}
    for i=1,s:f().pages do
        s:f().page=i s:refresh() t.wait()
        for _,button in ipairs(s.hits) do
            assert(button.id~="original" and button.id~="config" and button.id~="classic")
            ids[button.id]=true
        end
    end
    for _,item in ipairs(s:menu()) do
        if item.id then t.ok(ids[item.id],"settings include "..item.id) end
    end
    t.press("options") t.expect("options") clean("reader configuration in Books")
    t.press("back") t.press("menuSearch") t.expect("menuSearch")
    s:close() t.wait()
    for _,route in ipairs({{"ShowMenu","allMenus"},{"PressMenu","allMenus"},{"MenuSearch","menuSearch"},{"ShowConfigMenu","options"}}) do
        p:emit(route[1]) t.wait()
        t.expect(route[2]) clean("redirect "..route[1])
        p.layer:close() t.wait()
    end
    local keep=ui:getCurrentPage()
    pan(320,829,320,812) t.gesture("pan_release",320,822)
    t.ok(t.reader()==ui and t.top()==ui,"short accidental bottom movement stays in book")
    p:emit("SwapRotation") t.wait(.52)
    t.ok(dev.screen:getWidth()>dev.screen:getHeight(),"landscape reader")
    t.swipe(320,66,"south") t.expect("control") t.press("back")
    p:emit("ShowMenu") t.wait(.18) t.shot("readingWide")
    s=t.expect("allMenus") s:close() t.wait(.25)
    p:emit("SwapRotation") t.wait(.45)
    if pdf then t.swipe(311,820,"north",570)
    else
        pan(315,835,312,740) pan(315,835,315,480)
        clean("no config during slow upwards drag")
        t.gesture("pan_release",312,421)
    end
    t.wait(1.25)
    t.expect("home") t.shot("homeAgain")
    t.ok(not t.reader() and t.fm(),"upward gesture closed the reader")
    t.press("read") t.wait(1.12)
    t.ok(t.reader() and t.reader():getCurrentPage()==keep,"resume position after gesture")
end
