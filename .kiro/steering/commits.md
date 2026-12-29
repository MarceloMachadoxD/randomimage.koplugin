---
inclusion: always
---

# Commits

Kernel-style commits, kept short. Write them in English.

## Subject

- Format: `module: imperative summary`, lowercase after the colon, no period.
- Module is the file or area, without the `.lua` extension: `ri_core`, `ri_cycle`, `ri_menu`, `ri_screensaver`, `scheduler`, `main`, `i18n`, `l10n`, `docs`, `spec`, `steering`.
- Up to 72 characters. Use imperative mood: "fix", "add", "drop", not "fixed" or "adds".

## Body

- Optional for trivial changes. Skip it when the subject says everything.
- Otherwise leave a blank line, then explain why the change is needed and what was wrong before. The diff already shows what changed.
- Wrap at 72 columns. Plain prose, no bullet lists, no headings, no emojis.
- Mention the user-visible effect or the requirement number when it matters, for example `Requirement 7.2`. When citing a requirement, always name the spec folder (a bare number is ambiguous).

## Rules

- One logical change per commit. Do not mix a fix with a refactor or a formatting change.
- Every commit leaves the tests passing (`busted`). Run it before committing.
- When behavior or settings change, include the matching `l10n` and README (`README.md`, `README.pt-BR.md`) updates in the same commit, or in a separate `docs:` commit.
- Do not commit generated files, local paths or secrets.
- Do not rewrite published history: no force push, no amending or rebasing pushed commits.
- Do not push unless asked.

## PowerShell

- Commit with one `-m` flag per paragraph (`git commit -m "subject" -m "body"`). Avoid here-strings and multi-line quoted messages.
- Chain dependent commands in separate calls, because `&&` is not available in Windows PowerShell 5.1.

## Example

```
ri_cycle: suspend even when pick() raises

A decode error in pick() aborted the cycle before suspend(), leaving
the Kindle awake until the battery drained. Wrap the call in pcall and
log the error so the cycle always reaches suspend().

Requirement 6.2 from spec folder .kiro/specs/random-image-wake.
```
