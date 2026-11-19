# ARENA VICTRIX — Steam release checklist

## Readiness verdict

**Not ready to submit to Steam yet.** The project has a playable prototype, passing gameplay/network tests, an Electron desktop shell, and a locally opened Linux x64 directory build. It still has no SteamPipe app/depot setup, and its Windows/macOS release builds have not been verified on their target operating systems. The menu marks the content as a demo with all arenas open. Decide whether the product will ship as a demo, Early Access, or a finished game before building the store page.

## What is already in place

- Solo wave combat, co-op and 1v1 modes; five arenas, progression, weapons and boss encounters.
- Russian/English in-game UI, settings, local records and progression.
- Automated game tests, including transport/handshake coverage.
- The lobby grid was corrected to avoid squeezed controls and text overflow at common desktop widths; manually checked at 1024×768 and 1280×720.
- Electron is configured with context isolation, sandboxing, and Node integration disabled. The Linux x64 unpacked package was built and opened to the lobby; the wrapper has no Steamworks API features.
- `npm audit --audit-level=moderate` reports zero vulnerabilities after dependency updates and targeted `minimatch` overrides.

## P0 — release blockers

- [ ] **Desktop product:** build and verify a Windows package on a clean Windows machine (and macOS only if supported); the Linux x64 directory package opens locally, but that does not verify other operating systems. Configure Steam launch options and depots/SteamPipe. The current Electron wrapper is separate from Steamworks API features such as achievements, Cloud, and Steam Networking.
- [ ] **Identity/metadata:** replace the provisional Electron bundle identifier and fill the actual developer/publisher, support, and copyright details; `package.json` currently has no author field.
- [ ] **Define product scope:** decide demo vs Early Access vs full release, finish the advertised campaign/content, remove prototype/demo wording if shipping a full game, and ensure the store page describes only features in the submitted build.
- [ ] **Production multiplayer:** the default PeerJS signaling service is not an operator-controlled production backend, and there is no Steam Networking integration. Either move to a maintained/self-hosted service or remove online promises until the service is dependable; test disconnects, reconnects, NAT/firewalls and two real remote players.
- [ ] **Supported platforms:** verify a clean install and first launch on every OS listed on the store page. Test resolution changes, windowed/fullscreen, alt-tab, offline single-player, and save persistence.
- [ ] **Rights and credits:** audit the imported arena art, Google-hosted fonts, audio and every other shipped asset for redistribution rights; add third-party notices/credits. No project license/asset manifest was present at audit time.
- [ ] **Content and privacy:** complete Steam's content survey honestly, including violence/gore and any player-facing AI-generated content.[8] Existing gore settings do not replace content disclosure.

## P1 — strong indie quality bar

- [ ] **Low-height display QA:** at 1280×720 the play button is below the initial viewport but reachable by scrolling the lobby; at 960×640 more of the lobby requires scrolling. Make the scroll affordance obvious or condense the layout, and test mouse-wheel/trackpad use.
- [ ] Establish source control and release provenance: this extracted working copy has no `.git` repository; preserve a baseline, tag builds and keep reproducible release artifacts.
- [ ] Add gamepad support and remappable controls, or make the keyboard/mouse-only status explicit in the store page. Test Steam Input and Steam Deck if claiming controller/Deck support.
- [ ] Add a short first-session tutorial/practice arena; explain blocking, parry timing, dodge, grab/throw, weapon swaps and multiplayer setup without forcing players to read the whole HUD.
- [ ] Make saves robust across updates: version the save schema, recover from corrupted data, and test fresh installs/updates. Add Steam Cloud only after choosing a stable local save-file location.
- [ ] Bundle fonts locally so the presentation does not depend on Google Fonts being reachable at launch; verify the game remains fully playable offline.
- [ ] Run external playtests, balance/performance passes, and a regression matrix for keyboard/mouse, low/high graphics, 16:9 and ultrawide, alt-tab, long sessions, and online disconnects.
- [ ] Prepare a support contact, privacy statement if any user data/analytics are collected, and a supported-language list that matches the product and store page.

## Steamworks account and submission

- [ ] Complete Steamworks partner onboarding: legal paperwork, identity verification, bank and tax information. Steam states that tax verification can take up to 30 days; allow time and ensure account/bank names match.[2]
- [ ] Pay the Steam Direct fee: currently $100 USD (or local equivalent) per app. It is not refundable; it can be recouped after the product reaches $1,000 adjusted gross revenue under Steam's rules.[1]
- [ ] Create the app in Steamworks, choose supported OS/languages/features, configure launch options and depots, and upload a clean build with SteamPipe.[9]
- [ ] Create and submit the store page, content survey and near-final build for Valve review. Steam's review page says reviews typically take 3–5 business days and recommends submitting at least 7 business days ahead.[5]
- [ ] Publish the approved Coming Soon page at least two weeks before release; use that time to collect wishlists and validate the store page.[6][7]
- [ ] Prepare store assets: at least five gameplay screenshots at 1920×1080 minimum and 16:9; standard capsule artwork includes 462×174 small, 920×430 header, 1232×706 main, and 748×896 vertical capsules.[3]
- [ ] Upload a gameplay-first trailer; Steam's trailer guidance says the first trailer should show actual gameplay early and work even when watched without audio.[4]

## Suggested order

1. Freeze the game scope and asset ownership list.
2. Finish and test desktop builds on every advertised OS, configure SteamPipe, and select/implement the production networking path.
3. Address controller/tutorial/save/accessibility gaps and run external playtests.
4. Create store assets and the Steamworks page; complete content disclosures and legal/tax onboarding early.
5. Upload a near-final build, pass review, publish Coming Soon, then release only when the advertised feature set is verified.

## Sources

[1] https://partner.steamgames.com/doc/gettingstarted/appfee — Steam Direct Fee (Steamworks Documentation)
[2] https://partner.steamgames.com/doc/gettingstarted/onboarding — Onboarding (Steamworks Documentation)
[3] https://partner.steamgames.com/doc/store/assets/standard — Store Graphical Assets (Steamworks Documentation)
[4] https://partner.steamgames.com/doc/store/trailer — Trailers (Steamworks Documentation)
[5] https://partner.steamgames.com/doc/store/review_process — Review Process (Steamworks Documentation)
[6] https://partner.steamgames.com/doc/store/releasing — Release Process (Steamworks Documentation)
[7] https://partner.steamgames.com/doc/store/coming_soon — Coming Soon (Steamworks Documentation)
[8] https://partner.steamgames.com/doc/gettingstarted/contentsurvey — Content Survey (Steamworks Documentation)
[9] https://partner.steamgames.com/doc/sdk/uploading — Uploading to Steam (Steamworks Documentation)
