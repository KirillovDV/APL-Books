-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Adapt KOReader's ordinary widgets at construction. We do not replace the
-- widget manager, focus navigation, gestures, or custom plugin drawing.
local Canvas=require("books/canvas")
local logger=require("logger")
local Style={}
local Skin=require("books/skin")
local Wifi=require("books/wifi")
local function enabled()
    local R=package.loaded["apps/reader/readerui"]
    if type(R)=="table" and R.instance and R.instance.books and not R.instance.books.dead then return true end
    return G_reader_settings:readSetting("books_ui",{}).style~=false
end

local function frameStyle(frame,c,radius)
    if not frame or not frame.getSize then return end
    -- Measuring here freezes VerticalGroup._offsets while other plugins
    -- are still inserting rows (e.g. Assistant 1.22 adds five controls
    -- after InputDialog:new). Clamp the radius on the real layout pass.
    frame.books_radius=c:px(radius)
    if not frame.books_measure then
        frame.books_measure=frame.getSize
        frame.getSize=function(self)
            local group=self[1]
            if group and group._size and group._offsets and #group._offsets~=#group and group.resetLayout then
                group:resetLayout()
            end
            local size=self:books_measure()
            self.radius=math.min(self.books_radius,math.floor(size.w/2),math.floor(size.h/2))
            return size
        end
    end
    frame.background=c.sheet
    frame.color=c.line
end
local function decorateButtons(widget,c,depth)
    if depth>12 or type(widget)~="table" then return end
    if widget.frame and widget.label_container and not widget.background and widget.dimen then
        local f=widget.frame
        if f.books_button then return end
        f.radius=math.min(c:px(19),math.floor(widget.dimen.h/2),math.floor(widget.dimen.w/2))
        f.background=c.control
        f.color=c.control
    else
        for _,child in ipairs(widget) do decorateButtons(child,c,depth+1) end
    end
end
local function dialog(widget,c)
    if widget.books_owner then return end
    local frame=widget.dialog_frame or widget.spin_frame or widget.dict_frame or widget.movable and widget.movable[1]
    if not frame or not frame.getSize then return end
    frameStyle(frame,c,26)
    decorateButtons(frame,c,0)
end

-- Reuse the original ButtonTable callbacks. Leave special warnings, extra
-- controls, very long text and nonstandard icons to the native layout.
local function confirmation(d,c)
    d.books_actions=nil
    local old=d.movable and d.movable[1]
    local buttons=old and old[1] and old[1][3] and old[1][3].buttons
    if d._added_widgets or d.other_buttons or d.no_ok_button or not buttons or not buttons[1]
        or #buttons[1]~=2 or d.icon~="notice-question" or d.keep_dialog_open then return dialog(d,c) end
    local TextBox=require("ui/widget/textboxwidget")
    local Group=require("ui/widget/verticalgroup")
    local Span=require("ui/widget/verticalspan")
    local Frame=require("ui/widget/container/framecontainer")
    local Font=require("ui/font")
    local Table=require("ui/widget/buttontable")
    local width=c:px(450)
    local title,detail=d.text:match("^([^\n]+)\n+(.*)")
    if not title then title=d.text end
    local label=TextBox:new{text=title,face=Font:getFace("tfont",22*c.scale_font),
        width=width,alignment="center",fgcolor=c.fg,bgcolor=c.sheet}
    local text=Group:new{label}
    if detail and detail~="" then
        table.insert(text,Span:new{width=c:px(13)})
        table.insert(text,TextBox:new{text=detail,face=Font:getFace("cfont",18*c.scale_font),
            width=width,alignment="center",fgcolor=c.low,bgcolor=c.sheet})
    end
    if text:getSize().h>c:px(c.h-226) then text:free() return dialog(d,c) end
    local entries={}
    for i,b in ipairs(buttons[1]) do
        entries[i]={text=b.text,callback=b.callback,height=c:px(38),font_size=18*c.scale_font,
            background=i==2 and c.fg or c.control}
    end
    local controls=Table:new{width=width,buttons={entries},sep_width=c:px(12),show_parent=d}
    local actions=controls.buttons_layout[1]
    for i,button in ipairs(actions) do
        button.frame.radius=math.floor(button.dimen.h/2)
        button.label_widget.fgcolor=i==2 and c.rev or c.fg
    end
    controls.container[2][2].background=c.sheet
    local frame=Frame:new{
        background=c.sheet,radius=c:px(34),bordersize=c:px(1),color=c.line,
        padding=c:px(25),padding_top=c:px(33),padding_bottom=c:px(17),
        Group:new{text,Span:new{width=c:px(20)},controls},
    }
    d.books_actions=actions
    d.text_group=text
    d.movable[1]=frame
    old:free()
end

-- Change only the visual child. InfoMessage retains its timing, activity
-- indicator, gestures, callbacks and MovableContainer. Leave warnings with a
-- special icon, images and explicitly sized / scrollable messages intact.
local function message(d,c)
    local old=d.movable and d.movable[1]
    if not old or d.height or d.width or d.image or d.icon~="notice-info" or d.force_one_line
        or d.monospace_font or type(d.text)~="string" or d.text=="" then return end
    local Frame=require("ui/widget/container/framecontainer")
    local short=not d.text:find("\n") and #d.text<122
    local label=require("ui/widget/textboxwidget"):new{
        text=d.text,face=require("ui/font"):getFace(short and "tfont" or "cfont",19*c.scale_font),
        width=c:px(math.min(476,c.w-126)),alignment=short and "center" or d.alignment,
        lang=d.lang,para_direction_rtl=d.para_direction_rtl,auto_para_direction=d.auto_para_direction,
        fgcolor=c.fg,bgcolor=c.sheet,
    }
    if label:getSize().h>c:px(c.h-140) then label:free() return end
    local frame=Frame:new{
        background=c.sheet,radius=c:px(32),bordersize=c:px(1),color=c.line,padding=c:px(30),label,
    }
    d.movable[1]=frame
    d.books_message=true
    old:free()
end

-- Keep Notification's native stack indices, timeout and tap propagation.
-- Short alerts sit clear of the page number and the library tab bar.
local function notification(d,c)
    if not d.toast or not d._shown_idx or not d[1] or type(d.text)~="string" then return end
    local label=require("ui/widget/textwidget"):new{
        text=d.text,face=require("ui/font"):getFace("cfont",18*c.scale_font),
        max_width=c:px(c.w-110),padding=0,fgcolor=c.rev,
    }
    local frame=require("ui/widget/container/framecontainer"):new{
        background=c.fg,bordersize=0,margin=0,padding=c:px(25),
        padding_top=c:px(14),padding_bottom=c:px(14),label,
    }
    local size=frame:getSize()
    frame.radius=math.floor(math.min(size.w,size.h)/2)
    local top=math.max(c:px(8),c:px(c.h-96)-(size.h+c:px(9))*d._shown_idx)
    local group=require("ui/widget/verticalgroup"):new{
        align="center",
        require("ui/widget/rectspan"):new{width=c:px(c.w),height=top},
        frame,
    }
    local old=d[1]
    d[1]=group
    d.frame=frame
    d.books_toast=true
    old:free()
end

local function keyboard(kb,c)
    local board=kb[1][1]
    board.color=c.control
    board.background=c.control
    for _,row in ipairs(kb.layout or {}) do
        for _,key in ipairs(row) do
            local frame=key[1]
            if frame then
                frame.radius=c:px(9)
                frame.background=c.block
                frame.color=c.block
            end
        end
    end
end

local function hook(name,method,after)
    local ok,cls=pcall(require,"ui/widget/"..name)
    if not ok or type(cls[method])~="function" then return end
    local original=cls[method]
    cls[method]=function(obj,...)
        if name=="inputdialog" and enabled() then Wifi.prepare(obj) end
        if name=="inputtext" and obj.parent and obj.parent.books_fields and obj.idx then
            local c=Canvas.new(nil)
            obj.show_password_toggle=false
            obj.height=c:px(c.h<770 and 25 or 30)
            obj.scroll=true
        end
        if name=="titlebar" and enabled() then Skin.title(obj,Canvas.new(nil)) end
        if name=="virtualkeyboard" and enabled() then
            local c=Canvas.new(nil)
            local parent=obj.inputbox and obj.inputbox.parent
            obj.key_padding=c:px(5)
            if parent and parent.books_fields then
                obj.height=math.min(obj.height,c:px(c.h<770 and 226 or 308))
                if c.h<770 then obj.key_padding=c:px(3) end
            elseif parent and (parent.books_owner or parent.books_sync) then
                -- KOReader normally uses a DPI-dependent height. With large
                -- fonts in landscape this can push the entire title bar away.
                local budget=parent.books_sync and 337 or parent.books_note and 342 or parent.allow_newline and 278 or 205
                local available=math.max(225,math.min(c.h-budget,332))
                obj.height=math.min(obj.height,c:px(available))
                if c.h<770 then obj.key_padding=c:px(3) end
            end
        end
        local result=original(obj,...)
        if enabled() then
            local done,err=pcall(after,obj,Canvas.new(nil))
            if not done then logger.warn("Books: native style",name,err) end
        end
        return result
    end
end

function Style.install(path)
    if Style.active then return end
    Style.active=true
    Skin.icons(path)
    hook("titlebar","init",function() end)
    hook("iconbutton","init",Skin.icon)
    hook("buttontable","init",Skin.table)
    hook("footnotewidget","init",Skin.footnote)
    hook("dictquicklookup","init",Skin.viewer)
    hook("textviewer","init",Skin.viewer)
    hook("keyvaluepage","_populateItems",Skin.values)
    hook("keyvaluepage","init",Skin.report)
    hook("menu","updateItems",Skin.menu)
    require("books/sync")()
    for _,name in ipairs({"buttondialog","multiconfirmbox",
        "spinwidget","doublespinwidget","datetimewidget","buttonselector"}) do hook(name,"init",dialog) end
    hook("networksetting","init",function(d,c) Wifi.network(d,c,path) end)
    hook("inputdialog","init",function(d,c)
        if d.books_wifi_form then Wifi.password(d,c) else dialog(d,c) end
    end)
    hook("infomessage","init",message)
    hook("notification","init",notification)
    hook("confirmbox","init",confirmation)
    hook("virtualkeyboard","addKeys",keyboard)
    hook("inputtext","initTextBox",function(widget,c)
        if widget.parent and widget.parent.books_owner then return end
        local frame=widget._frame_textwidget
        if frame and not widget.for_measurement_only then
            frame.radius=c:px(9)
            frame.color=c.line
            if widget.parent and (widget.parent.books_sync or widget.parent.books_wifi_form) then
                frame.background=c.block
                local box=widget.text_widget
                if box and box._updateLayout then box.bgcolor=c.block box:_updateLayout() end
                if widget.focused then frame.color=c.fg end
            end
        end
    end)
end
return Style
