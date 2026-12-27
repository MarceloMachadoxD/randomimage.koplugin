# Comments

## Style

- Write comments in English.
- Use LuaLS annotations (`---@param`, `---@return`, `---@class`) on public functions of the pure modules (`ri_core`, `ri_cycle`, `ri_i18n`, `ri_settings`). The `---` and `@param` form is also valid LDoc.
- State the rule in plain words first. A requirement number is optional, and when used it always carries the spec folder name, for example `(random-image-wake 9.3)`. Never write a bare number, because it is ambiguous once the repo has more than one spec.
- In the shell modules (`main`, `ri_menu`, `ri_screensaver`, `ri_scheduler`) comment the why: KOReader and Kindle quirks, not what the code does line by line.
- Do not generate a documentation site.

## Credits for borrowed ideas

- Every file that uses an idea from another project carries a `Credit:` paragraph in its header comment. It names the project, author, license and URL, and says that only the idea is reused and the code is original.
- Current credit: WeatherLockscreen by Andreas Losel (AGPL-3.0, https://github.com/loeffner/WeatherLockscreen). It applies to `main.lua`, `ri_scheduler.lua`, `ri_screensaver.lua` and `ri_menu.lua`.
- If code is ever copied, keep the original copyright notice at the copied lines, mark the changes, and update the README Credits section. Do not keep the "code is original" wording in that case.
- Keep the README Credits section and these header comments consistent.
