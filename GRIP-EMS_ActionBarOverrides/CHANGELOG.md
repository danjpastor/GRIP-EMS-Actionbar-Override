# Changelog

## 1.0.90

- Preserve priority for inherited Bartender4 keys when restoring the normal bar after skyriding.

## 1.0.89

- Retail mouse casting now checks for the needed GRIP-EMS button capabilities rather than requiring an exact GRIP-EMS version.

## 1.0.88

- Enable the verified Retail mouse-click route for GRIP-EMS 2.4.27. Keyboard routing is unchanged.

## 1.0.87

- Add Bartender4 support for keyboard and mouse assignments on its regular action bars, including Retail bars 13–15. Follow the active action slot and refresh after paging and bar changes.

## 1.0.86 - Retail click edge cases

- Ignore retired GRIP sequence buttons during the action bar refresh delay.
- Prevent the mouse release used to drop a GRIP sequence from casting or advancing it. The next ordinary click still works.

## 1.0.85 - Retail mouse click

- Execute the current GRIP step on the physical Retail left-click, without delegating a second click. The mouse and keyboard continue sharing the GRIP sequence state.
- The direct mouse path is scoped to audited GRIP-EMS 2.4.25 on Retail; other clients retain their existing route.

## 1.0.84 - WoW Forever Sequence Drops

- Allow sequence drops when the client cannot set up the right-click picker's mouse input layer.
- Resolve the action button under the mouse at release, with support for occupied slots and the existing edit and combat restrictions.
- Review the addon against GRIP-EMS v2.4.23, including its public API and secure sequence button compatibility.

## 1.0.83 - Combat-End Picker Refresh Cost

- Replaced per-button combat-end listeners with one shared picker refresh, avoiding repeated full action-bar scans after every fight even when no override slots are assigned.
- Coalesced action-button visibility changes so showing or hiding a group of buttons does not rescan the full bar once per button.
- Kept immediate sequence-drop preflight, native spell/item dragging, hover forwarding, right-click assignment, and secure combat visibility behavior.
- Offline event-dispatch and assignment regressions pass; the reported in-game pause and full freeze still require confirmation on the affected clients. GRIP-EMS core and character data are unchanged.

## 1.0.82 - Hover and Sequence Drop Recovery

- Restored action-button hover and tooltips beneath the right-click assignment layer.
- Restored sequence drops when the mouse focus is the assignment layer instead of the native action button.
- Ordinary spell/item cursor drags bypass the assignment layer so the native action button receives them normally.
- Retained occupied-slot replacement, right-click assignment, and edit/combat restrictions.

## 1.0.81 - Sequence List Layout and Occupied Action Slots

- Moved the drag-and-drop hint below both sequence-list filter checkboxes and reserved its wrapped height above the sequence rows. The hint reflows when the sidebar is resized or reopened.
- Drag-and-drop and right-click sequence assignment now accept occupied normal/form action slots. Selecting a valid sequence removes the slot's current action and applies the override; merely opening or canceling the picker leaves the action intact.
- Retired the old empty-slots-only restriction so existing saved settings do not block occupied-slot assignment.
- Right-click assignment captures the picker click before the native action can execute, while ordinary clicks and tooltips continue to use the action button underneath. Picker input follows bar visibility, supported contexts, and edit/plugin settings.
- If removing the current action fails, the previous assignment and its original storage key are restored and the held action is returned to the slot when possible.
- Assignment changes remain blocked during combat, restricted bar contexts, or locked edit mode.

## 1.0.80 - WoW Forever and GRIP-EMS 2.4.22 Compatibility

- Added WoW Forever's Interface 16001 and Retail 12.1.5 Interface 120105 to the add-on TOC.
- Wrapped optional client event registration so missing specialization, talent-loadout, loss-of-control, or action-bar events do not stop the rest of ActionBar Overrides from initializing.
- Profile mode choices now follow the APIs available on the current client. On WoW Forever, which does not expose specialization/loadout identity, assignments resolve to Global while any saved profile preference and profile data remain intact for clients that support them.
- Reviewed the v2.4.22/API v5 release: the plugin/API v3 handshake, sequence-list and step-event cursor fields, SecureActionButton click-body structure, and sequence-list row initializer used by ActionBar Overrides remain compatible.
- Confirmed GRIP's v2.4.22 multi-keybind addition retains `GetKeybind()` as the first key, preserves `ClearKeybind(seqName)`, and provides `GetAllKeybinds()`; ActionBar Overrides already uses that resolved full map for explicit-key conflict detection.
- Kept GRIP's v2.4.22 per-key list/remove controls and native loadout/spec layout intact; the legacy Clear button now remains usable for an ABO-only assignment when GRIP has no native key to list.
- No SavedVariables migration is required.

## 1.0.79 - GRIP-EMS 2.4.0 Source Audit

- Completed a private-source compatibility audit against the actual GRIP-EMS v2.4.0 release archive.
- Confirmed Plugin/Public API v4 remains additive and the API v3 contract used by ActionBar Overrides is still present.
- Confirmed `/gems keys` builds its sequence inventory directly from GRIP-EMS SavedVariables and the resolved per-loadout keybind matrix; it does not use `KeybindManager:GetKeybind()` for sequence discovery.
- Restored the proven 1.0.77 `GetKeybind()` / `ClearKeybind()` compatibility bridge on GRIP-EMS 2.4.0. The API-v4 special case introduced in 1.0.78 was unnecessary and could hide ABO-only assignments from existing GRIP UI/HUD reads.
- Confirmed GRIP-EMS 2.4.0 per-loadout keybind resolution uses `GetLastSelectedSavedConfigID()` and `GetAllKeybinds()`; ABO's explicit-key conflict policy consumes the resolved matrix correctly.
- Confirmed Hold While Channeling / release-at-max runs inside the same live secure click body ABO delegates to. The skyriding patch still changes only GRIP's two skyriding branches and leaves the new channel-hold block intact.
- Retained the 1.0.78 vararg-transparent `Engine.BuildExecuteString` wrapper so compiler arguments are forwarded unchanged.
- All gameplay routing, saved-loadout identity, Druid form handling, mounted/skyriding behavior, cooldown/GCD visuals, and secure click routing remain identical to the user-tested 1.0.77 runtime.
- No SavedVariables migration is required.

## 1.0.78 - Preliminary GRIP-EMS 2.4.0 Compatibility Hardening (superseded by 1.0.79)

- Audited ActionBar Overrides against the published GRIP-EMS 2.4.0 API, keybind, channel-hold, repair, and secure-binding changes.
- GRIP-EMS API v4 is additive; ActionBar Overrides continues to require API v3 so GRIP-EMS 2.3.7+ remains supported.
- On GRIP-EMS API v4+, ActionBar Overrides no longer globally replaces `KeybindManager:GetKeybind()` or `ClearKeybind()`. This prevents `/gems keys` from mistaking an ActionBar Override slot assignment for a native GRIP sequence key.
- The existing GRIP Keybind Tab integration now reads the native key directly when the legacy compatibility hook is not installed, preserving ABO key display and its Clear action without changing GRIP core keybind methods.
- Made the private `Engine.BuildExecuteString` compatibility wrapper vararg-transparent so future/current GRIP compiler arguments are forwarded unchanged.
- Preserved the live secure sequence click body when applying the targeted skyriding override patch, so GRIP-EMS 2.4.0 Hold While Channeling / release-at-max logic is not replaced by an older body.
- Updated reviewed-core metadata to GRIP-EMS v2.4.0.
- No SavedVariables migration is required.

## 1.0.77 - Saved Talent Loadout Identity Fix

- Fixed per-loadout ActionBar Override profiles still resolving to the same profile when switching saved talent loadouts inside one specialization.
- Stops using `C_ClassTalents.GetActiveConfigID()` as a saved-loadout identity; that API represents the specialization's shared working talent config and does not change between saved loadouts.
- Uses `C_ClassTalents.GetLastSelectedSavedConfigID(specID)` as the primary saved-loadout identity, with the GRIP-EMS loadout manager as a compatibility fallback.
- Validates selected saved-config IDs against the current specialization before using them, preventing stale cross-spec IDs during specialization transitions.
- Preserves the 1.0.76 saved override routing fix and all secure form, skyriding, cooldown, and combat behavior.

## 1.0.76 - Saved Override Routing Fix

- Fixed a saved ActionBar Override visually showing the newly selected GRIP-EMS sequence while its hotkey could still fire an older GRIP sequence from the native action slot.
- `Only empty slots` now applies only when creating a new normal/form assignment; an already-saved assignment remains authoritative if the underlying native slot later becomes occupied.
- Keeps live binding resolution consistent with the existing overlay and prepared normal/skyriding routing paths.
- Fixes stale old-sequence fallback after sequence reassignment, `/reload`, and per-loadout profile restoration without changing secure combat/form/skyriding behavior.

## 1.0.75 - Per-Loadout Profile Switching Fix

- Restored true per-saved-talent-loadout ActionBar Override profiles on current WoW clients.
- Added direct handling for `SELECTED_LOADOUT_CHANGED` and `ACTIVE_COMBAT_CONFIG_CHANGED`.
- GRIP-EMS `LOADOUT_CHANGED` now reconciles the active ABO profile immediately instead of relying only on a coalesced delayed refresh.
- Switching loadouts now clears the previous loadout's overlay/bindings and loads that loadout's own saved overrides.
- New overrides are saved into the currently active loadout profile as intended.

## 1.0.74 - Secure Click Delegate Hotfix

- Fixed the Blizzard `SecureTemplates.lua` `IsForbidden` nil-method error that could occur after the 1.0.73 mounted/skyriding secure overlay transition.
- Replaced combat-time `clickbutton` target rewrites with separate normal and skyriding secure route buttons configured out of combat.
- The secure skyriding state handler now switches only route visibility and never stores a restricted `GetFrameRef()` proxy in Blizzard's delegated-click attribute.
- Rejects invalid or forbidden sequence-button delegates before they can be assigned to a secure click route.
- Preserves the mounted `/reload` icon restoration, combat-dismount hotkey restoration, cooldown behavior, Druid routing, profiles, and SavedVariables.

## 1.0.73

- Fixed the missing normal sequence icon after reloading while mounted, entering combat, and dismounting.
- Normal and skyriding overlay parents now switch through the same secure state driver as their hotkey routes.
- Added dormant normal-overlay preparation for non-Druid characters so combat dismounts do not require protected frame creation or visibility changes.
- Preserved Druid form routing, cooldown behavior, skyriding assignments, and SavedVariables.

## 1.0.72 - Combat Dismount Route Restoration

### Fixed

- Fixed normal GRIP-EMS sequence bindings not returning after starting combat while mounted and then dismounting.
- Mounted skyriding refreshes no longer rebuild the dormant normal binding owner from the visible skyriding action page.
- Prepares normal/caster direct-assignment routes independently of the currently displayed page, so the secure skyriding route can release back to them immediately in combat.
- Preserves previously prepared macro-stub routes while mounted when they do not conflict with a direct assignment.
- Keeps skyriding assignments, native skyriding pass-through, Druid form routing, cooldown behavior, and SavedVariables unchanged.

## 1.0.71 - Release Cleanup Crash Hotfix

- Fixed `_textureValueEquals` being removed during the 1.0.70 cleanup while the overlay icon refresh still called it.
- Restores the small texture comparison helper exactly as used by the tested 1.0.69 renderer.
- Prevents sequence overlay refreshes and the Diagnostics transition refresh from erroring.
- No secure routing, cooldown selection, skyriding, options, API, or SavedVariables behavior changes.

## 1.0.70 - Release Cleanup

- Removed the retired form-switch debug capture console and its event-time snapshot timers now that secure Druid routing is stable.
- Removed the obsolete native action-button icon mutation path; sequence artwork now has one authoritative overlay-based renderer.
- Removed the empty legacy skyriding pass-through driver superseded by the secure skyriding context router.
- Removed dead callbacks, unexposed setters, no-op migration blocks, and stale test-build commentary.
- Fixed the Diagnostics **Reset visuals** action so it rebuilds overlays from the actual overlay registry instead of referencing an undefined variable.
- No SavedVariables migration or intended gameplay, cooldown, Druid form, or skyriding behavior changes.

## 1.0.69 - Sequence Step Cooldown Isolation

### Fixed

- Fixed a completed sequence step's longer spell cooldown remaining over the icon for the next step.
- Separates the current step's own spell cooldown from the shared global cooldown instead of requesting one combined timer.
- A full spell cooldown is now shown only when it belongs to the spell represented by the currently displayed sequence icon.
- The global-cooldown swipe is selected independently through the API's `isOnGCD` state and remains available when enabled.
- Clears the previous DurationObject and bypasses the visual refresh throttle whenever the displayed sequence step changes.
- Restricts the Druid shapeshift fallback to the form-change GCD only, preventing a form spell's longer cooldown from covering the sequence.
- Preserves the native action-bar swipe styling introduced in 1.0.68 and all secure Druid/skyriding behavior.

## 1.0.68 - Native Action-Bar Cooldown Styling

### Changed

- Updated GRIP-EMS sequence cooldown swipes to match Blizzard's normal action-button appearance.
- Removed the bright leading edge from the custom cooldown sweep.
- Disabled the completion bling/glow animation.
- Uses the same black 80%-opacity swipe tint as the native action bar.
- Insets the cooldown sweep to the same visual boundary as Blizzard action buttons.
- Preserves all 1.0.67 cooldown detection and rendering fixes, including normal cooldowns, charges, loss of control, global cooldowns, and Druid form transitions.

## 1.0.67 - Cooldown Swipe Rendering Repair

### Fixed

- Fixed all GRIP-EMS sequence cooldown swipes being suppressed on current WoW clients.
- Current cooldown APIs return zero-span DurationObjects for inactive timers; Actionbar Overrides now checks the companion non-secret `isActive` fields before choosing loss-of-control, charge, normal, or global-cooldown timers.
- Prevents an inactive loss-of-control timer from clearing the cooldown frame before the real spell cooldown can render.
- Uses the public step spell ID when available, with the parsed spell name retained as a compatibility fallback.
- Explicitly keeps swipe drawing enabled on custom cooldown frames and restores visibility on the legacy numeric fallback path.
- Preserves the 1.0.64-1.0.66 Druid form icon, secure click-routing, and form-GCD fixes without SavedVariables changes.

## 1.0.66 - Druid Form Global Cooldown Swipe

### Fixed

- Fixed a newly revealed Druid form sequence icon not showing the global-cooldown swipe caused by the form change.
- Uses the shapeshift spell from the securely selected form context as a GCD-only fallback when the new sequence step does not yet expose the active global cooldown.
- Forces the combat-safe form-transition visual pass to bypass the ordinary 50 ms cooldown-refresh throttle.
- Clears stale cooldown timing state when an override visual is deactivated or hidden.
- Retains the 1.0.64 first-combat icon preload, the 1.0.65 immediate secure click routing, skyriding behavior, and SavedVariables schema without migration.

## 1.0.65 - Immediate Druid Form Click Routing

### Fixed

- Fixed the visible Actionbar Override button briefly remaining unavailable or retaining its previous click target after an in-combat Druid form switch.
- Preloads a per-action-button mouse-click route for every saved Human/Caster, Cat, Bear, and Moonkin context alongside the existing secure hotkey matrix.
- The secure Druid form handler now switches the hotkey target and overlay click target together during the same protected `[form:N]` transition.
- Switching to a form with no override securely hides and disarms the previous override click layer so the native action button remains available.
- Retains the 1.0.64 first-combat icon preload, direct skyriding execution, and SavedVariables schema without migration.

## 1.0.64 - First-Combat Druid Icon Preload Fix

### Fixed

- Fixed saved Cat, Bear, Moonkin, or Caster sequence icons being absent during the first in-combat form switch after `/reload` when the login form had no override on that slot.
- Inactive saved Druid contexts now prime a dormant visual overlay out of combat, matching the secure form routes that were already preloaded.
- Combat-safe form refreshes now treat the assignment selected by the secure Druid matrix as authoritative even when the native form slot contains an ability.
- Switching into an unassigned form still removes the previous form's sequence artwork immediately.
- Does not alter the working secure Druid bindings or skyriding execution path.

## 1.0.63 - Combat Form Visual Deactivation Fix

### Fixed

- Fixed a Cat Form sequence icon remaining visible after switching back to an unassigned Moonkin or Caster-form slot during combat.
- Combat-safe visual refreshes now actively hide stale sequence artwork when the secure Druid matrix switches to a context with no override.
- Keeps the protected overlay and preloaded secure key routing untouched, so the correct native action continues to fire while Blizzard's native icon becomes visible immediately.
- Clears stale visual caches so returning to the assigned form resolves and displays the current sequence icon correctly.

## 1.0.62 - Direct Skyriding Execution and Combat Form Visual Fix

### Fixed

- Replaced the skyriding macro `/click` handoff with direct secure bindings to GRIP-EMS compiled sequence buttons. This prevents the sequence cursor from advancing while WoW blocks the actual spell action.
- Mouse clicks on assigned skyriding slots now use the same direct secure click delegation as existing normal and Druid-form overrides.
- Explicit skyriding assignments bypass only GRIP-EMS's native skyriding pass-through branch.
- GRIP-EMS's dismount preparation now runs only when the game's `autoDismountFlying` option is enabled. The addon does not inject its own `/dismount` or `/cancelform` macro commands.
- Restored the original 1.0.49 Druid secure combat driver unchanged.
- Fixed Druid form icons remaining on the previous form's sequence during combat by resolving visuals from the active secure form matrix instead of lagging readable form APIs.

### Changed

- Added a dedicated secure skyriding context driver that is preloaded out of combat and activates only on the skyriding page.
- Normal, Druid-form, and skyriding assignments remain independent, while unsupported vehicle, possess, generic override, and pet-battle bars continue to suspend the addon.
- Unassigned skyriding keys fall back to their native action-bar commands.

## 1.0.61 - Skyriding Context Reimplementation

### Added

- Rebuilt skyriding support from the clean 1.0.49 codebase.
- Treats the skyriding page as an independent action-bar context, matching the existing Druid form-bar model.
- Allows assignments on occupied skyriding ability slots without changing the empty-slot rule for normal bars.
- Preloads secure skyriding bindings and switches them in combat through the existing context driver.
- Executes assigned sequences through the real visible skyriding button using GRIP-EMS's native key-down sequence handoff.

### Changed

- Removed the old native skyriding pass-through layer from assigned keys. Unassigned slots continue to use their native abilities.
- Skyriding assignments remain separate from normal and Druid-form assignments.
- Skyriding overlays are visual-only so clicks reach the actual securely armed action button.

## 1.0.49 - Charge and Loss-of-Control Cooldowns

### Added

- Added WoW 12.1 `C_Spell.GetSpellChargeDuration` support so charge-based spells show their active recharge swipe even while another charge remains available.
- Added `C_Spell.GetSpellLossOfControlCooldownDuration` support so crowd-control and other loss-of-control lockouts can be represented on override buttons.
- Added lightweight refresh handling for `LOSS_OF_CONTROL_ADDED` and `LOSS_OF_CONTROL_UPDATE`.

### Changed

- Cooldown duration objects now use a secret-safe priority order: loss of control, active charge recharge, then normal spell cooldown.
- The existing **Include global cooldown swipe** setting is now passed directly to `GetSpellCooldownDuration` through its `ignoreGCD` argument.

### Compatibility

- No new SavedVariables, profile migration, or secure binding changes are required.
- Blizzard, ElvUI, EllesmereUI, Bartender4, Druid form routing, and skyriding behavior are unchanged from 1.0.48.

## 1.0.48 - World of Warcraft 12.1 Compatibility

### Added

- Added World of Warcraft 12.1 (`120100`) to the supported interface versions.
- Added package metadata recording GRIP-EMS v2.3.16 as the latest reviewed core while preserving API v3 / v2.3.7 as the minimum supported baseline.

### Changed

- Switched override cooldown swipes to `C_Spell.GetSpellCooldownDuration` and `Cooldown:SetCooldownFromDurationObject` whenever available, keeping protected cooldown values opaque and combat-safe.
- Corrected the modern `C_Spell.IsSpellUsable` wrapper to consume its two-value return signature.
- Hardened cooldown, usability, and range fallbacks so secret values are never compared, converted, or forwarded into legacy cooldown setters.
- Clears stale cooldown visuals when neither the duration-object path nor a proven-safe legacy path can render.

### Compatibility

- Audited the 12.1 PTR action-bar and spell API sources. The button registration model, secure action templates, shapeshift APIs, binding APIs, and action-slot APIs used by Actionbar Overrides remain available.
- Reviewed the published GRIP-EMS v2.3.15-v2.3.16 release notes; no Plugin/Public API change is documented. Revalidated every API v3 method used by this addon against the available v2.3.7 API source baseline.
- Existing profiles, assignments, Druid form contexts, third-party action-bar mappings, and SavedVariables require no migration.

## 1.0.47 - Third-Party Action Bar Support

### Added

- Added first-class support for **EllesmereUI Action Bars**, including its secure `EABButton` frames, custom Bar 9/10 binding commands, paged main bar, and retail action pages 13-15.
- Expanded **ElvUI** support to all current player action bars: bars 1-10 and retail bars 13-15.
- Added an action-bar provider layer that selects the active replacement bar instead of scanning hidden Blizzard duplicates.
- Added canonical button identities so equivalent assignments can follow the player between Blizzard, ElvUI, EllesmereUI, and existing Bartender4 frames without rewriting SavedVariables.
- Added provider reporting to Actionbar Override diagnostics.

### Changed

- Added explicit ElvUI and EllesmereUI binding-command maps so secure overrides resolve the same keys used by each action-bar addon.
- Updated Druid main-bar detection for EllesmereUI and Bartender4 button frames while preserving the existing secure form-routing architecture.
- Updated inactive Druid form matrices to resolve keys from the currently active action-bar provider rather than a hidden frame from a previous provider.
- Added delayed provider refreshes after ElvUI, EllesmereUI, Bartender4, Dominos, or `PLAYER_LOGIN` initialization.
- Updated repair and diagnostics so valid cross-provider assignments are not incorrectly treated as missing or stale.

### Compatibility

- Existing profiles, sequences, assignments, and form-context records remain compatible.
- No destructive SavedVariables migration is performed; legacy frame-name assignments are resolved through the new canonical compatibility layer.
- Blizzard action bars and the previous Bartender4 integration remain supported.

## 1.0.46 - GRIP-EMS 2.3.7 API Compatibility

### Changed

- Updated the runtime requirement to GRIP-EMS Plugin/Public API v3 and documented GRIP-EMS v2.3.7 as the supported core baseline.
- Updated current/next visual tracking to consume the expanded runtime step cursor from `SEQUENCE_STEP_ADVANCED` and `GetSequenceList`, matching the execution order returned by `GetSequenceSteps`.
- Added feature-detected `GetAuthoredSteps` support as the stable authored-order icon fallback before using private editor internals.
- Made the private `KeybindManager` and `BuildExecuteString` compatibility hooks reversible when the plugin is disabled.
- Hid plugin-owned Sequence List and Keybind Tab additions during plugin teardown and restored them when re-enabled.
- Replaced the hard-coded diagnostics version with the installed addon metadata version.

### Compatibility audit

- Verified the secure sequence button attributes and Engine, KeybindManager, SequenceList, and KeybindTab compatibility surfaces used by the addon are still present in GRIP-EMS v2.3.7.
- Confirmed Druid secure form routing, skyriding pass-through, profile storage, and assignment formats require no migration.
- No SavedVariables schema or existing override assignment behavior was changed.

## 1.0.44 - Secure Druid Form State Handler Test

- Replaced the non-firing combat form AttributeTemplate callback with a SecureHandlerStateTemplate.
- Druid combat, form, and blocked/special-bar transitions now run through `_onstate-*` secure handlers.
- Keeps the 1.0.33 out-of-combat binding path and working skyriding pass-through unchanged.
- Retains the copyable form-switch diagnostics for verification.

## 1.0.43 - Combat Form Driver Dispatch Fix

- Replaced the compound Druid combat/form state driver with independent secure combat, form, and suspension state drivers.
- Fixed the combat form routing layer remaining `nil` for an entire fight and never activating the preloaded form sequence routes.
- Stopped rechecking inactive saved form assignments against the currently visible action slot while preloading combat routes.
- Expanded Form Switch Debug output to show the secure combat gate, live form state, and suspension state separately.
- Preserved the tested 1.0.33 out-of-combat binding path and skyriding pass-through behavior.

## 1.0.42 - In-Combat Druid Form Secure Routing

- Added a combat-only secure Druid form-routing layer based on the 1.0.41 debug findings.
- Keeps the tested 1.0.33 out-of-combat binding behavior unchanged.
- Preloads Human/Caster and saved Druid form sequence targets while out of combat, then switches only the high-priority combat route through secure `[form:N]` state changes.
- Prevents the previous form's sequence from leaking into an unassigned form by falling back to the native key action for that context.
- Preserves the 1.0.33 skyriding pass-through and combat-dismount behavior.
- Retains the copyable `switchdebug` diagnostics for verification.

## 1.0.41 - Copyable Form Switch Debug Log

- Kept the 1.0.40 read-only form-switch diagnostics unchanged.
- Changed `/gems abo switchdebug dump` to open a copyable multiline log window instead of printing the full log into chat.
- The full log is selected automatically so it can be copied immediately with Ctrl+C.
- Added Select All, Clear, and Close controls.

## 1.0.40 - Druid Form Switch Diagnostics

- Reset runtime behavior to the tested 1.0.33 baseline.
- Added opt-in, read-only form-switch diagnostics for the in-combat secure binding issue.
- Added `/gems abo switchdebug on|off|dump|clear|snapshot`.
- Logs active form/context data and compares expected versus last prepared secure key routes without changing bindings.

## 1.0.33 - Package Cleanup

### Changed
- Cleaned and consolidated the README so it reflects the current feature set and 1.0.32 skyriding architecture instead of older test-build notes.
- Simplified addon metadata and removed the redundant dependency declaration while keeping `RequiredDeps: GRIP-EMS`.
- Normalized changelog heading structure.
- No runtime, secure-binding, visual, saved-variable, or assignment behavior was changed from the tested 1.0.32 build.

## 1.0.32 - Secure Skyriding Pass-Through Layer

### Fixed
- Reworked the 1.0.31 combat-dismount fix so ABO no longer needs to restore its sequence binding after leaving skyriding.
- Keeps the normal ABO sequence binding live at low priority while a separate high-priority secure layer temporarily passes the same key through to its original native WoW binding during skyriding.
- Splits skyriding bar, mounted state, and Druid Travel Form state into independent secure drivers. If `bonusbar:5` remains stale after a combat dismount, the mounted/form state can still clear the temporary pass-through layer and expose the already-live ABO binding immediately.
- Preserves normal vehicle, possess, override-bar, and pet-battle suspension behavior.
- Unbound generated modifier keys are securely consumed during skyriding instead of falling through to the underlying ABO variant binding.

## 1.0.31 - Clean 1.0.22 Baseline + Combat Dismount Fix

### Fixed
- Rebased the addon on the last working 1.0.22 codebase, discarding the experimental 1.0.23-1.0.30 skyriding routing changes.
- Preserved the prepared secure ABO binding matrix while skyriding so combat lockdown does not require a protected rebuild after dismount.
- Changed the secure skyriding suspend condition to require either a mounted state or an active form, allowing a mounted combat dismount to restore ABO even when `bonusbar:5` remains stale.
- Preserved prepared secure overlay wiring while the special bar is active and added a combat-safe visual reconciliation pass for mounted dismounts.
- Kept vehicle, possess, override, and pet-battle suspension behavior unchanged.

## 1.0.22 - Druid-Only Form Keybind Scope

- Restricted Form Keybinds/form-context management to Druids for now.
- Druid Human, Cat Form, Bear Form, and Moonkin Form support remains enabled.
- Other class shapeshift/stance/bonus bars are treated as unsupported special bars and continue to suspend Actionbar Overrides instead of exposing form-context assignments.
- The GRIP-EMS Keybind tab only injects the Form Keybinds dropdown on Druids, reducing risk for untested class-specific stance APIs.

## 1.0.21 - Sequence Execution Performance Guard

- Added cached public sequence step snapshots so ABO does not request a fresh full step list from GRIP-EMS after every actionbar/cooldown event.
- Added per-step icon/spell detail caching and cached fallback auto-icon detection for large or complex sequences.
- Reuses the last resolved overlay icon while the secure sequence button is still on the same step, reducing redundant parsing after ordinary keypress events.
- Invalidates cached sequence data when GRIP-EMS reports sequence create/update/delete events.

## 1.0.20 - Castsequence Guard Hardening

- Added a defensive macrotext guard around GRIP-EMS secure step loading.
- Sanitizes empty comma entries in `/castsequence` and `/castrandom` lines before the secure button receives macrotext.
- Prevents Blizzard `CastSequenceManager` failures such as `C_Item.IsEquippableItem(itemInfo)` when a sequence contains a trailing comma, duplicate comma, or otherwise empty castsequence token.
- Leaves valid castsequence entries, reset clauses, and conditionals intact.


## 1.0.19 - Form Keybinds Reopen Collapse

### Fixed

- Form Keybinds now collapses when the GRIP-EMS window/keybind tab is hidden, so reopening the window cannot first-paint an expanded stale layout over the content below it.
- Added pre-show collapse handling before GRIP-EMS lays out the Keybind tab, preventing intermittent overflow after closing the window with Form Keybinds expanded.
- Kept the section expandable during normal use; it simply resets closed on window/tab reopen.

## 1.0.18 - Keybind Display Cleanup

### Changed

- Keybinds by Spec now shows ABO-created bindings as plain keybind values only, without `ABO:` prefixes or form-name suffixes in the spec rows.
- The main Current Keybind display still shows the active form name for form-context ABO bindings, such as `1 (Cat Form)` or `2 (Human)`.
- Existing ABO storage, form-context routing, and clear/manage behavior are unchanged.

## 1.0.17 - Keybind Tab Form Context Display

### Added

- Actionbar Override bindings now appear in **Keybinds by Spec** for the appropriate specialization row.
- Form-context ABO bindings show their form name next to the displayed keybind, such as `1 (Cat Form)`, `2 (Bear Form)`, or `3 (Human)`.
- The main current-keybind display now adds the active form name when the displayed keybind is coming from an ABO form/actionbar override.

### Changed

- Keybind tab integration remains display-only and does not write ABO actionbutton assignments into GRIP-EMS' native keybind saved variables.

## 1.0.16 - Form Keybinds Early Collapse

### Fixed
- Form Keybinds now resets to collapsed during addon load before the GRIP-EMS Keybind tab is first rendered.
- Prevented the one-frame layout pop/overflow that could appear after `/reload` when Form Keybinds had been left expanded in the previous session.

## 1.0.15

### Changed
- Form Keybinds now always defaults to collapsed after login/reload, even if it was left expanded in the previous session.
- The section can still be expanded normally during the current session, but the expanded state is no longer carried across fresh addon loads.

## 1.0.14

### Fixed
- Form Keybinds rows now derive the displayed form name from the saved form context when an older assignment saved a boolean label such as `true`.
- Shapeshift/form context capture now handles API return-shape differences more defensively so new assignments do not save `true` as the form label.
- Form Keybinds layout now schedules delayed reflow passes when the Keybind tab opens, fixing saved-open dropdowns overlapping the per-talent-loadout hint after `/reload`.


## 1.0.13 - Form Keybinds Full Context Overview

### Changed
- Updated the GRIP-EMS Keybind tab **Form Keybinds** dropdown to show every saved Human/form override in the active ABO profile, even when the override belongs to a different sequence than the one currently selected.
- Rows that match the currently selected sequence are marked as `selected` while other saved form bindings remain visible for management.
- Renamed the selected-sequence bulk clear button to **Clear Selected Sequence** to clarify that the dropdown itself is no longer filtered to only the selected sequence.


## 1.0.12 - Form Keybinds Human Context and Hint Reflow

### Fixed
- Moved the GRIP-EMS `Per-talent-loadout keybinds: coming soon` hint below the injected Form Keybinds section so expanded form rows no longer cover it.
- Updated the Form Keybinds dropdown to include the Druid no-form/caster context as **Human** when the character has native form contexts.
- Clear Selected Forms and Clear All Forms now include the Human/no-form context when shown in the Form Keybinds dropdown.


## 1.0.11 - Form Keybinds Layout Reflow

### Fixed
- Updated the Keybind tab Form Keybinds dropdown so expanded content participates in the tab layout instead of visually overflowing on top of controls below it.
- Reanchored the lower keybind helper text beneath the injected Form Keybinds section during expand/collapse refreshes.
- Preserved the native Vehicle Keybinds / Pet Battle Keybinds / Form Keybinds ordering.

## 1.0.10 - Form Keybinds Dropdown

### Changed
- Replaced the separate ABO Forms popup with a native-looking collapsible **Form Keybinds** section in the GRIP-EMS Keybind tab.
- The new section appears directly after **Pet Battle Keybinds**.
- Form override bindings can now be viewed from caster/normal form without switching into each form.
- Added per-row **Clear** buttons inside the Form Keybinds section.
- Added **Clear Selected Forms** for the selected sequence and **Clear All Forms** for the active ABO profile.
- Kept form override runtime behavior unchanged; inactive form bindings are shown for management only.

## 1.0.9 - Keybind Tab Form Override Manager

### Added

- Added a compact Actionbar Override summary to the GRIP-EMS Keybind tab for the currently selected sequence.
- Added an **ABO Forms** manager popup from the Keybind tab so normal/caster and inactive form-bar override bindings can be viewed without switching forms.
- Added per-row clear buttons for inactive form overrides, allowing Cat Form, Bear Form, Moonkin Form, and other form-context assignments to be removed from the Keybind tab.
- Added bulk clear actions for all form overrides on the selected sequence or all Actionbar Override bindings on the selected sequence.

### Changed

- The GRIP-EMS Keybind tab now reflects Actionbar Override form-context bindings even when that form bar is not currently active.
- Actionbar Override key display remains context-aware so inactive form bindings are visible for management without changing the secure runtime binding behavior.

## 1.0.8 - Form Bar Override Contexts

### Added

- Added class form/stance actionbar context support so Druid Cat Form, Bear Form, Moonkin Form, and similar shapeshift/stance bars can have independent Actionbar Override assignments.
- Active form assignments are stored with a form-specific context key instead of the legacy flat button key, preventing normal/caster `ActionButton` overrides from bleeding into form bars.
- Picker, tooltips, status output, diagnostics, and the Override Manager now display the active bar context for easier testing.

### Changed

- Normal class form/stance bonus bars are no longer treated as suspended special bars. Vehicle, possess, override, pet battle, and non-class temporary bars still suspend Actionbar Overrides so skyriding/vehicle behavior remains protected.
- Added `## Group: GRIP-EMS` addon metadata for cleaner CurseForge/Wago client grouping with the main GRIP-EMS addon.
- Existing 1.0.7 and earlier flat assignments remain compatible and continue to represent the normal/caster actionbar context.

## 1.0.7 - GRIP-EMS API v3 Integration

### Changed

- Added GRIP-EMS Plugin API v3 owned slash-command registration for `/gems abo`, `/gems aboverride`, and `/gems actionbar`, avoiding direct replacement of the core `/gems` slash dispatcher on modern GRIP-EMS builds.
- Updated EMS macro-stub slot detection to prefer the public `GetSequenceMacroIndex` API before falling back to legacy macro-body parsing.
- Updated current/next step icon and tooltip resolution to prefer the public `GetSequenceSteps` API for default sequence buttons, keeping variant overrides on the compatibility path.
- Updated options frame theme registration to prefer the public `GRIPEMS.API.UI:RegisterPanelFrame` hook, with the older internal theme bridge retained as a fallback.
- Added `GEMS_UI_LAYOUT_APPLY` subscription so sequence-list drag integration and plugin settings polish are re-applied after GRIP-EMS layout changes.

### Compatibility

- Kept the existing secure actionbar compatibility bridge for button routing, keybind reflection, and sequence-list drag support because those secure surfaces are still intentionally outside the public API.
- Kept Plugin API v2 compatibility fallbacks for older GRIP-EMS builds.

## 1.0.6 - Keypress Refresh Noise Reduction

### Fixed

- Stopped ordinary action button presses from running the full Actionbar Overrides restore/mid/late/settled refresh cycle.
- Reclassified `ACTIONBAR_UPDATE_STATE` and `UPDATE_SHAPESHIFT_USABLE` as lightweight visual-update events instead of full actionbar transition events.
- Kept real actionbar transitions, skyriding, vehicle, override, possess, and pet battle suspend/restore handling unchanged.

## 1.0.5 - Actionbar Refresh Loop Guard

### Fixed

- Stopped repeated `ACTIONBAR_SLOT_CHANGED` noise from running the full restore/mid/late/settled Actionbar Overrides refresh chain many times per second.
- Added an action-slot state signature check so native button repaints only refresh ABO when visible action slot contents actually changed.
- Added a short quiet window around addon-triggered native action button refreshes so they cannot bounce back into ABO as fake slot-change events.
- Coalesced cooldown/usability visual refresh events so cooldown swipe updates do not rebuild override visuals excessively.

## 1.0.4 - Rounded Icons and Cooldown Stability

### Fixed

- Override icons now reuse the native action button icon mask when available and otherwise inset under the stock button border so edges match normal spell icons more closely.
- Fixed a 1.0.3 regression where cooldown/usability refresh events could redraw the addon-owned icon texture while skyriding or another special action bar was active.
- Cooldown swipe rendering no longer forces the cooldown frame visible after every update and now coalesces rapid cooldown refresh bursts; Blizzard's cooldown widget controls visibility, preventing repeated right-click assignment flicker when cooldown swipe is enabled.
- Cooldown swipe and override visuals are now hidden while the overlay is inactive or suspended, preventing stale visuals from appearing over skyriding buttons.

## 1.0.3 - Button Layering and Assignment Flicker Fix

### Fixed

- Assigned override icons now draw as addon-owned textures on the real action button below border art, while the secure overlay remains input-only. This prevents the GRIP icon from appearing above the action button border on some specs/button skins.
- Added a short assignment grace window so transient action-slot repaint states immediately after right-click assignment do not hide/show the override repeatedly.
- Avoided redundant icon texture reapplication when the resolved sequence icon has not changed.
- Inset hover, pushed, and press-glow textures so overlay feedback no longer covers the outer button border.

## 1.0.2 - Profile Isolation and Icon Stability

### Fixed

- Active override state now clears immediately when changing specialization or saved talent loadout, then reloads only the assignments saved for the new active profile.
- Per-loadout saved profiles now include the specialization ID in their internal key, preventing stale loadout IDs from leaking assignments across specs during swaps.
- Right-click assignment visuals now render on the secure overlay instead of repeatedly fighting Blizzard's native empty-slot icon refresh, preventing repeated icon flashing after assigning an override.
- Fresh installs now default to **Per saved talent loadout** profile mode. The Global profile mode remains available in options.

## 1.0.1 - First Stable CurseForge Release

This is the first stable CurseForge release of **GRIP-EMS Actionbar Overrides**.

### Added

- Assign GRIP-EMS sequences to empty actionbar slots through right-click selection.
- Drag GRIP-EMS sequence rows onto empty actionbar slots for quick assignment.
- Saved override profiles for global, specialization, and saved talent loadout contexts.
- Secure actionbar key routing so assigned slots can trigger GRIP-EMS sequence buttons.
- Button visuals for assigned sequence icons, labels, cooldowns, usability dimming, range tinting, tooltips, and pressed glow.
- Override Manager options panel with diagnostics and repair tools.
- GRIP-EMS-themed options styling when opened through `/gems abo options`.
- Basic plugin settings exposed through the GRIP-EMS Plugin API where supported.

### Fixed

- Skyriding, vehicle, possess, override, bonus, temp shapeshift, and pet battle bars now suspend Actionbar Overrides visuals and live key routing while those special bars are active.
- Skyriding actionbar icons now repaint correctly when entering skyriding without needing to hover the button.
- Assigned GRIP override icons now refresh correctly after leaving skyriding without needing to press the hotkey.
- Entering skyriding no longer flickers the overridden button icon by restoring stale saved textures over Blizzard's updated skyriding icon.
- Cooldown rendering avoids unsafe comparisons against protected/secret cooldown values on modern WoW clients.

### Notes

- Requires **GRIP-EMS v2.2.0 or newer** with Plugin API v2.
- This addon does not modify GRIP-EMS core files.
- Earlier internal test builds are intentionally omitted from this public stable changelog.
