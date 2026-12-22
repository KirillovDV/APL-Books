-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Store edits in KOReader's custom_metadata.lua. The document itself never
-- gets rewritten. Keep all edits pending until the explicit Save action.
local M=require("ui/uimanager")
local Event=require("ui/event")
local DocSettings=require("docsettings")
local Registry=require("document/documentregistry")
local util=require("util")
local lfs=require("libs/libkoreader-lfs")
local fields={
    {"title",L("Название"),L("Название книги")},
    {"authors",L("Автор"),L("Имя автора"),true},
    {"series",L("Серия"),L("Название серии")},
    {"keywords",L("Теги"),L("Теги"),true},
    {"series_index",L("Номер в серии"),L("Например, 2")},
    {"language",L("Язык"),L("Например, ru")},
    {"description",L("Описание"),L("О книге"),true},
}
local function editor(s,b)
    local ui=s.ui
    local file=b.file
    local path=DocSettings:findCustomMetadataFile(file)
    local custom=path and DocSettings.openSettingsFile(path)
    local props=ui.bookinfo:getDocProps(file,ui.document and ui.document.file==file and ui.doc_props or nil)
    local original=util.tableDeepCopy(custom and custom:readSetting("doc_props") or props)
    original.display_title=nil
    original.pages=props.pages or original.pages
    local changes=custom and custom:readSetting("custom_props") or {}
    return {book=b,fields=fields,original=original,current=props,previous=changes,
            edited=util.tableDeepCopy(changes),settings=custom or DocSettings.openSettingsFile(),path=path}
end
local function announce(s,b,meta,key,old)
    local file=b.file
    M:broadcastEvent(Event:new("InvalidateMetadataCache",file))
    M:broadcastEvent(Event:new("BookMetadataChanged",{
        filepath=file,doc_props=meta,metadata_key_updated=key,metadata_value_old=old,
    }))
    local data=s.owner:catalog()
    data:setMeta(b,meta)
    local latest=data.byPath[file]
    if latest then data:setMeta(latest,meta) end
    s:refresh()
end
local function apply(s,f)
    local file=f.book.file
    if lfs.attributes(file,"mode")~="file" then
        s.owner:message(L("Файл больше недоступен."),3) return
    end
    local changed={}
    for _,entry in ipairs(fields) do
        local key=entry[1]
        if f.previous[key]~=f.edited[key] then changed[#changed+1]=key end
    end
    if #changed==0 then s:back() return end
    local ok
    if f.path and not next(f.edited) then
        -- Only the metadata override is reset, as in BookInfo:setCustomMetadata.
        ok=os.remove(f.path)
    else
        f.settings:saveSetting("doc_props",f.original)
        f.settings:saveSetting("custom_props",f.edited)
        ok=f.settings:flushCustomMetadata(file)
    end
    if not ok then
        s.owner:message(L("Не удалось сохранить сведения о книге."),3)
        return
    end
    local props=s.ui.bookinfo.extendProps(f.original,file)
    if s.owner.document and s.ui.document.file==file then
        s.ui.doc_settings:getCustomMetadataFile(true)
        for _,k in ipairs(changed) do s.ui.doc_props[k]=props[k] end
        s.ui.doc_props.display_title=props.display_title
    end
    f.book.author=props.authors or ""
    f.book.series=props.series
    f.book.lang=props.language
    announce(s,f.book,props,changed[1],f.current[changed[1]])
    s:back()
end
local function edit(s,f,field)
    local key,label,hint,multi=unpack(field)
    local value=f.edited[key] or f.original[key] or ""
    if key=="description" then value=util.htmlToPlainTextIfHtml(value) end
    s:input(label,tostring(value),function(text)
        if key=="series_index" then text=tonumber((text:gsub(",","."))) end
        f.edited[key]=(text~="" and text~=f.original[key]) and text or nil
        s:refresh()
    end,{hint=hint,multiline=multi,empty=true,validate=function(text)
        if key=="series_index" and text~="" and not tonumber((text:gsub(",","."))) then return L("Укажи число.") end
    end})
end
local function reset(s,f,key)
    if not f.edited[key] then return end
    s:confirm(L("Вернуть исходное значение?"),L("Изменение вступит в силу после сохранения."),L("Вернуть"),function()
        f.edited[key]=nil s:refresh()
    end)
end

return function(Layer)
local V=Layer.views
function Layer:editMetadata(b)
    return function() self:push("metadata",editor(self,b)) end
end
V.metadata=function(s,c,f)
    local y=s:sheet(c,f,L("Сведения о книге"),{right=function(x,cy)
        c:circle("more","more",x,cy,function() s.ui.bookinfo:show(f.book.file) end)
    end})
    local compact=c.h<770
    local gap=compact and 82 or 107
    for i=1,3 do
        local field=fields[i]
        local key=field[1]
        local value=f.edited[key] or f.original[key]
        c:text(field[2],28,y+16,c.w-80,19,"bold")
        c:rect(22,y+36,c.w-44,compact and 43 or 54,c.control,26)
        c:text(value or field[3],40,y+(compact and 57 or 63),c.w-80,18,nil,value and c.fg or c.low)
        c:hit(key,22,y,c.w-44,gap-3,function() edit(s,f,field) end,function() reset(s,f,key) end)
        y=y+gap
    end
    local function cover() s:push("bookcover",{book=f.book}) end
    local rows={
        {L("Теги"),function() edit(s,f,fields[4]) end,nil,f.edited.keywords or f.original.keywords,id="tags",
            hold=function() reset(s,f,"keywords") end},
        {L("Смена обложки"),cover,"book",id="bookcover"},
        {L("Другие поля"),s:go("metadataExtra",{editor=f}),"more",id="extra"},
    }
    for _,row in ipairs(rows) do row.h=compact and 48 or 62 end
    s:rows(c,f,rows,y+6,c.h-86)
    c:pill("save",L("Сохранить"),22,c.h-75,c.w-44,53,function() apply(s,f) end,{primary=true})
end
V.metadataExtra=function(s,c,f)
    local parent=f.editor
    local rows={}
    for i=5,#fields do
        local field=fields[i]
        local k=field[1]
        rows[#rows+1]={field[2],function() edit(s,parent,field) end,nil,parent.edited[k] or parent.original[k],
            id=k,hold=function() reset(s,parent,k) end}
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("Вернуть исходные сведения"),function()
        s:confirm(L("Сбросить изменения?"),L("Сохрани карточку, чтобы применить сброс."),L("Сбросить"),function()
            parent.edited={} s:back()
        end)
    end,"sync",id="reset",disabled=not next(parent.edited)}
    s:groupSheet(c,f,L("Другие поля"),rows)
end
V.bookcover=function(s,c,f)
    local b=f.book
    local y=s:sheet(c,f,L("Обложка"))
    local width=math.min(244,(c.h-y-244)/1.5)
    s.owner:catalog():cover(c,b,(c.w-width)/2,y,width)
    local function show() s:viewCover(b) end
    c:hit("full",c.w/2-width/2,y,width,width*1.5,show)
    local custom=DocSettings:findCustomCoverFile(b.file)
    local function change()
        -- The native chooser filters by image provider and asks before
        -- handing the selected file back to BookInfo.
        local chooser=require("ui/widget/pathchooser"):new{
            select_directory=false,
            file_filter=function(filename) return Registry:isImageFile(filename) end,
            onConfirm=function(path)
                if not path or path==custom or not Registry:isImageFile(path) then return end
                if not lfs.attributes(path,"size") then return end
                if not DocSettings:flushCustomCover(b.file,path) then
                    s.owner:message(L("Не удалось сохранить обложку."),3) return
                end
                if custom and util.getFileNameSuffix(custom):lower()~=util.getFileNameSuffix(path):lower() then
                    os.remove(custom)
                end
                if s.ui.document and s.ui.document.file==b.file then s.ui.doc_settings:getCustomCoverFile(true) end
                announce(s,b,s.ui.document and s.ui.document.file==b.file and s.ui.doc_props or nil,"cover")
            end,
        }
        M:show(chooser)
    end
    local rows={{L("На весь экран"),show,"eye",id="view"},{L("Выбрать изображение"),change,"folder",id="choose"}}
    if custom then
        rows[#rows+1]={L("Вернуть оригинал"),function()
            s:confirm(L("Вернуть обложку?"),L("Пользовательская обложка будет удалена."),L("Вернуть"),function()
                if os.remove(custom) then
                    if s.ui.document and s.ui.document.file==b.file then s.ui.doc_settings:getCustomCoverFile(true) end
                    announce(s,b,s.ui.document and s.ui.document.file==b.file and s.ui.doc_props or nil,"cover")
                else s.owner:message(L("Не удалось удалить обложку."),3) end
            end)
        end,"sync",id="reset"}
    end
    s:rows(c,f,rows,y+width*1.5+28)
end
end
