-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Numeric controls use the engine's own limits and steps. Do not reflow a
-- document while the finger is moving, only commit on explicit Apply.
local Dialog=require("ui/widget/configdialog")
local min,max,floor=math.min,math.max,math.floor
local function clamp(v,a,b) return max(a,min(b,v)) end
local function formatted(r)
    local v=r.values and r.values[r.value+r.shift] or r.value
    local text=r.precision and string.format(r.precision,v) or tostring(v)
    return text..(r.unit or "")
end
local function property(s,name)
    local o=s:optionByName(name)
    local key=s.ui.config.options.prefix.."_"..name
    local default=G_reader_settings:readSetting(key)
    if default==nil and o then default=o.default_value end
    return key,default
end
local function spec(p,key,current,default,values)
    local shift=p.value_table_shift or 0
    local tab=p.value_table
    local step=p[key.."_step"] or 1
    local lo=tab and 1-shift or p[key.."_min"] or values[1]
    local hi=tab and #tab-shift or p[key.."_max"] or values[#values]
    local large=p[key.."_hold_step"] or (#values>1 and type(values[1])=="number" and values[2]-values[1]) or step*5
    return {value=current or default or lo,default=default,lo=lo,hi=hi,step=step,large=large,
        shift=shift,values=tab,unit=p.unit,precision=p.precision}
end

return function(Layer)
function Layer:valueBar(c,r,y,suffix)
    suffix=suffix or ""
    local left,w=77,c.w-154
    local function thumb()
        return clamp(r.position or (r.value-r.lo)/max(.00001,r.hi-r.lo),0,1)
    end
    local function paint(c)
        c:rect(c.w/2-156,y-32,312,64,c.sheet)
        c:center(formatted(r),c.w/2,y,302,32,"display")
        local ratio=thumb()
        c:rect(left-20,y+47,w+40,40,c.sheet)
        c:bar(left,y+64,w,6,ratio,c.line,c.fg)
        c:disc(left+w*ratio,y+67,29,c.fg)
    end
    local function move(value,position)
        value=clamp(value,r.lo,r.hi)
        if r.value==value and r.position==position then return end
        local previous,old=thumb(),formatted(r)
        r.value,r.position=value,position
        self:track(left,y+67,w,previous,thumb(),17,paint)
        if old~=formatted(r) then self:patch(c.w/2-158,y-34,316,68,paint) end
    end
    local function inc(delta,large) move(r.value+delta*(large and r.large or r.step)) end
    local function change(tx,_,release)
        local pct=clamp((tx-left)/w,0,1)
        local n=floor(pct*(r.hi-r.lo)/r.step+.5)
        move(pct==1 and r.hi or r.lo+n*r.step,not release and pct or nil)
    end
    c:circle("less"..suffix,"minus",c.w/2-201,y,function() inc(-1) end,{hold=function() inc(-1,true) end})
    c:circle("more"..suffix,"plus",c.w/2+201,y,function() inc(1) end,{hold=function() inc(1,true) end})
    paint(c)
    c:hit("scale"..suffix,52,y+40,c.w-104,54,function(x) change(x,nil,true) end,nil,change)
    return inc
end

function Layer:precise(o,label)
    local p=o.more_options_param or {}
    local name=p.name or o.name
    local conf=self.ui.config.configurable
    local key,def=property(self,name)
    local f={name_key=name,option=o,title=p.name_text or label,params=p,units={},keys={key},event=p.event or o.event}
    local values=o.values or o.args or {}
    if p.left_min then
        local current=conf[name] or {}
        for i,side in ipairs({"left","right"}) do
            local current_value=current[i]
            local default=type(def)=="table" and def[i] or nil
            if p.names then
                f.keys[i],default=property(self,p.names[i])
                current_value=conf[p.names[i]]
            end
            local r=spec(p,side,current_value,default,values)
            r.text=p[side.."_text"] or (i==1 and L("Слева") or L("Справа"))
            f.units[i]=r
        end
    else
        f.units[1]=spec(p,"value",conf[name],def,values)
    end
    return self:push("precise",f)
end

Layer.views.precise=function(s,c,f)
    local two=#f.units==2
    local params=f.params
    local other=params.other_button
    local y=s:sheet(c,f,f.title,{floating=true,y=c.h-(two and 597 or other and 505 or 441),
        right=function(x,cy)
            if params.info_text or f.option.help_text then c:circle("help","info",x,cy,function()
                s.owner:message(params.info_text or f.option.help_text)
            end) end
        end})
    for i,r in ipairs(f.units) do
        local center=y+(two and 61 or 43)+(i-1)*155
        if r.text then c:center(r.text,c.w/2,center-45,423,17,nil,c.low) end
        local inc=s:valueBar(c,r,center,two and tostring(i) or "")
        if i==1 then f.navigate=inc end
    end
    local function value()
        return two and {f.units[1].value,f.units[2].value} or f.units[1].value
    end
    local function defaults()
        for _,unit in ipairs(f.units) do if unit.default~=nil then unit.value=unit.default unit.position=nil end end
        s:refresh()
    end
    local function saveDefault()
        s:confirm(L("Сохранить по умолчанию?"),L("Для новых книг с этим движком."),L("Сохранить"),function()
            if params.names then
                for i,key in ipairs(f.keys) do G_reader_settings:saveSetting(key,f.units[i].value) end
            else G_reader_settings:saveSetting(f.keys[1],value()) end
            for _,unit in ipairs(f.units) do unit.default=unit.value end
            s:refresh()
        end)
    end
    if other then
        c:pill("otherValue",other.text,46,c.h-230,c.w-92,47,function()
            local opt=s:optionByName(other.other_option)
            if opt then s:back() s:precise(opt,other.text) end
        end)
    end
    c:pill("default",L("Сбросить"),46,c.h-159,c.w/2-54,50,defaults)
    c:pill("makeDefault",L("По умолчанию"),c.w/2+8,c.h-159,c.w/2-54,50,saveDefault)
    c:pill("save",L("Применить"),46,c.h-93,c.w-92,55,function()
        local v=value()
        local bridge={ui=s.ui}
        s:back()
        if params.names then
            for i,name in ipairs(params.names) do Dialog.onConfigChoice(bridge,name,v[i]) end
        else Dialog.onConfigChoice(bridge,f.name_key,v) end
        if f.event then Dialog.onConfigEvent(bridge,f.event,v) end
        if not s.closed then s:refresh() end
    end,{primary=true})
end
end
