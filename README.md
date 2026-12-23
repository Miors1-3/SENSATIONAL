# Sensational

Roblox UI/automation hub — desktop + mobile (Lynx / Delta).

## Drill City 512 navigation build (Delta / Lynx — 2026-12-22)

New navigation-only build with standalone bypass and Delta Android support is in
[`drillcity_512/`](drillcity_512/).

### Delta one-paste loadstring

Join the game first, then run this in the Delta terminal:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Miors1-3/SENSATIONAL/main/drillcity_512/delta_loader.lua?v=20261222a"))()
```

The loader downloads and runs `Sensational_VanguardNavPortable.lua` (embedded bypass +
navigation UI). Files:

- `drillcity_512/vanguard_bypass.lua` — standalone clean bypass
- `drillcity_512/Sensational_VanguardNav.lua` — navigation UI only (run bypass first)
- `drillcity_512/Sensational_VanguardNavPortable.lua` — one-file build
- `drillcity_512/delta_loader.lua` — Delta launcher

Delta/mobile changes: `MouseButton1Click` + `Activated` touch-safe buttons with 200 ms
de-dupe, executor-name detection (`identifyexecutor` → Delta), touch/drag/compact MiorUI,
no Shift/VirtualInputManager/Net.Sprint sprint (uses `WalkSpeed=18` with release watchdog),
and guarded optional executor APIs. Fly and the CFrame tunnel toggle are removed.

Status: syntax-checked; not yet live-verified on Delta hardware or after the latest
`[DrillCityVanguard] Action not allowed. (DC-…)` kicks. Use an alt.

## Loadstring

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Miors1-3/SENSATIONAL/main/Sensational.lua?v=9A11B57A"))()
```

## Latest — 9A11B57A

- Integrated adapted Serenity/Adonis block: closes Core.Anti threads, hooks Detected (single constant match), LocalPlayer.Kick, and Net.Fire RefreshHairs block
- Auto-rejoin/restart disabled; anti-AFK starts at load
- ESP inlined and OFF by default; tunnel CFrame travel optional default OFF
- Exact target, golden calc/sell, crypto rug bot, fence-free no-jump routes
- SHA-256: 9A11B57A1BD7224B5FAFF16A2E37807297A0F8D914F62E07BC13514E0B9BC3AA
