-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- A private read handle keeps the archive list separate from ArchiveViewer's
-- full window. Extraction stays with the official plugin and its confirmation.
local M=require("ui/uimanager")
local Registry=require("document/documentregistry")
local Render=require("ui/renderimage")
local util=require("util")
local function view(s,f,item)
    local reader=f.viewer
    local entry=reader.arc.entries[item.path]
    local bytes=entry and tonumber(entry.size)
    local picture=Registry:isImageFile(item.path)
    if not bytes or bytes<1 or bytes>(picture and 12 or 2)*1024*1024 then
        return s.owner:message(L("Быстрый просмотр недоступен. Удерживай строку для действий с файлом."),3)
    end
    local raw=reader:extractContent(item.path)
    if raw then
        if picture then
            local ok,bb=pcall(Render.renderImageData,Render,raw,#raw)
            if ok and bb then return s:viewImage(bb) end
        elseif not raw:find("%z") then
            M:show(require("ui/widget/textviewer"):new{
                file=item.path,title_multilines=true,text=raw,text_type="file_content"})
            return
        end
    end
    s.owner:message(L("Не удалось открыть этот файл. Удерживай строку для других действий."),3)
end
return function(Layer)
function Layer:openArchive(b)
    local arc=require("ffi/archiver").Reader:new()
    if not arc:open(b.file) then
        return self.owner:message(L("Не удалось открыть архив."),3)
    end
    local viewer=setmetatable({arc=arc,list_table={},extract_dir=util.splitFilePathName(b.file),
        booklist={},fm_updated=false},{__index=self.ui.archiveviewer})
    local ok=pcall(viewer.getListTable,viewer)
    if not ok then arc:close() return self.owner:message(L("Не удалось прочитать архив."),3) end
    self:push("archive",{book=b,viewer=viewer,path="",leave=function()
        arc:close()
        if viewer.fm_updated and not self.owner.dead then
            self.ui:onRefresh()
            self.owner:catalog():start()
        end
    end})
end
Layer.views.archive=function(s,c,f)
    local v=f.viewer
    local y=s:sheet(c,f,f.book.filename,{right=function(x,cy)
        c:circle("archiveMore","more",x,cy,function()
            s:push("rows",{title=L("Архив"),rows={
                {L("Извлечь все файлы"),function() s:back() v:extractAllDialog() end,"folder",id="extractAll"},
                {L("Открыть в KOReader"),function()
                    s:back() s:back() s.ui.archiveviewer:openFile(f.book.file)
                end,"book",id="stockArchive"},
            }})
        end)
    end})
    c:text(f.path=="" and L("Содержимое архива") or f.path,32,y+19,c.w-64,18,"bold")
    local rows={}
    if not f.items then f.items=v:getItemTable(f.path) v.booklist.item_table=f.items end
    for i,item in ipairs(f.items) do
        if item.is_file then
            rows[#rows+1]={item.text,function() view(s,f,item) end,"doc",item.mandatory,
                id="entry:"..item.path,hold=function() v:showFileDialog(item.path) end}
        else
            local up=i==1 and f.path~=""
            rows[#rows+1]={up and L("На уровень выше") or item.text,function()
                f.path=item.path f.page=1 f.items=nil s:refresh()
            end,up and "up" or "folder",item.mandatory,id=up and "parent" or "dir:"..item.path}
        end
    end
    if #rows==0 then c:empty("folder",L("Архив пуст"),L("Нет доступных файлов.")) return end
    s:rows(c,f,rows,y+53,c.h-53)
    c:center(L("Удерживай файл, чтобы извлечь его."),c.w/2,c.h-28,c.w-76,17,nil,c.low)
end
end
