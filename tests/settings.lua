local settings={
    language = "ru",
    virtual_keyboard_enabled = true,
    keyboard_layout = "ru",
    home_dir = "/tmp/Books",
    screen_dpi = 300,
    color_rendering = false,
    plugins_disabled = { hello=true },
    last_migration_date = 20260731,
    filemanager_show_hidden_files = false,
    filemanager_show_unsupported = false,
    -- Set the initial brightness using the SDL power driver.
    night_mode = true,
    auto_save_settings_interval_minutes = 0,
}
local profile=os.getenv("TEST_PROFILE")
if profile=="disabled" then
    settings.plugins_disable_external=true
elseif profile=="light" then
    settings.night_mode=false
elseif profile=="fresh" then
    settings.night_mode=nil
elseif profile=="basic" then
    settings.plugins_disabled={hello=true,statistics=true,coverbrowser=true,gestures=true,opds=true}
    settings.lock_home_folder=true
elseif profile=="classic" then
    settings.books_ui={startup=false,reader=false,style=false}
end
if os.getenv("TEST_CASE")=="indicators" then settings.copt_status_line=0 end
if os.getenv("TEST_CASE")=="welcome" then
    settings.language="en"
else
    settings.books_ui=settings.books_ui or {}
    settings.books_ui.introduced=true
end
return settings
