return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local s=ui.books:open("allMenus") t.wait(.25)
    local item,parent=s:find("ai_assistant")
    s:select(item,parent,true) t.wait(.2) t.expect("aiHelp") t.press("back")
    s:command("ai_assistant") t.wait(.2) t.expect("aiHome")
    local Settings=require("dialogs/settings_menu")
    local function all(prefix)
        local controls={}
        local f=s:f()
        for i=1,f.pages or 1 do
            if f.page~=i then f.page=i s:refresh() t.wait(.12) end
            for _,h in ipairs(s.hits) do
                if h.id:sub(1,#prefix)==prefix then
                    assert(not controls[h.id],"duplicate button "..h.id)
                    controls[h.id]=h
                    assert(h.y>=0 and h.y+h.h<=s.dimen.h/s.scale,"button out of bounds "..h.id)
                end
            end
        end
        return controls
    end
    local function compare(prefix,items,branch)
        local controls=all(prefix)
        for i,v in ipairs(items) do
            local id=prefix..i
            local h=assert(controls[id],branch.." missing "..id)
            if v.enabled~=false and not v.enabled_func then assert(h.tap or h.hold,branch.." "..id.." no action") end
            controls[id]=nil
        end
        t.ok(not next(controls),branch.." matches "..#items.." original rows")
    end
    t.press("settings")
    local settings=Settings.genMenuSettings(a)
    compare("setting:",settings,"Settings")
    for i,v in ipairs(settings) do
        local branch=v.sub_item_table_func and v.sub_item_table_func() or v.sub_item_table
        if branch then
            t.press("setting:"..i) t.expect("aiOptions")
            compare("option:",branch,"Settings "..i)
            for j,w in ipairs(branch) do
                if (w.sub_item_table or w.sub_item_table_func) and not w.callback and not w.checkmark_callback then
                    t.press("option:"..j) t.expect("aiOptions")
                    compare("option:",w.sub_item_table_func and w.sub_item_table_func() or w.sub_item_table,"Settings "..i.."/"..j)
                    t.press("back")
                end
            end
            t.press("back")
        end
    end
    t.press("back") t.press("insights")
    local m={}
    Settings.addToMainMenu(a,m)
    local original=m.ai_assistant.sub_item_table[2]
    compare("option:",original.sub_item_table_func and original.sub_item_table_func() or original.sub_item_table,"Book insights")
    t.press("back") t.press("prompts") t.expect("aiPrompts")
    local keys=all("prompt:")
    local visible=0
    for k,v in pairs(require("core/prompts").getMergedPrompts(a.config:getFeature("prompts"))) do
        if type(v)=="table" and v.visible~=false then
            local id="prompt:"..k
            t.ok(keys[id] and keys[id].tap,"Prompt "..k)
            keys[id]=nil visible=visible+1
        end
    end
    t.ok(not next(keys) and visible>5,"all "..visible.." visible prompts reachable")
    t.ok(#sim.requests==0,"enumeration made no requests")
end
