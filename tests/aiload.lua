return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    local json=require("rapidjson")
    local file=require("datastorage"):getSettingsDir().."/books-chats.json"
    p:save("aiHistory",true)
    local time=os.time()
    local turns={{role="user",text="Вопрос",raw="invalid"},{role="assistant",text="Ответ"}}
    local src={{source="",when=time,turns=turns,wire={{role="system",content="invalid"}},web=true,draft="invalid",context="chapter",
        info={title="Книга",author="Автор",file="invalid"}},
        {source="",when=time,turns={{role="user",text="Незавершённое сообщение"}}},
        {source="",when=time,turns={{role="assistant",text="Порядок"},{role="user",text="Неверный"}}},
        {source="/tmp/Books/01 Белые ночи.epub",when=time,turns=turns}}
    local f=assert(io.open(file,"wb")) f:write(json.encode(src)) f:close()
    t.press("ai")
    local s=t.expect("aiChat")
    local r=s:f().chat
    t.ok(#p.ai.log.list(p)==1 and r.turns[1].text=="Вопрос" and r.info.title=="Книга","only well-formed conversations in correct scope restored")
    t.ok(not r.wire and not r.turns[1].raw and not r.web and not r.info.file and not r.draft and not r.context,"ignore internal fields in local history")
    sim.ask("А дальше?")
    local sent=sim.requests[1]
    t.ok(#sent.history==4 and sent.history[2].content=="Вопрос" and sent.history[3].content=="Ответ" and sent.opts.use_websearch=="none","only visible exchanges become restored request history")
    t.press("history") t.press("clear") t.press("confirm")
    f=assert(io.open(file,"rb")) local left=json.decode(f:read("*a")) f:close()
    t.ok(#left==1 and left[1].source==src[4].source and not left[1].turns[1].raw,"clearing Home does not erase book history")
end
