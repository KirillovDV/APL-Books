-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Preserve the plugin's live InputText widgets, language auto-fill, focus
-- traversal and every original callback. Books never reads field contents.
local M=require("ui/uimanager")
local Screen=require("device").screen
local Multi=require("ui/widget/multiinputdialog")
local Container=require("ui/widget/container/widgetcontainer")
local Canvas=require("books/canvas")
local Font=require("ui/font")
local Geom=require("ui/geometry")
local pending
local labels={clear=L("Очистить"),browse_models=L("Модели"),test=L("Проверить"),delete=L("Удалить")}

local function actions(d)
    local buttons=d.books_buttons
    local extra={}
    for i=2,#buttons-1 do
        local btn=buttons[i]
        local id=btn.id or "clear"
        extra[#extra+1]={id=id,text=labels[id] or btn.text,
            enabled=not btn.enabled_func or btn.enabled_func(),callback=btn.callback}
    end
    return buttons[1].callback,buttons[#buttons].callback,extra
end
local function field(c,input,x,y)
    local f=input._frame_textwidget
    f.radius=c:px(16)
    f.color=input.focused and c.fg or c.block
    f.background=c.block
    local box=input.text_widget
    if box and box.text_widget then box=box.text_widget end
    if box and box.bgcolor~=c.block then
        box.bgcolor=c.block
        if box._updateLayout then box:_updateLayout() end
    end
    input:paintTo(c.bb,c:px(x),c:px(y))
end

local function paint(d,bb)
    local c=Canvas.new(bb,d.books_fields.owner)
    local small=c.h<770
    local bottom=c.h-(d:isKeyboardVisible() and d._input_widget:getKeyboardDimen().h/c.s or 0)
    local cancel,done,extra=actions(d)
    local h=#extra>0 and (small and 55 or 72) or 0
    local height=small and 66 or 85
    local dy=math.min(small and 75 or 98,(bottom-height-h-5)/#d.input_fields)
    local y=math.min(62,math.max(0,bottom-height-h-dy*#d.input_fields-8))
    c:rect(0,0,c.w,bottom,c.bg)
    if y>=42 then c:status() end
    c:rect(0,y,c.w,bottom-y,c.sheet,38)
    c:rect(0,y+40,c.w,bottom-y-40,c.sheet)
    local center=y+(small and 32 or 39)
    c:circle("cancel","close",48,center,cancel)
    c:center(d.books_fields.kind=="languages" and L("Языки Assistant") or d.title,c.w/2,center,c.w-180,21,"bold")
    c:circle("done","check",c.w-48,center,done,{primary=true})
    local top=y+height
    for i,input in ipairs(d.input_fields) do
        local desc=d.fields[i].description
        local x=(c.w-input:getSize().w/c.s)/2
        c:text(desc,x+6,top+9,c.w-x*2-10,small and 15 or 17,"bold",c.low)
        field(c,input,x,top+(small and 21 or 26))
        top=top+dy
    end
    if #extra>0 then
        local w=(c.w-54-(#extra-1)*12)/#extra
        local by=top+2
        local changed=false
        for i,b in ipairs(extra) do
            c:pill(b.id,b.text,27+(i-1)*(w+12),by,w,small and 43 or 53,b.enabled and b.callback or nil,
                {size=17,color=c.control})
            if d.books_enabled and b.enabled~=d.books_enabled[i].enabled then changed=true end
        end
        -- A keystroke invalidates only its field. State changes of the
        -- actions also need a refresh on a physical e-ink panel.
        if changed then
            M:setDirty(nil,"ui",Geom:new{x=0,y=c:px(by),w=c:px(c.w),h=c:px(54)})
        end
        d.books_enabled=extra
    end
    if d.books_fields.kind=="languages" and bottom-top-h>65 then
        c:paragraph(L("Пустое поле означает язык интерфейса."),36,top+h+37,c.w-72,18,nil,c.low,"center",2)
    end
    d.books_hits=c.hits d.books_s=c.s
    d.dialog_frame.dimen=Screen:getSize()
    -- CopyMultiInputDialog wraps its stock frame *after* Multi.init.
    -- Route gestures only to the fields actually painted in this editor.
    d[1]=d.books_field_container
end
local function tap(d,_,g)
    if not d.books_hits then return true end
    local x,y=g.pos.x/d.books_s,g.pos.y/d.books_s
    for _,b in ipairs(d.books_hits) do
        if x>=b.x and x<b.x+b.w and y>=b.y and y<b.y+b.h then
            if b.tap then b.tap() end
            return true
        end
    end
    if d:isKeyboardVisible() and y<(Screen:getHeight()-d._input_widget:getKeyboardDimen().h)/d.books_s then
        d:onCloseKeyboard()
        M:setDirty(d,"ui")
    end
    return true
end
local function style(d,spec,init,...)
    d.books_fields=spec
    d.books_buttons=d.books_buttons or d.buttons[1]
    d.is_movable=false
    d.covers_fullscreen=true
    local c=Canvas.new(nil,spec.owner)
    d.width=Screen:getWidth()-c:px(15)
    d.input_face=Font:getFace("cfont",c.scale_font*(c.h<770 and 17 or 19))
    for i,f in ipairs(d.fields) do
        f.padding=c:px(c.h<770 and 7 or 10) f.margin=0
        if i==spec.mask then f.text_type="password" end
    end
    init(d,...)
    d.paintTo=paint
    d.onTap=tap
    d.onCloseDialog=function() d.books_buttons[1].callback() return true end
    d.dialog_frame.dimen=Screen:getSize()
    d.books_field_container=Container:new{dimen=Screen:getSize(),unpack(d.input_fields)}
    d.books_enabled=nil
end

return function(A)
local init=Multi.init
function Multi:init(...)
    local spec=self.books_fields or pending
    if not spec then return init(self,...) end
    return style(self,spec,init,...)
end
function A.editor(p,kind,fn,mask)
    local before=pending
    pending={owner=p,kind=kind,mask=mask}
    local ok,result=pcall(fn)
    pending=before
    if not ok then
        p:message(L("Не удалось открыть редактор Assistant."),3)
        return
    end
    return result
end
local Registry=require("core/provider_registry")
local Search=require("core/search_registry")
local settings=require("dialogs/settings_menu")
local providers=Registry.showProviderDialog
local search=Search.showWebSearchDialog
local picker=settings.showProviderDialog
local function active(a)
    local p=a and a.books_owner
    if p and p.ai and not p.dead and not p.detached then return p end
end
function Registry.showProviderDialog(a,...)
    local p=active(a)
    if not p then return providers(a,...) end
    local args,n={...},select("#",...)
    return A.editor(p,"provider",function() return providers(a,unpack(args,1,n)) end,3)
end
function Search.showWebSearchDialog(a,k)
    local p=active(a)
    if not p then return search(a,k) end
    return A.editor(p,"search",function() return search(a,k) end,k~="searxngapi" and 1 or nil)
end
function settings.showProviderDialog(a,done)
    local p=active(a)
    if not p then return picker(a,done) end
    -- Assistant deliberately skips creating its controllers on a fresh
    -- installation with no providers. Finish that same initialization only
    -- after its own form has successfully installed the first provider.
    if not a.assistant_dialog then
        local id=a.config:getActiveProviderId()
        if id then
            local q=a.querier or require("core/querier"):new{assistant=a,settings=a.settings}
            if q:load_model(id) then
                a.querier=q
                a.config:clearLoadError()
                a.assistant_dialog=require("dialogs/dialog"):new(a)
                local hooks=require("core/hooks")
                hooks.syncTranslateOverride(a)
                hooks.setupDictButtons(a)
                if p.document then hooks.rebuildShowOnMainButtons(a) end
            end
        end
    end
    A.attach(p)
    local s=p.layer
    if s and s:f().name=="aiModels" then s:refresh() return end
    A.show(p,"aiModels",{leave=done})
end
local ModelPicker=require("dialogs/model_picker")
local open=ModelPicker.showPickerDialog
function ModelPicker.showPickerDialog(a,models,done,filter,page,selectModel,...)
    local p=active(a)
    if not p or not selectModel then return open(a,models,done,filter,page,selectModel,...) end
    -- Provider setup uses an independent picker with a callback into
    -- the original form. Discard connection-specific arguments here.
    local nested=A.window(p,"aiModelList",{models=models,search=filter,page=page,
        selection=selectModel,leave=done})
    M:show(nested,"ui")
end
end
