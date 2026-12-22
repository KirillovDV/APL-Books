return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    local quote=sim.selectText()
    local ix=ui.highlight:saveHighlight(true)
    local entry=assert(ui.annotation.annotations[ix])
    entry.note="Тестовая пометка для анализа."
    ui.highlight:onClose() t.wait(.25)
    local s=p:open("aiHome") t.wait(.2)
    t.press("insights")
    for i,id in ipairs({3,5,6}) do
        local answer=({"Пересказ начала повести.","Главная тема пометок — одиночество.","Из пометок видно, что герой любит гулять."})[i]
        sim.answer=answer
        t.press("option:"..id) t.press("confirm")
        local r=sim.waitFor("aiChat").chat
        t.ok(r.viewer and #sim.requests==i and r.turns[2].text==answer,"Assistant book action "..id)
        if id>=5 then
            local sent=sim.requests[i].history
            t.ok(sent[#sent].content:find(entry.note,1,true),"annotation included on request "..id)
        end
        t.press("back") t.expect("aiOptions")
    end
    sim.answer="::title{Учебный пример}::\n::author{Пример автора}::\n::description{Тестовое описание книги.}::"
    t.press("option:4") t.press("confirm") t.wait(1.1)
    local d=t.top()
    t.ok(d.text and d.text:find("Учебный пример",1,true) and d.ok_callback,"identification proposes new metadata with explicit confirmation")
    t.shot("aiIdentify")
    require("ui/uimanager"):close(d) t.wait(.2)
    t.ok(ui.doc_props.title~="Учебный пример" and #sim.requests==4,"cancelled proposal does not edit metadata")
end
