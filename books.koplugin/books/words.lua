-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- VocabularyBuilder owns the database, book filters and review intervals.
-- Read only one screen of words. Never pass search text to a SQL fragment.
local function db(s)
    local d=package.loaded.db
    if s.ui.vocabbuilder and d and d.selectCount and d._select_items and d.hasWord and
        d.gotOrForgot and d.batchUpdateItems and d.remove then return d end
end
local function date(t)
    return os.date("%d.%m.%Y · %H:%M",t)
end
return function(Layer)
local V=Layer.views
function Layer:words()
    if not db(self) then return self:detailsCommand("vocabbuilder") end
    self:push("words")
end
V.words=function(s,c,f)
    local store=db(s)
    local y=s:sheet(c,f,L("Слова для изучения"),{right=function(x,cy)
        c:circle("nativeWords","more",x,cy,function()
            f.rows=nil s:detailsCommand("vocabbuilder")
        end)
    end})
    f.check_reverse=function() return f.due end
    local step=(c.w-52)/2
    c:rect(22,y,c.w-44,50,c.control,25)
    for i,name in ipairs({L("Все слова"),L("К повторению")}) do
        local x=26+(i-1)*step
        local active=(not not f.due)==(i==2)
        if active then c:rect(x,y+4,step,42,c.block,22) end
        c:center(name,x+step/2,y+25,step-14,18,active and "bold" or nil)
        c:hit("filter:"..i,x,y,step,50,function()
            f.due=i==2 f.page=1 f.rows=nil s:refresh()
        end)
    end
    y=y+69
    local per=math.max(1,math.floor((c.h-y-65)/78))
    if not f.rows or f.number~=f.page or f.per~=per then
        f.reload_time=os.time()
        f.count=store:selectCount(f)
        local first,last=s:range(f,f.count,per)
        f.rows={} f.number=f.page f.per=per
        for i=first,last do f.rows[i]={} end
        if last>=first then store:_select_items(f.rows,first,f.due and f.reload_time or nil) end
    end
    if f.count==0 then
        c:empty("cards",f.due and L("Пора отдохнуть") or L("Слов пока нет"),
            f.due and L("Все слова на сегодня повторены.") or L("Сохрани слово из словаря или проверь фильтр книг."))
        return
    end
    local rows={}
    for i=(f.page-1)*per+1,math.min(f.page*per,f.count) do
        local item=f.rows[i]
        if item and item.word then
            rows[#rows+1]={item.word,function()
                local fresh=store:hasWord(item.word)
                if fresh then s:push("word",{item=fresh,list=f}) else f.rows=nil s:refresh() end
            end,"cards",item.is_dim and os.date("%d.%m · %H:%M",item.due_time) or L("Сегодня"),
                sub=item.book_title,id="word:"..i}
        end
    end
    s:rows(c,{page=1},rows,y,c.h-54)
    s:pager(c,f,0,c.h-30,c.w)
end
V.word=function(s,c,f)
    local store=db(s)
    local item=f.item
    local function refresh()
        f.list.rows=nil
        s:back()
    end
    local function review(got)
        local current=store:hasWord(item.word)
        if current then
            store:gotOrForgot(current,got)
            store:batchUpdateItems({current})
        end
        refresh()
    end
    local y=s:sheet(c,f,L("Карточка слова"),{right=function(x,cy)
        c:circle("remove","trash",x,cy,function()
            s:confirm(L("Убрать слово?"),item.word,L("Удалить"),function()
                store:remove(item)
                refresh()
            end)
        end)
    end})
    local compact=c.h<770
    local h=compact and 171 or 252
    c:rect(22,y,c.w-44,h,c.block,25)
    c:center(item.word,c.w/2,y+(compact and 40 or 62),c.w-92,34,"display")
    local context=(item.prev_context or "")..(item.highlight or item.word)..(item.next_context or "")
    if context~=item.word then
        c:paragraph(context,46,y+h*.55,c.w-92,20,"serif",c.fg,"center",compact and 2 or 4)
    end
    c:center(item.book_title,c.w/2,y+h-30,c.w-86,17,nil,c.low)
    y=y+h+19
    c:pill("lookup",L("Словарь"),22,y,c.w-44,52,function()
        s.owner:emit("LookupWord",item.word,true)
    end,{icon="book"})
    s:rows(c,f,{
        {L("Повторений подряд"),nil,nil,item.streak_count},
        {L("Следующее повторение"),nil,nil,date(item.due_time)},
        {L("Добавлено"),nil,nil,date(item.create_time)},
    },y+71,c.h-100)
    local w=(c.w-56)/2
    c:pill("forgot",L("Не помню"),22,c.h-78,w,54,function() review(false) end)
    c:pill("got",L("Помню"),34+w,c.h-78,w,54,function() review(true) end,{primary=true})
end
end
