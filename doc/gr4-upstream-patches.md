# GR4 local patches awaiting upstream (2026-11-23)

Four Buildroot patches carry GNU Radio 4 changes that are **not** in the
pinned upstream tarballs. They exist because the FISHBall 7020 board was
running them before they had any home in this tree: the control-plane fix was
built through `GNURADIO4_CONTROL_PLANE_OVERRIDE_SRCDIR` in
`output/<board>/local.mk`, and the Studio bundle through an override that was
later removed. `output/` is build output and untracked, so a clean
`./build.sh fishball7020` produced firmware missing both. These patches close
that gap until the changes land upstream and the pins move.

Both source trees happened to sit exactly on their pinned commits when the
patches were cut, so each applies to the pristine tarball with no rebase.

## The patches

| Patch | Upstream repo | Base commit |
|-------|---------------|-------------|
| `package/gnuradio4-control-plane/0001-api-expose-a-session-s-source-graph-over-HTTP.patch` | `gnuradio/gnuradio4-control-plane` | `4cee265` |
| `package/gnuradio4-control-plane/0002-api-return-the-stream-plan-from-start-and-restart.patch` | `gnuradio/gnuradio4-control-plane` | `4cee265` |
| `package/gnuradio4-control-plane/0003-api-stop-leaking-a-thread-stack-per-served-request.patch` | `gnuradio/gnuradio4-control-plane` | `4cee265` + 0001 + 0002 |
| `package/gnuradio4-studio-web/0001-studio-import-a-running-session-s-graph.patch` | `gnuradio/gnuradio4-studio` | `006923a` |

`gnuradio4-studio-web` and `gnuradio4-studio-blocks` share one tarball but get
separate build directories, so the Studio patch sits only in the web package
dir. The blocks package builds C++ sinks and does not want the TypeScript.

### 0001 - `GET /sessions/<id>/graph`

Sessions already stored their source flowgraph in `grc_content`; nothing
served it, so the field was write-only. A client that did not author the
session had no way to see what it is running — which is the normal case on
these boards, where `S67gr4studio` autostarts `/boot/gr4/autostart.yaml`
through `gr4cp-cli`. This is what lets Studio import a running session.

Independent of 0002. No test accompanies it.

### 0002 - start and restart return the stream plan

`POST /sessions/<id>/start` and `.../restart` answered with a session record
that omitted `streams`, while `GET /sessions` and `GET /sessions/<id>`
included it. A client cannot distinguish "exports no managed streams" from
"this response does not say". Studio read the absence as the former, fell back
to the block catalogue default `ws://127.0.0.1:18084/audio`, which nothing
serves, and retried that dead address forever without self-healing.

On the board this was an FM receiver with a live spectrum and permanent
silence after any stop/start. Linking a tab to a session worked only because
that record came from the list endpoint.

This is the one that was deployed to the board — see "Deployed state" below.

### 0003 - stop leaking a thread stack per served request

**The crash.** `gr4cp_server` died outright twice, most legibly at 13:28 on
2026-11-23 with

```
gr4cp_server: fatal unhandled exception: Resource temporarily unavailable
```

**The cause.** The Beast front end starts one `std::jthread` per accepted
connection and pushed it into `connection_threads_`, which was emptied only by
`join_connection_threads()` at shutdown. A `jthread` whose function has
returned is still joinable, and glibc keeps its 8 MB stack mapped until it is
joined, so every served request permanently cost one stack of address space.
This front end serves every route, not just websocket upgrades, so an idle
browser tab's API polling alone walked the process into the 3 GB user
address-space ceiling in about fifteen minutes. `pthread_create` then returned
EAGAIN and the `jthread` constructor threw from inside the accept loop, where
nothing caught it — the existing per-connection `try/catch` sits inside the
lambda and only runs once the thread exists.

**Measured, before the fix:**

| | per request | over 200 requests |
|---|---|---|
| armv7 board | 8.6 MB | n/a (dies first) |
| x86_64 host | 10.2 MB | +1984 MB, linear |

**The fix.** `reap_finished_connections()` erases completed workers before each
spawn — joining an already-finished thread returns its stack — so the vector is
bounded by live connections. The spawn is also wrapped, so a thread that
genuinely cannot be created costs one connection instead of the process. Each
worker carries its own completion flag declared *before* the thread, so member
destruction order joins the thread while the flag it writes is still alive.

**Measured, after:** on the board, VmSize identical at 337004 kB across 150
requests and two 20 s websocket streams. On the host, one 384 MB step as
glibc's stack cache and malloc arenas are established, then byte-identical
across 250 further requests.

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

## Verification status

Honest accounting, because two of these are stronger than the third.

| Claim | Evidence |
|-------|----------|
| All three apply to pristine upstream | `patch -g0 -p1 -E --no-backup-if-mismatch` (Buildroot's own flags) against `git archive` of the exact pinned commits; no offset or fuzz |
| Patched result equals the authored source | `http_server.cpp`, `http_api_test.cpp` and all 9 Studio files byte-identical to the working trees |
| 0002 works on real hardware | `autostart.log` on the board captures the `POST /start` body, which now carries both `speaker` and `spectrum` on the session route; audio measured at 1001 packets / 20.02 s in 20.0 s wall (100% real time) |
| 0002 has a regression test | **Written but never run.** `test/http_api_test.cpp` gains `StartAndRestartResponsesCarryTheStreamPlan`. `find_package(GTest)` (control-plane `CMakeLists.txt:363`) fails on the dev host — GTest is not installed. Install `libgtest-dev` and build with `-DENABLE_TESTING=ON` before claiming it passes |
| Studio change is tested | Unit tests ship with it (`run-save-feedback.test.ts`, `from-flowgraph-source*.test.ts`, `session-graph.test.ts`). The vitest suite and `tsc -b` were clean when written; re-run before opening the PR |
| 0003 removes the leak | A/B on the host with the identical harness: old library 10.2 MB/request linear, new one flat after a one-time step. On the board 0 kB growth over 150 requests, where the pre-swap process stood at 2390100 kB and was minutes from dying |
| 0003 has a regression test | **No.** A leak is not a unit test, and GTest is absent anyway. It is verified by measurement only |
| 0003 holds up under real traffic | 12-minute soak, same pid throughout, VmSize 370808 -> 381548 kB net (+10.7 MB, no trend, including two stop/start cycles). Before the fix the same idle traffic cost 94 MB/min |
| Full Buildroot build from the pinned tarball | **Not done.** Requires removing the override line from `output/<board>/local.mk`, otherwise the build bypasses the patches entirely and proves nothing |

## Opening the upstream PRs

The changes live on local branches in the gnuradio4 superbuild working copy
(`src/` is gitignored; each entry is its own repo):

- `src/gnuradio4-control-plane` branch `feat/session-graph-endpoint`
- `src/gnuradio4-studio` branch `feat/import-session-graph`

Checklist:

1. Commit with `git commit -s` — the gnuradio4 repos check every commit for
   `Signed-off-by:` in CI. The patch files carry a `Signed-off-by: tezuka_fw`
   line in the Buildroot style, which is not a DCO sign-off for upstream.
2. Keep 0001, 0002 and 0003 as separate commits. They are independent: only
   0002 fixes the silence bug and only 0003 fixes the crash.
3. **Submit 0003 first and on its own if upstream wants one PR at a time.**
   It is the only one that stops the process dying, it is the smallest, and it
   is independent of the `/graph` work.
4. Add a test for the `/graph` endpoint; it currently has none.
5. Build and run the control-plane test tree before submitting.
6. Open the control-plane PR first and link it from the Studio PR — the
   Studio feature depends on the `/graph` endpoint.
7. Changes touching control-plane or Studio should be verified with the
   superbuild's `full` preset, not `dev`.

## Retiring these patches

Once merged upstream:

1. Bump `GNURADIO4_CONTROL_PLANE_VERSION` in
   `package/gnuradio4-control-plane/gnuradio4-control-plane.mk` and both
   `GNURADIO4_STUDIO_WEB_VERSION` / `GNURADIO4_STUDIO_BLOCKS_VERSION`.
2. Refresh the hashes if the packages gain any.
3. Delete the four patch files.
4. Bump the matching component pins on the superbuild's `maint-4.0` branch.
5. Remove the override line from `output/<board>/local.mk`.

## Deployed state on the board (10.0.0.56)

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
reverts until `package/gnuradio4-studio-web/S67gr4studio` ships in an image.

## Not fixed by any of this

**The crash is fixed; the stop/start complaint is not.** Two deaths were
outright EAGAIN exits and 0003 explains those: the signature is in the log and
the leak is measured. A third, earlier death left the process alive but with
its API refusing connections; that is *consistent* with address-space
exhaustion but was never measured at the time, so do not record it as proven.

### Stop/start: measured 2026-11-23, after 0003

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

### Older notes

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

## Why Studio cannot Run a second SDR graph

Measured 2026-11-23 on the FISHBall 7020, with the FM autostart session as the
first graph. The complaint — "in Studio I press Run and get neither noise nor
audio" — turned out to be **two independent faults**. The one the user actually
hit is Fault 2 (CMA); freeing CMA alone is enough for them. Fault 1 is a
separate bug on the *import* path, which is how this investigation hit it.

### Fault 1 (front end): Run aborts silently on an unsaved document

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

### Fault 2 (back end): one SDR graph exhausts the CMA pool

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

### Fault 2b: the failed session is unkillable, and leaks its CMA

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

### What was proven to work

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

### Studio's own audio path: verified working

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

### Fixes worth making upstream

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
