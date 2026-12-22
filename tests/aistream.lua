return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    ui.books:emit("AskAIQuestion") t.wait(.24)
    local s=t.expect("aiChat")
    t.shot("aiEmpty")
    local r=s:f().chat
    sim.mode="slow"
    t.press("input") t.submit("О чём книга?")
    local stream=sim.waitFor("aiStream",.52)
    t.ok(stream.text=="Петербургская ночь" and q.interrupt_stream,"partial contents while the subprocess is running")
    t.shot("aiStream")
    t.press("scroll") t.ok(not stream.automatic and a.settings:isFalse("stream_mode_auto_scroll"),"toggle auto-scroll")
    t.press("stop") sim.waitFor("aiChat")
    t.ok(q.user_interrupted and not r.busy and #r.turns==0 and t.layer()==s and r.draft=="О чём книга?","cancel midstream does not commit a partial answer")
    sim.mode="denied"
    t.press("send") local error=sim.waitFor("aiError")
    t.ok(not error.message:find("test%-private") and error.message:find("доступ"),"sensitive error is replaced by a safe explanation")
    t.shot("aiDenied")
    sim.mode="timeout"
    t.press("retry") error=sim.waitFor("aiError")
    t.ok(error.message:find("Wi%-Fi") and #r.turns==0,"network error is recoverable")
    sim.mode="drop"
    t.press("retry") error=sim.waitFor("aiError")
    t.ok(#r.turns==0,"empty interrupted stream rejected")
    sim.mode="text"
    t.press("retry") sim.waitFor("aiChat")
    t.ok(#r.turns==2 and r.turns[2].text==sim.answer and #r.wire==4,"retry commits a single exchange")
    local initial=sim.answer
    sim.mode="timeout"
    t.press("message:2","hold") t.press("again") sim.waitFor("aiError")
    t.ok(r.turns[2].text==initial,"failed regenerate keeps previous response")
    sim.answer="Это повесть о мечтателе и четырёх встречах в Петербурге."
    sim.mode="text" t.press("retry") sim.waitFor("aiChat")
    t.ok(#r.turns==2 and r.turns[2].text==sim.answer and #r.wire==4,"successful regenerate replaces answer")
    t.ok(#sim.requests==7 and not q.books_own and not q.interrupt_stream,"one call per gesture, no leftover stream")
    a.settings:saveSetting("use_stream_mode",false)
    sim.answer="Ещё один ответ без потока."
    sim.ask("А если кратко?")
    t.ok(not sim.requests[8].opts.use_stream_mode and r.turns[4].text==sim.answer,"non-streaming answer through original querier")
    a.settings:saveSetting("use_stream_mode",true)
    a.settings:saveSetting("show_reasoning",true)
    sim.mode="phases"
    t.press("input") t.submit("Проверка последовательности.")
    local partial=sim.waitFor("aiStream",.68)
    t.ok(partial.phase=="answer" and partial.text=="Петербургская ночь","a single E-Ink batch never mixes reasoning with the answer")
    sim.waitFor("aiChat")
    t.ok(r.turns[6].text=="Петербургская ночь"..sim.answer,"retain only the actual final answer")
    t.press("back") t.ok(t.top()==ui and not t.layer(),"close question from shortcut")
end
