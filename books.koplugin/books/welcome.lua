-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
return function(Layer)
Layer.views.welcome=function(s,c,f)
    local p=s.owner
    local compact=c.h<740
    local y=compact and 34 or 86
    c:rect(0,0,c.w,c.h,c.bg)
    c:status()
    c:icon("book",c.w/2,y+40,64)
    c:center("APL-Books",c.w/2,y+113,c.w-54,41,"display")
    c:paragraph(L("В книге смахни вниз для Пункта управления. Смахни вверх от нижнего края, чтобы вернуться домой."),62,y+182,c.w-124,19,nil,c.low,"center",3)
    local data=p:catalog()
    local function choose()
        s:push("folderPicker",{title=L("Папка библиотеки"),path=data.root,choose=function(path)
            p:save("folder",path)
            data:close()
            p.data=nil
            p:catalog()
        end})
    end
    local function finish()
        p:save("introduced",true)
        s:root("home")
    end
    f.prevent_back=finish
    s:rows(c,f,{
        {L("Папка библиотеки"),choose,"folder",id="libraryFolder",sub=data.root},
        {L("Тёмная тема"),function() p:toggleNight() end,"moon",check=c.night,id="dark"},
        {L("Высокий контраст"),function() p:save("contrast",not p:get("contrast",false)) s:refresh() end,"contrast",check=p:get("contrast",false),id="contrast"},
    },y+247,c.h-100,41)
    c:pill("start",L("Открыть библиотеку"),41,c.h-90,c.w-82,58,finish,{primary=true})
end
end
