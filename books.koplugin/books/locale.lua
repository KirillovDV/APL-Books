-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Localize literals only. Never use book, file or chat text as lookup keys.
local language=(G_reader_settings:readSetting("language") or "en"):lower():match("^%a+") or "en"
local messages={}
if language~="ru" then
    local english=require("books/locales/en")
    messages=english
    if language~="en" and #language<=3 then
        local ok,additional=pcall(require,"books/locales/"..language)
        if ok and type(additional)=="table" then
            messages=setmetatable(additional,{__index=english})
        end
    end
end
return function(text)
    return messages[text] or text
end
