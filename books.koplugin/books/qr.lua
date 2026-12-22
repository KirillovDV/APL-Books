-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Keep a real white quiet zone, including in night mode. Use the same QR
-- encoder as KOReader and never truncate a long message silently.
local Device=require("device")
local function build(text)
    if not text or #text==0 then return nil,L("Буфер обмена пуст") end
    if #text>2953 then return nil,L("Текст не помещается в QR-код") end
    local ok,grid=require("ffi/qrencode").qrcode(text)
    if not ok then return nil,L("Не удалось создать QR-код") end
    return grid
end
return function(Layer)
function Layer:shareQR(book,excerpt)
    local value=excerpt or book and book.title or Device:hasClipboard() and Device.input.getClipboardText() or ""
    if book and book.author and book.author~="" then value=value.." · "..book.author end
    local grid,error=build(value)
    self:push("qr",{book=book,value=value,grid=grid,error=error,excerpt=excerpt~=nil})
end
Layer.views.qr=function(s,c,f)
    local compact=c.h<770
    local y=s:sheet(c,f,f.book and L("QR-код") or f.excerpt and L("QR-код цитаты") or L("Буфер обмена"),{floating=true,y=c.h-(compact and 568 or 696),
        right=function(x,cy)
            c:circle("edit","edit",x,cy,function()
                s:input(L("Текст QR-кода"),f.value,function(str)
                    f.book=nil f.value=str f.grid,f.error=build(str) s:refresh()
                end,{multiline=true})
            end)
        end})
    local side=compact and 256 or 370
    if f.grid then
        local count=#f.grid
        local cell=math.floor(c:px(side)/(count+8))
        local left=math.floor((s.dimen.w-cell*count)/2)
        local top=c:px(y)+math.floor((c:px(side)-cell*count)/2)
        c:rect((c.w-side)/2,y,side,side,c:shade(255),23)
        local ink=c:shade(0)
        for i,col in ipairs(f.grid) do
            for j,dot in ipairs(col) do
                if dot>=0 then c.bb:paintRect(left+(i-1)*cell,top+(j-1)*cell,cell,cell,ink) end
            end
        end
    else c:empty("qr",f.error,L("Нажми карандаш, чтобы изменить текст."),y+side/2-54) end
    if f.book then
        c:center(f.book.title,c.w/2,y+side+43,c.w-80,26,"display")
        c:center(f.book.author,c.w/2,y+side+80,c.w-80,18,nil,c.low)
    elseif f.grid then c:paragraph(f.value,46,y+side+57,c.w-92,19,nil,c.fg,"center",3) end
    if Device:hasClipboard() then
        c:pill("copy",L("Копировать текст"),37,c.h-94,c.w-74,53,f.value~="" and function()
            Device.input.setClipboardText(f.value)
            s.owner:message(L("Текст скопирован."),2)
        end or nil,{primary=true})
    else c:center(L("Наведи камеру телефона на код"),c.w/2,c.h-64,c.w-98,18,nil,c.low) end
end
end
