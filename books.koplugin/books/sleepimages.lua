-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The writable album is independent of the plugin installation. Previewing
-- an image never advances the sequence used for the next real suspend.
local BB=require("ffi/blitbuffer")
local Device=require("device")
local Registry=require("document/documentregistry")
local Render=require("ui/renderimage")
local Screensaver=require("ui/screensaver")
local lfs=require("libs/libkoreader-lfs")
local util=require("util")
local ffiUtil=require("ffi/util")
local min,max,floor=math.min,math.max,math.floor
local Images={}
local data=require("datastorage"):getFullDataDir()
Images.default=(ffiUtil.realpath(data) or data).."/screensaver"
local originals={"01-Lighthouse.png","02-Window.png","03-Pines.png"}

function Images.missing()
    for _,name in ipairs(originals) do
        if not lfs.symlinkattributes(Images.default.."/"..name) then return true end
    end
end
function Images.restore(p)
    local dir=Images.default
    if lfs.symlinkattributes(dir,"mode")~="directory" and not lfs.mkdir(dir) then return false end
    for _,name in ipairs(originals) do
        local from,to=p.path.."/wallpapers/"..name,dir.."/"..name
        if not lfs.symlinkattributes(to) then
            local size=lfs.attributes(from,"size")
            local tmp=to..".part"
            if not size or lfs.symlinkattributes(tmp) then return false end
            if ffiUtil.copyFile(from,tmp) or lfs.attributes(tmp,"size")~=size or
                    lfs.symlinkattributes(to) or not os.rename(tmp,to) then
                os.remove(tmp)
                return false
            end
        end
    end
    p:save("sleepSeeded",true)
    return true
end
function Images.prepare(p)
    local dir=Images.default
    if lfs.symlinkattributes(dir,"mode")=="directory" then return true end
    if not lfs.mkdir(dir) then return false end
    -- Seed only a freshly-created directory. Existing folders, even
    -- empty ones, are never modified without an explicit Restore.
    return p:get("sleepSeeded",false) or Images.restore(p)
end
function Images.folder(p)
    return p:get("sleepFolder",Images.default)
end
function Images.files(p)
    local folder=Images.folder(p)
    local files={}
    local locked=G_reader_settings:isTrue("lock_home_folder") and folder~=Images.default
    if lfs.symlinkattributes(folder,"mode")~="directory" or locked and not p:catalog():allowed(folder) then return files end
    util.findFiles(folder,function(path,name,attr)
        if name:sub(1,1)~="." and Registry:isImageFile(path) and attr.size>1
            and lfs.symlinkattributes(path,"mode")=="file" and (not locked or p:catalog():allowed(path)) then
            files[#files+1]=path
        end
    end,false,G_reader_settings:readSetting("screensaver_max_files",256))
    table.sort(files,require("sort").natsort_cmp())
    return files
end

-- Enforce the current document's exclusions for previews as well as sleep.
-- Never open lastfile from the library to retrieve the last reader's cover.
function Images.cover(p)
    local ui=p.ui
    if not ui.document or not ui.bookinfo or not ui.doc_settings or Screensaver.isExcluded(ui) then return end
    local summary=ui.doc_settings:readSetting("summary",{})
    if summary.status=="complete" and G_reader_settings:isTrue("screensaver_exclude_finished_books") or
       summary.status=="abandoned" and G_reader_settings:isTrue("screensaver_exclude_on_hold_books") then return end
    local ok,src=pcall(ui.bookinfo.getCoverImage,ui.bookinfo,ui.document,ui.document.file)
    if ok then return src end
end

-- Crop the source before scaling. A panorama never allocates a giant
-- intermediate surface, and MuPDF accepts the original row stride.
local function resize(src,w,h,contain,straight)
    local sw,sh=src:getWidth(),src:getHeight()
    local input=src
    local dw,dh=w,h
    if contain then
        local scale=min(w/sw,h/sh)
        dw,dh=max(1,floor(sw*scale+.5)),max(1,floor(sh*scale+.5))
    else
        local cw=min(sw,max(1,floor(sh*w/h+.5)))
        local ch=min(sh,max(1,floor(sw*h/w+.5)))
        if cw<sw or ch<sh then
            input=src:viewport(floor((sw-cw)/2),floor((sh-ch)/2),cw,ch)
        end
    end
    local scaled=Render:scaleBlitBuffer(input,dw,dh,false)
    local frame=BB.new(w,h,Device.screen.bb:getType())
    local paper=BB.COLOR_WHITE
    if contain and (dw<w or dh<h) then
        -- A flat-coloured book jacket can extend to the edge naturally.
        -- Leave irregular, illustrated edges and transparent artwork on white.
        local kind=src:getType()
        if kind~=BB.TYPE_BB8A and kind~=BB.TYPE_BBRGB32 then
            local a,b=src:getPixel(0,0):getColor8().a,src:getPixel(sw-1,0):getColor8().a
            local c,d=src:getPixel(0,sh-1):getColor8().a,src:getPixel(sw-1,sh-1):getColor8().a
            if max(a,b,c,d)-min(a,b,c,d)<=16 then paper=BB.Color8(floor((a+b+c+d)/4+.5)) end
        end
    end
    frame:fill(paper)
    local x,y=floor((w-dw)/2),floor((h-dh)/2)
    local kind=scaled:getType()
    if kind==BB.TYPE_BB8A or kind==BB.TYPE_BBRGB32 then
        if straight then frame:alphablitFrom(scaled,x,y,0,0,dw,dh)
        else frame:pmulalphablitFrom(scaled,x,y,0,0,dw,dh) end
    else frame:blitFrom(scaled,x,y,0,0,dw,dh) end
    if scaled~=input then scaled:free() end
    return frame
end
function Images.frame(src,w,h,contain,straight)
    if not src then return end
    local ok,frame=pcall(resize,src,w,h,contain,straight)
    src:free()
    if ok then return frame end
end
local function read(path,w,h)
    local ok,src,straight
    if util.getFileNameSuffix(path):lower()=="svg" then
        ok,src,straight=pcall(Render.renderSVGImageFile,Render,path,nil,nil,1)
    else ok,src=pcall(Render.renderImageFile,Render,path,false) end
    if ok then return Images.frame(src,w,h,false,straight) end
end
function Images.fromFolder(files,w,h,index,step,avoid)
    for n=0,#files-1 do
        local i=((index or 1)-1+n*(step or 1))%#files+1
        if i~=avoid then
            local frame=read(files[i],w,h)
            if frame then return frame,i end
        end
    end
    if avoid then return read(files[avoid],w,h),avoid end
end
function Images.blank(p,w,h)
    local frame=BB.new(w,h,Device.screen.bb:getType())
    frame:fill(BB.COLOR_WHITE)
    local size=floor(min(w,h)*.14)
    local icon=Render:renderSVGImageFileWithNanoSVG(p.path.."/icons/moon-fill.svg",size,size)
    if icon then
        frame:alphablitFrom(icon,floor((w-size)/2),floor((h-size)/2),0,0,size,size)
        icon:free()
    end
    return frame
end
function Images.sleep(p,mode,w,h)
    if mode=="cover" then
        local frame=Images.frame(Images.cover(p),w,h,p:get("sleepFit",false))
        if frame then return frame,"cover" end
    end
    local files=Images.files(p)
    if #files>0 then
        local last=p:get("sleepLast")
        local prev
        for i,path in ipairs(files) do if path==last then prev=i break end end
        local start=(prev or 0)%#files+1
        if p:get("sleepShuffle",false) and #files>1 then
            start=math.random(#files-(prev and 1 or 0))
            if prev and start>=prev then start=start+1 end
        end
        local frame,index=Images.fromFolder(files,w,h,start,1,prev)
        if frame then
            p:save("sleepLast",files[index])
            return frame,"random_image"
        end
    end
    return Images.blank(p,w,h),"random_image"
end
return Images
