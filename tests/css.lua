-- Round trip each of the 100 CSS switches from the design on a temporary EPUB.
-- The real menu handlers run. Repaint only between batches, not 200 times.
return function(t)
    t.wait(3.2)
    local ui=t.reader()
    local style=ui.styletweak
    local s=ui.books:open("options") t.wait(.23)
    t.press("style_tweaks")
    local root=t.expect("native"):f().items
    local expected={}
    local file=assert(io.open("/tests/inventory.json","r"))
    for _,id in ipairs(require("dkjson").decode(file:read("*a")).css) do expected[id]=true end
    file:close()
    local count=0
    local function walk(items)
        for _,item in ipairs(items) do
            if item.tweak_id then
                local id=item.tweak_id
                local canonical=id:gsub("%s+$","")
                if expected[canonical] then
                    local row=s:menuRow(item,items)
                    assert(not row.disabled,id)
                    local before=not not style:isTweakEnabled(id)
                    local function toggle()
                        assert(not s.closed)
                        row[2]()
                        return not not style:isTweakEnabled(id)
                    end
                    assert(toggle()~=before,id)
                    if not before then
                        local css=require("util").trim(style.tweaks_by_id[id].css)
                        assert(style:getCssText():find(css,1,true),id.." missing in applied CSS")
                    end
                    t.ok(toggle()==before,"CSS "..canonical)
                    count=count+1
                    if count%20==0 then t.wait(.15) end
                    expected[canonical]=nil
                end
            elseif item.sub_item_table then walk(item.sub_item_table) end
        end
    end
    walk(root)
    t.ok(count==100 and not next(expected),"100 individual CSS switches exercised both ways")
end
