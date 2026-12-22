return function(t)
    local M=require("ui/uimanager")
    local lfs=require("libs/libkoreader-lfs")
    local function hit(id)
        for _,h in ipairs(t.layer().hits) do if h.id==id then return h end end
    end
    t.wait(3.05)
    local s=t.expect("home")
    local data=s.owner:catalog()
    local dir=data.root.."/Загрузки/Тестовые книги"
    assert(lfs.mkdir(dir))
    for i=1,110 do
        local file=io.open(dir.."/Рассказ "..i..".txt","w")
        file:write("Рассказ "..i.."\n\nДля проверки обхода и поиска")
        file:close()
    end
    local target=dir.."/Другой роман.epub"
    local src=assert(io.open(data.root.."/07 Война и мир.epub","rb"))
    local dest=assert(io.open(target,"wb"))
    dest:write(src:read("*all"))
    src:close() dest:close()
    data:start()
    t.ok(data.busy,"large walk yields to UI")
    t.wait(.45)
    t.ok(not data.busy and #data.books==121,"nested paths scanned")
    t.ok(not data.byPath[target].known,"off-screen EPUB has not been opened")
    t.press("tab:search")
    t.press("search")
    for _,v in ipairs(M._window_stack) do
        if v.widget.title=="Поиск в библиотеке" then
            v.widget:setInputText("ТОЛСТОЙ")
            v.widget.enter_callback()
        end
    end
    t.wait(.45)
    t.ok(data.index and data.index.cursor<#data.books,"bounded work per batch")
    t.press("tab:more")
    local before=data.index.cursor
    t.wait(.75)
    t.ok(before==data.index.cursor,"background indexing stops when leaving search")
    t.press("tab:search")
    s:f().query="ТОЛСТОЙ" s:refresh()
    for n=1,130 do t.wait(.12) if data.index.done then break end end
    t.ok(data.index.done and data.index.count==#data.books,"metadata search completes")
    t.ok(data.byPath[target].author:find("Толстой"),"metadata for previously unseen author")
    local count=0
    for _,h in ipairs(s.hits) do if h.id=="Война и мир" then count=count+1 end end
    t.ok(count==2,"matches both EPUB files independently of filename")
    t.shot("searchAuthor")
    t.press("clear")
    t.ok(not hit("Война и мир"),"clear query")
    t.press("tab:library") t.press("sort") t.press("sort:author")
    t.ok(s:f().pages>10,"large library paginates")
    t.press("nextPage")
    t.ok(s:f().page==2,"next shelf")
    t.press("layout")
    t.ok(s.owner:get("list"),"list layout")
    t.shot("list")
    t.press("add") t.press("Выбрать папку библиотеки")
    t.expect("folderPicker") t.press("Загрузки") t.press("Тестовые книги")
    t.shot("folders")
    t.press("useFolder") t.wait(.45)
    t.ok(s.owner:catalog().root==dir and #s.owner:catalog().books==111,"folder choice changes library")
    local empty=dir.."/Пустая"
    assert(lfs.mkdir(empty))
    t.press("back") t.press("add") t.press("Выбрать папку библиотеки") t.press("Пустая") t.press("useFolder")
    t.press("back") t.press("tab:home") t.expect("home")
    t.ok(#s.owner:catalog().books==0,"empty library")
    t.shot("empty")
    t.press("chooseFolder") t.press("На уровень выше") t.press("useFolder")
    t.wait(.4)
    t.ok(#s.owner:catalog().books==111,"empty library can recover")
end
