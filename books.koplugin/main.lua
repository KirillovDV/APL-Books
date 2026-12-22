-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local Input = require("ui/widget/container/inputcontainer")
local M = require("ui/uimanager")
local Device = require("device")
local Event = require("ui/event")
local Dispatcher = require("dispatcher")
local Info = require("ui/widget/infomessage")
local Network = require("ui/network/manager")
local time = require("ui/time")
local logger = require("logger")
local lfs = require("libs/libkoreader-lfs")
local Catalog = require("books/catalog")
local Layer = require("books/layer")
local Books = Input:extend{ name="books", is_doc_only=false }

require("books/library")(Layer)
require("books/welcome")(Layer)
require("books/shelves")(Layer)
require("books/files")(Layer)
require("books/batch")(Layer)
require("books/sources")(Layer)
require("books/services")(Layer)
require("books/words")(Layer)
require("books/timer")(Layer)
require("books/qr")(Layer)
require("books/metadata")(Layer)
require("books/image")(Layer)
require("books/archive")(Layer)
require("books/menus")(Layer)
require("books/organize")(Layer)
require("books/dictionary")(Layer)
require("books/gestures")(Layer)
require("books/plugins")(Layer)
require("books/stats")(Layer)
require("books/timeline")(Layer)
require("books/control")(Layer)
local Reader = require("books/reader")(Layer)
require("books/options")(Layer)
require("books/values")(Layer)
local Themes=require("books/themes")(Layer)
require("books/detail")(Layer)
require("books/navigation")(Layer)
require("books/chapters")(Layer)
local Style = require("books/style")
local Assist = require("books/assist")
Assist.init(Layer)
local Links=require("books/links")(Layer)
local Definition=require("books/definition")(Layer)
local Sleep=require("books/sleep")(Layer)
local Selection=require("books/selection")(Layer)

function Books:get(k,default)
    if self.document and (k=="reader" or k=="edge" or k=="style" or k=="compactDictionary") then return true end
    local v=self.prefs[k]
    if v==nil then return default end
    return v
end
function Books:save(k,v)
    self.prefs[k]=v
    G_reader_settings:saveSetting("books_ui",self.prefs)
end
function Books:message(text,timeout)
    M:show(Info:new{text=text,timeout=timeout})
end
function Books:protect(fn)
    local ok,err=xpcall(fn,debug.traceback)
    if not ok then
        logger.err("Books:",err)
        if self.layer then self.layer:close() end
        self:message(L("Не удалось выполнить действие. Попробуй ещё раз."))
    end
    return ok
end
function Books:emit(event,...)
    local handled=self.ui:handleEvent(Event:new(event,...))
    if self.layer and (event=="SwapRotation" or event=="SetRotationMode") then
        self.layer:refresh("full")
    end
    return handled
end
-- The radio may be enabled while the interface is not associated. Query
-- the local link, never a WAN service or the list of saved networks. Only
-- the control centre needs the SSID (currentEssid over LIPC on Kindle).
function Books:wifiState(with_name)
    local state=self.wifi
    local now=time.now()
    if not state or now-state.at>=time.s(2) then
        state={at=now,on=false,connected=false}
        if Device:hasWifiToggle() then
            local ok,value=pcall(Network.isWifiOn,Network)
            state.on=ok and not not value
            if state.on then
                ok,value=pcall(Network.isConnected,Network)
                state.connected=ok and not not value
            end
        end
        self.wifi=state
    end
    if with_name and state.connected and not state.checked_name then
        state.checked_name=true
        local ok,nw=pcall(Network.getCurrentNetwork,Network)
        if ok and type(nw)=="table" and type(nw.ssid)=="string" then
            local name=require("util").fixUtf8(nw.ssid,"�"):gsub("%c"," ")
            if name:find("%S") then state.ssid=name end
        end
    end
    return state
end
function Books:isWifiOn()
    return self:wifiState().on
end
function Books:isWifiConnected()
    return self:wifiState().connected
end
function Books:onSetDimensions()
    if self.layer and not self.layer.closed then self.layer:onSetDimensions() end
end
function Books:refreshWifi()
    if self.dead or self.detached or self.suspended then return end
    if self.layer then
        local f=self.layer:f()
        if f.redrawWifi and M:getTopmostVisibleWidget()==self.layer then f.redrawWifi()
        else self.layer:refresh() end
    elseif self.document then require("books/indicators").refreshTop(self) end
end
function Books:onNetworkConnected()
    self.wifi=nil
    self:refreshWifi()
end
function Books:onNetworkDisconnected()
    self.wifi=nil
    -- Disconnection can precede removal of the old IP address.
    if self.suspended then return end
    self:wifiState().connected=false
    self:refreshWifi()
end
function Books:onSuspend()
    self.suspended=true
    self.wifi=nil
end
function Books:onResume()
    self.suspended,self.wifi=nil,nil
    if self.layer then self.layer:refresh() else self:refreshWifi() end
end
function Books:catalog()
    if self.data and self.data:settingsChanged() then self.data:close() self.data=nil end
    if not self.data then
        self.data=Catalog.new(self)
        if not self.document then self.data:start() end
    end
    return self.data
end
function Books:init()
    self.prefs=G_reader_settings:readSetting("books_ui",{})
    self.ui.menu:registerToMainMenu(self)
    if not Books._registered then
        Dispatcher:registerAction("books_open",{category="none",event="BooksOpen",title=L("Книги"),general=true})
        Dispatcher:registerAction("books_control",{category="none",event="BooksControl",title=L("Пункт управления"),general=true})
        Books._registered=true
    end
    Sleep.install()
    if self:get("style",true) then
        Style.install(self.path)
        Definition.attach(self)
    end
    if self.document then
        self:protect(function() Reader.prepare(self) Themes.prepare(self) end)
        self.ui:registerPostReaderReadyCallback(function() self:protect(function()
            if self:get("reader",true) then self:initialAppearance() end
            Reader.attach(self) Selection.attach(self) Links.attach(self)
            Assist.attach(self)
        end) end)
    end
end
function Books:initialAppearance()
    -- A fresh profile follows the design. Never flip a saved day/night choice.
    if G_reader_settings:hasNot("night_mode") then self:toggleNight() end
end
function Books:onShow()
    if self.document or self.dead or self.layer or self.shown or self.ui.selected_files then return end
    self.shown=true
    self:protect(function() Assist.attach(self) end)
    local destination=require("books/readinginput").takeHome()
    if destination or self:get("startup",true) then
        -- Defer to the end of FM initialisation, so the file chooser and every
        -- installed plugin have had a chance to register their commands.
        M:nextTick(function()
            if self.dead or self.layer then return end
            local top=M:getTopmostVisibleWidget()
            if top==self.ui or (top and (top.toast or top.timeout)) then
                self:protect(function() self:initialAppearance() self:open(not self:get("introduced",false) and "welcome" or destination or "home") end)
            end
        end)
    end
end
-- Actions can originate on the page, without an existing Books sheet.
-- Build the requested view before showing it. A standalone keyboard or
-- unavailable command must not leave an empty input blocker on the stack.
function Books:present(build,...)
    if self.dead or self.detached then return end
    local layer=self.layer or Layer:new{owner=self}
    build(layer,...)
    if not self.layer and not layer.closed and #layer.stack>0 then
        self.layer=layer
        M:show(layer,"ui")
    end
    return layer
end
function Books:open(name,data)
    return self:present(function(layer)
        if not self.document and #layer.stack==0 then
            self:catalog()
            if name~="home" and name~="welcome" then layer:push("home") end
        end
        layer:push(name,data)
    end)
end
function Books:onBooksOpen()
    if self.layer then self.layer:close() end
    self:open(self.document and "readmenu" or "home")
    return true
end
function Books:onBooksControl()
    self:open("control")
    return true
end
function Books:onCloseWidget()
    self.dead=true
    Assist.detach(self)
    if self.layer then self.layer:close() end
    if self.data then self.data:close() self.data=nil end
end
function Books:onCloseDocument()
    self.detached=true
    Assist.detach(self)
    if self.restore_raster then self.restore_raster() self.restore_raster=nil end
    if self.restore_indicators then self.restore_indicators() self.restore_indicators=nil end
    if self.original_margins then self.document.setPageMargins=self.original_margins end
    if self.layer then self.layer:close() end
    if self.data then self.data:close() self.data=nil end
end
function Books:onBookMetadataChanged()
    if self.data and not self.document then self.data:start() end
end
function Books:toggleNight()
    self:emit("ToggleNightMode")
    if self.layer then self.layer:refresh("full") end
end
function Books:read(file,action)
    local current=self.document and self.document.file==file
    if not file or lfs.attributes(file,"mode")~="file" or (not current and not self:catalog():allowed(file)) then
        self:message(L("Файл недоступен. Обнови библиотеку."))
        return
    end
    if self.layer then self.layer:close() end
    if current then
        if action then action(self.ui) end
    elseif self.document then
        self.ui:switchDocument(file,nil,action)
    else
        self.ui:openFile(file,nil,nil,nil,action)
        if not self.dead then Layer.offerRestore(self,file) end
    end
end
function Books:addToMainMenu(items)
    items.books_open={
        text=self.document and L("APL-Books · Меню чтения") or L("APL-Books · Главная"),
        sorting_hint="tools",
        callback=function() M:nextTick(function() self:onBooksOpen() end) end,
    }
    items.books_control={
        text=L("APL-Books · Пункт управления"),sorting_hint="tools",
        callback=function() M:nextTick(function() self:onBooksControl() end) end,
    }
end
return Books
