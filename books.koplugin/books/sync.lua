-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Reorganize only KOSync's two-field login. Account data and validation stay
-- inside its original MultiInputDialog. Do not copy or read field values.
local M=require("ui/uimanager")
local Canvas=require("books/canvas")
local Dialog=require("ui/widget/multiinputdialog")
local Font=require("ui/font")
local Text=require("ui/widget/textwidget")
local Frame=require("ui/widget/container/framecontainer")
local Buttons=require("ui/widget/buttontable")
local Group=require("ui/widget/verticalgroup")
local Span=require("ui/widget/verticalspan")
local logger=require("logger")

local function matches(d)
    local reader=package.loaded["apps/reader/readerui"]
    local ui=reader and reader.instance
    local sync=ui and ui.kosync
    local fields=d.fields
    local row=d.buttons and d.buttons[1]
    return sync and ui.books and ui.books:get("style",true) and sync.title and sync.title==d.title
        and not d._added_widgets and fields and #fields==2 and fields[2].text_type=="password"
        and row and #row==3 and row[1].id=="close" and row[2].callback and row[3].callback
        and (d.books_sync or fields[1].hint=="username" and fields[2].hint=="password")
end

local function layout(d,c)
    local options=d.buttons[1]
    local width=math.floor(d.width*.9)
    local compact=c.h<770
    local gap=compact and 5 or 10
    local function span(n) return Span:new{width=c:px(n)} end
    local function buttonSet(items)
        for _,it in ipairs(items) do
            it.height=c:px(compact and 26 or 34)
            it.font_size=17*c.scale_font
        end
        local t=Buttons:new{width=width,buttons={items},sep_width=c:px(10),show_parent=d}
        t.container[2][2].background=c.sheet
        for _,button in ipairs(t.buttons_layout[1]) do
            button.frame.radius=math.floor(button.dimen.h/2)
        end
        return t
    end
    local function submit()
        -- Call exactly the chosen KOSync action, including its validation,
        -- cancellation, network policy and persistence implementation.
        options[d.books_register and 3 or 2].callback()
    end
    local buttons=buttonSet({
        {id="close",text=L("Отмена"),callback=options[1].callback,background=c.control,width=c:px(153)},
        {id="submit",text=L("Войти"),callback=submit,background=c.fg},
    })
    local enter=buttons:getButtonById("submit")
    local tabs
    local function selectMode(register)
        d.books_register=register
        for i,b in ipairs(tabs.buttons_layout[1]) do
            local chosen=register and i==2 or not register and i==1
            b.frame.radius=math.floor(b.dimen.h/2)
            b.frame.background=chosen and c.sel or c.block
            b.frame.color=b.frame.background
            b.label_widget.fgcolor=chosen and c.fg or c.low
        end
        enter:setText(register and L("Зарегистрироваться") or L("Войти"),enter.width)
        enter.label_widget.fgcolor=c.rev
        M:setDirty(d,"ui",d.dialog_frame.dimen)
    end
    tabs=buttonSet({
        {text=L("Вход"),callback=function() selectMode(false) end,background=c.sel},
        {text=L("Регистрация"),callback=function() selectMode(true) end,background=c.block},
    })
    local group=Group:new{
        align="center",span(gap*2),
        Text:new{text="KOReader Sync",face=Font:getFace("tfont",22*c.scale_font),fgcolor=c.fg},
        span(gap),tabs,span(gap),
    }
    local focus={}
    for _,field in ipairs(d.input_fields) do
        local toggle=field:getPasswordToggleWidget()
        if toggle and toggle._frame then toggle._frame.background=c.sheet end
        for _,widget in ipairs(field:getFocusableWidgets()) do
            table.insert(focus,{widget})
            table.insert(group,widget)
            table.insert(group,span(gap))
        end
    end
    table.insert(group,buttons)
    table.insert(group,span(gap*2))
    local frame=Frame:new{
        background=c.sheet,color=c.line,radius=c:px(33),bordersize=c:px(1),
        padding=0,padding_left=c:px(24),padding_right=c:px(24),group,
    }
    local size=frame:getSize()
    if size.h>d[1].dimen.h or size.w>d[1].dimen.w then return end
    table.insert(focus,tabs.buttons_layout[1])
    table.insert(focus,buttons.buttons_layout[1])
    local oldTitle,oldButtons=d.title_bar,d.button_table
    d[1][1]=frame
    d.dialog_frame=frame
    d.books_tabs=tabs
    d.button_table=buttons
    d.layout=focus
    selectMode(d.books_register or false)
    oldTitle:free()
    oldButtons:free()
end

return function()
    local init=Dialog.init
    Dialog.init=function(d,...)
        if not matches(d) then return init(d,...) end
        d.books_sync=true
        d.fields[1].hint=L("Имя пользователя")
        d.fields[2].hint=L("Пароль")
        local c=Canvas.new(nil)
        d.width=c:px(560)
        d.input_face=Font:getFace("cfont",19*c.scale_font)
        init(d,...)
        local ok,err=pcall(layout,d,c)
        if not ok then logger.warn("Books: KOSync layout",err) end
    end
end
