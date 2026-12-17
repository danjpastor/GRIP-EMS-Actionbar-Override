# GRIP-EMS Actionbar Overrides

A plugin for [GRIP-EMS](https://www.curseforge.com/wow/addons/grip-enhanced-macro-sequencer) that assigns sequences to normal, Druid-form, and skyriding action bars without editing GRIP-EMS itself.

## What's new in 1.0.90

- Bartender4 support for mouse clicks, keybinds, and the extra Retail bars. Inherited bindings preserve priority after skyriding.
- Retail mouse casting checks the sequence button's secure macro capability rather than the GRIP-EMS version number.

## What's new in 1.0.86

- Fixed Retail mouse clicks that advanced a sequence without casting. Mouse clicks and keybinds still share the same sequence state.
- Replacing or removing a sequence no longer lets the old button advance while the bar refreshes.
- Dropping a sequence onto the action bar no longer casts or advances it on release. A normal click afterward still works.

## Compatibility

- WoW Retail 12.1.7 and 12.1.5; WoW Forever 1.60.1.
- Requires GRIP-EMS with Plugin/Public API v3. The Retail mouse fix checks the sequence button, not a GRIP-EMS version number. WoW Forever retains its existing click behavior.
- Live smoke checks: Bartender4 mouse casting, keybind casting, and the assignment picker in Retail 12.1.7 with GRIP-EMS 2.4.27. Skyriding binding restoration, drag release, and retired buttons were checked offline.

## Installation and setup

1. Install GRIP-EMS and [Actionbar Overrides](https://www.curseforge.com/wow/addons/grip-ems-actionbutton-override) for the same WoW client.
2. Out of combat, unlock override editing if needed with `/gems aboverride edit on`.
3. Right-click a supported action slot to choose a sequence, or drag a sequence from the GRIP-EMS sequence list onto the slot. **Assigning to an occupied slot replaces its current action.**
4. Use the slot's keybind or left-click to run the sequence. Open settings with `/gems abo options`.

## Report a bug

[Open a GitHub issue](https://github.com/danjpastor/GRIP-EMS-Actionbar-Override/issues). Include your WoW version (Retail or Forever), GRIP-EMS and Actionbar Overrides versions, action-bar addon if any, and steps to reproduce. If it affects input, note whether it happens with a mouse click, keybind, or both.

## Features

- Right-click a supported normal/form or skyriding action slot to assign a GRIP-EMS sequence, including occupied slots, on clients that allow the picker to pass through native mouse input.
- First-class action-button discovery and key routing for Blizzard, ElvUI, and EllesmereUI Action Bars, with existing Bartender4 compatibility retained.
- Drag a sequence from the GRIP-EMS sequence list onto a supported action slot, including occupied slots.
- Global, per-specialization, and per-talent-loadout override profiles.
- Independent Normal/Caster, Druid form, and Skyriding assignment contexts.
- Secure actionbar key routing with modifier-variant support.
- Current/next/fixed sequence icons, normal/charge/loss-of-control cooldown swipes, usability dimming, range tint, pressed glow, labels, and tooltips.
- A native-style **Form Keybinds** section in the GRIP-EMS Keybind tab for reviewing and clearing inactive Druid form bindings.
- ABO bindings shown in **Keybinds by Spec** and form labels shown in **Current Keybind** when applicable.
- Diagnostic and repair commands.
- Defensive `/castsequence` and `/castrandom` cleanup for empty comma entries.
- Cached sequence visual data to reduce refresh cost on large or complex sequences.

Profile choices are shown only when the current client exposes the required specialization or saved-loadout identity APIs. On WoW Forever, assignments use the Global profile; saved specialization/loadout profile data is preserved for use on a client that supports those modes.

Assigning a sequence to an occupied normal/form slot removes its current action before applying the override. Opening or canceling the right-click picker leaves the action untouched. Assignment changes require being out of combat with edit mode unlocked.

If the client rejects the right-click picker layer, drag the sequence from the GRIP-EMS list and release it over the action button. Drag assignment is available on supported visible buttons even when the picker is unavailable.


## Third-party action bars

ABO detects the active player action-bar provider and attaches only to that provider's secure buttons, avoiding overlays and bindings on hidden Blizzard duplicates.

- **ElvUI:** Bars 1-10 and retail bars 13-15, using ElvUI's current binding-command map.
- **EllesmereUI Action Bars:** Secure `EABButton` frames, the paged main bar, custom Bar 9/10 bindings, and retail action pages 13-15.
- **Bartender4:** Existing click-button compatibility remains available.
- **Blizzard:** Used automatically when no supported replacement provider is active.

Equivalent physical action pages receive a canonical identity. This allows existing assignments to continue working after switching between supported providers where both addons expose the same action page and button. The original SavedVariables records are left intact until the assignment is edited or cleared.

## Druid form behavior

On Druids, assignments are scoped to the active main-bar context. The same visible action button can point to different GRIP-EMS sequences in Human/Caster, Cat Form, Bear Form, and Moonkin Form.

Out of combat, ABO keeps the tested 1.0.33 binding path unchanged. Before combat, it also preloads the saved Human/form routes into a separate secure combat-only layer so `[form:N]` state changes can switch the live sequence target without protected rebinding.

The visual texture for every saved inactive Druid context is also primed out of combat. This allows the first form switch after `/reload` to show its assigned sequence icon immediately in combat, even when the character logged in or reloaded in a form with no override on that slot. The same preload now includes the form-specific mouse-click target, so the visible action button becomes clickable on the secure form transition instead of waiting for a later Lua refresh. The cooldown renderer also uses the securely selected shapeshift spell as a fallback GCD source, so a newly revealed form sequence icon shows the form-change swipe even when its current sequence spell has not begun reporting that GCD yet.

Existing assignments created before form-context support remain on the normal Human/Caster context. Non-Druid stance/form/bonus bars are intentionally unsupported for now and remain suspended until tested class by class.

## Form Keybinds

On Druids, the GRIP-EMS Keybind tab includes a collapsible **Form Keybinds** section directly after **Pet Battle Keybinds**.

It shows every saved Human/form override in the active ABO profile, including bindings that belong to other sequences or inactive forms. Individual rows can be cleared without switching forms, and bulk clear controls are available for the selected sequence or all form contexts.

The section defaults to collapsed after login, reload, and reopening the GRIP-EMS window so it cannot first-paint over content below it.

## Skyriding behavior

Skyriding is treated as a separate main-bar context, following the same storage and secure-routing model used for Druid form bars. The same physical action button can therefore have one assignment on the normal bar and a different assignment on the skyriding page.

Assignments are created while the skyriding page is visible. Occupied skyriding ability slots are supported. Out of combat, ABO preloads a secure skyriding matrix that binds the slot's normal hotkey directly to the compiled GRIP-EMS sequence button. On the reviewed Retail combination, physical left-clicks run the step directly; other supported combinations retain the existing click route. Unassigned skyriding slots keep their native abilities.

Explicit skyriding assignments bypass GRIP-EMS's native pass-through decision, but keep its normal sequence execution body. GRIP's dismount preparation is allowed only when the game's **Auto Dismount in Flight** option is enabled; ABO does not inject a separate `/dismount` or `/cancelform` macro. Vehicle, possess, non-skyriding override, and pet-battle bars remain unsupported and continue to suspend Actionbar Overrides.

## Options

Open the full options panel with:

`/gems abo options`

The standalone legacy alias also remains available:

`/gemsabo options`

Basic plugin toggles are exposed through the GRIP-EMS Plugin API under `/gems options` > Plugins when that section is available.

## Commands

- `/gems abo status`
- `/gems abo options`
- `/gems aboverride on`
- `/gems aboverride off`
- `/gems aboverride edit on`
- `/gems aboverride edit off`
- `/gems aboverride repair`
- `/gems aboverride debug`
- `/gems aboverride clearall`
- `/gemsabo options`

## SavedVariables

Per-character settings are stored in:

`GRIPEMS_ABO_CHAR.actionBarOverrides`

On first load, the plugin can migrate earlier in-core prototype data from:

`GRIP_EMS_CHAR.actionBarOverrides`

## GRIP-EMS API integration

The plugin targets GRIP-EMS Plugin/Public API v3 and uses public APIs for sequence lists, sequence metadata, events, plugin settings, expanded runtime step data, authored step data, macro-stub lookup, plugin-owned slash commands, and UI frame registration.

Current/next sequence visuals consume the expanded runtime cursor supplied by `SEQUENCE_STEP_ADVANCED` and `GetSequenceList`, matching the execution order returned by `GetSequenceSteps`. The feature-detected `GetAuthoredSteps` API is used as a stable authored-order icon fallback.

A small compatibility bridge remains in `ActionBarOverrides/Compat.lua` for secure execution details the public API still does not expose, including routing to existing GRIP-EMS secure sequence buttons, reflecting ABO keybinds in the sequence UI, and drag support from the sequence list. Private method hooks are restored when the plugin is disabled so they follow the newer GRIP-EMS teardown lifecycle cleanly.

## Known limits

- Form Keybinds are intentionally limited to Druids for now.
- New or changed assignments still require an out-of-combat refresh; saved skyriding routes are preloaded so the supported bar transition itself can occur securely.
- Action-bar addons outside the explicitly supported providers may still need compatibility testing, especially when they create private secure buttons or custom binding commands.

### Bartender4

Bartender4 is optional. With it enabled, assign sequences on its regular action bars using the same picker or drag-and-drop flow. Both Bartender4 keybinds and inherited Blizzard bindings are recognized. Pet, stance-toggle, and vehicle/exit buttons are not override targets.
