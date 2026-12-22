-- SPDX-License-Identifier: AGPL-3.0-or-later
local L=require("books/locale")
-- Give one gesture a single owner. KOReader can send several pan samples
-- followed by a swipe, or release with only an end point. Never open either
-- toolbar on the first sample: that would deliver the release to a new view.
local Device=require("device")
local Screen=Device.screen
local M=require("ui/uimanager")
local Event=require("ui/event")
local abs=math.abs
local Input={}
local returning=false
function Input.takeHome()
    local v=returning
    returning=false
    return v
end

function Input.attach(p,clearSearch)
    local ui=p.ui
    local function active()
        return not p.dead and not p.detached and not ui.tearing_down and p:get("reader",true)
    end
    local function show(name,data)
        if not data and p.layer and p.layer:f().name==name then return true end
        if ui.keyselection then ui.keyselection:stopHighlightIndicator(true) end
        p:open(name,data)
        return true
    end
    function p:home(destination)
        if self.leaving or not active() then return true end
        self.leaving=true
        if self.layer then self.layer:close() end
        M:nextTick(function()
            if not active() then return end
            returning=destination=="files" and "files" or "home"
            ui:onHome()
        end)
        return true
    end

    -- These are per-document handlers. Preserve the tab table and the native
    -- event callbacks, while routing all ways to display the bars to Books.
    local function intercept(object,method,fn)
        local original=object and object[method]
        if not original then return end
        object[method]=function(o,...)
            if not active() then return original(o,...) end
            return fn(...)
        end
        return function(...) return original(object,...) end
    end
    local function menu() return show("allMenus") end
    local function options() return show("options") end
    local function tap() return true end
    local function bypass() end
    intercept(ui.menu,"onTapShowMenu",tap)
    intercept(ui.menu,"onSwipeShowMenu",bypass)
    intercept(ui.menu,"onShowMenu",menu)
    intercept(ui.menu,"onPressMenu",menu)
    intercept(ui.menu,"onKeyPressShowMenu",menu)
    intercept(ui.menu,"onMenuSearch",function() return show("menuSearch") end)
    intercept(ui.config,"onTapShowConfigMenu",tap)
    intercept(ui.config,"onSwipeShowConfigMenu",bypass)
    intercept(ui.config,"onShowConfigMenu",options)
    -- The same destinations must work from keyboard shortcuts, profiles,
    -- the gestures plugin and the actual top-level menu tree.
    local routes={
        {"toc","onShowToc","table_of_contents","toc",1},
        {"bookmark","onShowBookmark","bookmarks","toc",2},
        {"bookmark","onSearchBookmark","bookmark_search","toc",3},
        {"gotopage","onShowGotoDialog","go_to","jump"},
        {"gotopage","onShowSkimtoDialog","skim_to","skim"},
        {"thumbnail","onShowBookMap","book_map","map"},
        {"thumbnail","onShowPageBrowser","page_browser","pages"},
        {"devicelistener","onShowFlDialog","frontlight","light"},
        {"bookinfo","onShowBookInfo","book_info","info"},
        {"menu",false,"search_menu","menuSearch"},
    }
    p.reading_routes={}
    for _,route in ipairs(routes) do
        local view,section=route[4],route[5]
        local function visit() return show(view,section and {section=section}) end
        p.reading_routes[route[3]]=visit
        if route[2] then intercept(ui[route[1]],route[2],visit) end
    end
    -- The same book can be visited from the shelf and from its page.
    -- Only start a library scan when one of those shelves is actually opened.
    local function scan()
        local data=p:catalog()
        if not data.scan then data:start() end
    end
    local function recent()
        scan()
        return show("collection",{id="history",title=L("Недавние")})
    end
    local function shelf(name)
        local collections=require("readcollection")
        name=type(name)=="string" and name or collections.default_collection_name
        scan()
        if not collections.coll[name] then return show("collections") end
        collections:updateCollectionFromFolder(name,nil,true)
        return show("collection",{id={name=name},title=name=="favorites" and L("Избранное") or name})
    end
    local function shelves()
        scan()
        return show("collections")
    end
    local function notebook()
        local layer=p:open("notebook")
        layer:collectNotes(layer:f())
        return true
    end
    p.reading_routes.history=recent
    p.reading_routes.collections=shelves
    p.reading_routes.favorites=shelf
    p.reading_routes.bookmark_browser=notebook
    p.reading_routes.filemanager=function() return p:home("files") end
    intercept(ui.history,"onShowHist",recent)
    intercept(ui.collections,"onShowColl",shelf)
    local pick=ui.collections and ui.collections.onShowCollList
    intercept(ui.collections,"onShowCollList",function(file,callback,flags)
        if file or callback then return pick(ui.collections,file,callback,flags) end
        return shelves()
    end)
    intercept(ui.collections,"onShowBookmarkBrowser",notebook)
    local function lookup()
        if p.layer then p.layer:openDictionary()
        else
            local sheet=p:open("dictionary")
            sheet:reloadHistory(sheet:f())
        end
        return true
    end
    p.reading_routes.dictionary_lookup=lookup
    intercept(ui.dictionary,"onShowDictionaryLookup",lookup)
    local function status(done)
        local f={}
        if type(done)=="function" then f.leave=function() M:nextTick(done) end end
        return show("review",f)
    end
    p.reading_routes.book_status=status
    intercept(ui.status,"onShowBookStatus",status)
    local function search(query,run)
        local f={query=type(query)=="string" and query or ui.search.last_search_text or
            ui.doc_settings:readSetting("fulltext_search_last_search_text",""),
            mode=ui.search.current_search_type,exact=not ui.search.case_insensitive}
        show("searchBook",f)
        if run and p.layer and f.query~="" then p.layer:searchText(f,f.query) end
        return true
    end
    local function results() return search(ui.search.last_search_text,true) end
    p.reading_routes.fulltext_search=search
    p.reading_routes.fulltext_search_findall_results=results
    intercept(ui.search,"onShowFulltextSearchInput",search)
    intercept(ui.search,"onShowFindAllResults",results)
    intercept(ui.search,"searchText",function(text)
        ui.highlight:clear()
        return search(text,true)
    end)
    require("books/readertools")(p,intercept,show)
    local function start(g)
        if g.start_pos then return g.start_pos end
        if g.relative then return {x=g.pos.x-g.relative.x,y=g.pos.y-g.relative.y} end
        return g.pos
    end
    local function vertical(a,b)
        local dx,dy=b.x-a.x,b.y-a.y
        if abs(dy)>abs(dx)*1.2 then return dy>0 and "south" or "north",abs(dy) end
    end
    local function enabled(g)
        return active() and not p.layer and not p.leaving and not g.mousewheel_direction and not g.from_mousewheel
    end
    local function wanted(dir,y,instant)
        local h=Screen:getHeight()
        if dir=="north" and y>=h*.80 then return "home" end
        if dir=="south" then
            -- In continuous scroll mode a slow drag in the middle still scrolls.
            if instant or y<=h*.20 or (ui.rolling and ui.view.view_mode~="scroll")
                or (ui.paging and not ui.view.page_scroll and ui.view.zoom_mode=="page") then return "control" end
        end
    end
    local function finish(what)
        clearSearch(p)
        ui:handleEvent(Event:new("HandledAsSwipe"))
        if what=="home" then return p:home() end
        return show("control")
    end
    local function pan(g)
        if not enabled(g) then p.edge_pan=nil return end
        local a=start(g)
        local dir=vertical(a,g.pos)
        local target=wanted(dir or g.direction,a.y,false)
        p.edge_pan=target and {a=a,target=target} or nil
        if target then return true end
    end
    local function release(g)
        local pending=p.edge_pan
        p.edge_pan=nil
        if not pending or not enabled(g) then return end
        local dir,distance=vertical(pending.a,g.pos)
        if pending.target==wanted(dir,pending.a.y,false) and distance>=math.min(Screen:getWidth(),Screen:getHeight())*.042 then
            return finish(pending.target)
        end
        return true
    end
    local function swipe(g)
        p.edge_pan=nil
        if not enabled(g) then return end
        local dir=g.end_pos and vertical(g.pos,g.end_pos) or g.direction
        local what=wanted(dir,g.pos.y,true)
        if what then return finish(what) end
        clearSearch(p)
    end
    -- Derive precedence from the live list: Gestures may create additional
    -- pan zones for page edges and the two extended toolbar zones.
    local zones={}
    for _,spec in ipairs({{"pan",pan},{"pan_release",release},{"swipe",swipe}}) do
        local ids={}
        for _,old in ipairs(ui._ordered_touch_zones) do
            if old.def.ges==spec[1] and not old.def.id:match("^books_") then ids[#ids+1]=old.def.id end
        end
        zones[#zones+1]={id="books_"..spec[1],ges=spec[1],screen_zone={ratio_x=0,ratio_y=0,ratio_w=1,ratio_h=1},
            handler=spec[2],overrides=ids}
    end
    ui:registerTouchZones(zones)
end
return Input
