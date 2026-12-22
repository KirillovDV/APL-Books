-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- A transcript contains only the text shown to the reader. In particular it
-- is never a dump of a request, a provider, a tool call or the assistant.
local json=require("rapidjson")
local file=require("datastorage"):getSettingsDir().."/books-chats.json"
local Log={}
local recent={}
local loaded=false
local general
local limit=20
local capacity=2*1024*1024

local function key(p)
    return p.document and p.document.file or ""
end
local function visible(r)
    local t={source=r.source,page=r.page,quote=r.quote,anchor=r.anchor,when=r.when,turns={},label=r.label}
    if r.info then t.info={title=r.info.title,author=r.info.author} end
    for i,v in ipairs(r.turns) do t.turns[i]={role=v.role,text=v.text,model=v.model} end
    return t
end
local function checked(r)
    if type(r)~="table" or type(r.source)~="string" or type(r.when)~="number"
        or type(r.turns)~="table" or #r.turns==0 then return end
    if r.when~=r.when or r.when<0 or r.when>4102444800 then return end
    if r.page and (type(r.page)~="number" or r.page<1 or r.page%1~=0) then return end
    if r.quote and type(r.quote)~="string" then return end
    if r.anchor and type(r.anchor)~="string" then return end
    if r.info and (r.source~="" or type(r.info)~="table" or type(r.info.title)~="string" or type(r.info.author)~="string") then return end
    if r.label and type(r.label)~="string" then return end
    if #r.turns%2~=0 then return end
    for i=1,#r.turns do
        local v=r.turns[i]
        if type(v)~="table" or type(v.text)~="string" or
            v.role~=(i%2==1 and "user" or "assistant") or v.model and type(v.model)~="string" then return end
    end
    -- A restored JSON record is display data only, even if the file
    -- includes additional fields or was created with a different version.
    return visible(r)
end
local function load(p)
    if loaded then return end
    loaded=true
    if not p:get("aiHistory",false) then return end
    local f=io.open(file,"rb")
    if not f then return end
    local data=f:read(capacity+1)
    f:close()
    if not data or #data>capacity then return end
    local ok,list=pcall(json.decode,data)
    if not ok or type(list)~="table" then return end
    for _,r in ipairs(list) do
        local item=checked(r)
        if item then recent[#recent+1]=item end
        if #recent>=limit then break end
    end
end
local function save(p)
    if not p:get("aiHistory",false) then return true end
    local data={}
    for _,r in ipairs(recent) do
        if #r.turns>0 then data[#data+1]=visible(r) end
    end
    local ok,bytes=pcall(json.encode,data)
    if not ok or #bytes>capacity then return false end
    local f=io.open(file..".tmp","wb")
    if not f then return false end
    local wrote=f:write(bytes)
    local closed=f:close()
    if not (wrote and closed and os.rename(file..".tmp",file)) then
        os.remove(file..".tmp")
        return false
    end
    return true
end
function Log.list(p)
    load(p)
    local out={}
    for _,r in ipairs(recent) do
        if r.source==key(p) then out[#out+1]=r end
    end
    return out
end
function Log.activate(p,r)
    assert(r.source==key(p) and not r.deleted,"Wrong conversation scope")
    if p.document then p.ai_current=r else general=r end
end
function Log.current(p)
    local active=general
    if p.document then active=p.ai_current end
    if active and not active.deleted and active.source==key(p) then return active end
    return Log.list(p)[1]
end
function Log.new(p,quote)
    local a=p.ui.assistant
    local ui=p.ui
    local r={source=key(p),quote=quote and quote~="" and quote or nil,when=os.time(),turns={},
        web=a.settings:readSetting("use_websearch","none")~="none" and a.settings:isTrue("ask_use_websearch") or false}
    if p.document then
        r.page=ui:getCurrentPage()
        if ui.rolling and p.document.getXPointer then r.anchor=p.document:getXPointer() end
    end
    return r
end
-- A selection is a launch point, not a conversation. Each command
-- starts fresh at the same book position and retains annotation support.
function Log.fromSelection(p,r)
    local next_chat=Log.new(p,r.quote)
    next_chat.selection,next_chat.page,next_chat.anchor=r.selection,r.page,r.anchor
    return next_chat
end
local function remove(r)
    for i,v in ipairs(recent) do
        if v==r then table.remove(recent,i) return end
    end
end
function Log.remember(p,r)
    load(p)
    if r.deleted then return end
    remove(r)
    if #r.turns==0 and (not r.draft or not r.draft:find("%S")) then return end
    r.when=os.time()
    table.insert(recent,1,r)
    -- Reserve the full history for completed chats. A temporary draft
    -- must never displace a persisted conversation, even on the next save.
    local draft=#r.turns==0
    local count=0
    for i,item in ipairs(recent) do
        if (#item.turns==0)==draft then
            count=count+1
            if count>limit then table.remove(recent,i) break end
        end
    end
    if #r.turns>0 and not save(p) then p:message(L("Диалог остался в памяти. Не удалось записать историю."),3) end
end
function Log.update(p,r)
    if r.deleted or #r.turns==0 then return true end
    if save(p) then return true end
    p:message(L("Не удалось записать историю."),2)
    return false
end
function Log.forget(p,r)
    load(p)
    local previous=recent
    recent={}
    for _,v in ipairs(previous) do
        if r and v~=r or not r and v.source~=key(p) then recent[#recent+1]=v end
    end
    if save(p) then
        for _,v in ipairs(previous) do
            if r==v or not r and v.source==key(p) then v.deleted=true end
        end
        if r then r.deleted=true end
        local active=general
        if p.document then active=p.ai_current end
        if active and (not r or r==active) then
            active.deleted=true
            Log.activate(p,Log.new(p))
        end
        return true
    end
    recent=previous
    p:message(L("Не удалось изменить историю."),2)
    return false
end
function Log.persist(p,enabled)
    load(p)
    if not enabled then
        local lfs=require("libs/libkoreader-lfs")
        for _,path in ipairs({file,file..".tmp"}) do
            if lfs.attributes(path) and not os.remove(path) then
                p:message(L("Не удалось удалить сохранённую историю."),3)
                return false
            end
        end
    end
    p:save("aiHistory",enabled)
    if enabled and not save(p) then
        p:save("aiHistory",false)
        p:message(L("Не удалось сохранить историю."),2)
        return false
    end
    return true
end
-- Do not keep large contexts, selections or callbacks alive past their book.
function Log.detach(p)
    p.ai_current=nil
    for _,r in ipairs(recent) do
        if r.source==key(p) then
            r.wire,r.meta,r.selection,r.retry,r.viewer,r.context=nil,nil,nil,nil,nil,nil
            for _,turn in ipairs(r.turns) do turn.raw=nil end
        end
    end
end
return Log
