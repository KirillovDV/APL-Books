return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local p=ui.books
    p:emit("AskAIQuestion") t.wait(.18)
    sim.answer="## Ночь в Петербурге\n\nВ повести **Достоевского** особенно важен образ города.\n\n"..string.rep("Рассказчик гуляет по улицам города и мечтает о встрече.\n\n",43).."Конец."
    local r=sim.ask("Какие образы встречаются в книге?")
    t.press("message:2") t.wait(.3)
    local view=t.top()
    local function button(id)
        for _,hit in ipairs(view.books_hits) do
            if hit.id==id then t.tap(hit.x+hit.w/2,hit.y+hit.h/2) return end
        end
        error("missing article control "..id)
    end
    t.ok(view.books_article and view.scroll_text_w.htmlbox_widget.page_count>1,"original Markdown page layout")
    t.shot("aiFullAnswer")
    button("next")
    t.ok(view.scroll_text_w.htmlbox_widget.page_number==2,"turn page in HTML")
    t.swipe(346,241,"east")
    t.ok(view.scroll_text_w.htmlbox_widget.page_number==1,"swipe back without closing")
    button("find") t.submit("рассказчик") t.wait(.3)
    t.ok(view._find_next,"find in HTML")
    t.shot("aiFound")
    button("appearance") t.expect("aiReadOptions") t.shot("aiReadOptions")
    t.press("models") t.expect("aiModels") t.press("back")
    t.press("size") t.expect("aiTextSize") t.press("more") t.shot("aiTextSize") t.press("apply")
    t.press("response_justified") t.press("back") t.wait(.25)
    t.ok(t.top()==view and a.settings:isTrue("response_justified") and a.settings:readSetting("response_font_size")==21,"rebuild with typography controls")
    view:handleTextSelection("города") t.wait(.2)
    t.expect("aiReadSelection") t.shot("aiReadSelection")
    t.press("copy") t.wait(2.5)
    t.ok(require("device").input.getClipboardText()=="города","selected text copied from rich viewer")
    button("back") t.expect("aiChat")
    t.ok(t.top()==t.layer() and t.layer():f().chat==r,"close returns to prior message")
end
