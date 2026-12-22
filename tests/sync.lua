-- KOReader's original progress algorithm and callbacks. Use a temporary
-- offline response in place of the transport. Never register an account.
return function(t)
    local M=require("ui/uimanager")
    local NET=require("ui/network/manager")
    t.wait(3.15)
    local ui=t.reader()
    local sync=t.ok(ui.kosync,"original KOSync loaded")
    local s=ui.books:open("allMenus") t.wait(.2)
    local checked=false
    NET.willRerunWhenOnline=function() checked=true return false end
    t.press("tools") t.press("progress_sync") t.expect("native")
    local items=s:f().items
    s:menuRow(items[3],items)[2]() t.wait(.28)
    local login
    for _,v in ipairs(M._window_stack) do if v.widget.input_fields then login=v.widget end end
    t.ok(checked and login and login.title==sync.title,"KOSync checks network before login dialog")
    t.ok(#login.input_fields==2 and login.input_fields[2].text_type=="password","native masked password input")
    local function tap(widget)
        local b=assert(widget.dimen)
        t.tap((b.x+b.w/2)/2,(b.y+b.h/2)/2) t.wait(.16)
    end
    t.shot("syncLogin")
    t.ok(login.books_sync and login.books_tabs,"KOReader Sync tabs")
    tap(login.books_tabs.buttons_layout[1][2])
    t.ok(login.books_register and login.button_table:getButtonById("submit").text=="Зарегистрироваться","change to register mode")
    t.shot("syncRegister")
    tap(login.button_table:getButtonById("submit"))
    t.ok(t.top().books_message and not sync.settings.userkey,"registration validation without transmission")
    M:close(t.top()) t.wait(.27)
    tap(login.books_tabs.buttons_layout[1][1])
    t.ok(not login.books_register,"switch back to login")
    tap(login.input_fields[2])
    t.ok(login._input_widget==login.input_fields[2] and login._input_widget.text_type=="password","native focused password field")
    tap(login.button_table:getButtonById("submit"))
    local message=t.top()
    t.ok(message.books_message and not sync.settings.userkey,"empty input rejected by original validation")
    t.shot("syncValidation")
    M:close(message) t.wait(.2)
    tap(login.button_table:getButtonById("close")) t.wait(.3)
    t.ok(t.top()==s and not sync.settings.userkey and not sync.settings.username,"cancel keeps local account empty")
    ui.books:emit("SwapRotation") t.wait(.55)
    sync:login() t.wait(.51)
    for _,v in ipairs(M._window_stack) do if v.widget.input_fields then login=v.widget end end
    t.shot("syncWide")
    local frame=login.dialog_frame.dimen
    t.ok(frame.y>=0 and frame.y+frame.h<=login[1].dimen.h,"login stays above keyboard in landscape")
    login:onCloseDialog() t.wait(.25)
    ui.books:emit("SwapRotation") t.wait(.55)
    s:close() t.wait(.23)
    local client=require("KOSyncClient")
    local body={device="Другой ридер",device_id="test-other",percentage=2/3,progress="2"}
    local pulls=0
    client.get_progress=function(self,name,key,doc,cb)
        assert(doc and doc~="")
        pulls=pulls+1
        cb(body~=false,body)
    end
    sync.settings.username="fixture"
    sync.settings.userkey="in-memory-test"
    sync.settings.sync_forward=1
    sync.settings.sync_backward=1
    local function pull()
        sync.pull_timestamp=-1e12
        sync:getProgress(false,false) t.wait(.26)
        local ask=t.top()
        t.ok(ask.books_actions and ask.text:find("Другой ридер"),"different progress prompts for a decision")
        return ask
    end
    local function choose(ask,i)
        local b=ask.books_actions[i].dimen
        t.tap((b.x+b.w/2)/2,(b.y+b.h/2)/2)
        t.wait(.36)
        t.ok(t.top()~=ask,"closed progress prompt")
    end
    local ask=pull() t.shot("syncPrompt")
    choose(ask,1) t.ok(ui:getCurrentPage()==1,"cancel preserves original location")
    choose(pull(),2) t.ok(ui:getCurrentPage()==2,"accept moves to requested location")
    body.percentage=1/3 body.progress="1"
    choose(pull(),2) t.ok(ui:getCurrentPage()==1,"explicit backward sync")
    body=false
    sync:getProgress(false,true) t.wait(.35)
    t.ok(t.top().books_message and pulls==4,"handle network error without changing position")
    t.shot("syncError")
    t.ok(ui:getCurrentPage()==1,"sync failure keeps local page")
    sync.settings.username=nil sync.settings.userkey=nil
end
