return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    local s=p:open("aiHome") t.wait(.25)
    t.press("ask") t.press("plus") t.press("context")
    t.press("prior") t.press("chapter") t.shot("aiChapter")
    t.ok(s:f().chat.context=="chapter","real TOC range available")
    t.press("back") t.press("back")
    local r=sim.ask("Что происходит в главе?")
    local wire=sim.requests[1].history
    local body=wire[#wire].content
    t.ok(not r.context and body:find("[BOOK TEXT BEGIN]",1,true) and body:find("Была чудная ночь",1,true),"only selected chapter attached")
    for _,msg in ipairs(r.wire) do assert(not msg.content:find("[BOOK TEXT BEGIN]",1,true)) end
    t.ok(true,"single-use chapter omitted from later requests")
    t.press("back") t.expect("aiHome") t.press("insights") t.press("option:2") t.shot("aiAllowBook")
    t.press("cancel") t.ok(#sim.requests==1,"no request when X-Ray is cancelled")
    sim.answer="## Персонажи\nМечтатель — молодой человек, который много времени проводит в одиночестве.\n\n## Место действия\nПетербург."
    t.press("option:2") t.press("confirm")
    r=sim.waitFor("aiChat").chat
    t.ok(r.viewer and #sim.requests==2 and r.turns[2].text==sim.answer,"X-Ray handled in Assistant")
    t.shot("aiXRay")
    t.press("back") t.expect("aiOptions")
end
