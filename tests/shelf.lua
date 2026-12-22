return function(t)
    local RC=require("readcollection")
    local DS=require("docsettings")
    t.wait(3)
    local ui=t.reader()
    local p=ui.books
    local file=ui.document.file
    local title=ui.doc_props.title
    local other="/tmp/Books/09 Pages.pdf"
    local rating=ui.doc_settings:readSetting("summary",{}).rating
    p:emit("GotoRelativePage",1) t.wait(.26)
    local page=ui:getCurrentPage()
    t.ok(page>1,"left first page of EPUB")
    RC:addItem(other,"favorites") RC:write()
    p:emit("ShowColl") t.wait(.5)
    local s=t.expect("collection")
    t.ok(s:f().id.name=="favorites","favorites opened over the reader")
    t.shot("readerFavorites")
    t.press("details:1") t.press("review") t.press("star:4") t.press("save")
    t.ok(DS:open(other):readSetting("summary").rating==4,"saved rating of another document")
    t.ok(ui.doc_settings:readSetting("summary",{}).rating==rating,"no rating change to the open book")
    t.press("info") t.expect("info")
    t.press("metadata") t.expect("metadata")
    t.press("title") t.submit("Альбом") t.press("save") t.wait(.5)
    t.ok(ui.bookinfo.getCustomProp("title",other)=="Альбом" and ui.doc_props.title==title,"metadata isolated by filename")
    t.press("back") t.press("open") t.wait(1.3)
    ui=t.reader()
    t.ok(ui.document.file==other and ui.doc_props.title=="Альбом","open different book from favorites")
    ui.books:emit("ShowHist") t.wait(.55)
    s=t.expect("collection")
    t.shot("readerHistory")
    local data=ui.books:catalog()
    local pos
    for i,b in ipairs(data.history) do if b.file==file then pos=i break end end
    t.press("book:"..assert(pos)) t.wait(1.3)
    ui=t.reader()
    t.ok(ui.document.file==file and ui:getCurrentPage()==page,"resume previous document at its original position")
    ui.books:save("startup",false)
    ui.books:emit("ShowMenu") t.wait(.16)
    t.press("filemanager") t.wait(1)
    t.expect("files")
    t.ok(not t.reader(),"file tab exits to Books even without autostart")
end
