-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Layout coordinates match the 636 × 848 design. Only this file converts them
-- to panel pixels. KOReader performs the final night inversion itself.
local BB = require("ffi/blitbuffer")
local Screen = require("device").screen
local Font = require("ui/font")
local Text = require("ui/widget/textwidget")
local Render = require("ui/renderimage")
local logger = require("logger")
local floor, min, max = math.floor, math.min, math.max
local Canvas = {}
Canvas.__index = Canvas
local colors, icons, icon_order = {}, {}, {}
local function round(x) return floor(x + 0.5) end
local function gray(n)
    if not colors[n] then colors[n] = BB.Color8(n) end
    return colors[n]
end
-- Optical values are specified in the *displayed* space.
local day = {bg=255, fg=17, low=82, sheet=242, block=255, line=204, control=230,
    sel=204, rev=255, disabled=135, glass=238, veil=213, pop=234, strong=206}
local night = {bg=0, fg=255, low=187, sheet=34, block=48, line=85, control=68,
    sel=77, rev=17, disabled=145, glass=54, veil=15, pop=68, strong=107}
local faces = { body="cfont", bold="tfont", serif="NotoSerif-Regular.ttf",
    display="NotoSerif-Bold.ttf", reading="FreeSerif.ttf" }

function Canvas.new(bb, owner)
    local w,h = Screen:getWidth(),Screen:getHeight()
    local scale = min(w,h) / 636
    local night_mode = G_reader_settings:isTrue("night_mode")
    local c = setmetatable({ bb=bb, owner=owner, s=scale, w=round(w/scale), h=round(h/scale),
        night=night_mode, hits={}, scale_font=1000 * scale / Screen:scaleBySize(1000) }, Canvas)
    for key,val in pairs(night_mode and night or day) do c[key]=c:shade(val) end
    if G_reader_settings:readSetting("books_ui",{}).contrast then
        c.fg=c:shade(night_mode and 255 or 0)
        c.low=c:shade(night_mode and 230 or 30)
        c.line=c:shade(night_mode and 154 or 107)
        c.control=c:shade(night_mode and 78 or 208)
    end
    return c
end

function Canvas:shade(value) return gray(self.night and (255-value) or value) end
function Canvas:px(n) return round(n*self.s) end
function Canvas:rect(x,y,w,h,color,r)
    if w<=0 or h<=0 then return end
    local left,top = self:px(x),self:px(y)
    local width,height = self:px(x+w)-left, self:px(y+h)-top
    if width<1 or height<1 then return end
    self.bb:paintRoundedRect(left, top, width, height, color or self.fg,
        min(self:px(r or 0),floor(width/2),floor(height/2)))
end
function Canvas:border(x,y,w,h,color,r,thickness)
    self.bb:paintBorder(self:px(x),self:px(y),self:px(w),self:px(h),max(1,self:px(thickness or 1)),
        color or self.line,self:px(r or 0),true)
end
function Canvas:disc(x,y,d,color)
    self:rect(x-d/2,y-d/2,d,d,color,d/2)
end
function Canvas:rule(x,y,w) self:rect(x,y,w,1,self.line) end
function Canvas:bar(x,y,w,h,ratio,track,ink)
    self:rect(x,y,w,h,track or self.line,h/2)
    self:rect(x,y,w*min(1,max(0,ratio or 0)),h,ink or self.fg,h/2)
end

-- The TextWidget owns its shaping buffer, and gets freed immediately after use.
-- Font:getFace caches the actual font. Clipping is always done by the shaper.
function Canvas:text(value,x,cy,w,size,face,color,align)
    if value==nil or value=="" or w<1 then return 0 end
    local str = tostring(value):gsub("[%c]+"," ")
    local font = type(face)=="table" and face or Font:getFace(faces[face or "body"] or face, (size or 20)*self.scale_font)
    local widget = Text:new{
        text=str, face=font or Font:getFace("cfont",size or 20), padding=0,
        fgcolor=color or self.fg, max_width=self:px(w),
    }
    local box = widget:getSize()
    local left = self:px(x)
    if align=="center" then left=left+floor((self:px(w)-box.w)/2)
    elseif align=="right" then left=left+self:px(w)-box.w end
    widget:paintTo(self.bb,left,self:px(cy)-floor(box.h/2))
    widget:free()
    return box.w/self.s
end
-- Ask the same shaping engine that paints the row where it fits. Never
-- split Cyrillic or combined glyphs by byte count.
function Canvas:wrap(value,w,size,face,limit)
    local str=tostring(value or ""):gsub("[%c]+"," ")
    local lines={}
    if w<2 then return lines end
    while #lines<(limit or 2)-1 and str~="" do
        local font=type(face)=="table" and face or Font:getFace(faces[face or "body"] or face,size*self.scale_font)
        local widget=Text:new{text=str,face=font,padding=0,max_width=self:px(w),truncate_with_ellipsis=false}
        local fitted=widget:getFittedText()
        widget:free()
        if not fitted or fitted=="" or #fitted>=#str then break end
        local word=fitted:match("^(.+)%s+%S*$")
        if word and #word>#fitted*.45 and not str:sub(#fitted+1):match("^%s") then fitted=word end
        lines[#lines+1]=fitted:gsub("%s+$","")
        str=str:sub(#fitted+1):gsub("^%s+","")
    end
    lines[#lines+1]=str
    return lines
end
function Canvas:paragraph(value,x,cy,w,size,face,ink,align,limit)
    local lines=self:wrap(value,w,size,face,limit)
    local width,dy=0,size*1.22
    for i,line in ipairs(lines) do
        local tw=self:text(line,x,cy+(i-(#lines+1)/2)*dy,w,size,face,ink,align)
        width=max(tw,width)
    end
    return width,#lines
end
function Canvas:center(str,cx,cy,w,size,face,ink)
    return self:text(str,cx-w/2,cy,w,size,face,ink,"center")
end

-- Straight-alpha NanoSVG icons are cached by size. A fixed bound avoids
-- retaining an icon set for each rotation, DPI or window size.
function Canvas:icon(key,x,y,size,reverse,solid)
    if not key then return end
    if key=="aa" then
        self:center(L("Аа"),x,y,size*1.35,size*.87,"bold",reverse and self.rev or self.fg)
        return
    end
    local d = self:px(size or 24)
    local name = key..(solid and "-fill" or "")
    local id = name..":"..d..(reverse and "r" or "")
    local icon = icons[id]
    if icon==nil then
        local path=self.owner.path.."/icons/"..name..".svg"
        icon = Render:renderSVGImageFileWithNanoSVG(path,d,d)
        if not icon then
            logger.warn("Books: missing icon",name)
            icons[id]=false
            return
        end
        if reverse then icon:invertRect(0,0,d,d) end
        if #icon_order>=96 then
            local old=table.remove(icon_order,1)
            icons[old]:free()
            icons[old]=nil
        end
        icons[id]=icon
        icon_order[#icon_order+1]=id
    end
    if icon then self.bb:alphablitFrom(icon,self:px(x-size/2),self:px(y-size/2),0,0,d,d) end
end

function Canvas:hit(id,x,y,w,h,tap,hold,drag)
    local t={id=id,x=x,y=y,w=w,h=h,tap=tap,hold=hold,drag=drag}
    self.hits[#self.hits+1]=t
    return t
end
function Canvas:circle(id,icon,cx,cy,fn,opts)
    opts=opts or {}
    local d=opts.d or 50
    self:disc(cx,cy,d,opts.color or (opts.primary and self.fg or self.control))
    if opts.text then
        self:center(opts.text,cx,cy,d-5,opts.size or 18,"bold",opts.primary and self.rev or self.fg)
    else
        self:icon(icon,cx,cy,opts.size or 25,opts.primary,opts.solid)
    end
    self:hit(id,cx-d/2,cy-d/2,d,d,fn,opts.hold)
end
function Canvas:pill(id,label,x,y,w,h,fn,opts)
    opts=opts or {}
    self:rect(x,y,w,h,opts.color or (opts.primary and self.fg or self.control),h/2)
    local pad=opts.icon and 29 or 0
    -- Use the width of the shaped label, including mixed Latin / Cyrillic.
    local width=self:center(label,x+w/2+pad/2,y+h/2,w-16-pad,opts.size or 19,"bold",
        not fn and self.disabled or opts.primary and self.rev or self.fg)
    if opts.icon then self:icon(opts.icon,x+w/2-width/2-5,y+h/2,22,opts.primary) end
    self:hit(id,x,y,w,h,fn,opts.hold)
end
function Canvas:switch(x,cy,on,disabled)
    self:rect(x,cy-16,52,32,on and self.fg or self:shade(140),16)
    self:disc(x+(on and 36 or 16),cy,26,on and self.rev or self:shade(disabled and 190 or 255))
end
function Canvas:status(left,cy,right,size,header)
    left,cy,right,size=left or 31,cy or 23,right or self.w-31,size or 17
    if not header or header.clock==1 then
        local clock=G_reader_settings:isTrue("twelve_hour_clock") and "%I:%M %p" or "%H:%M"
        self:text(os.date(clock):gsub("^0",""),left,cy,118,size,"bold")
    end
    local dev=require("device")
    if dev:hasBattery() and (not header or header.battery==1) then
        local power=dev:getPowerDevice()
        local cap=math.max(0,math.min(100,tonumber(power:getCapacity()) or 0))
        local bw=size*1.5
        self:border(right-bw,cy-size*.34,bw-3,size*.68,self.fg,3,1.35)
        self:rect(right-1.3,cy-2.2,1.9,4.4,self.fg,1)
        self:rect(right-bw+2.5,cy-size*.34+2.5,(bw-8)*cap/100,size*.68-5,self.fg,1)
        if not header then
            self:text(cap.."%",right-bw-78,cy,71,size,"bold",nil,"right")
            right=right-bw-66
        else right=right-bw-19 end
    end
    if self.owner:isWifiConnected() then self:icon("wifiOn",right-7,cy,size+3) end
end
function Canvas:empty(icon,title,detail,y)
    y=y or self.h*.43
    self:icon(icon,self.w/2,y,48)
    self:center(title,self.w/2,y+60,self.w-70,25,"bold")
    self:center(detail,self.w/2,y+99,self.w-56,18,nil,self.low)
end
function Canvas:ring(x,y,r,progress)
    self:disc(x,y,2*r,self.line)
    local steps=math.floor(180*min(1,max(0,progress)))
    for i=0,steps-1 do
        local a=i*math.pi/90
        self:disc(x+(r-2.5)*math.sin(a),y-(r-2.5)*math.cos(a),5,self.fg)
    end
    self:disc(x,y,2*r-10,self.bg)
end
return Canvas
