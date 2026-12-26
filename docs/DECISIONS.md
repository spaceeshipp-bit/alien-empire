# Decision log

Every design or technical decision, with its date, the options considered and the reason. Newest milestone last. Questions waiting on the owner are at the end.

## Project setup

### D-001 · 2026-11-08 · One repo, one branch per milestone

- **Decision:** a single repo with the layout from the build prompt (`client/`, `sim/`, `server/`, `config/`, `tools/`, `docs/`, plus `worker/` for the headless sim worker). Each milestone is built on its own branch (`m0-foundations`, `m1-pve-slice`, …) and merged into `main` only after its "done when" checks pass on the owner's phone.
- **Options:** commit straight to `main`; separate repos for client and server.
- **Reason:** the build prompt says not to start the next milestone until the current one's tests pass, so `main` always holds the last milestone that passed. One repo keeps the shared sim core in one place.

## M0 Foundations

### D-002 · 2026-11-08 · Godot 4.7.2

- **Decision:** pin Godot 4.7.2-stable for the client, the worker, CI and the Android plugin build.
- **Options:** 4.6.3 (previous branch).
- **Reason:** the build prompt asks for the latest stable. GitHub marks 4.7.2 (18 Aug 2026) as the latest release ([releases](https://github.com/godotengine/godot/releases), [endoflife.date](https://endoflife.date/godot)). The Firebase plugin also needs 4.7 or later.

### D-003 · 2026-11-08 · Compatibility renderer, portrait 720 × 1280

- **Decision:** the client uses the Compatibility (OpenGL ES 3) renderer on every platform, a 720 × 1280 portrait base resolution and `canvas_items` stretching with `expand`.
- **Options:** the Mobile (Vulkan) renderer.
- **Reason:** the build prompt targets cheap 3 GB phones and a 2D top-down look; Compatibility runs on the most devices. Portrait one-handed play is the build prompt's default.

### D-004 · 2026-11-08 · Integer units in config, decimals refused

- **Decision:** every config number is an integer whose field name carries its unit: `_x100`, `_mt` (thousandths of a tile), `_mtps`, `_bp` (basis points), `_ms` (multiple of 50, one tick). `tools/config_tool.py` refuses any file with a decimal number, and the sim's loader refuses non-whole values. (Since D-029 the loader refuses decimal notation and leading zeros outright, because Godot's JSON parser misreads such numbers before anything can check them.) Conversions from the build prompt's tables are in `config/README.md`.
- **Options:** decimals in config, converted at load.
- **Reason:** the sim must never touch floating point. Whole numbers in the files make every value exactly what the sim uses.

### D-005 · 2026-11-08 · Random numbers: xoshiro128** seeded by splitmix32

- **Decision:** the sim's generator is xoshiro128** on four 32-bit words held in 64-bit ints, with every multiplication split so no intermediate value exceeds 2^48. (Since D-026 it runs in C++ on `uint32_t` with native wrapping multiplies, and gives the same numbers.) Seeds are integers from 0 to 2^53 − 1 so JSON carries them exactly. Python (`tools/gen_vectors.py`) and C (`tools/reference/xoshiro128ss.c`) references agree, and their test vectors run on every platform.
- **Options:** xorshift32 (weaker statistics); PCG32 (needs a wrapping 64-bit multiply, and signed overflow isn't safe to rely on in GDScript).
- **Reason:** it's in the xorshift family the build prompt names, it's high quality, and nothing in it can overflow, so results are identical everywhere.

### D-006 · 2026-11-08 · State hash: SHA-256 over little-endian integers

- **Decision:** battle state is hashed with SHA-256 (Godot's `HashingContext` until D-026, now `sim/native/src/core/sha256.cpp`) over a stream of 64-bit little-endian integers and length-prefixed UTF-8 strings. A 16-character checkpoint hash is kept every 100 ticks (5 seconds).
- **Options:** a hand-written FNV or xxHash in GDScript.
- **Reason:** SHA-256 is identical in every Godot build and in Python, and checkpoints show where two runs first diverged.

### D-007 · 2026-11-08 · Lanes store distance travelled

- **Decision:** a lane's segment lengths are computed once with an integer square root. Each alien stores only its distance along the lane; positions are interpolated with truncating integer division. Speed carries a per-alien remainder, so a speed that doesn't divide by 20 still covers the exact distance over time.
- **Options:** step x and y each tick with a square root per alien per tick.
- **Reason:** cheaper per tick, exact over time, and "closest to the Core" targeting (M1) becomes a comparison of distances.

### D-008 · 2026-11-08 · Golden tests on a frozen config

- **Decision:** golden scenarios run on `sim/tests/golden/config_bundle.json`, a frozen copy of the M0 config, not the live balance files. Hashes are recorded once and verified on the headless worker, the desktop client and the phone. The M0 hashes were recorded by CI's headless worker on 2026-11-08 and committed as `sim/tests/golden/expected.json`. CI fails if that file is missing; it then records fresh hashes into a `golden-hashes` artifact for review, so a re-record is always a reviewed commit.
- **Options:** run goldens on the live config and re-record after every retune.
- **Reason:** balance changes shouldn't break determinism tests. Only a sim change, with a `SIM_VERSION` bump, means re-recording. (Since D-028 a second set, generated battles with results from the reference model, runs on the same frozen config. Adding a hand-written scenario also means re-recording: `docs/ENGINEERING.md` has the steps.)

### D-009 · 2026-11-08 · Sim copies and preload-only references

- **Decision:** `tools/sync_sim.py` copies `sim/` into `client/sim/` and `worker/sim/`; the copies are git-ignored and CI checks them. Sim scripts load each other with `preload` paths and never use `class_name`.
- **Options:** symlinks; global class names.
- **Reason:** the build prompt asks for copies at build time, and symlinks break on Windows checkouts. Without `class_name`, a fresh headless run doesn't need the editor's class cache.

### D-010 · 2026-11-08 · Separate package name for the Plugin Lab app

- **Decision:** the M0 test app is `com.alienempiretd.pluginlab`, a Play Console app of its own.
- **Options:** use the real game's package name now.
- **Reason:** a package name can't change once an app is on Play, and the game has no title yet. Testing billing and Play Integrity needs a Play Console app, so the test app gets its own.

### D-011 · 2026-11-08 · Android plugins

- **Decision:** GodotGooglePlayBilling for billing, Poing Studios' AdMob plugin for rewarded ads, Godotx Firebase (Core and Messaging) for push, Google Play Games Services for Godot for sign-in, and our own small Java plugin for Play Integrity. Details, links and setup are in `docs/PLUGINS.md`.
- **Options:** no maintained Godot 4 Play Integrity plugin turned up; Firebase App Check was the other route, but it gives Firebase tokens rather than Play Integrity tokens for our own server to decode.
- **Reason:** each pick is maintained for current Godot 4. The Play Integrity plugin is about 90 lines and follows Google's standard-request API.

### D-012 · 2026-11-08 · Android target SDK 36, min SDK 24, arm64 only

- **Decision:** the export targets API 36 with a minimum of API 24, and ships arm64-v8a only.
- **Options:** also ship 32-bit armeabi-v7a.
- **Reason:** since 31 Aug 2026, new apps and updates must target Android 16 (API 36) ([Google](https://developer.android.com/google/play/requirements/target-sdk)). One architecture keeps the download small; 32-bit-only phones are rare now. Revisit if soft-launch analytics show otherwise.

### D-013 · 2026-11-08 · CI on GitHub Actions

- **Decision:** three jobs: config validation and tool tests; sim tests on the headless worker and on the desktop client under a virtual display; an Android debug APK uploaded as an artifact. Godot downloads are checked against the release's SHA-512 list. (Since 2026-11-11 two more: `core`, the C++ sim core alone on x86-64 and ARM with g++ and clang++, and, with D-028, `core-agree`, which requires them all to give the same answers; the sim job waits for both.)
- **Options:** another CI service; building locally only.
- **Reason:** free for a solo project on GitHub, and the Android job hands the owner an APK to install without a local Godot setup.

### D-014 · 2026-11-08 · Own minimal test runner

- **Decision:** sim unit tests use a small runner in `sim/tests/` (about 80 lines with its base class) rather than the GUT addon.
- **Options:** GUT.
- **Reason:** no third-party dependency, and the same runner works headless, on desktop and inside the phone app.

### D-015 · 2026-11-08 · Readings of two field-tower rules

- **Decision:** "range +5% per level" is read as +5% of base range per level, not compounding; "selling refunds 70%" as 70% of all credits spent on the tower. Both are config knobs.
- **Options:** compounding range; refund of the build cost only.
- **Reason:** the plainest reading of the prompt. Flagged for the owner below.

### D-016 · 2026-11-08 · Optional seeded spawn jitter

- **Decision:** a wave group can delay each spawn by a seeded random 0 to `jitter_ms`. The default is 0, which makes no random draw.
- **Options:** fully fixed spawn times.
- **Reason:** golden scenarios need something that uses the generator, and slight jitter makes waves look less mechanical. Real waves keep it at 0 until the owner decides (below).

### D-017 · 2026-11-08 · What M0 could and couldn't verify

- **Decision:** M0 was built in Claude's cloud workspace without Godot, the Android SDK or network access. The Python tools, schema, cross-file rules and reference vectors were run and pass; the Java plugin was compile-checked against stand-in classes. The GDScript has not run under Godot yet: the first CI run or a session with Godot does that.
- **Options:** wait for network access before writing any Godot code.
- **Reason:** everything that could be built and checked was, so the first Godot run only has to confirm it.

### D-018 · 2026-11-08 · Pinned plugin releases with checked hashes

- **Decision:** `tools/fetch_plugins.sh` downloads exact releases and refuses any file whose SHA-256 differs from the pinned one: GodotGooglePlayBilling 3.3.0, Poing AdMob v5.1.0 (plus its Android and iOS binaries for Godot 4.7.2), Godotx Firebase 3.1.0 (Core and Messaging only) and Play Games Services for Godot v3.4.0. The downloads are git-ignored; CI fetches them in every job that opens the client. Each hash matched GitHub's published digest and was re-checked by a second download.
- **Options:** commit the plugins to the repo; fetch "latest" releases.
- **Reason:** the build prompt asks for licensed, recorded dependencies, and a pinned hash makes every build use the reviewed files. "Latest" would have picked the Godot 3 billing plugin (1.4.0 is newer than 3.3.0). Pinning AdMob's binaries also stops its addon from downloading them unchecked during headless runs. Sources: each plugin's release page, linked in `docs/PLUGINS.md`.

### D-019 · 2026-11-08 · What each Plugin Lab check counts as a pass

- **Decision:** billing passes when Play returns the test product; ads when Google's demo rewarded ad grants its reward; push when the phone gets an FCM token, followed by a console test message; sign-in when Play Games reports the player signed in; Play Integrity when a token arrives. M0 uses Google's sample AdMob app ID and demo ad unit, so no AdMob account is needed yet.
- **Options:** pass billing on any answer from Play; pass ads on load; require a decoded Integrity verdict.
- **Reason:** each pass proves the plugin works end to end on the phone. A sideloaded build gets an "unrecognized" Integrity verdict by design ([verdicts](https://developer.android.com/google/play/integrity/verdicts)), and decoding is server work in M4. Demo units are the documented way to test ([test ads](https://developers.google.com/admob/android/test-ads)).

### D-020 · 2026-11-08 · The owner's upload key signs every CI build

- **Decision:** when the repo has the upload key as Actions secrets, CI signs both the debug APK and a release AAB with it and uploads both; otherwise it signs the APK with a throwaway key and builds no AAB. The version code is the CI run number times 100 plus the re-run attempt, so re-runs get higher codes too. `tools/make_upload_key.sh` makes the key (RSA 4096, random password) in a Codespace or on any machine with Java.
- **Options:** a throwaway key per run (the M0 start); a separate stable debug key; Play's internal app sharing for debuggable builds.
- **Reason:** new apps must upload a signed App Bundle ([Play](https://support.google.com/googleplay/android-developer/answer/9859348)), each upload needs a higher version code, and Play Games ties sign-in to the signing key's SHA-1 ([PGS setup](https://developer.android.com/games/pgs/console/setup)). One stable key covers all three and lets each build update the last. A lost upload key can be reset through Play Console ([Play App Signing](https://support.google.com/googleplay/android-developer/answer/9842756)).

### D-021 · 2026-11-08 · Owner settings live in the repo's Actions settings

- **Decision:** the Play Integrity cloud project number and the Play Games project ID are Actions variables; `google-services.json` and the upload key are Actions secrets. `tools/ci/apply_owner_config.py` writes them into the client before each export and rejects malformed values.
- **Options:** commit them to `project.godot`; ask the owner to edit files.
- **Reason:** the owner never edits code, and nothing tied to the owner's accounts lands in the public repo. Firebase advises keeping its config file out of open-source repos ([Firebase](https://firebase.google.com/docs/projects/learn-more)).

### D-022 · 2026-11-08 · Firebase's Gradle edit is made by an export plugin

- **Decision:** `client/addons/firebase_gradle` adds Google's `google-services` Gradle plugin (4.4.4, the version the Firebase addon asks for) to the Android build template at the start of each export, only when `res://google-services.json` exists.
- **Options:** edit the template once by hand, as the addon's README says; patch it in a CI script after installing the template ourselves.
- **Reason:** Godot 4.7.2 reinstalls the template on every export that passes `--install-android-build-template`, which would wipe a one-time edit. Without the config file the Gradle plugin fails the build, while an unpatched build still works and the Lab reports Firebase as unconfigured. Tested locally with a placeholder config: the Firebase resources appeared in the APK.

### D-023 · 2026-11-08 · Gradle's open-source CI cache

- **Decision:** CI uses `gradle/actions/setup-gradle@v6` with `cache-provider: basic`, the MIT-licensed cache built on GitHub's cache.
- **Options:** the default "enhanced" cache, a proprietary component; dropping the action.
- **Reason:** upgrading to v6 with the default means accepting the Gradle Technologies Terms of Use ([v6.0.0 release notes](https://github.com/gradle/actions/releases/tag/v6.0.0), [DISTRIBUTION.md](https://github.com/gradle/actions/blob/v6.4.1/DISTRIBUTION.md)), which is the owner's call. The action only installs Gradle for our small Play Integrity plugin, so the basic cache loses little. The owner can switch it (Q8).

### D-024 · 2026-11-08 · Node 24 action versions; builds uploaded unzipped

- **Decision:** CI uses checkout v7, setup-python v7, setup-java v6, cache v6, upload-artifact v7 and setup-gradle v6, all running on Node 24. The APK and AAB are uploaded with `archive: false`, so each artifact is the file itself (`aetd-m0-debug.apk`, `aetd-m0-release.aab`).
- **Options:** stay on the v4/v5 actions, which GitHub now forces onto Node 24 with a warning.
- **Reason:** GitHub removed Node 20 from its runners on 2026-09-23 ([changelog](https://github.blog/changelog/2026-09-23-node-20-is-no-longer-available-in-github-actions)). None of the new majors' breaking changes touch how CI uses them. A phone can open an unzipped APK straight from the download.

### D-025 · 2026-11-08 · Godot's generated files are committed; autoloads keep res:// paths

- **Decision:** the `.uid` and `.import` files Godot writes next to our own scripts and assets are committed. Autoloads in `project.godot` must use `res://` paths; a tool test enforces it.
- **Options:** ignore the generated files.
- **Reason:** Godot 4.7's [version control guide](https://docs.godotengine.org/en/4.7/tutorials/best_practices/version_control_systems.html) ignores only `.godot/` and `*.translation`. The Play Games addon rewrites its autoload to a `uid://` value on every editor start, and fetched addons get different uids on each machine, so a committed `uid://` autoload would break everywhere else.

### D-026 · 2026-11-09 · The battle sim runs as C++ in a GDExtension

- **Decision:** the battle simulation is C++17 (the standard godot-cpp builds with) in `sim/native/`, built into one GDExtension library that the phone, the desktop client and the server's worker all load. GDScript keeps everything around it: reading and checking configs and battle specs, the API the rest of the game calls (`sim/core/*.gd`) and the tests. The determinism rules are unchanged (integers only, the battle's own seeded generator, ascending-ID order), and the C++ is built with `-fwrapv` so integer overflow behaves the same with GCC and Clang (an MSVC build would need its own equivalent). The core uses only the C++ standard library, so CI also compiles it on its own, with the same language flags, under UndefinedBehaviorSanitizer and AddressSanitizer and checks it against the reference vectors and golden hashes (`tools/check_sim_native.py`). The generator (D-005) and the state hash (D-006, now our own SHA-256 instead of Godot's `HashingContext`) moved with it and give the same answers. godot-cpp (MIT, Godot Engine contributors) is pinned to 10.0.0-stable by commit. The 100 ms raid-replay target stays. This answers Q7, which the owner left to the builder on 2026-11-09.
- **Options:** keep pure GDScript and relax the target to about 2.5 s per raid; keep pure GDScript and optimize it; a separate native sim on the server with GDScript on the phone, which would be two implementations that must agree bit for bit (the build prompt rules that out).
- **Reason:** measured before deciding. A raid kernel with the hot paths a full raid will have (lane movement, a spatial grid, nearest-enemy targeting re-picked every 5 ticks, counters, shields, armor and splash) ran 180 seconds of battle, 3,600 ticks, on one x86-64 core of the build workspace, in Godot's release runtime for GDScript. Two separate optimization passes then tried to get GDScript under the budget, each checked against the original for identical results. "With deaths" means about a third to a half of the units die: 120 to 151 of the 303, and 22 to 36 of the 70 (the benchmark's own units never do):

  | Version | 70 units and towers | 303 units and towers |
  | --- | --- | --- |
  | GDScript, straightforward | 330 to 362 ms | 2.2 to 2.5 s |
  | GDScript, same algorithm, micro-optimized | 255 to 267 ms | 1.6 to 1.7 s |
  | GDScript, rebuilt around cached targeting, event-driven ticks and skipping ahead once fights settle | 13 to 20 ms | 62 to 98 ms |
  | The rebuilt GDScript, with deaths | about 35 ms | 190 to 225 ms |
  | C++ (-O2), straightforward | 9 to 13 ms | 65 to 82 ms |
  | The straightforward C++, with deaths | 9 to 13 ms | 68 to 100 ms |
  | C++ where a unit with no target also waits 5 ticks to look again, with or without deaths | 4.5 to 9.5 ms | 38 to 70 ms |

  Within each benchmark every GDScript and C++ version fired exactly the same shots; the last row changes a rule, so its shots differ slightly. The rebuilt GDScript beats the budget only because the benchmark's units never die: by about tick 490 every fight has settled and most of the raid is solved in closed form. Real raids have deaths and keep moving, and then it took 190 to 225 ms; a raid that never settles would take about 440 ms. That code is also much harder to get right: both passes introduced bugs that only differential tests caught. The build prompt asks for simple, testable systems over clever ones. The straightforward C++ stays within the budget either way. With deaths it nears the edge, because a unit with no target searches every tick, and the build prompt's own rule (re-pick targets every few ticks, not every tick) brings it to 38 to 70 ms. The caching ideas stay available as headroom for M1 and M2. The phone gains too: it runs the same battle live, and a fast sim leaves the frame time for drawing. On the golden battles the switch took the desktop client from 1.0 to 43 ms per battle (GDScript, CI runs 1 to 12) to 0.5 ms or less (C++, CI runs 17 to 24), with identical hashes. The benchmark kernels were throwaway code and aren't in the repo; M4's "done when" check (the worker replays a full raid in under 100 ms) measures the real sim.
- **Costs:** the library must be built for each platform. CI builds Linux x86-64 and Android arm64; opening the project on Windows or macOS needs `tools/build_sim_native.sh` and `sim/aetd_sim.gdextension` extended to that platform first. CI needs a C++ toolchain, SCons and the Android NDK (28.1.13356709, the one godot-cpp builds with). A GDExtension built for Godot 4.7 should keep working in later 4.x releases but not earlier ones ([About godot-cpp](https://docs.godotengine.org/en/4.7/tutorials/scripting/cpp/about_godot_cpp.html)), so a Godot upgrade doesn't force a rebuild, but godot-cpp should be upgraded with it. godot-cpp's MIT notice goes in the game's credits next to Godot's.
- **Build prompt:** its Sim core line says "pure GDScript battle logic". The proposed wording for the owner's doc: "Sim core: deterministic battle logic in C++, built as a Godot GDExtension, with a thin GDScript layer; no engine physics, no rendering and no floating-point math. The same library runs on the phone and on the server." `docs/BUILD_PROMPT.md` is updated when the doc is.

### D-027 · 2026-11-09 · The sim library is registered before Godot first opens a project

- **Decision:** `tools/sync_sim.py` also writes `res://sim/aetd_sim.gdextension` into each project's `.godot/extension_list.cfg`, so Godot loads the sim library at startup.
- **Options:** let Godot discover the extension while it imports.
- **Reason:** in CI, Godot 4.7.2 crashed on exit (signal 6, then a segfault in its own shutdown under gdb) whenever it found the extension during a project's first import. A second run of the same command passed, and so does every run with the extension listed up front.

### D-028 · 2026-11-11 · An independent model checks the sim core on every platform

- **Decision:** a reference model in Python (`tools/reference/sim_model.py`) plays M0 battles from the rules, written another way: in closed form (each alien's spawn and leak tick, its distance and remainder at any tick) where the core steps tick by tick. It checks the core three ways:
  - `tools/check_sim_native.py` plays fresh generated battles (`tools/sim_cases.py`, rebuilt from a seed and an index) on the C++ core and requires the model's outcome, ticks, every checkpoint and final hash, fresh and on a reused battle. One in ten breaks one of the core's limits and must be refused. The core is built three ways, sanitized at -O1 and plain at -O2 and -O3 (godot-cpp's debug and release levels), and every build must give the same answers. A failing battle is shrunk, with the build that showed the failure, to a small one that still fails, and saved with its seed and case; the log prints the command that reruns it.
  - CI's `core` job runs that on x86-64 and ARM with g++ and clang++, 400 battles per job, seeded by the run number so every run tries new ones; `core-agree` then requires the four jobs' answers to be identical.
  - `tools/gen_battles.py` commits 40 generated battles with the model's results (`sim/tests/generated/battles.json`), which the golden runner plays through the GDScript loaders and the library on the worker, the desktop and the phone. They add what the hand-written goldens don't have: repeated waypoints, time-outs (24 of the 40) and seed 2^53 - 1, plus many more air routes and jitter draws. A battle passes only if every checkpoint matches.

  The model is test code only: it never produces a result the game or server uses, so the rule that the core is the only battle logic stands. A rule change that raises `SIM_VERSION` must teach the model the new rule in the same change, and the check refuses to compare across versions.
- **Options:** invariants checked inside the C++ (they can't see a rule misread the same way twice); comparing builds and platforms with each other only (agreement isn't correctness); keeping the old GDScript sim as the reference (the build prompt wants one implementation in the game; a test-only model in another language is a stronger second opinion); goldens only.
- **Reason:** measured. The model reproduces all four recorded goldens exactly. With twelve bugs planted in the core one at a time, the fresh fuzz battles caught eleven and the goldens alone caught seven; the twelfth changes nothing observable. Over 4,500 extra battles on three seeds, every answer matched. The generated battles on the phone extend the M0 hash check from 4 battles to 44, with 912 more checkpoints, on the real Android build.

### D-029 · 2026-11-11 · The JSON reader refuses decimal notation and leading zeros

- **Decision:** `sim/core/json_file.gd` refuses a file with any number written with a fraction or an exponent (`12.0`, `1e3`) or with leading zeros (`007`), naming the line, before the loaders read it. A tool test keeps such numbers out of every JSON file under `sim/`.
- **Options:** accept whole-valued floats, as before; parse numbers ourselves from the text.
- **Reason:** Godot's JSON parser turns every number into a float before the loader can check it, so a decimal arrives already rounded: `9007199254740991.0` loaded as seed `9007199254740990`, and `4503599627370495.5` loaded as a whole number, against D-004. Godot also accepts leading zeros, which standard JSON forbids, and keeps only 18 digits, so `00000000000000000000123` loaded as `0`. Refusing both in the text makes every accepted number exactly the integer written, matches `tools/config_tool.py`, and costs nothing: the sim's inputs are whole numbers by design.

### D-030 · 2026-11-11 · The sim library is built with Godot's NDK, and CI checks it will load

- **Decision:** `tools/build_sim_native.sh` builds the Android sim library with NDK 29.0.14206865, the version Godot 4.7.2 builds its own Android libraries with (`platform/android/detect.py`), instead of godot-cpp's default 28.1.13356709. After every APK export, `tools/ci/check_apk_sim_symbols.py` checks every symbol the sim library imports is defined by the APK's own C++ runtime (`libc++_shared.so`) or by Android's libc, libm and libdl for API 24 (the NDK's stub libraries). A tool test keeps the build script and CI on the same NDK.
- **Options:** keep godot-cpp's default NDK; link our own copy of the C++ runtime statically into the sim library.
- **Reason:** the APK holds one C++ runtime, `libc++_shared.so`, and Godot's NDK r29 build supplies it. The sim library imports 20 of its 36 symbols from it. The NDK's docs say ABI compatibility across NDK releases is attempted but "not always possible", and advise building with "the same version of the NDK whenever possible". They also say an app should not use more than one C++ runtime, which rules out a static copy. Android refuses to load a library with an unresolved import, and only the phone would show it. The symbol check found every import resolved in the run 24 APK, built with the old NDK, and catches the next mismatch in CI.

### D-031 · 2026-11-23 · Decent placeholder art now, final art later

- **Decision:** from M1, the game uses designed placeholder sprites instead of bare shapes. They are vector art drawn in code by `tools/art/sprites.py`, in the concept boards' palette, and written to `client/art/` as SVG files that Godot imports. Final art comes later, and the owner decides when; until then the build prompt's style test after M2 stays the default. The sprite rules are in `docs/ART.md`.
- **Options:** bare shapes until the end of M2, as the build prompt says; finished art now, from AI tools or an artist.
- **Reason:** the owner's call. They first asked to bring the visual design forward ("a big part of the game is how it looks"), then settled it: "get just a decent place holder for images and we will render final editions later". Sprites drawn in code cost little, raise no license questions and stay sharp on any phone. Final art can replace them file by file without code changes. Proposed wording for the owner's build prompt (Art and audio): "Decent placeholder art, drawn in code, from M1. Final art later, starting with a style test of one tower, one alien and one tile, checked at phone size." `docs/BUILD_PROMPT.md` changes when the owner's doc does (rule 4 in `docs/ENGINEERING.md`).

### D-032 · 2026-11-23 · Class colors chosen with a color-vision check

- **Decision:**

  | Class | Color |
  | --- | --- |
  | Swarm | `#a5ef58` |
  | Armored | `#f04b12` |
  | Shielded | `#1791c5` |
  | Air | `#f6f3eb` |
  | Cloaked | `#edbbfb` |
  | Titan | `#f08c8e` |

  `tools/art/color_check.py` simulates protanopia, deuteranopia and tritanopia at full strength (Machado and others, 2009). It requires every pair of class colors to stay at least 15 apart in CIEDE2000 under each, and under normal vision. The closest pair is shielded and cloaked under protanopia, 16.3 apart. A tool test runs the check, and also checks the color math against published CIEDE2000 values.
- **Options:** the first concept colors: green, orange, blue, pale blue, pink and red.
- **Reason:** the build prompt asks for class colors that work for color-blind players, always paired with a shape or icon. The first colors failed. Shielded and cloaked were 4.0 apart under protanopia, and the cloaked pink was close to the hive's magenta (8.8). The new set came from a search that keeps each class near its hue family (lime, red-orange, blue, white, lavender, coral). It also keeps the class colors away from the ground, the alien shells, and the you, clan, rival, hive and eye colors. Two near misses remain:
  - cloaked is near your cyan under deuteranopia;
  - swarm is near the eye yellow under protanopia.

  Class colors appear only on class icons and on aliens' spots and glow, so the icons tell those apart.

### D-033 · 2026-11-23 · M1 starts before the M0 phone check, on the recommended answers

- **Decision:** M1 work starts now on the builder's session branch, not on `m0-foundations`. It uses the recommendations in `docs/milestones/M1.md`:
  - **Towers and aliens:** the Pulse Turret, Plasma Torch and Railgun, against the Swarmer, Carapace Brute and Skimmer.
  - **Field towers:** upgrades and selling, with range +5% of the base range per level and a refund of 70% of everything spent.
  - **Lives:** 20.
  - **Spawn jitter:** none.
  - **Credits:** the wave pressure tool sets the starting and kill credits.
  - **Waves:** start on a timer only.
  - **Wave pressure:** the terms as M1-F reads them.

  Each is a config value or a small rule the owner can change at the playtest. M1-D, the low-end phone, waits: the performance screen runs on whichever phone the owner tests with.
- **Options:** wait for the answers and the M0 phone check.
- **Reason:** the owner asked to be told when the game is ready to test, without answering the questions, and waiting would stall the work. The build prompt says not to start the next milestone until the current one's tests pass. This departs from that, so the owner hears about it and can stop it at any time. Nothing M1 builds can merge before M0 does: M0 still merges into `main` first, and only after it passes on the owner's phone (rule 9). M1 commits stay off `m0-foundations`. Once M0 merges, the M1 work takes `main` and continues on `m1-pve-slice`.

### D-034 · 2026-11-23 · The combat rules of sim version 2

- **Decision:** M1's combat, as `tools/reference/sim_model.py` states it in full.
  - **Battle inputs:**
    - the battle spec adds starting `lives`, starting `credits`, the towers the player may build, the build tiles, and two numbers per wave: `hp_bp` scales its aliens' HP and `credits_bp` their kill credits;
    - the config adds `kill_credits_x100` for each alien and `retarget_ms` for towers.
  - **Credits:** stored ×100. A tower stands at its tile's center.
  - **Each tick, in order:**
    1. The commands for that tick are applied, in log order.
    2. Aliens spawn. HP scales with the wave; shields don't.
    3. Aliens move, and leaks cost lives, which stop at 0.
    4. Shields regenerate.
    5. Towers act in id order, then dead aliens leave.
    6. The counter rises; then come the checkpoint and the outcome. The battle is **lost** at 0 lives, **cleared** when everything has spawned and nothing is left, and otherwise **timed out** at `max_ticks`.
  - **Firing:**
    - A tower charges `shots_per_s_x100` a tick and fires at 2,000. Its charge waits at 2,000 while it has no target. A new tower starts charged.
    - When ready, it keeps its target while that target is alive, in range and hittable, and its re-pick time hasn't come. Otherwise it picks again among every hittable alien in range: the one with the least distance left to the Core, ties to the lower id. It then waits `retarget_ms` before its next re-pick.
    - **Range:** squared distances, compared with integers.
    - **Hittable:** the counter rating isn't 0. An unrevealed cloaked alien also needs a non-zero `unrevealed_damage_bp`. In this version nothing reveals.
    - **Splash** hits every hittable alien within the radius of the target, including the target, in id order.
    - Hits land on the tick the tower fires.
  - **Damage pipeline** (steps 1, 3, 5, 6 and 7 of the build prompt), each multiplication truncated:
    - **Level damage:** ×`damage_growth_bp` per level above 1.
    - **Counter:** ×the counter rating, and ×`unrevealed_damage_bp` against an unrevealed cloaked alien.
    - **Shield:** the hit is multiplied by the damage type's shield multiplier.
      - If that's less than the shield, the shield takes it, at least 1 point, and the hit ends.
      - Otherwise the shield breaks, and the excess goes back through the multiplier to the hull.
    - **Hull:** piercing first removes its share of the armor. The reduction is armor ÷ (armor + 100), capped at 60%, and the hull takes at least 1 point. The 1-point floor applies once, to whichever part ends the hit.
    - **Shield regen** waits 3 s after the alien last took damage, then adds 15 points a second, carrying remainders.
  - **Kills** pay their kill credits at once.
  - **Releases:** a Hive Carrier killed by a tower releases its Swarmers once every tower has acted, in order of death. They take the next ids and start where it fell, with its wave's scaling, and they move from the next tick. Releases go one level deep: a released alien can't release others, and every alien a group could release counts toward the spawn limit, so deaths can't multiply aliens without end.
  - **Field towers:**
    - Upgrade cost: build cost × `first_upgrade_cost_bp`, then ×`cost_growth_bp` for each later level.
    - Range: +`range_step_bp` of the base range per level.
    - Selling refunds `sell_refund_bp` of everything spent (D-015).
    - Derived stats cap at 1,000,000,000.
  - **Commands:** `place`, `upgrade` and `sell`, each naming a tile.
    - The loaders refuse a malformed log: an unknown type, a tile that isn't a build tile, a tower not in the battle's set, ticks out of order, or a tick at or past `max_ticks`.
    - The core skips a command that the state refuses and counts it, and the count is in the hash: not enough credits, a tile that's taken or empty, or the top level reached.
  - **Not in this version:** status effects (the Ion Disruptor's slow, the Sensor Beacon's reveal and mark). A battle that would build one of those towers is refused at setup, so nothing runs on a half-built rule. They arrive in M2.
- **Options:**
  - pick targets by alien id;
  - let a tower bank shots while idle;
  - apply the 1-point floor to both the shield and the hull;
  - leave command refusals out of the hash;
  - run M2's abilities as no-ops;
  - leave the Hive Carrier's release for M2.
- **Reason:**
  - "First" is the build prompt's default targeting rule: closest to the Core.
  - A tower that banks shots would burst on whatever walks in after a quiet spell.
  - One floor keeps "every hit deals at least 1 point" a single point.
  - Hashing refusals lets a replay catch a tampered log.
  - Refusing rules that aren't built yet is safer than running them half-built.
  - The release is small and fully specified, and a golden battle already spawns a Hive Carrier.
  - Each choice above is the plainest reading of the build prompt that integer math can state exactly.

### D-035 · 2026-11-23 · M1's economy, waves, and how wave pressure is judged

- **Decision:** `landfall_01` takes the numbers from the design review (`docs/DESIGN_REVIEW.md`, section 2), each checked in the reference model:
  - 300 starting credits;
  - kill credits of 4 per Swarmer, 10 per Skimmer and 30 per Carapace Brute;
  - ten waves as long streams, 36 s apart from 10 s, with Brutes closing a wave;
  - a reference layout in a fixed buying order.

  `tools/wave_pressure.py --check`, in CI, requires:
  - the build prompt's 0.4 to 0.6 on waves 1 to 3;
  - the reference builder (the battle screen's `--autoplay`) to clear with 10 to 16 of 20 lives;
  - a builder with only Pulse Turrets to lose.

  It reports the last wave's ratio but doesn't gate it.
- **Options:** keep the first guesses (they lose by wave 3); enlarge the last wave until the paper ratio reaches 0.8.
- **Reason:** the paper reading of wave pressure is kinder than the sim. It counts every covered tile as a kill zone, spends every credit perfectly and ignores splash. A last wave enlarged to a paper 0.8 wipes the reference builder; about 0.6 is the most a paid-for layout survives. Today the last wave reads 0.59. The bot gates test what the target is for: a stage that a sensible build clears with lives to spare, where counters matter. The playthrough here cleared at 396 s with 10 of 20 lives, 288 kills and 6 leaks; Pulse-only lost at 388 s.
- **Owner question:** M1's done-when says wave pressure is within target. The proposed wording: "0.4 to 0.6 on early waves by the formula; the last wave as hard as a sensible build survives, shown by the reference builder clearing with 10 to 16 of 20 lives while a one-tower build loses." The design review also proposes measuring pressure in the sim instead of on paper.

### D-036 · 2026-11-23 · The combat rules of sim version 3: targeting, calling a wave, the clean-wave bonus

- **Decision:** version 2's rules (D-034) plus three, approved by the owner (D-038), as `tools/reference/sim_model.py` states them in full:
  - **Targeting:** each tower type names its rule in `towers.json`.
    - **First** is unchanged: the least distance left to the Core.
    - **Strongest** picks the toughest kind: the most full HP plus full shield, the wave's HP growth included. Ties go to the least distance left, then the lower id.
    - The Railgun uses Strongest; the other towers use First. M2 lets the player choose per tower, among the build prompt's four rules.
  - **Calling a wave:** a `call_wave` command, with no tile. The earliest wave that hasn't started starts now, and every later wave moves sooner by the same number of ticks. Waves that share a start come together, and the event names the lowest.
    - It pays `call_credits_per_s` for each second skipped, at most `call_credits_max` (counted in ticks: skipped × per second × 100 ÷ 20, truncated).
    - With no wave left to call, it's refused and counted like any other refusal.
  - **Clean waves:** a wave is done when everything it planned has spawned and every one of its aliens, released ones included, has died or leaked. A wave with no leak pays `clean_wave_credits`. A wave can finish before an earlier one, for example after a call; waves that finish on the same tick do so in index order.
  - **Spec and hash:**
    - The spec adds the three bonus fields; the stage sets them.
    - The hash adds each alien's wave and each wave's start, pending count, leak flag and done flag.
    - New events: `WAVE_DONE` (the wave, clean or not) and `CALLED` (the wave, the bonus).
  - `SIM_VERSION` 3. The goldens are re-recorded through CI (D-008).
- **Options:**
  - Strongest by what's left of HP and shield;
  - a call that moves only the next wave;
  - a fixed call bonus;
  - a clean bonus that grows with the wave's size.
- **Reason:**
  - **Strongest by full values:** ranked by HP left, a Railgun's hit makes its target the weakest, so its next shot goes to a fresh alien. Against a pack of 8 Swarmers it killed none, as measured. Ranked by full values, it finishes what it starts and still turns to a Brute over a Swarmer.
  - **Moving every later wave:** keeps the stage's rhythm. Moving only the next wave would bunch it into the one after.
  - **Paying per second skipped:** rewards the risk the player takes. The cap keeps calling a choice, not a farm. In testing, a bot that called every wave the moment the field cleared finished the stage in 220 s instead of 383 s, with 8 lives left instead of 14.
  - **A flat clean bonus:** small and easy to read.
  - **Checks:** each rule is tested in the model (`tools/tests/test_sim_model.py`) and in GDScript (`sim/tests/unit/test_battle.gd`). The fuzz compares the core with the model on generated battles that call waves.

### D-037 · 2026-11-23 · Landfall 01 rebuilt: 13 pads, hairpins, the Plasma Torch at 2.2 tiles, waves of packs

- **Decision:**
  - **Map:**
    - 13 build tiles, down from 20.
    - Each lane bends into two hairpins, with a pad inside each that sees three sides of the lane.
    - The two pads next to the Core cover both lane ends.
    - Both air routes fly straight down the middle, 37% shorter than the ground lanes.
  - **Plasma Torch:** range 2.2 tiles, up from the build prompt's 1.8 (approved, D-038). From inside a hairpin it covers about 8 tiles of lane.
  - **Waves:**
    - Swarmers come in tight packs, 0.15 s apart.
    - Each wave sends three to eight packs over 18 to 30 s, so a Torch's splash pays.
    - The pack size grows from 4 to 16.
    - Brutes close waves 5 and 7, on a lane where the next wave can't catch them before they reach the Core, and come in pairs in waves 9 and 10.
    - Skimmers come in small numbers: 2, 3, 3 and 5.
  - **Kill credits:** 5 per Swarmer, up from 4. The other kill credits and the starting credits are unchanged.
  - **Reference layout:** the order in which a sensible player buys: a Torch in each lane's first hairpin, Pulse Turrets in the center for the air, a Railgun in the center, Torches in the second hairpins, Pulse Turrets by the Core, then two more Railguns.
- **Results** (`tools/wave_pressure.py --check`, in CI):
  - Waves 1 to 3 read 0.48, 0.51 and 0.54.
  - The reference builder clears with 14 of 20 lives. Its only leaks are in waves 9 and 10.
  - Pulse-only loses at 206 s.
  - **Each counter matters:**
    - Torch-only loses, and so does a build without a Railgun or without a Torch.
    - A build with no anti-air clears with 7 lives.
  - **Three stars are reachable:** a short search over build orders found a no-leak build.
  - **The tuning is robust:** all 27 variants of starting credits (275, 300, 325), clean bonus (0, 15, 30) and pack size (×0.9, 1.0, 1.1) clear, and 24 of them with 10 to 16 lives.
- **Options:**
  - D-035's streams of single Swarmers. On this map the reference builder lost by 76 s: a stream gives splash nothing to hit, and one Torch kills 2 of 8 Swarmers spaced 1.2 s apart.
  - Bigger packs early: one Torch is at its limit, and a single early leak costs a kill and the clean bonus, so the builder falls behind for the rest of the stage.
  - Brutes leading packs. A slow Brute in front draws every First tower while the pack behind runs past: 3 of 8 die instead of 7 of 7. That's a good twist for a later stage, not for the stage that introduces the Brute.
  - Upgrades early in the reference build: with pads still free, a new tower buys more than an upgrade (the build prompt's own math), and the builder did worse.
- **Reason:**
  - The build prompt asks for Swarmer packs of 8 to 30 and a Torch that counters them.
  - Several packs spread over a wave keep the build prompt's pressure formula in its band while splash does its job.
  - Each wave was tuned to leave the reference builder a margin: HP could rise 22% to 106% in waves 1 to 7 before it leaked, and the squeeze is saved for the last three.

### D-038 · 2026-11-23 · The owner's answers to the design review

- **Decision:** the owner approved every recommendation on 2026-11-23 ("go with all your recommendations"):
  1. **The done-when wording (D-035):** "0.4 to 0.6 on early waves by the formula; the last wave as hard as a sensible build survives, shown by the reference builder clearing with 10 to 16 of 20 lives while a one-tower build loses."
  2. **Targeting:** the Railgun defaults to Strongest, and each tower has a default of its own (D-036).
  3. **Calling a wave:** the next wave can be called early for 1 credit per second skipped, at most 15 (D-036).
  4. **Clean waves:** a small bonus for a wave with no leak, 15 credits (D-036).
  5. **The map:** about 12 or 13 pads, with a hairpin per lane (D-037).
  6. **The Plasma Torch:** range 2.2 tiles (D-037).
  7. **Stars:** hard to max. Three stars need 90% of lives kept (18 of 20). Hard and Nightmare modes unlock later.
  8. **Base building in M3:** buildings that visibly grow, builder drones, raid scars to repair, a colony log and a coverage overlay (`docs/DESIGN_REVIEW.md`, section 3).
  9. **Mini-games:**
     - Red Team and Par Drills come first, and the Specimen Bench is a tutorial. Salvage Sweep is dropped.
     - Mini-games pay a small daily amount out of the existing daily reward budget, never on top of it.
- **Build prompt:** items 2, 3, 4, 6 and 9 depart from the build prompt. The owner's copy changes first (working rule 4). Proposed wording:
  - **Towers:** "Each tower has a default targeting rule: the Railgun Strongest, the rest First."
  - **Waves:** "The player may call the next wave early for 1 credit per second skipped, at most 15. A wave cleared with no leak pays 15 credits."
  - **Starting tower stats:** the Plasma Torch's range of 2.2 tiles.
  - **Base:** the mini-game list above, with its reward rule.

### D-039 · 2026-12-19 · The concept art direction

- **Decision:** the owner approved the direction of seven concept pieces ("I like the direction"), saved in `docs/art/concept/` with their prompts. They are the target for the final-art style test and production (`docs/ART.md`):
  - the battle screen;
  - a boss battle;
  - key art;
  - the hive;
  - the towers;
  - the colony base;
  - the raid units.
- **What they keep from the placeholders:**
  - the top-down portrait view and the Landfall 01 layout;
  - the color meanings: cyan you, magenta the hive, violet shells and yellow eyes;
  - each alien's silhouette and each tower's shape.
- **What they add:** painted shading, worn rock, magenta-veined lanes, a detailed Core and colony, and the effects of each tower.
- **Options:**
  - keep the flat vector look of the placeholders as final art;
  - wait for the style test after M2 with no target picture.
- **Reason:**
  - The owner asked for concept art of the planned look and approved it.
  - A target picture lets the style test check one tower, one alien and one tile against something concrete.
- **Limits:**
  - These are references, not assets: nothing from them ships until it is redrawn or cleared.
  - They were made with Higgsfield on the owner's plan. Before any of this art, or anything traced from it, ships, the plan's commercial-use terms must be confirmed and the shipped files logged in `docs/ASSET_LOG.md`.

### D-040 · 2026-12-22 · M2 starts before the M0 phone check and the M1 playtest

- **Decision:** M2 is built now on the session branch. The plan and its status are in `docs/milestones/M2.md`.
- **Options:** wait for the phone check and the playtest.
- **Reason:** the owner asked to continue building. As in D-033, this departs from the build prompt's rule to finish a milestone before the next. Nothing merges into `main` until M0 passes on the owner's phone, and M1's playtest and 60 fps check still have to happen. M2's APK contains everything M1 has, so one playtest can cover both.

### D-041 · 2026-12-22 · The combat rules of sim version 4: slow, reveal, mark, and a targeting rule per tower

- **Decision:** version 3's rules (D-034, D-036) plus the build prompt's status effects and targeting choice, as `tools/reference/sim_model.py` states them in full. All six towers can now be built.
  - **Order within a tick:** commands, spawns, moves, shield regen, **beacons**, tower shots, then releases and the rest as before. Beacons see where the aliens stand after this tick's moves, and every shot of the tick sees the beacons' work. A beacon counts from the tick it's placed and stops on the tick it's sold.
  - **Slow** (Ion Disruptor, 20% for 2 s):
    - Every hit slows, whatever its damage. A hit on tick *h* slows the moves of ticks *h* + 1 to *h* + 40. A splash would slow everything it hits.
    - Each tower has one slow on an alien. Its next hit starts the time again and never adds to it. Slows of different towers add, up to `slow.max_total_bp` (40%).
    - A slow outlives the tower that caused it. Upgrades don't change it.
    - Movement counts in thousandths of a tile × 20 ticks × 10,000 and carries the remainder, so a slowed speed is never rounded.
    - The duration is the ability's `slow_ms`, a new required field. 2,000 ms is a default until the owner answers Q5.
  - **Reveal** (Sensor Beacon):
    - A cloaked alien in range is revealed on that tick and for `reveal.linger_ms` (3 s, 60 ticks) after its last tick in range, even if the beacon is sold.
    - Any tower whose counter rating against cloaked aliens isn't 0 can target a revealed one, and splash hits it too. It takes full damage: `unrevealed_damage_bp` no longer applies.
  - **Mark** (Sensor Beacon):
    - An alien in range on this tick takes `mark.damage_taken_bp` (10%) more from every hit. Two beacons mark no harder than one, and the mark ends as the alien leaves.
    - **In the damage pipeline:** level damage, counter, cloak share, **mark**, shield, armor, floor. Damage × (10,000 + 1,000) ÷ 10,000, truncated once. So shield and hull both take the extra, and the 1-point floor stays 1 point.
    - A beacon marks every class, cloaked and air included. The sim refuses `mark.stacks: true`.
  - **Targeting:** First, Strongest, **Weakest** (the least full HP plus full shield) and **Fastest** (the highest speed under its slows, hits from earlier in the same tick included). Every rule breaks ties by the least distance left, then the lower id.
  - **Retarget:** a fifth command, `retarget`, with a tile and a rule.
    - It's free. On an empty tile it's refused and counted.
    - It sets the tower's re-pick time to now, so its next shot picks by the new rule.
    - A new tower starts with its type's rule; upgrades keep the player's choice.
  - **Hash:** adds each tower's rule, and each alien's mark, the last tick it's revealed, and its live slows (tower, share, last tick) in tower id order.
  - **Golden config:** re-frozen with `slow_ms` as its only change. New golden scenario: `g06_status_effects`. `SIM_VERSION` 4; the goldens are re-recorded through CI (D-008).
- **Options:**
  - one slow per alien, the strongest or the latest;
  - a slowed speed rounded to whole thousandths a second;
  - a mark that lasts a while after a hit or after leaving range;
  - the mark on hull damage only, after armor;
  - beacons that act after the towers or in id order among them;
  - Weakest by HP left;
  - a retarget that waits for the next re-pick, or costs credits.
- **Reason:**
  - **One slow per tower, added and capped:** the build prompt says slows stack from all sources to 40%. Two Disruptors reach the cap; a tower stacking with itself would reach it alone.
  - **2 s:** a Disruptor fires every 0.625 s, so an alien stays slowed throughout its range and for 2 s past it. That rewards placing it ahead of the guns without holding a whole lane.
  - **Mark while in range:** it needs no timer, and the beacon's range ring shows exactly where it works.
  - **Mark before the shield:** "damage taken" covers shields too, and one multiplication on the raw hit rounds once.
  - **Beacons before shots:** a tower never misses an alien the player can see inside a beacon's ring, and tower ids don't matter.
  - **Weakest by full values:** it mirrors Strongest (D-036), so a tower finishes what it starts.
- **Checks:**
  - The fuzz compares the core with the model on battles with cloaked aliens under beacons, several slows, retargets and misuse. Its random configs now include evenly matched ones: before, only 2 of 500 battles had a slowed speed that wasn't a whole number, and a planted rounding bug went unseen.
  - 16 planted bugs in the core, each caught: a slow one move too long; the cap ignored; the total not redone when a slow ends; a hit that doesn't restart its slow; a linger one tick short; marks that cancel in pairs; a mark that outlasts its range; the mark after the shield; beacons after the shots; a revealed alien still at the unrevealed share; Fastest blind to slows; Weakest by HP left; a retarget that waits for the old re-pick; Strongest read from the type, not the tower; a rounded slowed speed; an unchecked rule in the queue.
  - **Landfall 01 is unchanged:** none of its towers has an effect. The reference builder still clears with 14 lives.
  - **Speed:** on the builder's x86-64 workspace, a 180 s battle with 60 towers (10 beacons, 20 Disruptors) and 300 aliens too tough to die replays in about 50 ms, process start included. With 1,200 such aliens it takes about 125 ms, where the same battle without effect towers takes 104 ms and took 90 ms in version 3. Beacons search the spatial grid, and a tower that can't hit anything never searches.
### D-042 · 2026-12-22 · The Chorus and the abyss are the default look for now

- **Decision:** the game shows the Chorus (living sound in crystal and glass) in place of the hive's insects, on dark stone plates over a violet abyss.
  - Enemy ids, classes, stats and stages don't change. Each being of the Chorus stands in for one enemy id (`docs/ART.md`).
  - The hive's sprites stay in the game. `FACTION` in `client/game/art.gd` switches between the two with one line.
  - The abyss ground shows under both factions.
- **The owner's call, still open:** whether the Chorus replaces the hive or joins it as a second faction. Default until then: only the Chorus shows.
- **Options:**
  - keep the hive until the owner decides;
  - give each faction its own enemy ids now.
- **Reason:**
  - The owner finds insect aliens overused, rejected plain triangles as too basic, and likes the Chorus on the abyss map best of the concepts.
  - Playtests should show the look the owner is leaning toward.
  - Separate ids would need balance work that a "replace" answer would throw away.
- **Limits:**
  - It is a skin: undoing it is the one line above.
  - The art is original and drawn in code. The concept pictures are references only (D-039).
### D-043 · 2026-12-22 · More stages, their gates, the balance simulator and the stage select

- **Decision:**
  - **Landfall 02, "Broken Ridge"** (11 waves, 13 pads, 325 starting credits) introduces the Shield Drone and the Flak Battery.
    - **Map:** the west lane folds into two vertical hairpins at the top, then runs straight down the middle; the east lane folds at the bottom. The two fronts sit at different heights, and both air routes cross the middle.
    - **Waves:** Skimmers now fly in packs of 3 to 8, which is what makes the Flak Battery's splash pay. Shield Drones come one to three at a time.
  - **Landfall 03, "The Narrows"** (12 waves, 13 pads) introduces the Phaser, the Sensor Beacon and the Ion Disruptor. Both lanes cross one neck in the middle of a figure eight, so one well-placed beacon matters. It was drafted outside the config and joined the shipped stages once sim version 4 (D-041) could run those towers.
  - **The gates of `tools/wave_pressure.py --check` hold for every stage:**
    - waves 1 to 3 at 0.4 to 0.6 by the formula;
    - the reference builder clears with 10 to 16 lives;
    - Pulse Turrets alone lose;
    - every tower a stage introduces matters: the best build without it (its places skipped, or given to any other tower) loses or keeps at least 5 lives fewer.
  - **`--robust`** plays 27 nudged versions of each stage (starting credits -25, 0 and +25; clean bonus 0, 15 and 30; packs at 90, 100 and 110%), and every one must clear. It isn't in CI.
  - **`tools/balance_sim.py`, balance simulator v1:** a tower's value is the strongest stream of a class that 1,200 credits of it hold on a test lane, killing at least 80%, as HP per second per 100 credits. A tower the sim can't run shows as "waiting on the sim" and is measured once the sim runs it. `--check` asks each tower to win the classes it's Strong against. The Pulse Turret is Strong against nothing, so it's checked where no tower is Strong: Cloaked.
  - **The client:**
    - Play opens a stage select. A stage opens when the one before it is cleared, and the best stars are saved in `user://campaign.json` until the server keeps them (M4).
    - Autoplay never saves stars.
    - The tower sheet's targeting button shows once the sim has more than two rules.
    - Commands given before "Start wave 1" now run at once. Before, a tower built there stayed invisible, and its credits unspent, until Start.
    - Buttons that appear by themselves (the end screen, Start after a build) stay off for 0.6 s.
    - In the game's text, the aliens are the Chorus: Chime, Geode, Bell, Ribbon, Lens and Cathedral. Config ids don't change.
  - **`tools/ci/battle_check.sh`** plays every stage, and also fails if the autoplay builder doesn't clear one.
- **Results** (reference model, 2026-12-22):

  | | Landfall 01 | Landfall 02 | Landfall 03 |
  | --- | --- | --- | --- |
  | Waves 1 to 3 | 0.48, 0.51, 0.54 | 0.42, 0.43, 0.49 | 0.46, 0.44, 0.49 |
  | Reference builder | 14 lives | 14 lives | 12 lives |
  | Pulse Turrets only | lost at 206 s | lost at 277 s | lost at 334 s |
  | Best build without a new tower | none is new | no Flak: lost at 343 s | no Ion: 2 lives; no Beacon: lost |
  | Nudged versions that clear | 27 of 27 (9 to 16 lives) | 27 of 27 (4 to 18 lives) | 23 of 27 |

  Landfall 03's playthroughs used the version 4 model before it was merged, so they must be run again after the merge.

  Value per 100 credits, on sim version 3: against Swarmers the Plasma Torch holds over 133, the Pulse Turret 22 and the Railgun 7. Against Skimmers the Flak Battery holds over 167 and the Pulse Turret 20. The Railgun leads on Brutes (18 against 4) and is the only one that stops a Hive Carrier. Every measurable matchup passes.
- **Options:**
  - ship landfall_03 now, with towers that do nothing;
  - measure value as kills in one oversaturated stream: it overstates splash and scores single-target towers near zero, because their fire spreads over aliens that then leak;
  - let the new-tower gate compare only with the build that skips the tower. Swapping it for another tower is the stronger test: on an early draft of landfall_03, Pulse Turrets in the Ion Disruptors' places did just as well.
- **Finding for the owner:** on the version 4 model, with a Sensor Beacon standing by, the Railgun holds slightly more Phasers per credit than the Pulse Turret (17.9 against 16.7), so `--check` fails there for the Pulse Turret alone. The build prompt gives neither tower an edge on Cloaked. Either accept that the generalist wins nothing outright, or give it a small edge.

### D-044 · 2026-12-22 · Steadier stages, what-beats-what panels and first-play hints

- **Decision:**
  - **Landfall 02 and 03 are retuned** (these numbers replace D-043's): group sizes and the reference layouts changed, with 25 more starting credits each (350 and 375). Maps, wave order and Landfall 01 are unchanged. Every nudged version must now clear in CI (`wave_pressure.py --check --robust`).

    | | Landfall 02 | Landfall 03 |
    | --- | --- | --- |
    | Waves 1 to 3 | 0.42, 0.45, 0.53 | 0.43, 0.41, 0.47 |
    | Reference builder | 15 lives | 15 lives |
    | The 27 nudged versions | all clear, 14 to 18 lives (was 4 to 18) | all clear, 13 to 18 lives (was 23 of 27) |
    | Pulse Turrets only | lost at 343 s | lost at 340 s |
    | Best build without a new tower | no Flak: lost at 344 s | no Ion: 7 lives; no Beacon: lost |

  - **A long press explains** (build prompt, Onboarding and UX): on a tower's card, what it's strong and weak against and what else it does; on the next wave in the top bar, every alien in it, against this stage's towers. All of it is read from the loaded config (`client/game/matchups.gd`). The battle holds while a panel is open.
  - **First-play hints:** picking a pad, building, the first hidden wave, the first air wave, and calling a wave. Each shows once, above the sheet, while the battle runs on. "No more hints" ends them all. They're saved in `user://hints.json`, and autoplay never shows them.
  - **The open sheet stays true:** it shows the rule the sim's tower follows, and its buttons light up when the credits arrive.
  - **CI plays a battle by touch** (`tools/ci/tap_battle.gd`): it builds, holds, retargets, changes speed, pauses and reads each hint, then the worker replays it to the same hash. Its screenshots are uploaded with the battle video.
- **Fixed:** the "nothing you've built can hit cloaked aliens" warning ignored a Sensor Beacon.
- **Options:**
  - let the battle run behind the panels: reading would cost lives;
  - a hint that stops the battle: it interrupts a player who already knows.
- **Limits:** the group sizes and layouts came from a search over the reference builder's results, which favors that builder. As a check, versions the search never saw (credits up to 40 either way, packs at 85 to 115%, HP 5% either way) also cleared, with 10 to 18 lives. How the stages feel to a person is still for the playtest.

### D-045 · 2026-12-22 · The offline raid prototype: sim version 5

- **Decision:** a battle spec with `mode: "raid"` plays an army against a saved base, on one phone, with no server. `tools/reference/raid_model.py` states the rules in full.
  - **Inputs** (`raid.schema.json`):
    - **The base:** lanes (each with an air route), towers with levels and targeting rules, walls, a garrison in order, and the Core's tile and HP.
    - **The army:** a count per unit type, within 40 + 2 × Nexus level supply, and at most one Breacher.
    - **Commands:** only `deploy`, with a unit type and a lane. One unit each; refused and counted when none is left.
  - **Ends:** **breached** when the Core falls, and only that is the attacker's win; **repelled** when no attacker is alive or undeployed; **timed out** at 180 s.
  - **Each tick, in order:** deploys, one garrison unit out, moves (attackers, then garrison), Aegis shields, shield regen, beacons, towers, then units of both sides in id order.
  - **Units:** the HP, armor, shield, speed and movement of the alien of their class, times their own PvP multipliers. They fire like towers, by charge.
  - **What a unit shoots:** the nearest enemy unit in range, then the nearest tower, wall, and the Core. Units see cloaked units; towers still need a beacon.
  - **Walking:** a unit stands to fight units and the Core, and shoots towers and walls as it passes. The Breacher (`siege`) goes for towers, walls and the Core first and stands until they fall.
  - **Damage:** the prompt's unit cycle, with ratings of its own so PvP tuning can't touch PvE; then mark, shield, armor and floor as in PvE. The Breacher does ×3 to towers and walls, ×1 to the Core.
  - **Aegis:** allies within 2 tiles have 80 more shield. It comes full the first time only, doesn't stack, isn't for itself and goes when they leave.
  - **Ghost:** once, it turns off the nearest working tower within 2 tiles for 5 s. A tower that's off doesn't shoot, charge, reveal or mark.
  - **Garrison:** while attackers are on the field, one unit a second leaves the Core, onto the lane where an attacker is closest to it. It walks toward the front attacker on that lane, out or back.
  - **Walls:** a wall holds each ground unit that reaches it for 4 s, or until it falls, and each unit once. So it slows and can never seal a lane, whatever the layout.
  - **Towers:** they have HP, ×1.45 per level. A fallen one stays down for the raid.
  - **Left out:** traps, commanders, casualties, loot, breach shares, modifiers, retreat.
- **PvE is unchanged.** The hash gains fields only in a raid. The version 4 and version 5 cores gave the same outcome, ticks, lives, credits, kills, leaks and refusals on 15,976 generated PvE cases (30,486 answers, fuzz seeds 1, 7, 57 and 99). Every hash changes with `SIM_VERSION`.
- **Provisional numbers,** all in `config/balance/raids.json`, none from the build prompt: unit damage, fire rate and range, the PvP multipliers, tower, wall and Core HP, the wall's hold, the Aegis's shield and radius, the Ghost's reach, the garrison's pace.
- **Balance** (`tools/raid_sim.py --check`, run by the tool tests): three sample bases at Nexus 3, 6 and 9, each with an attack plan.
  - Each plan breaches its base, in 92, 108 and 103 s.
  - Every careless army loses: all one unit type at the full supply limit, sent six ways, 108 armies in all.
  - **Finding:** the Breacher is close to required. Of random mixed armies with one, 80%, 60% and 34% won, by base; with two Bulwarks in its place, 0, 0 and 7 of 400.
- **Options:**
  - a separate raid sim next to the PvE one: towers, beacons and slows would exist twice;
  - walls that block until broken: a layout could then seal a lane;
  - a garrison assigned to lanes: the attacker would just take the other lane;
  - units that stand for every tower: armies stall at the first pad;
  - one shared rating table for towers and units.
- **Reason:** reusing the PvE towers means a player's base defends exactly as it does against aliens. The rest are the plainest readings of the build prompt that keep a raid moving toward the Core.
- **Checks:**
  - The fuzz plays random raids, on the shipped config and on random ones, and raid inputs built to break the core's limits. The golden `g07_raid` uses every unit, wall and ability.
  - 24 planted bugs, each caught: 23 by 900 fuzz cases, and an unchecked supply limit only by the new misuse list. It breaks every raid input and misuses every command once per run, so a short run can't skip one.
  - **Speed**, on the builder's x86-64 workspace, process start included: the three plans take about 5 ms each. 40 units against 20 with 100 times the HP, fighting the full 180 s, take about 20 ms. 200 against 100 take 46 ms with normal HP; with 100 times the HP, about 107 ms, which is just past the 100 ms target but several times the size of any army the supply limit allows.

### D-046 · 2026-12-22 · The raid on screen

- **Decision:** raids are playable offline, from a card under the stages.
  - **Scouting** (`client/scenes/raid_prep.gd`): pick a base, see it as it stands with its towers and garrison, and build an army within the supply limit. "Recommended" fills in the base's attack plan. The attacker's Nexus level is the base's own. The Breacher's limit of one holds here too. Holding anything shows what beats what, read from the config.
  - **The raid** (`client/scenes/raid.gd`): pick a unit's card, then tap a lane; one tap sends one unit. The clock waits for the first one. A tap where lanes run together sends nothing and says so.
  - **Auto-deploy** sends what's left by the base's plan, then anything the plan doesn't have down its main lane, one a second. Pressing it again takes over by hand.
  - **The result:** breached, repelled or out of time; towers destroyed, garrison beaten, units lost and what killed them. The best result per base is kept in `user://raids.json` until the server keeps it (M5): a breach beats none, then the quickest, then the least Core left.
  - **Hints:** scouting, building an army, deploying, and the first time a Ghost, a wall or the garrison acts.
- **Shared with the battle screen,** rather than copied: the interface's frame (`hud_base.gd`), ticks from frame time (`battle_clock.gd`), arguments, setup and replays (`battle_run.gd`), sliding between ticks (`glide.gd`), tower shots (`shot_fx.gd`) and saves (`save_file.gd`).
- **CI:** `tools/ci/battle_check.sh` raids every base with auto-deploy, which must breach it, and plays one raid by touch (`tools/ci/tap_raid.gd`). The worker replays each to the same hash.
- **Options:**
  - the clock running from the start: the player would lose time reading the base;
  - swiping units onto a lane: slower one-handed, and easy to drop on the wrong lane;
  - undoing a deploy: the sim has no such command.

### D-047 · 2026-12-22 · The Nave: the first boss stage

- **Decision:**
  - **Landfall 04, "The Nave"** (12 waves, 13 pads, 500 starting credits) is the first stage with a Hive Carrier (the Cathedral). It allows all six towers.
    - **Map:** the only stage with one lane: 31.5 tiles that fold across the map, so every pad works on the same line. Flyers cut across it from the other side. A Cathedral walks the lane in 63 s, longer than the 36 s between waves, so later waves catch up with it.
    - **Waves:** a Cathedral in wave 7 as the warning, and another in wave 12 with every other class around it. Each of the six classes comes at least twice.
    - **HP grows 7% a wave** here, against 9% in the other stages. At 9%, no build we found could afford both the wave 7 Cathedral and the packs around it.
  - **New gates in `tools/wave_pressure.py`:** a later stage that introduces no tower must need every tower it allows, by the rule for new towers; and the reference builder must destroy every boss.
  - **Boss waves have a target of 1.0 to 1.2** by the formula (the build prompt's "about 1.1"). It's reported, not gated, like the last wave's (D-035).
  - **On screen:** "Next wave: a Cathedral" under the top bar while the next wave brings a boss, then its name, health and shield until it's gone. The first one also gets a one-time hint that names the towers strong against it. A boss is any alien of the Titan class.
  - **Both pause menus have a Detail button:** Auto, High or Low (`client/game/detail.gd`).
  - **"No more hints" now also covers hints added in later versions.**
- **Results** (reference model):

  | | Landfall 04 |
  | --- | --- |
  | Waves 1 to 3 | 0.43, 0.45, 0.46 |
  | Boss waves 7 and 12 | 0.28 and 0.37 |
  | Reference builder | 13 lives, both Cathedrals destroyed |
  | The 27 nudged versions | all clear, 10 to 15 lives; 42 of 54 Cathedrals destroyed |
  | Pulse Turrets only | lost at 379 s |
  | Best build without one tower | no Ion Disruptor: 7 lives; without any other: lost |

- **Finding for the owner (Q1): 1 life is too low for a leaking Cathedral.** A build that lets both walk into the Core still clears this stage with 18 of 20 lives, so the best play can be to ignore the boss. At 10 lives each, the same build would lose, and one that destroys them wouldn't notice. The number isn't changed.
- **Options:**
  - two lanes, one straight down the middle for the Cathedral: it reached the Core in 27 s, before any affordable build could stop it;
  - gate the boss waves at 1.1: the formula divides by every credit earned so far spent on the single best tower, which no real build does;
  - freeze the battle for the boss's arrival: it interrupts, and the notice comes a wave ahead.
- **Limits:** like D-044, the group sizes and layout came from a search over the reference builder. Versions it never saw (credits up to 40 either way, packs at 85 to 115%, HP 5% either way) also cleared, with 4 to 15 lives.

### D-048 · 2026-12-22 · The map and the base come next, and lane battles become a side mode

- **Decision:** the builder starts the map and the base now, on the phone only (`docs/milestones/EMPIRE.md`). Lane battles stay as built and become a side mode, opened from the Rift Gate or by a special enemy on the map. Fights on the map resolve on their own.
- **Options:** keep the build prompt's order (M2, then M3 to M7).
- **Reason:** the owner said the lane battles should be a mini-game inside a 4X map game, and that this was always the game. The build prompt already has the map, scouting, marches, garrisons, reinforcements, rallies, clans and AI rival colonies, but its milestones put them in M3 to M7.
- **Departs from the build prompt:** the order of milestones; raids fought in lanes with units deployed by hand; camps and the new buildings in `docs/GAME_DIRECTION.md`. The owner's doc changes first, so `docs/BUILD_PROMPT.md` stays as it is until then.
- **On hold:** raid balance version B, the boss's leak cost (Q1) and more lane stages.

### D-049 · 2026-12-22 · A tense, competitive game for people who play hours a day

- **Decision (owner):** the game isn't casual. It's tense and competitive, and needs hours a day of real playing time. The average player plays 3 to 5 hours a day, and dedicated players 8 to 12. The fairness target "Casual pace" (a 30-minute player stays within 5 Nexus levels of the 2-hour player at day 60) no longer applies.
- **Builder's reading:** the reference player is active for 4 hours a day, in one long sitting or several. Pace and difficulty are set for them, and there must still be things worth doing at 8 to 12 hours. Those hours must be filled with decisions, not waiting. Someone who plays 30 minutes a day falls behind, and nothing is tuned to prevent it. Everyone is away for at least half the day, so offline defense still matters.
- **Unchanged until the owner says otherwise:** every other fairness target, including "Marathon progress" (a 12-hour player has at most 1.5 times the 2-hour player's base progress at day 60; it now pulls against this decision, and the owner has been asked), the limits on paid progress, new-player protection and secured resources.
- **Departs from the build prompt:** the "Casual pace" target, and "Sessions work at any length". The owner's doc changes first; `docs/BUILD_PROMPT.md` stays as it is until then.

### D-050 · 2026-12-22 · A realistic, dark look and a much bigger world

- **Decision (owner):** the first sector map looked "cheap and cheesy". The realistic renders in `docs/art/concept/` ("The world") are the look to aim for, and the map must be bigger and more spread out than they show. It replaces the flat, outlined style on the map and in the base; the tower battles follow.
- **Builder's numbers, provisional:** the phone version's map grows from 40 by 40 tiles to 120 by 120, nine times the area. Near neighbors stay 1 to 3 minutes away. The edge to the center takes about 25 minutes, so forward camps matter. Places sit in clusters with wilderness between, not evenly.
- **Reason:** scale and distance make the center a goal for months, and make every long march a risk.
- **Departs from the build prompt:** its longest march is 20 minutes, across the whole map; `docs/ART.md`'s flat style. The owner's doc changes first.
- **Before release:** confirm that the Higgsfield plan's terms allow commercial use of any AI-made art the game would ship.

### D-051 · 2026-12-22 · Two thrones instead of one

- **Decision (owner):** the world has two main objectives, not one, so that there is always conflict and equal opportunity to rule. Each gives its rulers its own bonus.
- **Builder's proposal:** the War Voice (attack and marching) and the Ward Voice (defense, healing and gathering). One guild can't hold both. Everything about them is equal except the kind of bonus.
- **To prove before it ships:** neither bonus is better (guilds should want both about equally), holding a citadel doesn't snowball, and the holder can be beaten.
- **Replaces:** the single center in D-050 and the build prompt's Hive Core. The owner's doc changes first.

### D-052 · 2026-12-22 · Room for thousands of players

- **Decision (owner):** the map must be much bigger still, "maybe twice the size", to fit thousands of players without bases crowded side by side.
- **Builder's numbers, provisional:**
  - The phone version's map is 240 by 240 tiles, twice as wide as D-050's 120.
  - The online world is 600 by 600, for about 3,000 players, and no base may be placed or moved within 6 tiles of another, except a camp.
  - Checked by placing 3,000 bases at random on the concept map (56% land): all fit, and the typical nearest neighbor is 6.6 tiles away, a 3-minute march. A first idea, 480 by 480 with a 4-tile rule, gave only 4.7 tiles. About 3,000 is close to full, so more players need another world.
  - The edge to a citadel takes about 28 minutes on the phone version's map and about 70 online, so guilds move forward with camps and bases.
  - Provinces open as players arrive, so a new world isn't empty either.
- **Reason:** at 120 by 120, 3,000 bases would stand less than 2 tiles apart.
- **Departs from the build prompt:** 1,000 active colonies per server, and marches of at most 20 minutes. The owner's doc changes first.
- **To prove before it ships:** a server and a phone can handle a world this size. Neither has been measured.

### D-053 · 2026-12-22 · The app opens on the base

- **Decision:** the base is the first screen. A shared frame (resources, navigation, alarm, sheets) sits over the base and the map, and one running empire (`client/game/empire_run.gd`) serves both, saved on the phone. The stage select and practice raids open from the Rift Gate. The phone tests (Performance test, Sim tests, Plugin Lab) moved to **gear button > Developer menu**, which can also skip time or start a new colony.
- **Under threat, honestly:** the alarm shows only for a real march, with its real arrival time. It offers four answers, each lit only when it works: call help, shelter, Ward Note, recall. Reports open with the dead, the wounded and what was taken, then why, then a way to strike back. Nothing on these screens sells anything.
- **Limits:**
  - a Rift level plays its stage at the stage's own difficulty, whatever the level says, and the commander doesn't yet change the battle. Both need a sim change;
  - time follows the phone's clock, so it can be cheated until the server keeps it (M4);
  - the art is a stand-in, kept easy to replace (`docs/ART.md`).

### D-054 · 2026-12-22 · Rift levels and commanders in the lane battle: sim version 6

- **Decision:** commander strength decides how deep a player gets in the Rift (owner). A battle spec may have a `rift` part: the level's difficulty, a damage share for towers, and one ability. Without it a battle plays as in version 5.
- **Difficulty** scales every alien's HP and shield after its wave's scaling, each step truncated, the HP at least 1. It comes from the level alone: +2% of level 1 per level.
- **The commander's level** adds 3% damage per level after the first to every tower, and to an Orbital Strike. Their passive adds 5% to their own towers from the first level, and 1% more at levels 5, 10 and 15, to the build prompt's 8%. Tempest's covers the Flak Battery and the Ion Disruptor. These add up, apply before the counter rating, and count in the Rift only: never on the map, so depth there can't be turned into raiding power.
- **Abilities**, one per commander, ready at the start and then every 45 seconds, or 30 for the EMP Pulse:
  - Orbital Strike hits every alien in its radius once, cloaked or not, with no counter and no pierce. Its kills pay, and what they release joins at once.
  - EMP Pulse takes the shield of every alien in its radius and holds it still.
  - Rally makes every tower fire faster for a while.
- **Order:** an ability is a command, so it acts before that tick's spawns and moves, where the last tick left the aliens. A use before it's ready is refused and counted, like any other refused command.
- **Refused:** a raid with a `rift` part. The build prompt has abilities in raids too; that needs its own rules, since they would hit defenders.
- **Evidence** (`tools/rift_depth.gd`: a simple player who tries ten layouts and uses the ability when enough aliens are in reach). The deepest level each stage's map is cleared at:

  | Commander level | Stage | Nobody | Bastion | Tempest | Harrier |
  | --- | --- | --- | --- | --- | --- |
  | 1 | Landfall 01 / 02 / 03 / 04 | 11 / 7 / 10 / 13 | 12 / 9 / 14 / 18 | 12 / 8 / 15 / 18 | 14 / 9 / 14 / 18 |
  | 8 | Landfall 01 / 02 / 03 / 04 | the same | 25 / 23 / 28 / 33 | 25 / 23 / 30 / 30 | 27 / 22 / 27 / 31 |
  | 15 | Landfall 01 / 02 / 03 / 04 | the same | 39 / 34 / 43 / 47 | 38 / 36 / 45 / 44 | 41 / 34 / 41 / 46 |

  The wall moves with the commander's level, and the best commander depends on the map: Harrier against swarms (01), Tempest against shields and fliers (03, and 02 at the top), Bastion against the Hive Carriers (04). The right one is worth 1 to 4 levels.
- **Provisional:** every number above, in `config/balance/empire.json` under `commanders` and `rift`.

### D-055 · 2026-12-22 · Raid rules that stop farming and keep fights fair

- **Builder's choices, provisional, for the owner to change:**
  - The cuts for hitting far weaker colonies, and for hitting the same one again, also shrink what the army can carry. The build prompt cuts only the loot, but the army's carry is what limits most raids.
  - A lost attack counts as a hit on a colony only if it did partial-breach damage or killed a quarter of the garrison's HP. The build prompt counts every hit, which would let a player use up a rival's daily hits with tiny armies.
  - A lost attack's report shows only what it fought.
  - Marches take half as long at Nexus 1 and 2, and three quarters at 3.
  - Hitting down cuts loot 29% per level beyond 2, to the 10% floor. **Departs from the build prompt**, which has 20%: with that, farming far weaker colonies still paid too well.
  - No invasion arrives once the player has been away for an hour. Computer raids on a base stay at 2 a day. The rest of the danger is on the map, where rivals may attack the player's camps, gathering teams, gates and loaded marches up to 24 times a day.
  - From Nexus 5, the next Nexus level needs every other building at the Nexus's level. Without that a player could rush the Nexus alone and reach 15 in about three weeks; the build prompt wants nobody there before day 70. Build time also grows 1.44 times a level instead of 1.4.
  - Camps, gathering teams and gates cost a little alloy to hold.
  - Two rivals of one region may raid together, each with 15% more troops than one march of the player's may have. That bends the rule that rivals march like the player. Without it 9 to 15% of raids broke in, whatever else changed. It never starts once the player has been away for half an hour.
  - **More to choose in the second week** (provisional): wrecks that open and close, rivals' convoys worth scouting, and a guild goal the player picks. Each asks for the same two marches, so taking one means leaving another. Nothing is lost by not playing: no wreck comes down for a player who is away, and a goal waits.
  - However full the stores, the raids of one absence together take at most 6 hours of production. A 60-day run of 12 hours a day had a night that cost 29.8 hours.
- **Evidence, 60 days** (one seed each, week-two rules, before that limit): the 4-hour player reaches Nexus 11 on day 24, 12 on day 34 and 13 on day 52; the 12-hour player on days 14, 23 and 38. Neither reaches 14 by day 60. From about day 30 both have full stores.
- **Fixed:** a beaten gathering team lost none of its load, because it was worked out after the team had fallen. Attackers now get the 60%.
- **Evidence for the raids, before wrecks and goals** (`tools/empire_pace.gd`, 8 seeds, 10 days of 4 hours, a player who meets every threat they can): 29 of 104 raids on the base broke in (28%), the worst night took 7.3 hours of production, and rivals came for what the player had on the map 1.2 times an hour of play, none of it in the three protected days.

### D-056 · 2026-12-22 · The commander's ability on screen, and touch runs that can't pass by skipping

- **The gate** says, before a level starts, how much tougher its aliens are, what the commander adds, what their ability does, and what the same commander would add at higher levels.
- **The ability** is one big round button beside the Core. Rally goes off on the tap. Orbital Strike and EMP Pulse take a second tap on the map: the circle under the finger is exactly what will be hit, letting go fires, and another tap on the button calls it off. The battle runs on while aiming.
- **The Rift as the next step** shows only when nothing else can be ordered or collected, no swarm or raid is coming, and no army is idle at home. Told no, it stays away for 15 minutes.
- **A called swarm** shows its size, what earlier calls added, and what winning pays as things stand, before the button.
- **An open sheet** is never built again between a finger going down and up: the tap would be lost.
- **Touch runs** (`tools/ci/tap_*.gd`) count every script error as a failure, the empire's also checks that each section ran to its end, and `battle_check.sh` fails on "SCRIPT ERROR" in the output whatever the script says. The empire run's last Rift battle is replayed by the worker.

### D-057 · 2026-12-22 · The alarm holds several threats at once

- **Order:** what lands within two minutes comes first, then what costs most: troops by their price, alloy and energy at 1, glass at 100, and a gate 1,500 on top. Two marches that go together are one threat.
- **The bar** shows the first threat with its place, what is at stake, the clock and its own answers; the next two get a slim row each. The sheet has them all in the same order. On the map there is only the bar.
- **Answers** come from the rules: Reinforce and Ambush show only where the rules allow that order, and Reinforce or Ambush is off when nobody at home gets there in time. The strongest army that fits is sent.
- **Let go** only takes a threat out of the bar. It stays on the list, marked.
- **Under a finger** the bar never changes, and a tap within 0.35 s of a change doesn't count.
- **The Rift Gate** shows picture and number for the aliens, the towers and the ability; a tap spells them out.
- **Client tests** fail on any script error too.

### D-058 · 2026-12-22 · Chances are calm, and a wait offers the Rift

- **On the base** wrecks and loaded marches your scouts have seen get a thin blue line each, two at most: what it is, what it pays, how long it lasts. They're never red, never beside an alarm, and one tap waves one off for good. It stays in the list in Army, and nothing speaks of it again.
- **The list** says who holds it, who is on the way, which army goes, how long it's away and what going now would bring, counting the time left and what the army can carry.
- **A wreck you hold** can be attacked, and only then is it in the alarm.
- **The guild goal** splits what's done into your part and your guildmates'. Picking another names what is lost and takes a second tap.
- **The guide** points at the goal when there is none. When everything is at work it points at an open chance a free army can reach, otherwise at the Rift.
- **In the first 30 minutes** the Rift is offered as soon as nothing worth doing can start within 90 seconds, even with the army at home. It isn't when a swarm lands within 4 minutes: a level takes about that long.

### D-059 · 2026-12-23 · The war for the two thrones, and a limit on a night's losses

Provisional: the owner has seen none of these numbers. The rules are in `docs/milestones/EMPIRE.md`.

- **A throne takes three days at least.** Each has a war every week with three windows of 3 hours, and at most 40% of its wall can fall in each of the first two. The third has no limit: with one, a ruler who bought every step of wall could never lose, and the pace tool's player never did. The guild that broke most of the wall rules, whoever struck last. A guild rules at most one.
- **Harder to keep, never easier.** Each war survived takes 10% off the ruler's wall (down to half), makes the garrison dearer (up to double) and brings more of the other guilds.
- **Computer guilds** want the thrones with or without the player. In 2 worlds of 80 days without one, both thrones had fallen by day 33, a ruler survived about 38% of its wars, and all six guilds ruled at some time. With a player who plays 4 hours a day (2 worlds, 60 days, final rules), the guild won its first throne on day 30, lost it on day 44 and day 51, and won another in the last ten days; each world saw six changes of ruler in 60 days.
- **Late alloy and energy** go into rams, walls and garrisons. There are ten steps, not six, and rams for a throne's next war can be made ready any time from Nexus 8: a 12-hour player's stores were full on 36 of 60 evenings before, and on 6 and 9 of 60 in the final runs. Each step costs more than the last, so nobody can afford every war in full.
- **Everyone's part:** points come from fighting in rounds, hardly from strength.
- **A night's losses stop** at about 8 hours of production, loot and dead troops together (`fairness.away_loss_max_h`). This departs from the build prompt, where an army's carry is the last limit: without it, a 12-hour player lost up to 29.8 hours of production in one night. The owner should confirm it.

### D-060 · 2026-12-23 · The thrones on screen, and trying a later day

- **The Thrones screen** takes the whole screen, with the citadel over it: who rules, the war's clock, one next step with one button (or why there's none), your part, the wall, who broke how much, the gates, the voice, and the guild's choice. It opens from Guild, from a line on the base while a war is on, and from the citadels on the map.
- **Big moments:** war announced, throne taken and war over fill the screen and wait for an answer. A tap in the first 0.6 s doesn't count. While the player was away they are lines in the summary instead.
- **A war's line on the base** is the only thing shown beside an alarm. One tap waves it off until the war's next stage.
- **Try day 7 and day 21** (developer menu) load colonies that the pace tool's player built, in a save of their own. The settings button turns yellow and has the way back; closing the app also ends it. Run `tools/empire_trials.gd` again when the save's version or the numbers change: a client test fails when they no longer load.

### D-061 · 2026-12-23 · The Research Lab on screen

- **Its place** is the middle of the base, below the Relay Hall. The base is 180 units longer, and the third Extractor and Reactor stand in the side columns like the others. Its look is a stand-in, in the same slots as the others (`client/art/buildings/research_lab_<look>`).
- **Its sheet** takes the whole height: what's running, four branches, and three cards each with what it improves, now, next, time, cost and what it needs. When only a higher Lab opens more, its own upgrade comes first. A flask over the building says the Lab is idle and something can start.
- **Ambush odds** stand under the threat's buttons and on a loaded march's card, or it says their strength can't be seen.
- **Messages** never cover a sheet's title or close button: over a sheet that takes the whole height they stand on the resource bar.

### D-062 · 2026-12-23 · Veteran rank, paid with honors, and the Research Lab

- **Decision (owner, as passed on by the coordinating session):** veteran troops are in, as the balance work specified them (`docs/BALANCE.md`, 0d). Honors come only from beating worthy rivals, pay less as the day goes on, and can't be bought. The numbers are provisional.
- **Rank** adds 2% attack and health to the player's own troops, outside the soft-capped pool. This departs from the build prompt's "power compression": inside the pool, 12 hours a day could be worth at most about 5% over 4 hours.
- **The limit** is one number: `fairness.marathon_strength_bp`, 15000, so the top rank of 25 is +50%. The config check refuses ranks that add more.
- **What the rules add to the specification:** the player must have started the fight; the foe is at most 3 Nexus levels below; the army is at least a fifth of the supply limit, so tiny armies can't farm tiny camps; and a lost round of a siege costs nothing, because a siege is many rounds.
- **What the runs changed:** the specification paid 10 honors a win and counted on 8 worthy wins in a 4-hour day. The pace tool's player finds about 2 in 4 hours and 9 in 12. So a win pays 50, the day's third to fifth 25 and later ones 12, which keeps the approved pace of ranks. In the final 60-day runs a 1-hour player is rank 8 on day 60, a 4-hour one rank 12 to 15 and a 12-hour one rank 16 to 17: at most 10% more attack for 12 hours than for 4.
- **Rivals** have about rank 8 on day 60, 2 up or down by temperament. At a 4-hour player's own rank they broke in with 28% to 40% of their raids, against about 25% before, and a 1-hour player lost most of them.
- **Raids on the base** by computer rivals: once the base has fallen while the player is away, no rival comes again until they are back (`fairness.falls_away_most` 1), and nobody more than one Nexus level above the player comes at all (`fairness.raider_levels_above_most`; it was two). A rival above the player never joins another's raid. How often raids succeed was tuned again in D-064.
- **Scouting:** a scout also sees every colony, deposit, camp, gate and wreck within 25 tiles of its target, and a report stays fresh for an hour instead of half of one. Before, 61% to 69% of choices on day 60 were scouts; with a player who doesn't send two scouts to one area it is 16% to 47% over the last five days.
- **A rival's rank** is worked out when needed and isn't in the save.
- **The Research Lab** is the build prompt's: 12 nodes, 10 levels, one queue of its own. It gives idle stores a use and slows the Nexus, because both want the same alloy and energy. The first levels of a node are worth the most (2% down to 0.5%, still 10% at level 10), so early research is felt. Provisional: the build prompt doesn't say what a level is worth. Shorter times for the first levels would depart from the prompt and wait for the owner.
- **Rivals' levels** now rise at the pace of a 4-hour player with a Lab (`rivals.level_up_growth_bp` 13800, was 12500). Before, every rival was 1 to 3 levels ahead of the player by day 21, and hardly any base was worth attacking.
- **Odds above even now always mean a win.** The forecast used to show a likely win for an army that dies at the walls after breaking much of them; rivals planned their raids by the same number.

### D-063 · 2026-12-23 · A base three screens tall, on terraces

- **Why:** the owner found the inside of the base cheap and too small.
- **The ground** is ten raised terraces over the abyss, joined by bridges, a district each: the Nexus alone in the middle, far taller than all else and with a beam seen from everywhere; mines and reactors beside it; the yard with the army and the town below; the watch and the flight decks above; the Rift Gate at the far end; and the gate terrace, where attacks arrive. Walls follow the outer edges.
- **Room to grow:** six leveled lots stand free. They are only ground: nothing there looks like something to tap.
- **Looking around:** drag, pinch, and it opens on the Nexus. A drag or a pinch never taps, and a finger put down on a fast slide only stops it.
- **Out of sight isn't out of mind:** a mark at the screen's edge points to an attack or a finished job. Full stores and idle builders get none, so a mark always means something happened.
- **The look is still a stand-in.** The owner has since picked the terrace city (D-065); terraces, bridges and lots are data, so either fits, and every building has slots for a painted picture, its shadow, lights and moving parts ([ART.md](ART.md#the-base)).

### D-064 · 2026-12-24 · Sworn enemies, gate garrisons, and raids in the first weeks

Provisional numbers. The balance work found that raids on a 4-hour player hardly ever succeeded in the first three weeks, and then a third of them did.

- **Enemies are the player's choice.** A rival the player attacks is an enemy for 72 hours; one that attacked first isn't. After three attacks it's a sworn enemy: 12 more supply in a raid and one more for each further attack (up to 17, or 14 for one the player has outgrown), fewer misjudged raids, and stronger guildmates may join. The map and the attack preview say so beforehand. At 4 hours a day about three quarters of the raiding armies are sworn enemies' in days 4 to 21, at 1 hour just over a quarter. Nothing looks at hours played.
- **Tried and dropped:** letting an enemy come from two Nexus levels above. No such rival ever came for a 4-hour player, and those that came for a 1-hour player broke in half the time.
- **What decides a raid is who is at home.** With at least 80% of the army limit there, 2% of raiding armies broke in; with less, 48% (days 4 to 60, 12 worlds). After day 21 the throne wars empty the base. So nobody sets out for a base while at least half an army was sent to a throne's open window and stands there. One squad doesn't count, nor does an army still on its way. A base left for more than an hour faces 75% of an army.
- **The first weeks rise instead of peaking.** On days 4 to 7, 58% of raiding armies broke in at 4 hours and 48% at 1, for two reasons. The limit of one fall per absence began to count only an hour after the player left, so several raids at log-off took the same base: about 14 of 34 falls hit a base that was already empty. And the armies came at full size against Nexus 5 and 6. Now:
  - one fall ends the raids of an absence from its first minute, and nobody comes for 6 hours after any fall;
  - the second army of a pair turns back when the first broke in;
  - raiding armies start at 84% of their size and grow to all of it by day 11.
- **A garrison at a throne's gate** stays until an hour after that war's last window, for every guild. Elsewhere it's still 24 hours, with an event an hour before. Gates don't get stuck: the thrones changed ruler 5 to 7 times in 60 days in all twelve worlds.
- **Rivals' levels** rise a little slower late (13800), because they reached Nexus 11 and 12 before a 4-hour player.
- **Playing more makes a base safer, through the Nexus.** With 16 to 24 more supply for every sworn enemy, 24%, 29% and 26% broke in after day 21 at 1, 4 and 12 hours: hardly a difference. A 12-hour player attacks so often that every enemy reaches the top. One limit of 14 for all fixed the late weeks but left days 4 to 21 at 5% and 6% for 4 and 12 hours. So the limit is lower for a sworn enemy below the player's Nexus level: at 12 hours nearly all of them are, at 4 hours under a third of the raiders in days 4 to 21. Nothing looks at hours played. 19 instead of 17 was tried and gave 32% after day 21 at 4 hours.
- **Raiding armies that broke in, final rules, 60 days, 4 worlds each:**

  | Hours a day | Days 4 to 7 | Days 8 to 14 | Days 15 to 21 | Days 4 to 21 | Days 22 to 60 |
  | --- | --- | --- | --- | --- | --- |
  | 1 | 22% (5 of 23) | 15% (6 of 39) | 23% (11 of 47) | 20% (22 of 109) | 28% (52 of 183) |
  | 4 | 11% (4 of 38) | 23% (15 of 64) | 13% (9 of 70) | 16% (28 of 172) | 23% (74 of 319) |
  | 12 | 8% (4 of 48) | 9% (8 of 93) | 4% (3 of 85) | 7% (15 of 226) | 19% (77 of 405) |

- **Small samples mislead:** under the rules of an earlier try, worlds 1 and 2 gave 27% for days 22 to 60 at 4 hours, and worlds 3 and 4 gave 35%. Raid rates need at least four.

### D-065 · 2026-12-24 · The owner's picks: a terrace city, and bases as craters

- **Inside the base:** the terrace city ([base_terrace_city.jpg](art/concept/base_terrace_city.jpg)). This settles the look left open in D-063; the walled city is dropped.
- **On the map:** bases are craters sunk in the land ([map_base_crater.jpg](art/concept/map_base_crater.jpg)), for the player, rivals and guilds alike. The chasm is dropped.
- **Still open:** whether the strongest rivals may sit on a mountain instead. Nothing is painted for it until the owner says so.

## D-068: The painted base

- **One painted place:** the base's ground is modeled in 3D, painted over and shown as eight tiles, instead of repeating textures under each terrace. Walls, bridges and free lots are part of the painting. The cost: moving a lot means painting its frame again (2.5 credits).
- **The town's slots changed:** the Vehicle Factory, Relay Hall and Warehouse stand in the back row, the Barracks, Hospital and Research Lab in front, so that no spire covers a name. Only places on the screen changed, not rules or saves.
- **Short names on the ground:** "Extractor" and "Reactor", because three of each stand close together. Panels keep the full names.
- **Turrets show their kind:** Pulse Turret, Flak Battery, Railgun, Ion Disruptor, Plasma Torch and Sensor Beacon each have a picture. One of each stands in turn from the gate outward, so the first view shows every kind.
- **The Warehouse's columns** show the resource closest to its limit, not an average: what is full is what gets lost.
- **The drawn base stays** in the Developer menu, for comparing.

## D-069: Energy falls in the terrace city

The owner liked the glowing falls of [base_cascade.jpg](art/concept/base_cascade.jpg) and asked for them in the terrace city, with its layout unchanged.

- **Four, not many:** two on either side of the Nexus's long bridge, which the first view shows; the tallest below the Reactors; a small one between the town and the gate. They come out of outlets in the rock, light it, and end in mist. None is over a lot, a building or a name.
- **They show something true:** they are as bright as the Reactors' levels add up to, full at 30. Nobody has to read them; the Reactors' panels have the numbers. No rule changed.
- **Painted, then moved:** a shader runs the painted light downward instead of scrolling a texture. In low detail they stand still.
- **Cost:** 1 draw call, about 2 MB of video memory, 7.5 credits. A first pair by the bridge came out of barrels like drain pipes and was painted again.

## D-070: The Fallen Ship on the map

The owner said yes to the Fallen Ship ([map_base_fallen_ship.jpg](art/concept/map_base_fallen_ship.jpg)) as a rare late-game look for a base. The crater stays the normal one.

- **Only a look.** The rules say `look` on a base's site, `crater` or `fallen_ship`; if it's missing, it's a crater. The map gives it no advantage. How it's earned is the rules' matter and not shown yet.
- **Part of the land:** the ship lies broken in two in the crater it made, behind it a furrow with thrown-up banks and drag marks. Its light, shadow and paint are made like the crater's.
- **Two ways to lie,** one with the bow to the player, one across. The site's id picks, so a base always looks the same; near a canyon the one whose furrow stays on firm ground wins.
- **Whose it is:** the open reactor burns blue for you, orange for a rival, green for a guildmate. Sign, name, level, enemy marks and the coming-attack sign are as on a crater.
- **A landmark:** a quarter wider than a crater, and from orbit a small ship in its owner's sign, where other rivals are dots. So everyone sees who has one, which makes its owner a target. That fits a competitive game, but the owner may want to hear it.
- **Fights beside it:** troops on top of a hull looked wrong, so battles for it show on the open ground behind it.
- **The heavier ship is the one in the game** (D-121): a broad armored hull in two clear halves, gun decks, a command tower, the reactor as one big ring. It is 36% wider than a crater instead of 26%. The first one's files are in `tools/art/region/first_ship/`.
## D-071: The city twice as wide

The owner wanted more kinds of buildings and loved the plan for sixteen. (D-070 is on another branch.) The approved pictures are in [art/approved](art/approved/README.md) (D-110).

- **Six stand on lots the city already had** (Foundry, Deep Shelter, March Command, Command Academy, Salvage Yard, Veil Spire), **ten on seven new terraces**, three in the west and four in the east. Nothing that stood before has moved.
- **A terrace whose building isn't open lies dark:** its lamps are off and its lots sealed. It lights up when its first building stands. A tap on a sealed lot says "Opens later".
- **Players see a new building only when the rules offer it.** All sixteen have their pictures, places and names ready before that; a client test holds that none shows early. The Foundry and the Deep Shelter got a second, grander level 15, because the first hardly differed from level 1 at phone size.
- **Every building in two taps:** a button in the corner by the navigation opens a page with all of them. Each card says whether the building is idle, can go up a level, or how long its work takes. The number on the button counts idle ones only: some building can nearly always go up a level, and a number that never goes away says nothing.
- **The first look** at the base starts from far off, where both sides show, and glides in to the Nexus. Once for each player; a finger stops it; low detail skips it.
- **All ground stays loaded.** It fits, so nothing can be missing during a fast scroll.

## D-110: The approved look

- **Decision (2026-12-25):** the owner looked through 74 numbered pictures and approved the look. Numbers 1 to 53 are the reference for art: the 13 live buildings, the six and the ten new ones, the wide base, the crater bases and sites, the world, the units and the Chorus. The sheets and the list are in [art/approved](art/approved/README.md).
- **What follows from it:** an approved picture is not repainted or replaced without the owner's yes; a new version is shown next to it first. The first Fallen Ship stays as it is. The level-15 Foundry and Deep Shelter on the sheet are the second, grander paintings, and the War Room (wireframe globe) and Listening Post are their second paintings too: those are the approved ones. Faults, such as a white background, are still fixed.
- **Nothing is deleted:** also the owner's wish. New versions go beside the old ones.

## D-111: The base layout is final

- **Decision (2026-12-25):** the owner confirmed the full base with all 29 kinds of building, 33 buildings in all, each in its place: [base_full_layout.jpg](art/approved/base_full_layout.jpg). No building moves without the owner's yes.
- **What the picture is:** the ground, the 13 live kinds and the first six new ones are the game's own render. The later ten were laid on it from their approved paintings, on the lots `plan.gd` keeps for them (`LATER`), so their size and light may still shift a little when they are built in.

## D-120: Graphics go through Higgsfield and Hyper3D

- **Decision (2026-12-25):** the owner wants all graphics made with Higgsfield, and with Hyper3D for models, rigs and animation. Approved pictures stay as they are (D-110); this is for new work and for units that move.
- **The recipe**, proven on the Aegis Walker, with its commands in [tools/art/hyper3d](../tools/art/hyper3d/README.md): paint the unit from three sides in Higgsfield, make the model and its skeleton in Hyper3D, bind each metal part to one bone, and animate it in Godot.
- **Machines get their own skeleton.** Hyper3D's human skeleton and its ready-made walk bent the Walker's armor like cloth. A skeleton described part by part, with every point bound to one bone, keeps the metal stiff. The human skeleton and the ready-made animations are for people, such as Troopers.
- **The map keeps drawing pictures.** A model has about 37,000 triangles, and the heaviest map view has about 104,000 in all. So the walk is rendered from 16 sides into a sheet, which stays one draw call. A real model is for close views.
- **The command tool, not the Godot add-on.** Hyper3D's add-on for the Godot editor makes models with a person at the editor and a browser; it doesn't rig. The command tool does both.

## D-121: The heavier Fallen Ship and the walking Walker

- **Decision (2026-12-25):** the owner chose the heavier warship as the Fallen Ship on the map, and the new walking Aegis Walker in place of today's there. This changes what D-110 says about the first ship. Both were compared side by side: [ships](handoff/ships_side_by_side.png), [walkers](handoff/walker_side_by_side.png).
- **Both are live.** The heaviest view with three ships has 112,424 triangles (limit 115,000), after ships change to simpler models as far off as craters do. The walk has 32 pictures a step, because 8 looked jerky to the owner; the map's sheet grew from 1.5 to 7.5 MB of video memory. The first ship and the still walker keep their files; `walks` in `columns.gd` shows the still one.

## D-122: The scout is a four-legged runner

- **Decision (2026-12-26):** the owner saw S2 (drone) and S3 (runner) moving on the map and chose S3, "maybe increase his speed a little bit".
- **Look:** a scout on the map is the runner, at the size the owner saw, in 32 frames a stride from 16 sides. It stands in the right half of `vehicles_walk.webp`, so all armies stay one picture and one draw; that picture's video memory doubles, from 7.5 to 15 MB. It replaces the Hornet's picture for scouts only. The drone's files are kept.
- **Speed:** `march.scout_speed_bp` goes from 20000 to 25000: 2.5 times an army's basic speed instead of twice. A scout's shortest trip is 45 seconds (`march.scout_min_s`), an army's stays 60; without that, short trips would not have become faster. It holds for rivals' scouts too. The film also showed three times today's speed; that is not what was built.

## D-123: Four kinds of troops

- **Decision (2026-12-26):** the army is the Aegis Walker, the Bulwark Mech, the Hornet Gunship and the Breacher Titan. The owner chose the four, asked for strengths and weaknesses to fit them, for the Walker to "take the place of the trooper" and look more athletic, and for the glow to turn purple after the third evolution.
- **Who beats whom on the map** (`versus` in `empire.json`; the lane battles keep their own table in `raids.json`):

| Troop | Job | Strong against | Weak against |
| --- | --- | --- | --- |
| Aegis Walker | Front line: cheap, quick to build. From the Barracks, from the start | Hornets, cloaked Chorus | Bulwarks |
| Bulwark Mech | Heavy armor, carries the most. Vehicle Factory, Nexus 3 | Walkers, Chorus swarms | Hornets, Flak |
| Hornet Gunship | The fastest army, flies over walls. Airfield, Nexus 4 | Bulwarks, Breachers | Walkers, Flak |
| Breacher Titan | Breaks walls and towers, three times the damage; one an army. Vehicle Factory level 5 | Walls and towers | All troops |

- **Measured in the model:** at equal supply each winner destroys 80 to 87% more of the other's worth than it loses. No army beats every other. At open ground the best mix is about 45% Walkers, 31% Bulwarks, 24% Hornets at level 5. An army with a Breacher takes every rival base tried; without one 40% at level 5 and none at level 9.
- **Measured in the real game**, a sensible player over a week, two seeds, 4 hours a day: Nexus 6 on day 5 or 6 as before, 93 upgrades instead of 95. Such a player loses fewer fights than before (22 against 49 in seed 1), so the fights may have become easier to judge. Not settled; look at it with the balance work that is open.
- **The Walker's numbers:** 3 supply instead of 5, 36 alloy and 16 energy, 12 seconds, 180 hit points, 14 attack, an army's basic speed. A new colony starts with 11 of them instead of 16 Troopers. Light weapons research is theirs, tech weapons the Hornet's. Harrier leads Walkers.
- **Screens that read the lane battles' supply and strengths now read the map's:** the army picker, its "Beats / Loses to" line, the shelter, the map's columns and the next-step advice. "Fill" also stops at the room a guildmate has left; before, it could put together an army that couldn't be sent.
- **Troopers and Ghosts are retired, not deleted** (`retired` in `empire.json`). Nobody trains them. Those in an old save keep fighting until they fall; rivals trade theirs in. The Chorus aliens that fight like them stay, and so do the Rift's own raids. All their files are kept.
- **Turned down:** Troopers, Ghosts, and the Walker as a soldier with arms, rifle and shield (S1 to S6).
- **Evolutions:** the looks are A1 to A6 (walker_v3), K1 to K6 (bulwark_v3), H1 to H6 (hornet_v3) and B1 to B6 (breacher_v2) in `docs/art/concept/evolutions/`. After the first round the owner found A2 and A3, K3 and K4, H2 and H3 too alike; one picture of each pair (A3, K4, H3) was redrawn. **The owner confirmed all 24 looks on 2026-12-26.** What brings an evolution, and what it adds, is not decided. The game still shows the first pictures.

## D-124: Fourteen heroes, looks approved

Date: 2026-12-26 · Status: looks decided by the owner; how heroes are won and grow is open

- **The owner approved the looks of all 14 heroes** ("all champions you made look phemominal"): Bastion, Tempest, Harrier, Millstone, Hark, Tally, Keystone, Suture, Undertow, Cairn, Latch, Knell, Quorum, Loom. They are on `docs/art/concept/heroes/heroes_approved.jpg`; who they are and what they do is in [HEROES.md](HEROES.md). Nothing about these looks changes without the owner's yes. The pictures may go into the game.
- **Harrier is the alien, 3B** ("I like the alien for the harrier"). Turned down: the first Harrier, a runner with steel legs. Not chosen: the machine 3A and the human 3C. All files are kept.
- **Still open:** how heroes are won and grow ([HERO_ENHANCEMENT.md](HERO_ENHANCEMENT.md), a proposal). Until the owner decides, the eleven new ones stay locked in every colony, and Bastion, Tempest and Harrier stay as they are. Their skills' numbers are first guesses. Whether some of them came through the Rift, and whether Hark's people lived here first, is for the owner to say; the game's texts leave it out.
- **In the rules:** all fourteen are in `config/balance/empire.json`, each with one skill on the map and one ability in the Rift. A new colony and every older save own Bastion, Tempest and Harrier; the other eleven can't lead, learn or help until something unlocks them, and nothing in the game does yet. The abilities use the three effects the battle has (a strike, a hold, faster towers) with their own names and numbers, so the battle's rules did not change.
- **One departure from the build prompt:** a hero's bonus on speed, on gathering and on loot goes up to 16%, over the prompt's 14%. None of the three makes an army stronger in a fight. Everything else stays at 8%.
- **Keystone and Loom both work while they lead no march.** The one post at home that they would have to share is a question to the owner and not built.
- **On the screens:** a screen with all heroes, opened from the army's screen and from the Rift Gate, shows portrait, role, level, skill and ability, and the locked ones under a lock. The Rift Gate and the march card show portraits, and the march card opens a sheet to pick from in place of going through them tap by tap. All portraits are one sheet of 1280 × 768. The word "hero" stands in one place in the text file, so it can become "champion" at once.

## Open questions for the owner

| # | Question | Current default | Needed by |
| --- | --- | --- | --- |
| Q1 | How many lives does a leaking Hive Carrier cost? The prompt only gives the Brute's (3). | 1; D-047 found that too low and suggests 10 | M2 |
| Q2 | How many lives does a PvE stage start with? | 20 (D-033) | M1 playtest |
| Q3 | Should real waves use spawn jitter (seeded, 0 to a few hundred ms per spawn)? | Off (D-033) | M1 playtest |
| Q4 | Field tower range: +5% of base per level, or compounding? Sell refund: 70% of everything spent, or of the build cost? | Base, everything spent (D-033) | M1 playtest |
| Q5 | How long does the Ion Disruptor's slow last, and does the Sensor Beacon mark while in range or per hit? | 2 s, a knob in `towers.json`; it marks while in range (D-041) | M2 playtest |
| Q6 | The game's package name (needs the title). | Test app uses `com.alienempiretd.pluginlab` | First Play upload of the game |
| Q8 | CI's Gradle cache: keep the MIT-licensed basic cache, or accept Gradle's terms for the enhanced one (D-023)? | Basic | Any time |
| Q9 | This project's own code and assets have no license: the repository is public, but all rights are reserved. Keep that, or choose a license, such as one for the code only? | All rights reserved | Before anyone outside contributes, and before release (M9) |
| Q10 | Raid numbers the build prompt doesn't give: unit damage, fire rate and range, tower, wall and Core HP. Are D-045's a fair start? | D-045's, in `raids.json` | M2 playtest |
| Q11 | What is "base damage" for a Partial (40%) or Major (70%) breach: the Core's HP, or the HP of the Core, towers and walls together? | Not worked out: the prototype only knows whether the Core fell | M5 |
| Q12 | Should an army without a Breacher be able to win? Today it almost never does. | Breacher close to required (D-045) | M2 playtest |
| Q13 | Does a wall hold each unit for a time (4 s, once), or should units have to break it? | Holds, so no layout can seal a lane (D-045) | M3 layout editor |
| Q14 | May the losses of one absence stop at about 8 hours of production? The build prompt has an army's carry as the last limit. | Yes (D-059) | Before the first playtest of raids |
