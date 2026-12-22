-- Emulates LIPC replies only. No hardware access, even with a Kindle attached.
return function(t)
    t.wait(3.1)
    local M=require("ui/uimanager")
    local dev=require("device")
    local stock=dev.isKindle
    local s=t.expect("home")
    t.press("control")
    t.ok(s:f().bt==nil,"no Bluetooth on unsupported device")
    t.press("bt")
    t.ok(t.top().text:find("недоступна"),"unsupported service reported")
    M:close(t.top()) t.wait() t.press("back")
    local state,writes,closed,opened=0,{},0,0
    local mode="ok"
    local original=package.loaded.liblipclua
    package.loaded.liblipclua={init=function(id)
        assert(id=="com.github.koreader.books")
        opened=opened+1
        return {
            close=function() closed=closed+1 end,
            get_int_property=function(_,service,key)
                assert(service=="com.lab126.btfd" and key=="BTstate")
                if mode=="unavailable" then error("no service") end
                return state
            end,
            set_string_property=function(_,service,key,v)
                assert(service=="com.lab126.btfd" and key=="BTenable")
                if mode=="denied" then error("access denied") end
                writes[#writes+1]=v
                if mode=="ok" then state=tonumber(v:sub(1,1)) end
            end,
        }
    end}
    function dev:isKindle() return true end
    t.press("control") t.ok(s:f().bt==false,"reads inactive Bluetooth state")
    t.press("bt") t.press("bt")
    t.ok(s:f().waiting and #writes==1 and writes[1]=="1:1","suppresses duplicate request while awaiting state")
    t.wait(.68)
    t.ok(s:f().bt and not s:f().waiting,"readback confirms enable")
    mode="denied" t.press("bt")
    t.ok(s:f().bt and not s:f().waiting and t.top().text:find("Не удалось"),"write error leaves previous state")
    M:close(t.top()) t.wait()
    mode="timeout" t.press("bt") t.wait(4)
    t.ok(s:f().bt and not s:f().waiting and t.top().text:find("не подтвердил"),"timeout never confirms an unsuccessful change")
    M:close(t.top()) t.wait()
    mode="ok" t.press("bt") t.wait(.72)
    t.ok(writes[#writes]=="0:1" and s:f().bt==false,"readback confirms disable")
    t.press("back")
    mode="unavailable" t.press("control")
    t.ok(s:f().bt==nil and closed==opened,"no leaked handles when LIPC disappears")
    dev.isKindle=stock
    package.loaded.liblipclua=original
end
