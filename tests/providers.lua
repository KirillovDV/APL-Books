return function(t)
    local M=require("ui/uimanager")
    t.wait(3.1)
    local s=t.expect("home")
    local function open(id)
        local item,parent=s:find(id)
        assert(item,id)
        s:menuRow(item,parent)[2]() t.wait(.33)
    end
    for _,id in ipairs({"battery_statistics","system_statistics"}) do
        open(id)
        t.expect("metrics")
        local f=s:f()
        t.ok(f.fields and #f.fields>5 and f.pages>1,id.." contains actual metrics")
        t.shot(id.."Sheet")
        t.press("nextPage") t.ok(f.page==2,"metrics paging")
        t.press("reloadStats") t.expect("metrics")
        t.ok(s:f()~=f,"metrics re-read on refresh")
        t.press("nativeReport")
        local report=t.top()
        t.ok(report~=s and report.books_report and report.kv_pairs and #report.kv_pairs>0,"full report in Books")
        t.shot(id.."Full")
        report:onClose() t.wait(.25) t.press("back")
    end
    t.press("tab:library") t.press("add") t.press("cloud_storage")
    t.expect("cloud") t.shot("cloud")
    t.ok(#s:f().servers==0 and not s:f().plus,"empty local list")
    t.press("addCloud") t.expect("cloudProviders") t.shot("providers")
    t.press("provider:webdav") t.wait(.3)
    local input,base
    for _,window in ipairs(M._window_stack) do
        if window.widget.input_fields then input=window.widget end
        if window.widget.cs_settings then base=window.widget end
    end
    t.ok(base and input and #input.input_fields==5 and input.fields[4].text_type=="password","native account editor and password field")
    input:onCloseDialog() t.wait(.32)
    t.ok(t.top()==base,"cancel credentials")
    base:onClose() t.wait(.25)
    t.expect("cloud") t.ok(#s:f().servers==0,"cancel creates no connection")
    t.press("back") t.press("back") t.press("tab:more")
    local p=s.ui.cloudstorage
    local function entry(name,i)
        return {name=name,address="https://example.invalid",url="/books",password="discarded",type="webdav",order=i}
    end
    p.settings:saveSetting("cs_servers",{entry("Домашняя библиотека",2),entry("Рабочие документы",1)})
    p.settings:saveSetting("default_server",1)
    open("cloudstorage")
    t.expect("cloud")
    t.ok(s:f().plus and s:f().servers[1].index==2 and s:f().servers[2].primary,"plus respects order and default server")
    t.ok(not s:f().servers[2].password and not s:f().servers[2].address,"sheet holds public server labels only")
    t.shot("cloudList")
    t.press("server:2","hold") t.wait(.24)
    local dialog=t.top()
    t.ok(dialog~=s and dialog.buttons,"native actions on selected cloud account")
    M:close(dialog) t.wait(.2)
    local plus=t.top()
    t.ok(plus~=s and plus._manager==p and not next(plus.paths),"manage account without connecting to default server")
    plus:onClose() t.wait(.24) t.expect("cloud")
    t.press("addCloud")
    t.ok(t.top()~=s and t.top().buttons,"original plus account type picker")
end
