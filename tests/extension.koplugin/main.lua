-- Disposable external plugin, installed only in the extension test container.
local D=require("dispatcher")
local Probe=require("ui/widget/container/widgetcontainer"):extend{name="extension",is_doc_only=false}
function Probe:init()
    self.ui.menu:registerToMainMenu(self)
    self.value=false
    self.holds=0 self.calls=0 self.opens=0 self.actions=0
    D:registerAction("books_test_probe",{category="none",event="TestProbe",general=true,title="Проверить вызов"})
end
function Probe:onTestProbe()
    self.actions=self.actions+1
    return true
end
function Probe:addToMainMenu(items)
    items.extension={
        text="Интеграция",sorting_hint="tools",
        sub_item_table_func=function()
            self.opens=self.opens+1
            return {
                {text="Переключатель",checked_func=function() return self.value end,
                    callback=function() self.value=not self.value end,
                    hold_callback=function(tm,item) self.holds=self.holds+1 tm:updateItems() end},
                {text="Зависимое действие",enabled_func=function() return self.value end,
                    callback_func=function()
                        return function(tm) self.calls=self.calls+1 tm:backToUpperMenu() end
                    end,keep_menu_open=true},
                {text="Кнопка с отметкой",checked_func=function() return self.value end,
                    checkmark_callback=function() self.value=not self.value end,
                    sub_item_table={{text="Вложенный пункт",callback=function() self.calls=self.calls+1 end}}},
            }
        end,
    }
end
return Probe
