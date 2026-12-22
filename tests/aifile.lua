return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    t.press("tab:library") t.wait(.5) t.press("details:1")
    t.shot("aiFileEntry") t.press("aiFile") t.expect("aiFile") t.shot("aiFile")
    t.press("chat")
    t.ok(t.expect("aiChat"):f().chat.info.title=="Белые ночи" and #sim.requests==0,"prepare metadata in chat without sending")
    t.press("back") t.press("file:3") t.press("cancel")
    t.ok(#sim.requests==0,"cancel identification before reading opening text")
    t.press("file:1") t.press("confirm")
    local r=sim.waitFor("aiChat").chat
    t.ok(r.viewer and r.turns[2].text==sim.answer and not t.reader(),"Assistant book information without opening reader")
    t.press("back") t.expect("aiFile")
end
