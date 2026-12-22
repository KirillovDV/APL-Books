-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Draw the NetworkSetting popup in place. The original items retain their
-- touch ranges, saved-network editor, security checks and platform callbacks.
local Canvas=require("books/canvas")
local Geom=require("ui/geometry")
local M=require("ui/uimanager")
local min,max,floor=math.min,math.max,math.floor
local function setRect(r,x,y,w,h)
    r.x,r.y,r.w,r.h=x,y,w,h
    return r
end

local function drawRow(c,item,x,y,w)
    local info=item.info
    local action=item.btn_disconnect or item.btn_edit_nw
    local protected=(info.flags or ""):find("WPA",1,true) or (info.flags or ""):find("WEP",1,true)
    local strength=tonumber(info.signal_quality)
    local detail=info.connected and L("Подключено") or protected and L("Защищённая сеть") or L("Открытая сеть")
    if strength then detail=detail.." · "..math.max(0,math.min(100,math.floor(strength))).."%" end
    setRect(item.dimen,c:px(x),c:px(y),c:px(w),c:px(71))
    c:rect(x,y,w,67,c.block,20)
    c:icon(info.connected and "check" or "wifiOn",x+32,y+34,24)
    c:text(item.display_ssid,x+61,y+22,w-(action and 210 or 126),19,"bold")
    c:text(detail,x+61,y+47,w-199,16,nil,c.low)
    if action then
        local width=item.btn_disconnect and 128 or 110
        local left=x+w-width-8
        c:rect(left,y+10,width,47,c.control,24)
        c:center(item.btn_disconnect and L("Отключить") or L("Изменить"),left+width/2,y+33,width-8,16,"bold")
        action.dimen=setRect(action.dimen or Geom:new{},c:px(left),c:px(y),c:px(width+7),c:px(67))
    else
        c:icon(protected and "padlock" or "next",x+w-31,y+34,21)
    end
end

local function draw(d,popup,list,bb)
    local c=Canvas.new(bb,d.books_wifi.icons)
    local per=min(#list.items,max(1,floor((c.h-228)/73)))
    if per~=list.items_per_page then
        list.items_per_page=per
        list.show_page=min(list.show_page,math.ceil(#list.items/per))
        list:_populateItems()
    end
    local x=(c.w-586)/2
    local many=list.pages>1
    local rows=list.main_content
    local height=88+list.items_per_page*73+(many and 61 or 20)
    local y=(c.h-height)/2
    setRect(popup.dimen,c:px(x),c:px(y),c:px(586),c:px(height))
    setRect(list.dimen,c:px(x),c:px(y),c:px(586),c:px(height))
    c:rect(x,y,586,height,c.sheet,36)
    c:border(x,y,586,height,c.line,36,1)
    c:circle("close","close",x+43,y+43,function() M:close(d) end,{d=48})
    c:center("Wi-Fi",c.w/2,y+43,330,23,"bold")
    for i,item in ipairs(rows) do
        drawRow(c,item,x+17,y+86+(i-1)*73,552)
    end
    if many then
        local mid,cy=c.w/2,y+height-32
        c:center(list.show_page.." / "..list.pages,mid,cy,106,16,nil,c.low)
        c:circle("prev","back",mid-85,cy,function() list:prevPage() end,{d=43,size=21})
        c:circle("next","next",mid+85,cy,function() list:nextPage() end,{d=43,size=21})
    end
    d.books_wifi.hits=c.hits
    d.books_wifi.scale=c.s
end

local function network(d,c,path)
    if not path then return end
    local popup=d.popup
    local list=popup and popup[1] and popup[1][2]
    if not list or not list._populateItems or not list.dimen or not list.items or #list.items==0 then return end
    for _,row in ipairs(list.items) do
        if not row.info or not row.dimen or not row.onTapSelect then return end
    end
    local per=min(#list.items,max(1,floor((c.h-228)/73)))
    local original=d.onTapClose
    local paint,per_page=popup.paintTo,list.items_per_page
    d.books_wifi={list=list,hits={},scale=c.s,icons={path=path}}
    d.onTapClose=function(self,arg,g)
        local info=self.books_wifi
        local x,y=g.pos.x/info.scale,g.pos.y/info.scale
        for _,h in ipairs(info.hits) do
            if x>=h.x and x<h.x+h.w and y>=h.y and y<h.y+h.h then h.tap() return true end
        end
        return original(self,arg,g)
    end
    list.items_per_page=per
    popup.dimen=Geom:new{}
    list:_populateItems()
    popup.paintTo=function(self,bb,x,y)
        local ok,err=pcall(draw,d,self,list,bb)
        if ok then return end
        require("logger").warn("Books: native Wi-Fi fallback",err)
        d.onTapClose,d.books_wifi=original,nil
        self.paintTo,self.dimen=paint,nil
        list.items_per_page,list.show_page=per_page,1
        list:_populateItems()
        paint(self,bb,x,y)
        M:setDirty("all","ui")
    end
end

-- Use the existing input, password visibility toggle and all of the original
-- buttons. In particular, never create a second copy of a stored passphrase.
local function password(d,c)
    if not d.books_wifi_form or not d.vgroup or not d._password_toggle_widget or not d.button_table then return end
    local Font=require("ui/font")
    local Group=require("ui/widget/verticalgroup")
    local Span=require("ui/widget/verticalspan")
    local Frame=require("ui/widget/container/framecontainer")
    local title=require("ui/widget/textwidget"):new{
        text=d.title,face=Font:getFace("tfont",21*c.scale_font),fgcolor=c.fg,max_width=c:px(480),
    }
    local group=Group:new{align="center",
        Span:new{width=c:px(26)},title,Span:new{width=c:px(24)},d._input_widget,
        Span:new{width=c:px(12)},d._password_toggle_widget,Span:new{width=c:px(12)},
        d.button_table,Span:new{width=c:px(14)},
    }
    local frame=Frame:new{background=c.sheet,color=c.line,bordersize=c:px(1),padding=c:px(12),
        radius=c:px(33),group}
    if frame:getSize().h>d[1].dimen.h or frame:getSize().w>d[1].dimen.w then return end
    if d._password_toggle_widget._frame then d._password_toggle_widget._frame.background=c.sheet end
    for _,r in ipairs(d.button_table.buttons_layout) do
        for i,b in ipairs(r) do
            b.frame.radius=math.floor(b.dimen.h/2)
            b.frame.background=i==#r and c.fg or c.control
            b.label_widget.fgcolor=i==#r and c.rev or c.fg
        end
    end
    d.dialog_frame=frame
    d.vgroup=group
    if d.movable then d.movable[1]=frame else d[1][1]=frame end
    d.title_bar:free()
end
local function prepare(d)
    if d.text_type~="password" or d.books_owner or d.fields or d._added_widgets then return end
    local top=M:getTopmostVisibleWidget()
    if not top or not top.books_wifi then return end
    d.books_wifi_form=true
    local c=Canvas.new(nil)
    d.width=c:px(511)
    d.input_hint=L("Пароль сети")
    for _,row in ipairs(d.buttons or {}) do
        for _,button in ipairs(row) do button.font_size=17*c.scale_font end
    end
    d.input_face=require("ui/font"):getFace("cfont",19*c.scale_font)
end
return {prepare=prepare,network=network,password=password}
