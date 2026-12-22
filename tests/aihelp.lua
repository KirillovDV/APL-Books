return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    local updates=0
    require("core/updater").otaUpgrade=function() updates=updates+1 end
    local s=p:open("aiHome") t.wait(.2)
    t.press("help") t.expect("aiHelp") t.shot("aiHelp")
    for i=1,5 do
        t.press("topic:"..i) t.expect("detail")
        if i==2 then t.shot("aiHelpContext") end
        t.press("back")
    end
    t.press("about") local f=t.expect("detail"):f()
    t.ok(f.text:find("1.22",1,true) and f.text:find("KOReader",1,true),"live plugin and reader versions")
    t.shot("aiAbout") t.press("back")
    t.press("settings") t.expect("aiOptions") t.press("option:5") t.wait(.23)
    local d=t.top()
    t.ok(d~=s and d.ok_callback,"factory reset still requires Assistant confirmation")
    t.shot("aiResetSettings")
    require("ui/uimanager"):close(d) t.wait(.2)
    if not p.layer then p:open("aiSettings") t.wait(.25)
    else p.layer:push("aiSettings") t.wait(.25) end
    t.press("setting:8") t.expect("aiUpdate") t.shot("aiUpdate")
    t.press("version") t.dialog("Версия Assistant")
    t.submit("v1.22") t.press("update") t.expect("confirm")
    t.press("cancel") t.expect("aiUpdate")
    t.ok(updates==0 and #sim.requests==0 and a.querier==q and q:getEffectiveModel()=="deepseek-flash","no update or profile change when cancelled")
end
