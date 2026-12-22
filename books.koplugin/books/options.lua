-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Present the very tables used by ReaderConfig. Values and event arguments
-- can differ (notably page_scroll, trim_page, rotation and zoom).
local Dialog=require("ui/widget/configdialog")
local labels={
    ["appbar.rotation"]={L("Ориентация"),"rotation"},
    ["appbar.crop"]={L("Поля и обрезка"),"crop"},
    ["appbar.pagefit"]={L("Масштаб"),"search"},
    ["appbar.pageview"]={L("Страница"),"paper"},
    ["appbar.textsize"]={L("Текст и интервалы"),"aa"},
    ["appbar.contrast"]={L("Контрастность"),"contrast"},
    ["appbar.settings"]={L("Отображение"),"gear"},
}
local readable={font_fine_tune=L("Точный размер шрифта"),rotation_mode=L("Поворот экрана"),font_size=L("Размер шрифта"),
    zoom_mode_genus=L("Вписать"),zoom_direction=L("Направление"),zoom_mode_type=L("Область страницы"),
    doc_language=L("Язык документа"),text_wrap=L("Перекомпоновка"),nightmode_document=L("Ночная инверсия документа")}
local function available(option,config,document)
    return (not option.show_func or option.show_func(config,document))
       and (not option.enabled_func or option.enabled_func(config,document))
end
local function title(o,ui)
    return readable[o.name] or o.name_text_func and o.name_text_func(ui.config.configurable,ui.document)
        or o.name_text or o.alt_name_text or o.name
end
local function current(o,ui)
    if o.current_func then
        local value=o.current_func()
        if value~=nil then return value end
    end
    return ui.config.configurable[o.name]
end
local function format(v)
    if v==nil then return "" end
    if type(v)=="table" then return table.concat(v," · ") end
    if type(v)=="boolean" then return v and L("Вкл.") or L("Выкл.") end
    return tostring(v)
end
local function label(o,i,val)
    local names=o.labels or o.toggle or o.item_text
    local str=type(names)=="table" and names[i]
    if str==nil and o.show_true_value_func then
        local ok,value=pcall(o.show_true_value_func,val)
        if ok then str=value end
    end
    return format(str or val)
end
local function equal(a,b)
    if type(a)~="table" or type(b)~="table" then return a==b end
    if #a~=#b then return false end
    for i=1,#a do if a[i]~=b[i] then return false end end
    return true
end
local function selected(o,ui)
    local v=current(o,ui)
    for i,choice in ipairs(o.values or {}) do
        if equal(v,choice) then return label(o,i,choice) end
    end
    return format(v)
end
local function panelTitle(s,i)
    return unpack(labels[s.ui.config.options[i].icon] or {L("Раздел ")..i,"gear"})
end
local function apply(s,o,i)
    local ui=s.ui
    if not available(o,ui.config.configurable,ui.document) then return end
    local arg
    if o.args then arg=o.args[i] end
    local change=o.values and o.values[i]~=nil
    local crop=o.event=="PageCrop" and arg~="auto" and arg~="none"
    if crop then
        s.owner:startBookCrop()
        s:close()
    elseif o.name~="font_fine_tune" then s:back() end
    -- Same event pair as ConfigDialog:onConfigChoose, without its repaint
    -- scheduling: Books owns this window and its e-ink update region.
    local bridge={ui=ui}
    if change then Dialog.onConfigChoice(bridge,o.name,o.values[i]) end
    if o.event then Dialog.onConfigEvent(bridge,o.event,arg) end
    if not s.closed then s:refresh("ui") end
end

return function(Layer)
local V=Layer.views
function Layer:optionByName(key)
    for i,panel in ipairs(self.ui.config.options) do
        for _,opt in ipairs(panel.options) do
            if opt.name==key then return opt,i end
        end
    end
end
function Layer:docOption(o,i)
    if type(o)=="string" then o,i=self:optionByName(o) end
    if not o then return end
    local conf,doc=self.ui.config.configurable,self.ui.document
    local can_use=available(o,conf,doc)
    local function help()
        local msg=o.help_text or ""
        if o.help_text_func then msg=msg.."\n"..o.help_text_func(conf,doc) end
        if msg~="" then self.owner:message(msg)
        elseif o.name_text_hold_callback then o.name_text_hold_callback(conf,o,self.ui.config.options.prefix)
        else self.owner:message(title(o,self.ui).." · "..selected(o,self.ui)) end
    end
    return {title(o,self.ui),self:go("option",{opt=o,panel=i}),nil,can_use and selected(o,self.ui) or L("Недоступно"),
        disabled=not can_use,hold=help,id="option:"..o.name}
end
V.options=function(s,c,f)
    local ui=s.ui
    local title_text=ui.paging and L("Настройки документа") or L("Параметры чтения")
    local y=s:sheet(c,f,title_text,{right=function(x,cy)
        c:circle("allMenus","more",x,cy,s:go("allMenus"))
    end})
    local rows={}
    for i,panel in ipairs(ui.config.options) do
        local name,icon=panelTitle(s,i)
        rows[#rows+1]={name,s:go("optionGroup",{panel=i}),icon,#panel.options,id="group:"..i}
    end
    rows[#rows].sep=true
    if ui.rolling then
        rows[#rows+1]=s:commandRow("style_tweaks",L("Стили CSS"),"brush")
        rows[#rows+1]=s:commandRow("change_font",L("Шрифты KOReader"),"aa")
    end
    rows[#rows+1]={L("Инструменты чтения"),s:go("readerTools"),"tools",id="tools"}
    s:rows(c,f,rows,y)
end
V.optionGroup=function(s,c,f)
    local index=f.panel
    local panel=s.ui.config.options[index]
    local rows={}
    for _,o in ipairs(panel.options) do rows[#rows+1]=s:docOption(o,index) end
    rows[#rows].sep=true
    s:groupSheet(c,f,panelTitle(s,index),rows)
end
V.option=function(s,c,f)
    local o=f.opt
    local rows={}
    local v=current(o,s.ui)
    local values=o.values and #o.values>0 and o.values or o.args or {}
    for i,value in ipairs(values) do
        local choice=label(o,i,value)
        rows[#rows+1]={choice,function() apply(s,o,i) end,radio=true,check=equal(v,value),id="choice:"..i,
            hold=o.values and function()
                s:confirm(L("Сохранить по умолчанию?"),choice,L("Сохранить"),function()
                    G_reader_settings:saveSetting(s.ui.config.options.prefix.."_"..o.name,value)
                end)
            end}
    end
    if #rows>0 then rows[#rows].sep=true end
    if o.more_options and o.more_options_param then
        rows[#rows+1]={L("Точное значение"),function() s:precise(o,title(o,s.ui)) end,"tools",id="precise"}
    end
    s:groupSheet(c,f,title(o,s.ui),rows)
end
end
