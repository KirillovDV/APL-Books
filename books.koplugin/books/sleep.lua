-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Give KOReader one prepared image. It still handles hardware, rotation,
-- the lock, the screen refresh and wake-up. Preserve the optional 0.2 card.
local Device=require("device")
local Images=require("books/sleepimages")
local lfs=require("libs/libkoreader-lfs")
local Canvas=require("books/canvas")
local Render=require("ui/renderimage")
local Screensaver=require("ui/screensaver")
local SaverWidget=require("ui/widget/screensaverwidget")
local logger=require("logger")
local function draw(c,src,owner)
    c:rect(0,0,c.w,c.h,c.bg)
    local label=owner:get("sleepLabel",L("Сладких снов"))
    local margin=25
    local height=c.h-(label=="" and 90 or 150)
    local zoom=math.min(c:px(c.w-80)/src:getWidth(),c:px(height)/src:getHeight())
    local image=Render:scaleBlitBuffer(src,src:getWidth()*zoom,src:getHeight()*zoom,false)
    local w,h=image:getWidth(),image:getHeight()
    local x,y=math.floor((c.bb:getWidth()-w)/2),c:px(margin+(height-h/c.s)/2)
    if c.night and owner:get("keepCovers",true) then c.bb:invertblitFrom(image,x,y,0,0,w,h)
    else c.bb:blitFrom(image,x,y,0,0,w,h) end
    if image~=src then image:free() end
    c:border(x/c.s,y/c.s,w/c.s,h/c.s,c.line,4)
    if label~="" then c:paragraph(label,35,c.h-85,c.w-70,27,"display",c.fg,"center",2) end
    local status=os.date("%H:%M"):gsub("^0","")
    if Device:hasBattery() then
        local cap=Device:getPowerDevice():getCapacity()
        if tonumber(cap) then status=status.." · "..cap.." %" end
    end
    c:center(status,c.w/2,c.h-35,260,17,"bold",c.low)
end
local function install()
    if SaverWidget.books_installed then return end
    local init=SaverWidget.init
    local setup=Screensaver.setup
    SaverWidget.books_installed=true
    function Screensaver:setup(event,message)
        local ui=require("apps/reader/readerui").instance or require("apps/filemanager/filemanager").instance
        local p=ui and ui.books
        local mode=p and p:get("sleepMode")
        if event or not p or p.dead or p.detached or not Device:supportsScreensaver() or
           (mode~="images" and mode~="cover") then return setup(self,event,message) end
        -- As with native image mode, KOReader displays the sleeping
        -- portrait even when the reader was in landscape before suspend.
        local sw,sh=Device.screen:getWidth(),Device.screen:getHeight()
        local w,h=math.min(sw,sh),math.max(sw,sh)
        local ok,image,kind=pcall(Images.sleep,p,mode,w,h)
        if not ok or not image then
            -- Do not fall back to the reader page or a private lastfile.
            image,kind=Images.blank(p,w,h),"random_image"
        end
        self.ui,self.prefix,self.screensaver_type=ui,"",kind
        self.image,self.image_file=image,nil
        self.screensaver_background="white"
        self.show_message,self.overlay_message,self.event_message=false,nil,nil
    end
    function SaverWidget:init()
        init(self)
        local ss=Screensaver
        local owner=ss.ui and ss.ui.books
        if owner and owner:get("sleepMode") and ss.prefix=="" and ss.image and self.widget.image==ss.image then
            -- ImageWidget normally calls invertRect on the full screen at
            -- night. With software inversion the 64-bit stride can break
            -- its Lua fallback. Let the blitter handle inversion in one pass.
            self.widget.original_in_nightmode=false
            self.widget.rotation_angle=0
            ss.image:setInverse(Device.screen.night_mode and 1 or 0)
            return
        end
        if not owner or not owner:get("sleepCover",false) or not Device:supportsScreensaver()
           or ss.screensaver_type~="cover" or not ss.image or ss.prefix~="" or ss.overlay_message then return end
        local src=ss.image
        self.covers_fullscreen=true
        local original=self.paintTo
        self.books_sleep=true
        self.paintTo=function(window,bb,x,y)
            window.dimen=Device.screen:getSize()
            window[1].dimen=window.dimen
            local ok,err=pcall(draw,Canvas.new(bb,owner),src,owner)
            if not ok then
                logger.warn("Books: screensaver",err)
                window.paintTo=original
                return original(window,bb,x,y)
            end
        end
    end
end

local function modeOf(p)
    local mode=p:get("sleepMode")
    if mode=="images" or mode=="cover" then return mode end
    if p:get("sleepCover",false) and G_reader_settings:readSetting("screensaver_type")=="cover" then return "custom" end
    return "system"
end
local function choose(p,mode)
    -- Only the original captioned layout needs native cover mode. Restore
    -- the setting saved by 0.2 when migrating away from that layout.
    if modeOf(p)=="custom" and mode~="custom" then
        G_reader_settings:saveSetting("screensaver_type",p:get("oldSleep","disable"))
    elseif mode=="custom" and modeOf(p)~="custom" then
        p:save("oldSleep",G_reader_settings:readSetting("screensaver_type","disable"))
        G_reader_settings:saveSetting("screensaver_type","cover")
    end
    p:save("sleepCover",mode=="custom")
    p:save("sleepMode",(mode=="images" or mode=="cover") and mode or nil)
end
local function freeTiles(f)
    if f.pic then f.pic:free() f.pic=nil end
    if f.book then f.book:free() f.book=nil end
    f.tiles=nil
end
local function list(p,f)
    if not f.prepared then
        f.prepared=true
        f.error=not Images.prepare(p)
        f.leave=freeTiles
    end
    if not f.files or f.path~=Images.folder(p) then
        f.files=Images.files(p)
        f.path=Images.folder(p)
        freeTiles(f)
    end
    return f.files
end
local function blit(c,src,x,y)
    local w,h=src:getWidth(),src:getHeight()
    local view=src:viewport(0,0,w,h)
    view:setInverse(c.night and 1 or 0)
    if Device.screen.sw_dithering then c.bb:ditherblitFrom(view,x,y,0,0,w,h)
    else c.bb:blitFrom(view,x,y,0,0,w,h) end
end
local function tiles(s,c,f,y,mode,enabled)
    local p=s.owner
    local compact=c.h<770
    local tw=compact and 54 or 96
    local th=math.floor(tw*4/3)
    local w=compact and math.floor((c.w-58)*.41) or (c.w-72)/3
    local h=compact and th+30 or th+66
    local key=c:px(tw)..":"..tostring(p:get("sleepFit",false))
    if f.tiles~=key then
        freeTiles(f)
        f.pic=Images.fromFolder(f.files,c:px(tw),c:px(th))
        f.book=Images.frame(Images.cover(p),c:px(tw),c:px(th),p:get("sleepFit",false))
        f.tiles=key
    end
    local function tile(i,id,title,image)
        local x=compact and 22 or 22+(i-1)*(w+14)
        local y=compact and y+(i-1)*(h+12) or y
        local cx=compact and x+tw/2+16 or x+w/2
        local selected=mode==id
        c:rect(x,y,w,h,c.block,23)
        local left=cx-tw/2
        c:rect(left-2,y+13,tw+4,th+4,c.line,5)
        if image then
            blit(c,image,c:px(left),c:px(y+15))
        else
            c:rect(left,y+15,tw,th,c.sheet,4)
            c:icon(id=="images" and "moon" or "book",cx,y+15+th/2,tw*.55)
        end
        if id=="custom" then
            c:rect(left,y+15+th*.76,tw,th*.24,c.sheet)
            c:center(L("Аа"),cx,y+15+th*.88,tw,compact and 14 or 18,"display")
        end
        local font,ink=selected and "bold" or "body",enabled and c.fg or c.disabled
        if compact then c:text(title,left+tw+14,y+h/2,w-tw-79,18,font,ink)
        else c:center(title,cx,y+h-25,w-14,19,font,ink) end
        if selected then
            local cy=compact and y+h/2 or y+24
            c:border(x,y,w,h,c.fg,23,3)
            c:disc(x+w-24,cy,28,c.fg)
            c:icon("check",x+w-24,cy,18,true)
        end
        c:hit(id,x,y,w,h,function()
            if not enabled then return end
            choose(p,selected and id=="custom" and "system" or id)
            f.page=1
            s:refresh()
        end)
    end
    tile(1,"images",L("Картинки"),f.pic)
    tile(2,"cover",L("Обложка"),f.book)
    tile(3,"custom",L("С подписью"),f.book)
    if compact then return y+3*h+24,w end
    return y+h
end

local function preview(s,mode,files)
    local p=s.owner
    if mode=="custom" then
        local image=Images.cover(p)
        if not image then return p:message(L("Для этого варианта нужна открытая книга с доступной обложкой."),3) end
        return s:push("sleep",{opaque=true,src=image,leave=function() image:free() end})
    end
    local f={opaque=true,mode=mode,files=files,index=1}
    f.leave=function()
        if f.frame then f.frame:free() f.frame=nil end
    end
    s:push("sleepImage",f)
end

return function(Layer)
local V=Layer.views
V.sleepsettings=function(s,c,f)
    local p=s.owner
    local supported=Device:supportsScreensaver()
    local mode=modeOf(p)
    local files=list(p,f)
    local y=s:sheet(c,f,L("Экран сна"))
    local end_y,column=tiles(s,c,f,y,mode,supported)
    local note=mode=="cover" and L("Если книга закрыта или обложка недоступна, появится картинка из папки.")
        or mode=="images" and L("При каждом переходе в сон картинка меняется. Для заполнения экрана края могут обрезаться.")
        or mode=="custom" and L("Обложка с подписью, временем и зарядом.")
        or L("Сейчас действует заставка KOReader. Выбери вариант выше, чтобы заменить её.")
    if not supported then note=L("Заставкой управляет система устройства. Доступен только предпросмотр.")
    elseif mode=="images" and not f.pic then note=L("В папке нет доступных картинок. Пока будет показан полумесяц.") end
    c:paragraph(note,34,end_y+(column and 67 or 40),column and column-24 or c.w-68,17,nil,c.low,"center",column and 5 or 3)
    local rows={}
    if mode~="custom" then
        local path=f.path==Images.default and "koreader/screensaver" or f.path
        rows[#rows+1]={L("Папка с картинками"),s:go("sleepFolder",{settings=f}),"folder",tostring(#files),
            sub=path,id="folder"}
        rows[#rows+1]={L("Случайный порядок"),function()
            p:save("sleepShuffle",not p:get("sleepShuffle",false)) s:refresh()
        end,"sort",id="shuffle",check=p:get("sleepShuffle",false)}
        if mode=="cover" then
            rows[#rows+1]={L("Показывать обложку целиком"),function()
                p:save("sleepFit",not p:get("sleepFit",false)) s:refresh()
            end,"crop",id="fit",check=p:get("sleepFit",false)}
        end
    else
        rows[#rows+1]={L("Подпись"),function()
            s:input(L("Текст на заставке"),p:get("sleepLabel",L("Сладких снов")),function(v)
                p:save("sleepLabel",v) s:refresh()
            end,{empty=true,hint=L("Без подписи")})
        end,"edit",p:get("sleepLabel",L("Сладких снов")),id="label"}
    end
    rows[#rows+1]={mode=="system" and L("Посмотреть картинки") or L("Предпросмотр"),function()
        preview(s,mode,files)
    end,"eye",id="preview",sep=true}
    rows[#rows+1]={L("Заставка KOReader"),function()
        choose(p,"system") f.page=1 s:refresh()
    end,"moon",id="system",radio=true,check=mode=="system",disabled=not supported}
    rows[#rows+1]={L("Параметры сна и блокировки"),function() s:command("screensaver") end,"gear",id="native",disabled=not s:find("screensaver")}
    if column then s:rows(c,f,rows,y,c.h-12,column+36,c.w-column-58)
    else s:rows(c,f,rows,end_y+80) end
end
V.sleepFolder=function(s,c,f)
    local p=s.owner
    local parent=f.settings
    local folder=Images.folder(p)
    local y=s:sheet(c,f,L("Папка с картинками"))
    local custom=folder~=Images.default
    c:icon("folder",c.w/2,y+43,58)
    c:paragraph(custom and folder or "koreader/screensaver",27,y+116,c.w-54,20,"bold",c.fg,"center",3)
    local tip=L("Скопируй сюда PNG, JPEG или WebP. Лучше всего подходят вертикальные картинки 1272 × 1696. В предпросмотре листай их свайпом.")
    if not custom and (parent.error or lfs.attributes(folder,"mode")~="directory") then
        tip=L("Не удалось подготовить папку. Проверь свободное место или выбери другую папку.")
    end
    c:paragraph(tip,42,y+212,c.w-84,18,nil,c.low,"center",4)
    local function select(path)
        p:save("sleepFolder",path)
        p:save("sleepLast",nil)
        parent.files=nil
        parent.page=1
    end
    local rows={
        {L("Выбрать другую папку"),function()
            local data=p:catalog()
            local path=custom and data:allowed(folder) and lfs.attributes(folder,"mode")=="directory" and folder or data.root
            s:push("folderPicker",{title=L("Папка с картинками"),path=path,choose=select})
        end,"folder",id="choose"},
        {L("Предпросмотр"),function() preview(s,"images",Images.files(p)) end,"eye",id="preview"},
    }
    if custom then rows[#rows+1]={L("Вернуть папку «Книг»"),function()
        select(nil) s:refresh()
    end,"back",id="default"}
    elseif Images.missing() then
        rows[#rows+1]={L("Вернуть стандартные картинки"),function()
            parent.error=not Images.restore(p)
            parent.files=nil
            if parent.error then p:message(L("Не удалось скопировать все картинки."),3) end
            s:refresh()
        end,"plus",id="restore",sub=L("Твои файлы останутся на месте")}
    end
    s:rows(c,f,rows,y+286)
end
V.sleepImage=function(s,c,f)
    local sw,sh=c.bb:getWidth(),c.bb:getHeight()
    local w,h=math.min(sw,sh),math.max(sw,sh)
    if not f.frame or f.frame:getWidth()~=w or f.frame:getHeight()~=h then
        f.leave()
        if f.mode=="cover" then
            f.frame=Images.frame(Images.cover(s.owner),w,h,s.owner:get("sleepFit",false))
        end
        if not f.frame then
            f.frame,f.index=Images.fromFolder(f.files,w,h,f.index,f.step)
            if not f.frame then f.frame=Images.blank(s.owner,w,h) end
        else f.index=nil end
    end
    if sw>sh then
        local rotated=f.frame:rotatedCopy(Device.screen:getRotationMode()==1 and -90 or 90)
        blit(c,rotated,0,0)
        rotated:free()
    else blit(c,f.frame,0,0) end
    f.swipe=function(dir)
        local step=dir=="west" and 1 or dir=="east" and -1
        if step and f.index and #f.files>1 then
            f.step=step
            f.index=f.index+step
            f.leave()
            s:refresh("partial")
            return true
        end
    end
    c:hit("exitPreview",0,0,c.w,c.h,function() s:back() end)
end
V.sleep=function(s,c,f)
    draw(c,f.src,s.owner)
    c:hit("exitPreview",0,0,c.w,c.h,function() s:back() end)
end
return {install=install}
end
