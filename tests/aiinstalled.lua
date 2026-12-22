return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local ffi=require("ffi/util")
    local loader=require("pluginloader")
    local p=ui.books
    for _,name in ipairs({"books","assistant"}) do
        local addon=assert(loader:getPluginInstance(name))
        t.ok(ffi.realpath(addon.path)=="/tmp/koreader/plugins/"..name..".koplugin","loaded "..name.." from program plugin folder")
    end
    t.press("ai") t.expect("aiChat")
    sim.answer="Общий ответ."
    local one=sim.ask("Запомни общий разговор.")
    t.press("back") t.press("read") t.wait(1)
    local book,aa,qq,reader=dofile("/tests/aifixture.lua")(t)
    local selection=book.selectText()
    t.press("ai_assistant") t.press("ask")
    book.answer="Разбор цитаты."
    t.submit("Почему так?") local r=book.waitFor("aiChat").chat
    t.ok(r.source==reader.document.file and r.quote==selection and r.turns[2].text==book.answer,"selection in document with both installed plugins")
    t.ok(#reader.books.ai.log.list(reader.books)==1 and not book.requests[1].history[2].content:find(one.turns[1].text,1,true),"book has no Home history")
    t.press("quote") t.swipe(313,844,"north",490) t.wait(1.7)
    t.expect("home") t.press("ai") local s=t.expect("aiChat")
    t.ok(s:f().chat==one and #s.owner.ai.log.list(s.owner)==1,"Home chat survives actual reader teardown")
    local again=dofile("/tests/aifixture.lua")(t)
    again.answer="Продолжение общего ответа."
    again.ask("Продолжи.")
    local wire=again.requests[1].history
    t.ok(#wire==4 and wire[2].content==one.turns[1].text and wire[3].content=="Общий ответ.","restored follow-up after reader close")
    t.press("plus") t.press("reset") t.press("confirm")
    t.ok(one.deleted and not r.deleted,"general reset preserves conversations about books")
    t.press("back") t.press("read") t.wait(1.5)
    reader=t.reader()
    t.tap(578,801) t.press("readerSettings") t.press("assistant") t.press("history")
    t.ok(#reader.books.ai.log.list(reader.books)==1,"book history remains available after reopening")
    t.press("chat:1") t.ok(t.expect("aiChat"):f().chat==r,"restore book chat without resubmission")
    t.press("quote") t.ok(t.top()==reader and not reader.books.layer,"return from stored quote")
end
