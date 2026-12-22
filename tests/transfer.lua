-- The real OPDS download code streams a local EPUB through an offline
-- replacement for socket.http.request. All paths are in the test tmpfs.
return function(t)
    local M=require("ui/uimanager")
    local lfs=require("libs/libkoreader-lfs")
    local NET=require("ui/network/manager")
    local http=require("socket.http")
    t.wait(3.1)
    local s=t.expect("home")
    local p=s.ui.opds
    p:loadSettings()
    local function read(path)
        local f=assert(io.open(path,"rb"))
        local content=f:read("*a") f:close()
        return content
    end
    local dir="/tmp/Books/"
    local dest=dir.."Книга из каталога.epub"
    local original=read(dir.."01 Белые ночи.epub")
    local first={file=dest,info="Повесть о четырёх встречах мечтателя и Настеньки в Петербурге.",
        catalog="Домашняя библиотека",url="https://example.invalid/book.epub"}
    local another={file=dir.."Ещё одна книга.epub",catalog="Другой каталог",info="Роман",url="https://example.invalid/another.epub"}
    table.insert(p.downloads,first) table.insert(p.downloads,another)
    p.settings:saveSetting("downloads",p.downloads)
    p.updated=true p:onFlushSettings()
    local function saved()
        return require("luasettings"):open(p.settings_file):readSetting("downloads")
    end
    local requests,response=0,500
    function NET:isConnected() return true end
    http.request=function(req)
        requests=requests+1
        t.ok(req.url==first.url,"original OPDS request URL")
        req.sink(response==200 and original or "server error")
        req.sink(nil)
        return 1,response,{},response==200 and "OK" or "HTTP 500"
    end
    t.press("tab:library") t.press("add") t.press("opds") t.press("transfers")
    t.expect("transfers") t.shot("queuedBooks")
    t.press("download:2") t.press("removeDownload") t.press("cancel")
    t.ok(#saved()==2,"cancel keeps both items")
    t.press("removeDownload") t.press("confirm")
    t.ok(#saved()==1 and saved()[1].file==dest,"remove only chosen queue entry")
    t.press("download:1") t.expect("transfer") t.shot("transfer")
    t.press("originalDownload") t.wait(.3)
    local viewer=t.top()
    t.ok(viewer.text_type=="book_info" and viewer.buttons_table,"native queue actions still available")
    viewer:onClose() t.wait(.25) p.opds_browser.close_callback() t.wait(.32)
    t.expect("transfer")
    local fd=assert(io.open(dest,"wb")) fd:write("existing file") fd:close()
    t.press("download") t.expect("confirm") t.shot("replaceDownload") t.press("cancel")
    t.ok(read(dest)=="existing file" and requests==0,"decline overwrite before any request")
    t.press("download") t.press("confirm") t.wait(.36)
    t.ok(read(dest)=="existing file" and requests==1 and #saved()==1,"failed response preserves original and queue")
    t.shot("retryDownload")
    M:close(t.top()) t.wait(.2)
    t.expect("transfer")
    response=200
    t.press("download") t.press("confirm") t.wait(.43)
    t.expect("downloaded") t.shot("completed")
    t.ok(requests==2 and read(dest)==original and #saved()==0,"retry receives byte-identical EPUB through OPDS")
    for n in lfs.dir(dir) do assert(not n:match("^%.books%-download%-")) end
    t.ok(s.owner:catalog().byPath[dest],"downloaded book was indexed")
    t.press("readDownload") t.wait(1.12)
    t.ok(t.reader() and t.reader().document.file==dest and t.reader().document:getPageCount()>1,"read freshly downloaded EPUB")
end
