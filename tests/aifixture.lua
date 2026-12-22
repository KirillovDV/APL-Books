-- Only in the networkless SDL container. Exercise the real Assistant
-- controller, including the pipe, subprocess, SSE and message parser.
return function(t)
    t.wait(3.12)
    local ui=t.ui()
    local a=assert(ui.assistant)
    local q=assert(a.querier)
    t.ok(ui.books.ai and a.books_owner==ui.books and q.books_owner==ui.books,"Books attached to real Assistant 1.22")
    t.ok(q:getEffectiveModel()=="deepseek-flash","test model from Assistant")
    local sim={requests={},mode="text",answer="Рассказчик вспоминает, какой светлой была петербургская ночь. Он обращается к читателю как к старому знакомому."}
    require("utils/net").runWhenOnlineFast=function(run) return run() end
    q.handler.can_fetch_models=true
    function q.handler:FetchModels()
        if sim.modelsFail then return nil,"timeout" end
        return {{id="deepseek-flash"},{id="deepseek-reasoner"},{id="new-model"}}
    end
    function q.handler:query(history,opts)
        sim.requests[#sim.requests+1]={history=history,opts=opts,provider=q.provider_name,model=q:getEffectiveModel()}
        if sim.mode=="denied" then return nil,"HTTP 401 (test-private-value)" end
        if sim.mode=="timeout" then return nil,"network timeout (test-private-value)" end
        local answer=sim.answer
        if not opts.use_stream_mode then return answer end
        local ffi=require("ffi")
        local write=require("ffi/util").writeToFD
        local json=require("rapidjson")
        local first="Петербургская ночь"
        return function(_,fd)
            local function send(v) write(fd,"data: "..json.encode({choices={{index=0,delta={content=v}}}}).."\n\n") end
            if sim.mode=="slow" then
                send(first) ffi.C.usleep(1450000)
            elseif sim.mode=="phases" then
                write(fd,"data: "..json.encode({choices={{index=0,delta={reasoning_content="Тестовый промежуточный фрагмент"}}}}).."\n\n")
                send(first)
                ffi.C.usleep(1800000)
            elseif sim.mode=="drop" then
                write(fd,"data: [DONE]\n\n")
                return
            end
            send(answer)
            write(fd,"data: [DONE]\n\n")
        end
    end
    function sim.selectText()
        t.gesture("hold",95,186) t.gesture("hold_pan",389,186) t.gesture("hold_release",390,186)
        t.expect("selection")
        return ui.highlight.selected_text.text
    end
    function sim.waitFor(name,extra)
        for _=1,70 do
            local s=t.layer()
            if s and s:f().name==name and t.top()==s and not (s:f().chat and s:f().chat.busy) then break end
            t.wait(.1)
        end
        t.wait(extra or .15)
        local l=t.expect(name)
        t.ok(t.top()==l,name.." ready")
        return l:f()
    end
    function sim.ask(text)
        t.press("input") t.dialog("Сообщение")
        t.submit(text)
        return sim.waitFor("aiChat").chat
    end
    return sim,a,q,ui
end
