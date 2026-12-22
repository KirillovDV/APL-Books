-- Use the default plugins directory, the same layout as the Kindle ZIP.
return function(t)
    local loader=require("pluginloader")
    t.wait(3.2)
    local ui=t.fm()
    t.ok(not require("libs/libkoreader-lfs").attributes("/tmp/kohome/plugins/books.koplugin"),
        "no fallback plugin in extra paths")
    if os.getenv("TEST_PROFILE")=="disabled" then
        t.ok(not ui.books and not loader:isPluginLoaded("books"),"global external plugin setting respected")
        t.ok(t.top()==ui,"ordinary file manager intact")
        return
    end
    local s=t.expect("home")
    t.ok(ui.books==loader:getPluginInstance("books") and ui.books.path:match("plugins/+books%.koplugin$"),
        "plugin loaded from program tree")
    local path=assert(require("ffi/util").realpath(ui.books.path))
    t.ok(path=="/tmp/koreader/plugins/books.koplugin","installed plugin resolved as in distribution")
    local icons=require("libs/libkoreader-lfs")
    local Render=require("ui/renderimage")
    local count=0
    for file in icons.dir(path.."/icons") do
        if file:match("%.svg$") then
            local image=assert(Render:renderSVGImageFileWithNanoSVG(path.."/icons/"..file,64,64),file)
            image:free()
            count=count+1
        end
    end
    t.ok(count>60,"all "..count.." packaged icons render with NanoSVG")
    local b=s.owner:catalog().books[1]
    t.ok(b and b.title=="Белые ночи","real metadata in program layout")
    t.press("read") t.wait(1)
    t.ok(t.reader().books.chrome,"reader plugin from program plugins")
    t.swipe(281,7,"south") t.expect("control") t.press("back")
    t.swipe(320,840,"north",520) t.wait(1)
    t.expect("home")
end
