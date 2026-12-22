-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Bridge the active MenuSorter tree, including commands added by plugins.
-- TouchMenu owns the callback protocol and input handling. Books presents its
-- rows in paged sheets and keeps the ordinary menus available independently.
local M=require("ui/uimanager")
local Device=require("device")
local Touch=require("ui/widget/touchmenu")
local Catalog=require("books/catalog")
local Dispatcher=require("dispatcher")
local logger=require("logger")
local tabs={filemanager_settings=L("Файлы и библиотека"),setting=L("Настройки"),tools=L("Инструменты"),
    plus_menu=L("Действия с файлами"),main=L("Основное"),search=L("Поиск"),navi=L("Навигация"),
    typeset=L("Оформление книги"),filemanager=L("Вернуться к файлам")}
local names={network=L("Wi-Fi и сеть"),taps_and_gestures=L("Касания и жесты"),device=L("Устройство"),
    navigation=L("Кнопки и переходы"),language=L("Язык интерфейса"),document=L("Документы"),
    screen=L("Экран"),frontlight=L("Яркость и теплота"),night_mode=L("Ночной режим"),
    gesture_manager=L("Назначение жестов"),status_bar=L("Строка состояния")}
local symbols={navi="map",setting="gear",screen="screen",device="screen",tools="tools",search="search",
    filemanager_settings="folder",plus_menu="plus",filemanager="lib",main="more",typeset="aa",
    network="wifi",night_mode="moon",document="doc",status_bar="battery",taps_and_gestures="hand",
    navigation="arrow",language="globe",screen_rotation="rotation",frontlight="sun",autowarmth="warm",
    statistics="chart",gesture_manager="hand",plugin_management="puzzle",time="clock",patch_management="terminal",
    profiles="person",calendar="clock",book_info="info",book_status="star",history="clock",
    bookmark_browser="mark",favorites="heart",collections="folder",opds="globe",progress_sync="sync",
    exit_menu="power",sleep="moon",poweroff="power",cloud_storage="cloud",style_tweaks="brush",
    table_of_contents="list",book_map="map",bookmarks="mark",go_to="pages",fulltext_search="search",
    help="info",about="info",network_wifi="wifi",dictionary_lookup="book",text_editor="edit",
    search_menu="search",read_timer="timer",terminal="terminal",screensaver="moon",doc_setting_tweak="tools"}

local function prop(item,k,default)
    local func=item[k.."_func"]
    if func then
        local ok,val=pcall(func)
        if not ok then logger.warn("Books: menu",item.id,k,val) return default end
        return val
    end
    if item[k]~=nil then return item[k] end
    return default
end
local function title(item)
    return tabs[item.id] or prop(item,"text",nil) or names[item.id] or item.id or L("Параметры")
end
local function enabled(item)
    return prop(item,"enabled",false)~=false or (item.enabled==nil and not item.enabled_func)
end
local function eachStatic(items,fn,seen)
    if not items or seen[items] then return end
    seen[items]=true
    for _,v in ipairs(items) do
        if type(v)=="table" then
            fn(v,items)
            eachStatic(v.sub_item_table or (#v>0 and v),fn,seen)
        end
    end
end

return function(Layer)
local V=Layer.views
function Layer:menu()
    local menu=self.ui.menu
    if not menu.tab_item_table then menu:setUpdateItemTable() end
    return menu.tab_item_table
end
function Layer:find(id)
    local menu=self:menu()
    local result,parent
    eachStatic(menu,function(v,list)
        if not result and v.id==id then result=v parent=list end
    end,{})
    return result,parent
end
function Layer:original()
    if self.owner.document then return self:push("allMenus") end
    self:close()
    self.ui.menu:onShowMenu()
end
function Layer:menuProxy(f,item,parent)
    local s=self
    local proxy=setmetatable({
        item_table=parent or f.items or {},item_table_stack={},tab_item_table=self:menu(),
        page=f.page,last_index=1,show_parent=self, width=self.dimen.w,
    },{__index=Touch})
    for _,frame in ipairs(self.stack) do
        if frame.items and frame~=f then table.insert(proxy.item_table_stack,frame.items) end
    end
    local before=proxy.item_table
    function proxy:closeMenu()
        if not s.closed then s:dismiss() end
    end
    proxy.onClose=proxy.closeMenu
    function proxy:backToUpperMenu()
        if not s.closed then return s:back() end
    end
    function proxy:updateItems(page,focus)
        if s.closed then return end
        if self.item_table~=before then
            local next_frame={title=title(item),items=self.item_table,page=1,focus=focus,
                patches=f.patches or item.id=="patch_management"}
            s:push("native",next_frame)
            f=next_frame
            before=self.item_table
        else
            if page then f.page=page end
            if focus then f.focus=focus end
            s:refresh()
        end
    end
    return proxy
end
function Layer:select(item,parent,hold,on_check)
    if not item then return end
    if not enabled(item) then
        local help=item.help_text_func and item.help_text_func(self) or item.help_text
        if help then self.owner:message(help) end
        return
    end
    if item.id=="ai_assistant" and self.owner.ai then
        return self:push(hold and "aiHelp" or "aiHome")
    end
    if not hold then
        if item.id=="dictionary_lookup" then return self:openDictionary() end
        if item.id=="dictionary_lookup_history" or item.id=="wikipedia_history" then
            return self:historyList(item.id=="wikipedia_history")
        end
        if item.id=="frontlight" then return self:push("light") end
        local edit=self:editorFor(item,parent)
        if edit then return edit() end
    end
    local route=not hold and self.owner.reading_routes and self.owner.reading_routes[item.id]
    if route then return route() end
    if not hold and #item>0 and not item.sub_item_table and not item.callback then
        return self:push("native",{title=title(item),items=item})
    end
    if not hold and item.id=="books_open" then return self.owner:onBooksOpen() end
    if not hold and item.id=="books_control" then return self:push("control") end
    local f=self:f()
    local proxy=self:menuProxy(f,item,parent)
    if hold then
        Touch.onMenuHold(proxy,item,true)
    elseif not item.callback and not item.callback_func and not item.sub_item_table and not item.sub_item_table_func
        and not item.tap_input and not item.tap_input_func and not item.checkmark_callback then
        Touch.onMenuHold(proxy,item,true)
    else
        Touch.onMenuSelect(proxy,item,on_check)
    end
end
-- Detailed editors requested explicitly from a Books sheet must not
-- re-enter the event that opened it. Keep the original receiver per book.
function Layer:detailsCommand(id)
    local open=self.owner.details_commands and self.owner.details_commands[id]
    if open then return open() end
    return self:command(id)
end
function Layer:command(id)
    local item,parent=self:find(id)
    if not item then
        self.owner:message(L("Команда недоступна для этого документа или устройства."),3)
        return
    end
    return self:select(item,parent)
end
function Layer:menuRow(item,parent,override,icon)
    local label=override or title(item)
    local check=prop(item,"checked")
    local is_toggle=item.checked_func or item.checked~=nil
    local branch=item.sub_item_table or item.sub_item_table_func or #item>0
    local r={label,function(x)
        if item.id=="ai_assistant" and self.owner.ai then return self:push("aiHome") end
        if item.id=="wikipedia_lookup" and self.ui.wikipedia and self.ui.wikipedia.onLookupWikipedia then
            return self:wikiLookup()
        end
        if item.id=="bookmark_browser" then return self:notebook() end
        if item.id=="quickstart_guide" then return self:push("guide") end
        if item.id=="read_timer" then return self:timer() end
        if item.id=="qrclipboard" then return self:shareQR() end
        if item.id=="vocabbuilder" then return self:words() end
        if item.id=="opds" then return self:catalogues() end
        if item.id=="cloud_storage" or item.id=="cloudstorage" then return self:cloudSettings(item.id=="cloudstorage") end
        if item.id=="battery_statistics" or item.id=="system_statistics" then return self:deviceStats(item.id) end
        if item.id=="screensaver" then return self:push("sleepsettings") end
        if item.id=="gesture_manager" then return self:gesturesMenu() end
        local on_check=item.checkmark_callback and x and x>(self.dimen.w/self.scale-111)
        self:select(item,parent,false,on_check)
    end, icon or symbols[item.id],id=item.id or label,disabled=not enabled(item),
        hold=function() self:select(item,parent,true) end,sep=item.separator,radio=item.radio,
        arrow=branch or item.tap_input or item.tap_input_func or not is_toggle}
    if item.id=="ai_assistant" and self.owner.ai then r[1]="AI Assistant" r[3]="sparkles" end
    if is_toggle then r.check=not not check end
    if item.font_func then
        local ok,face=pcall(item.font_func,19)
        if ok and face then r.face=face end
    end
    return r
end
function Layer:commandRow(id,label,icon)
    local item,parent=self:find(id)
    if not item then
        if id=="cloud_storage" then item,parent=self:find("cloudstorage") end
        if not item then return {label or names[id] or id,nil,icon,L("Недоступно"),disabled=true,id=id} end
    end
    return self:menuRow(item,parent,label,icon)
end
function Layer:treeRows(items,pretty)
    local rows={}
    for _,v in ipairs(items) do
        if type(v)=="table" then
            local r=self:menuRow(v,items,pretty and names[v.id])
            rows[#rows+1]=r
        end
    end
    return rows
end
V.native=function(s,c,f)
    local rows=s:treeRows(f.items)
    local y=s:sheet(c,f,f.title,{right=function(x,cy)
        c:circle("allMenus","more",x,cy,s:go("allMenus"))
    end})
    if #rows==0 then c:empty("tools",L("Нет доступных пунктов"),L("Проверь выбранный документ и плагины.")) return end
    s:rows(c,f,rows,y)
end
V.allMenus=function(s,c,f)
    local rows=s:treeRows(s:menu())
    if s.owner.document then
        -- Retain every tab supplied by ReaderMenu, including plugin tabs.
        local extra={{L("Поиск настроек"),s:go("menuSearch"),"search",sep=true,id="menuSearch"}}
        for _,r in ipairs(rows) do extra[#extra+1]=r end
        extra[#extra].sep=true
        extra[#extra+1]={L("Параметры документа"),s:go("options"),"aa",id="options"}
        if not s.ui.paging then
            extra[#extra+1]={L("Фокус на строке"),function() s.owner:toggleFocus() end,"focus",
                check=not not s.owner.focus,id="focus"}
        end
        extra[#extra+1]={L("Показатели чтения"),function()
            local enabled=not s.owner:get("indicators",false)
            s.owner:save("indicators",enabled)
            if enabled and not s.ui.view.footer_visible then s.ui.view.footer:onToggleFooterMode() end
            s:clearPage()
            s:refresh()
        end,"chart",check=s.owner:get("indicators",false),id="indicators",
            hold=function() s:command("status_bar") end}
        if s.owner.ai then extra[#extra+1]={"AI Assistant",s:go("aiHome"),"sparkles",id="assistant"} end
        extra[#extra+1]={L("Действия и жесты"),s:go("actions"),"hand",id="actions"}
        extra[#extra+1]={"APL-Books",s:go("preferences"),"book",id="preferences"}
        extra[#extra+1]={L("На главную"),function() s.owner:home() end,"home",id="home"}
        return s:groupSheet(c,f,L("Настройки чтения"),extra)
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("Поиск настроек"),s:go("menuSearch"),"search",id="menuSearch"}
    rows[#rows+1]={L("Действия и жесты"),s:go("actions"),"hand",id="actions"}
    rows[#rows+1]={L("Стандартное меню KOReader"),function() s:original() end,"book",id="original"}
    s:groupSheet(c,f,L("Все функции"),rows)
end
V.menuSearch=function(s,c,f)
    local y=s:sheet(c,f,L("Поиск настроек"))
    local function search()
        s:input(L("Поиск настроек"),f.q or "",function(q)
            f.q=q f.page=1 f.matches={}
            if q~="" then
                local term=Catalog.norm(q)
                local function collect(items,path,depth,ancestors_enabled)
                    if depth>10 or items.ignored_by_menu_search then return end
                    for _,item in ipairs(items) do
                        if type(item)=="table" and not item.ignored_by_menu_search then
                            local label=title(item)
                            local allowed=ancestors_enabled and enabled(item)
                            if Catalog.norm(label.." "..(item.id or "")):find(term,1,true) then
                                f.matches[#f.matches+1]={item=item,parent=items,path=path,allowed=allowed}
                            end
                            local sub=prop(item,"sub_item_table") or (#item>0 and item)
                            if sub then collect(sub,label,depth+1,allowed) end
                        end
                    end
                end
                collect(s:menu(),"KOReader",1,true)
            end
            s:refresh()
        end,{hint=L("Название настройки"),empty=true,ok=L("Найти")})
    end
    c:rect(22,y,c.w-44,55,c.block,27)
    c:icon("search",51,y+27,24)
    c:text(f.q and f.q~="" and f.q or L("Название настройки"),80,y+27,c.w-130,19,nil,c.low)
    c:hit("query",22,y,c.w-44,55,search)
    local rows={}
    if f.q and f.q~="" then
        for _,match in ipairs(f.matches) do
            local r=s:menuRow(match.item,match.parent)
            r.sub=match.path
            r.disabled=r.disabled or not match.allowed
            rows[#rows+1]=r
        end
        if #rows==0 then c:empty("search",L("Нет совпадений"),L("Попробуй другое название.")) end
    else rows=s:treeRows(s:menu()) end
    s:rows(c,f,rows,y+73)
end

V.settings=function(s,c,f)
    local setting=s:find("setting")
    local rows={{L("Поиск настроек"),s:go("menuSearch"),"search",id="menuSearch"},
        {L("Экран сна"),s:go("sleepsettings"),"moon",sep=true,id="sleep"}}
    if setting then
        for _,item in ipairs(setting.sub_item_table or setting) do
            local r=s:menuRow(item,setting,names[item.id])
            if item.id=="frontlight" then r[2]=s:go("light") r.arrow=true
            elseif item.id=="night_mode" then
                r[2]=function() s.owner:toggleNight() end
                r.check=G_reader_settings:isTrue("night_mode")
            end
            r.sep=item.id=="device" or item.id=="status_bar"
            rows[#rows+1]=r
        end
    end
    rows[#rows].sep=true
    rows[#rows+1]={"APL-Books",s:go("preferences"),"book",id="preferences"}
    rows[#rows+1]={L("Все функции KOReader"),s:go("allMenus"),"tools",id="allMenus"}
    s:groupSheet(c,f,L("Настройки"),rows,{cross=true})
end
V.preferences=function(s,c,f)
    local rows={}
    local function choose(key,label,default,apply,sep)
        local active=s.owner:get(key,default)
        rows[#rows+1]={label,function()
            s.owner:save(key,not active)
            if apply then apply(not active) end
            s:refresh()
        end,check=active,sep=sep,id=key}
    end
    if not s.owner.document then
        choose("startup",L("Открывать главную поверх файлов"),true)
        choose("edge",L("Свайп сверху в библиотеке"),true,nil,true)
    else
        rows[#rows+1]={L("Свайп вниз"),nil,"down",L("Пункт управления")}
        rows[#rows+1]={L("Свайп от нижнего края вверх"),nil,"up",L("На главную"),sep=true}
        rows[#rows+1]={L("Зоны касания"),s:go("tapzones"),"hand",id="tapzones"}
    end
    if not s.owner.document then choose("compactDictionary",L("Краткие карточки словаря в библиотеке"),true) end
    choose("contrast",L("Высокий контраст"),false)
    choose("keepCovers",L("Сохранять цвета обложек ночью"),true,nil,true)
    rows[#rows+1]={L("Экран сна"),s:go("sleepsettings"),"moon",id="sleep"}
    rows[#rows+1]={L("О программе"),s:go("about"),"info",id="about"}
    if not s.owner.document then rows[#rows+1]={L("Обычный файловый менеджер"),function() s:close() end,"folder",id="classic"} end
    rows[#rows+1]=s:commandRow("plugin_management",L("Управление плагинами"),"puzzle")
    s:groupSheet(c,f,"APL-Books",rows)
end
local function extras(s)
    local rows={
        {L("Пункт управления"),s:go("control"),"tools",id="center"},
        {L("Настройки"),s:go("settings"),"gear",id="settings"},
        s:commandRow("tools",L("Инструменты"),"tools"),
        {L("Плагины"),s:go("plugins"),"puzzle",id="plugin_management"},
        {L("Все функции KOReader"),s:go("allMenus"),"list",sep=true,id="allMenus"},
        {L("Статистика"),s:go("statistics"),"chart",id="statistics"},
        {L("Недавние"),s:go("collection",{id="history",title=L("Недавние")}),"clock",id="history"},
        {L("Избранное"),s:go("collection",{id={name="favorites"},title=L("Избранное")}),"heart",id="favorites"},
        s:commandRow("bookmark_browser",L("Все закладки и заметки"),"mark"),
        s:commandRow("profiles",L("Профили"),"person"),
        s:commandRow("help",L("Помощь"),"info"),
        {L("Настройки интерфейса"),s:go("preferences"),"book",id="preferences"},
        {L("Обычный файловый менеджер"),function() s:close() end,"folder",id="classic"},
        s:commandRow("exit_menu",L("Питание и выход"),"power"),
    }
    rows[4].sep=false
    rows[10].sep=true
    return rows
end
V.more=function(s,c,f)
    s:page(c,f,L("Ещё"))
    c:circle("account","person",c.w-55,72,s:go("account"))
    s:rows(c,f,extras(s),118,c.h-94,30)
end
V.guide=function(s,c,f)
    local function original() s:command("quickstart_guide") end
    local y=s:sheet(c,f,L("Как пользоваться"),{right=function(x,cy)
        c:circle("guideSettings","gear",x,cy,s:go("preferences"))
    end})
    local tips={
        {L("Пункт управления"),L("Свайп вниз от верхнего края"),"tools"},
        {L("Открыть книгу"),L("Нажать обложку"),"bookOpen"},
        {L("Действия с книгой"),L("Удерживать обложку или нажать «…»"),"more"},
        {L("Листать"),L("Нажать у края страницы или смахнуть"),"pages"},
        {L("Скрыть панели"),L("Коснуться центра страницы"),"eye"},
        {L("Меню чтения"),L("Кнопка внизу справа"),"list"},
        {L("Выделить текст"),L("Удерживать слово и провести по тексту"),"edit"},
        {L("Поиск по заметкам"),L("Поиск → Заметки и закладки"),"search"},
        {L("Закрыть панель"),L("Смахнуть вниз или нажать крестик"),"down"},
        {L("Настройки чтения"),L("Меню чтения → шестерёнка"),"gear"},
        {L("На главную"),L("Свайп вверх от нижнего края книги"),"home"},
    }
    local rows={}
    for i,item in ipairs(tips) do
        rows[#rows+1]={item[1],function() s.owner:message(item[1].."\n"..item[2]) end,item[3],item[2],
            h=58,arrow=false,id="tip:"..i}
    end
    s:rows(c,f,rows,y,c.h-95)
    c:pill("officialGuide",L("Руководство KOReader"),26,c.h-82,c.w-52,54,original,{icon="book",primary=true})
end
V.about=function(s,c,f)
    local y=s:sheet(c,f,L("О программе"))
    c:icon("book",c.w/2,y+52,79)
    c:center("APL-Books",c.w/2,y+133,c.w-70,36,"display")
    c:center((s.owner.version or "").." · KOReader "..require("version"):getCurrentRevision(),
        c.w/2,y+184,c.w-60,18,nil,c.low)
    local label=Device.model.." · "..Device.screen:getWidth().." × "..Device.screen:getHeight()
    c:center(label,c.w/2,y+217,c.w-66,17,nil,c.low)
    s:rows(c,f,{
        s:commandRow("system_statistics",L("Сведения о системе"),"screen"),
        s:commandRow("quickstart_guide",L("Краткое руководство"),"book"),
        {L("Все функции KOReader"),s:go("allMenus"),"list",id="allMenus"},
        {L("Установить обновление"),function()
            s:confirm(L("Установить обновление?"),"APL-Books.zip + SHA256SUMS",L("Установить"),function()
                local ok=require("books/update").install(require("datastorage"):getDataDir())
                M:show(require("ui/widget/infomessage"):new{
                    text=ok and L("Перезапустите KOReader.") or L("Проверьте файлы обновления и папку plugins.")})
            end)
        end,"down",id="aplUpdate"},
        {L("О KOReader"),function() s:command("about") end,"info",id="originalAbout"},
    },y+260)
end
V.moreMenu=function(s,c,f)
    s:groupSheet(c,f,L("Книги"),{
        {L("Вернуться в библиотеку"),function() s:root("library") end,"lib"},
        {L("Настройки"),s:go("settings"),"gear"},
        {L("Открыть KOReader"),function() s:close() end,"book",sep=true},
        s:commandRow("exit_menu",L("Питание и выход"),"power"),
    },{floating=true,y=c.h-395})
end
V.account=function(s,c,f)
    local y=s:sheet(c,f,L("Профиль"),{cross=true})
    local owner=s.owner
    local function edit()
        s:input(L("Имя в профиле"),owner:get("name",L("Читатель")),function(value)
            owner:save("name",value)
            local chars={}
            for ch in value:gmatch("%S+") do
                local first=ch:match("^[%z\1-\127\194-\244][\128-\191]*")
                if first then chars[#chars+1]=first end
                if #chars==2 then break end
            end
            owner:save("initials",table.concat(chars))
            s:refresh()
        end)
    end
    c:center(owner:get("initials","B"),c.w/2,y+37,158,42,"display")
    c:center(owner:get("name",L("Читатель")),c.w/2,y+89,c.w-84,26,"display")
    c:center(L("Личная библиотека"),c.w/2,y+128,340,17,nil,c.low)
    c:hit("profileName",60,y,c.w-120,150,edit)
    s:rows(c,f,{
        {L("Статистика"),s:go("statistics"),"chart",id="statistics"},
        {L("Цель на сегодня"),s:go("goal"),"clock",owner:get("goal",20)..L(" мин"),id="goal"},
        {L("Цель на год"),s:go("yeargoal"),"book",owner:get("yeargoal",12),id="yeargoal"},
        s:commandRow("profiles",L("Профили KOReader"),"person"),
        {L("Настройки"),s:go("settings"),"gear",id="settings"},
        s:commandRow("progress_sync",L("Синхронизация прогресса"),"sync"),
        s:commandRow("exit_menu",L("Завершить работу"),"power"),
    },y+175)
end
local function goal(s,c,f)
    local year=f.name=="yeargoal"
    f.value=f.value or s.owner:get(f.name,year and 12 or 20)
    local y=s:sheet(c,f,year and L("Цель на год") or L("Цель на сегодня"),{floating=true,y=c.h-352})
    c:center(f.value..(year and L(" кн.") or L(" мин")),c.w/2,y+78,310,44,"display")
    c:circle("less","minus",c.w/2-201,y+78,function() f.value=math.max(1,f.value-1) s:refresh() end)
    c:circle("more","plus",c.w/2+201,y+78,function() f.value=math.min(year and 999 or 1440,f.value+1) s:refresh() end)
    c:pill("save",L("Сохранить"),47,y+172,c.w-94,54,function() s.owner:save(f.name,f.value) s:back() end,{primary=true})
end
V.goal=goal
V.yeargoal=goal
-- Use the same live set (including dynamic actions) and option editors as
-- gestures and profiles. No action is executed while browsing.
V.actions=function(s,c,f)
    if not f.items then
        f.location={} f.items={} f.caller={}
        Dispatcher:addSubMenu(f.caller,f.items,f.location,"selection")
    end
    local rows=s:treeRows(f.items)
    table.insert(rows,1,{L("Назначить жест"),function() s:gesturesMenu() end,"hand",sep=true,id="gesture"})
    table.insert(rows,2,{L("Профили"),function() s:command("profiles") end,"person",sep=true,id="profiles"})
    local choices=f.location.selection
    local count=Dispatcher:_itemsCount(choices) or 0
    local y=s:sheet(c,f,L("Действия и жесты"))
    s:rows(c,f,rows,y,c.h-99)
    c:pill("run",L("Выполнить выбранные · ")..count,25,c.h-82,c.w-50,55,count>0 and function()
        s:confirm(L("Выполнить действия?"),L("Количество команд — ")..count,L("Выполнить"),function()
            s:close()
            Dispatcher:execute(choices)
        end)
    end or nil,{primary=true})
end
end
