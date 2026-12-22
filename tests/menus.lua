-- Only open whitelisted submenus without mutating settings or connecting to a server.
return function(t)
    local M=require("ui/uimanager")
    t.wait(3.15)
    local s=t.expect("home")
    t.press("tab:more") t.press("allMenus")
    local function submenu(id)
        local item,parent=s:find(id)
        assert(item,id)
        if not (item.sub_item_table or item.sub_item_table_func or #item>0) then
            print("LEAF",id) return
        end
        if s:menuRow(item,parent).disabled then print("DISABLED",id) return end
        local before=s:f()
        s:select(item,parent) t.wait(.18)
        t.ok(s:f()~=before and t.top()==s and s:f().name=="native",id.." opens a submenu")
        t.shot(id)
        t.press("back")
    end
    for _,id in ipairs({"network","device","navigation","document","document_metadata_arc","screen_eink_opt",
          "autowarmth","help","patch_management","keyboard_layout","filemanager_settings","screen_notification",
          "dictionary_settings","wikipedia_settings","exit_menu"}) do
        submenu(id)
    end
    for _,id in ipairs({"battery_statistics","system_statistics"}) do
        s:command(id) t.wait(.32)
        local view=t.top()
        t.ok(view~=s and view.kv_pairs and #view.kv_pairs>0,id.." opens real key/value view")
        t.shot(id)
        view:onClose() t.wait(.25)
    end
    s:command("cloud_storage") t.wait(.32)
    local cloud=t.top()
    t.ok(cloud~=s and cloud.cs_settings,"KOReader cloud manager")
    t.shot("cloud") cloud:onClose() t.wait(.3)
    s:command("cloudstorage") t.wait(.32)
    local plus=t.top()
    t.ok(plus~=s and plus._manager==t.ui().cloudstorage,"cloud storage plus")
    t.shot("cloudPlus") M:close(plus) t.wait(.28)
    s.owner:read("/tmp/Books/01 Белые ночи.epub") t.wait(.97)
    s=t.reader().books:open("allMenus") t.wait(.26)
    local snapshot=assert(s.page_image,"missing reader backdrop")
    for _,id in ipairs({"status_bar","translation_settings","highlight_options","typography","page_turns","handmade_settings","bookmarks_settings","fulltext_search_settings","follow_links","navi_settings"}) do
        submenu(id)
    end
    t.ok(s.page_image==snapshot,"static menus reuse the current page background")
    s:close() t.ok(not s.page_image,"closing menus frees the saved page")
    t.reader():onHome() t.wait(1)
    t.ui().books:read("/tmp/Books/09 Pages.pdf") t.wait(.96)
    s=t.reader().books:open("allMenus") t.wait(.26)
    submenu("panel_zoom_options")
end
