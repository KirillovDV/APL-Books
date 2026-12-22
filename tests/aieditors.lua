return function(t)
    local sim,a,q,ui=dofile("/tests/aifixture.lua")(t)
    local M=require("ui/uimanager")
    local s=ui.books:open("aiSettings") t.wait(.2)
    local function form(screen,n)
        t.wait(.25)
        local dialog
        for i=#M._window_stack,1,-1 do
            local w=M._window_stack[i].widget
            if w.input_fields then dialog=w break end
        end
        t.ok(dialog and #dialog.input_fields>=n,"Assistant fields "..screen)
        t.ok(dialog.books_fields and dialog.books_hits,"Books editor active")
        t.shot(screen)
        if screen=="aiProviderForm" then
            t.ok(dialog.input_fields[3].is_password_type,"credential is masked")
            local box=dialog.input_fields[2].dimen
            t.tap((box.x+box.w*.5)/2,(box.y+box.h*.5)/2) t.wait(.25)
            t.ok(dialog.focused_field_idx==2 and dialog:isKeyboardVisible(),"tap moves keyboard focus")
            t.shot("aiProviderKeyboard")
            local mp=require("dialogs/model_picker")
            mp.fetchModels=function() return {{id="selected-model",name="Open model"}} end
            dialog.input_fields[3]:setText(string.rep("x",60)) t.wait(.2)
            local browse
            for _,item in ipairs(dialog.books_hits) do if item.id=="browse_models" then browse=item end end
            t.tap(browse.x+browse.w/2,browse.y+browse.h/2) t.wait(.25)
            t.expect("aiModelList")
            t.press("model:1") t.wait(.2)
            t.ok(dialog.input_fields[4]:getText()=="selected-model" and q:getEffectiveModel()=="deepseek-flash","embedded model picker returns to editor without changing profile")
        elseif screen=="aiLanguages" then
            dialog.input_fields[1]:setText("Русский")
            dialog:onSwitchFocus(dialog.input_fields[2]) t.wait(.25)
            t.ok(dialog.input_fields[2]:getText()=="Русский","original language auto-fill")
        else
            t.ok(dialog.input_fields[1].is_password_type,"search credential is masked")
        end
        local target
        for _,hit in ipairs(dialog.books_hits) do
            if hit.id==(screen=="aiLanguages" and "done" or "cancel") then target=hit end
        end
        t.tap(target.x+target.w/2,target.y+target.h/2) t.wait(.25)
        if screen=="aiLanguages" then
            t.ok(a.settings:readSetting("dict_language")=="Русский","save languages via native callback")
        end
        t.ok(t.top()==s,"editor closes back to Books")
    end
    t.press("setting:1") t.press("option:1") form("aiProviderForm",4) t.press("back")
    t.press("setting:2") t.press("option:1") form("aiSearchForm",1) t.press("back")
    t.press("setting:4") t.press("option:1") form("aiLanguages",2)
    t.press("option:2") t.expect("aiOptions") t.shot("aiAppearance")
    t.press("option:2") t.shot("aiDirection") t.press("back")
    t.press("option:3") t.shot("aiFont") t.press("back")
    t.press("back") t.press("back") t.press("models")
    t.press("reasoning") t.expect("aiReasoning") t.shot("aiReasoning")
    t.press("param:1") t.press("save") t.expect("aiModels")
    local saved=require("core/provider_registry").getReasoningOverlay(a.settings,q.provider_name)
    t.ok(next(saved) and #sim.requests==0,"apply reasoning without content requests")
end
