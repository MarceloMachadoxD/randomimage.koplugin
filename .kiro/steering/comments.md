---
inclusion: fileMatch
fileMatchPattern: ['**/*.lua']
---

# Comments

## Style

- Write comments in English.
- Pure modules (`ri_core`, `ri_cycle`, `ri_i18n`, `ri_pet`, `ri_settings`, `ri_strip`): annotate public functions with LuaLS tags (`---@param`, `---@return`, `---@class`). The `---` plus `@param` form is also valid LDoc.
- Shell modules (`main`, `ri_menu`, `ri_screensaver`, `ri_scheduler`, `ri_strip_widget`): comment the why, meaning KOReader and Kindle quirks. Do not narrate what the code does line by line.
- State the rule in plain words first. A requirement reference is optional. When used, always include the spec folder name, for example `(random-image-wake 9.3)`. Never write a bare number, because it is ambiguous when the repo has more than one spec.
- Do not generate a documentation site.

## Credits for borrowed ideas

- Every file that uses an idea from another project carries a `Credit:` paragraph in its header comment. It names the project, author, license and URL, and says that only the idea is reused and the code is original.
- Current credit: WeatherLockscreen by Andreas Losel (AGPL-3.0, https://github.com/loeffner/WeatherLockscreen). It applies to `main.lua`, `ri_scheduler.lua`, `ri_screensaver.lua` and `ri_menu.lua`.
- If code is ever copied, keep the original copyright notice at the copied lines, mark the changes, and update the README Credits section. Drop the "code is original" wording in that case.
- Keep the README Credits section (`README.md` and `README.pt-BR.md`) and the header comments consistent.
