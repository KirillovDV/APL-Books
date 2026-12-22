return function(t)
    local M=require("ui/uimanager")
    local dev=require("device")
    t.wait(3.2)
    local ui=t.reader()
    local doc=ui.document
    G_reader_settings:makeTrue("footnote_link_in_popup")
    local function tap(n)
        local items=doc:getPageLinks(false)
        local item=items[n]
        print("LINKS",#items,items[1] and require("dkjson").encode(items[1]))
        local x=(item.start_x+item.end_x)/4
        local segment=item.segments[1]
        local y=(segment.y0+segment.y1)/4
        t.tap(x,y) t.wait(.21)
    end
    tap(1) local s=t.expect("link") t.shot("link")
    t.ok(s:f().url=="https://example.invalid/book","published URI is shown without opening website")
    t.press("link:1")
    t.ok(not t.layer() and dev.input.getClipboardText()=="https://example.invalid/book","native link copy")
    tap(2) local note=t.expect("footnote"):f()
    t.ok(note.text:find("Северная столица"),"actual footnote content")
    t.shot("footnote")
    t.press("richNote") t.wait(.25)
    t.shot("richNote")
    t.ok(t.top().books_footnote and t.top().htmlwidget,"full rich footnote is still accessible")
    t.top():onClose() t.wait(.2)
    tap(2) t.press("follow") t.wait(.47)
    t.ok(ui:getCurrentPage()>1,"follow note")
    ui.link:onGoBackLink() t.wait(.41)
    t.ok(ui:getCurrentPage()==1,"native link stack returns to text")
end
