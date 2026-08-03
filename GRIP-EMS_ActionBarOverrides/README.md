# GRIP-EMS Actionbar Overrides

**Current release:** 1.0.49

A GRIP-EMS plugin that lets you assign GRIP-EMS sequences to empty actionbar slots without editing GRIP-EMS core files.

## Requirements

- GRIP-EMS v2.3.7 or newer (latest published release reviewed: v2.3.16)
- GRIP-EMS Plugin/Public API v3

## Features

- Right-click an empty actionbar slot to assign a GRIP-EMS sequence.
- First-class action-button discovery and key routing for Blizzard, ElvUI, and EllesmereUI Action Bars, with existing Bartender4 compatibility retained.
- Drag a sequence from the GRIP-EMS sequence list onto an empty actionbar slot.
- Global, per-specialization, and per-talent-loadout override profiles.
- Druid-only independent Human/Caster, Cat Form, Bear Form, and Moonkin Form contexts.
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

Existing assignments created before form-context support remain on the normal Human/Caster context. Non-Druid stance/form/bonus bars are intentionally unsupported for now and remain suspended until tested class by class.

## Form Keybinds

On Druids, the GRIP-EMS Keybind tab includes a collapsible **Form Keybinds** section directly after **Pet Battle Keybinds**.

It shows every saved Human/form override in the active ABO profile, including bindings that belong to other sequences or inactive forms. Individual rows can be cleared without switching forms, and bulk clear controls are available for the selected sequence or all form contexts.

The section defaults to collapsed after login, reload, and reopening the GRIP-EMS window so it cannot first-paint over content below it.

## Skyriding and combat dismounts

ABO keeps its normal sequence binding prepared underneath skyriding. A separate high-priority secure pass-through layer temporarily gives the same key back to its original native WoW binding while the skyriding bar is active.

Because the sequence binding underneath is never removed, dismounting during combat can expose the ABO binding immediately without rebuilding protected bindings after combat ends.

Vehicle, possess, override, and pet-battle bars continue to fully suspend ABO.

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
- Secure binding changes cannot be rebuilt during combat; the skyriding pass-through design avoids that for the supported skyriding transition path.
- Action-bar addons outside the explicitly supported providers may still need compatibility testing, especially when they create private secure buttons or custom binding commands.


## Form-switch diagnostics

Read-only diagnostics remain available for validating secure Druid form routing:

- `/gems abo switchdebug on`
- Reproduce the form switch while in combat.
- `/gems abo switchdebug dump`
- `/gems abo switchdebug off`

The logger compares the active form context, expected binding matrix, last prepared secure matrix, active assignments, actionbar state, and skyriding driver state.
