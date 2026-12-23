# Sensational — Drill City place 512 navigation build (Delta / Lynx)

Navigation-only Drill City script for place `74600544691853` (placeVersion 512), with a
standalone Vanguard bypass and **Delta Executor (Android) support**.

## Delta / Android quick start

Join the game first (wait until your character is spawned), then paste this in the Delta
terminal:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Miors1-3/SENSATIONAL/main/drillcity_512/delta_loader.lua?v=20261222b"))()
```

The loader downloads `Sensational_VanguardNavPortable.lua` (embedded bypass + navigation
script) and runs it. It uses `game:HttpGet` with a `request` fallback and `loadstring`/`load`,
waits for the game and `DrillCityVanguardLink`, and writes its log to
`session_notes_<UserId>.log` through Delta's file functions when available.

## Files

| File | Use |
|---|---|
| `delta_loader.lua` | One-paste Delta loader; downloads and runs the portable build |
| `Sensational_VanguardNavPortable.lua` | All-in-one build (embedded bypass + navigation UI) |
| `Sensational_VanguardNav.lua` | Navigation UI only; run `vanguard_bypass.lua` first |
| `vanguard_bypass.lua` | Standalone clean bypass; no comments, 1,819 B |

## What changed for Delta / mobile

- **Touch-safe buttons.** The MiorUI buttons bind both `MouseButton1Click` and `Activated`
  with a 200 ms de-dupe gate, so taps work on Delta's Android client as well as desktop
  mouse input.
- **Executor name without an env probe.** The UI title no longer hardcodes "Lynx" and does
  **not** call `identifyexecutor` / `getexecutorname` at boot. `delta_loader.lua` sets
  `getgenv().__m_exec_name = "Delta"`; direct users see "Executor" unless they set it.
- **No Shift / VirtualInputManager / Net.Sprint sprint.** Sprint uses `WalkSpeed = 18`
  with stop/pause/low-stamina/watchdog release, so it needs no keyboard APIs.
- **Mobile UI.** Existing touch drag, compact tab rail, and mobile-only reopen button are
  retained (`TouchEnabled` / viewport checks in MiorUI).
- **Guarded optional calls.** `gethui`, `getconnections`, `firesignal`,
  `fireproximityprompt`, `appendfile`/`writefile`, `getgc`, hooks, etc. are wrapped in
  `pcall`/type checks. The simple bypass skips Adonis/Serenity/hook paths.
- **Delta bypass path.** The standalone bypass locates `ReplicatedStorage.DrillCityVanguardLink`,
  calls original `_attach(decoy)`, redirects Actor upvalues when the executor exposes them
  (`debug.getupvalues` or `getupvalue`), then replaces `module._attach` / `module.report`.
  If an executor lacks upvalue APIs, the module-field stubs and decoy `_attach` still run.

## Controls — Auto Box / navigation

Open the **Auto Box** tab → **Start Auto Box**. Navigation uses pathfinding with direct
steering, counter jumps and prompt fallbacks. `Auto sprint` is under **Config**.

- Fly tab and CFrame tunnel toggle are **removed**. Do not use old Fly builds.
- The script logs to `session_notes_<UserId>.log` if file APIs exist.

## Status / warning

This build is syntax-checked, not verified on Delta hardware or a clean live place-512
session after the latest kicks. Recent sessions received creator kicks:
`[DrillCityVanguard] Action not allowed. (DC-150D9)` and `(DC-41F61)`. The bypass and
sprint were both being tested; no claim of "undetected" is made. Use an alt.

Last code update: 2026-12-22.
