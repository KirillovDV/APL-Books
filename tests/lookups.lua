-- Only the transport is stubbed. All reader actions and viewers are native.
return function(t)
    local M=require("ui/uimanager")
    local NET=require("ui/network/manager")
    local Wiki=require("ui/wikipedia")
    local T=require("ui/translator")
    t.wait(3)
    local s=t.expect("home")
    local probe={}
    NET.willRerunWhenOnline=function() probe.online=true return false end
    local wikiWord="Белые ночи"
    Wiki.searchAndGetIntros=function(_,q,lang)
        probe.wiki=q
        return {
            {title=wikiWord,extract="Период летних ночей, когда вечерние сумерки переходят в утренние.",index=0,length=12450},
            {title="Белые ночи (повесть)",extract="Повесть Фёдора Достоевского.",index=1,length=2400},
        }
    end
    Wiki.getFullPage=function(_,q,lang)
        probe.full=q
        return {{title=q,extract="В Петербурге в это время года ночью остаются видны очертания набережных.\n\nИстория наблюдений\n\nТестовый текст статьи."}}
    end
    t.press("tab:search") t.press("wikipedia_lookup") t.wait(.2)
    t.shot("wikiForm")
    t.submit(wikiWord) t.wait(.55)
    t.ok(probe.online and probe.wiki==wikiWord,"lookup input passed to Wikipedia")
    local card=t.expect("definition")
    t.ok(card:f().window.is_wiki and #card:f().window.results==2,"two result article selector")
    t.shot("wikiIntro")
    t.press("nextDict") t.ok(card:f().index==2,"next article")
    t.press("prevDict") t.ok(card:f().index==1,"previous article")
    t.press("openCard") t.wait(.7)
    card=t.expect("definition")
    t.ok(card:f().window.is_wiki_fullpage and probe.full==wikiWord,"load selected full article via native button")
    t.shot("wikiArticle")
    t.press("openCard") t.wait(.28)
    local d=t.top()
    t.ok(d.is_wiki and d.is_wiki_fullpage,"original article viewer")
    t.shot("wikiFull")
    d:onClose() t.wait(.2)
    d=t.top()
    t.ok(d.is_wiki and not d.is_wiki_fullpage,"previous Wikipedia window restored")
    d:onClose() t.wait(.26)
    t.ok(t.top()==s and t.layer()==s,"lookup list restored")
    t.press("tab:home") t.press("read") t.wait(1.12)
    local ui=t.reader()
    local function translate()
        t.gesture("hold",95,268) t.gesture("hold_pan",389,268) t.gesture("hold_release",390,268)
        t.wait(.2) t.expect("selection") t.press("07_translate") t.wait(.85)
    end
    T.loadPage=function(_,q)
        return {[1]={{"I had to ask myself a question.",q}},[3]="ru",[6]={{"спросить",nil,{{"ask"},{"enquire"}}}}}
    end
    G_reader_settings:saveSetting("translator_to_language","en")
    translate()
    card=t.expect("translation")
    local a=card:f().translation
    t.ok(a.note and a.target:find("ask myself") and a.source:find("спросить"),"primary translation mapped to actual selection")
    t.shot("translation")
    t.press("completeTranslation") t.wait(.22)
    t.ok(t.top().books_viewer and t.top().text_type=="lookup" and t.top().text:find("enquire"),"full translation includes alternatives")
    t.shot("translationFull")
    t.top():onClose() t.wait(.23)
    t.expect("selection") t.press("07_translate") t.wait(.85)
    t.expect("translation") t.press("noteTranslation") t.wait(.55)
    local note
    for _,w in ipairs(M._window_stack) do if w.widget.books_note then note=w.widget end end
    t.ok(note and note:getInputText():find("ask myself"),"original Translator callback created ReaderBookmark note")
    t.shot("translationNote")
    note.books_cancel() t.wait(.25)
    t.ok(#ui.annotation.annotations==0,"cancelling translated note rolls back highlight")
    T.loadPage=function() return nil end
    translate()
    local msg=t.top()
    t.ok(msg.books_message and msg.text,"translator error stays a message")
    t.shot("translationError") M:close(msg) t.wait(.18) t.expect("selection")
end
