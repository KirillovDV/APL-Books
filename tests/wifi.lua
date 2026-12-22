-- No OS networking. Use KOReader's real security prompts on fixture rows.
return function(t)
    local Network=require("ui/network/manager")
    local M=require("ui/uimanager")
    local Picker=require("ui/widget/networksetting")
    t.wait(3.15)
    local s=t.expect("home")
    t.press("control")
    local saved,connected=false,false
    function Network:authenticateNetwork() connected=true return false,"Тест" end
    function Network:saveNetwork() saved=true end
    local networks={
        {ssid="Домашняя сеть",signal_quality=91,flags="WPA2"},
        {ssid="Читальный зал",signal_quality=88,flags="WPA2",password=""},
        {ssid="Гостевая",signal_quality=75,flags=""},
        {ssid="Сеть с устаревшей защитой",signal_quality=70,flags="WEP"},
        {ssid="Электронная библиотека",signal_quality=66,flags="WPA"},
        {ssid="Библиотека у набережной",signal_quality=55,flags="WPA"},
        {ssid="Книжный клуб",signal_quality=43,flags="WPA2"},
        {ssid="Резервная сеть",signal_quality=31,flags="WPA2"},
        {ssid="Соседняя сеть",signal_quality=25,flags="WPA"},
        {ssid="Лекторий",signal_quality=22,flags="WPA"},
        {ssid="Вестибюль",signal_quality=18,flags="WPA"},
    }
    local d=Picker:new{network_list=networks}
    M:show(d) t.wait(.3)
    local list=t.ok(d.books_wifi and d.books_wifi.list,"native Wi-Fi items inside Books")
    t.shot("wifiNetworks")
    local function tap(b)
        t.tap((b.x+b.w/2)/2,(b.y+b.h/2)/2) t.wait(.18)
    end
    local function hit(key)
        for _,h in ipairs(d.books_wifi.hits) do if h.id==key then t.tap(h.x+h.w/2,h.y+h.h/2) return end end
        error("missing control "..key)
    end
    local function password()
        for _,v in ipairs(M._window_stack) do
            local w=v.widget
            if w.books_wifi_form then return w end
        end
        t.stack() error("password dialog missing")
    end
    hit("next") t.ok(list.show_page==2,"native page transition")
    t.shot("wifiMore")
    t.swipe(281,371,"east")
    t.ok(list.show_page==1,"native list gesture")
    tap(list.items[1].dimen)
    local pass=password()
    t.ok(pass.title==networks[1].ssid and pass._input_widget.text_type=="password","secure network opens native password field")
    t.shot("wifiPass")
    tap(pass.button_table:getButtonById("close").dimen)
    t.ok(t.top()==d,"cancel returns to networks")
    tap(list.items[2].btn_edit_nw.dimen)
    pass=password()
    t.ok(#pass.buttons[1]==3 and pass._input_widget.text_type=="password","edit network keeps three native actions")
    t.shot("wifiEdit")
    pass:onCloseDialog() t.wait(.25)
    tap(list.items[4].dimen)
    t.ok(t.top().text and t.top().text:find("WEP"),"WEP refusal preserved")
    M:close(t.top()) t.wait(.22)
    tap(list.items[1].dimen)
    pass=password()
    tap(pass.button_table.buttons_layout[1][2].dimen)
    t.ok(t.top().text and t.top()~=d and not connected and not saved,"empty WPA password rejected before any connection")
    M:close(t.top()) t.wait(.2) hit("close")
    t.ok(t.top()==s and not connected and not saved,"close without connecting or saving")
end
