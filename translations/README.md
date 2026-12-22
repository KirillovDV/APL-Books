# Translate APL-Books

KOReader selects the language on startup. Russian is inline in Lua. English is the fallback for missing translations.

1. Copy a few entries from [en.lua](../books.koplugin/books/locales/en.lua) to a new file such as `books.koplugin/books/locales/fr.lua`. Use the lowercase ISO language code without the region.
2. Keep the Russian key, punctuation, spaces and format specifiers. Change the value. Partial translations are welcome.
3. Run `python3 scripts/locales.py`. Switch KOReader to your language, restart and check narrow screens and dark mode. Attach screenshots with sample data.

```lua
return {
    ["Главная"]="Accueil",
}
```

Translations are Lua code. Review third-party files before installing them. Native dialogs and third-party plugins use their own translations.
