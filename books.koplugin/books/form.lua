-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Keep InputDialog's real text editing, clipboard, cursor, IME and hardware
-- keyboard behavior. Only the surrounding sheet is Books-specific.
local InputDialog=require("ui/widget/inputdialog")
local Device=require("device")
local Screen=Device.screen
local M=require("ui/uimanager")
local Geom=require("ui/geometry")
local Canvas=require("books/canvas")
local Form=InputDialog:extend{is_movable=false,deny_keyboard_hiding=true}
function Form:init()
    local scale=math.min(Screen:getWidth(),Screen:getHeight())/636
    self.width=Screen:getWidth()
    self.text_width=self.width-math.floor(scale*(self.books_chat and 198 or 78))
    self.input_margin=0
    self.input_padding=math.floor(scale*13)
    self.border_size=0
    local compact=Screen:getHeight()/scale<770
    self.text_height=math.floor(scale*(self.allow_newline and (compact and 68 or 120) or 34))
    if self.books_chat then self.text_height=math.floor(scale*(compact and 45 or 79)) end
    InputDialog.init(self)
    self[1]=self._input_widget
    self.dialog_frame.dimen=Screen:getSize()
end
function Form:paintTo(bb)
    local c=Canvas.new(bb,self.books_owner)
    local input=self._input_widget
    local h=input:getSize().h
    local bottom=Screen:getHeight()-(self:isKeyboardVisible() and input:getKeyboardDimen().h or 0)
    if self.books_chat then return self.books_chat(self,c,input,bottom,h) end
    local note=self.books_note
    local top=bottom-h-c:px(note and 227 or 127)
    local y=top/c.s
    self.dialog_frame.dimen=Geom:new{x=0,y=top,w=Screen:getWidth(),h=bottom-top}
    c:rect(0,y,c.w,c.h-y,c.sheet,42)
    c:rect(0,y+49,c.w,c.h-y-49,c.sheet)
    c:circle("cancel","close",47,y+39,self.books_cancel or function() M:close(self) end)
    c:center(note and L("Заметка") or self.title,c.w/2,y+39,c.w-158,21,"bold")
    if note then
        c:text(note.text or "",25,y+116,c.w-50,21,"serif")
        c:hit("paste",18,y+83,c.w-36,57,self.books_paste)
        local cy=(bottom-58*c.s)/c.s
        c:icon("doc",41,cy,20)
        c:text(L("Вставить цитату"),61,cy,228,17)
        c:hit("pasteQuote",19,cy-27,270,54,self.books_paste)
        if note.note then
            c:icon("trash",c.w-217,cy,20)
            c:text(L("Удалить заметку"),c.w-197,cy,184,17)
            c:hit("deleteNote",c.w-250,cy-26,236,52,function()
                self:setInputText("") self.books_confirm()
            end)
        end
    end
    c:circle("save","check",c.w-47,y+39,self.books_confirm,{primary=true})
    local frame=input._frame_textwidget
    frame.background=c.control frame.color=c.control frame.radius=c:px(22)
    local box=input.text_widget
    if box and box.text_widget then box=box.text_widget end
    if box and box.bgcolor~=c.control then
        box.bgcolor=c.control
        if box._updateLayout then box:_updateLayout() end
    end
    input:paintTo(bb,math.floor((Screen:getWidth()-input:getSize().w)/2),top+c:px(note and 149 or 85))
    self.books_hits=c.hits self.books_s=c.s
end
function Form:onTap(_,g)
    if not self.books_hits then return true end
    local x,y=g.pos.x/self.books_s,g.pos.y/self.books_s
    for _,b in ipairs(self.books_hits) do
        if x>=b.x and x<=b.x+b.w and y>=b.y and y<=b.y+b.h then
            b.tap()
            return true
        end
    end
    if g.pos.y<self.dialog_frame.dimen.y then
        if self.books_cancel then self.books_cancel() else M:close(self) end
    end
    return true
end
function Form:onShow()
    M:setDirty(self,"ui")
end
function Form:onCloseWidget()
    InputDialog.onCloseWidget(self)
    M:setDirty(nil,"ui")
end
-- Let ReaderBookmark build its form and keep its own Save/Paste/Cancel
-- functions (including PDF annotations, counters and cancel rollback).
-- Only adapt the matching dialog while its synchronous constructor runs.
local pending
local hooked=false
function Form.attachNote(owner)
    local bm=owner.ui.bookmark
    if not bm then return end
    if not hooked then
        hooked=true
        local init=InputDialog.init
        InputDialog.init=function(d,...)
            local row=d.buttons and d.buttons[1]
            if not pending or d.books_owner or not row or #row~=3 or not d.allow_newline
                or row[1].id~="close" or not row[3].is_enter_default then return init(d,...) end
            d.books_owner=pending.owner
            d.books_note=pending.item
            d.books_cancel=row[1].callback
            d.books_paste=row[2].callback
            d.books_confirm=row[3].callback
            d.use_available_height=false
            d.add_scroll_buttons=false
            d.is_movable=false
            d.deny_keyboard_hiding=true
            d.onCloseDialog=function() d.books_cancel() return true end
            for _,m in ipairs({"init","paintTo","onTap","onShow","onCloseWidget"}) do d[m]=Form[m] end
            d:init()
        end
    end
    local set=bm.setBookmarkNote
    bm.setBookmarkNote=function(self,index,...)
        if type(index)~="number" or self.bookmark_menu or not owner:get("style",true) or not owner:get("reader",true) then
            return set(self,index,...)
        end
        pending={owner=owner,item=owner.ui.annotation.annotations[index]}
        local ok,err=pcall(set,self,index,...)
        pending=nil
        if not ok then error(err) end
    end
end
return Form
