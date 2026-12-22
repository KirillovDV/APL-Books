-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- The library is an index of paths, never a second store for books/progress.
local Device = require("device")
local Registry = require("document/documentregistry")
local BookList = require("ui/widget/booklist")
local History = require("readhistory")
local Collections = require("readcollection")
local Render = require("ui/renderimage")
local M = require("ui/uimanager")
local ffi = require("ffi/util")
local utf8 = require("ffi/utf8proc")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local cover_specs={max_cover_w=320,max_cover_h=480}
local Catalog = {}
Catalog.__index=Catalog
local function basename(file) return file:match("([^/]+)$") or file end
local function exists(file,kind) return file and lfs.attributes(file,"mode")==kind end
local ignore = {Android=true,DCIM=true,system=true,extensions=true,koreader=true,["System Volume Information"]=true,
    ["$RECYCLE.BIN"]=true,usbnet=true,mrpackages=true,["lost+found"]=true}
local function excluded(name)
    return name:sub(1,1)=="." or ignore[name] or name:match("%.sdr$") or name:match("%.kobo$")
end
local function sortByName(a,b)
    return a.filename<b.filename
end
local function norm(s) return utf8.lowercase(tostring(s or "")) end
Catalog.norm=norm
Catalog.basename=basename

local function lockedHome()
    if G_reader_settings:isTrue("lock_home_folder") then return G_reader_settings:readSetting("home_dir") end
end
function Catalog:settingsChanged()
    return self.lockHome~=lockedHome()
end
function Catalog.new(owner)
    local ui=owner.ui
    local home=G_reader_settings:readSetting("home_dir")
    local root=owner:get("folder")
    if not exists(root,"directory") then
        local storage=Device.home_dir
        local current=ui.file_chooser and ui.file_chooser.path
        if exists(home,"directory") then root=home
        elseif Device:isAndroid() and storage and exists(storage.."/Books","directory") then root=storage.."/Books"
        elseif exists(storage,"directory") then root=storage
        else root=current or "." end
    end
    local lockHome=lockedHome()
    local lock=lockHome and (ffi.realpath(lockHome) or lockHome)
    root=ffi.realpath(root) or root
    if lock and lock~="/" and root~=lock and root:sub(1,#lock+1)~=lock.."/" then root=lock end
    local self=setmetatable({owner=owner,root=root,lock=lock,lockHome=lockHome,books={},byPath={},thumbnails={},order={},
        pending={},requested={},queue={},history={},rank={},busy=false},Catalog)
    self.manager=package.loaded.bookinfomanager or nil
    self.loader=function()
        local ok,err=pcall(self.loadCovers,self)
        if not ok then
            logger.warn("Books: thumbnail lookup",err)
            self.loading=false
            self.manager=nil
            self.index_failed=true
            self:invalidate()
        end
    end
    self.scanfn=function() self:step() end
    return self
end
function Catalog:get(file,attr)
    if self.byPath[file] then return self.byPath[file] end
    local name=basename(file)
    local b={file=file,filename=name,title=name:gsub("%.[^.]+$",""),
        ext=(name:match("%.([^.]+)$") or ""):upper(),author="",attr=attr or lfs.attributes(file) or {}}
    self.byPath[file]=b
    return b
end
function Catalog:setMeta(b,p)
    if not p then return end
    if p.title or p.authors or p.has_meta or p.ignore_meta or p.unsupported then b.known=true end
    b.title=p.title or p.display_title or b.title
    b.author=p.authors or b.author
    b.pages=p.pages or b.pages
    b.lang=p.language or b.lang
    b.series=p.series or b.series
end
function Catalog:hydrate(b)
    if not b.initialized then
        local state=BookList.getBookInfo(b.file)
        b.opened=state.been_opened
        b.done=state.status=="complete"
        b.ratio=b.done and 1 or math.max(0,math.min(1,state.percent_finished or 0))
        b.pages=state.pages
        b.rating=state.rating
        local ok,props=pcall(self.owner.ui.bookinfo.getDocProps,self.owner.ui.bookinfo,b.file,nil,true)
        if ok then self:setMeta(b,props) end
        b.initialized=true
    end
    return b
end
function Catalog:reset(file)
    BookList.resetBookInfoCache(file)
    local b=self.byPath[file]
    if b then b.initialized=nil self:hydrate(b) end
end
function Catalog:label(b)
    self:hydrate(b)
    if b.done then return L("Прочитано") end
    if not b.opened and b.ratio==0 then return L("Новое") end
    return math.floor(b.ratio*100+.5).." %"
end
function Catalog:invalidate()
    local layer=self.owner.layer
    if layer and not layer.drag and not layer:f().opaque then layer:refresh("ui") end
end
function Catalog:start()
    M:unschedule(self.scanfn)
    M:unschedule(self.loader)
    self:clearCovers()
    self.index,self.index_failed,self.loading=nil,nil,false
    self.history,self.rank,self.books,self.byPath={},{},{},{}
    for _,entry in ipairs(History.hist) do
        local file=entry.file
        if not entry.dim and not self.rank[file] and exists(file,"file") and self:allowed(file) then
            self.history[#self.history+1]=self:get(file)
            self.rank[file]=#self.history
        end
    end
    local last=G_reader_settings:readSetting("lastfile")
    if exists(last,"file") and not self.rank[last] and self:allowed(last) then
        table.insert(self.history,1,self:get(last))
        self.rank[last]=0
    end
    self.busy=true
    self.scan=coroutine.create(function()
        local queue,seen,counter={self.root},{},0
        local recursive=self.root~="/" and (Device:isKindle() or self.root~=os.getenv("HOME"))
        local q=1
        while q<=#queue do
            local dir=queue[q]
            q=q+1
            local ok,iter,obj=pcall(lfs.dir,dir)
            if ok then
                for name in iter,obj do
                    if not excluded(name) then
                        local file=(dir=="/" and "" or dir).."/"..name
                        local attr=lfs.symlinkattributes(file)
                        if attr and attr.mode=="directory" and recursive then
                            queue[#queue+1]=file
                        elseif attr and attr.mode=="file" and Registry:hasProvider(file) then
                            seen[file]=true
                            self.books[#self.books+1]=self:get(file,attr)
                        end
                    end
                    counter=counter+1
                    if counter%64==0 then coroutine.yield() end
                end
            end
        end
        for _,b in ipairs(self.history) do
            if not seen[b.file] and b.file:sub(1,#self.root+1)==self.root.."/" and Registry:hasProvider(b.file) then
                self.books[#self.books+1]=b
            end
        end
        self:sort("recent",self.books)
    end)
    self:step()
end
function Catalog:step()
    if self.closed then return end
    local ok,err=coroutine.resume(self.scan)
    if not ok then logger.warn("Books: library traversal",err) end
    if ok and coroutine.status(self.scan)~="dead" then M:scheduleIn(.016,self.scanfn)
    else self.busy=false self:invalidate() end
end
function Catalog:sort(order,books,reverse)
    if not books and not self.busy and order=="recent" and not reverse then return self.books end
    local list=books or {}
    if not books then for i,b in ipairs(self.books) do list[i]=b end end
    if order=="title" or order=="author" or order=="progress" then
        for _,b in ipairs(list) do self:hydrate(b) end
    end
    local function key(b)
        if order=="progress" then return -b.ratio end
        if order=="size" then return -(b.attr.size or 0) end
        if order=="date" then return -(b.attr.modification or 0) end
        if order=="title" or order=="author" then return norm(b[order]) end
        return self.rank[b.file] or math.huge
    end
    local keys={}
    for _,b in ipairs(list) do keys[b]=key(b) end
    table.sort(list,function(a,b)
        if reverse then a,b=b,a end
        if keys[a]~=keys[b] then return keys[a]<keys[b] end
        return a.file<b.file
    end)
    return list
end
function Catalog:allowed(path)
    if not path then return false end
    if not self.lock or self.lock=="/" then return true end
    path=ffi.realpath(path)
    return path and (path==self.lock or path:sub(1,#self.lock+1)==self.lock.."/")
end
function Catalog:canGoUp(path)
    return path~="/" and path~=Device.home_dir and path~=self.lock and self:allowed(path)
end
function Catalog:folder(path,directories_only)
    if not self:allowed(path) then return nil end
    local dirs,files={},{}
    local ok,iter,obj=pcall(lfs.dir,path)
    if not ok then return nil end
    local chooser=self.owner.ui.file_chooser or require("ui/widget/filechooser")
    for name in iter,obj do
        if name~="." and name~=".." and name:sub(1,2)~="._" and (name:sub(1,1)~="." or chooser.show_hidden) then
            local file=(path=="/" and "" or path).."/"..name
            local attr=lfs.attributes(file)
            if attr and attr.mode=="directory" and chooser:show_dir(name) and self:allowed(file) then
                dirs[#dirs+1]={file=file,filename=name,dir=true}
            elseif not directories_only and attr and attr.mode=="file" and self:allowed(file) and chooser:show_file(name,file) then
                files[#files+1]=self:get(file,attr)
            end
        end
    end
    table.sort(dirs,sortByName)
    table.sort(files,sortByName)
    for _,b in ipairs(files) do dirs[#dirs+1]=b end
    return dirs
end
function Catalog:collection(id)
    if id=="history" then return self.history end
    if id=="all" then return self.books end
    local result={}
    if type(id)=="table" then
        local coll=Collections.coll[id.name] or {}
        for _,item in pairs(coll) do
            if self:allowed(item.file) then result[#result+1]=self:get(item.file,item.attr) end
        end
        table.sort(result,function(a,b)
            if coll[a.file].order and coll[b.file].order then return coll[a.file].order<coll[b.file].order end
            return a.file<b.file
        end)
    else
        for _,b in ipairs(self.books) do
            if id=="unread" or id=="read" then self:hydrate(b) end
            if (id=="unread" and not b.opened and not b.done) or (id=="read" and b.done)
                or (id=="pdf" and b.ext=="PDF") or (id=="books" and b.ext~="PDF") then
                result[#result+1]=b
            end
        end
    end
    return result
end

-- A query may match authors that have never been on screen. Read only
-- metadata for these books, in bounded batches. Visible covers take priority.
function Catalog:indexWanted()
    local layer=self.owner.layer
    local f=layer and layer:f()
    if not f or self.busy or self.index_failed or self.closed or not self.index then return false end
    if f.name=="lookup" then return (f.query or "")~="" end
    local sort=self.owner:get("sort")
    return f.name=="library" and (sort=="title" or sort=="author")
end
function Catalog:indexMetadata()
    if self.busy or self.index_failed or self.closed then return end
    if not self.index then self.index={cursor=1,count=0} end
    if self.index.done then return end
    if not self.loading then self.loading=true M:scheduleIn(.08,self.loader) end
    return self.index
end
local function stale(b,info)
    return info and ((info.filemtime and b.attr.modification and tonumber(info.filemtime)~=b.attr.modification)
        or (info.filesize and b.attr.size and tonumber(info.filesize)~=b.attr.size))
end
function Catalog:metadataBatch()
    local index=self.index
    local files={}
    local until_pos=math.min(#self.books,index.cursor+31)
    while index.cursor<=until_pos and #files<10 do
        local b=self.books[index.cursor]
        index.cursor=index.cursor+1
        if not b.known then
            local info=self.manager:getBookInfo(b.file)
            if not info or stale(b,info) then
                files[#files+1]={filepath=b.file}
                self.pending[b.file]=b
            else self:setMeta(b,info) end
        end
    end
    return files
end
function Catalog:clearCovers()
    for _,bb in pairs(self.thumbnails) do bb:free() end
    self.thumbnails,self.order,self.pending,self.requested,self.queue={},{},{},{},{}
end
-- Ask the built-in CoverBrowser for its cached thumbnail; on a miss it
-- extracts just the visible books in its own isolated KOReader subprocess.
function Catalog:request(b)
    if self.requested[b.file] or self.closed then return end
    self.requested[b.file]=true
    self.queue[#self.queue+1]=b
    if not self.loading then self.loading=true M:scheduleIn(.06,self.loader) end
end
function Catalog:loadCovers()
    if self.closed then return end
    if self.manager then
        if self.manager:isExtractingInBackground() then
            -- CoverBrowser's normal reaper runs every 10 s. Only collect once
            -- *all* tasks have exited. Keep its already scheduled timer, so a
            -- subsequent batch cannot spawn a second series of collectors.
            local finished=true
            for _,pid in ipairs(self.manager.subprocesses_pids or {}) do
                if not ffi.isSubProcessDone(pid) then finished=false break end
            end
            if finished and self.manager.subprocesses_pids then
                local scheduled=self.manager.subprocesses_collector
                self.manager:collectSubprocesses()
                self.manager.subprocesses_collector=scheduled
            else M:scheduleIn(.25,self.loader) return end
        end
        local updated=next(self.pending)~=nil
        for file,b in pairs(self.pending) do
            if self.thumbnails[file] then
                self.thumbnails[file]:free()
                self.thumbnails[file]=nil
                for i,k in ipairs(self.order) do if k==file then table.remove(self.order,i) break end end
            end
            local info=self.manager:getBookInfo(file)
            self:setMeta(b,info)
        end
        self.pending={}
        local files={}
        for _,b in ipairs(self.queue) do
            local info=self.manager:getBookInfo(b.file)
            if not info or stale(b,info) or not info.ignore_cover and (not info.cover_fetched or
                info.has_cover and self.manager.isCachedCoverInvalid(info,cover_specs)) then
                files[#files+1]={filepath=b.file,cover_specs=cover_specs}
                self.pending[b.file]=b
            else self:setMeta(b,info) end
        end
        self.queue={}
        if #files==0 and self:indexWanted() and not self.index.done then
            local index=self.index
            local last=index.count
            index.count=index.cursor-1
            if index.count>=#self.books then index.done=true
            else
                files=self:metadataBatch()
                if updated or index.count-last>=32 then self:invalidate() end
                if #files==0 then M:scheduleIn(.05,self.loader) return end
            end
        end
        if #files>0 then
            if self.manager:extractInBackground(files) then
                M:scheduleIn(.24,self.loader)
                return
            end
            self.pending={}
            self.index_failed=true
        end
    elseif #self.queue>0 then
        local b=table.remove(self.queue,1)
        local ui=self.owner.ui
        local ok,props=pcall(ui.bookinfo.getDocProps,ui.bookinfo,b.file,ui.document and ui.document.file==b.file and ui.doc_props or nil)
        if ok then self:setMeta(b,props) end
        local valid,bb=pcall(ui.bookinfo.getCoverImage,ui.bookinfo,ui.document,b.file)
        if valid and bb then self:cache(b.file,Render:scaleBlitBuffer(bb,300,450)) end
        if #self.queue>0 or self:indexWanted() then M:scheduleIn(.04,self.loader) return end
    elseif self:indexWanted() and not self.index.done then
        local index=self.index
        local b=self.books[index.cursor]
        if b then
            index.count=index.cursor
            index.cursor=index.cursor+1
            if not b.known then
                local ui=self.owner.ui
                local ok,props=pcall(ui.bookinfo.getDocProps,ui.bookinfo,b.file)
                if ok then self:setMeta(b,props) end
            end
            if index.count%12==0 then self:invalidate() end
            M:scheduleIn(.05,self.loader)
            return
        end
        index.done=true
    end
    self.loading=false
    self:invalidate()
end
function Catalog:cache(key,bb)
    if self.thumbnails[key] then self.thumbnails[key]:free() else self.order[#self.order+1]=key end
    self.thumbnails[key]=bb
    if #self.order>18 then
        local first=table.remove(self.order,1)
        self.thumbnails[first]:free()
        self.thumbnails[first]=nil
        self.requested[first]=nil
    end
end
function Catalog:thumbnail(b)
    local bb=self.thumbnails[b.file]
    if not bb and self.manager then
        local info=self.manager:getBookInfo(b.file,true)
        if stale(b,info) then
            if info.cover_bb then info.cover_bb:free() end
            info=nil
        end
        if info then
            self:setMeta(b,info)
            if info.cover_bb then
                if info.ignore_cover then info.cover_bb:free()
                else bb=info.cover_bb self:cache(b.file,bb) end
            end
            if info.has_cover and not info.ignore_cover and self.manager.isCachedCoverInvalid(info,cover_specs) then
                self:request(b)
            end
            if info.cover_fetched or info.ignore_cover then return bb end
        end
    end
    if not bb then self:request(b) end
    return bb
end
function Catalog:cover(c,b,x,y,w)
    self:hydrate(b)
    local h=w*1.5
    local src=self:thumbnail(b)
    if src then
        local tw,th=c:px(w),c:px(h)
        local scale=math.min(tw/src:getWidth(),th/src:getHeight())
        local iw,ih=math.max(1,math.floor(src:getWidth()*scale)),math.max(1,math.floor(src:getHeight()*scale))
        local thumb=Render:scaleBlitBuffer(src,iw,ih,false)
        local left,top=c:px(x)+math.floor((tw-iw)/2),c:px(y)+math.floor((th-ih)/2)
        if c.night and self.owner:get("keepCovers",true) then c.bb:invertblitFrom(thumb,left,top,0,0,iw,ih)
        else c.bb:blitFrom(thumb,left,top,0,0,iw,ih) end
        if thumb~=src then thumb:free() end
        c:border(left/c.s,top/c.s,iw/c.s,ih/c.s,c.line,3,.65)
    else
        c:rect(x,y,w,h,c.control,5)
        c:rect(x+3,y,1.5,h,c.line)
        if w>=85 then
            c:center(b.author,x+w/2,y+h*.14,w-14,math.min(13,w/10),nil,c.low)
            c:center(b.title,x+w/2,y+h*.31,w-14,math.min(18,w/7),"display")
        end
        c:icon("book",x+w/2,y+h*.64,math.min(36,w*.46))
        c:center(b.ext,x+w/2,y+h*.87,w-9,math.min(13,w/6),"bold",c.low)
    end
end
function Catalog:close()
    self.closed=true
    M:unschedule(self.scanfn)
    M:unschedule(self.loader)
    self.scan=nil
    self:clearCovers()
end
return Catalog
