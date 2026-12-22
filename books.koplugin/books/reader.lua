-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Per-document view module. KOReader still owns page turns, positions, search,
-- the rendering pipeline and annotation storage.
local M=require("ui/uimanager")
local Device=require("device")
local Screen=Device.screen
local Canvas=require("books/canvas")
local Render=require("ui/renderimage")
local logger=require("logger")
local floor,min,max=math.floor,math.min,math.max
local Reader={}
local Indicators=require("books/indicators")
local Raster=require("books/raster")

local function units(value)
    return floor(value*min(Screen:getWidth(),Screen:getHeight())/636*1000/Screen:scaleBySize(1000)+.5)
end

-- Reserve the header/footer in actual CRE layout, but don't persist that
-- reservation to the user's own copt_* margins. All margin changes still go
-- through ReaderTypeset (including rotation and ConfigDialog).
function Reader.prepare(p)
    local ui,doc=p.ui,p.document
    Indicators.prepare(p)
    if ui.paging then
        -- New fixed-layout documents should open as one complete sheet. Any
        -- existing per-book setting or explicit global preference wins.
        if doc.is_new and p:get("reader",true) then
            local prefs=ui.doc_settings
            local function unset(key) return prefs:hasNot(key) and G_reader_settings:hasNot(key) end
            if unset("kopt_page_scroll") and unset("kopt_zoom_mode_genus") and unset("kopt_zoom_mode_type")
               and unset("zoom_mode") and unset("kopt_trim_page") then
                prefs:saveSetting("zoom_mode","page")
                prefs:saveSetting("kopt_trim_page",3)
                prefs:saveSetting("kopt_page_scroll",0)
            end
        end
        return
    end
    if not ui.typeset or not doc.setPageMargins then return end
    local original=doc.setPageMargins
    p.original_margins=original
    doc.setPageMargins=function(d,l,t,r,b)
        if p:get("reader",true) and not p.dead and not p.detached then
            local scale=min(Screen:getWidth(),Screen:getHeight())/636
            local reserved_top=floor(scale*103+.5)
            local reserved_bottom=floor(scale*72+.5)
            t=max(t,reserved_top)
            b=max(b,reserved_bottom)
        end
        return original(d,l,t,r,b)
    end
    ui:registerPostInitCallback(function()
        if not p:get("reader",true) or not doc.is_new then return end
        p:protect(function()
            local conf=ui.config.configurable
            local function use(key)
                return G_reader_settings:hasNot("copt_"..key) and ui.doc_settings:hasNot("copt_"..key)
            end
            if use("font_size") then
                conf.font_size=max(12,units(21))
                doc:setFontSize(Screen:scaleBySize(conf.font_size))
            end
            if use("line_spacing") then
                conf.line_spacing=112
                doc:setInterlineSpacePercent(conf.line_spacing)
            end
            if not G_reader_settings:has("cre_font") and ui.doc_settings:hasNot("font_face") then
                local primary="FreeSerif"
                for _,entry in pairs(require("fontlist").fontinfo) do
                    if entry[1].name=="Times New Roman" then primary="Times New Roman" break end
                end
                ui.font:onSetFont(primary)
            end
            if use("h_page_margins") then
                local side=units(48)
                conf.h_page_margins={side,side}
                ui.typeset:onSetPageHorizMargins(conf.h_page_margins)
            end
        end)
    end)
end

local function dimensions(owner)
    local width,height=Screen:getWidth(),Screen:getHeight()
    local scale=min(width,height)/636
    owner.scale=scale
    return width/scale,height/scale,scale
end

local function overlayPDF(p,c,page,total,menu)
    local w,h=c.w,c.h
    local max_h=h-(p:get("indicators",false) and 265 or 238)
    local preview=Render:scaleBlitBuffer(c.bb,c:px(w*max_h/h),c:px(max_h),false)
    c:rect(0,0,w,h,c.bg)
    local ix=floor((Screen:getWidth()-preview:getWidth())/2)
    p.pdf_frame={x=ix,y=c:px(123),w=preview:getWidth(),h=preview:getHeight(),
        sx=preview:getWidth()/c.bb:getWidth(),sy=preview:getHeight()/c.bb:getHeight()}
    c.bb:blitFrom(preview,ix,p.pdf_frame.y,0,0,p.pdf_frame.w,p.pdf_frame.h)
    preview:free()
    c:status()
    local suffix=p.document.file:match("%.([%w]+)$") or "PDF"
    local label=(p.ui.doc_props.display_title or p.ui.doc_props.title or "").." · "..suffix:upper()
    c:center(label,w/2,79,w-206,23,"display")
    local function open(view)
        return function() p:open(view) end
    end
    if not menu then
        c:circle("pages","grid",47,80,open("pages"),{color=c.sheet,hold=open("toc")})
        Indicators.bottom(p,c,page,total)
        c:circle("previous","back",54,h-59,function() if page>1 then p:emit("GotoRelativePage",-1) end end,{color=c.sheet})
        c:center(page..L(" из ")..total,174,h-59,171,18,nil,c.low)
        c:hit("pageJump",88,h-89,175,60,open("jump"))
        c:circle("next","next",296,h-59,function() if page<total then p:emit("GotoRelativePage",1) end end,{color=c.sheet})
        c:circle("crop","crop",w-230,h-59,function()
            p:startBookCrop()
            p.ui.config.configurable.trim_page=0
            p:emit("PageCrop","manual")
        end,{color=c.sheet})
        c:pill("pdf",suffix:upper(),w-155,h-84,122,50,open("readmenu"),{icon="tools",hold=open("allMenus")})
    end
end

local function draw(p,bb)
    p.reader_hits={}
    if p.dead or p.detached or not p:get("reader",true) then return end
    local ui=p.ui
    if not ui.document or ui.tearing_down or ui.config.config_dialog then return end
    if bb~=Screen.bb or bb:getWidth()~=Screen:getWidth() or bb:getHeight()~=Screen:getHeight() then return end
    p.pdf_frame=nil
    local layer=p.layer
    local menu=layer and layer:f().name=="readmenu"
    if not p.chrome and not menu and not p.focus and (ui.paging or ui.doc_settings:readSetting("books_theme",1)==1) then return end
    local c=Canvas.new(bb,p)
    local page,total=ui:getCurrentPage(),ui.document:getPageCount()
    if not page or not total or total<1 then return end
    if ui.paging then
        if p.chrome or menu then overlayPDF(p,c,page,total,menu) end
    else
        local w,h=c.w,c.h
        local tint=ui.doc_settings:readSetting("books_theme",1)
        -- Preserve the page's native antialiasing and selection geometry.
        if tint==2 or tint==3 or tint==5 or tint==6 then
            local gray=({[2]=11,[3]=25,[5]=18,[6]=6})[tint]
            local opacity=(c.night and ({[2]=0,[3]=36,[5]=51,[6]=24})[tint] or gray)/255
            if opacity>0 then Raster.shade(bb,0,0,bb:getWidth(),bb:getHeight(),false,opacity) end
            if tint==2 and c.night then Raster.shade(bb,0,0,bb:getWidth(),bb:getHeight(),true,.23) end
        end
        if p.focus then
            local center=c:px(h*(p.focus_y or .45))
            local dh=Screen:scaleBySize(ui.config.configurable.font_size)*2
            Raster.shade(bb,0,0,bb:getWidth(),max(0,center-dh),c.night,.4)
            Raster.shade(bb,0,center+dh,bb:getWidth(),max(0,bb:getHeight()-center-dh),c.night,.4)
        end
        local function open(name)
            return function() p:open(name) end
        end
        if p.chrome or menu then
            local left=ui.toc:getChapterPagesLeft(page,true) or ui.document:getTotalPagesLeft(page)
            Indicators.top(p,c,page,total,max(0,left or total-page)..L(" стр. до конца главы"))
            if not menu then
                c:circle("menu","reading",w-58,h-45,open("readmenu"),{color=c.sheet,hold=open("allMenus")})
                c:border(w-83,h-70,50,50,c.line,25)
                c:hit("remaining",100,45,w-200,51,open("toc"))
            end
            if not Indicators.bottom(p,c,page,total) then
                c:center(page..L(" из ")..total,w/2,h-45,283,18,nil,c.low)
            end
            c:hit("pageJump",w/2-132,h-71,264,59,open("jump"),open("skim"))
        end
    end
    -- The bookmark belongs to the heading. It disappears with the
    -- controls, so a marked page can also be read without any chrome.
    if (p.chrome or menu) and ui.view.dogear_visible then
        local w,cy=c.w,ui.paging and 80 or 70
        c:icon("mark",w-48,cy,25,false,true)
        c:hit("bookmark",w-74,cy-25,52,50,function() p:emit("ToggleBookmark") end,function() p:open("toc",{section=2}) end)
    end
    p.reader_hits=c.hits
end

local function clearSearch(p)
    if not p.search_highlight then return end
    local id=p.search_highlight
    p.search_highlight=nil
    if p.ui.highlight and not p.ui.highlight.selected_text then
        p.ui.highlight:clear(id)
        M:setDirty(p.ui,"ui")
    end
end

local function onTap(p,ges,holding)
    if not p:get("reader",true) or p.detached or p.layer or p.ui.config.config_dialog then return end
    clearSearch(p)
    local w,h,scale=dimensions(p)
    local x,y=ges.pos.x/scale,ges.pos.y/scale
    if p.chrome then
        for _,b in ipairs(p.reader_hits or {}) do
            if x>=b.x and x<b.x+b.w and y>=b.y and y<b.y+b.h then
                local fn=holding and b.hold or not holding and b.tap
                if fn then
                    p:protect(fn)
                    return true
                end
            end
        end
        if not holding and y<40 then p:open("control") return true end
    end
    if holding then return end
    if y<98 or y>=h-74 then return true end
    local center=math.abs(x/w-.5)<p:get("center",42)/200
    if p.focus and y>100 and y<h-70 and center then
        p.focus_y=y/h
        M:setDirty(p.ui,"ui")
        return true
    end
    if center and y>h*.16 and y<h*.84 then
        p.chrome=not p.chrome
        M:setDirty(p.ui,"ui")
        return true
    end
end

function Reader.attach(p)
    local ui=p.ui
    p.chrome=p:get("reader",true)
    p.reader_hits={}
    function p:toggleFocus()
        self.focus=not self.focus self.focus_y=nil self.chrome=true
        if self.layer then self.layer:close() end
        M:setDirty(self.ui,"ui")
    end
    -- The engine still maintains the bookmark and footer state. Point
    -- its local refresh at the new header symbol, including after rotation.
    local dogear=ui.view.dogear
    if dogear then
        local old,region=dogear.paintTo,dogear.getRefreshRegion
        dogear.paintTo=function(d,...)
            if p.detached or p.dead then return old(d,...) end
        end
        dogear.getRefreshRegion=function(d)
            if p.detached or p.dead then return region(d) end
            local c=Canvas.new(nil,p)
            return require("ui/geometry"):new{x=c:px(c.w-72),y=c:px(ui.paging and 56 or 46),w=c:px(48),h=c:px(48)}
        end
    end
    local flipping=ui.view.flipping
    if flipping then
        for key,name in pairs({flipping_widget="pages",bookmark_flipping_widget="mark",
                long_hold_widget="hand",select_mode_widget="edit"}) do
            local icon=flipping[key]
            if icon then
                icon.paintTo=function(widget,bb,x,y)
                    local c=Canvas.new(bb,p)
                    local size=widget:getSize()
                    size.x,size.y=x,y
                    widget.dimen=size
                    c:icon(name,(x+size.w/2)/c.s,(y+size.h/2)/c.s,min(size.h/c.s,22))
                end
            end
        end
    end
    Raster.attach(p)
    require("books/pageframe").attach(p)
    Indicators.attach(p)
    local footer=ui.view.footer
    local changed=footer.onFrontlightStateChanged
    footer.onFrontlightStateChanged=function(f,...)
        if not p.adjusting_light and changed then return changed(f,...) end
    end
    local paint=footer.paintTo
    footer.paintTo=function(f,...)
        if not p:get("reader",true) or p.detached or ui.config.config_dialog then return paint(f,...) end
    end
    function p:startBookCrop()
        self.before_crop={trim=ui.config.configurable.trim_page,chrome=self.chrome}
        self.chrome=false
    end
    require("books/crop").attach(p)
    if ui.status then
        local original=ui.status.onEndOfBook
        ui.status.onEndOfBook=function(status,...)
            -- Custom user-selected actions (e.g., open next file) must run
            -- as configured. Only replace the default end-of-book popup.
            if p.dead or p.detached or not p:get("reader",true) or
               G_reader_settings:readSetting("end_document_action","pop-up")~="pop-up" or
               G_reader_settings:readSetting("lastfile")==require("ui/quickstart").quickstart_filename then
                return original(status,...)
            end
            if p.layer and p.layer:f().name=="endbook" then return true end
            Device:performHapticFeedback("CONTEXT_CLICK")
            if G_reader_settings:isTrue("end_document_auto_mark") then status:markBook(true) end
            p:open("endbook")
            return true
        end
    end
    function p.syncChrome()
        p.chrome=p:get("reader",true)
        p.focus=false
        if ui.typeset then
            ui.typeset:onApplyStyleSheet()
            ui.typeset:onSetPageMargins(ui.typeset.unscaled_margins)
        end
        M:setDirty(ui,"full")
    end
    ui.view:registerViewModule("books",{paintTo=function(_,bb)
        if p.layer and bb==Screen.bb then p.layer.fresh_page=true end
        local ok,err=xpcall(function() draw(p,bb) end,debug.traceback)
        if not ok then
            p.detached=true
            logger.err("Books: page overlay",err)
        end
    end})
    local full={ratio_x=0,ratio_y=0,ratio_w=1,ratio_h=1}
    ui:registerTouchZones({
        {id="books_tap",ges="tap",screen_zone=full,handler=function(g) return onTap(p,g,false) end,
            overrides={"tap_top_right_corner","tap_top_left_corner","tap_right_bottom_corner","tap_left_bottom_corner",
                "readerfooter_tap","readermenu_tap","readermenu_ext_tap","readerconfigmenu_tap","readerconfigmenu_ext_tap",
                "tap_forward","tap_backward"}},
        {id="books_hold",ges="hold",screen_zone=full,handler=function(g) return onTap(p,g,true) end,
            overrides={"hold_top_right_corner","hold_bottom_right_corner","readerfooter_hold","readerhighlight_hold"}},
    })
    require("books/readinginput").attach(p,clearSearch)
end

return function(Layer)
local V=Layer.views
V.crop=require("books/crop").view
function Layer:currentBook()
    local data=self.owner:catalog()
    local book=data:hydrate(data:get(self.ui.document.file))
    data:setMeta(book,self.ui.doc_props)
    book.pages=self.ui.document:getPageCount()
    book.ratio=self.ui:getCurrentPage()/max(1,book.pages)
    return book
end

V.endbook=function(s,c,f)
    local ui=s.ui
    local b=s:currentBook()
    local summary=ui.doc_settings:readSetting("summary",{})
    local done=summary.status=="complete"
    local y=s:sheet(c,f,L("Книга прочитана"),{cross=true,serif=true,size=26})
    local cw=c.h<770 and 82 or 138
    s.owner:catalog():cover(c,b,(c.w-cw)/2,y,cw)
    c:hit("cover",(c.w-cw)/2,y,cw,cw*1.5,function() s:viewCover(b) end)
    y=y+cw*1.5
    c:center(b.title,c.w/2,y+36,c.w-65,25,"display")
    c:center(b.author,c.w/2,y+73,c.w-65,18,nil,c.low)
    local function leave()
        s:close()
        M:nextTick(function() ui:onHome() end)
    end
    c:pill("finish",done and L("Вернуться в библиотеку") or L("Отметить прочитанной"),22,y+105,c.w-44,54,function()
        if not done then ui.status:markBook(true) end
        leave()
    end,{primary=true})
    local collate=G_reader_settings:readSetting("collate")
    local rows={
        {L("Впечатления"),s:go("review",{book=b}),"star",id="review"},
        {L("Следующая книга"),function() s:close() ui.status:onOpenNextOrPreviousFileInFolder() end,
            "arrow",disabled=collate=="access" or collate=="date",id="nextBook"},
        {L("Вернуться в начало"),function() s:close() ui.gotopage:onGoToBeginning() end,"back",id="begin"},
        s:commandRow("move_to_archive",L("Переместить в архив"),"folder"),
        {L("Статус книги"),function() ui.status:onShowBookStatus() end,"info",id="status"},
        {L("В библиотеку"),leave,"lib",id="library"},
        {L("Удалить файл"),function() s:close() ui.status:deleteFile() end,"trash",id="delete"},
    }
    if done then table.insert(rows,1,{L("Снова читаю"),function() ui.status:markBook() s:refresh() end,"book",id="reading"}) end
    s:rows(c,f,rows,y+179)
end

V.readmenu=function(s,c,f)
    local ui,p=s.ui,s.owner
    local x,y=c.w-452,c.h-345
    local ratio=ui:getCurrentPage()/max(1,ui.document:getPageCount())
    local function dismiss() s:close() end
    f.outside=dismiss
    f.swipe=function() dismiss() return true end
    local function row(index,id,label,icon,fn,hold)
        local top=y+(index-1)*67
        c:rect(x,top,425,61,index==1 and c.strong or c.control,31)
        c:text(label,x+24,top+30,335,21)
        c:icon(icon,x+388,top+30,28)
        c:hit(id,x,top,425,61,fn,hold)
    end
    row(1,"toc",L("Оглавление · ")..floor(ratio*100+.5).." %","list",s:go("toc"),s:go("allMenus"))
    row(2,"search",L("Поиск в книге"),"search",s:go("searchBook"),s:go("searchBook"))
    row(3,"themes",ui.paging and L("Настройки документа") or L("Темы и настройки"),"aa",
        s:go(ui.paging and "options" or "themes"),s:go("allMenus"))
    local buttons={
        {"share","share",function() s:push("share",{book=s:currentBook()}) end,s:go("allMenus")},
        {"rotation","rotation",function() s:rotate() end,function() s:rotationMenu() end},
        {"readerSettings","gear",s:go("allMenus"),s:go("menuSearch")},
        {"mark","mark",function() s:close() p:emit("ToggleBookmark") end,s:go("toc",{section=2}),ui.bookmark:isPageBookmarked()},
    }
    for i,b in ipairs(buttons) do
        local left=x+(i-1)*107.75
        c:rect(left,y+201,101.75,61,b[5] and c.fg or c.control,31)
        c:icon(b[2],left+51,y+231,28,b[5],b[1]=="mark" and b[5])
        c:hit(b[1],left,y+201,102,61,b[3],b[4])
    end
end
return Reader
end
