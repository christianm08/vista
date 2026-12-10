# Condom report: Vista

2026-12-10 · mode: full (extends the 2026-11-18 quick pass) · checked by Claude with the Condom skill

> This is an automated first pass, not legal advice and not a penetration test. It lists what was checked, what was found and what
> wasn't looked at. Items marked **lawyer** need one.

## What would hurt first
Nothing in the quick ten is a live risk. Vista has no server, no database, no accounts of its own, no payments and no trackers,
so eight of the ten checks have nothing to hit. The two that apply (keys and repo history) came back clean.

1. The app quietly contacts Google, TMDB, epg.lat and GitHub from the user's device, and nothing tells users so → add a short
   "what Vista connects to" note to the README / Settings, and optionally bundle the fonts so Google is never contacted. **Who:** Claude (on your go).
2. If you ever build a release with `--dart-define=TMDB_KEY=…`, that key is inside the `.exe`/`.apk` and anyone can pull it out
   → keep releases key-free as the README says (today's code supports that). **Who:** owner.
3. No third item worth raising at this scope.

## Do these now (owner)
- [ ] Nothing urgent. No exposed key was found in the code or in any of the 17 commits.

## The app
- **What it is:** Flutter client for Android, Android TV and Windows (`app/`), plus a pure-Dart library (`vista_resolver/`). IPTV
  player (M3U, Xtream Codes) and streaming-service catalogue. Source: `README.md`, `app/pubspec.yaml`.
- **Backend / database:** none. All data stays on the device (JSON files under the app folder, secrets in
  `flutter_secure_storage`). Source: `app/lib/data/*_store.dart`.
- **Logins:** none of its own. Users enter their own Xtream credentials and, optionally, their own TMDB key; both go to the
  system keychain (`source_store.dart:222`, `tmdb_store.dart:27`). Backups exclude passwords, keys and the PIN (`backup.dart:19`).
- **Money:** none. Free, distributed as GitHub release `v1.0.0` (repo `christianm08/vista`, **public**).
- **Third parties contacted from the device:** `api.themoviedb.org` / `image.tmdb.org` (`vista_resolver/lib/src/tmdb.dart`),
  `epg.lat` (`epg_store.dart`), `raw.githubusercontent.com` + `api.github.com` for tv-logos (`channel_logos.dart`),
  Google Fonts (`theme.dart:263`, `GoogleFonts.getFont`, no fonts bundled in `pubspec.yaml`), plus whatever IPTV servers the user adds.
- **Trackers / analytics / crash reporting / ads:** none (no Firebase, Sentry, Crashlytics, analytics or ad SDKs in code or deps).
- **AI, uploads, email, SMS:** none.
- **Assumed (not asked; correct me if wrong):** users mainly in Italy/EU; anyone may use it, including minors (there is a parental
  PIN); no revenue; published by you personally; no live site to test.

## Security findings
No CONFIRMED or LIKELY security findings in the quick ten.

## Legal findings
### Applies to you now
| # | Gap | Law | Exposure | Who fixes |
|---|---|---|---|---|
| 1 | No notice of what the app sends to third parties (LAW-PRIV-01/-02 family) | Transparency duties (GDPR Art. 13 if you count as controller; app-store policy rules if you ever list it) | Low: you collect nothing yourself and charge nothing; see "Couldn't tell" | Claude drafts, owner confirms |

### 1. No notice of what the app sends to third parties
- **Why it applies:** the app, as shipped, makes requests from the user's device to Google Fonts, TMDB, epg.lat and GitHub. Each
  one sees the user's IP address; TMDB also receives the user's own key. Status: **LIKELY** (whether you are legally the
  "controller" for these direct device-to-service requests is not settled for a free hobby app).
- **What's missing:** no privacy note in the README, the app or the repo (`git grep -i privacy` finds only an internal doc).
  Google Fonts is the avoidable one: `google_fonts` downloads fonts at runtime unless they are bundled.
- **Fix:** (a) add a short "Privacy: what Vista connects to" section to `README.md` and the Settings screen listing the services
  above and that nothing is sent to you; (b) optionally bundle the font files as assets and set
  `GoogleFonts.config.allowRuntimeFetching = false`, which removes the Google contact entirely. **Who:** Claude | owner
- **Status and source:** in force · https://www.ftc.gov/news-events/news/press-releases/2013/12/android-flashlight-app-developer-settles-ftc-charges-it-deceived-consumers · read 2026-11-16 (Condom entry LAW-PRIV-01); https://law.justia.com/codes/california/code-bpc/division-8/chapter-22/section-22575/ · read 2026-11-16 (LAW-PRIV-02)

### Doesn't apply to you yet
| Law | Why not | What would change that |
|---|---|---|
| Cookie / tracker consent (ePrivacy Art. 5(3), LAW-PRIV-03, LAW-TRACK-01..03) | No analytics, pixels, session replay or ad SDKs | Adding any analytics, crash reporting or ad SDK |
| Terms, online cancellation, auto-renewal (LAW-TERMS-01, LAW-BILL-01/-02/-05) | Nothing is sold or charged | Taking payments, donations with perks, or subscriptions |
| CalOPPA posting duty (LAW-PRIV-02) in full | You collect no personal information yourself | Adding accounts, sync, telemetry or a feedback form that reaches you |

### Couldn't tell
| Question | Why it matters |
|---|---|
| Are you the GDPR "controller" for requests the app makes straight from the user's device to Google/TMDB/epg.lat? | Decides whether item 1 is a legal duty or just good practice. A short notice covers you either way. **lawyer** if you plan to grow or monetise. |
| Will you list Vista on Google Play or the Microsoft Store? | Both stores require a privacy-policy URL regardless of the above. |

## Checked and clear
**The ten (quick mode)**
1. Secret key the client can see (SEC-SECRET-01/-02, SEC-ACCESS-03, SEC-AI-01): **CLEAR** in source. The only built-in key is
   `String.fromEnvironment('TMDB_KEY')` (`tmdb_store.dart:20`), empty unless passed at build time; users' own keys go to the keychain.
   TMDB keys are low-value read keys, but see "What would hurt first" #2.
2. Database rules open (SEC-ACCESS-01/-02/-10/-11): **doesn't apply**, no database or storage bucket.
3. Price trusted from the client (SEC-PAY-01): **doesn't apply**, no payments.
4. Paid without proof (SEC-PAY-02/-03): **doesn't apply**, no payments.
5. Server routes with no auth (SEC-ACCESS-05/-07): **doesn't apply**, no server.
6. Someone else's record by id (SEC-ACCESS-04): **doesn't apply**, no multi-user data.
7. No rate limits on costly endpoints (SEC-ABUSE-01..03, SEC-AI-02): **doesn't apply**, no endpoints of yours.
8. Secrets in repo or history (SEC-SECRET-03/-04): **CLEAR**. 17 commits scanned: no `.env`, keystore, `key.properties` or
   credential file ever committed; no 32-hex / JWT / `password=` values except the doc placeholder `<la-tua-chiave>` and the
   test fixture `demo.example` (fake). `.gitignore` covers `.env`, `*.m3u*`, `*.jks`, `*.keystore`, `key.properties`.
   Logs: player logs pass through `redactError` (`source_store.dart:195`), which strips URLs that carry Xtream credentials.
9. Trackers with no policy or consent (LAW-PRIV-01..03, LAW-TRACK-01..03): **CLEAR** for trackers; see Legal finding 1 for the notice.
10. Charging with no terms or cancel path (LAW-TERMS-01, LAW-BILL-01/-02/-05): **doesn't apply**.
- Login redirect (SEC-AUTH-01): **doesn't apply**, no web login.

## Not checked
| What | Why |
|---|---|
| The published `v1.0.0` `.exe` / `.apk` for an embedded TMDB key | Would need downloading the release assets; source says releases are key-free |
| Everything outside the ten (input handling of M3U/XMLTV, deploy/supply chain, dependencies, accessibility, copyright and IPTV content questions, app-store rules) | Quick mode; run `/condom` for the full pass |
| Live behaviour | No site or backend to test; app not run |

## Full-pass additions (2026-12-10)

### Security
| # | Finding | Status | Severity | Evidence | Who |
|---|---|---|---|---|---|
| S1 | **Argument injection into VLC on Windows.** The stream URL comes from the user's playlist (untrusted third-party data) and is passed as a bare argument: a line such as `--extraintf=...` in an M3U becomes a VLC option, not a URL. The M3U parser keeps any non-`#` line without checking the scheme. | LIKELY (code read; not run) | Medium | `platform_player.dart` `Process.start(vlc, ['--meta-title=$title', url])`; `vista_resolver/lib/src/m3u_parser.dart:37` | Claude (on go): allow only `http(s)`/`rtmp(s)`/`rtsp`/`udp`, and put `--` before the URL |
| S2 | Android "open in other player" fires `ACTION_VIEW` for any scheme a playlist supplies (`file:`, `content:`). The user picks the app in a chooser, so reach is small. | LIKELY | Low | `MainActivity.kt` `openVideo` | Claude: same scheme check |
| S3 | Release build is signed with the **debug key**. Updates depend on one machine's debug keystore and Play will refuse it. | CONFIRMED | Low | `app/android/app/build.gradle.kts:36` | owner: create a release keystore (never commit it) |
| S4 | `usesCleartextTraffic="true"`: Xtream credentials go in clear over `http://` servers. Deliberate (most IPTV servers are http only) but users should know. | CONFIRMED, by design | Low | `AndroidManifest.xml:14` | Claude: one line in the privacy note |
| S5 | PIN is checked in the app only, in plain text in the keychain, 3 tries per dialog with no lockout. A parental PIN, not a security boundary. | CONFIRMED | Low | `parental_store.dart:110` | accept, or add a short lockout |

Cleared in the full pass: no TLS-bypass (`badCertificateCallback` absent); backups exclude credentials and PIN and are parsed as plain JSON; `allowBackup=false`; only `INTERNET` permission; the activity exports only the launcher intent; `redactError` strips URLs from on-screen errors; TMDB key stays in the keychain.

### Legal
| Item | Applies? | Result |
|---|---|---|
| Repo has **no LICENSE file** | applies (public repo) | Default is "all rights reserved": nobody may legally reuse it. Pick one (MIT/GPL) if you want that. **owner** |
| libmpv / FFmpeg bundled via media_kit | can't tell | The Dart wrapper is MIT, but the bundled native libmpv builds can be GPL or LGPL. If GPL, shipping binaries needs a GPL-compatible licence on Vista. Check the build variant before a wider release. **owner / lawyer** |
| IPTV content | applies | README already says Vista is only a player and ships no content (`README.md:12`). Good. Keep it. |
| Third-party credits | clear | TMDB and JustWatch credited, tv-logos (CC BY-NC-SA) fetched at runtime, not bundled, free app so NC is fine, fonts are OFL. |
| Trademarks | low | Provider names (Netflix etc.) are used only to open their apps; no logos bundled. |
| Accessibility laws (ADA suits, EAA) | doesn't apply yet | Free, personal, no revenue. Only 3 `Semantics` widgets and 29 tooltips, so screen-reader support is thin: worth doing for quality. Trigger: selling it or a company publishing it. |
| Children (COPPA/GDPR-K) | doesn't apply | Collects nothing; the PIN is a feature, not data collection. |
| App stores | can't tell | If you list on Play or the Microsoft Store: privacy-policy URL, a real release key (S3), and a content-source disclaimer. |

**Not checked (full pass):** dependency CVEs (no audit tool for pub), the built `.exe`/`.apk` binaries, live behaviour, a lawyer's view on controller status.

## Fix log
| Finding | Change | Re-test | Commit |
|---|---|---|---|
| S1, S2 | `PlayerPlatform.isStreamUrl` blocks non-network URLs in `openExternal`; VLC gets `--` before the URL | `test/stream_url_test.dart` (opzioni, `file:`, `content:` rifiutati); analyze clean, 42 test OK | not committed |
| Legal 1 | README section "Privacy" lists every service contacted | read-through | not committed |
| Legal 1 (fonts) | Bricolage Grotesque and Instrument Sans bundled in `app/assets/fonts`, `google_fonts` removed: no more contact with Google | analyze clean; weight check in a throwaway test | commit on ui-polish |

## Still open
- Optional: the same privacy note in the Settings screen.
- S3: fixed in 2.5.0, the APK is signed with a release key kept outside the repository (`key.properties` is git-ignored).
- LICENSE file, libmpv licence: owner.
