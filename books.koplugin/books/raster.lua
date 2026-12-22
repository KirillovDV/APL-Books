-- SPDX-License-Identifier: AGPL-3.0-or-later
-- KOReader's C blitter falls back to Lua when the target alone has software
-- inversion. A non-owning view lets us use the existing C operations without
-- touching the display's flags. No direct framebuffer or driver calls.
local BB=require("ffi/blitbuffer")
local Screen=require("device").screen
local Raster={}

local function rawView(bb)
    if bb:getInverse()~=1 or bb:getType()~=BB.TYPE_BB8 or not BB:getUseCBB() then return end
    local raw=bb:viewport(0,0,bb:getWidth(),bb:getHeight())
    raw:setInverse(0)
    return raw
end

function Raster.shade(bb,x,y,w,h,white,opacity)
    if w<=0 or h<=0 then return end
    local raw=rawView(bb)
    if raw then bb,white=raw,not white end
    if white then bb:lightenRect(x,y,w,h,opacity) else bb:darkenRect(x,y,w,h,opacity) end
end

function Raster.attach(p)
    local doc=p.document
    if not p.ui.rolling or not doc.drawCurrentView then return end
    local original=doc.drawCurrentView
    local function draw(d,bb,x,y,rect,pos)
        local raw=not p.dead and not p.detached and bb==Screen.bb and not d.render_color and rawView(bb)
        if not raw then return original(d,bb,x,y,rect,pos) end
        -- CRE blits exactly this rectangle both on cache hits and on new
        -- pages. Invert that copy before ReaderView draws notes or controls.
        original(d,raw,x,y,rect,pos)
        raw:invertRect(x,y,rect.w,rect.h)
    end
    doc.drawCurrentView=draw
    p.restore_raster=function()
        if doc.drawCurrentView==draw then doc.drawCurrentView=original end
    end
end
return Raster
