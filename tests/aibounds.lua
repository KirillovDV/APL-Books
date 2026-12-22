return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    local log=p.ai.log
    local file=require("datastorage"):getSettingsDir().."/books-chats.json"
    local function records()
        local f=assert(io.open(file,"rb"))
        local data=require("rapidjson").decode(f:read("*a"))
        f:close()
        return data
    end
    local chats={}
    for i=1,20 do
        local r=log.new(p)
        r.turns={{role="user",text="Вопрос "..i},{role="assistant",text="Ответ "..i}}
        log.remember(p,r)
        chats[i]=r
    end
    t.ok(log.persist(p,true) and #records()==20,"save twenty separate chats")
    for i=1,21 do
        local r=log.new(p)
        r.draft="Черновик "..i
        log.remember(p,r)
    end
    local items=log.list(p)
    t.ok(#items==40 and items[20].draft=="Черновик 2" and items[40]==chats[1],"drafts have a separate bounded memory budget")
    chats[1].label="Самый первый"
    t.ok(log.update(p,chats[1]) and #records()==20 and records()[20].label=="Самый первый","saving edits keeps all completed conversations")
    t.press("ai") local s=t.expect("aiChat")
    t.ok(s:f().chat==items[1] and #sim.requests==0,"latest draft available without sending")
    t.press("history")
    local f=t.expect("aiHistory"):f()
    t.ok(f.pages>1,"long history paginates")
    local function jump(index)
        local page
        for n=1,f.pages do
            f.page=n s:refresh() t.wait(.12)
            for _,h in ipairs(s.hits) do
                if h.id=="chat:"..index then page=n break end
            end
            if page then break end
        end
        assert(page,"chat is missing")
        t.press("chat:"..index)
        return t.expect("aiChat"):f().chat
    end
    local first=jump(40)
    t.ok(first==chats[1] and first.label=="Самый первый","switch to oldest chat on last page")
    t.press("history") f=t.expect("aiHistory"):f()
    local next_chat=jump(1)
    t.press("send") sim.waitFor("aiChat")
    local saved=records()
    t.ok(#saved==20 and saved[1].turns[1].text=="Черновик 21" and saved[20].turns[1].text=="Вопрос 2","only a successful new exchange rotates the saved history")
    t.ok(#log.list(p)==39 and not next_chat.draft,"draft was promoted once")
    for _,item in ipairs(saved) do assert(not item.draft and #item.turns>0) end
    t.ok(log.persist(p,false),"remove temporary disk history")
end
