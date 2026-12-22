-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Keep the notebook's own Markdown/HTML renderer, file loader (including
-- large-file confirmation), text selection, search and TextViewer settings.
local Notebook=require("feature/notebook")
local Canvas=require("books/canvas")
local M=require("ui/uimanager")
local Screen=require("device").screen
local lfs=require("libs/libkoreader-lfs")
local function owner(a)
    local p=a and a.books_owner
    if p and p.ai and not p.dead and not p.detached then return p end
end

local function find(v)
    if v.is_txt then v:findInText() else v:findInHtml() end
    if not v._find_next then v.books_owner:message(L("Совпадений нет."),1.4) end
    M:setDirty(v,"ui")
end
local function query(v)
    v.books_owner:present(function(s)
        s:input(L("Найти в блокноте"),v.search_value,function(value)
            v.search_value=value
            v._find_next=false
            find(v)
        end,{ok=L("Найти")})
    end)
end
local function pin(v)
    v.pinned_page=v.is_txt and v.box_widget:getCharPosAtXY(0,0) or v.scroll_widget:getCurrentRatio()
    local pages=G_reader_settings:readSetting("textviewer_pinned_pages",{})
    pages[v.file]=v.pinned_page
    G_reader_settings:saveSetting("textviewer_pinned_pages",pages)
    M:setDirty(v,"ui")
    v.books_owner:message(L("Страница закреплена."),1.3)
end
local function page(v,dir)
    v.scroll_widget:scrollText(dir)
    M:setDirty(v,"ui")
end
local function paint(v,bb)
    local c=Canvas.new(bb,v.books_owner)
    c:rect(0,0,c.w,c.h,c.bg)
    c:status()
    c:circle("back","back",46,76,function() v:onClose() end,{color=c.sheet})
    c:center(v.title,c.w/2,75,c.w-186,25,"display")
    c:circle("appearance","aa",c.w-46,76,function() v:onShowMenu() end,{color=c.sheet})
    c:rule(0,119,c.w)
    v.frame.dimen=Screen:getSize()
    v.textw:paintTo(bb,c:px(22),c:px(130))
    local y=c.h-47
    c:rule(0,c.h-90,c.w)
    c:circle("find","search",48,y,function()
        if v._find_next then find(v) else query(v) end
    end,{hold=function() query(v) end,color=c.sheet})
    c:circle("pin","mark",c.w-48,y,function() pin(v) end,
        {hold=function() v:onShowMenu() end,color=c.sheet,solid=v.pinned_page~=nil})
    local label
    if v.is_txt then
        local low,high=v.box_widget:getVisibleHeightRatios()
        label=math.floor((high>=1 and 1 or low)*100+.5).." %"
    else label=v.box_widget.page_number.." / "..v.box_widget.page_count end
    c:center(label,c.w/2,y,137,17,nil,c.low)
    c:circle("previous","back",c.w/2-113,y,function() page(v,-1) end,
        {size=19,color=c.sheet,hold=function() v.scroll_widget:scrollToTop() M:setDirty(v,"ui") end})
    c:circle("next","next",c.w/2+113,y,function() page(v,1) end,
        {size=19,color=c.sheet,hold=function() v.scroll_widget:scrollToBottom() M:setDirty(v,"ui") end})
    v.books_hits=c.hits
    v.books_s=c.s
end
local function hit(v,g,hold)
    if not v.books_hits then return true end
    local x,y=g.pos.x/v.books_s,g.pos.y/v.books_s
    for _,b in ipairs(v.books_hits) do
        if x>=b.x and x<b.x+b.w and y>=b.y and y<b.y+b.h then
            local action=hold and b.hold or not hold and b.tap
            if action then action() end
            return true
        end
    end
    return false
end
local function ignore() return false end

return function(A)
local V=A.Layer.views
local choose=Notebook.showFolderPicker
function Notebook.showFolderPicker(a,opts)
    local p=owner(a)
    if not p then return choose(a,opts) end
    local data=p:catalog()
    local path=Notebook.getConfiguredFolder(a)
    if not path or not data:allowed(path) or lfs.attributes(path,"mode")~="directory" then path=data.root end
    return p:open("folderPicker",{title=L("Папка блокнотов"),path=path,choose=function(folder)
        A.setting(a,"general_notebooks_folder",folder)
        if opts and opts.on_select then opts.on_select(folder) end
    end})
end

local Viewer=Notebook.NotebookViewer
if not Viewer then return end
local original=Viewer.init
function Viewer:init(reinit)
    local p=owner(self._assistant)
    if not p then return original(self,reinit) end
    local c=Canvas.new(nil,p)
    self.books_owner=p
    self.covers_fullscreen=true
    self.title=(self.file:match("([^/]+)$") or L("Блокнот")):gsub("%.[mM][dD]$","")
    self.title_multilines=false
    self.width=c:px(c.w-44)
    self.text_margin,self.text_padding=0,0
    self.height=Screen:getHeight()-c:px(83)
    original(self,reinit)
    -- Match the physical viewport regardless of device DPI. TextViewer
    -- subtracts its own title and control heights before creating the page.
    local target=c:px(c.h-229)
    local delta=target-self.textw:getSize().h
    if math.abs(delta)>c:px(8) then
        self.height=self.height+delta
        self[1]:free()
        original(self,true)
    end
    self[1]=self.textw
    self.frame.dimen=Screen:getSize()
    self.paintTo=paint
    self.scroll_widget.scroll_callback=function()
        if self.books_hits then M:setDirty(self,"ui") end
    end
    self.onForwardingTouch=ignore self.onForwardingPan=ignore self.onForwardingPanRelease=ignore
    self.onHoldPanText=ignore self.onHoldReleaseText=ignore
    function self:onTapClose(_,g) hit(self,g) return true end
    function self:onHoldStartText(_,g) return hit(self,g,true) end
    function self:onSwipe(_,g)
        if g.direction=="west" or g.direction=="north" then page(self,1)
        elseif g.direction=="east" or g.direction=="south" then page(self,-1) end
        return true
    end
    function self:onShowMenu()
        M:show(A.window(p,"aiNoteOptions",{notebook=self}),"ui")
    end
end
V.aiNoteOptions=function(s,c,f)
    local v=f.notebook
    v:paintTo(c.bb)
    local rows={}
    local function closeAnd(fn)
        s:close()
        fn()
        M:setDirty(v,"ui")
    end
    rows[1]={L("Размер текста"),function()
        local r={value=v.text_font_size,lo=12,hi=30,step=1,large=3,shift=0}
        s:push("aiTextSize",{size=r,default=v.monospace_font and 16 or 20,apply=function()
            closeAnd(function() v.text_font_size=r.value v:reinit() end)
        end})
    end,"aa",v.text_font_size,id="size"}
    for _,option in ipairs({{"monospace_font",L("Моноширинный шрифт"),"terminal"},
        {"justified",L("По ширине"),"list"},{"force_txt",L("Обычный текст"),"doc"}}) do
        local key=option[1]
        rows[#rows+1]={option[2],function()
            closeAnd(function() v[key]=not v[key] v:reinit() end)
        end,option[3],id=key,check=not not v[key]}
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("К закреплённой странице"),function()
        closeAnd(function() v.button_table:getButtonById("go_to_pin").callback() end)
    end,"mark",id="goPin",disabled=v.pinned_page==nil}
    rows[#rows+1]={L("Управление закладками"),s:go("aiNotePins",{notebook=v}),"pin",id="pins"}
    rows[#rows+1]={L("Расположение файла"),function() s:detail(L("Блокнот"),v.file) end,"folder",id="path"}
    s:groupSheet(c,f,L("Параметры блокнота"),rows,{floating=true,y=c.h-574})
end
V.aiNotePins=function(s,c,f)
    local v=f.notebook
    local key="textviewer_pinned_pages"
    local function remove(mode)
        local notes={file=L("Только в этом блокноте."),missing=L("Только у удалённых файлов."),all=L("Во всех файлах просмотрщика KOReader.")}
        s:confirm(L("Убрать закладки?"),notes[mode],L("Убрать"),function()
            local pages=G_reader_settings:readSetting(key,{})
            for path in pairs(pages) do
                if mode=="all" or mode=="file" and path==v.file or mode=="missing" and not lfs.attributes(path) then
                    pages[path]=nil
                end
            end
            if next(pages) then G_reader_settings:saveSetting(key,pages) else G_reader_settings:delSetting(key) end
            v.pinned_page=pages[v.file]
            s:back()
        end)
    end
    s:groupSheet(c,f,L("Закладки просмотрщика"),{
        {L("Убрать в этом блокноте"),function() remove("file") end,"mark",id="file",disabled=v.pinned_page==nil},
        {L("Убрать у удалённых файлов"),function() remove("missing") end,"folder",id="missing"},
        {L("Убрать во всех файлах"),function() remove("all") end,"trash",id="all"},
    })
end
end
