-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Shared skin for KOReader's content viewers and extension forms. Retain
-- the original widgets, gesture rectangles, focus objects and rich text.
local Font=require("ui/font")
local Geom=require("ui/geometry")
local Canvas=require("books/canvas")
local min,max,floor=math.min,math.max,math.floor
local Skin={}
local assets={}
local icons={
    ["appbar.menu"]="more",menu="more",["appbar.settings"]="gear",settings="gear",
    close="close",["appbar.close"]="close",edit="edit",["appbar.edit"]="edit",
    ["appbar.search"]="search",search="search",plus="plus",minus="minus",check="check",info="info",
    ["chevron.left"]="back",["chevron.right"]="next",["chevron.up"]="up",["chevron.down"]="down",
    ["chevron.first"]="prev",["chevron.last"]="forward",["back"]="back",
    ["appbar.arrow.left"]="back",["appbar.arrow.right"]="next",
    ["appbar.add"]="plus",["appbar.refresh"]="sync",["appbar.folder"]="folder",
    ["appbar.home"]="home",["appbar.sort"]="sort",["appbar.delete"]="trash",
    ["appbar.bookmark"]="mark",["appbar.info"]="info",["appbar.share"]="share",
}
function Skin.icons(path) assets.path=path end
function Skin.icon(d)
    local name=icons[d.icon]
    local image=d.image
    if not name or not image or d.icon_rotation_angle~=0 or not d.enabled then return end
    local old=image.paintTo
    d.allow_flash=false
    image.paintTo=function(self,bb,x,y)
        if self.hide then return end
        if self.invert or d.enabled==false or not icons[d.icon] then return old(self,bb,x,y) end
        local c=Canvas.new(bb,assets)
        local size=self:getSize()
        self.dimen=self.dimen or Geom:new{w=size.w,h=size.h}
        self.dimen.x,self.dimen.y=x,y
        local cx,cy=(x+size.w/2)/c.s,(y+size.h/2)/c.s
        local dia=min(size.w,size.h)/c.s
        if dia>=17 then c:disc(cx,cy,dia,c.control) end
        c:icon(icons[d.icon],cx,cy,min(26,dia*(dia<17 and .9 or .62)))
    end
end
function Skin.title(d,c)
    if d.title_multilines or d.custom_title_bar then return end
    d.bottom_line_color=c.line
    d.bottom_line_h_padding=min(c:px(18),floor((d.width or c:px(c.w))/9))
    if not d.title_face then
        d.title_face=Font:getFace("NotoSerif-Bold.ttf",(d.fullscreen and 22 or 20)*c.scale_font)
    end
end
local function tintTitle(bar,c)
    if not bar then return end
    for _,name in ipairs({"title_widget","subtitle_widget"}) do
        local box=bar[name]
        if box and box._updateLayout and box.update then
            box.bgcolor=c.sheet
            box:update()
        end
    end
end

local function buttonStyle(button,c)
    local frame=button.frame
    if not frame or frame.books_button or not button.dimen or button.background or button.menu_style then return end
    local w,h=button.dimen.w,button.dimen.h
    if min(w,h)<c:px(17) then return end
    frame.books_button=true
    local old=frame.paintTo
    local gap=min(c:px(4),floor(min(w,h)*.09))
    frame.radius=max(0,floor(min(w,h)/2)-gap)
    frame.color=c.control
    frame.background=nil
    frame.paintTo=function(f,bb,x,y)
        local color=Canvas.new(bb,assets)
        local ink=button.enabled and color.control or color.pop
        if button.hidden or f.invert then return old(f,bb,x,y) end
        bb:paintRoundedRect(x+gap,y+gap,w-2*gap,h-2*gap,ink,f.radius)
        old(f,bb,x,y)
    end
    local label=button.label_widget
    if label and label._updateLayout and label.update then
        -- A TextBoxWidget normally copies an opaque rectangle, which covers
        -- the rounded corners on translated two-line buttons. Use the
        -- original text as a coverage mask instead.
        local BB=require("ffi/blitbuffer")
        local render=label._updateLayout
        label._updateLayout=function(box,...)
            local fg,bg=box.fgcolor,box.bgcolor
            box.fgcolor,box.bgcolor=BB.COLOR_WHITE,BB.COLOR_BLACK
            render(box,...)
            box.fgcolor,box.bgcolor=fg,bg
        end
        label.paintTo=function(box,bb,x,y)
            box.dimen.x,box.dimen.y=x,y
            bb:colorblitFrom(box._bb,x,y,0,0,box.width,box._bb:getHeight(),box.fgcolor or BB.COLOR_BLACK)
        end
        label:update()
    end
    -- Default tap feedback in a Button flashes twice. Let the callback
    -- request its own repaint, retaining all stateful checkbox handling.
    if button.callback and not button.checked_func and not button.tap_input and not button.tap_input_func
        and not button.readonly and not button.vsync then
        button.onTapSelectButton=function(b)
            if (b.enabled or b.allow_tap_when_disabled) and b.callback then b.callback() end
            return true
        end
    end
end
function Skin.table(t,c)
    if not t.container or t.books_skinned or t.show_parent and t.show_parent.books_owner then return end
    t.books_skinned=true
    for _,row in ipairs(t.container) do
        if row.dimen and row.background and not row[1] then row.background=c.sheet end
        for _,item in ipairs(row) do
            if item.frame and item.label_container then buttonStyle(item,c)
            elseif item.dimen and item.background and not item[1] then item.background=c.sheet end
        end
    end
end
function Skin.viewer(d,c)
    local frame=d.dict_frame or d.frame
    if not frame then return end
    frame.background=c.sheet frame.color=c.line
    frame.radius=d.fullscreen and 0 or min(c:px(30),floor(frame:getSize().h/2))
    local content=d.definition_widget or d.textw
    if content then content.background=c.bg content.radius=c:px(15) end
    if d.displaynb_text then d.displaynb_text.fgcolor=c.low end
    tintTitle(d.titlebar or d.dict_title,c)
    d.books_viewer=true
end
function Skin.footnote(d,c)
    local frame=d.container
    if not frame then return end
    local group=frame[1] and (frame[1].ignore=="height" and frame[1][1] or frame[1])
    if group and group[1] and group[1].dimen then group[1].background=c.sheet end
    frame.radius=min(c:px(22),floor(d.height*.3))
    frame.background=c.sheet
    frame.color=c.line
    d.books_footnote=true
end
-- Keep the owners of complex dialogs alive. The value editor, plugin
-- callbacks and pagination can all depend on the identity of a row.
local paging={page_info_first_chev="prev",page_info_left_chev="back",page_info_right_chev="next",
    page_info_last_chev="forward",page_return_arrow="up",page_info_text="text"}
local function paintPageButton(b,bb,x,y)
    b.dimen.x,b.dimen.y=x,y
    b.frame.dimen=b.dimen
    if b.hidden then return end
    local c=Canvas.new(bb,assets)
    local w,h=b.dimen.w/c.s,b.dimen.h/c.s
    local cx,cy=x/c.s+w/2,y/c.s+h/2
    local dia=min(w,h)*.9
    if b.books_page=="text" then
        c:center(b.text,cx,cy,w,min(17,h*.52),"bold",b.enabled and c.fg or c.low)
    else
        local active=b.frame.invert or b.enabled
        c:disc(cx,cy,dia,active and c.fg or c.block)
        c:icon(b.books_page,cx,cy,dia*.53,active)
    end
end
local function pageControls(d,c)
    for key,icon in pairs(paging) do
        local b=d[key]
        if b and b.frame and b.dimen then
            buttonStyle(b,c)
            b.books_page=icon
            b.paintTo=paintPageButton
        end
    end
end

local function fieldTap(item)
    if item.callback then item.callback(item.kv_page,item)
    elseif item.value and item.value~="" then item:onShowKeyValue() end
    return true
end
local function drawField(item,bb,x,y)
    local c=Canvas.new(bb,assets)
    local w,h=item.width/c.s,item.height/c.s
    item.dimen.x,item.dimen.y=x,y
    item[1].dimen=item.dimen
    local fg,muted=c.fg,c.low
    if item[1].invert then fg,muted=c.rev,c.rev end
    x,y=x/c.s,y/c.s
    local indent=min(w/14,17)
    local size=min(18,h*.48)
    local lines=h>=51 and 2 or 1
    local value=tostring(item.value or "")
    local arrow=item.callback and 26 or 0
    c:rect(x,y,w,h,c.sheet)
    c:rect(x,y+1.8,w,h-3.6,item[1].invert and c.fg or c.block,min(18,h*.4))
    local right=x+w-indent
    if item.callback then c:icon("next",right-7,y+h/2,min(16,h*.5),item[1].invert) end
    local available=w-2*indent-arrow
    local tw=0
    if value~="" then
        local limit=available*(item.key=="" and 1 or .51)
        tw=c:paragraph(value,right-arrow-limit,y+h/2,limit,size-1,nil,muted,"right",lines)
    end
    c:paragraph((item.key or ""):gsub(":%s*$",""),x+indent,y+h/2,available-tw-12,
        size,item.key_bold==false and "body" or "bold",fg,nil,lines)
end
function Skin.values(d,c)
    for _,item in ipairs(d.main_content or {}) do
        if item.kv_page==d and type(item.key)=="string" and item[1] and item.height>=c:px(16) then
            item.paintTo=drawField
            item.onTap=fieldTap
        elseif item.background then item.background=c.sheet end
    end
end
function Skin.report(d,c)
    if not d[1] or not d.main_content then return end
    d[1].background=c.sheet
    tintTitle(d.title_bar,c)
    pageControls(d,c)
    d.books_report=true
end

local function menuTap(item,_,ges)
    if not item[1].dimen then return end
    item.menu:onMenuSelect(item.entry,item:getGesPosition(ges))
    return true
end
local function menuHold(item,_,ges)
    if not item[1].dimen then return end
    item.menu:onMenuHold(item.entry,item:getGesPosition(ges))
    return true
end
local function menuContent(w,c,depth)
    if depth>8 or type(w)~="table" then return end
    if w._updateLayout and w.update and w.bgcolor then
        w.bgcolor=c.block
        w:update()
    elseif w.key and w.style and w.dimen and w[1] and w[1].background then
        local f=w[1]
        f.background=c.control
        f.color=c.control
        f.radius=floor(min(w.dimen.w,w.dimen.h)/2)
    else
        for _,child in ipairs(w) do menuContent(child,c,depth+1) end
    end
end
function Skin.menu(d,c)
    -- Respect bespoke gallery/cover browser rows and per-plugin layouts.
    if not d.item_group or not d[1] or not d[1].getSize or d.name=="filemanager" then return end
    d[1].background=c.sheet
    d[1].color=c.line
    if not d.books_menu then
        d.books_menu=true
        tintTitle(d.title_bar,c)
        pageControls(d,c)
    end
    for _,row in ipairs(d.item_group) do
        local frame=row[1]
        local rule=row._underline_container
        if row.menu==d and rule and frame and not frame.books_row and row.dimen then
            local w,h=row.dimen.w,row.dimen.h
            local paint=frame.paintTo
            frame.books_row=true
            if not row.text_bgcolor then menuContent(frame,c,0) end
            row.line_color=c.block
            rule.color=c.block
            frame.paintTo=function(f,bb,x,y)
                local color=Canvas.new(bb,assets)
                local dx=min(floor(w*.018),color:px(9))
                local dy=min(floor(h*.06),color:px(2))
                bb:paintRoundedRect(x+dx,y+dy,w-2*dx,h-2*dy,color.block,min(color:px(17),floor(h*.32)))
                return paint(f,bb,x,y)
            end
            if not rawget(row,"onTapSelect") then row.onTapSelect=menuTap end
            if not rawget(row,"onHoldSelect") then row.onHoldSelect=menuHold end
        end
    end
end
return Skin
