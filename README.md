# Sensational

Roblox UI/automation hub — desktop + mobile (Lynx / Delta).

## ⚠️ Old root script retired (2026-12-22)

The previous root `Sensational.lua` (`9A11B57A…`) was built for the old
`VanillaGuardLink` and defaults to hook-heavy mode (`__m_simple_bypass` was only true
when explicitly set). On current place 512 the link is `DrillCityVanguardLink`, so that
old guard never arms while its Adonis/Serenity/Net.Fire hooks still run. Sessions using
it were creator-kicked (`Action not allowed` / `suspicious activity`), often while an
auto job such as Golden Fries was running.

- Root `Sensational.lua` now forwards to the new loader below.
- Old source is archived at [`legacy/Sensational_9A11B57A.lua`](legacy/Sensational_9A11B57A.lua).
- Do **not** run the legacy file on place 512.

## Drill City 512 navigation build (Delta / Lynx — 2026-12-22)

Navigation-only build with standalone bypass and Delta Android support:
[`drillcity_512/`](drillcity_512/).

### Delta one-paste loadstring

Join the game first, then run this in the Delta terminal:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Miors1-3/SENSATIONAL/main/drillcity_512/delta_loader.lua?v=20261222b"))()
```

The loader marks the title as Delta, downloads and runs
`Sensational_VanguardNavPortable.lua` (embedded bypass + navigation UI), and waits for
`DrillCityVanguardLink`.

Files:

- `drillcity_512/vanguard_bypass.lua` — standalone clean bypass
- `drillcity_512/Sensational_VanguardNav.lua` — navigation UI only (run bypass first)
- `drillcity_512/Sensational_VanguardNavPortable.lua` — one-file build
- `drillcity_512/delta_loader.lua` — Delta launcher

Delta/mobile changes: `MouseButton1Click` + `Activated` touch-safe buttons with 200 ms
de-dupe, no `identifyexecutor`/`getexecutorname` call at boot (loader sets
`getgenv().__m_exec_name = "Delta"`), touch/drag/compact MiorUI, no Shift /
VirtualInputManager / Net.Sprint sprint (uses `WalkSpeed=18` with release watchdog), and
guarded optional executor APIs. Fly and the CFrame tunnel toggle are removed.

Status: syntax-checked; not yet live-verified on Delta hardware or after the latest
`[DrillCityVanguard] Action not allowed. (DC-…)` kicks. Use an alt. Golden Fries still
uses direct ShopBag fallback, inventory remotes and prompt fallbacks; test that path
separately.
