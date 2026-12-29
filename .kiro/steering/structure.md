---
inclusion: always
---

# Structure

## Plugin layout

```
randomimage.koplugin/
  _meta.lua              fullname, description, version (translated)
  main.lua               plugin class, lifecycle events (onSuspend, onResume, onCharging, onNotCharging, onCloseWidget)
  ri_settings.lua        typed access to settings
  ri_core.lua            pure logic: list, pick, validate, decide
  ri_pet.lua             pure validator of the MyFriendPet status (pluginshare contract v1)
  ri_strip.lua           pure layout model of the status strip
  ri_strip_widget.lua    status strip builder and painter (shell)
  ri_cycle.lua           pure wake-cycle sequence with injected dependencies
  ri_i18n.lua            .po parser and translate()
  ri_menu.lua            Tools menu and Wallpaper_Menu patch
  ri_screensaver.lua     Screensaver.show wrapper and image widget
  ri_scheduler.lua       RTC and charging timer
  l10n/pt_BR/koreader.po Brazilian Portuguese translations
  l10n/templates/koreader.pot  English source strings
  spec/                  busted tests (`*_spec.lua`, shared fakes in `spec/helpers`)
  LICENSE                AGPL-3.0
  README.md              English documentation (default)
  README.pt-BR.md        Brazilian Portuguese documentation
  .kiro/steering/        product.md, tech.md, structure.md, reference.md
```

- Modules live flat in the plugin root with the `ri_` prefix. `main.lua` and `_meta.lua` are the only exceptions (KOReader requires those names).
- Other folders (`docs`, `scripts`, `dist`) are not plugin code. Do not put plugin logic there.

## Pure modules versus shell modules

- Pure (no KOReader requires, tested with busted): `ri_core`, `ri_cycle`, `ri_i18n`, `ri_pet`, `ri_settings`, `ri_strip`.
- Shell (touch KOReader, tested on emulator and device): `main`, `ri_menu`, `ri_screensaver`, `ri_scheduler`, `ri_strip_widget`.
- Keep decisions in the pure modules and keep the shell thin: shell code only wires KOReader calls to pure functions.
- Never add a KOReader `require` to a pure module. Pass filesystem, rng, store, clock and similar dependencies in as arguments.
- Put new decision logic in a pure module with a matching `spec/<module>_spec.lua`.

### Adding a new module

1. Name it `ri_<name>.lua` in the plugin root.
2. Decide whether it is pure or shell, and list it in the layout above and in the matching list in this section.
3. For a pure module, add `spec/ri_<name>_spec.lua`.
4. Add it to the release whitelist.

## Naming

- Settings keys in `G_reader_settings` use the prefix `randomimage_` (`randomimage_folder`, `randomimage_subfolders`, `randomimage_enabled`, `randomimage_interval_minutes`, `randomimage_min_battery`, `randomimage_last_image`).
- The wallpaper choice uses the existing KOReader key `screensaver_type` with the value `randomimage`.
- When `screensaver_type` is not `randomimage`, the plugin must not change any behavior.
- Access settings only through `ri_settings`. Do not read or write `G_reader_settings` directly elsewhere.

## Localization

- User-visible strings are English in code, wrapped for translation, and added to `l10n/templates/koreader.pot` and `l10n/pt_BR/koreader.po`.
- Keep `README.md` and `README.pt-BR.md` in sync when behavior or settings change.
