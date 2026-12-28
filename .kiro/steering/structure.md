# Structure

## Plugin layout

```
randomimage.koplugin/
  _meta.lua              name, fullname, description, version (translated)
  main.lua               plugin class, lifecycle events (onSuspend, onResume, onCharging, onNotCharging, onCloseWidget)
  ri_settings.lua        typed access to settings
  ri_core.lua            pure logic: list, pick, validate, decide
  ri_pet.lua             pure validator of the MyFriend.PET status (pluginshare contract v1)
  ri_strip.lua           pure layout model of the status strip
  ri_strip_widget.lua    status strip builder and painter (shell)
  ri_cycle.lua           pure wake-cycle sequence with injected dependencies
  ri_i18n.lua            .po parser and translate()
  ri_menu.lua            Tools menu and Wallpaper_Menu patch
  ri_screensaver.lua     Screensaver.show wrapper and image widget
  ri_scheduler.lua       RTC and charging timer
  l10n/pt_BR/koreader.po Brazilian Portuguese translations
  l10n/templates/koreader.pot  English source strings
  spec/                  busted tests
  LICENSE                AGPL-3.0
  README.md              English documentation (default)
  README.pt-BR.md        Brazilian Portuguese documentation
  .kiro/steering/        product.md, tech.md, structure.md, reference.md
```

## Pure modules versus shell modules

- Pure (no KOReader requires, tested with busted): `ri_core`, `ri_cycle`, `ri_i18n`, `ri_pet`, `ri_settings`, `ri_strip`.
- Shell (touch KOReader, tested on emulator and device): `main`, `ri_menu`, `ri_screensaver`, `ri_scheduler`, `ri_strip_widget`.
- Keep decisions in the pure modules and keep the shell thin.

## Naming

- Settings keys in `G_reader_settings` use the prefix `randomimage_` (`randomimage_folder`, `randomimage_subfolders`, `randomimage_enabled`, `randomimage_interval_minutes`, `randomimage_min_battery`, `randomimage_last_image`).
- The wallpaper choice uses the existing KOReader key `screensaver_type` with the value `randomimage`.
- When `screensaver_type` is not `randomimage`, the plugin must not change any behavior.
