return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local selected=sim.selectText()
    t.shot("aiBar")
    t.press("ai_assistant")
    t.expect("aiSelection") t.shot("aiSelection")
    t.ok(#sim.requests==0,"opening selection does not send anything")
    t.press("ask")
    t.expect("aiChat") t.dialog("Сообщение")
    t.shot("aiKeyboard")
    local question="Почему рассказчик обращается к читателю?"
    t.submit(question)
    local r=sim.waitFor("aiChat").chat
    t.ok(r.quote==selected and #r.turns==2 and r.turns[1].text==question and r.turns[2].text==sim.answer,"question and actual parsed SSE answer")
    local messages=sim.requests[1].history
    t.ok(#sim.requests==1 and messages[1].role=="system" and messages[2].content:find(selected,1,true) and messages[3].content==question,"one request with selected text")
    t.shot("aiChat")
    t.press("message:2","hold") t.expect("aiMessage") t.shot("aiActions")
    t.press("copy")
    t.ok(require("device").input.getClipboardText()==sim.answer,"copied full unmodified response")
    t.wait(1.36)
    sim.answer="Это создаёт ощущение доверительного разговора."
    sim.ask("Что это даёт?")
    t.ok(#r.turns==4 and #sim.requests==2 and sim.requests[2].history[4].content==r.turns[2].text,"follow-up keeps the previous turn")
    t.shot("aiFollow")
    t.press("message:4","hold") t.press("annotate") t.wait(.35)
    local note=ui.annotation.annotations[1]
    t.ok(note and note.note==sim.answer and not t.layer(),"answer attached to actual book highlight")
end
