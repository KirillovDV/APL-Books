-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- The gestures plugin, profiles and keyboard can call these events directly,
-- without going through the reader's menu. Keep each original callback on
-- its own ReaderUI to support folder pickers and other non-display requests.
local Layer=require("books/layer")
return function(p,intercept,show)
    local ui=p.ui
    local advanced={}
    p.details_commands=advanced
    local function tool(method,...)
        p:present(method,...)
        return true
    end
    advanced.cloud_storage=intercept(ui.menu,"onShowCloudStorage",function()
        return tool(Layer.cloudSettings,false)
    end)
    advanced.cloudstorage=intercept(ui.cloudstorage,"onShowCloudStorageList",function(choose)
        if choose then return advanced.cloudstorage(choose) end
        return tool(Layer.cloudSettings,true)
    end)
    advanced.vocabbuilder=intercept(ui.vocabbuilder,"onShowVocabBuilder",function()
        return tool(Layer.words)
    end)
    intercept(ui.wikipedia,"onShowWikipediaLookup",function()
        return tool(Layer.wikiLookup)
    end)
    intercept(ui.bookinfo,"onShowBookCover",function(file,force_orig)
        return tool(Layer.viewCover,{file=file or ui.document.file},force_orig)
    end)

    intercept(ui.bookinfo,"onShowBookDescription",function(text,file)
        if not text then
            local props=file and ui.bookinfo:getDocProps(file) or ui.doc_props
            text=props and props.description
        end
        if not text or text=="" then p:message(L("У книги нет описания."),2) return true end
        return tool(Layer.detail,L("Описание книги"),require("util").htmlToPlainTextIfHtml(text))
    end)

    local timer=ui.readtimer
    if timer and timer.remainingTime and timer.setAlarm and timer.settings then
        intercept(timer,"onShowTimer",function() return tool(Layer.timePicker,false) end)
        intercept(timer,"onShowAlarm",function() return tool(Layer.timePicker,true) end)
    end
    local stats=ui.statistics
    if not stats then return end
    advanced.bookStats=intercept(stats,"onShowBookStats",function()
        if stats:isEnabled() then return show("statbook") end
        return show("statistics")
    end)
    intercept(stats,"onShowCalendarView",function()
        stats:insertDB()
        return show("fullCalendar")
    end)
    intercept(stats,"onShowCalendarDayView",function()
        stats:insertDB()
        return show("timeline")
    end)
    advanced.progress=intercept(stats,"onShowReaderProgress",function(widget)
        -- A screensaver can request a widget without opening a window.
        if widget then return advanced.progress(widget) end
        stats:insertDB()
        return show("statistics")
    end)
end
