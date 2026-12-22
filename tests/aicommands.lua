return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local quote=sim.selectText()
    t.press("ai_assistant")
    for i,id in ipairs({"grammar","vocabulary","key_points","simplify","ELI5","historical_context","wikipedia"}) do
        t.press("more")
        sim.answer="Ответ на команду "..i
        t.press("prompt:"..id)
        local r=sim.waitFor("aiChat").chat
        local messages=assert(sim.requests[i]).history
        t.ok(#sim.requests==i and r.turns[2].text==sim.answer and r.quote==quote and r.turns[1].action==id,"correct handler and current quote for "..id)
        t.ok(messages[#messages].content:find(quote,1,true) and not messages[#messages].content:find("{highlight}",1,true),"quote expanded in "..id)
        t.press("back") t.expect("aiSelection")
    end
    t.press("more") t.press("prompt:quick_note") t.dialog("Быстрая заметка")
    t.submit("Запись к выделению") t.wait(3.2)
    local file=require("feature/notebook").getBookModeNotebookPath(a)
    local f=assert(io.open(file,"r")) local saved=f:read("*a") f:close()
    t.ok(saved:find("Запись к выделению",1,true) and saved:find(quote,1,true) and #sim.requests==7,"quick note with selection saved without a model call")
end
