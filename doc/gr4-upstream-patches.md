# GR4 local patches awaiting upstream (updated 2026-12-31)

The GNU Radio 4 packages follow GR4 **main**, not the 4.0.0-RC3 release they
started from. RC3 (2026-09-22) is still the latest release, but main has moved
past it by hundreds of commits per component and the superbuild's own
manifest on main no longer pins anything (`REF main` everywhere).

## Toolchain

GR4 main is C++23 (`CMAKE_CXX_STANDARD 23`, required) and links
`libstdc++exp`. The packages depend on `BR2_TOOLCHAIN_GCC_AT_LEAST_14`, which
matches what upstream builds main with: the superbuild CI below runs
"Ubuntu 24.04 | GCC 14". On the target, only GCC 15 has been tried: every
tezuka defconfig uses the Bootlin `armv7-eabihf--glibc--bleeding-edge-2025.08-1`
toolchain, GCC 15.1.0, which built the SD tree that runs on the FISHBall 7020.
This Buildroot (2026.05.2) also offers Bootlin stable (GCC 14) and internal
GCC 13.4, 14.4 and 15.3; none of these has built GR4 main for armv7 here.

## Built once in CI

Every SD board (those with maiasdr-fw, hence the tezuka common tools) gets
GR4, but the CI compiles it once: the `gr4` job builds
`gnuradio4-control-plane` and `gnuradio4-studio-web` with `GR4_DEFCONFIG`
(e310) and hands `gr4/` and `gr4-web/` to the board jobs, which set
`BR2_PACKAGE_GNURADIO4_PREBUILT` and get them copied into BINARIES_DIR by
`gnuradio4-runtime` instead of compiling them. The rootfs part (nginx, its
configuration, S67gr4studio, brotli, zlib, OpenSSL) is `gnuradio4-runtime`'s
in both modes, so the rootfs does not change. `./build.sh` still compiles
GR4: the option is off by default.

This is valid because `gr4/` depends only on what
`board/tezuka/common/gr4-fingerprint.sh` prints: architecture, toolchain,
target and hardening flags, and the libraries it loads from the rootfs. On
2026-12-31 that output was the same for all 14 SD defconfigs; each board job
compares it with the `gr4` job's and fails on a difference. The `gr4` job's
result is cached on the GR4 package files, the Buildroot version and patches
and that fingerprint, so it only recompiles when one of them changes.

## The pins: one tested set

The components are not pinned at four unrelated HEADs. They are the commits
the gnuradio4 superbuild's integration CI built and passed together: run
52675294932 on superbuild `0b625e2`, started 2026-12-30 04:00 UTC, jobs
"Ubuntu 24.04 | GCC 14 | complete stack" on x86_64 and aarch64 both green
(the run is marked failed only because "Publish Studio web image" failed).
That run checks out `REF main` of each repository, so its set is the last
commit of each main before it started:

| Package | Repository | Commit |
|---------|------------|--------|
| `gnuradio4-core` | `gnuradio/gnuradio4-core` | `e36cabd` |
| `gnuradio4-blocks` | `gnuradio/gnuradio4-blocks` | `0dce490` |
| `gnuradio4-control-plane` | `gnuradio/gnuradio4-control-plane` | `2434635` |
| `gnuradio4-studio-blocks`, `gnuradio4-studio-web` | `gnuradio/gnuradio4-studio` | `58d52bd` |

That CI covers neither armv7 nor Buildroot, so the armv7 fix below is ours.
To move the pins, repeat the exercise on a newer green run rather than taking
the HEADs.

## What changed with the move to main

- `gnuradio4-library` is archived upstream and merged into
  `gnuradio4-blocks` (its `library/` directory, which still installs the
  `gnuradio4Library` CMake package). The package is gone.
- Every dependency is now a CMake package found with
  `find_package(... CONFIG)`, as `gnuradio4/gnuradio4-deps` installs them:
  - `magic-enum` (v0.9.3, the commit gnuradio4-deps builds) is new;
  - `vir-simd` is a cmake-package, so its own install writes
    `vir-simd-config.cmake`; it carries upstream's `<bit>` include fix, the
    one non-MSVC patch of gnuradio4-deps' vir-simd series;
  - `cpp-httplib-cmake` writes an `httplibConfig.cmake` for Buildroot's
    meson-built cpp-httplib, which installs only a `.pc` file;
  - `boost-ext-ut` is gone: Boost.UT is needed only for tests and examples.
- Upstream fixes that replace our own workarounds:
  - `GR_CACHE_LINE_SIZE` is a compile definition on core's `gnuradio-meta`
    interface and in `gnuradio4.pc`, so it is set on core only, no longer
    repeated in every package's `CMAKE_CXX_FLAGS`;
  - `_GLIBCXX_USE_TBB_PAR_BACKEND=0` is defined by core's `gnuradio-options`
    whenever TBB is off, so studio-blocks no longer passes it;
  - Studio's plugin installs itself into `lib/gnuradio-4/plugins`, so the
    relocation hook in `gnuradio4-studio-blocks.mk` is gone;
  - the per-request thread-stack leak (our control-plane 0003) is fixed
    upstream by `ccdae7d` ("join each connection thread when its connection
    ends") and `4714e53` ("handle concurrent proxy bursts and cover worker
    reclamation"); 0003 is dropped.
- Behaviour to know about on the board:
  - a setting takes a value only when its type holds it exactly (core
    `SettingValue.hpp`, `exactCast`). An untagged `0.5093` reads as a double
    that no float equals, so `examples/fm-radio.yaml` now tags the float
    gains with `!!float32`, as upstream's own example graphs tag every value;
  - since control-plane `b569d01` settings take lists, which is what
    `fm-tune.sh` works around for SoapySource's `vector<double>` frequency.
    The script still works; a live retune through the API would replace it.
  - `gr4cp_server` listens on 127.0.0.1 unless `GR4CP_HOST` says otherwise
    (`9c2302b`). nginx proxies to 127.0.0.1, so nothing changes.

## The patches

| Patch | Upstream repo | Base commit |
|-------|---------------|-------------|
| `package/gnuradio4-core/0001-thread_affinity-fix-std-min-type-mismatch-on-32-bit.patch` | `gnuradio/gnuradio4-core` | `e36cabd` |
| `package/gnuradio4-control-plane/0001-api-expose-a-session-s-source-graph-over-HTTP.patch` | `gnuradio/gnuradio4-control-plane` | `2434635` |
| `package/gnuradio4-control-plane/0002-api-return-the-stream-plan-from-start-and-restart.patch` | `gnuradio/gnuradio4-control-plane` | `2434635` |
| `package/gnuradio4-studio-web/0001-studio-import-a-running-session-s-graph.patch` | `gnuradio/gnuradio4-studio` | `58d52bd` |
| `package/vir-simd/0001-Include-bit-for-bit_cast.patch` | `mattkretz/vir-simd` | `v0.4.4` (upstream's own fix) |

None of the four GR4 changes has an equivalent on main: `std::min(15LU, ...)`
is still in `thread_affinity.hpp`, no route returns a session's graph, start
and restart still answer without `streams` while Studio still stores that
answer, and Studio has no import of a session's graph nor a message for a
cancelled save before Run.

`gnuradio4-studio-web` and `gnuradio4-studio-blocks` share one tarball but get
separate build directories, so the Studio patch sits only in the web package
dir. The blocks package builds C++ sinks and does not want the TypeScript.

### core 0001 - `std::min` type mismatch on 32-bit

`setProcessName()` calls `std::min(15LU, processName.size())`; on armv7
`size_type` is `unsigned int`, so deduction fails and core does not compile.

### control-plane 0001 - `GET /sessions/<id>/graph`

Sessions already stored their source flowgraph in `grc_content`; nothing
served it, so the field was write-only. A client that did not author the
session had no way to see what it is running — which is the normal case on
these boards, where `S67gr4studio` autostarts `/boot/gr4/autostart.yaml`
through `gr4cp-cli`. This is what lets Studio import a running session.

Independent of 0002. No test accompanies it.

### control-plane 0002 - start and restart return the stream plan

`POST /sessions/<id>/start` and `.../restart` answered with a session record
that omitted `streams`, while `GET /sessions` and `GET /sessions/<id>`
included it. A client cannot distinguish "exports no managed streams" from
"this response does not say". Studio read the absence as the former, fell back
to the block catalogue default `ws://127.0.0.1:18084/audio`, which nothing
serves, and retried that dead address forever without self-healing.

On the board this was an FM receiver with a live spectrum and permanent
silence after any stop/start. Linking a tab to a session worked only because
that record came from the list endpoint. Main's `GET /sessions/<id>` already
went through `active_stream_plan`; start and restart still do not.

Rebased onto `2434635`: the source hunk applied as is, the test was re-placed
after `CompatibilityStudioSinkHttpRouteReachesRealRuntimeStream`, as before.

### Studio 0001 - import a running session's graph

Client half of the `/graph` endpoint. Adds "Open the flowgraph this session is
running, in a new tab" to the sessions drawer. Two properties it must keep,
both of which fail silently when they drift:

- Imported documents keep the YAML's block instance names (`rx`, `rot`,
  `chan`, `demod`, `audiodec`, `deemph`, `speaker`, `spectrum`) as editor node
  ids. The control plane keys stream descriptors by `block_instance_name` and
  the binding resolver joins on the node instance id, so a generated id
  resolves the audio panel to the catalogue default instead of the session
  route — a panel that looks live and points at nothing.
- Running an untitled imported tab opens the Save As picker, so a dismissed
  picker silently aborted the run. The run path now reports a cancelled save.

Rebased onto `58d52bd` by hand (the imports and the drawer moved). Two
assertions of `from-flowgraph-source.submission.test.ts` now accept a quoted
instance name: main's serializer writes `name: "rx"` and `["rx", out, ...]`.

## Verification status (2026-12-31)

| Claim | Evidence |
|-------|----------|
| Each patch applies to its pinned tarball | Buildroot applied all five in a full build from the tarballs (log: `Applying ...` for each) |
| The whole chain builds for armv7 | Fresh output directory, `fishball_maiasdr_7020_defconfig`, `make gnuradio4-control-plane gnuradio4-studio-web`: exit 0, no `error:` in the log. A fresh directory on purpose: an old staging still holds RC3 headers, `gnuradio4LibraryConfig.cmake` and RC3 plugins, which a main build could configure against and still go green |
| The SD tree loads | `readelf -d` on both binaries, every library and every plugin: each `NEEDED` is in `gr4/lib` or in the rootfs |
| The patched code is in the outputs | `libgr4cp_core.so` carries the `/sessions/.../graph` route; the bundle carries the import button and the cancelled-run message; `index.html` carries the `fm-player` link |
| Studio change is tested | On `58d52bd` + the patch: `tsc -b` clean, the whole vitest suite 809/809 |
| control-plane 0002 has a regression test | Written, never run: GTest is not installed on the dev host |
| It runs on the board | FISHBall 7020 at 10.0.0.58, 2026-12-31, SD tree from that build: the API answers 2 s after start (RC3: ~40 s), the catalogue lists 583 block types, Studio loads on :8090. The FM chain with a SignalGenerator in place of the radio runs: start returns both streams (0002), `/graph` returns the source (0001), audio and spectrum flow through nginx |
| The radio path | Same board rebooted on `tezuka_top.bin` + `devicetree.dtb` (LVDS): the `/boot/gr4/autostart.yaml` FM receiver (with the `!!float32` gains and `blackman_harris`) comes up by itself at boot, `running`, capture buffer enabled, both streams ready. On the minimal RX-only bitstream it cannot: Soapy's `tezuka` driver finds no local device without the TX core, whatever the GR4 version |
| Throughput | Real radio, 1.2 MS/s, zynqrx and maia-httpd running alongside: audio at 94 % of real time over 20 s through nginx (rms 0.040, peak 0.186), where RC3 measured 100 %. A radio-less test graph, which is CPU-bound on that board, gave 73 % on main against 77 % on RC3, so no clear regression |

`gr4/` is 131 MB where the RC3 build was 75 MB: every plugin is 1.5 to 2
times larger and two families are new (Measurement, OFDM). Some of it may be
the defconfig's `BR2_TARGET_OPTIMIZATION="-ftree-vectorize
-funsafe-math-optimizations"` and `FORTIFY_SOURCE_2`, which the RC3 build
predates; that was not separated out. It lands on the FAT partition, not in
RAM, but the catalogue build loads every plugin.

## Opening the upstream PRs

The changes live on local branches in the gnuradio4 superbuild working copy
(`src/` is gitignored; each entry is its own repo), still on their RC3 base:

- `src/gnuradio4-control-plane` branch `feat/session-graph-endpoint`
- `src/gnuradio4-studio` branch `feat/import-session-graph`

The patch files here are the up-to-date version; rebase those branches onto
main from them before opening a PR.

1. Commit with `git commit -s` — the gnuradio4 repos check every commit for
   `Signed-off-by:` in CI. The patch files carry a `Signed-off-by: tezuka_fw`
   line in the Buildroot style, which is not a DCO sign-off for upstream.
2. Keep control-plane 0001 and 0002 as separate commits.
3. Add a test for the `/graph` endpoint; it currently has none.
4. Build and run the control-plane test tree before submitting.
5. Open the control-plane PR first and link it from the Studio PR — the
   Studio feature depends on the `/graph` endpoint.
6. The core fix is independent and the smallest: it can go first.

## Retiring these patches

Once merged upstream, move the pins to a newer tested set (see above), then
delete the patch files the new commits make redundant.

`output/<board>/local.mk` may still set
`GNURADIO4_CONTROL_PLANE_OVERRIDE_SRCDIR` to the RC3-based local checkout.
Remove it: against core main that tree fails the plugin ABI check
(`GR_PLUGIN_API_VERSION >= 20`) or mixes ABIs, and an override skips the
patches entirely.

## Record of the RC3 period (2026-11)

Everything below is the record of the RC3 period (2026-11), kept for its
measurements. Patch 0003 mentioned there is the leak fix now dropped in favour
of upstream's.

### Deployed state on the board (10.0.0.56)

Only `libgr4cp_core.so` was replaced, by hand, on the FAT partition:

| | |
|---|---|
| Live (0001+0002+0003) | `/boot/gr4/lib/libgr4cp_core.so` = `fa07067b59df8042a7234622f0e5d519` |
| Roll back to 0001+0002 | `/boot/gr4/lib/libgr4cp_core.so.0002` = `a145d32d277e93c2654b5473b4726855` |
| Roll back to original | `/boot/gr4/lib/libgr4cp_core.so.bak` = `a9c89c621666aa599ade8790de781fb9` |

Roll back by `mv`-ing the wanted file over `libgr4cp_core.so`, then
`/etc/init.d/S67gr4studio restart`.

Safe as a lone swap because no public header changed: the library exports 4083
symbols before and after, identical, and `gr4cp_server` links it dynamically.
`bin/gr4cp-cli` also differs from a fresh build, but that drift predates this
work (identical strings, dynamic-section sizes only) and was left alone.

The swap survives reboot — it is on `/boot`. The persistent-logging version of
`/etc/init.d/S67gr4studio` does **not**: `/` is a cpio.xz ramdisk, so it
reverts until `package/gnuradio4-runtime/S67gr4studio` ships in an image.

### Not fixed by any of this

**The crash is fixed; the stop/start complaint is not.** Two deaths were
outright EAGAIN exits and 0003 explains those: the signature is in the log and
the leak is measured. A third, earlier death left the process alive but with
its API refusing connections; that is *consistent* with address-space
exhaustion but was never measured at the time, so do not record it as proven.

#### Stop/start: measured 2026-11-23, after 0003

A session stop/start **does work** — it is just silent for about 35 seconds,
and the API claims otherwise the whole time.

`POST /sessions/<id>/stop` then `POST /sessions/<id>/start` returns
`state: running` with both streams `ready: true` immediately, but the audio
websocket carries nothing until ~35 s later. Probing once a second from the
instant start returns:

| run | wait between stop and start | first successful subscribe |
|-----|-----------------------------|----------------------------|
| 1   | 25 s                        | 35.6 s after start         |
| 2   | 0 s                         | 35.1 s after start         |

Then the audio is perfect: 1005-1018 packets per 20 s, 100-102% of real time.

Two consequences:

- **`ready: true` is premature.** A client that connects when the API says to
  be ready gets a dead socket. This is almost certainly what the stop/start
  complaint actually is: the graph restarts correctly, the stream path is
  correct (0002), and the panel still shows nothing. It also explains the
  "first subscriber after a start gets dropped" effect seen earlier — same
  warm-up, observed from the other end.
- **The ring-release wait in `examples/fm-tune.sh` buys nothing.** Waiting
  25 s before starting gave the same ~35 s as not waiting at all. That script's
  15 s poll then declares failure *before* the radio could ever have come up,
  which is why it reported "capture buffer never started" on sessions that
  were in fact fine.

Ruled out: the `ad9361_calculate_rf_clock_chain: ADC clock below limit` error
in dmesg appears exactly once per boot, not once per start.

Not diagnosed: what the ~35 s actually is. `connwindow.py` in the scratch FM
directory is the probe that measures it.

#### Older notes

What else is known about the stop/start path:

- `buffer/enable` on `iio:device3` is **not** a GR4 liveness signal — it read
  `1` while `gr4cp_server` was dead, so another process (zynqrx or maia)
  drives it. `examples/fm-tune.sh` bases its "capture buffer never started"
  verdict on exactly this reading, after only a 15 s poll, so that verdict is
  unreliable in both directions.
- `/sessions/<id>/streams/<id>/http` is not a liveness probe either: it
  returns a 215-byte error body (`stream not found in active runtime
  resources`) on a perfectly healthy session.
- Use `/ws` and count frames instead. CMA allocation is not what kills the
  *first* session — it succeeded every time there. It is, however, exactly
  what stops a *second* concurrent SDR graph; see "Why Studio cannot Run a
  second SDR graph" below, measured 2026-11-23.

A controlled test (one stop then recreate in the same process, judged over
`/ws` for 90 s or more) is the next step; it takes the radio down for about
two minutes.

### Why Studio cannot Run a second SDR graph

Measured 2026-11-23 on the FISHBall 7020, with the FM autostart session as the
first graph. The complaint — "in Studio I press Run and get neither noise nor
audio" — turned out to be **two independent faults**. The one the user actually
hit is Fault 2 (CMA); freeing CMA alone is enough for them. Fault 1 is a
separate bug on the *import* path, which is how this investigation hit it.

#### Fault 1 (front end): Run aborts silently on an unsaved document

**Not what the user hit.** Their Runs did reach the back end: sessions
`sess_6f5bdf35…` (created 16:54:25Z) and `sess_37c3b393…` (17:21:33Z) exist,
and the first `Unable to create buffer!` is stamped 16:54:28 — three seconds
after that create. This fault was reproduced only by importing into a tab
with no backing file.

`src/app/studio-page.tsx`, `runActiveTab()`:

```ts
const shouldSaveBeforeRun = nextDirty || activeTab.document.isUntitled || !activeTab.document.hasWritableBacking;
if (shouldSaveBeforeRun) {
  const saveResult = await saveTab(activeTabId, 'save');
  if (saveResult.kind !== 'success') {
    ...
    return;            // <- nothing set anywhere
  }
}
```

A tab created by **Import Graph To New Tab** has no writable backing file, so
Run *always* tries Save As first. `saveTab` deliberately stays quiet on a
*canceled* save, because dismissing a Save As picker is a normal thing to do.
The run path then returns with no session, no request, no error and no
message: the button looks dead.

Observed directly in the browser against the deployed build: a real click and
a programmatic `.click()` on the Run button each produced **zero** network
requests, no console error, no unhandled rejection, and the status badge
stayed `idle`.

The fix is already written as `src/app/run-save-feedback.ts`
(`runAbortedStatusMessage`) on branch `feat/import-session-graph`, but it is
**not deployed**: `grep -rl "Run canceled" /boot/gr4-web/` finds nothing,
while the Run tooltip string is present in both bundles. The board is running
the unfixed Studio.

Workaround today: **Save As the imported graph to a real file first**, then
press Run.

#### Fault 2 (back end): one SDR graph exhausts the CMA pool

Even past the Run button, a second graph cannot start while the first one
holds the radio. The failure is CMA (contiguous DMA) exhaustion, not an
exclusive device lock — the AD9361 *opens* fine, and it is `setupStream` that
fails:

```
[SoapySource] tezuka ch0: rate=1.2e+06 freq=1.014e+08 ...
[INFO] Using format CF32.
[ERROR] Unable to create buffer!
...SoapyRaiiWrapper.hpp:958: setupStream failed: Unable to create buffer! (requested: CF32)
```

Measured `CmaFree` (of `CmaTotal: 65536 kB`):

| state | CmaFree |
|---|---|
| server up, no session | 19016 kB |
| one FM graph running | 1820–2708 kB |
| that graph stopped again | 17396–17788 kB |
| one good + two wedged Studio sessions | 896 kB |

One FM graph takes roughly **15 MB of the ~19 MB that is actually free**, so
there is never room for a second. Nothing in the API reports this.

#### Fault 2b: the failed session is unkillable, and leaks its CMA

The `setupStream` throw is swallowed by the scheduler as a *throwing ignored
exception*, and the watchdog logs past its own limit without acting:

```
trigger watchdog update 5 of 5 ... 10 of 5 ... 20 of 5 ... 80 of 5
```

The session is then reported `state: running`, `last_error: null`, with **zero
streams**, and `POST /stop` answers `409 invalid_state: session stop already
in progress` — forever. Its CMA is never returned, so every failed Run
permanently shrinks the pool. Two such zombies had taken the board from
19 MB free to 896 kB. Only restarting `gr4cp_server` reclaims it.

What is measured here, and what is not: each zombie answered 409 on `stop`
(one attempt each), and a server restart cleared them. The CMA the zombies
hold was **not** isolated — the drop from 19016 to 896 kB is dominated by the
healthy FM session (~15–17 MB), and the two readings of "one FM graph
running" (1820 and 2708 kB) already differ by ~900 kB, which is the same
order as the whole zombie share. So there is no evidence here that repeated
Runs make the pool progressively worse; the *first* Run already fails while
autostart holds its ~15 MB.

#### What was proven to work

With the autostart session stopped, the byte-identical graph Studio had
imported (fetched through patch 0001's `GET /sessions/<id>/graph`) was
submitted over the API:

- `POST /start` returned `state: running` with **both** streams `ready: true`
  (patch 0002 makes this visible), and no `Unable to create buffer!` in the log.
- `CmaFree` went 17396 → 2292 kB, i.e. it got the ring it needed.
- After the usual ~35 s warm-up: 596 packets, 11.92 s of audio in 12 s wall,
  **rms 0.0769, median crest 2.74** — program audio, not noise (noise measures
  rms ~0.23, crest ~1.6–1.9).

So the graph itself, the import, and the control plane are all fine.

#### Studio's own audio path: verified working

Measured in Chrome against the deployed build, with the Python listener off
(managed streams are single-subscriber).

Linked a healthy `autostart` session to an imported tab and switched to the
in-app view:

- both websockets opened; speaker delivered 594 messages / 2.3 MB, spectrum
  191 messages, first frame at 217 ms;
- `AudioContext.state === 'running'` at 48 kHz — **not** `suspended`, so
  autoplay policy is not a factor here;
- the StudioAudioSink panel reported `Missing frames 0`, `Transport gaps 0`,
  volume near maximum and not muted; the Power Spectrum panel drew the band
  with the stations clearly visible.

**Stop/start from the drawer also recovers by itself.** Socket timeline across
one Stop → Start:

| socket | result |
|---|---|
| pre-stop speaker/spectrum | closed cleanly, code 1000, on Stop |
| first retry after Start | opened, **0 bytes**, died at 34 s with code 1006 |
| second retry | live — speaker 1330 msgs / 5.2 MB, spectrum 418 msgs |

So Studio does reconnect after the ~35 s warm-up kills its first attempt; the
user just has to wait it out. A third `AudioContext` was created and is
`running`; the two older ones are `closed`.

Content after that stop/start, re-tuned and measured once the tab was
unlinked: 510 packets, 10.20 s of audio in 10 s wall, **rms 0.0772, median
crest 2.74 — program audio**.

Conclusion: nothing is wrong with Studio's playback. Fault 2 (CMA) is what
stops the user, and Fault 1 is what makes Run look dead on an imported tab.

#### Fixes worth making upstream

1. **Studio**: land `run-save-feedback.ts` (already written) *and* rebuild and
   deploy the web bundle. Better still, do not force Save As before Run at
   all — run from the in-memory snapshot and let the user save when they want.
2. **Control plane**: a session whose scheduler threw during start must not be
   reported `running` with `last_error: null`. Surface the exception; a start
   that yields zero streams is a failed start.
3. **Control plane**: `stop` must be able to tear down a session wedged in
   `stop already in progress`, so CMA is reclaimed without restarting the
   server.
4. **Blocks/SDR**: `Unable to create buffer!` should say *why* — report
   `CmaFree` against the requested ring size.
5. **Board**: 64 MB of CMA with only ~19 MB reachable is tight for one graph
   and impossible for two. Before raising `cma=` on the kernel command line,
   find what holds the other ~45 MB when no GR4 session exists — maia-sdr is
   installed on this board (its certificate serves :8443) and is a candidate.
   Shrinking the Soapy ring (`36864 × 64 kernel buffers`) is the other lever.
