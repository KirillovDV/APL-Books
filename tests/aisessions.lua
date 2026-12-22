return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    local s=t.expect("home")
    t.shot("aiHomeButton")
    t.press("ai") t.expect("aiChat") t.shot("aiGeneral")
    t.ok(#sim.requests==0 and not s:f().chat.quote and not s:f().chat.info,"Home never sends a book or a question on entry")
    sim.answer="Можно начать с коротких рассказов."
    local one=sim.ask("Что почитать за вечер?")
    local h=sim.requests[1].history
    t.ok(#h==2 and h[1].role=="system" and h[2].content=="Что почитать за вечер?","exact standalone question without library metadata")
    t.press("plus") t.press("rename") t.submit("Короткие рассказы")
    t.ok(one.label=="Короткие рассказы","name a conversation")
    t.press("newChat") t.ok(#s:f().chat.turns==0 and #p.ai.log.list(p)==1,"new conversation keeps previous thread")
    sim.answer="В лирике важны ритм и звук."
    local two=sim.ask("С чего начать знакомство с поэзией?")
    t.ok(two~=one and #sim.requests[2].history==2,"independent model request after New")
    t.press("history") t.expect("aiHistory") t.shot("aiSwitch")
    t.press("chat:2") t.expect("aiChat")
    t.ok(s:f().chat==one and #s.stack==2,"switch to earlier chat in place")
    sim.answer="Попробуй «Хамелеон» или «Тоску» Чехова."
    sim.ask("А что у Чехова?")
    h=sim.requests[3].history
    t.ok(#h==4 and h[2].content==one.turns[1].text and h[3].content==one.turns[2].text and h[4].content==one.turns[3].text,"follow-up uses the selected conversation only")
    t.press("back") t.expect("home") t.press("ai")
    t.ok(s:f().chat==one and #sim.requests==3,"short press resumes active conversation")
    t.press("back") t.press("ai","hold") t.expect("aiHistory")
    t.press("chat:2") t.ok(s:f().chat==two and #s.stack==2,"hold AI on Home jumps to history")
    t.press("plus") t.press("reset") t.expect("confirm") t.shot("aiReset")
    t.press("cancel") t.ok(#p.ai.log.list(p)==2 and #two.turns==2,"cancel reset preserves both conversations")
    t.press("reset") t.press("confirm") t.expect("aiChat")
    local fresh=s:f().chat
    t.ok(fresh~=two and #fresh.turns==0 and not fresh.wire and not fresh.draft and not fresh.info and not fresh.quote,"reset clears hidden and visible state")
    t.ok(#p.ai.log.list(p)==1 and p.ai.log.list(p)[1]==one and a.querier==q,"reset does not change unrelated chat or provider")
    t.press("back") t.press("ai")
    t.ok(s:f().chat==fresh,"Home stays in reset session")
    sim.answer="Да."
    sim.ask("Начнём?")
    t.ok(#sim.requests[4].history==2,"no previous prompt after reset")
    t.press("history") t.press("clear") t.press("confirm")
    t.ok(#p.ai.log.list(p)==0,"clear only this history")
    t.press("back") t.expect("aiChat")
    t.ok(#s:f().chat.turns==0 and not s:f().chat.wire,"deleted chats cannot reappear with Back")
end
