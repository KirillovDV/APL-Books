return function(t)
    t.wait(3.2)
    local dev=require("device")
    local dim=dev.screen:getWidth()
    local s=t.expect("home")
    local function shot(id)
        local w=dev.screen:getWidth()/s.scale
        local h=dev.screen:getHeight()/s.scale
        for _,hit in ipairs(s.hits) do
            local x,y=hit.x+hit.w/2,hit.y+hit.h/2
            assert(x>=0 and x<=w and y>=0 and y<=h,id.." outside "..hit.id.." "..x..", "..y.." at "..w.." x "..h)
            local top=s:hitAt(x,y)
            if top~=hit then print("SHARED",id,hit.id,top.id) end
        end
        t.shot(dim.."-"..id)
    end
    shot("home")
    t.press("tab:library") t.wait(.86) shot("library")
    t.press("control") shot("control")
    t.press("rotation") t.wait(.48) t.press("back")
    t.ok(dev.screen:getWidth()>dev.screen:getHeight(),"landscape mode")
    shot("wideLibrary")
    t.press("details:1") shot("wideDetails") t.press("back")
    t.press("tab:home") shot("wideHome")
    t.press("goal") shot("wideStats") t.press("back")
    t.press("tab:search") t.press("search") t.wait(.2)
    t.shot(dim.."-wideKeyboard")
    local dialog=t.dialog()
    t.ok(dialog.dialog_frame.dimen.y>=0,"form fits above the keyboard")
    dialog:setInputText("Белые") t.wait(.12)
    local function tapButton(d,id)
        for _,hit in ipairs(d.books_hits) do
            if hit.id==id then
                assert(hit.y>=0 and (hit.y+hit.h)*d.books_s<=dev.screen:getHeight(),"button clipped: "..id)
                t.tap((hit.x+hit.w/2)*d.books_s*636/dev.screen:getWidth(),(hit.y+hit.h/2)*d.books_s*848/dev.screen:getHeight())
                return
            end
        end
        error("missing form control "..id)
    end
    tapButton(dialog,"save") t.wait(.27) shot("wideLookup")
    t.ok(s:f().query=="Белые" and t.top()==s,"landscape form submitted by touch")
    local saved
    s:input("Проверка поля","",function(text) saved=text end,{multiline=true})
    t.wait(.18)
    dialog=t.dialog()
    t.ok(dialog.dialog_frame.dimen.y>=0,"multiline editor fits")
    tapButton(dialog,"cancel")
    t.ok(not saved and t.top()==s,"cancel landscape input")
    t.press("tab:library") t.press("book:1") t.wait(1.1)
    local p=t.reader().books
    if dev.screen:getWidth()<dev.screen:getHeight() then p:emit("SwapRotation") t.wait(.45) end
    t.ok(dev.screen:getWidth()>dev.screen:getHeight(),"landscape reading")
    t.shot(dim.."-wideReader")
    s=p:open("readmenu") t.wait()
    shot("wideMenu") t.press("themes") shot("wideThemes")
    t.press("customize") shot("wideCustomize")
    t.press("back") t.press("back") t.press("toc") shot("wideToc")
end
