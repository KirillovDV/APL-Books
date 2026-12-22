return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    p:emit("LookupWord","мечтатель",true) t.wait(1)
    t.expect("definition") t.shot("aiDefinition")
    t.press("aiWord") t.expect("aiWord") t.shot("aiWord")
    t.press("buttons") t.press("option:1") t.expect("aiOptions") t.shot("aiWordSettings")
    t.press("option:1") t.press("option:1")
    t.press("back") t.press("back")
    sim.answer="**Мечтатель** — тот, кто склонен к мечтам."
    t.press("assistant_dictionary")
    local r=sim.waitFor("aiChat").chat
    t.ok(r.viewer and r.turns[2].text==sim.answer and #sim.requests==1,"original dictionary button calls Assistant")
    t.press("back") t.expect("aiWord") t.press("back") t.expect("definition")
    t.press("back") t.wait(.4)
    t.ok(t.top()==ui,"return to book after nested dictionary")
end
