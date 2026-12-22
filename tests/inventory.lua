-- A read-only census of the active KOReader registries. Never invoke the
-- callbacks being counted (they may suspend, erase a document or go online).
return function(t)
    local json=require("dkjson")
    local Dispatcher=require("dispatcher")
    local Loader=require("pluginloader")
    local input=assert(io.open("/tests/inventory.json","r"))
    local expected=json.decode(input:read("*a"))
    input:close()
    local report={}
    local function audit(key)
        local ui=t.ui()
        local s=t.layer() or ui.books:open("allMenus")
        t.wait(.26)
        local r={refs={},options={},actions={},plugins={},css={},views={},roots={},menu_count=0}
        report[key]=r
        local function walk(items,parent,depth,allowed)
            if depth>16 then error("recursive menu in "..parent) end
            for _,item in ipairs(items) do
                if type(item)=="table" then
                    local row=s:menuRow(item,items)
                    local title=tostring(row[1])
                    local active=allowed and not row.disabled
                    if item.tweak_id then
                        r.css[item.tweak_id]={active=active,title=title,path=parent,checked=row.check}
                    end
                    if item.id then
                        r.refs[item.id]={active=active,title=title,path=parent,delayed=item.sub_item_table_func~=nil}
                        if depth==1 then r.roots[#r.roots+1]=item.id end
                    end
                    r.menu_count=r.menu_count+1
                    local sub=item.sub_item_table or (#item>0 and item)
                    if sub then walk(sub,parent=="" and title or parent.." → "..title,depth+1,active) end
                end
            end
        end
        walk(s:menu(),"",1,true)
        for name in pairs(s.views) do r.views[#r.views+1]=name end
        table.sort(r.views)
        for _,plugin in ipairs(Loader.enabled_plugins) do
            local id=plugin.path:match("([^/]+)%.koplugin/?$") or plugin.name
            r.plugins[id]=Loader:getPluginInstance(plugin.name) and "loaded" or "installed"
        end
        for _,plugin in ipairs(Loader.disabled_plugins) do
            local id=plugin.path:match("([^/]+)%.koplugin/?$") or plugin.name
            r.plugins[id]="inactive"
        end
        Dispatcher:init()
        local menu,caller,location={},{},{}
        Dispatcher:addSubMenu(caller,menu,location,"test")
        local visible={}
        for _,entry in ipairs(Dispatcher.getDisplayList(expected.actions)) do visible[entry.key]=true end
        local unknown=Dispatcher:getNameFromItem("unregistered-books-probe")
        for _,id in ipairs(expected.actions) do
            local label=Dispatcher:getNameFromItem(id,nil,true)
            if label~=unknown then r.actions[id]={active=not not visible[id],title=label} end
        end
        if ui.config then
            local prefix=ui.paging and "kopt_" or "cre_"
            local count=0
            for panel,group in ipairs(ui.config.options) do
                for _,opt in ipairs(group.options) do
                    local row=s:docOption(opt,panel)
                    r.options[prefix..opt.name]={panel=panel,active=not row.disabled,title=row[1]}
                    count=count+1
                end
            end
            t.ok(count==(ui.paging and 34 or 24),"all "..prefix.."settings indexed")
        end
        if ui.styletweak then
            for id,tweak in pairs(ui.styletweak.tweaks_by_id) do
                assert(r.css[id],"unreachable CSS option "..id)
                assert(tweak.css,"missing rule "..id)
            end
        end
        local found=0
        for _,id in ipairs(expected.refs) do
            if r.refs[id] then
                local item=assert(s:find(id),"unreachable menu "..id)
                r.refs[id].resolved=item.id==id
                found=found+1
            end
        end
        t.ok(found>65,key.." menu with "..found.." matching IDs")
        t.ok(r.refs.books_open and r.refs.books_control,"Books fallback entry points")
        print("CENSUS",key,r.menu_count,table.concat(r.roots,","))
        if ui.document then s:close() end
    end
    t.wait(3.1)
    audit("files")
    t.press("read") t.wait(.75)
    audit("epub")
    t.reader():onHome() t.wait(.8)
    t.ui().books:read("/tmp/Books/09 Pages.pdf") t.wait(.85)
    audit("pdf")
    local function selectOption(key,choice)
        local ui=t.reader()
        local s=ui.books:open("options") t.wait(.22)
        local opt,panel=s:optionByName(key)
        t.press("group:"..panel)
        t.press("option:"..key)
        t.shot(key.."_"..choice)
        t.press("choice:"..choice) t.wait(.55)
        t.ok(ui.config.configurable[key]==opt.values[choice],key.." toggled via option sheet")
        if t.top()~=s then
            local info=t.top()
            assert(info.text and not info.ok_callback,"unexpected modal on "..key)
            print("NOTICE",key,info.text)
            if key=="page_scroll" and choice==2 then t.shot("notice") end
            t.tap(332,411) t.wait(.22)
        end
        s:close() t.wait(.15)
    end
    selectOption("zoom_mode_genus",3)
    audit("columns")
    selectOption("zoom_mode_genus",5)
    audit("manual")
    selectOption("zoom_mode_genus",1)
    selectOption("page_scroll",2)
    audit("continuous")
    selectOption("page_scroll",1)
    selectOption("text_wrap",2)
    audit("reflow")
    t.reader():onHome() t.wait(.85)
    t.ui().books:read("/tmp/Books/.formats/Scan.djvu") t.wait(.95)
    audit("djvu")
    t.ok(report.djvu.refs.djvu_render_mode,"DjVu render mode registered")
    t.reader():onHome() t.wait(.85)
    t.ui().books:read("/tmp/Books/.formats/Links.epub") t.wait(.95)
    audit("notes")
    t.reader():onHome() t.wait(.85)
    t.ui().books:read("/tmp/Books/.formats/Fonts.epub") t.wait(1)
    audit("fonts")
    t.ok(report.fonts.options.cre_embedded_fonts.active,"embedded font detected")
    selectOption("embedded_fonts",1)
    t.reader():onHome() t.wait(.85)
    t.expect("home")
    local output=assert(io.open("/out/registry.json","w"))
    output:write(json.encode(report,{indent=true}))
    output:close()
    t.ok(true,"ten runtime contexts exported")
end
