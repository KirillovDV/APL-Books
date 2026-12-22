return function(t)
    local net=require("utils/net")
    local fast=net.runWhenOnlineFast
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    net.runWhenOnlineFast=fast
    local mgr=require("ui/network/manager")
    local power,queue=false,{}
    function mgr:isWifiOn() return power end
    function mgr:isConnected() return false end
    function mgr:promptWifiOn(callback) queue[#queue+1]=callback end
    function mgr:runWhenOnline(callback) queue[#queue+1]=callback end
    t.press("ai")
    local s=t.expect("aiChat")
    local function ask(text)
        t.press("input") t.submit(text) t.wait(.17)
    end
    ask("Отменю при включении Wi-Fi.")
    t.ok(#queue==1 and #sim.requests==0,"no request until radio confirmation")
    t.press("plus") t.press("reset") t.press("confirm")
    queue[1]() t.wait(.25)
    t.ok(#sim.requests==0 and not s:f().chat.draft,"reset invalidates a pending Wi-Fi prompt")
    power=true
    ask("Не отправлять после переключения.")
    t.press("newChat")
    queue[2]() t.wait(.2)
    t.ok(#sim.requests==0 and #s:f().chat.turns==0,"pending request cannot cross into a new conversation")
    ask("Старая версия вопроса.")
    ask("Исправленный вопрос.")
    t.ok(#queue==4 and #sim.requests==0 and not ui.books:isWifiConnected(),"no implicit sends without a link")
    queue[3]() t.wait(.15)
    t.ok(#sim.requests==0,"superseded connection callback ignored")
    queue[4]() sim.waitFor("aiChat")
    queue[4]() t.wait(.3)
    t.ok(#sim.requests==1 and #s:f().chat.turns==2 and sim.requests[1].history[2].content=="Исправленный вопрос.","one request for the latest accepted question")
    ask("Уже вышел из чата.")
    t.press("back") t.expect("home")
    queue[5]() t.wait(.28)
    t.ok(#sim.requests==1 and t.top()==s,"leaving a chat discards deferred request")
end
