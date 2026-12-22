-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Local help reflects the Books controls. No update or network check is
-- performed by opening either the version page or the update settings.
local Device=require("device")
local Version=require("version")
local Updater=require("core/updater")
local function about(s)
    local a=s.ui.assistant
    local ok,parser=pcall(require,"dialogs/mdparser")
    local engine=ok and type(parser)=="table" and parser._is_hoedown and "libhoedown" or "Pure MD"
    s:detail(L("О расширении"),table.concat({
        a.meta.fullname.." "..a.meta.version,
        "KOReader "..Version:getShortVersion(),
        L("Устройство · ")..tostring(Device.model or "—"),
        L("Платформа · ")..jit.os.." / "..jit.arch,
        L("Среда · ")..jit.version,
        "Markdown · "..engine,
    },"\n\n"))
end
local topics={
    {L("Начать или сменить чат"),"chats",
    L("На главной нажми AI, чтобы продолжить общий диалог. Удерживай AI, чтобы увидеть историю. Карандаш создаёт новый чат. Кнопка с двумя облачками открывает список диалогов.\n\nЧерез «+» можно назвать или сбросить чат. Сброс удаляет его переписку и контекст. Записи в блокноте сохранятся.")},
    {L("Что увидит модель"),"book",
    L("Общий чат открывается без книги. В меню «+» выбери «Контекст и поиск», чтобы прикрепить название и автора. Нажми крестик на карточке, чтобы убрать их из следующих вопросов.\n\nВ книге доступны цитата, сведения о книге и позиция чтения. В настройках можно включить соседние страницы. Главу или прочитанный текст можно добавить к следующему вопросу. Веб-поиск подключает отдельную службу.")},
    {L("Выделение и команды"),"sparkles",
    L("Удерживай слово, проведи по строке и нажми кнопку со звёздами. Чтобы открыть меню одного слова, удерживай его дольше трёх секунд.\n\nНажатие на цитату вернёт тебя к странице. Удержание откроет весь фрагмент. Удерживай команду, чтобы узнать подробности или закрепить её в меню выделения.")},
    {L("Ответы и заметки"),"edit",
    L("Нажми ответ для чтения целиком и поиска. Удерживай сообщение для копирования, записи в блокнот или повторной генерации. Можно сделать заметку у активного выделения.\n\nАвтозапись в блокнот Assistant действует независимо от настроек истории. По умолчанию «Книги» хранят историю в памяти. Запись последних 20 чатов в незашифрованный файл включается в истории.")},
    {L("Модель и подключение"),"globe",
    L("Нажми название модели над перепиской, чтобы выбрать профиль и модель. Удерживай название для перехода к настройкам.\n\nСписок моделей запрашивается у провайдера. Название можно ввести вручную. Если нет соединения, закрой чат, смахни вниз и проверь, что под Wi-Fi указано имя сети.")},
}
return function(A)
local V=A.Layer.views
A.about=about
V.aiHelp=function(s,c,f)
    local rows={}
    for i,t in ipairs(topics) do
        rows[i]={t[1],function() s:detail(t[1],t[3]) end,t[2],id="topic:"..i}
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("О расширении"),function() about(s) end,"info",s.ui.assistant.meta.version,id="about"}
    -- Use Assistant's original, explicit destructive confirmation.
    rows[#rows+1]={L("Сброс настроек Assistant"),function() A.config(s,7) end,"gear",id="settings",
        sub=L("Другие настройки")}
    s:groupSheet(c,f,L("Помощь по Assistant"),rows)
end
V.aiUpdate=function(s,c,f)
    local a=s.ui.assistant
    local latest=Updater.getSavedLatestVersion(a)
    local current="v"..tostring(a.meta.version):gsub("^v","")
    local base=a.config:getFeature("ota_github_url","https://codeload.github.com/omer-faruq/assistant.koplugin")
    local repo=Updater.extractRepoFromUrl(base) or "omer-faruq/assistant.koplugin"
    f.version=f.version or Updater.getDefaultOtaInput(a)
    local function enter()
        s:input(L("Версия Assistant"),f.version,function(input)
            f.version=input~="" and input or "main"
            s:refresh()
        end,{hint=L("Тег, ветка или автор/проект@ветка"),empty=true,validate=function(input)
            if input~="" and not Updater.parseOtaInput(input,repo) then return L("Проверь название ветки, тега или проекта.") end
        end})
    end
    local function install()
        s:confirm(L("Обновить Assistant?"),f.version,L("Обновить"),function()
            A.online(s,function()
                s:close()
                Updater.otaUpgrade(a,f.version)
            end)
        end)
    end
    local y=s:sheet(c,f,L("Обновление Assistant"))
    local rows={
        {L("Установлено"),function() about(s) end,"info",current,id="about"},
        {L("Последняя известная версия"),nil,"clock",latest or L("Нет данных"),id="latest",arrow=false,sep=true},
        {L("Источник"),function() s:detail(L("Источник обновления"),repo) end,"globe",sub=repo,id="source"},
        {L("Версия для установки"),enter,"edit",f.version,id="version"},
    }
    s:rows(c,f,rows,y,c.h-172)
    c:paragraph(L("Интерфейс «Книг» рассчитан на Assistant 1.22. В другой версии часть команд может выглядеть иначе."),
        35,c.h-127,c.w-70,17,nil,c.low,"center",3)
    c:pill("update",L("Обновить"),26,c.h-76,c.w-52,55,install,{primary=true})
end
end
