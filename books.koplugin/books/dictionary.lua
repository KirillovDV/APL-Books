-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Read the dictionary's live, already ordered history. No further file
-- handles, detached settings copies or second history database.
local M=require("ui/uimanager")
local Catalog=require("books/catalog")
local function history(s,id)
    local item=s:find(id)
    if not item or not item.callback or item.enabled_func and not item.enabled_func() then return {} end
    local before=M:getTopmostVisibleWidget()
    item.callback()
    local page=M:getTopmostVisibleWidget()
    if not page or page==before or not page.kv_pairs then return {} end
    local result,book={},nil
    for _,entry in ipairs(page.kv_pairs) do
        if type(entry)=="table" then
            if not entry.callback then book=tostring(entry[1] or ""):gsub(":$","")
            else result[#result+1]={word=entry[2],book=book,time=entry[1],callback=entry.callback} end
        end
    end
    M:close(page,"ui")
    return result
end
local function rows(f,all)
    local seen,list={},{}
    local q=Catalog.norm(f.query)
    for i,r in ipairs(f.history or {}) do
        local key=Catalog.norm(r.word)
        if (all or not seen[key]) and (q=="" or key:find(q,1,true)) then
            seen[key]=true
            list[#list+1]={r.word,r.callback,f.wiki and "globe" or "book",id="lookup:"..i,
                section=#list==0 and not all and L("Недавние запросы") or nil,
                sub=all and table.concat({r.book or "",r.time or ""}," · ") or nil}
            if not all and #list==4 then break end
        end
    end
    return list
end
return function(Layer)
local V=Layer.views
function Layer:historyList(wiki)
    local data=history(self,wiki and "wikipedia_history" or "dictionary_lookup_history")
    self:push("wordHistory",{history=data,wiki=wiki})
end
V.wordHistory=function(s,c,f)
    local y=s:sheet(c,f,f.wiki and L("История Википедии") or L("История словаря"),{right=function(x,cy)
        c:circle("filter","search",x,cy,function()
            s:input(L("Найти в истории"),f.query,function(q) f.query=q f.page=1 s:refresh() end,{empty=true,ok=L("Найти")})
        end)
    end})
    local entries=rows(f,true)
    if #entries==0 then c:empty("search",L("Нет запросов"),L("Здесь появятся слова, которые ты искал.")) end
    s:rows(c,f,entries,y)
end
function Layer:reloadHistory(f)
    f.history=history(self,"dictionary_lookup_history")
    self:refresh()
end
function Layer:openDictionary()
    self:push("dictionary",{history=history(self,"dictionary_lookup_history")})
end
V.dictionary=function(s,c,f)
    local dict=s.ui.dictionary
    local y=s:sheet(c,f,L("Словарь"),{right=function(x,cy)
        c:circle("dictSettings","gear",x,cy,function() s:command("dictionary_settings") end)
    end})
    local function lookup()
        s:input(L("Найти слово"),f.word or "",function(word)
            f.word=word
            dict:onLookupWord(word,true)
            if not s.closed then s:reloadHistory(f) end
        end,{ok=L("Найти")})
    end
    c:rect(22,y,c.w-44,53,c.block,27)
    c:icon("search",51,y+26,24)
    c:text(f.word or L("Найти слово"),81,y+26,c.w-125,19,nil,f.word and c.fg or c.low)
    c:hit("query",22,y,c.w-44,53,lookup)
    local list=rows(f)
    if #list>0 then list[#list].sep=true end
    local count,enabled=dict:getNumberOfDictionaries()
    list[#list+1]={L("История словаря"),function() s:historyList(false) end,"clock",id="wordHistory"}
    list[#list+1]=s:commandRow("vocabbuilder",L("Слова для изучения"),"book")
    list[#list+1]={L("Управление словарями"),function() s:arrangeDictionaries() end,"sort",
        enabled..L(" из ")..count,disabled=count==0,id="dictManager"}
    list[#list+1]={L("Скачать словари"),function()
        s:push("native",{title=L("Скачать словари"),items=dict:_genDownloadDictionariesMenu()})
    end,"cloud",id="dictDownload"}
    s:rows(c,f,list,y+73)
end
end
