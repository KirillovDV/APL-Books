-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- The OPDS plugin owns all saved accounts, its feed parser and transfers.
-- Books renders the queue and stages one requested transfer on the target volume.
local Catalog=require("books/catalog")
local M=require("ui/uimanager")
local Network=require("ui/network/manager")
local lfs=require("libs/libkoreader-lfs")
local util=require("util")
local function bridge(p)
    local api=require("opdsbrowser")
    local root=setmetatable({_manager=p,servers=p.servers,downloads=p.downloads},{__index=api})
    function root:switchItemTable(_,items) self.item_table=items end
    root.item_table=root:genItemTableFromRoot()
    for i,item in ipairs(root.item_table) do item.idx=i end
    return root
end
local function host(url)
    -- Never show userinfo, access keys, or query strings in list rows.
    return ((url or ""):match("^%a+://([^/?#]+)") or ""):gsub("^.*@","")
end
local function native(s,p,after)
    p:onShowOPDSCatalog()
    if p.opds_browser and after then after(p.opds_browser) end
end
return function(Layer)
local V=Layer.views
function Layer:catalogues()
    local p=self.ui.opds
    if not p or not p.loadSettings or not p.onShowOPDSCatalog or not package.loaded.opdsbrowser then
        return self:command("opds")
    end
    p:loadSettings()
    return self:push("catalogues",{plugin=p})
end
V.catalogues=function(s,c,f)
    local p=f.plugin
    local function edit(i)
        local row=p.servers[i] or {}
        s:push("source",{plugin=p,index=i,title=row.title,url=row.url,username=row.username,
            password=row.password,raw_names=row.raw_names,sync=row.sync})
    end
    local y=s:sheet(c,f,L("Каталоги OPDS"),{right=function(x,cy)
        c:circle("addSource","plus",x,cy,function() edit() end)
    end})
    local rows={{L("Загрузки"),s:go("transfers",{plugin=p}),"doc",#p.downloads,sep=true,id="transfers"}}
    for i,server in ipairs(p.servers) do
        rows[#rows+1]={server.title,function()
            native(s,p,function(browser) browser:onMenuSelect(browser.item_table[i+1]) end)
        end,server.sync and "sync" or "globe",id="source:"..i,sub=host(server.url),hold=function() edit(i) end}
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("Меню OPDS в KOReader"),function() native(s,p) end,"more",id="nativeOPDS"}
    c:text(L("Удерживай каталог, чтобы изменить его."),33,y+18,c.w-66,17,nil,c.low)
    s:rows(c,f,rows,y+54)
end
V.source=function(s,c,f)
    local p=f.plugin
    local function save()
        if not f.title or f.title=="" or not f.url or host(f.url)=="" or
            not f.url:match("^https?://") or f.url:find("%s") then
            s.owner:message(L("Заполни название и адрес каталога с http:// или https://."),3)
            return
        end
        local root=bridge(p)
        local function write()
            root:editCatalogFromInput({f.title,f.url,f.username or "",f.password or "",f.raw_names,f.sync},
                f.index and root.item_table[f.index+1],true)
            p:onFlushSettings()
            s:back()
        end
        if f.url:match("^http://") and (f.password or f.username) then
            s:confirm(L("Сохранить каталог?"),L("Сервер использует HTTP. При подключении логин и пароль будут переданы без шифрования."),L("Сохранить"),write)
        else write() end
    end
    local y=s:sheet(c,f,f.index and L("Изменить каталог") or L("Новый каталог"),{right=function(x,cy)
        c:circle("save","check",x,cy,save,{primary=true})
    end})
    local rows={}
    local function field(key,label,hint)
        local function edit()
            s:input(label,f[key],function(str) f[key]=str~="" and str or nil s:refresh() end,
                {empty=true,hint=hint,password=key=="password"})
        end
        local value=f[key] and (key=="password" and "••••••••" or f[key]) or hint
        rows[#rows+1]={label,edit,nil,sub=value,id=key}
    end
    field("title",L("Название"),L("Название каталога"))
    field("url",L("Адрес OPDS"),"https://")
    rows[#rows].sep=true
    field("username",L("Имя пользователя"),L("Необязательно"))
    field("password",L("Пароль"),L("Необязательно"))
    rows[#rows].sep=true
    for _,v in ipairs({{"raw_names",L("Имена файлов с сервера")},{"sync",L("Синхронизировать каталог")}}) do
        local key=v[1]
        rows[#rows+1]={v[2],function() f[key]=not f[key] or nil s:refresh() end,id=key,check=not not f[key]}
    end
    if f.index then
        rows[#rows].sep=true
        rows[#rows+1]={L("Удалить каталог"),function()
            s:confirm(L("Удалить каталог?"),p.servers[f.index].title,L("Удалить"),function()
                local root=bridge(p)
                root:deleteCatalog(root.item_table[f.index+1])
                p:onFlushSettings()
                s:back()
            end)
        end,"trash",id="remove"}
    end
    s:rows(c,f,rows,y,c.h-61)
    c:center(L("Данные входа хранит плагин OPDS в настройках KOReader."),c.w/2,c.h-35,c.w-56,16,nil,c.low)
end
V.transfers=function(s,c,f)
    local p=f.plugin
    local function show(i)
        native(s,p,function(browser)
            browser:showDownloadList()
            if i then
                local list=browser.download_list
                list:onMenuSelect(list.item_table[i])
            end
        end)
    end
    local y=s:sheet(c,f,L("Загрузки"),{right=function(x,cy)
        if #p.downloads>0 then c:circle("nativeQueue","more",x,cy,function() show() end) end
    end})
    if #p.downloads==0 then
        c:empty("doc",L("Очередь пуста"),L("Здесь появятся книги из каталогов OPDS."))
        return
    end
    local rows={}
    for i,item in ipairs(p.downloads) do
        local function original() show(i) end
        rows[#rows+1]={Catalog.basename(item.file),s:go("transfer",{plugin=p,item=item,original=original}),"book",
            id="download:"..i,sub=item.catalog or host(item.url),hold=original}
    end
    s:rows(c,f,rows,y)
end

local function queued(f)
    for i,item in ipairs(f.plugin.downloads) do
        if item==f.item then return i end
    end
end
local function dequeue(f)
    local i=queued(f)
    if i then
        table.remove(f.plugin.downloads,i)
        f.plugin.updated=true
        f.plugin:onFlushSettings()
    end
end
local function startTransfer(s,f)
    local item=f.item
    local dir,name=util.splitFilePathName(item.file)
    local function permitted()
        return name~="" and name~="." and name~=".." and dir:sub(1,1)=="/" and
            lfs.attributes(dir,"mode")=="directory" and s.owner:catalog():allowed(dir)
    end
    if not permitted() or not queued(f) then return s.owner:message(L("Проверь папку загрузок и очередь OPDS."),3) end
    local previous=lfs.symlinkattributes(item.file)
    if previous and previous.mode~="file" then return s.owner:message(L("Это имя занято. Измени путь загрузки."),3) end
    local function unchanged()
        local now=lfs.symlinkattributes(item.file)
        if not previous or not now then return previous==now end
        return now.mode=="file" and now.ino==previous.ino and now.size==previous.size and now.modification==previous.modification
    end
    local function download()
        if s.closed or s:f()~=f or f.busy or not queued(f) then return end
        if not permitted() or not unchanged() then return s.owner:message(L("Файл или папка изменились. Повтори загрузку."),3) end
        f.busy=true s:refresh() M:forceRePaint()
        -- Create a private, unused directory on the same filesystem. The
        -- stock downloader opens the destination with truncation before
        -- checking the HTTP status. Only replace a book on success.
        local tmp=dir..".books-download-"..os.time().."-"..math.random(100000,999999)
        if not lfs.mkdir(tmp) then
            f.busy=nil s:refresh()
            return s.owner:message(L("Не удалось создать временную папку рядом с книгой."),3)
        end
        local path=tmp.."/transfer"
        local api=require("opdsbrowser")
        local ok,success=pcall(api.downloadFile,bridge(f.plugin),path,item.url,item.username,item.password)
        local size=lfs.attributes(path,"size") or 0
        local saved=ok and success and size>0 and permitted() and unchanged() and os.rename(path,item.file)
        if not saved then os.remove(path) end
        lfs.rmdir(tmp)
        f.busy=nil
        if not saved then
            s:refresh()
            if not ok or success or M:getTopmostVisibleWidget()==s then
                s.owner:message(L("Книгу не удалось сохранить. Задание осталось в очереди."),3)
            end
            return
        end
        dequeue(f)
        s.owner:catalog():start()
        s:replace("downloaded",{file=item.file,size=size})
    end
    local function connect() Network:runWhenConnected(download) end
    if previous then
        s:confirm(L("Заменить файл?"),name,L("Заменить"),connect)
    else connect() end
end

V.transfer=function(s,c,f)
    local item=f.item
    local y=s:sheet(c,f,L("Загрузки"),{floating=true,y=c.h-542,right=function(x,cy)
        c:circle("originalDownload","more",x,cy,f.original)
    end})
    c:icon("book",63,y+37,38)
    c:paragraph(Catalog.basename(item.file),103,y+34,c.w-152,21,"bold",nil,nil,2)
    c:text(item.catalog or host(item.url),40,y+97,c.w-80,18,nil,c.low)
    c:rule(40,y+129,c.w-80)
    c:paragraph(item.info or "",40,y+188,c.w-80,18,nil,nil,nil,4)
    c:text(util.splitFilePathName(item.file),40,y+263,c.w-80,17,nil,c.low)
    if f.busy then c:center(L("Загрузка…"),c.w/2,y+350,c.w-80,22,"bold") return end
    local function remove()
        s:confirm(L("Убрать из очереди?"),Catalog.basename(item.file),L("Убрать"),function()
            dequeue(f) s:back()
        end)
    end
    c:pill("removeDownload",L("Убрать"),36,y+329,167,55,remove,{icon="trash"})
    c:pill("download",L("Загрузить"),216,y+329,c.w-252,55,function() startTransfer(s,f) end,{primary=true})
end
V.downloaded=function(s,c,f)
    local y=s:sheet(c,f,L("Загрузки"),{y=c.h-510,floating=true})
    c:icon("circlecheck",c.w/2,y+46,75)
    c:center(L("Загрузка завершена"),c.w/2,y+136,c.w-70,27,"display")
    c:text(Catalog.basename(f.file),42,y+190,c.w-84,20,"bold",nil,"center")
    c:center(util.getFriendlySize(f.size),c.w/2,y+225,c.w-70,18,nil,c.low)
    c:pill("showLibrary",L("В библиотеку"),36,y+301,230,55,function() s:root("library") end)
    c:pill("readDownload",L("Читать"),280,y+301,c.w-316,55,function() s.owner:read(f.file) end,{primary=true,icon="bookOpen"})
end
end
