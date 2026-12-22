return function(t)
    local M=require("ui/uimanager")
    local Device=require("device")
    local profile=os.getenv("TEST_PROFILE")
    t.wait(3.25)
    local ui=t.ui()
    t.ok(ui and ui.books,"plugin active in "..profile.." profile")
    if profile=="classic" then
        t.ok(t.top()==ui and not t.layer(),"start in original file manager")
        ui.books:onBooksOpen() t.wait(.35)
        t.expect("home") t.press("read") t.wait(1.1)
        ui=t.reader()
        t.ok(ui and ui.books.chrome,"old profile opens the new reader")
        t.swipe(210,12,"south") t.expect("control")
        t.press("back") t.swipe(307,842,"north",433) t.wait(1.06) t.expect("home")
        return
    end
    local s=t.expect("home")
    if profile=="fresh" or profile=="light" then
        t.ok(G_reader_settings:isTrue("night_mode")==(profile=="fresh"),"initial theme honors saved preference")
        t.shot(profile.."Home")
        t.press("read") t.wait(1.1)
        t.ok(t.reader().books.chrome and G_reader_settings:isTrue("night_mode")==(profile=="fresh"),"reading appearance")
        t.shot(profile.."Reader")
        return
    end
    t.ok(not ui.statistics and not ui.coverbrowser,"optional plugins disabled")
    t.ok(ui.books:catalog():thumbnail(ui.books:catalog().books[1]),"cover fallback without CoverBrowser")
    t.press("goal") t.expect("statistics") t.shot("noStatistics") t.press("back")
    t.press("tab:files")
    for _,h in ipairs(s.hits) do assert(h.id~="parent","respect KOReader home folder lock") end
    t.ok(not ui.books:catalog():allowed("/tmp"),"folder lock honored")
    local data=ui.books:catalog()
    local RC=require("readcollection")
    local lfs=require("libs/libkoreader-lfs")
    local outside="/tmp/Вне папки.txt"
    local alias=data.root.."/Ссылка.txt"
    local file=assert(io.open(outside,"w")) file:write("outside") file:close()
    assert(lfs.link(outside,alias,true))
    for _,b in ipairs(data:folder(data.root)) do assert(b.file~=alias) end
    t.ok(not data:allowed(alias),"symlink outside locked root absent from list")
    RC.coll.favorites[outside]={file=outside}
    t.ok(#data:collection({name="favorites"})==0,"locked collection omits external files")
    RC.coll.favorites[outside]=nil
    local function blocked()
        t.ok(t.top()~=s and t.top().text,"operation blocked outside locked home")
        M:close(t.top()) t.wait()
    end
    s:placeBook({path="/tmp",mode="copy",book=data.books[1]}) blocked()
    s:newFolder({path="/tmp"}) blocked()
    ui.books:read(alias) blocked()
    t.ok(not lfs.attributes("/tmp/"..data.books[1].filename),"no copy outside home")
    G_reader_settings:saveSetting("lock_home_folder",false)
    t.ok(ui.books:catalog():allowed(outside),"unlock without restart")
    G_reader_settings:saveSetting("lock_home_folder",true)
    t.ok(not ui.books:catalog():allowed(outside),"relock without restart")
    local old={}
    for _,key in ipairs({"hasBattery","hasWifiToggle","canSuspend","hasFrontlight","hasNaturalLight"}) do
        old[key]=Device[key]
        Device[key]=function() return false end
    end
    t.press("control") t.expect("control") t.shot("limited")
    local function unavailable(id)
        t.press(id)
        t.ok(t.top()~=s and t.top().text,"unavailable "..id.." gives feedback")
        M:close(t.top()) t.wait()
    end
    unavailable("brightness") unavailable("warmth") unavailable("bt")
    t.press("power") unavailable("sleep") t.press("back")
    for k,v in pairs(old) do Device[k]=v end
    t.swipe(90,705,"north") t.expect("files")
    t.gesture("two_finger_swipe",241,274,{direction="west",distance=390})
    t.ok(not t.layer(),"two-finger escape to KOReader")
end
