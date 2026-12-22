return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    t.gesture("hold",163,217) t.gesture("hold_pan",294,217) t.gesture("hold_release",294,217)
    t.expect("selection") t.press("ai_assistant")
    local chat=t.expect("aiSelection"):f().chat
    t.ok(chat.quote:find("Paperwhite",1,true) and chat.page==1,"fixed-layout selection and page")
    t.shot("aiPDF")
    t.press("ask")
    t.submit("Что выделено?")
    sim.waitFor("aiChat") t.press("quote") t.wait(.3)
    t.ok(t.top()==ui and not t.layer() and ui:getCurrentPage()==1,"exit via PDF quotation")
    p:emit("GotoPage",2) t.wait(.35)
    p:emit("AskAIQuestion") t.wait(.12)
    t.press("history") t.press("chat:1") t.press("quote") t.wait(.42)
    t.ok(ui:getCurrentPage()==1 and not t.layer(),"saved chat returns to original fixed page from another page")
end
