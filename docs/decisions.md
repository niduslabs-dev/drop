# Drop: decisions and research

Why Drop works the way it does, and what the research before v1 found.

- Code map and rules: `AGENTS.md`.
- Design: [Drop boards](https://artifacts.niduslabs.dev/drop/boards).
- Research (gitignored `.claude/research/`): `dmg-parsing.md` (format, licences, CIS), `existing-apps.md` (EasyDMG and others), plus the files named below.
- Decided 2026-11-16 unless a date says otherwise.

## Name, licence, distribution

**Named Drop**

- Shown as "Drop: DMG Installer" on niduslabs.dev and GitHub.
- "by Nidus Labs" is a byline only.
- Backup name: Fledge.
- No live US mark covers "Drop" for this kind of software (DropDMG's only US filing was abandoned in 2005).
- EU, UK and India searched too: no conflict.
- Name check: `.claude/research/name-check.md`.

**Never "Drop DMG"**

- No AirDrop-like copy or visuals. No box icon.
- "Drop" can't be owned.

**Never register DROP in the EU**

- Dropbox opposes plain "drop" software marks there.

**Skip the remaining captcha-only name lookups**

- Judged not needed.

**GPL-3.0**

- Public repo `niduslabs-dev/drop`.

**No code contributions yet**

- Taking them would need a contributor agreement to keep the option of selling or relicensing.

**Not an App Store app**

- Shipped only from niduslabs.dev and GitHub Releases.
- Developer ID signed and notarized, not sandboxed.
- It writes to `/Applications` and reads Downloads.
- The App Store name and search concerns from the name check don't apply.

## Reading disk images

**Reads DMGs directly**

- With our own Swift reader: UDIF container, partition map, HFS+ and APFS (both built together for v1).

**Every compression Apple's tools make**

- Raw, zero, zlib, bzip2, lzma, lzfse, ADC.
- Raw images without a UDIF wrapper too.

**Fallback is a hidden mount, not a hand-off to Finder**

- Still one click.

**Our own code**

- CIS (MIT) and `dpp` (MIT) as references only.
- The C libraries that do this are GPL or LGPL.

Hidden mount details:
- Covers what the reader can't: an unknown future compression, encrypted images (after asking for the password), sparse or pre-10.2 images, decmpfs files, encrypted APFS.
- Nothing shows in Finder or the sidebar. Uses `diskutil image attach` (`hdiutil attach` is deprecated).
- Copied through the same extractor (quarantine, marker, ticket), then unmounted.

## How it behaves

**Sets it apart from EasyDMG**

- Notices new DMGs in Downloads and asks first.
- Shows who signed the app before install.
- Keeps quarantine.

**No Dock or menu bar icon**

- Replaced the temporary menu bar icon.

**A Dock icon only while a window is open**

- While onboarding, Settings or the centred install window is open, Drop has a Dock icon and is in Command-Tab (regular policy).
- Back to none when the last one closes.
- The top-right popup never changes it.
- With no menu bar icon, a window that slips behind others would otherwise be unreachable.

**Runs in the background as a login item**

- `SMAppService.mainApp`, "Open Drop at login" on by default, listed in System Settings › Login Items. `LSUIElement`.
- Opening Drop while it runs shows Settings.
- It must be running to watch Downloads.
- Beat a launchd agent with `WatchPaths`: zero idle memory, but it fires on every change in Downloads, adds 0.1 to 0.3 s before the popup, and needs re-registering when the folder changes.
- Revisit if measured idle memory is high (see [Numbers](#numbers)).

**No recent-installs list** (2026-11-17)

- Settings has Watching, Installing, General, Experimental and Drop only.
- The handled-DMG list stays. It stops repeat prompts.

**No "Update on Quit"** (2026-11-17)

- Updating a running app is one step: Quit and Update.
- No deferred swap, no replacing an app while it runs.

**The popup disappears in place** (2026-12-04)

- It slides in from the right, but every close (Done, Esc, Not now, the auto-close, the close before an app opens) fades it where it is, shrinking to 0.97 and blurring a little.
- 180 ms, ease-out, quicker than the entrance. Takes no clicks while it fades, and the next popup waits for the end.
- Reduce Motion: a plain fade.
- The update popup closes the same way. Values: `Theme.Motion.popupExit*`.

Windows and keyboard:
- A new download: a non-activating popup at the top right of the screen with the active menu bar, sliding in from the right edge, "Drop" in its top line.
- A double-clicked or Open With image: a normal centred window that takes focus.
- Settings opens when Drop is opened again. Pausing is the Ask switch. Quit Drop is at the bottom of Settings.
- Onboarding floats above other windows (macOS prompts still above it) and shows in Command-Tab while open.
- Every control in onboarding, the popup and the centred window is reachable with Tab (moss focus ring, even with macOS Keyboard navigation off). Space presses the focused control, Return the primary.

## Look

**The Nidus component kit**

- Moss accent, paper secondary, capsule buttons, radius-8 selects and fields.
- Switches only, never checkboxes.
- Manrope only for onboarding headings and the byline. System font everywhere else.

**Dark mode is ink glass**

- Behind-window blur with an ink tint (#1C1B22 at 86%).
- Solid ink when Reduce Transparency is on.

**App icon: The Slot**

- An app tile carrying the Nidus mark drops into a glowing moss slot.
- On Apple's 1024 grid. Every size, 16 px included, is the full icon scaled down: no separate small drawings.
- Generated by the assets repo into `assets/apps/drop/`.

**Motion borrowed from Purge** (MIT)

- Techniques and values re-implemented, not its identity.
- Popup blur-slide in, status blur-swap, drawn Installed check with a minimum hold, staging steps 550 ms apart, rolling numbers, button motion rules, capsule actions, Reduce Motion fallbacks.
- Notes: `.claude/research/purge-design.md`.

## Quarantine and signatures

**Do what macOS does**

- Every installed app keeps quarantine, as after a Finder drag.
- Gatekeeper runs its usual first-open check.

**Opt-in "Skip the 'downloaded from the Internet' prompt"**

- Off by default.
- Only for notarized apps that pass Drop's check, never for Install Anyway.

**Skip writes quarantine pre-approved**

- Pre-approved is the bit clicking Open sets. Skip never deletes the attribute.
- macOS still checks signature and notarization at first launch (see below).

**Add the do-not-translocate flag a Finder move sets**

- Without it, copies run translocated on every launch.

**Copy the DMG's stapled ticket into an app that has none**

- The app can open offline.

**Drop's own signature check stays**

- Extra, not a replacement. A broken signature is a hard stop.
- Shows the signer before install.
- Compares the developer with the installed copy on updates.
- Refuses damaged apps before the old copy is touched.
- Gates the skip-prompt setting.
- Verifies the ticket before stapling.
- Runs during staging, so costs no wait.

Pre-approved quarantine, tested 2026-11-16 (`.claude/research/preapproved-spike.md`):
- Value: the DMG's quarantine value plus `0x0040 | 0x0100`, written with raw `setxattr` (no supported API).
- macOS 27 still checks signature and notarization at first launch (ticket fetched online when not stapled), runs in place, and skips XProtect's up-front scan exactly as after a real Open (notarized apps skip it either way).
- Set `0x0040` only after `SecAssessmentCreate` (execute) says Notarized Developer ID. Otherwise `0x0100` only.
- Retest each major macOS.

## Speed and impact

**Ready before you click** (revised 2026-11-26)

- When a DMG finishes downloading, Drop reads it and stages the app while the popup shows.
- At full speed: user-initiated QoS, the fast decode policy, no 200 MB/s write pacing.
- The full check usually ends before the user reaches Install.

**Low Power Mode, or a thermal state of serious or worse**

- Show the summary (`waitingToPrepare`), stage only on Install.
- Pause and resume as conditions change.
- Never slow down what the user is doing.

**Install clicked**

- User-initiated QoS and all cores for whatever is left.
- Fast on Install.

**Idle: no polling**

- FSEvents only.
- Ignore partial downloads (`.crdownload`, `.part`, `.download`), react to the finished `.dmg`.

**Install is a rename into place**

- Staging lives on the destination's volume.
- The final move is a rename, never a copy.

**Smaller rules**

- Not now deletes the staged copy.
- Install to and the Trash switch live in Settings only (2026-11-26).

**Memory target**

- Under about 170 MB during a big install, back to idle after (was about 100 MB).
- Going lower slows installs.
- Measured 131 to 136 MB for GIMP, 166 MB for Docker then GIMP.

**Disk impact target**

- Under 3% against realistic foreground disk use (a build, copying a photo folder), on a rested SSD.
- A check, not a gate.
- The saturating uncached-read benchmark drifted from 10.5% to 26 to 30% on unchanged code as the SSD tired, so it's a stress test only.

**No adaptive backoff**

- Not worth the complexity.
- Pacing and background QoS were the whole mechanism.

Signer shown early:
- Right after the app is named, `SignerPeek` reads the signer from the image without staging (`Info.plist`, the main executable's headers and signature as a sparse file, the stapled ticket). "Signed by …" shows about 150 ms in.
- "Notarized by Apple" comes only from a stapled ticket (app or DMG) or Apple's ticket service by cdhash.
- No network, or no answer in 3 s: the row says "Couldn't reach Apple. macOS checks on first open." A "notarized" answer up to 15 s still swaps in.
- The full every-file check still gates the install, and wins when it disagrees.

Background staging, superseded for the popup on 2026-11-26 (kept because `drop-impact` still measures it):
- Background QoS with 2 or 3 decode threads, throttled disk I/O (`setiopolicy_np` IOPOL_THROTTLE), bounded memory.
- Round 2 tuning (`.claude/research/impact-bench.md`): utility decode (3 decoders), writes paced at 200 MB/s until Install, 8 MiB read-ahead, 32 MiB cache.

## Zips and Safari downloads

Decided 2026-12-14. Board: [zip and app](https://artifacts.niduslabs.dev/drop/boards/zip-and-app).

**What counts**

- A new `.zip` with an app or package at the top, or inside the one folder that wraps everything.
- Safari's unzipped download: a new, quarantined `.app`, or a folder holding exactly one.
- A watched zip with neither shows nothing.

**One app installs, the rest don't**

- Two apps, an app beside a package, or a password: "Can't install", with Show in Finder.
- A package alone goes to Installer and stays unpacked until Installer quits.

**Unzipping**

- Into staging with `ditto -x -k`, or with Drop's own unpacker first when "Faster zip installs" is on. Both keep the signatures held in extended attributes.
- The zip is untrusted. Names, links and layout are checked before, and what landed is compared after.
- The one link allowed to point outside is an `Applications` shortcut beside the app. It is deleted.

**`sandbox-exec` confines the unpacking**

- It can write only inside staging, whatever the checks miss.
- Fails closed: if `sandbox-exec` is missing or errors, the install fails. Nothing is unpacked without it.
- Drop's unpacker runs under the same profile as `ditto`.
- Risk: Apple marks it deprecated. If it goes, zip installs stop; disk images and Safari downloads carry on.
- Then: run `zip-unpack` sandboxed another way.

**Quitting stops the unpack** (2026-12-14)

- The tool is its own process, so it used to run to the end after Drop had gone.
- A quit kills it and removes its staging area. A crash or force quit leaves a `sh` watcher to kill it; the next launch clears staging.

**Our own unpacker, with `ditto` behind it** (2026-12-14)

- `ditto` is one thread. `zip-unpack` uses six: about 4 times faster to unpack VS Code.
- A helper in the app, not code in it, so the sandbox holds it. System zlib and `copyfile` only.
- The bar is the same result as `ditto`: names, bytes, modes, links, attributes and times of files and folders. Checked against `ditto`, not against the zip format.
- `ditto`'s ways that are copied: times come from the local header; a folder written to after the zip moved past it keeps the time of unpacking.
- A case it can't match is refused before anything is written: other compression, encryption, access control lists, odd metadata or listing order, headers that disagree.
- Any other failure empties the folder and runs `ditto`. A damaged zip ends as it did before.
- Cancel, a full disk and the time limit don't retry.
- Off by default, behind Settings' Experimental switch "Faster zip installs" (Jatin, 2026-12-14). Off is `ditto` alone, as in 1.0.12.
- A future macOS can change `ditto`; the unpacker won't follow by itself.

**Zips `ditto` reads** (2026-12-14)

- A zip64 record is read even when no field needed it, as `zip` writes for piped input and items over 4 GB. A field that fits must agree with it.
- A file type in the mode counts whatever system the zip names, so a link is checked as a link.

**Safari's app is cloned** (2026-12-14)

- Staging is an APFS clone, so no file data is read or written. 40 to 50% less staging time.
- Then each item gets what a written copy would have: quarantine, no setuid or sticky bits, no file flags.
- Everything after works on the clone, so a download that changes meanwhile can't reach it.
- Another volume or not APFS: written file by file, as before.
- Apple advises against `clonefile` on folders. Its suggested `copyfile` clone took 0.75 s for VS Code, against 0.42 s writing and 0.07 s for `clonefile`.
- Hard links become separate files, which changes nothing the signature covers.

**Staging** (2026-12-14)

- In `~/Library/Caches/<bundle ID>/Staging`, so a launch can clear what a crash left.
- The temporary folder used before can't be listed on a real Mac, so leftovers stayed until macOS cleared them.
- Other volumes keep their own temporary folder, as before.

**Opened zip with no app**

- "No app in this zip" with Show in Finder. A watched one stays silent.

**The download after install**

- The switch now reads "Move the download to the Trash".
- A Safari folder goes whole only when it holds just the app, else only the app.

**Not the default for zips**

- Drop is in Open With for `.zip`. Archive Utility stays the zip app.

**Popup height**

- As today's cards: it follows the text, so a one-line "Can't install" is 227 pt.

## v1 scope

- Popup (found, installing, done).
- Update and replace: old copy to the Trash, quit the running app first.
- Not-notarized warning. Hidden-mount fallback.
- "Can't install this one" only for `.pkg` (to Installer) and images that won't open at all ("Open disk image").
- Licence agreements shown by Drop (text or RTF, language picker) before Install, on both the direct and hidden-mount paths. Never accepted silently.
- Downloads watcher (configurable folder), trash the DMG after, open after install, Settings.
- **Open With › Drop** (Alternate handler for disk images), plus the Settings switch "Open disk images with Drop": makes Drop the default for `.dmg`, hands it back to DiskImageMounter when off.
- Drop never asks on its own. Onboarding (Welcome, Downloads, Open disk images with Drop?, Start at login?, Done) explains each permission and requests it only when the user agrees. Not now skips; Settings can do it later.
- Drop's "Open disk image" always opens with DiskImageMounter explicitly, so there is no loop.
- An explicit open shows the panel even for a DMG dismissed before.
- **Later (v2):** privileged installs for root-owned apps, more than one app in an image.

## What the spike found

From `.claude/research/gatekeeper-spike.md`, `dmg-survey.md`, `benchmarks.md` and `write-bench.md` (2026-11-16).

**Quarantine**

- Write the DMG's quarantine value on every item with `0x0100` added: do not translocate, what a Finder move sets (inferred from behaviour, not documented).
- The first-open prompt still shows.
- Retest each major macOS.

**Ticket only on the DMG**

- Online, macOS fetches it and the app opens with the normal prompt.
- Offline: copy the DMG's stapled ticket into the staged app's `Contents/CodeResources` after checking it lists the app's cdhash (`stapler validate` then passes).
- Offline launch not tested; Jatin decided it isn't needed.

**Formats (34 DMGs)**

- All UDIF. HFS+ 31, APFS 3.
- zlib, bzip2, lzma, lzfse seen, no ADC.
- GPT and APM.
- No decmpfs, hard links or resource forks.
- One licence agreement (Zed).
- So: build HFS+ and APFS together.
- Corpus: `.claude/samples/`. `.claude/research/scripts/survey.py` is a working Python reader to port.

**What the extractor keeps**

- Bytes, symlinks, permission bits and `com.apple.cs.*`, written into a fresh staging folder without following symlinks.
- Checked with `SecStaticCodeCheckValidity` and `SecAssessmentCreate`, then moved into place in one step.
- Bar: `codesign --verify --deep --strict` matches a Finder drag for every sample.

Write path (`write-bench.md`):
- POSIX `openat(O_CREAT|O_EXCL, final mode)` relative to an open staging dir fd, `write` in large blocks, `fsetxattr` for quarantine, `close`.
- 4 writer threads (8 and 11 were slower).
- No per-file `fsync`, never `F_FULLFSYNC` (GIMP 32 s). No `F_NOCACHE` or preallocation.
- Staging in `….noindex/<uuid>/` on the destination volume, then `rename()` (under 1 ms).
- Cancel renames the staging folder aside and deletes it in the background (GIMP's delete takes 1.2 s).

Speed rules for the build:
- Decode chunks in parallel. Stream each file to disk as its chunks finish. Use the write path above. Run the signature check alongside.
- Timing tests are opt-in (`DROP_TIMING=1`) and need the sample apps, so CI doesn't run them.
- Proof it stays out of the way: stage Docker and GIMP in the background while a busy foreground workload runs; the foreground slows by under 3%.

## Numbers

M3 Pro unless noted.

| Measure | Result |
|---|---|
| Parsing | 0.01 to 0.07 s |
| Decode speed per core | lzma ~125 MB/s, bzip2 ~62, zlib ~900, lzfse ~1,900 |
| Parallel decode | Chunks are independent: 11 threads decode 7 to 8.5x faster |
| Signature check | 0.25 to 2.3 s either way |
| Write speed | GIMP 0.61 s vs 2.94 s in Python |
| Estimated install work (during the popup) | GIMP ~0.7 s, Firefox ~0.7 s, Docker ~2.5 s, plus signature check |
| Round 2 background staging (2026-11-16) | CPU impact 2.6%, Docker ready in 14.7 s |
| Round 3 disk impact, rested SSD | Clean build: no slowdown, 3 GB copy 2.9%, 12k small files 6.7% |
| Idle footprint (2026-11-17, one hour, release build) | 17 MB average, 20.8 MB peak, 0.00% CPU |

- **Write speed:** with many small files (GIMP, 12k files), writing is the bottleneck.
- **Round 2:** Install mid-way to installed takes 1.8 s for GIMP. Accepted: under 1.5 s would mean verifying while copying.
- **Round 3:** the 12k small files are a cold read. It costs about 0.1 s, only in the ~15 s after a big download. Accepted.
- **Idle footprint:** the always-running login item stays.

Mount path vs Drop's estimate, fresh download (the first attach verifies the checksum and ditto decodes on one core):

| App | Mount path | Drop (estimate) |
|---|---|---|
| Rectangle | 0.36 s | 0.06 s |
| Firefox | 12.8 s | 0.9 s |
| VLC | 19.1 s | 0.8 s |
| Docker | 38.3 s | 3.2 s |
