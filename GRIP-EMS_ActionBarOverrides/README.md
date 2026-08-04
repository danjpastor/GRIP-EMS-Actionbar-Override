# GRIP-EMS Actionbar Overrides

## Skyriding context

Skyriding is handled as its own action-bar context, like a Druid form bar. Assign a sequence directly to a visible skyriding slot; the assignment remains separate from the same button on the normal bar and routes directly to the compiled GRIP-EMS sequence button.
Normal and skyriding mouse routes are prepared as separate secure buttons before combat. The protected state driver switches only their visibility, avoiding restricted frame proxies in Blizzard's delegated-click attributes while still restoring the normal icon and click route immediately after an in-combat dismount.

**Current release:** 1.0.74

A GRIP-EMS plugin that assigns GRIP-EMS sequences to normal, Druid-form, and skyriding action-bar contexts without editing GRIP-EMS core files.

## Requirements

- GRIP-EMS v2.3.7 or newer (latest published release reviewed: v2.3.16)
- GRIP-EMS Plugin/Public API v3

## Features

- Right-click an empty normal/form slot, or a visible occupied skyriding slot, to assign a GRIP-EMS sequence.
- First-class action-button discovery and key routing for Blizzard, ElvUI, and EllesmereUI Action Bars, with existing Bartender4 compatibility retained.
- Drag a sequence from the GRIP-EMS sequence list onto an empty normal/form slot or a visible skyriding slot.
- Global, per-specialization, and per-talent-loadout override profiles.
- Independent Normal/Caster, Druid form, and Skyriding assignment contexts.
- Secure actionbar key routing with modifier-variant support.
- Current/next/fixed sequence icons, normal/charge/loss-of-control cooldown swipes, usability dimming, range tint, pressed glow, labels, and tooltips.
- A native-style **Form Keybinds** section in the GRIP-EMS Keybind tab for reviewing and clearing inactive Druid form bindings.
- ABO bindings shown in **Keybinds by Spec** and form labels shown in **Current Keybind** when applicable.
- Diagnostic and repair commands.
- Defensive `/castsequence` and `/castrandom` cleanup for empty comma entries.
- Cached sequence visual data to reduce refresh cost on large or complex sequences.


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

Assignments are created while the skyriding page is visible. Occupied skyriding ability slots are allowed even when **Only empty slots** is enabled. Out of combat, ABO preloads a secure skyriding matrix that binds the slot's normal hotkey directly to the compiled GRIP-EMS sequence button. Mouse clicks use the same direct secure delegation already used by normal and Druid-form overrides. Unassigned skyriding slots keep their native abilities.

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
