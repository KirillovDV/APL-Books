return function(t)
    t.wait(3)
    local s=t.expect("home")
    local dev=require("device")
    local home,android=dev.home_dir,dev.isAndroid
    local catalog=require("books/catalog")
    local owner={ui={},get=function() end}
    G_reader_settings:delSetting("home_dir")
    dev.home_dir="/tmp"
    dev.isAndroid=function() return true end
    t.ok(catalog.new(owner).root=="/tmp/Books","Android Books directory")
    dev.isAndroid=function() return false end
    dev.home_dir="/tmp/Books"
    t.ok(catalog.new(owner).root=="/tmp/Books","generic device storage")
    dev.home_dir,dev.isAndroid=home,android
    G_reader_settings:saveSetting("home_dir","/tmp/Books")
    local u=require("books/update")
    local fs=require("libs/libkoreader-lfs")
    local root="/tmp/Books/.updates"
    for _,case in ipairs({"bad","escape","valid"}) do
        local folder=root.."/"..case
        local base=folder.."/plugins/books.koplugin"
        local ok,backup=u.install(folder)
        if case=="valid" then
            t.ok(ok and fs.attributes(backup.."/old") and fs.attributes(base.."/main.lua"),"swap and backup "..tostring(backup))
        else
            t.ok(not ok and fs.attributes(base.."/old") and not fs.attributes(folder.."/plugins/stray.lua"),"safe refusal "..case)
        end
    end
end
