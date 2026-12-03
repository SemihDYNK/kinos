# First-run tutorial Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A step-by-step glass window that walks each profile through appearance, playback and services once, and can be replayed from the settings.

**Architecture:** New folder `lib/onboarding/` holds a pure step model, a per-profile "seen" flag, one dialog and one view per step. Service forms are extracted from their existing dialogs into widgets used by both. A small gate in `NavigationScaffold` opens the dialog; it is wired last.

**Tech Stack:** Flutter, Riverpod, SharedPreferences, existing theme tokens.

**Spec:** `docs/superpowers/specs/2026-12-03-tutoriel-demarrage-design.md`. Approved mock-up: https://claude.ai/artifact/3MeaKiTCTYvdJXWE832Zhe

## Global Constraints

- UI copy in French, hard-coded in `lib/onboarding/onboarding_strings.dart` (translations come with the distributable version).
- Theme tokens only (`lib/theme/app_theme.dart`); new sizes go in an `AppOnboardingLayout` class there.
- Window: `GlassDialog`, `barrierDismissible: false`. No keyboard shortcuts displayed.
- Every control reachable with arrow keys, with a visible focus (`FocusRing`).
- Step change: old content leaves, then new one enters (`AppMotion.swapOut` / `swapIn`).
- Each choice saves immediately through the same provider or setter as the settings pages. "Passer" and "Quitter" undo nothing.
- A service step is checked only when the service is configured; other steps are checked once passed with "Suivant".
- Sonarr/Radarr step only when `userProvider.policy?.isAdministrator == true`.
- No `jellyApiProvider` call from a widget. No new Drift table. No secret outside the existing secure stores.
- Never run build_runner. `fvm dart format` only on files we own. Each task: `fvm flutter test` green, then a local commit ending with `Co-Authored-By: Claude Sonnet 5.5 <noreply@anthropic.com>`. No push.
- Never `git add lib` blindly (`lib/graphify-out/` stays untracked).
- A configured service shows its state through the extracted form itself. For Sonarr/Radarr that is the filled card (key masked), not the "Configuré" tile of the mock-up.

## Review Focus

- Profile switched or logged out while the window is open → it closes, and the new profile's flag is untouched. (Task 3)
- Server settings still loading or null (`userConfiguration == null`) → the Lecture step shows disabled rows, no crash. (Task 5)
- Video playing, deep link or another route above the dashboard at start-up → the window does not open over it. (Task 10)
- Smallest desktop window (900×600) → nothing overflows; content scrolls, footer stays visible. (Task 3)
- "Aperçu" pressed twice quickly → one preview only, and under Linux the video is released only after it left the screen. (Task 1)

## File structure

| File | Responsibility |
|---|---|
| `lib/onboarding/intro_preview.dart` | Replays the start-up intro in an overlay. |
| `lib/onboarding/onboarding_steps.dart` | Step enum, list per profile, checked rule. Pure. |
| `lib/onboarding/onboarding_store.dart` | "Seen" flag per profile. |
| `lib/onboarding/onboarding_status.dart` | Which services are configured (Riverpod). |
| `lib/onboarding/onboarding_dialog.dart` | Window, rail, footer, navigation. |
| `lib/onboarding/onboarding_strings.dart` | French copy. |
| `lib/onboarding/onboarding_gate.dart` | When to open it. |
| `lib/onboarding/steps/*.dart` | One view per step. |

---

### Task 1: Intro preview (the risky part, first)

**Files:**
- Create: `lib/onboarding/intro_preview.dart`
- Modify: `lib/screens/shared/startup_video.dart` (add a non-shared factory), `lib/screens/settings/client_sections/client_settings_visual.dart` (tile "Aperçu de l'intro" under the style)
- Test: `test/onboarding/intro_preview_test.dart`

**Interfaces:**
- Produces: `static Future<StartupVideo?> StartupVideo.fresh()` (returns `_prepare()`, never touches `_shared`); `Future<void> showIntroPreview(BuildContext context, {required StartupIntroStyle style, required bool sound, Color? tint})`, completes when the overlay is gone.

The settings tile is an addition to the spec: it stays, and it is how the preview gets tried before the tutorial exists.

- [ ] **Step 1: Write the failing tests** (`StartupCurtain.frameCap = null; StartupCurtain.settleMax = Duration.zero;` as in the existing start-up tests; style `gallery`, `sound: false`)
  - `plays the intro then leaves the screen`: after `pumpAndSettle`-style pumping, `find.byType(StartupCurtain)` is `findsNothing` and the future completed.
  - `a second call while playing does nothing`: two calls, one pump → `findsOneWidget`.
  - `aurora uses the classic curtain`: `find.byType(classic.StartupCurtain)` is `findsOneWidget`.
- [ ] **Step 2:** `fvm flutter test test/onboarding/intro_preview_test.dart` → FAIL (missing file).
- [ ] **Step 3: Implement.** Same two phases as `splash_screen.dart`: a root-overlay curtain with `intro: true, word: true, onLogoReady`, then `onRevealed` removes it. The overlay absorbs input. `galaxy` awaits `StartupVideo.fresh()` (null → calculated intro), calls `startIntro()` immediately, and calls `release()` only after the entry is removed. `sound` prepares `StartupSounds`, plays `start()` / `clap()`, releases at the end. Never touch the start-up providers.
- [ ] **Step 4:** tests → PASS, then `fvm flutter test` → all green.
- [ ] **Step 5:** Commit `feat(onboarding): replay the start-up intro as a preview`. Rebuild Linux.
- [ ] **Step 6: Manual gate.** Ask the user to try the three styles from the settings, on Mac (CI build, push only if they say so) and on Linux when home. Galaxy under Linux is the crash risk. If it is not safe, stop and discuss the still-image fallback. Tasks 2–3 may proceed meanwhile.

### Task 2: Steps and "seen" flag

**Files:**
- Create: `lib/onboarding/onboarding_steps.dart`, `lib/onboarding/onboarding_store.dart`, `lib/onboarding/onboarding_status.dart`
- Test: `test/onboarding/onboarding_steps_test.dart`

**Interfaces:**
- Produces:
  - `enum OnboardingStep { welcome, appearance, playback, seerr, letterboxd, anilist, arr, done; bool get isService; }`
  - `List<OnboardingStep> onboardingSteps({required bool isAdmin})`
  - `bool onboardingChecked(OnboardingStep step, {required Set<OnboardingStep> visited, required Set<OnboardingStep> configured})`
  - `class OnboardingStore { const OnboardingStore(SharedPreferences prefs); static String key(String serverId, String userId); bool seen(String serverId, String userId); Future<void> markSeen(String serverId, String userId); }`
  - `final onboardingConfiguredProvider = Provider.autoDispose<Set<OnboardingStep>>`

- [ ] **Step 1: Failing tests**
  - `an admin gets the eight steps in order`: `onboardingSteps(isAdmin: true) == OnboardingStep.values`.
  - `a plain profile has no arr step`: no `arr`, length 7.
  - `a skipped service is not checked`: `onboardingChecked(seerr, visited: {seerr}, configured: {})` is false; true with `configured: {seerr}`.
  - `a passed non-service step is checked`: `appearance` in `visited` → true.
  - `seen is per profile`: `key('s','u') == 'onboarding:v1:s:u'`; marking `('s','u')` leaves `('s','v')` and `('t','u')` unseen.
  - `configured services`: overrides give Seerr credentials with url + cookie and one configured Radarr → `{seerr, arr}`; loading or error providers count as not configured.
- [ ] **Step 2:** run → FAIL.
- [ ] **Step 3: Implement.** Status reads `userProvider.seerrCredentials?.isConfigured`, `letterboxdFriendsAccountProvider`, `anilistConnectionProvider` (`valueOrNull != null`), `arrCredentialsProvider(service)` (either one configured).
- [ ] **Step 4:** run → PASS; full suite green.
- [ ] **Step 5:** Commit `feat(onboarding): steps and per-profile flag`.

### Task 3: The window, with Bienvenue and Terminé

**Files:**
- Create: `lib/onboarding/onboarding_dialog.dart`, `lib/onboarding/onboarding_strings.dart`, `lib/onboarding/steps/welcome_step.dart`, `lib/onboarding/steps/done_step.dart`
- Modify: `lib/theme/app_theme.dart` (`AppOnboardingLayout`: width 1000, height 620, rail 236, from the mock-up)
- Test: `test/onboarding/onboarding_dialog_test.dart`

**Interfaces:**
- Consumes: Task 2.
- Produces: `Future<bool> showOnboardingDialog(BuildContext context)` — `true` when finished or quit (to be marked seen), `false` when closed by a profile change. `Widget onboardingStepBody(OnboardingStep step, {required ValueChanged<OnboardingStep> onGo})`: later tasks add their case here; until then a step shows its title only.

- [ ] **Step 1: Failing tests**
  - `Commencer, Retour, Passer, Suivant move between steps`: welcome has no "Passer" and "Retour" is disabled; "Commencer" shows "Apparence".
  - `the rail jumps to a step`: tap "AniList" → AniList title.
  - `Terminer returns true`.
  - `Quitter asks first`: tap "Quitter le tutoriel" → confirmation; "Continuer" stays; "Quitter" returns true.
  - `Escape asks the same`.
  - `a profile change closes it with false` (change the `userProvider` override's id).
  - `the whole window works with the keyboard alone`: arrows + Enter reach "Suivant" from the initial focus.
  - `no overflow at 900×600`: `takeException()` is null on every step.
  - `the summary offers Configurer for unconfigured services only`, and pressing it jumps to that step.
- [ ] **Step 2:** run → FAIL.
- [ ] **Step 3: Implement.** `GlassDialog` + `Row(rail, Column(body, footer))`; body scrolls; rail cells are gélules like the mock-up; footer holds Retour, Passer, Suivant/Commencer/Terminer. Visited and current step live in the dialog's state. Close on scope change as `anilist_account_dialog.dart` does (`ref.listen` on `userProvider` id and serverId).
- [ ] **Step 4:** PASS; full suite.
- [ ] **Step 5:** Commit `feat(onboarding): tutorial window`.

### Task 4: Apparence

**Files:**
- Create: `lib/onboarding/steps/appearance_step.dart`, `lib/onboarding/steps/tint_preview.dart`
- Test: `test/onboarding/appearance_step_test.dart`

**Interfaces:**
- Consumes: `showIntroPreview` (Task 1); `setDetailTintVivid`, `setStartupIntroStyle`, `setStartupIntroMode`, `setStartupSound`, `clientSettingsProvider` (`selectedLocale`, `blurUpcomingEpisodes` via `setBlurEpisodes`).
- Produces: `class AppearanceStep extends ConsumerWidget`.

`tint_preview.dart`: two cards (Bridée, Vive), each a reduced fiche background using `DetailMeshPainter` fed by `PaletteService.forItem` and `zonesFor(page: true)` for the first item of `heroItemsProvider`; no item or fallback palette → `AppColors.heroFallback`, empty zones. `DetailMeshPainter` loses its `@visibleForTesting`.

- [ ] **Step 1: Failing tests**: choosing "Vive" sets `detailTintVividProvider` true and the preference; choosing "Aurore" sets `startupIntroStyleProvider`; each intro mode and the sound switch write their provider; "Épisodes sans spoil" flips `blurUpcomingEpisodes`; with no library item the step builds without exception; "Suivant" without touching anything leaves all preferences unset.
- [ ] **Step 2:** FAIL. **Step 3:** implement, labels reused from `startupIntroModeLabel` / `startupIntroStyleLabel` and the language menu of the visual settings. **Step 4:** PASS; full suite.
- [ ] **Step 5:** Commit `feat(onboarding): appearance step`.

### Task 5: Lecture

**Files:**
- Create: `lib/onboarding/steps/playback_step.dart`
- Test: `test/onboarding/playback_step_test.dart`

**Interfaces:**
- Consumes: `userProvider.notifier.updateAudioLanguagePreference(String?)`, `updateSubtitleLanguagePreference(String?)`, `updateSubtitleMode(SubtitlePlaybackMode?)`; `culturesProvider`; `videoPlayerSettingsProvider` (`nextVideoType`, `maxInternetBitrate`).
- Produces: `class PlaybackStep extends ConsumerWidget`.

"Épisode suivant automatique" keeps the settings' `AutoNextType` choices rather than a switch, so no existing value is lost.

- [ ] **Step 1: Failing tests**: each of the three language rows calls its notifier method with the chosen value; next-episode and quality rows update `videoPlayerSettingsProvider`; `userConfiguration == null` → the three server rows are disabled and nothing throws.
- [ ] **Step 2:** FAIL. **Step 3:** implement with the same item lists as `profile_settings_page.dart` and `player_settings_page.dart`. **Step 4:** PASS; full suite.
- [ ] **Step 5:** Commit `feat(onboarding): playback step`.

### Task 6: Seerr

**Files:**
- Modify: `lib/screens/settings/widgets/seerr_connection_dialog.dart` (extract the state into `class SeerrConnectionForm extends ConsumerStatefulWidget`; `SeerrConnectionDialog` keeps the constraints, header and close button and wraps it)
- Create: `lib/onboarding/steps/seerr_step.dart`
- Test: `test/onboarding/seerr_step_test.dart` (and keep every existing Seerr test green)

**Interfaces:**
- Produces: `const SeerrConnectionForm({super.key})`; `class SeerrStep extends ConsumerWidget`.

- [ ] **Step 1: Failing tests**: not configured → the step contains `SeerrConnectionForm` and no "Prochainement"; configured → a "Prochainement" switch calls `upcomingProvider.notifier.setEnabled`, and the region menu appears only when enabled; the dialog still shows its close button and contains the form.
- [ ] **Step 2:** FAIL. **Step 3:** implement; region list from `UpcomingStrings.regions`. Move code only: no behaviour change in the form. **Step 4:** PASS; full suite.
- [ ] **Step 5:** Commit `feat(onboarding): Seerr step`.

### Task 7: Letterboxd

**Files:**
- Modify: `lib/letterboxd/friends/letterboxd_friends_dialog.dart` (extract `LetterboxdFriendsPanel`: explanation, field or status, Relier/Délier/Synchroniser; the dialog keeps title and Fermer)
- Create: `lib/onboarding/steps/letterboxd_step.dart`
- Test: `test/onboarding/letterboxd_step_test.dart`

**Interfaces:**
- Produces: `const LetterboxdFriendsPanel({super.key})`; `class LetterboxdStep extends ConsumerWidget`.

- [ ] **Step 1: Failing tests**: unlinked → pseudo field and "Relier"; linked → "Relié à @name"; an invalid pseudo shows "Pseudo invalide"; "Importer votre historique" opens `LetterboxdImportDialog` over the tutorial and closing it returns to the step.
- [ ] **Step 2:** FAIL. **Step 3:** implement. The panel must not autofocus when embedded (`autofocus` parameter, true in the dialog). **Step 4:** PASS; full suite.
- [ ] **Step 5:** Commit `feat(onboarding): Letterboxd step`.

### Task 8: AniList

**Files:**
- Modify: `lib/anilist/anilist_account_dialog.dart` (extract `AnilistAccountPanel`: connection states, errors, busy bar; the dialog keeps title, Close and the pop on profile change)
- Create: `lib/onboarding/steps/anilist_step.dart`
- Test: `test/onboarding/anilist_step_test.dart`; `test/anilist/account_dialog_test.dart` stays unchanged and green

**Interfaces:**
- Produces: `const AnilistAccountPanel({super.key})`; `class AnilistStep extends StatelessWidget`.

- [ ] **Step 1: Failing tests**: no account → browser button and masked token field inside the step; account → name and sync switch, no token field.
- [ ] **Step 2:** FAIL. **Step 3:** implement. **Step 4:** PASS; full suite.
- [ ] **Step 5:** Commit `feat(onboarding): AniList step`.

### Task 9: Sonarr et Radarr

**Files:**
- Modify: `lib/arr/screens/arr_settings_screen.dart` (`_ArrServiceSettingsCard` becomes public `ArrServiceSettingsCard`)
- Create: `lib/onboarding/steps/arr_step.dart`
- Test: `test/onboarding/arr_step_test.dart`

**Interfaces:**
- Produces: `const ArrServiceSettingsCard({required ArrService service, super.key})`; `class ArrStep extends StatelessWidget`.

- [ ] **Step 1: Failing tests**: two cards, Radarr and Sonarr, prefilled from an in-memory credentials store; no qBittorrent text; two columns at 1000 px, one column when narrow, no overflow at 900×600.
- [ ] **Step 2:** FAIL. **Step 3:** implement inside the `ArrDesktopScope` the cards expect. **Step 4:** PASS; full suite.
- [ ] **Step 5:** Commit `feat(onboarding): Sonarr and Radarr step`.

### Task 10: Opening it, replaying it, documentation

**Files:**
- Create: `lib/onboarding/onboarding_gate.dart`
- Modify: `lib/widgets/navigation_scaffold/navigation_scaffold.dart` (wrap or attach the gate), `lib/screens/settings/profile_settings_page.dart` (tile "Revoir le tutoriel"), `CLAUDE.md` (feuille de route), `PROJET.md` (short section)
- Test: `test/onboarding/onboarding_gate_test.dart`

**Interfaces:**
- Consumes: `showOnboardingDialog`, `OnboardingStore`.
- Produces: `bool shouldShowOnboarding({required bool loggedIn, required bool seen, required bool pageReady, required StartupCurtainPhase curtain, required bool offline, required bool locked, required bool newWindow, required bool onDashboard})`; `class OnboardingGate extends ConsumerStatefulWidget { const OnboardingGate({required this.child, required this.onDashboard, super.key}); }`

- [ ] **Step 1: Failing tests**: true only when every condition holds (one test per blocking condition: seen, page not ready, curtain not `none`, offline, locked, new window, not on dashboard, logged out); gate opens once; finishing marks the profile seen; a `false` result does not; switching to another unseen profile opens it again; "Revoir le tutoriel" opens it even when seen.
- [ ] **Step 2:** FAIL. **Step 3:** implement; inputs are `startupPageReadyProvider`, `startupCurtainPhaseProvider`, `offlineStateProvider`, `lockScreenActiveProvider`, `argumentsStateProvider.newWindow`, and the router's top route being the dashboard. **Step 4:** PASS; full suite. Existing tests that mount `NavigationScaffold` mark their profile seen.
- [ ] **Step 5:** Commit `feat(onboarding): open on first run, replay from settings`. Rebuild Linux.
- [ ] **Step 6:** Ask the user to run through it on a real build before any release.
