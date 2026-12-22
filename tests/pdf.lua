return function(t)
    t.wait(3)
    local ui=t.ok(t.reader(),"PDF reader opened")
    local cfg=ui.config.configurable
    t.ok(ui.paging and ui.document:getPageCount()==3,"MuPDF pagination")
    local p=ui.books
    t.shot("pdf")
    t.tap(294,790)
    t.ok(ui:getCurrentPage()==2,"PDF next")
    t.tap(54,790) t.ok(ui:getCurrentPage()==1,"PDF previous")
    t.tap(320,399) t.ok(not p.chrome,"PDF with no overlay") t.shot("pdfPlain")
    t.tap(320,399)
    t.tap(49,80) t.expect("pages") t.wait(1)
    t.shot("pdfPages") t.press("page:3")
    t.ok(ui:getCurrentPage()==3,"PDF page browser")
    t.tap(555,792) t.expect("readmenu") t.shot("pdfMenu")
    t.press("mark") t.ok(ui.bookmark:isPageBookmarked(),"PDF bookmark")
    t.shot("pdfMarked")
    t.ok(not p.detached and not ui.view.dogear.icon.dimen,"PDF bookmark painted by Books")
    t.tap(550,793) t.press("themes") t.expect("options")
    t.shot("kopt")
    for i,group in ipairs(ui.config.options) do
        t.press("group:"..i)
        t.expect("optionGroup")
        for _,opt in ipairs(group.options) do
            local s=t.layer()
            local row=s:docOption(opt,i)
            print("ACTIVE",opt.name,row.disabled,row[1],row[4])
            if not row.disabled then
                t.press("option:"..opt.name)
                t.expect("option")
                t.press("back")
            end
        end
        t.press("back")
    end
    t.press("group:6") t.press("option:contrast") t.shot("pdfContrast")
    t.press("choice:3") t.ok(cfg.contrast==ui.config.options[6].options[1].values[3],"KOPT contrast")
    t.press("back") t.press("back") t.press("search")
    local s=t.expect("searchBook")
    s:searchText(s:f(),"Paperwhite") t.wait(1.1)
    t.ok(#s:f().results==3,"MuPDF text search")
    t.press("result:2") t.wait(.5)
    t.ok(ui:getCurrentPage()==2,"MuPDF result jump")
    t.shot("pdfResult")
    local before=cfg.trim_page
    t.tap(322,416)
    t.ok(not p.search_highlight and next(ui.view.highlight.temp)==nil,"clear temporary PDF search highlight")
    t.tap(405,785) t.wait(.3) t.stack() t.shot("crop")
    t.ok(ui.cropping and ui.cropping.books_panel==t.top(),"Books crop dialog")
    local panel=t.expect("crop")
    local function rect() return ui.cropping.bbox_widget.screen_bbox end
    local function pan(x,y,tx,ty)
        t.gesture("pan",tx,ty,{start_pos={x=x*2,y=y*2},relative={x=(tx-x)*2,y=(ty-y)*2}})
    end
    pan(175,750,250,750)
    local first=rect().x0
    pan(175,750,440,750)
    t.ok(rect().x0>first and panel:f().percent>12,"crop follows pan before release")
    t.gesture("pan_release",443,750) t.shot("cropMoving")
    first=rect().x0
    local top=rect().y0/2
    pan(first/2,top,first/2+28,top+26)
    t.gesture("pan_release",first/2+29,top+27)
    t.ok(rect().x0==first+58 and rect().y0==2*top+54,"draggable PDF corner")
    t.shot("cropCustom")
    first=rect().x0
    t.swipe(239,390,"east",130)
    t.ok(rect().x0==first+13,"precise adjustment by one tenth of gesture distance")
    t.press("cancel") t.wait()
    t.ok(t.top()==ui,"cancel crop")
    t.ok(cfg.trim_page==before and p.chrome,"crop cancel restores the previous trim and toolbar")
    t.tap(405,785) t.wait(.3)
    t.expect("crop")
    pan(175,750,261,750)
    p:emit("SwapRotation") t.wait(.45)
    t.ok(t.top()==ui and not ui.cropping.books_panel and cfg.trim_page==before and p.chrome,"rotation cancels crop and restores view")
    p:emit("SwapRotation") t.wait(.5)
    t.tap(405,785) t.wait(.3)
    t.expect("crop")
    t.tap(318,750)
    local expected=ui.cropping.bbox_widget:getModifiedPageBBox()
    t.press("apply") t.wait(.75)
    local actual=ui.document.bbox[2]
    t.ok(t.top()==ui and p.chrome and actual.x0==expected.x0 and actual.y1==expected.y1,"real PDF BBox applied and bars restored")
    t.shot("cropped")
    if not p.chrome then t.tap(320,412) end
    t.swipe(320,840,"north",520) t.wait(.7)
    t.ok(t.fm() and not t.reader(),"closed PDF")
end
