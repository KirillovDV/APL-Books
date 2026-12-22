-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Offline, user-confirmed install. Checksums detect corruption, not publisher identity.
local fs=require("libs/libkoreader-lfs")
local U={}
local function install(root)
    local base=root.."/plugins/books.koplugin"
    local zip=root.."/APL-Books.zip"
    local stamp=tostring(os.time())
    local stage=base..".stage-"..stamp
    local backup=base..".backup-"..stamp
    assert(fs.symlinkattributes(base,"mode")=="directory" and not fs.symlinkattributes(backup))
    local function read(file,limit)
        local h=assert(io.open(file,"rb"))
        local data=h:read(limit+1)
        h:close()
        assert(data and #data<=limit)
        return data
    end
    local expected=read(root.."/SHA256SUMS",256):match("^(%x+)%s+APL%-Books%.zip%s*$")
    assert(expected and #expected==64 and require("ffi/sha2").sha256(read(zip,24*1024*1024))==expected:lower())
    local archive=require("ffi/archiver").Reader:new()
    assert(archive:open(zip))
    assert(fs.mkdir(stage))
    local seen,total={},0
    local ok=pcall(function()
        for item in archive:iterate() do
            local path=assert(item.path:match("^koreader/plugins/books%.koplugin/([%w_./%-]+)$"))
            assert(not path:find("..",1,true) and not path:find("//",1,true) and path:sub(1,1)~="/")
            assert(path=="LICENSE" or path:match("%.lua$") or path:match("%.png$") or path:match("%.svg$"))
            total=total+item.size
            assert(item.index<=512 and total<=32*1024*1024 and item.mode=="file" and item.size>0)
            assert(not seen[path:lower()])
            seen[path:lower()]=true
            local dir=stage
            for part in path:gmatch("([^/]+)/") do
                dir=dir.."/"..part
                assert(fs.mkdir(dir) or fs.symlinkattributes(dir,"mode")=="directory")
            end
            local content=assert(archive:extractToMemory(item.index))
            local h=assert(io.open(stage.."/"..path,"wb"))
            local written=h:write(content)
            assert(h:close() and written)
        end
        assert(not archive.err and seen["main.lua"] and seen["_meta.lua"] and seen["books/locale.lua"])
    end)
    archive:close()
    assert(ok)
    assert(os.rename(base,backup))
    if not os.rename(stage,base) then
        os.rename(backup,base)
        error("install failed")
    end
    return backup
end
function U.install(root)
    return pcall(install,root)
end
return U
