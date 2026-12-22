return function(t)
    local M=require("ui/uimanager")
    t.wait(3.05)
    local ui=t.reader()
    local p=ui.books
    local doc=ui.document
    local header=ui.crelistener
    local footer=ui.view.footer
    local original=assert(p.restore_indicators)
    t.ok(ui.config.configurable.status_line==0,"preserved CRE status preference")
    t.ok(doc:getHeaderHeight()==0 and p.header_text and p.header_text~="","native raster header replaced by text")
    t.shot("altHeader")
    header.reading_percent=1
    header:addAdditionalHeaderContent(function() return "Глава I" end)
    header:onUpdateHeader()
    t.wait(.18)
    t.ok(p.header_text:match("Глава I") and p.header_text:find("%%"),"chapter and plugin data preserved")
    t.tap(578,801) t.press("readerSettings") t.press("indicators")
    t.ok(p:get("indicators"),"indicators enabled")
    t.press("indicators","hold")
    t.expect("native")
    t.layer():close() t.wait(.26)
    local old=footer:genFooterText()
    t.ok(old and old~="" and ui.view.footer_visible,"footer generates data")
    t.shot("indicators")
    p:emit("GotoRelativePage",1) t.wait(.38)
    t.ok(ui:getCurrentPage()>1 and not p.layer,"turn with indicators")
    local text=p.header_text
    t.ok(text and text:find(tostring(ui:getCurrentPage())),"header tracks page change")
    t.swipe(330,38,"south")
    local s=t.expect("control")
    local previous=ui.view.paintTo
    local draws=0
    ui.view.paintTo=function(self,...)
        draws=draws+1
        return previous(self,...)
    end
    header:updateHeader()
    footer:onUpdateFooter(true)
    t.wait(.22)
    ui.view.paintTo=previous
    t.ok(draws==0,"timer updates never redraw hidden page")
    s:back() t.wait(.22)
    ui.config.configurable.status_line=1
    p:emit("SetStatusLine",1)
    t.wait(.28)
    t.ok(doc:getHeaderHeight()==0,"disable alternate header")
    t.tap(318,399) t.ok(not p.chrome,"hide both status lines with center tap")
    t.shot("indicatorsHidden")
    t.tap(318,399) t.tap(575,801) t.press("readerSettings") t.press("indicators")
    t.ok(not p:get("indicators"),"return to minimal page numbers")
    t.layer():close() t.wait(.13)
    p:emit("ToggleFooterMode") t.wait(.16)
    t.ok(p:get("indicators"),"shortcut uses Books indicators")
    p:read("/tmp/Books/09 Pages.pdf") t.wait(1.28)
    t.ok(t.reader().paging and t.reader().books:get("indicators") and not p.restore_indicators,"clean teardown and PDF indicator preference")
    t.shot("pdfIndicators")
end
