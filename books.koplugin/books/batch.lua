-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Group operations retain KOReader's metadata archive, history and collection
-- handling. Cancel never changes the global selection or archive preference.
local ffi=require("ffi/util")
local lfs=require("libs/libkoreader-lfs")
local M=require("ui/uimanager")
local _=require("gettext")
local util=require("util")
local DS=require("docsettings")

local function archiveFolder()
    local dir=G_reader_settings:readSetting("document_metadata_arc_folder")
    return dir and lfs.attributes(dir,"mode")=="directory" and dir
end
local function ready(data,path)
    local a=lfs.symlinkattributes(path)
    return a and a.mode=="file" and data:allowed(path) and a
end
local function selected(s,selection)
    local data=s.owner:catalog()
    local entries={}
    for path,yes in pairs(selection) do
        if yes then
            local a=ready(data,path)
            if not a then
                s.owner:message(L("Один из файлов недоступен. Проверь выбор."),3)
                return
            end
            entries[#entries+1]={path=path,name=ffi.basename(path),stat=a}
        end
    end
    if #entries==0 then return end
    table.sort(entries,function(a,b) return a.path<b.path end)
    return entries
end

local function remove(s,f)
    local ui=s.ui
    local data=s.owner:catalog()
    local chosen={}
    for _,e in ipairs(f.entries) do
        local a=ready(data,e.path)
        local b=e.stat
        if not a or a.dev~=b.dev or a.ino~=b.ino or a.size~=b.size or a.modification~=b.modification then
            s:back()
            s.owner:message(L("Список файлов изменился. Ничего не удалено."),3)
            return
        end
        chosen[e.path]=true
    end
    if f.folder~=archiveFolder() then
        s:back()
        s.owner:message(L("Изменилась папка архива. Проверь настройки."),3)
        return
    end
    if f.folder then
        if f.archive then G_reader_settings:saveSetting("document_metadata_arc_on_deletion",true)
        else G_reader_settings:delSetting("document_metadata_arc_on_deletion") end
    end
    local proxy=setmetatable({selected_files=chosen},{__index=ui})
    -- The underlying file manager is not in multi-select mode.
    function proxy:onToggleSelectMode() return true end
    function proxy:onRefresh() return true end
    proxy:deleteSelectedFiles()
    ui:onRefresh()
    data:start()
    if next(chosen) then s:root("library") s:push("multiselect",{selected=chosen})
    else s:root("library") end
end

return function(Layer)
local V=Layer.views
function Layer:batchMenu(selection)
    local entries=selected(self,selection)
    if entries then self:push("batch",{entries=entries,selected=selection}) end
end
V.batch=function(s,c,f)
    local function original()
        if not selected(s,f.selected) then return end
        s:close()
        if not s.ui.selected_files then s.ui:onToggleSelectMode() end
        s.ui.selected_files=f.selected
        s.ui:onShowPlusMenu()
    end
    local y=s:sheet(c,f,L("Выбрано файлов · ")..#f.entries)
    local rows={}
    for i,e in ipairs(f.entries) do
        rows[i]={e.name,function() s.owner:message(e.path) end,"doc",id="selected:"..i,
            sub=ffi.dirname(e.path),arrow=false}
    end
    s:rows(c,f,rows,y,c.h-200)
    c:pill("nativeBatch",L("Все действия KOReader"),24,c.h-169,c.w-48,59,original,{icon="more",primary=true})
    c:pill("deleteSelected",L("Удалить с устройства"),24,c.h-93,c.w-48,59,function()
        local folder=archiveFolder()
        s:push("deleteFiles",{entries=f.entries,folder=folder,
            archive=folder and G_reader_settings:isTrue("document_metadata_arc_on_deletion")})
    end,{icon="trash"})
end
V.deleteFiles=function(s,c,f)
    s:shade(c,.6)
    local x,y=(c.w-512)/2,(c.h-370)/2
    c:rect(x,y,512,370,c.sheet,34)
    c:center(L("Удалить выбранные файлы?"),c.w/2,y+47,458,23,"bold")
    c:center(L("Выбрано файлов · ")..#f.entries,c.w/2,y+91,460,19)
    c:rect(x+22,y+124,468,64,c.block,23)
    c:text(L("Сохранить заметки в архиве"),x+39,y+156,357,18,nil,f.folder and c.fg or c.disabled)
    c:switch(x+415,y+156,not not f.archive,not f.folder)
    c:hit("archiveSelected",x+22,y+124,468,64,function()
        if f.folder then f.archive=not f.archive s:refresh()
        else s.owner:message(L("Сначала укажи папку в настройках архива метаданных."),3) end
    end)
    local help=f.archive and L("Файлы удалятся навсегда. KOReader сохранит доступные метаданные прочитанных книг.")
        or L("Книги, их заметки и сохранённые позиции будут удалены без возможности отмены.")
    c:paragraph(help,x+33,y+237,446,18,nil,c.low,"center",3)
    c:pill("cancel",L("Отмена"),x+22,y+292,226,54,function() s:back() end)
    c:pill("confirm",L("Удалить"),x+262,y+292,228,54,function() remove(s,f) end,{primary=true})
end

-- ReaderUI owns the match between a new file and its archived settings.
-- Adapt only its specific restore prompt, retaining both original callbacks.
-- A tap outside or the Back button must not discard the archive.
function Layer.offerRestore(p,file)
    if p.dead or p.document or not p:get("style",true) then return end
    local prompt=M:getTopmostVisibleWidget()
    if not prompt or prompt.ok_text~=_("Restore") or prompt.cancel_text~=_("Discard")
        or not prompt.ok_callback or not prompt.cancel_callback then return end
    local id=require("apps/reader/readerui").md5_checksum
    local path=id and DS.getSettingsArcFile(id,true)
    if not path or id~=util.partialMD5(file) then return end
    local settings=DS.openSettingsFile(path)
    local meta=settings:readSetting("metadata_arc")
    if not meta then return end
    local props=meta.custom_props or {}
    local doc=settings:readSetting("doc_props",{})
    local annotations=settings:readSetting("annotations",{})
    local details={
        title=props.title or doc.title or ffi.basename(file),author=props.authors or doc.authors,
        datetime=meta.datetime,marks=#annotations,last_page=settings:readSetting("last_page"),
        progress=settings:readSetting("percent_finished"),
    }
    local function resume(action)
        if not p:catalog():allowed(file) or not DS.getSettingsArcFile(id,true)
            or lfs.attributes(file,"mode")~="file" or id~=util.partialMD5(file)
            or DS.getSettingsArcFile(id,true)~=path then
            p:message(L("Книга или архив изменились. Открой книгу ещё раз."),3)
            return
        end
        if p.layer then p.layer:close() end
        action()
    end
    details.restore=function() resume(prompt.ok_callback) end
    details.discard=function() resume(prompt.cancel_callback) end
    M:close(prompt)
    p:open("restoreBook",details)
end
V.restoreBook=function(s,c,f)
    local y=s:sheet(c,f,L("Восстановление"),{y=c.h-605,cross=true})
    c:center(f.title,c.w/2,y+21,c.w-72,27,"display")
    c:center(f.author or "",c.w/2,y+57,c.w-70,18,nil,c.low)
    local last=f.last_page and tostring(f.last_page) or f.progress and math.floor(f.progress*100+.5).." %" or "—"
    s:rows(c,f,{
        {L("Запись"),nil,"clock",f.datetime or "—"},
        {L("Закладки и пометки"),nil,"mark",tostring(f.marks)},
        {f.last_page and L("Страница") or L("Прочитано"),nil,"book",last},
    },y+94,c.h-201)
    c:center(L("Вернуть заметки, оформление и место чтения?"),c.w/2,c.h-181,c.w-63,18,nil,c.low)
    c:pill("restore",L("Восстановить"),28,c.h-141,c.w-56,54,f.restore,{primary=true})
    c:pill("discard",L("Начать заново"),28,c.h-73,c.w-56,54,function()
        s:confirm(L("Удалить запись из архива?"),L("Прогресс и заметки будут потеряны."),L("Удалить"),f.discard)
    end)
end
end
