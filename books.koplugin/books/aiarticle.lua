-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Keep Assistant's Markdown renderer, HTML search and selection callbacks
-- while using Books navigation, hit targets and typography controls.
local M=require("ui/uimanager")
local Device=require("device")
local Screen=Device.screen
local Canvas=require("books/canvas")
local Viewer=require("dialogs/viewer")
local Text=require("utils/text")
local Util=require("util")
local function ignored() return false end
local function draw(view,bb)
    local c=Canvas.new(bb,view.assistant.books_owner)
    c:rect(0,0,c.w,c.h,c.bg)
    c:status()
    c:circle("back","back",46,77,function() view:onClose() end,{color=c.sheet})
    c:circle("appearance","aa",c.w-46,77,function() view:onShowMenu() end,{color=c.sheet})
    c:center(view.title,c.w/2,76,c.w-172,25,"display")
    c:rule(0,119,c.w)
    view.frame.dimen=Screen:getSize()
    view.textw:paintTo(bb,c:px(22),c:px(132))
    local cy=c.h-46
    c:rule(0,c.h-89,c.w)
    local box=view.scroll_text_w.htmlbox_widget
    local page,total=box.page_number or 1,box.page_count or 1
    if not view.minimalist then
        c:circle("find","search",48,cy,function()
            if view._find_next then view:booksSearch() else view:findDialog() end
        end,{color=c.sheet,hold=function() view:findDialog() end})
        if Device:hasClipboard() then
            c:circle("copy","pages",c.w-48,cy,function()
                Device.input.setClipboardText(view.text)
                view.assistant.books_owner:message(L("Скопировано."),1.4)
            end,{color=c.sheet})
        end
    end
    c:center(page.." / "..total,c.w/2,cy,134,17,nil,c.low)
    if total>1 then
        c:circle("previous","back",c.w/2-108,cy,function() view:booksPage(-1) end,{color=c.sheet,size=20})
        c:circle("next","next",c.w/2+108,cy,function() view:booksPage(1) end,{color=c.sheet,size=20})
    end
    view.books_hits=c.hits view.books_s=c.s
end

local function hit(view,g,hold)
    if not view.books_hits then return true end
    local x,y=g.pos.x/view.books_s,g.pos.y/view.books_s
    for _,b in ipairs(view.books_hits) do
        if x>=b.x and x<b.x+b.w and y>=b.y and y<b.y+b.h then
            local tap=hold and b.hold or not hold and b.tap
            if tap then tap() end
            return true
        end
    end
    return false
end
return function(A)
local V=A.Layer.views
function A.article(s,r,spec)
    local p=s.owner
    local c=Canvas.new(nil,p)
    spec.width=c:px(c.w-44)
    spec.covers_fullscreen=true
    spec._buildScrollWidget=function(view,outer)
        view._buttons_scroll_callback=function()
            if not view.books_s or view.closing then return end
            local Geom=require("ui/geometry")
            M:setDirty(view,"ui",Geom:new{x=c:px(c.w/2-75),y=c:px(c.h-70),w=c:px(150),h=c:px(50)})
        end
        return Viewer._buildScrollWidget(view,c:px(c.h-233))
    end
    local v=Viewer:new(spec)
    v[1]=v.textw
    v.paintTo=draw
    v.frame.dimen=Screen:getSize()
    function v:onShow() M:setDirty(self,"ui") return true end
    function v:onTapClose(_,g)
        if hit(self,g) then return true end
        self:_clearTextSelection()
        return true
    end
    function v:onHoldStartText(_,g) return hit(self,g,true) end
    v.onHoldPanText=ignored v.onHoldReleaseText=ignored
    v.onForwardingTouch=ignored v.onForwardingPan=ignored v.onForwardingPanRelease=ignored
    function v:booksPage(dir)
        self.scroll_text_w:scrollText(dir)
        M:setDirty(self,"ui")
    end
    function v:onSwipe(_,g)
        if g.direction=="west" or g.direction=="north" then self:booksPage(1)
        elseif g.direction=="east" or g.direction=="south" then self:booksPage(-1) end
        return true
    end
    function v:booksSearch()
        self:findInHtml()
        if not self._find_next then p:message(L("Совпадений нет."),1.4) end
        M:setDirty(self,"ui")
    end
    function v:findDialog()
        s:input(L("Найти в тексте"),self.search_value,function(value)
            self.search_value=value
            self._find_next=false
            self:booksSearch()
        end,{ok=L("Найти")})
    end
    function v:onShowMenu()
        local data={article=self,leave=function(frame)
            if frame.changed and not self.closing and not p.dead then
                self:_refreshText()
                M:setDirty(self,"ui")
            end
        end}
        M:show(A.window(p,"aiReadOptions",data),"ui")
    end
    function v:handleTextSelection(text)
        local str=Util.trim(text or "")
        if str=="" or self.closing or self.input_dialog then return end
        M:show(A.window(p,"aiReadSelection",{article=self,text=str}),"ui")
    end
    function v:html_link_tapped_callback(link)
        if link.uri and link.uri:sub(1,3)=="#q:" then
            self:onClose()
            A.compose(s,r,Util.urlDecode(link.uri:sub(4)) or "")
        end
    end
    return v
end

function A.textSize(s,onApply)
    local a=s.ui.assistant
    local size={value=a.settings:readSetting("response_font_size",20),lo=12,hi=30,step=1,large=3,shift=0}
    s:push("aiTextSize",{size=size,apply=function()
        A.setting(a,"response_font_size",size.value)
        if onApply then onApply() end
        s:back()
    end})
end
V.aiTextSize=function(s,c,f)
    local y=s:sheet(c,f,L("Размер текста"),{floating=true,y=c.h-432})
    s:valueBar(c,f.size,y+50)
    c:pill("reset",L("По умолчанию"),35,y+175,c.w-70,54,function()
        f.size.value=f.default or 20 f.size.position=nil s:refresh()
    end)
    c:pill("apply",L("Применить"),35,y+244,c.w-70,54,f.apply,{primary=true})
end

V.aiReadOptions=function(s,c,f)
    local a=s.ui.assistant
    local v=f.article
    v:paintTo(c.bb)
    local function change(key,value)
        A.setting(a,key,value)
        f.changed=true s:refresh()
    end
    local rows={
        {L("Размер текста"),function() A.textSize(s,function() f.changed=true end) end,"aa",
            a.settings:readSetting("response_font_size",20),id="size"},
        {L("Направление"),function()
            change("response_direction",Text.DIRECTION_CYCLE[v:_responseDirection()])
        end,"arrow",Text.direction_label(v:_responseDirection()),id="direction"},
    }
    for _,field in ipairs({{"response_justified",L("По ширине"),"list"},
        {"show_reasoning",L("Показывать рассуждения"),"sparkles"},{"auto_prompt_suggest",L("Уточняющие вопросы"),"conversation"}}) do
        local value=a.settings:isTrue(field[1])
        rows[#rows+1]={field[2],function() change(field[1],not value) end,field[3],
            id=field[1],check=value,disabled=v.minimalist and field[1]~="response_justified"}
    end
    rows[#rows].sep=true
    rows[#rows+1]={L("Провайдеры и модели"),s:go("aiModels"),"gear",id="models"}
    s:groupSheet(c,f,L("Параметры ответа"),rows,{floating=true,y=c.h-510})
end
V.aiReadSelection=function(s,c,f)
    local v=f.article
    v:paintTo(c.bb)
    local function run(fn)
        s:close()
        if not v.closing then fn() end
    end
    s:groupSheet(c,f,L("Выделенный текст"),{
        {L("Словарь ИИ"),function()
            A.dictionary(s,A.log.new(s.owner,f.text))
        end,"bookOpen",id="dictionary"},
        {v:_selectionPromptLabel("wikipedia"),function()
            run(function() v:_runSelectionPrompt("wikipedia",f.text) end)
        end,"globe",id="wiki"},
        {L("Скопировать"),function() run(function() v:_copySelectionToClipboard(f.text) end) end,
            "pages",disabled=not Device:hasClipboard(),id="copy"},
    },{floating=true,y=c.h-322})
end
end
