return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local selected=sim.selectText()
    t.press("more") t.press("ai_assistant") t.expect("aiSelection")
    t.press("explain") local r=sim.waitFor("aiChat").chat
    t.ok(r.turns[1].text=="Объяснить" and r.turns[2].text==sim.answer,"built-in Explain prompt")
    local input=sim.requests[1].history
    t.ok(input[#input].content:find(selected,1,true) and not input[#input].content:find("{highlight}",1,true),"prompt contains actual text and no raw tag")
    t.press("back") t.expect("aiSelection")
    t.press("translate") local two=sim.waitFor("aiChat").chat
    t.ok(#two.turns==2 and two.turns[1].text=="Перевести" and #sim.requests==2,"independent translation")
    t.ok(two~=r and #r.turns==2 and r.turns[1].text=="Объяснить" and two.selection==r.selection,"commands do not mutate previous conversations")
    t.press("back") t.press("summarize") sim.waitFor("aiChat")
    t.press("back") t.press("more") t.expect("aiPrompts") t.shot("aiPrompts")
    t.press("prompt:dictionary")
    local dict=sim.waitFor("aiChat").chat
    t.ok(dict.viewer and dict.viewer.extra_buttons and dict.quote==selected and dict.turns[2].text==sim.answer,"original Dictionary result and vocabulary action")
    t.shot("aiDictionary")
    t.press("message:2","hold") t.shot("aiDictActions") t.press("back")
    t.press("back") t.expect("aiPrompts") t.press("back") t.expect("aiSelection")
    t.press("term_xray") local term=sim.waitFor("aiChat").chat
    t.ok(term.viewer and term.turns[2].text==sim.answer,"term X-Ray was handled by Assistant")
    t.press("quote")
    t.ok(t.top()==ui and not t.layer() and not ui.highlight.selected_text,"quote returns to book and clears selection")
end
