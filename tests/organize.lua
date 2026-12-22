return function(t)
    local tr=require("gettext")
    t.wait(3.1)
    local ui=t.reader()
    local p=ui.books
    p:emit("ShowBookInfo") t.wait(.18)
    t.press("fullInfo")
    local info=t.top()
    t.ok(info.books_report and #info.kv_pairs>10,"full book info adapted to Books")
    t.shot("fullInfo")
    local first=info.main_content[1]
    local r=first.dimen
    t.tap((r.x+r.w/2)/2,(r.y+r.h/2)/2)
    t.ok(t.top().books_viewer and t.top().text==first.value,"show full text of value")
    t.top():onClose() t.wait(.1)
    if info.pages>1 then
        info:nextPage() t.wait(.12)
        t.ok(info.show_page==2,"full info pagination")
        t.shot("fullInfoMore")
    end
    info:onClose() t.wait(.1)
    t.layer():close() t.wait()
    local s=p:open("allMenus") t.wait(.13)
    local status=s:find("status_bar")
    local function get(list)
        for _,item in ipairs(list or {}) do
            if type(item)=="table" then
                if item.text==tr("Arrange items in status bar") then return item end
                local found=get(item.sub_item_table)
                if found then return found end
            end
        end
    end
    local footer=ui.view.footer
    local arrange=assert(get(status.sub_item_table or status),"no status order")
    footer.settings.time=true footer.settings.battery=true footer.settings.page_progress=true
    local before=footer.mode_index[1]
    local after=footer.mode_index[2]
    s:select(arrange) t.wait() t.expect("arrange") t.shot("contentsort")
    t.press("down:1") t.press("back")
    t.ok(footer.mode_index[1]==before,"cancel preserves real status order")
    s:select(arrange) t.wait() t.press("up:2") t.press("save")
    t.ok(footer.mode_index[1]==after and footer.settings.order[2]==before,"persist status order")
    s:command("patch_management") t.wait()
    for _,item in ipairs(s:f().items) do
        if item.sub_item_table and #item.sub_item_table>0 then
            s:select(item) t.wait()
            local entry=s:f().items[1]
            local old=entry.checked_func()
            s:select(entry) t.wait() t.expect("patchDetails") t.shot("patchDetails")
            t.press("toggle") t.press("cancel")
            t.ok(old==entry.checked_func(),"patch unchanged on cancel")
            break
        end
    end
    s:close() t.wait()
    t.tap(574,804) t.expect("readmenu")
    t.gesture("pan",306,530,{start_pos={x=620,y=1640},relative={x=-8,y=-580}})
    t.gesture("pan_release",306,528)
    t.wait(1) t.expect("home")
end
