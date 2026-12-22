-- Only used in Docker with the SDL emulator. Never present in release archives.
local M = require("ui/uimanager")
local Device = require("device")
local G = require("ui/geometry")
local Event = require("ui/event")
assert(Device:isEmulator())
local name = os.getenv("TEST_CASE")
local test = {}
function test.top() return M:getTopmostVisibleWidget() end
function test.fm() return require("apps/filemanager/filemanager").instance end
function test.reader() return require("apps/reader/readerui").instance end
function test.ui() return test.reader() or test.fm() end
function test.shot(filename)
    M:_repaint()
    local bb = Device.screen.bb
    print("SHOT", filename, bb:getWidth(), bb:getHeight(), bb:getInverse())
    local layer=test.layer()
    if filename~="failure" and layer and layer==test.top() and layer.scale then
        for _,h in ipairs(layer.hits) do
            local x,y=(h.x+h.w/2)*layer.scale,(h.y+h.h/2)*layer.scale
            assert(x>=0 and x<=bb:getWidth() and y>=0 and y<=bb:getHeight(),
                "off-screen control "..tostring(h.id).." in "..filename)
        end
    end
    Device.screen:shot("/out/" .. filename .. ".png")
end
function test.layer()
    local ui=test.ui()
    return ui and ui.books and ui.books.layer
end
function test.press(id,kind)
    local s=assert(test.layer(),"Books layer is missing")
    local function lookup()
        for _,b in ipairs(s.hits) do if b.id==id then return b end end
    end
    local b=lookup()
    if not b and (s:f().pages or 1)>1 then
        local start=s:f().page
        for i=1,s:f().pages do
            if i~=start then
                s:f().page=i s:refresh() test.wait()
                b=lookup()
                if b then break end
            end
        end
    end
    if not b then
        for _,hit in ipairs(s.hits) do print("HIT",hit.id) end
        error("no "..id.." on "..tostring(s:f().name))
    end
    local w,h=Device.screen:getWidth(),Device.screen:getHeight()
    test.gesture(kind or "tap",(b.x+b.w/2)*s.scale*636/w,(b.y+b.h/2)*s.scale*848/h)
end
function test.expect(name)
    local s=test.layer()
    test.ok(s and s:f().name==name,"screen "..name)
    return s
end
function test.wait(seconds) coroutine.yield(seconds or 0.08) end
function test.gesture(ges,x,y,props)
    local e = props or {}
    e.ges = ges
    e.pos = G:new{x=math.floor(Device.screen:getWidth()*x/636), y=math.floor(Device.screen:getHeight()*y/848), w=1, h=1}
    e.time = require("ui/time").now()
    M:sendEvent(Event:new("Gesture",e))
    test.wait()
end
function test.tap(x,y) test.gesture("tap",x,y) end
function test.swipe(x,y,dir,dist)
    test.gesture("swipe",x,y,{direction=dir,distance=dist or 330})
end
function test.dialog(title)
    for i=#M._window_stack,1,-1 do
        local w=M._window_stack[i].widget
        if w.books_owner and (not title or w.title==title) then return w end
    end
    error("no form "..tostring(title))
end
function test.submit(str)
    local w=test.dialog()
    w:setInputText(str)
    w.books_confirm()
    test.wait(.15)
end
function test.ok(b,label)
    assert(b,label)
    print("PASS",label)
    return b
end
function test.stack()
    for i,v in ipairs(M._window_stack) do
        local w=v.widget
        print("STACK",i,w.name, w.title, w.text and tostring(w.text):sub(1,60), w.books_layer, w==test.ui())
    end
end
local co = coroutine.create(function()
    -- A cold cache can still have a timed first-run notification above the
    -- reader. Let KOReader dismiss it itself, never close a dialog in a test.
    for i=1,70 do
        local top=test.top()
        if test.ui() and top and (top==test.ui() or top==test.layer() or not top.timeout) then break end
        test.wait(.1)
    end
    dofile("/tests/"..name..".lua")(test)
end)
local function nextStep()
    local ok, seconds = coroutine.resume(co)
    if not ok then
        print("FAILED "..debug.traceback(co,tostring(seconds)))
        test.stack()
        pcall(test.shot,"failure")
        os.exit(1)
    end
    if coroutine.status(co)=="dead" then
        print("ALL PASSED "..name)
        M:quit(0)
    else
        M:scheduleIn(seconds, nextStep)
    end
end
M:scheduleIn(0.55, nextStep)
