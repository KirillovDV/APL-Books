return function(t)
    t.wait(3.15)
    local ui=t.reader()
    local function open()
        t.tap(578,803) t.press("toc") t.press("tools") t.press("chapters") t.expect("chapters")
    end
    open()
    local h=ui.handmade
    t.ok(not h.toc_enabled and #ui.toc.toc==6,"publisher TOC initially active")
    t.press("enableToc") t.press("add") t.press("title") t.submit("Прогулка по Петербургу")
    t.press("number") t.submit("3")
    t.shot("tocedit") t.press("save")
    t.ok(h.toc_enabled and #h.toc==1 and h.toc[1].xpointer,"custom TOC uses live XPointer")
    local xp=h.toc[1].xpointer
    t.press("add") t.press("title") t.submit("Вступление") t.press("save")
    t.ok(#h.toc==2 and h.toc[1].page==1 and h.toc[2].page==3,"custom chapters sorted")
    t.shot("chapters")
    t.press("heading:2") t.press("title") t.submit("Знакомство") t.press("save")
    t.ok(h.toc[2].xpointer==xp and h.toc[2].title=="Знакомство","title edit keeps anchor")
    t.press("heading:1") t.press("delete") t.press("confirm")
    t.ok(#h.toc==1 and h.toc[1].page==3,"remove one custom chapter")
    t.press("back") t.press("back") t.press("chapter:1")
    t.ok(ui:getCurrentPage()==3,"jump via custom chapter")
    ui:onHome() t.wait(1.2) t.press("read") t.wait(1.1)
    ui=t.reader() h=ui.handmade
    t.ok(h.toc_enabled and h.toc[1].title=="Знакомство","saved custom TOC survives reopening")
    open() t.press("enableToc") t.press("back") t.press("back")
    t.ok(not h.toc_enabled and #ui.toc.toc==6,"publisher TOC restored")
end
