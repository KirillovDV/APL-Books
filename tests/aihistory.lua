return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local file=require("datastorage"):getSettingsDir().."/books-chats.json"
    local fs=require("libs/libkoreader-lfs")
    ui.books:emit("AskAIQuestion") t.wait(.3)
    local s=t.expect("aiChat")
    sim.answer="Один вечер меняет жизнь героя.\n<suggestions>\n- Что он помнит?\n- Где он гуляет?\n</suggestions>"
    a.settings:saveSetting("auto_prompt_suggest",true)
    local r=sim.ask("Почему белые ночи?")
    t.ok(not fs.attributes(file) and r.turns[2].text=="Один вечер меняет жизнь героя.","visible text only, RAM by default")
    t.press("suggestions") t.expect("aiSuggestions") t.shot("aiSuggestions")
    t.press("suggestion:1")
    t.ok(t.dialog("Сообщение"):getInputText()=="Что он помнит?" and #sim.requests==1,"suggestion opens editable question without sending")
    sim.answer=string.rep("Среди домов и прохожих мечтатель бродил один. ",52).."Конец."
    t.submit("Что он помнит?") sim.waitFor("aiChat")
    t.ok(s:f().pages>3 and s:f().page==s:f().pages,"multiple pages open at the latest message")
    t.shot("aiLong")
    t.press("prevPage") t.ok(s:f().page<s:f().pages,"earlier page")
    ui.books:toggleNight() t.wait(.42)
    ui.books:emit("SwapRotation") t.wait(.5)
    t.shot("aiLongWide")
    ui.books:emit("SwapRotation") t.wait(.51)
    t.press("history") t.expect("aiHistory") t.shot("aiHistory")
    t.press("persist") t.press("cancel") t.ok(not fs.attributes(file),"cancel persistence")
    t.press("persist") t.press("confirm")
    local f=assert(io.open(file,"rb"))
    local raw=f:read("*a") f:close()
    t.ok(raw:find("Почему белые ночи?",1,true) and not raw:find("wire",1,true) and not raw:find("system",1,true) and not raw:find("api_key",1,true),"opt-in file only contains visible conversation")
    local old=package.loaded["books/ailog"]
    package.loaded["books/ailog"]=nil
    local reload=require("books/ailog").list(ui.books)
    t.ok(#reload==1 and #reload[1].turns==4 and reload[1].turns[4].text==sim.answer,"re-open from disk")
    package.loaded["books/ailog"]=old
    t.press("chat:1") t.expect("aiChat")
    t.press("history") t.press("chat:1","hold") t.press("confirm")
    t.ok(#ui.books.ai.log.list(ui.books)==0,"delete one conversation")
    t.press("persist") t.press("confirm")
    t.ok(not fs.attributes(file),"turn off disk history and remove file")
end
