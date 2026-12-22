-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Read the original plugins' reports, including platform-specific fields.
-- Native editing and network actions are kept with their originating modules.
local M=require("ui/uimanager")
local util=require("util")
local Classic
local Providers={webdav="WebDAV",dropbox="Dropbox",ftp="FTP"}

return function(Layer)
local V=Layer.views
function Layer:deviceStats(id)
    local before=M:getTopmostVisibleWidget()
    self:command(id)
    local view=M:getTopmostVisibleWidget()
    if not view or view==before or not view.kv_pairs or not view.onClose or self.closed then return end
    local data={}
    for i,item in ipairs(view.kv_pairs) do
        if type(item)~="table" or type(item[1])~="string" then return end
        data[i]={label=util.trim(item[1]):gsub(":$",""),value=util.trim(tostring(item[2] or "")),
            sep=item.separator,action=item.callback~=nil}
    end
    local title=view.title
    view:onClose()
    self:push("metrics",{id=id,title=title,fields=data})
end

V.metrics=function(s,c,f)
    local battery=f.id=="battery_statistics"
    local function original() s:command(f.id) end
    local y=s:sheet(c,f,battery and L("Расход заряда") or L("Сведения о системе"),{right=function(x,cy)
        c:circle("nativeReport","more",x,cy,original)
    end})
    local rows,heading={},nil
    for i,pair in ipairs(f.fields) do
        if not pair.action and pair.value=="" then
            if #rows>0 then rows[#rows].sep=true end
            heading=pair.label
        else
            local function open()
                if pair.action then
                    -- e.g. BatteryStat must own the active page when asking
                    -- to reset. Never keep or replay its stale callbacks.
                    original()
                    local live=M:getTopmostVisibleWidget()
                    local item=live and live.kv_pairs and live.kv_pairs[i]
                    if item and item.callback and util.trim(item[1]):gsub(":$","")==pair.label then item.callback() end
                else
                    s.owner:message(pair.label.."\n"..pair.value)
                end
            end
            rows[#rows+1]={pair.label,open,pair.action and "trash" or nil,pair.value,
                arrow=pair.action,sep=pair.sep,section=heading,id="field:"..i,h=60}
            heading=nil
        end
    end
    if heading then rows[#rows+1]={heading,original} end
    c:icon(battery and "battery" or "screen",54,y+32,33)
    c:text(f.title or "KOReader",88,y+32,c.w-175,22,"bold")
    c:circle("reloadStats","sync",c.w-54,y+32,function()
        s:back() s:deviceStats(f.id)
    end,{d=48,size=22})
    s:rows(c,f,rows,y+81)
end

-- Reading the list must not trigger a default server or inspect credentials.
-- Open a native browser only for the connection explicitly chosen by the user.
local function accounts(s,f)
    local plugin=f.plus and s.ui.cloudstorage
    if plugin then
        plugin:loadSettings()
        return plugin.servers,plugin.providers,plugin.settings:readSetting("default_server")
    end
    return Classic.readSettings({}):readSetting("cs_servers",{}),Providers
end

local function manager(s,f)
    local browser
    if f.plus then
        local plugin=s.ui.cloudstorage
        local root=require("cloudstorage")
        browser=root:new{
            title=plugin.title,subtitle="",settings=plugin.settings,servers=plugin.servers,
            providers=plugin.providers,_manager=plugin,
            close_callback=function()
                if browser.choose_folder_callback then
                    browser:init(true)
                    M:show(browser)
                else
                    local path=plugin.settings:readSetting("download_dir") or G_reader_settings:readSetting("lastdir")
                    local chooser=plugin.ui.file_chooser
                    if chooser and chooser.path==path then chooser:refreshPath() end
                end
            end}
        for _,p in pairs(plugin.providers) do p.base=browser end
    else
        browser=Classic:new{ui=s.ui}
    end
    local closed=browser.onCloseWidget
    browser.onCloseWidget=function(b,...)
        if closed then closed(b,...) end
        f.servers=nil
        if not s.closed then s:refresh() end
    end
    M:show(browser)
    return browser
end

function Layer:cloudSettings(plus)
    local plugin=self.ui.cloudstorage
    if plus then
        if not (plugin and plugin.providers and plugin.settings and plugin.servers) then
            return self:detailsCommand("cloudstorage")
        end
    else
        local ok,api=pcall(require,"apps/cloudstorage/cloudstorage")
        if not ok or not api.readSettings then return self:detailsCommand("cloud_storage") end
        Classic=api
    end
    self:push("cloud",{plus=plus})
end

V.cloud=function(s,c,f)
    local function openNative()
        f.servers=nil
        s:detailsCommand(f.plus and "cloudstorage" or "cloud_storage")
    end
    local title=f.plus and L("Облачное хранилище+") or L("Облачные хранилища")
    local y=s:sheet(c,f,title,{right=function(x,cy)
        c:circle("nativeCloud","more",x,cy,openNative)
    end})
    if not f.servers then
        local data,providers,default=accounts(s,f)
        f.servers={}
        for index,account in ipairs(data) do
            local p=providers[account.type]
            if p then
                f.servers[#f.servers+1]={name=account.name,index=index,
                    type=f.plus and p.name or p,primary=default==index,order=f.plus and account.order or index}
            end
        end
        table.sort(f.servers,function(a,b)
            if a.order==b.order then return a.index<b.index end
            return a.order<b.order
        end)
    end
    local function add()
        if f.plus then
            manager(s,f):showPlusRootDialog()
        else
            s:push("cloudProviders",{source=f})
        end
    end
    local function choose(entry,hold)
        return function()
            local browser=manager(s,f)
            for i,item in ipairs(browser.item_table) do
                if (item.server_idx or i)==entry.index and item.text==entry.name then
                    if hold then return browser:onMenuHold(item) end
                    return browser:onMenuSelect(item)
                end
            end
            s.owner:message(L("Список изменился. Выбери хранилище заново."),3)
        end
    end
    if #f.servers==0 then
        local cy=y+math.floor((c.h-y-125)*.4)
        c:icon("cloud",c.w/2,cy-30,78)
        c:center(L("Нет подключённых хранилищ"),c.w/2,cy+53,c.w-60,25,"display")
        c:paragraph(L("Добавь сервер, чтобы открывать книги и сохранять их на ридере."),62,cy+111,c.w-124,19,nil,c.low,"center",3)
    else
        local rows={}
        c:center(L("Удерживай название для настройки сервера."),c.w/2,y+27,c.w-55,17,nil,c.low)
        for _,entry in ipairs(f.servers) do
            rows[#rows+1]={entry.name,choose(entry,false),"cloud",entry.primary and "★" or nil,
                sub=entry.type,hold=choose(entry,true),id="server:"..entry.index}
        end
        s:rows(c,f,rows,y+62,c.h-112)
    end
    c:pill("addCloud",L("Добавить хранилище"),28,c.h-83,c.w-56,55,add,{icon="plus",primary=true})
end
V.cloudProviders=function(s,c,f)
    local function configure(key)
        return function()
            local owner=f.source
            s:back()
            manager(s,owner):configCloud(key)
        end
    end
    local rows={}
    for _,key in ipairs({"webdav","dropbox","ftp"}) do
        rows[#rows+1]={Providers[key],configure(key),"cloud",id="provider:"..key}
    end
    s:groupSheet(c,f,L("Добавить хранилище"),rows,{floating=true,y=c.h-330})
end
end
