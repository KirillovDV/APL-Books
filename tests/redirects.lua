return function(t)
    t.wait(3.1)
    local ui=t.reader()
    local p=ui.books
    p:emit("ToggleBookmark") t.wait(.2)
    assert(ui.annotation:hasAnnotations())
    local routes={
        {"table_of_contents","toc","ShowToc",1},{"bookmarks","toc","ShowBookmark",2},
        {"bookmark_search","toc","SearchBookmark",3},{"go_to","jump","ShowGotoDialog"},
        {"skim_to","skim","ShowSkimtoDialog"},{"page_browser","pages","ShowPageBrowser"},
        {"book_map","map","ShowBookMap"},{"frontlight","light","ShowFlDialog"},
        {"fulltext_search","searchBook","ShowFulltextSearchInput"},{"book_info","info","ShowBookInfo"},
        {"book_status","review","ShowBookStatus"},{"dictionary_lookup","dictionary","ShowDictionaryLookup"},
        {"search_menu","menuSearch","MenuSearch"},
        {"history","collection","ShowHist"},{"favorites","collection","ShowColl"},
        {"collections","collections","ShowCollList"},{"bookmark_browser","notebook","ShowBookmarkBrowser"},
    }
    for _,r in ipairs(routes) do
        local s=p:open("allMenus") t.wait(.16)
        local item,menu=s:find(r[1])
        if item then
            s:menuRow(item,menu)[2]() t.wait(.16)
            t.ok(t.top()==s and t.layer()==s and s:f().name==r[2],"menu route "..r[1])
            if r[4] then assert(s:f().section==r[4]) end
        else error("missing route "..r[1]) end
        s:close() t.wait()
        if r[3]~="ShowFlDialog" or ui.devicelistener.onShowFlDialog then
            p:emit(r[3]) t.wait(.18)
            s=t.expect(r[2])
            t.ok(t.top()==s and not ui.menu.menu_container and not ui.config.config_dialog,"event "..r[3])
            if r[4] then assert(s:f().section==r[4]) end
            s:close() t.wait()
        end
    end
end
