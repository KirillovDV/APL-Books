-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Read the two live groups produced by PluginLoader. Its callbacks remain
-- authoritative for enable/disable, restart, cleanup and plugin removal.
local Loader=require("pluginloader")
local Catalog=require("books/catalog")
local hints={
    SSH={"ssh"},batterystat={"battery_statistics"},bookshortcuts={"book_shortcuts"},
    coverbrowser={"filemanager_display_mode","filebrowser_settings"},docsettingtweak={"doc_setting_tweak"},
    gestures={"gesture_manager","gesture_overview"},httpinspector={"httpremote"},keepalive={"keep_alive"},
    kosync={"progress_sync"},movetoarchive={"move_to_archive"},newsdownloader={"news_downloader"},
    perceptionexpander={"speed_reading_module_perception_expander"},readtimer={"read_timer"},
    systemstat={"system_statistics"},texteditor={"text_editor"},timesync={"synchronize_time"},
    externalkeyboard={"external_keyboard"},books={"books_open","books_control"},
}
local function records(s)
    local registry=s:find("plugin_management")
    local groups=registry and registry.sub_item_table or Loader:genPluginManagerSubItem()
    local plugins={}
    for _,p in ipairs(Loader.all_plugins or {}) do plugins[p.fullname]=p end
    local result={}
    for _,idx in ipairs({2,1}) do
        local group=groups[idx] and groups[idx].sub_item_table or {}
        for _,item in ipairs(group) do
            local meta=plugins[item.text]
            result[#result+1]={name=meta and meta.name or item.text,item=item,group=group,
                external=idx==2,meta=meta}
        end
    end
    return result
end
return function(Layer)
local V=Layer.views
V.plugins=function(s,c,f)
    local y=s:sheet(c,f,L("Плагины"),{right=function(x,cy)
        c:circle("manage","more",x,cy,function() s:command("plugin_management") end)
    end})
    local term=Catalog.norm(f.q)
    local function search()
        s:input(L("Поиск плагинов"),f.q or "",function(q)
            f.q=q f.page=1 s:refresh()
        end,{hint=L("Название плагина"),empty=true,ok=L("Найти")})
    end
    c:rect(22,y,c.w-44,52,c.control,26)
    c:icon("search",51,y+26,23)
    c:text(term=="" and L("Поиск плагинов") or f.q,78,y+26,c.w-175,19,nil,term=="" and c.low or c.fg)
    c:hit("query",22,y,c.w-44,52,search)
    if term~="" then
        c:circle("clear","close",c.w-49,y+26,function() f.q="" f.page=1 s:refresh() end,{size=18,d=42})
    end
    local rows={}
    local section
    for _,info in ipairs(records(s)) do
        local item=info.item
        if term=="" or Catalog.norm(info.name.." "..item.text):find(term,1,true) then
            local label=info.external and L("Сторонние") or L("Встроенные")
            local r={item.text,s:go("pluginInfo",{info=info}),"puzzle",item.checked_func() and L("Вкл.") or L("Выкл."),
                id="plugin:"..info.name,hold=function() s:select(item,info.group,true) end}
            if label~=section then
                if #rows>0 then rows[#rows].sep=true end
                r.section=label section=label
            end
            rows[#rows+1]=r
        end
    end
    if #rows==0 then c:empty("puzzle",L("Нет совпадений"),L("Проверь название или очисти поиск.")) end
    s:rows(c,f,rows,y+66)
end
V.pluginInfo=function(s,c,f)
    local p=f.info
    local active=Loader:isPluginLoaded(p.name)
    local configured=p.item.checked_func()
    local y=s:sheet(c,f,p.item.text)
    c:icon("puzzle",c.w/2,y+36,46)
    c:center(p.name,c.w/2,y+93,c.w-56,25,"display")
    local status=active and L("Загружен") or configured and L("Включён, сейчас не загружен") or L("Выключен")
    c:center(status,c.w/2,y+126,c.w-56,18,nil,c.low)
    local rows={}
    local toggle=s:menuRow(p.item,p.group,L("Включить плагин"))
    local apply=toggle[2]
    toggle[2]=function()
        s:confirm(configured and L("Выключить плагин?") or L("Включить плагин?"),
            L("Может потребоваться перезапуск."),configured and L("Выключить") or L("Включить"),apply)
    end
    toggle.id="enablePlugin"
    rows[1]=toggle
    rows[2]={L("О плагине"),function()
        s.owner:message(p.meta and p.meta.description or p.item.text)
    end,"info",sep=true,id="aboutPlugin"}
    local ids=hints[p.name] or {p.name}
    for _,key in ipairs(ids) do
        local item,parent=s:find(key)
        if item and item~=p.item then rows[#rows+1]=s:menuRow(item,parent,nil,"tools") end
    end
    if p.name=="books" then rows[#rows+1]={L("Оформление и запуск"),s:go("preferences"),"gear",id="preferences"} end
    rows[#rows+1]={L("Управление плагином"),function() s:select(p.item,p.group,true) end,"more",id="management"}
    s:rows(c,f,rows,y+165)
end
end
