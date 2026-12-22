-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Keep the original file manager in charge of moving sidecars and notifying
-- history and collections. A per-operation clipboard survives async overwrite
-- prompts without touching a pending clipboard in the underlying file manager.
local ffi=require("ffi/util")
local lfs=require("libs/libkoreader-lfs")
local BookList=require("ui/widget/booklist")
local function valid(name)
    if name:sub(1,1)=="." or name:sub(-1)=="." or name:find('[%c/\\:*?"<>|]') then
        return L("Проверь имя. Нельзя использовать путь и служебные символы.")
    end
    if #name>255 then return L("Имя слишком длинное.") end
end
local function safeFile(s,b)
    if not s.owner:catalog():allowed(b.file) or lfs.symlinkattributes(b.file,"mode")~="file" then
        s.owner:message(L("Файл больше недоступен. Обнови библиотеку."),3)
        return false
    end
    return true
end

return function(Layer)
local function operation(s,b,path,destination)
    local ui=s.ui
    local proxy=setmetatable({},{__index=ui})
    function proxy:onRefresh()
        ui:onRefresh()
        BookList.resetBookInfoCache(b.file)
        BookList.resetBookInfoCache(destination)
        if s.owner.dead then return end
        local data=s.owner:catalog()
        data:start()
        if not s.closed then
            local root=s.stack[1]
            if root.name=="files" then s:root("files",{path=path})
            else s:root("library") end
        end
    end
    return proxy
end
function Layer:renameBook(b)
    if not safeFile(self,b) then return end
    local dir=ffi.dirname(b.file)
    self:input(L("Переименовать файл"),b.filename,function(name)
        if b.filename==name or not safeFile(self,b) then return end
        local target=ffi.joinPath(dir,name)
        local fm=operation(self,b,dir,target)
        fm:renameFile(b.file,name,true)
    end,{validate=function(name)
        if lfs.symlinkattributes(ffi.joinPath(dir,name),"mode")=="link" then return L("Это имя уже занято.") end
        return valid(name)
    end,ok=L("Переименовать")})
end
function Layer:placeBook(f)
    local b,dir=f.book,ffi.realpath(f.path)
    if not safeFile(self,b) then return end
    if not self.owner:catalog():allowed(dir) or lfs.attributes(dir,"mode")~="directory" then
        self.owner:message(L("Не удалось открыть папку."),3) return
    end
    local target=ffi.joinPath(dir,b.filename)
    if target==ffi.realpath(b.file) then
        self.owner:message(L("Книга уже в этой папке."),2) return
    end
    if lfs.symlinkattributes(target,"mode")=="link" then
        self.owner:message(L("Это имя уже занято."),2) return
    end
    local fm=operation(self,b,dir,target)
    if f.mode=="move" then fm:cutFile(b.file) else fm:copyFile(b.file) end
    fm:pasteFileFromClipboard(dir)
end
function Layer:newFolder(f)
    if not self.owner:catalog():allowed(f.path) then return self.owner:message(L("Папка недоступна."),3) end
    self:input(L("Новая папка"),"",function(name)
        local path=ffi.joinPath(f.path,name)
        if not self.owner:catalog():allowed(f.path) or not lfs.mkdir(path) then
            self.owner:message(L("Не удалось создать папку."),3) return
        end
        if not self.owner.document then self.ui:onRefresh() end
        if f.name=="folderPicker" then self:changePath(f,path)
        else self:root("files",{path=path}) end
    end,{hint=L("Название папки"),ok=L("Создать"),validate=function(name)
        local reason=valid(name)
        if reason then return reason end
        if lfs.symlinkattributes(ffi.joinPath(f.path,name)) then return L("Такое имя уже есть в этой папке.") end
    end})
end
end
