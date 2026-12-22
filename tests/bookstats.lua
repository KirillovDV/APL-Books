return function(t)
    t.wait(3.15)
    local ui=t.reader()
    local stat=ui.statistics
    t.ok(stat:isEnabled() and stat.id_curr_book,"current book has a native statistics id")
    local n=ui.document:getPageCount()
    local conn=require("lua-ljsqlite3/init").open(require("datastorage"):getSettingsDir().."/statistics.sqlite3")
    local now=os.time()
    for i=1,6 do
        conn:exec(string.format("INSERT INTO page_stat_data VALUES(%d,%d,%d,%d,%d)",stat.id_curr_book,i,now-i*86400,60*i,n))
    end
    conn:close()
    t.tap(578,805) t.press("toc") t.press("tools") t.press("statistics")
    t.press("statMenu") t.press("statbook")
    local f=t.expect("statbook"):f()
    print("STAT",f.summary.time,f.summary.days,f.summary.pages, f.minutes)
    t.ok(f.summary.time>=1260 and f.summary.days>=6,"duration and days for the selected edition")
    t.ok(f.days[os.date("%Y-%m-%d",now-86400)].duration==60,"yesterday on book chart")
    t.ok(f.minutes and f.minutes>0,"time remaining from real page durations")
    t.wait(.9) t.shot("statbook")
    t.press("chart") t.expect("calendar")
    t.press("back")
    t.layer():close() t.wait(.21)
    t.swipe(320,840,"north",520) t.wait(1.21)
    local s=t.expect("home")
    local b=s.owner:catalog().history[1]
    t.shot("estimated")
    t.ok(b and b.minutes and b.minutes>0,"estimated minutes persist across close without cross-book data")
end
