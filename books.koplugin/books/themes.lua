-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
local Screen=require("device").screen
local Font=require("ui/font")
local TextBox=require("ui/widget/textboxwidget")
local util=require("util")
local floor,min,max=math.floor,math.min,math.max
local styles={
    {title=L("Оригинал"),fonts={"Times New Roman","FreeSerif","Noto Serif"},margin=48,line=112},
    {title=L("Тихая"),fonts={"Georgia","Noto Serif","FreeSerif"},margin=56,line=125},
    {title=L("Бумага"),fonts={"Palatino","Bookerly","FreeSerif","Noto Serif"},margin=50,line=121},
    {title=L("Жирный"),fonts={"Helvetica Neue","Noto Sans","FreeSans"},margin=44,line=117,weight=3},
    {title=L("Спокойная"),fonts={"Georgia","Noto Serif","FreeSerif"},margin=58,line=134},
    {title=L("Фокус"),fonts={"Arial","FreeSans","Noto Sans"},margin=65,line=125,tracking=1},
}
-- CRE specifies line spacing relative to font metrics; CSS line height in
-- the mockup is relative to em. These values account for FreeSerif's ascent.
local bgColors={{255,225,221,255,204,227},{0,0,51,0,68,16}}
local alignments={L("Как в книге"),L("По ширине"),L("По левому краю"),L("По центру"),L("По правому краю")}
local alignCSS={"","justify","left","center","right"}
local function toUnits(v)
    return floor(v*min(Screen:getWidth(),Screen:getHeight())/636*1000/Screen:scaleBySize(1000)+.5)
end

local function styleId(ui)
    local id=ui.doc_settings:readSetting("books_theme",1)
    return styles[id] and id or 1
end
local function engine(ui) return ui.document:engineInit() end
local function family(ui,id)
    local available=engine(ui).getFontFaces()
    for _,face in ipairs(styles[id].fonts) do
        if util.arrayContains(available,face) then return face end
    end
    return ui.font.font_face
end
local function preset(ui,id)
    local st=styles[id]
    local margin=toUnits(st.margin)
    return {face=family(ui,id),margins={margin,margin},leading=st.line,weight=st.weight or 0,
        words={100,75},tracking=st.tracking or 0,align=1,hyph=1,id=id}
end
local function snapshot(ui)
    local cfg=ui.config.configurable
    local custom=ui.doc_settings:readSetting("books_text",{})
    return {face=ui.font.font_face,margins={unpack(cfg.h_page_margins)},leading=cfg.line_spacing,
        weight=cfg.font_base_weight,words={unpack(cfg.word_spacing)},tracking=custom.tracking or 0,
        align=custom.align or 1,hyph=custom.hyph or 1,id=styleId(ui)}
end

local function extraCSS(p)
    local opts=p.ui.doc_settings:readSetting("books_text")
    if not opts or not p:get("reader",true) then return "" end
    local rules={}
    if opts.tracking and opts.tracking~=0 then
        rules[#rules+1]=string.format("letter-spacing: %.3fem !important;",opts.tracking/21)
    end
    if opts.align and opts.align>1 and alignCSS[opts.align] then
        rules[#rules+1]="text-align: "..alignCSS[opts.align].." !important;"
    end
    if opts.hyph and opts.hyph>1 then
        rules[#rules+1]="hyphens: "..(opts.hyph==2 and "auto" or "none").." !important;"
    end
    if #rules==0 then return "" end
    return "\np, li, blockquote { "..table.concat(rules," ").." }"
end

local function prepare(p)
    local tweak=p.ui.styletweak
    if not tweak then return end
    local original=tweak.getCssText
    tweak.getCssText=function(t)
        local css=original(t)
        local extra=extraCSS(p)
        if extra=="" then return css end
        return (css or "")..extra
    end
end

-- Batch typography changes and update the position once. ReaderFont and
-- ReaderConfig keep saving the same native values they use in their own UI.
local function apply(s,data)
    local ui=s.ui
    local cfg,doc=ui.config.configurable,ui.document
    if not util.arrayContains(engine(ui).getFontFaces(),data.face) then
        data.face=family(ui,data.id)
    end
    ui.font.font_face=data.face
    doc:setFontFace(data.face)
    cfg.font_base_weight=data.weight
    doc:setFontBaseWeight(data.weight)
    cfg.line_spacing=data.leading
    doc:setInterlineSpacePercent(data.leading)
    cfg.word_spacing={unpack(data.words)}
    doc:setWordSpacing(cfg.word_spacing)
    ui.doc_settings:saveSetting("books_theme",data.id)
    ui.doc_settings:saveSetting("books_text",{tracking=data.tracking,align=data.align,hyph=data.hyph})
    doc:setStyleSheet(ui.typeset.css,ui.styletweak:getCssText())
    cfg.h_page_margins={unpack(data.margins)}
    ui.typeset:onSetPageHorizMargins(cfg.h_page_margins)
    s:refresh("ui")
end

local function face(ui,name,size)
    local file,index=engine(ui).getFontFaceFilenameAndFaceIndex(name)
    if file then return Font:getFace(file,size,index) end
    return Font:getFace("FreeSerif.ttf",size)
end
local function excerpt(ui)
    local page=ui:getCurrentPage()
    local doc=ui.document
    local ok,text=pcall(function()
        local a=doc:getPageXPointer(page)
        local b=doc:getPageXPointer(min(page+1,doc:getPageCount()))
        if a and b and a~=b then return doc:getTextFromXPointers(a,b) end
        return doc:getTextFromXPointer(a)
    end)
    if ok and type(text)=="string" and #text>0 then
        return util.trim(text:gsub("%s+"," "))
    end
    return ui.doc_props.display_title or ui.doc_props.title or ui.font.font_face
end

local function preview(s,c,f,y)
    local d=f.draft
    local ui=s.ui
    local size=min(33,max(13,ui.config.configurable.font_size))
    local pad=min(75,max(32,d.margins[1]))
    f.excerpt=f.excerpt or excerpt(ui)
    c:text(L("Аа"),42,y+31,c.w-84,30,"bold")
    local text=TextBox:new{
        text=f.excerpt,face=face(ui,d.face,size),bold=d.weight>=2,
        width=c:px(c.w-pad*2),height=c:px(131),height_adjust=true,fgcolor=c.fg,bgcolor=c.sheet,
        justified=d.align<=2,alignment=({[4]="center",[5]="right"})[d.align] or "left",
        line_height=max(.02,d.leading*.0116-1),height_overflow_show_ellipsis=true,
    }
    text:paintTo(c.bb,c:px(pad),c:px(y+65))
    text:free()
    c:rule(22,y+207,c.w-44)
end

return function(Layer)
local V=Layer.views
V.themes=function(s,c,f)
    if s.ui.paging then return V.options(s,c,f) end
    local y=s:sheet(c,f,L("Темы и настройки"),{y=c.h-578,floating=true,leading=true,cross=true})
    local left=(c.w-500)/2
    local cfg=s.ui.config.configurable
    local function resizeBy(delta)
        local value=max(12,min(255,cfg.font_size+delta))
        cfg.font_size=value
        s.ui.document:setFontSize(Screen:scaleBySize(value))
        s.owner:emit("UpdatePos")
        s:refresh("ui")
    end
    c:rect(left,y,292,59,c.control,30)
    c:rect(left+146,y+8,1,43,c.line)
    c:center(L("А"),left+73,y+29,110,22,"bold")
    c:center(L("А"),left+219,y+29,110,30,"bold")
    c:hit("smaller",left,y,146,60,function() resizeBy(-1) end,s:go("options"))
    c:hit("larger",left+146,y,146,60,function() resizeBy(1) end,s:go("options"))
    c:rect(left+305,y,195,59,c.control,30)
    c:rect(left+402,y+8,1,43,c.line)
    c:icon("paper",left+354,y+29,26)
    c:icon("contrast",left+451,y+29,26,false,true)
    c:hit("pageOptions",left+305,y,97,59,s:go("pageOptions"),s:go("options"))
    c:hit("night",left+402,y,98,59,function() s.owner:toggleNight() end,s:go("control"))
    s:lightBar(c,left,y+96,500,false)
    local active=styleId(s.ui)
    local saved=s.ui.doc_settings:readSetting("books_presets",{})
    for i,style in ipairs(styles) do
        local x=left+((i-1)%3)*172
        local top=y+138+floor((i-1)/3)*119
        local font=(i==1 or i==6) and "body" or i==4 and "bold" or "serif"
        local ink=i==2 and c.low or c.fg
        c:rect(x,top,156,104,c:shade(bgColors[c.night and 2 or 1][i]),20)
        if active==i then c:border(x,top,156,104,c.fg,20,4) end
        c:center(L("Аа"),x+78,top+40,146,34,font,ink)
        c:center(style.title,x+78,top+74,146,18,font,ink)
        c:hit("theme:"..i,x,top,156,104,function() apply(s,saved[i] or preset(s.ui,i)) end,function()
            s:push("customize",{draft=saved[i] and util.tableDeepCopy(saved[i]) or preset(s.ui,i)})
        end)
    end
    c:pill("customize",L("Настроить"),left,y+380,258,52,s:go("customize"),{icon="gear",hold=s:go("options")})
    c:pill("savedStyles",L("Мои темы"),left+271,y+380,229,52,s:go("savedStyles"),{icon="brush"})
end

V.savedStyles=function(s,c,f)
    local list=s.owner:get("namedStyles",{})
    local function add()
        s:input(L("Название темы"),"",function(name)
            for _,item in ipairs(list) do
                if item.name==name then return s.owner:message(L("Это имя уже занято."),2) end
            end
            list[#list+1]={name=name,data=snapshot(s.ui)}
            s.owner:save("namedStyles",list)
            s:refresh()
        end)
    end
    local rows={{L("Сохранить текущее оформление"),add,"plus",id="addStyle",sep=true}}
    for i,item in ipairs(list) do
        rows[#rows+1]={item.name,function()
            apply(s,util.tableDeepCopy(item.data))
            s:back()
        end,"brush",id="style:"..i,sub=item.data.face,hold=function()
            s:confirm(L("Удалить тему?"),item.name,L("Удалить"),function()
                table.remove(list,i)
                s.owner:save("namedStyles",list)
                s:refresh()
            end)
        end}
    end
    s:groupSheet(c,f,L("Мои темы"),rows)
end

V.pageOptions=function(s,c,f)
    local rows={
        s:docOption("view_mode"),
        s:docOption("rotation_mode"),
        s:docOption("visible_pages"),
        s:commandRow("page_turns",L("Перелистывание"),"paper"),
        {L("Яркость и теплота"),s:go("light"),"sun",sep=true,id="light"},
        {L("Параметры чтения"),s:go("options"),"aa",id="options"},
        {L("Инструменты чтения"),s:go("readerTools"),"tools",id="tools"},
        {L("Все функции KOReader"),s:go("allMenus"),"list",id="allMenus"},
    }
    s:groupSheet(c,f,L("Страница"),rows)
end

V.customize=function(s,c,f)
    f.draft=f.draft or snapshot(s.ui)
    local function save()
        local saved=s.ui.doc_settings:readSetting("books_presets",{})
        saved[f.draft.id]=util.tableDeepCopy(f.draft)
        s.ui.doc_settings:saveSetting("books_presets",saved)
        apply(s,f.draft)
        s:back()
    end
    local y=s:sheet(c,f,L("Настройка темы"),{cross=true,right=function(x,cy)
        c:circle("save","check",x,cy,save,{primary=true})
    end})
    local d=f.draft
    local compact=c.h<778
    if not compact then preview(s,c,f,y) y=y+226 end
    c:text(L("Текст"),28,y+20,c.w-50,20,"bold")
    local function fonts() s:push("fonts",{draft=d}) end
    local function bold() d.weight=d.weight>=2 and 0 or 3 s:refresh() end
    local function layout() s:push("layout",{draft=d}) end
    local function reset() f.draft=preset(s.ui,d.id) s:refresh() end
    local function options() s:push("options") end
    local selected=d.face==family(s.ui,d.id) and L("Оригинал") or d.face
    local rows={
        {L("Шрифт"),fonts,"aa",selected,id="font"},
        {L("Жирный текст"),bold,check=d.weight>=2,sep=true,id="bold",draw=function(x,ty,cy)
            c:text("B",x+4,cy,30,23,"bold") return x+42
        end},
        {L("Универсальный доступ и макет"),layout,"tools",id="layout",sep=true},
        {L("Сбросить тему"),reset,nil,nil,id="reset",arrow=false,sep=true},
        {L("Дополнительные параметры"),options,"tools",id="options"},
    }
    s:rows(c,f,rows,y+41)
end

V.fonts=function(s,c,f)
    local d=f.draft
    local rows={}
    local primary=family(s.ui,d.id)
    local function add(name,label)
        local function choose() d.face=name s:back() end
        rows[#rows+1]={label or name,choose,check=name==d.face,radio=true,
            face=face(s.ui,name,20),id="font:"..name,
            hold=s:go("fonttest",{font=name,draft=d,choose=choose})}
    end
    add(primary,L("Оригинал · ")..primary)
    local list=engine(s.ui).getFontFaces()
    table.sort(list)
    for _,name in ipairs(list) do
        if name~=primary then add(name) end
    end
    s:groupSheet(c,f,L("Шрифт"),rows)
end
V.fonttest=function(s,c,f)
    local y=s:sheet(c,f,L("Проверка шрифта"))
    c:center(f.font,c.w/2,y+27,c.w-70,25,"display")
    local font=face(s.ui,f.font,21)
    local compact=c.h<770
    local height=compact and 142 or 177
    c:rect(22,y+63,c.w-44,height,c.block,22)
    for i,line in ipairs({L("Аа Бб Вв Гг Дд Ее Ёё Жж Зз Ии Йй"),"0123456789 · — « » … № ₽ € $","Αθήνα   汉字   かな   한글"}) do
        c:center(line,c.w/2,y+63+height*i/4,c.w-76,21,font)
    end
    local data={draft=util.tableDeepCopy(f.draft)}
    data.draft.face=f.font
    if compact then
        c:paragraph(excerpt(s.ui),34,y+268,c.w-68,20,font,c.fg,nil,3)
    else preview(s,c,data,y+height+81) end
    local function apply()
        s:back()
        f.choose()
    end
    c:pill("apply",L("Выбрать шрифт"),24,c.h-87,c.w-48,54,apply,{primary=true})
end
V.layout=function(s,c,f)
    local d=f.draft
    local rows={}
    local function number(key,title,value,unit,lo,hi,step,apply)
        rows[#rows+1]={title,function()
            s:push("stepper",{title=title,value=value,unit=unit,lo=lo,hi=hi,step=step,apply=apply})
        end,nil,value..unit,id=key}
    end
    number("leading",L("Межстрочный интервал"),d.leading," %",50,200,5,function(v) d.leading=v end)
    number("margin",L("Боковые поля"),d.margins[1],"",0,120,2,function(v) d.margins={v,v} end)
    number("tracking",L("Межбуквенный интервал"),d.tracking,"",-1,5,.5,function(v) d.tracking=v end)
    number("word",L("Расстояние между словами"),d.words[1]," %",50,200,5,function(v) d.words[1]=v end)
    number("weight",L("Насыщенность"),d.weight,"",-3,5.5,.25,function(v) d.weight=v end)
    local function variants(key,label,names)
        rows[#rows+1]={label,function()
            local choices={}
            for i,name in ipairs(names) do
                choices[i]={name,function() d[key]=i s:back() end,check=i==d[key],radio=true,id=key..":"..i}
            end
            s:push("rows",{title=label,rows=choices})
        end,nil,names[d[key]],id=key}
    end
    variants("align",L("Выравнивание"),alignments)
    variants("hyph",L("Переносы"),{L("Как в книге"),L("Автоматически"),L("Выкл.")})
    s:groupSheet(c,f,L("Макет"),rows)
end
V.stepper=function(s,c,f)
    local y=s:sheet(c,f,f.title,{floating=true,y=c.h-365})
    f.large=f.step*5
    f.navigate=s:valueBar(c,f,y+73)
    c:pill("save",L("Готово"),45,y+176,c.w-90,54,function() f.apply(f.value) s:back() end,{primary=true})
end
return {prepare=prepare}
end
