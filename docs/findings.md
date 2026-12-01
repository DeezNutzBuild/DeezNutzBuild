# What was learned on the RX 7900 XTX (2026-11-23 to 2026-11-25)

One PC: i9-12900K (8 fast cores, 8 slow ones, 24 threads), 64 GB, Radeon RX 7900 XTX
24 GB, Windows 11, 1440p, Series X profile. Figures are of diagnostics builds with a
screenshot a second. Scenes are not the same from run to run, so read differences
under about 5 % as nothing. What a switch does is in the comment where it is read.

## Where a frame goes

Median of whole runs, same part of the prologue: 280 ms, then 124, 103, 75, now 46-65.
On the water (first boat mission) 46-53 ms.

The title needs 33 ms. Of a 55 ms frame on the water:

- **The thread that prepares submissions: 48 ms.** It is the wall. Steps of the lists
  18 (refreshes of host copies 10), steps done on the card 7, waiting for descriptor
  records 6, asking the write watch 5, copies in the card's memory 4, the title's bytes
  under shader writes 4.
- **The card: about 41 ms busy**, the next wall.
- **List calls: 36,000 a frame, 230 ms of work** spread over eight threads. In a street
  chase 67,000 calls and 430 ms.
- Descriptor records copied as plain bytes: 400,000 slots looked at, 40,000 mirrored a
  frame, most of them empty.
- Landing what shaders wrote: 16 MB a frame put as dwords, on a thread of its own.

## The one idea behind most of it

On the console the CPU and the graphics processor share memory. Here they do not, so
everything one writes and the other reads must be noticed and moved. Every large cost
is one of four: **noticing** writes of the title (write watch, guards), **noticing**
writes of shaders (hashes on the card, compares on the CPU), **moving** them, and
**waiting** until an order is safe. Gains came from making each of them narrower
(dwords, not pages), wider (threads, AVX2) or later (on the card, behind the frame),
in that order of size:

| What | Frame before | after |
|---|---|---|
| Descriptor records of draws' tables left to the draws | 280 ms | about 124 |
| Our hash passes over card copies, 64 threads a piece | card 79 ms | 66 |
| Preparing on a thread of its own, refreshes and records spread | 103 | 75 |
| List calls written down and translated by eight threads (`VICTORY_THIN`) | 75 | 68 |
| Submissions joined, card steps, textures sent ahead | 68 | about 63 |
| Title bytes under shader writes compared with AVX2 on six threads | 14 ms of it | 4-7 |
| Stores into guarded memory looked at first, fewer guards reset | 69 ms of threads' time | about 6 |

(Each figure is from the run in which it was measured; they overlap and do not add up.)

## Faults found, and what they were

- **Boats sank, the sea plane went under.** The ocean's height and displacement maps are
  textures that compute passes write and the title's physics sample on the CPU. They were
  never brought back to title memory. Fixed by Geckomacabre's read-back as merged in
  fxceless/victory-fork f5c03f3b; on by default here (`VICTORY_TEXTURE_BACK=0`: off).
  With it the boat stays up through a whole run; without it sank in every one.
- **A device loss about every 16 minutes**: a page fault inside a texture made in the same
  tenth of a second. A slot showed it before its upload had run.
  `VICTORY_SHOW_AFTER=1`; none in the sessions since (likely fixed, not proven).
- **A rare lost write** (6 of 200 runs of a stress test): a view was mapped between our
  look at its guards and our lock, and views were opened one after another. None in 603
  runs after.
- **Blocky patches**: indirect dispatches cut at 65,535 groups.
- **Square holes and dashed edges in shadows**: pixel shaders that read their quad's
  neighbours with wave reads; on AMD helper lanes take no part in them.
- **Cube reflections too blurred, wrong materials**: DXIL's `Log` is base 2, and
  normalized buffer codes were one step off.
- **Every ray missed**: the dispatch flag that says counts are threads, not groups.

## Measured and not worth it

- Unordered early pipelines for everything (AMD's compiler crashed).
- Series S profile, smaller textures, a second drawing queue, `ASYNC_SUBMIT` off.
- Mapping pages on sixteen threads: no more pages mapped, frames longer.
- Scalar buffer loads four dwords a call (`VICTORY_SHADER_OPT=127`): no gain on this card.
- Wave sizes, fused multiply-adds, fast reciprocals, raw picked buffers, leaving out
  barriers: nothing to 0.1 ms each. Exact RDNA float rules (`VICTORY_RDNA_FLOAT`): 0.8 ms.
- Running the console's shader code natively on the card: the Windows driver takes no raw
  code, the two generations differ, and a Vulkan host layer ends at the same compiler. What
  is left to gain from shader code was guessed at under 1 ms.
- An on-screen panel of numbers (`VICTORY_PANEL`): it helps finding where a frame goes but
  costs some, so it is off and F3 shows it.

## What is next

1. The preparing thread: split what one submission does over two threads in a row; ask
   for the next submission while this one is sent; view the card's own buffers where fills
   copy them now.
2. The card: small buffers' copies in its own memory (`VICTORY_CARD_BUFFERS_MIN_KB=64`,
   after fxceless c36971b2; not measured here yet), and the passes that run for nothing
   without rays.
3. Stalls: 270-660 s of a session were full of frames over 200 ms, almost all while new
   pipelines were made. `victory warm`, and a quarter of the workers for the slow ones.
4. Outdoor flicker: suspected to be one bad indirect record that uses up its list's
   budget, so that every later draw of it is empty. The log's frame line counts them;
   `VICTORY_INDIRECT_REST=0` is the experiment.
5. Memory, 40-46 GB private: lists' allocators 9 GB, windows 7, uploads 4
   (`VICTORY_MEMORY_MAP=1` lists it).

## The other repositories, compared

Read up to 2026-11-25: Marvisak/VIctory, fxceless/victory-fork, DexNom/VIctory,
Belobug/VIctory-Belobug-AMD, FQY55kai/ZJOU-VICTORY. What was taken is in the history,
each commit naming its source. In short:

- Marvisak's commits hardly apply any more; nearly all of what they fix is here, often
  another way. Taken: nearest normalized codes, d16 views, shader model flags.
- fxceless: the base. Newest taken: texture read-back, small buffers on the card, hashes
  over a buffer's own bytes.
- DexNom: thread counts of ray dispatches, cube gradients, joined sparse ranges.
- Belobug: pipeline workers for screen passes, the ambient stand-in's idea, pipeline and
  constant buffer bookkeeping (romainhedouin).
- ZJOU: render targets not set again; some shader corrections are being looked at.

# What was learned on an RTX 5070 Ti Laptop (2026-11-27 to 2026-11-28)

One PC: i9-14900HX, 32 GB, RTX 5070 Ti Laptop 12 GB, Windows 11 26100, Series X profile
(and Series S for the DLSS runs), release and diagnostics builds. Windows are aligned by
index and kept only where `draws/frame` agrees within 5 %, and medians are used, never
means — the same run's own fps average has read 7.76 where its median read 2.44.

## Where a frame goes here

Series X, in the world: **383-410 ms median**. Of it, `preparing` on the submitting thread
161-375 ms, the card 177-290 ms, copying back 57-85 ms, and the three overlap.

Inside `preparing`, the largest single item is a settle waiting for the card — **226-326 ms**
— and a microsecond breakdown by what was read (added while measuring this) shows it is
**all one thing: a fill of upload memory**. The blame line then names the blocker: a fill of
`0x20` bytes waits for shader writes declared over `0x11600000+0xae00000` — 174 MB. That
range is the view's own extent (`descriptor/host.rs` `buffer_copy`), not an over-wide guess,
so tightening it is not available; `VICTORY_ROOT_UAV_MB` only bounds the root path and
changes nothing here (310.5 / 334.5 / 341.8 ms at default / 4 MB / 1 MB).

`card_steps.rs` describes the same phenomenon from the AMD side (a 480-byte constant buffer
waiting on eleven skinning dispatches that write through one 174 MB heap view).
`VICTORY_FILL_TITLE=1` moves the wait — read-wait 310 -> 226 ms and preparing 236 -> 117 ms
— but the frame median stays at 404 ms: the buckets trade places.

## Five things that did not move this frame, and the numbers

Each of these shortens work the frame does not wait on here. Reporting them so the next
person does not spend the days again:

| What was tried | What it changed | Frame |
|---|---|---|
| Leaving both shadow masks out | GPU -44 ms, fps 5.02 -> 6.46 | interiors and hair go dark, so not a fix |
| Halving the non-hair mask's dispatch | nothing measurable | the switch was not reaching that pass (indirect), retracted |
| Another branch's pipeline group (`-Fast`) | GPU -21 % (389 -> 308 ms) | 2.40 -> 2.40 fps |
| Striping the mapping lock, 4 stripes | GPU -24 %, and submit lock wait 202 -> 23 ms | 2.44 -> 2.36 fps; the win is only in **loading** frames: 499 -> 258 ms |
| DLSS Super Resolution, once the files were complete | 1.00 upscalings a frame, 375 done, none failed | 400 ms against 399 without it |
| The title's own upscaler set lower (`fsrQuality` 2 -> 4) | internal resolution clearly lower | 406 ms against 400 |

The last two make the point best: **lowering what the card renders changes nothing**, so
this frame is not limited by pixel work, and the `on the GPU` figure is not pure execution
time either — it moves with the queue.

## Faults found

- **No DLSS at all, for days, without a word.** `victory.exe upscaler-check` said
  "DLSS NOT supported ... feature missing" against a Streamline folder that had
  `sl.dlss_g.dll` but no `sl.dlss.dll` or `nvngx_dlss.dll`. `victory.exe get-dlss` fixed it
  and the same check then said "DLSS supported, frame generation supported". Worth having
  the check say which file is missing, not just which feature.
- **A MiB count that wrapped.** `VICTORY_UPLOAD_QUEUE` parsed a MiB count with
  `mebibytes << 20`, so a large enough setting became a small gate. `checked_mul` now, with a
  test, found by ANDREANIADS reading the pull request.
- **A pad that was never there.** The title's XInput slot asked the system `XInputGetState`,
  which answers 1167 on all four slots for a GameInput synthetic pad; loading
  `Microsoft GameInput\x64\XInput1_3.dll` first makes the pad appear.

## The one lever left

Since neither GPU work nor internal resolution moves the frame, what is left is the
submission pipeline itself: every submission is prepared, sent, waited for and copied back
before the next is looked at (`VICTORY_LATE_WAIT` off by default, and its two stages moved
preparing 105 -> 69 ms while the frame stayed put). Two frames in flight end to end —
`settle`, the relay that lands flights, `copied_read`, the queue behind — is the next thing
worth measuring, and the only one of these that can plausibly reach 15 fps at Series X.

# What was learned on an RTX 5080 (2026-11-27)

One PC: Ryzen 9 9950X3D (16 cores, 32 threads), 64 GB, RTX 5080 16 GB (driver 621.24),
Windows 11 26300, NVMe SSD. Series X profile, 2560x1440 output, DLSS Performance, frame
generation off, diagnostics build at `df2daaf`, pipelines made ahead with `victory warm`.
Two runs over the same stretch of the title, from the same save: the cutscenes of Lucia's
arrest, the café and the prison interview, then Jason's introduction on the boat and a
minute standing still on it. Run A with the launcher's settings, run B the same plus
`VICTORY_BVH_BUILDER=1` (and `VICTORY_BVH_TRACE=1`). Figures are the log's ten-second lines;
"steady" is the last 70 s of each run, on the boat, where `draws/frame` agrees within 5 %.

## Without the builder: the card waits for us

| Run A | Median of the run | Steady (boat) |
|---|---|---|
| Frames a second | 35.2 (p10 26.1, p90 45.2) | 34-38 |
| Frame | 28.4 ms | 26-29 ms |
| `preparing` | 21.1 ms | 20-22 ms |
| The card busy, by its own clock | 71 % | 68-87 % |
| Draws dropped without a host pipeline | 127 a frame | 80-90 |

The card is idle 8-9 ms of a frame, and the log names that time as "while the submitting
thread was working (the card idle behind us)". On this card the frame is the submitting
thread's, as on the 7900 XTX.

## With the builder: the cost is on the CPU here, not on the card

| Steady, on the boat | A | B (`VICTORY_BVH_BUILDER=1`) |
|---|---|---|
| Frames a second | ~35 | ~23.5 |
| Frame | ~28 ms | ~42 ms |
| `preparing` | 20.5 ms | 31 ms |
| The submitting thread worked | 26.5 ms | 44.4 ms |
| The card busy | 68-87 % | 62-84 % |
| The card idle behind us | ~8 ms | 8-15 ms |
| Copies (frame line) | 10.0 ms, 37 MB | 15.1 ms, 41 MB |
| Copying back (relay) | 5.2 ms | 9.1 ms |
| Landing: merging what was fetched | 1.6 ms | 4.9 ms |
| Landing threads waiting for the title's bytes going in | 1.1 ms | 9.5 ms |
| Draws dropped without a host pipeline | 80-90 a frame | 1 |

On the 7900 XTX the builder cost some 40 ms of the card a frame (`fork-ray-tracing.md`).
On the RTX 5080 the card keeps its headroom and is still idle behind the submitting thread;
what grows is our side of title memory by address (23,810 pages, 1.5 GB in 25 arenas, about
24 pages a frame touched with no copy): copies, copying back and landing. So here 30 fps
with the title's ray tracing is the same problem as 30 fps without it, the submitting
thread, plus about 10 ms of landing and copies.

The 127 draws a frame dropped in run A are 1 in run B: they are passes that need the
builder's pipelines.

## The first minutes with the builder

Run B was made twice; the second time after a `victory warm` that found nothing left to
make (88,605 pipelines known, all made before). Both times the first three minutes of the
cutscenes ran at 1-4 frames a second (frames of 270-930 ms), and both times the boat settled
at the same figures (second run: 21-25 fps, 39-47 ms, `preparing` 27-31 ms). So the slow
start is not pipelines missing from the driver's cache. What the log shows in it:

- The builder unpacking the shipped static structures: 700-1,040 builder dispatches a
  frame, 30-75 MB of packed structures arriving every ten seconds, 500-1,050 pages a frame
  touched that had no copy yet. After about two minutes it falls to 180-280 dispatches.
- Pipelines still being made: about 1,100 in flight at the start, drained after 3.5 min
  (run A, same build and book: about 830, drained in one minute).
- The card 6-20 % busy and, of a 270 ms frame, about 190 ms "while the title had not
  submitted": the title itself is not giving us work then. What it waits for is not shown
  by these lines.

Cutscene audio ran on meanwhile while the picture stood still for seconds (for less time in
the second run). The picture, both times: blown-out light and black patches, more broken
than without the builder; milder in the second run.
## The structures' sizes

Of the copies of dynamic structures `VICTORY_BVH_TRACE` recorded, 175 of 2,972 (first run)
and 63 of 2,967 (second) were of a structure whose compacted size it had seen arrive; it saw
each size arrive one frame after it was asked (`0x0 -> 0x21300`). Whether the other copies
used a stale size, or the trace does not tie them to their ask, is not settled by these runs.

## Shaders on 32-lane waves

`victory shaders` with `VICTORY_HOST_WAVE=32`: 25,760 in the cache, 225 do not translate:
198 containers without a vertex, pixel, compute or mesh program, 22 wave64 programs with no
wave32 lowering, 5 with a descriptor read only as data. Two of the 22 were created in these
runs (`6b82bc7d22016cb5`, `a10179ab7eda0dc3`, both compute).

# What was learned on an RTX 5090 D (2026-11-28)

One PC: Ryzen 7 9800X3D (8 cores, 16 threads), 48 GB, RTX 5090 D 32 GB (driver 621.14),
Windows 11 28000, NVMe SSD. Series X profile, 3840x2160 output, DLSS Balanced (Preset K),
DLSS Frame Generation 4x (Streamline 2.14.16, NGX 310.9.16), release build at `a4d05e7`,
25,758 shaders translated ahead (`victory shaders`) and 4,010 used pipelines warmed ahead
(`victory warm --used`) on one shared `victory.exe` path so every run hits the same driver
cache.

Three runs over the same outdoor stretch from the Jason's House post-first-mission save
(discussion #573), restored from an identical snapshot before each start and driven by the
same 120 s `VICTORY_KEYS_FILE` camera and walk sequence. Run A is unmodified `a4d05e7`;
run B adds #666 (splitting `VIEW_SHAPES` out of `VIEWS`, 64-bit `FxHasher` maps and a
read-check in `forget`); run C combines #548 (gating the `Counting` global allocator on
`diagnostics`) with #542 (`VICTORY_CARD_AWAKE=0`). All 51 `VICTORY_*` switches are identical
across A and B; only `VICTORY_CARD_AWAKE` differs in C.

Run A ran first while `host-pipelines.bin` grew from 17 KB to 35.5 MB; runs B and C loaded
the saved 35.5-36.0 MB library at start. To keep first-run library saves out of the frame
comparison, "clean" figures below skip the first 25 s and exclude every five-second line
within 10 s of a library save or with GPU wait >= 1.0 ms (0 pipeline waits >= 50 ms in all
three runs).

## At 4K on a 32 GB card, the submitting thread and locks hold the frame

In this 7,500-10,000 `draws/frame` outdoor stretch at 3840x2160, the card wait reported on
the frame line stays at 0.0-0.2 ms in clean windows (`preparing` 35.9-38.9 ms, `copying
back` 6.9-8.9 ms). In the warm tail (last 100 s of each run), the submitting thread averages
47.6 ms a frame in A, 46.5 ms in B, and 42.8 ms in C:

| Submitting thread work (warm tail, per frame) | Run B (`a4d05e7` + #666) | Run C (`a4d05e7` + #548 + #542) |
|---|---|---|
| Total in submissions | 46.5 ms | 42.8 ms |
| Lists' steps (refreshes inside it) | 24.6 ms (16.7 ms) | 23.0 ms (15.0 ms) |
| Planning steps done on the card | 7.8 ms | 6.7 ms |
| Copies in the card's memory | 7.0 ms | 6.5 ms |
| Asking the write watch | 4.7 ms | 4.2 ms |
| Putting the title's bytes under flights' writes | 3.4 ms | 2.5 ms |
| Sending the lists | 1.5 ms | 1.3 ms |

Roughly 85-88 % of the refresh flushes (6,100-8,400 of 7,150-9,600 per frame) are logged as
"known to copy nothing".

## What moved the outdoor frame (#666 and #548 + #542)

| Clean metric (no library save within 10 s, GPU < 1.0 ms) | A (`a4d05e7`) | B (+ #666) | C (+ #548, #542) |
|---|---|---|---|
| All clean ticks (avg 7,513 / 7,517 / 7,651 draws) | 20.15 fps / 51.1 ms (med 18.60) | 21.78 fps / 47.7 ms (med 19.70) | 22.07 fps / 46.8 ms (med 21.45) |
| Heavy `draws >= 9,000` (avg 9,642 / 9,542 / 9,539) | 18.16 fps / 55.3 ms (max 62.6) | 19.06 fps / 52.5 ms (max 57.4) | 18.93 fps / 53.1 ms (max 57.8) |
| Medium-heavy `7,000-8,999` draws | 17.60 fps / 56.9 ms | 18.77 fps / 53.4 ms | 21.39 fps / 46.8 ms |
| `the views' lock` wait (warm last 100 s) | 38.3 ms / 5 s (max 96) | 18.4 ms / 5 s (max 83) | 29.9 ms / 5 s (max 92) |
| DLSS FG 4x output (warm run average) | 72.3 fps | 80.4 fps | 86.7 fps |

The two changes hit different bottlenecks. In B, splitting `VIEW_SHAPES` and switching
`VIEWS` maps from `BTreeMap` to 64-bit `FxHasher` halves `the views' lock` wait (-52 % in the
warm tail, -51 % over the full run) and gives the largest drop in the heaviest `9,000+`
bucket (-2.8 ms). In C, removing the unconditional `Counting` global allocator from release
builds (#548, paired with `VICTORY_CARD_AWAKE=0`) cuts submitting-thread work by 4.8 ms a
frame (-10.1 %) while leaving `the views' lock` at 29.9 ms / 5 s — confirming the lock
reduction in B is independent of library warmth and that B and C are complementary.

## The biggest lock left: the texture queue

In the same outdoor runs, `the texture queue's lock` (`TextureQueue` in
`crates/victory-gpu/src/descriptor/host.rs`) dwarfs `the views' lock` by 6-10x:

- Warm tail average wait: **226.4 ms / 5 s** in run B (73.0 ms pass + 153.4 ms other
  threads, peak **666 ms**) and **277.6 ms / 5 s** in run C (75.3 ms pass + 202.3 ms other
  threads, peak **593 ms**).
- In busy five-second windows, the lock is taken **34,000-78,591 times** (up to 63,666
  `noting a slot's record` calls even with `QueueMarks` skipping ~2.0 million no-op calls).
- Most of the wait (up to 286 ms of 365 ms in a single 5 s window) is recording threads
  piling up behind `due_and_census`, which holds the `Mutex` for **51-70 ms / 5 s** (~200
  calls) scanning `BTreeMap<u32, Waiting>`. Replacing `BTreeMap` with a contiguous dense
  array and `O(1)` index (and separating the cold 40-byte `Checked` tuple from the hot scan
  fields) is an uncontested next target.

## Shaders on 32-lane waves (`a4d05e7`)

`victory shaders` with `VICTORY_EARLY_DEPTH=1` on RTX 5090 D (`Wave32`): 25,758 in the
cache, 227 do not translate (198 non-graphics/compute containers, 24 wave64 programs with no
wave32 lowering, 5 with a descriptor read only as data), finished in 155 s on the 9800X3D.
`victory warm --used --jobs 8` compiled 4,010 used pipelines in 567 s (0 crashes, 6 without
a host pipeline; median 202 ms, p90 2,977 ms, p99 10,764 ms, max 19,421 ms).

# What was learned on an RTX 5060 Ti 8 GB (2026-11-28 to 2026-11-29)

One PC: Ryzen 7 9700X, 32 GB, RTX 5060 Ti 8 GB (WDDM budget about 7,000 MB), Windows 11
26300, 120 Hz display. Series X profile, 1440p, DLSS Quality, no frame generation (the
launcher's defaults), release builds. Every run by `scripts\bench.ps1`: the same save (free
roam on a deck by the water, put back before each run), A held through the intro, two
minutes measured standing still once six frame-rate lines in a row show 1,000 draws or more;
medians by `scripts\bench-compare.ps1`, which also gives free RAM and disk paging during the
run and two screenshots per run. Two runs of the same build differ by about 4 %.

## The race for the card when the world loads

With the defaults of before, the same build ran 9.7, 13.8, 14.6 and 16.2 fps: the frame
followed how much the CPU searched for shader writes in copies of title buffers kept in the
PC's memory (104-178 MB a frame, 5.6-14.8 ms of snapshots). Which buffers got a card copy
was decided when the world loaded, textures and copies taking the card's memory at once; a
copy turned down is never asked for again. The cap on card copies (`VICTORY_CARD_BUFFERS_MB`,
1,282 MB here) was never reached (781-1,067 MB made), so raising it changed nothing that
repeated (17.7 once, 14.6 the next time).

`VICTORY_CARD_FORCE_MB` (now 512 by default) lets copies past the line, every size: 20.4,
20.9, 20.7, 21.4 fps with the switch and 21.9, 22.3, 21.6 with the new default, 149-267 MB
past the line, the CPU's search 0-33 MB a frame (snapshots 0.0-2.6 ms), no DLSS upscaling
refused for want of memory, the picture as before. Forcing only copies of 1 MiB and more ran
9.7 fps once: 2,880 smaller buffers (314 MB) had been turned down that time.

## Measured and not worth it here

| What | Frame | Why |
|---|---|---|
| `VICTORY_REFRESH_FEW=16` (the nothing-new checks on worker threads) | 10.3 against 15.0 fps (Play-VIctory.cmd) | the checks take locks; on eight threads they wait for each other |
| `VICTORY_TEXTURE_ROOM_PERCENT=80`, slot eviction from 80 % | no change | the card stayed at 7.5 GB in use: textures were not what went past the budget |
| `VICTORY_PORT_CONSTANTS=1` (the 174 MB constants buffer in place) | 5.1 fps | the card reads it over the bus; it was a copy in the card's memory before |
| `VICTORY_INPLACE=1` (windows in place) | 11.6 and 11.6 against 21.6 fps | the frame took twice as long; the RAM used was the same (24.5 GB) |
| `VICTORY_CARD_WINDOWS_MB=640` with `VICTORY_CARD_WINDOWS_FORCE_MB=640` (windows on the card past its line; none below an 8 GiB budget by default) | 10.3 against 21.6 fps | the card at 8.5 GB in use of 6.9; title buffers lost their card copies again (snapshots 10.8 ms), paging 725 a second |

## The card, and the PC's memory

At 22 fps the card is 90-94 % busy and the submitting thread works about 38 ms of 45: both
limit the frame now. A timing run (diagnostics build, `VICTORY_GPU_TIMING`) found no single
dear pipeline: the dearest took 1.3 ms of about 30, the time spread over some 1,300 (indirect
lighting, shadow masks, cascaded shadows, skinning), all translated.

The title's process holds about 24.5 GB private. With 32 GB the PC had about 1 GB free in
every run and paged 120-400 pages a second; once it reached 49.9 GB of a 50.6 GB commit
limit and ran at 6 fps. The memory map (diagnostics build): write-combined buffers shared
with the card 7,667 MB committed of which 1,124 MB in memory, other private allocations of
1 MB and more 9,859 MB (9,506 in memory), windows of title memory 5.4 GB of the host copies.

## Small textures at 4 KiB

`VICTORY_POOL_STATS=1` with the 64 KiB placement both launchers set (`VICTORY_POOL_SMALL=0`):
61 blocks (3,904 MB) for 42,600 textures, 39,700 of them in 64 KiB pieces; "40,702 of them
could lie at multiples of 4 KiB and would hold 525 MB where they hold 2,638 MB". With
`VICTORY_POOL_SMALL=1`: 36 and 40 blocks (2,304 and 2,560 MB) for 55,800 and 59,100
textures, the card at 6.8 and 7.0 GB of a 7.0 GB budget (8.1 GB before), 22.9 and 22.4 fps
against 21.1-21.6, the card 89 and 86 % busy against 93-94, the game's RAM 23.0 and 23.3 GB
against 24.5-25.0, no device lost, the picture as before. Both launchers now set it to 1.
(It was turned off after two device losses on an AMD fork; on NVIDIA none in these runs.)

## The PC's memory

A walk of the running title's address space (private write-combined regions at host
addresses, by allocation): 82 allocations of 64 MB, 5,248 MB committed of which 796 MB in
memory; 43 of 32 MB, 1,376 MB / 267 MB; 22 of 16 MB, 352 MB / 0. Physical memory was not what
ran out: with 12.5 GB free the layer's own warning said 4 GB was left to commit. A larger
page file (32-48 GB) took the commit limit from about 44 to 63 GB at no cost, as untouched
pages are never written to it. `VICTORY_BUFFER_POOL=0` (buffers of 4 MiB and less not cut
from blocks) changed nothing (24.8 GB). `VICTORY_WINDOW_KB=1024` with `VICTORY_WINDOW_TAILS=1`:
windows 4,896 -> 3,908 MB in the diagnostics build, 1,934 windows let go and made again; no
change that repeated in the release build's private bytes, the frame the same.

## Heavy views

Standing still, the draws go from about 6,600 to about 12,900 a frame at times with the
same view on screen (13.9 fps against 22): the cost of the layer is close to linear in draws,
about 5.7 microseconds of the submitting thread per draw.

The heavy views, measured (`settle_for_dynamic`'s own count, added for it): with 13,000
draws a frame the recording threads found no free dynamic slots 1.57 times a frame and spent
46.6 ms a frame waiting (light views: 0.04, 1.4 ms); the view heap is capped at 1,000,000 on
NVIDIA, 737,855 title slots and 262,144 dynamic. `VICTORY_DYNAMIC_LIGHT=1` (wait only for
flights to land and give slots back, without the submission lock; off by default) halved that
to 24.4 ms with no settle of everything, and moved the wait: the submitting thread then waited
11.6 ms a frame for flights instead of 7.0 ms for the lock, the heavy frame 70.7 ms against
68.6 (14.2 against 14.8 fps). What holds heavy views is that 262,144 dynamic slots hold about
a frame and a half of their tables: fewer slots a draw (tables whose views have not changed
kept, not made afresh in every list) is what would let the CPU run ahead.

## Where the submitting thread's time goes (a stack profile)

`VICTORY_PROFILE=130,250,10,<file>` with the diagnostics build (the profiler is not in
release builds), symbolized with the build's PDB: 10,339 samples of `victory-submit` in free
roam. 49.7 % of them have `ntdll` innermost (waits and system calls); D3D12 and the driver
16.8 and 14.8 % (inclusive). Of the waits: `watch::writes` 13.0 % (from `Shadow::update_free`
12.0), of it `watch::guards` 8.3 %, all of it `Mutex::lock_contended` on the guards' lock;
`Condvar::wait` in `shadow::wide` 7.5 % (the refresh workers, themselves at the guards' lock);
`lock_contended` in `Host::submit` 5.3 %; the line of submissions 3.6 %. DLSS Balanced in place of
Quality: 23.1 fps against 22.7, the card 86.5 % busy against 87: the frame is not the card's
pixels. The guards' one lock, taken by every refresh worker and every write fault, is the
largest single thing the submitting thread waits for.

The guards, by their own count (diagnostics build, free roam, per frame, all threads): view
ranges 467-481 answered by their bits, 0 by the guards whole, 213-227 block by block;
664-718 blocks made read-only, 10-19 opened by ourselves; 27.6-30.6 ms waiting for the guards'
lock, 25.9-28.2 ms changing protections. So the lock is not taken for clean ranges (those are
answered by `PUBLISHED`): it is taken for blocks the title writes again and again, which are
made read-only at every asking, written, faulted open, and made read-only again.
`VICTORY_GUARD_HOT=100` (such blocks left open and copied at every asking): 15.9 fps against
22.7, refreshes 24.5 ms against 14.9 and copies 13.1 against 4.7, the card 64 % busy: an open
block counts as written at each of a frame's some 40 askings (17 submissions a frame) and is
copied each time, which costs more than its faults. What would pay: an open block copied once
per frame, not once per asking, which needs a notion of "already taken since the title last
ran" that the journal does not have.

## Driving (the free roam the game is played in)

A stack profile of three minutes of driving in the city (diagnostics build, played by hand,
`VICTORY_PROFILE`): the frame rate between 12.7 and 31.9 fps, median about 23, against a
steady 22-23 standing still: the trouble is how much it swings. CPU by thread kind over the
run: the eight list threads 515 s, the refresh workers 134, the submitting thread 124, audio
(Opus in software, `opus_pure`, under `XApuEnqueueCommand`; XMA) about 127, DirectStorage's 16
workers about 96, the driver's background threads 94.

The submitting thread waited for work in the line of submissions 20 % of the time (`Lane::serve`),
the list threads 40 % (`thin::start`), a title thread 90 % in the kernel: a chain of stages
waiting on each other, the frame as long as the heaviest list takes on one thread. Of the list
threads' work, `draw::State::bind` 45.5 % (`prepare_for` 35.9) and `execute_indirect` 34.6 %;
under `execute_indirect`, `bind` 89 %, `make_listed` 31.5, `readable` 22, lock waits 14.4,
`shadow::lookup` 10.9. `prepare_for` does everything again for every draw (vertex and index
buffers looked up and refreshed, every root parameter bound, views made, states checked),
whatever the draw before it in the list bound: state kept from draw to draw within a list (only
what changed done again, as the list's epoch and `ready_once` do for tables already) is what
would shorten the heaviest list, and with it the frame.

## The same driving profile, symbolized again (2026-11-29, later)

`profile-drive.txt` symbolized against `target\diag\victory.pdb` (the build that recorded it),
the waits of each thread kind attributed to their callers:

- List threads, 7.9 % of their samples in contended locks: the one queue of retired objects
  (`host::retire_resource`, about 20,000 pushes a frame from descriptor slots) 2.2 %;
  `descriptor::host::placed_texture` (the resource map) 2.0 %; dynamic slots 1.0 %; settles for
  dynamic slots 0.9 %. Making and letting go of texture read-back buffers
  (`Host::read_back_buffer` under `texback::record`, then `retire_resource`) about 8 %.
- Submitting thread: the guards' lock (`watch::guards` under `Shadow::update_free`) 8.7 % of
  its samples, the refresh workers' meetings (`shadow::wide`) 9.7 %.

What was changed for it, both giving the same results as before:

| Change | Switch (off: as before) |
|---|---|
| Texture read-back buffers kept by size and used again once their list is reset (`texback::POOL`) | `VICTORY_TEXTURE_BACK_POOL=0` |
| The queue of retired objects in eight parts, one per thread, all gone through by `bury` | none |

Standing still (`bench.ps1`, release, RTX 5060 Ti): 25.3 fps before (`cx-base1`), 25.8 and
26.3 after (`cx-new1`, `cx-new2`); the card 81-83 % busy; pictures alike. Within the 4 % runs
differ by, in the direction both times; aimed at the list threads, which drive harder than
standing still.

Not changed, and why: the guards' lock is the submitting thread's largest wait, but the fault
handler works on the same state (`watch::GUARDS`), so dividing it is a redesign of the write
watch, not a contained change.

## What the driving stutter is, and two ideas the numbers ruled out (2026-11-29, evening)

Of a 5-minute drive (release, RTX 5060 Ti, `victory-nvidia-20261129-092655.log`), 134 of 239
seconds in the world had a frame of 100 ms or more. By five-second window, the worst frame went
with the MB of title memory the refreshes copied (correlation 0.89: 102 MB a frame in windows
with a 150 ms frame, 67 MB in smooth ones) and not with the draws (-0.56: fewer in the worst),
textures uploaded (none) or pipelines first used (0.2x as often around the worst frames). The
card stood at its budget from a minute in (7.0-7.4 GB counted of some 7.0). The waits for new
memory to be mapped (`VICTORY_WAIT_RESIDENT`, 32,600 in the drive, 9.5 s) were steady, some
3 ms a frame, and fewer in the worst windows than in smooth ones: not the spikes.

A diagnostics run standing still (`bench-cx-diag1`, `VICTORY_COPY_STATS=1`,
`VICTORY_HOT_STATS=1`, both diagnostics builds only):

- Refreshes copied some 50 MB a frame in some 620 copies; 43 % of it is the 174 MB buffer at
  `0x20980000` (some 350 copies a frame, 21.7 MB), the heap view the skinning dispatches write
  through. It and the next four are copies in the card's memory.
- Of copies again, sampled one in eight and compared by 4 KiB before they were overwritten:
  13 % of the pages had changed; of 64 KiB blocks copied again, about two thirds had not changed
  at all (0 pages 3,700, 1 page 700, 2-4 430, 5-15 450, all 16 250, per five seconds).
  Not to be had by comparing: for copies in the card's memory that is `VICTORY_SEND_CHANGED`,
  which lost the room's light and exploded geometry (`shadow::send_changed`): what the card
  holds there may be a shader's.
- Guarded blocks found written the frame before: some 430 a frame, of them about 200 written
  again; the askings of guarded memory (some 1,800 a frame) cover each such block some 16
  times a frame. So such a block left open and compared with a copy of its bytes at each asking
  would cost 16 compares of 64 KiB a frame (some 450 MB) against the two protection changes and
  the fault it costs now: not worth it, as `VICTORY_GUARD_HOT` (left open and copied) was not.
- Protection changes: some 500 blocks made read-only a frame, 24-27 ms of all threads' time,
  waiting for the guards' lock 18 ms; `VirtualProtect` takes the address space's own lock in the
  kernel, so done without ours they would still go one at a time.

So the stutter is the title writing memory the layer must copy, in bursts, at 64 KiB; the ways
to copy less that keep what the card holds right were not found here.

## A compute pipeline the driver refused (2026-11-29)

`7f61193d2c0e5f22` (compute, groups of 32) was refused by driver 621 on the RTX 5060 Ti with
`E_OUTOFMEMORY` in every run, its dispatches dropped. Bisected offline (`victory translate
--pipelines` on its container from `VICTORY_SHADER_SAVE`): the group-shared `atomicrmw` whose
result the program uses is what the compiler refuses; not its returns from inside loops, not
its wave operations, nor the atomic's ordering or its form (add of a negative against sub).
Written as a compare-exchange loop the pipeline is made and validates, and on the card a
lane-by-lane test gives the atomic's results (`wave64_tests::lds_atomics_as_exchanges_*`). A
compute pipeline refused with `E_OUTOFMEMORY` is now made once more with its translation in
that form (`pipeline::host::lds_exchanges_retry`; `VICTORY_LDS_EXCHANGES=0`: not), cached apart
from the plain one. `cargo test -- --ignored refused` with `VICTORY_REFUSED=<container>`
builds a captured container both ways.

The four compute programs still dropped as "no wave32 lowering": three are the reflections'
(`34992f2b…`, `7168dd78…`, `71883e40…`), left out of the wave-wide form on purpose
(`lower::WIDE_SKIP_DEFAULT`: in it they drew garbage on glossy surfaces); `6b82bc7d…` does not
translate in any form.

## Driving: what holds the frame, and the preludes moved off it (2026-11-29)

A profile of the release build's driving stretch (`VICTORY_PROFILE`, diagnostics build) after
the profiler stopped crashing: its stack walk read past a stopped thread's stack and ended the
process twice. Each frame is now checked whole against the stack before it is read
(`crash::frame_fits`, `stacks::tests::threads_stopped_anywhere_*`).

- The list threads, where draws bind, are not the wall: 8 threads 60 % busy, 205 ms of their
  time a frame, done before the submitting thread wants their lists. `State::bind` is 80 % of
  their work; making it cheaper frees processors but no frame time.
- The submitting thread is the wall: 30-37 ms of a 38-42 ms frame. Of its time: refreshes of
  host copies on the kept threads 28 % (12.6 % of it waiting for the last helper, 8.9 % on the
  guards' lock in `watch::writes`), Direct3D and the driver 12 % (the lists' preludes 5 %,
  `ExecuteCommandLists` 2 %, closes and resets the rest), the write watch's asking 8 %, steps
  done on the card 8 %. The kept threads were idle 83 % of their time.

The ~215 preludes a frame are now planned on the submitting thread, in order (texture states,
which prelude detiles a staging buffer), and recorded together on the kept threads once the
lists' steps are done (`host::record_preludes`; `VICTORY_WIDE_PRELUDES=0`: as before). Also
`shadow::wide_threads` no longer asks the system for its processors on every call (0.9 %).

Release build, driving, alternated off and on (free memory moves these runs more than
anything; compare neighbours):

| Run | Preludes | Fps | ms/frame | Submitting thread ms | Free RAM MB |
|---|---|---|---|---|---|
| wp-off1 | as before | 24.1 | 41.6 | 35.7 | 2602 |
| wp-on1 | on the kept threads | 26.9 | 37.3 | 33.5 | 3169 |
| wp-off2 | as before | 24.2 | 41.4 | 36.2 | 3071 |
| wp-on2 | on the kept threads | 26.0 | 38.5 | 34.1 | 3525 |

Left: the refreshes' wait on the guards' lock and on their last piece, and the write watch's
asking, all on the same thread.

## Fast driving: page remaps waited for every landing (2026-11-29)

A drive of 2.5 minutes in the release build: 24-27 fps walking, 15-19 driving fast. Driving fast,
per frame: 8,000 draws against 4,300, 90 MB copied against 63, the submitting thread 46 ms against
37, the card idle 21.7 ms (15.1 of them while the submitting thread worked) and that thread
waiting 7.5 ms for "a synchronous submission or present (pages remapped under flights' writes)".

The diagnostics build's `remap_waits` lines over a fast drive: 7 to 22 remaps a second waited, up
to 123 ms a second, every one of them because the line was "settling", none because it met memory
a flight may write. With the relay (`VICTORY_RELAY=2`) the landing thread sets `settling` for each
landing it does, which is nearly all the time, and `land_before_remap` waited for any landing at
all. What a landing may write is now noted when it begins (`Line::landing_written`: declared
ranges, texture and buffer read-backs, copies of ours done on the card, bottom-of-pipe writes),
and a remap waits only for flights in the air or in hand that may write what it remaps
(`host::remap_blocked`; `VICTORY_REMAP_PRECISE=0`: as before).

The profiler now writes its file every 30 s as well as at its end: the drive above ended before
the profile's end and left none.

## Busy city: the view heap's dynamic slots run out (2026-11-29, profiled drive)

Diagnostics build, a drive through the city with the profiler and three 12-frame timelines.
fps by draws: 10-17 fps at 8,000-11,500 draws a frame in the city, 27-36 fps at 2,100-3,600
outside it. The timelines' chains for the long frames: "recording: inside our list calls"
14-24 ms (a list is translated by one `victory-list` thread from start to end, and the frame's
biggest list is on the present's chain), "landing: read-backs, telling the title" up to 26 ms.
In the list threads' samples `State::bind` is 82 % of their work, and 7.8 % of their time is in
contended locks: `placed_texture` 2.5 %, `settle_for_dynamic` 2 % (plus its waits),
`HostHeap::dynamic` 1.6 %.

`settle_for_dynamic` per frame in the city: 2 to 9 settles of everything, 50 to 214 ms of the
recording threads' time, at the same seconds as the lowest fps; and draws refused their table
after it all the same (up to 43 in five seconds: something not drawn that frame). The city
asks for 18,000-29,000 fresh tables a frame from 262,144 dynamic slots (the view heap is capped
at 1,000,000 on NVIDIA; 737,855 title slots). Slots go back when a flight lands
(`release_tables`), so this is not a late give-back: a frame being recorded and the frames in
the air need more than there is. As found before ("Heavy views"), the fix is fewer slots a draw:
tables made afresh per list hold constant-buffer views of that list's own copies of the
constants, so sharing them between lists needs the constants' copies shared too.

Measured (diagnostics build, `fresh_stats`, bench spot, 2026-11-30): of the fresh tables, those
holding constant-buffer views are 95 % of tables and slots (some 10,000 tables, 74,000 slots a
frame at 6,000 draws); tables past the title slots alone 600 and 1,600; tables another list
made with the same contents within two frames 7 % of slots. Sharing tables between lists would
save about 7 %. Of the constant views in those tables 8 % are 256-byte aligned (450 of 5,350 a
frame), and 2 % of the tables have all theirs aligned: pointing them at the host copies of
title memory, as vertex buffers are, would save about as little. What would free the slots is
the translator reading constants as raw buffers (no 256-byte rule, so no copy per list), which
changes every shader's translation.

`VICTORY_DYNAMIC_LIGHT` on by default (2026-11-30). Release build, driving through the city,
the stretches of 7,000 draws a frame or more (8,359 and 8,619 on average): frames over 100 ms
5.4 % -> 1.8 %, over 50 ms 51 % -> 44 %, the typical second's median frame 56 -> 47 ms and its
p95 92 -> 78 ms, fps 17.6 -> 19.6, the dynamic slots' waits 7.5 -> 3.3 ms a frame (drives
220157, 72 s of city, and 014200, 190 s; not the same route). `VICTORY_DYNAMIC_LIGHT=0`: as before.

Raw views for constants (measured 2026-11-30, diagnostics build, bench spot): of 13,500-14,500
constant views a frame in fresh tables, all lie 16-byte aligned in a host copy that holds them,
at a 16-byte aligned host address: a raw view (which may begin on any 16 bytes) can show every
one, and every constant-buffer table (some 9,700 a frame) could then be the title's own slots.
The translator's scalar and per-lane constant loads would read such a view as raw bytes
(`rawBufferLoad`, as it already reads tables' buffer views) instead of `cbufferLoadLegacy`.

`VICTORY_RAW_CONSTANTS` measured (2026-11-30). Bench, release, alternated: fps 27.2 / 26.5 / 26.7 /
28.5 (off, on, off, on; draws 4,891 / 6,104 / 6,007 / 6,042), the submitting thread 32.6 / 30.9 /
33.2 / 29.5 ms, the card 80 / 87 / 83 / 92 % busy; no errors. A drive through the city with it
(025731, 9,001 draws a frame on average in the city, against 8,619 in 014200 without it): no
dynamic-slot waits (3.3 ms a frame before) and no refused tables, the submitting thread 41.1 ms
against 44.4, the card 72 % busy against 76, list calls 4.78 us against 4.57; frames over 100 ms
6.8 % against 1.8 % and the median frame 55 against 47 ms, which the player put down to driving
the same route faster (more streaming), not to the switch. On in `play-foxhound.ps1`'s settings
from 2026-11-30 (the code's own default stays off: shaders preloaded with it set are reused).

## The card's memory, and the city at a fixed spot (2026-11-30)

The bench now starts from a save in the city centre (`%LOCALAPPDATA%\victory\bench-save`, the
player's saves of 2026-11-30 03:09; the earlier snapshot kept as `bench-save-old`). Release
baseline there (city-base1, raw constants and the light dynamic wait on): 23.8 fps at 7,900-9,300
draws, 27 % of frames over 50 ms, 0.6 % over 100 ms, the typical second's median 43.9 ms and p95
65.2 ms; **the card 93 % busy**, the submitting thread 31 ms of a 42 ms frame. The card is now
the city's limit.

The card's memory (diagnostics, mem-city): 5,461 MB in use of a 6,898 MB budget standing in the
city; textures in blocks 2,240 MB, render targets and textures the card writes 538 MB, card
buffers made 1,326 MB. Standing, the texture queue has room; driving fast it had none ("no
room, new textures wait", 10,781 slots held back in 5 s): textures arrive later, which shows as
blur, not as stutter.

- New card memory waited for until mapped (`host::mapped`): 11,000 waits, 1.9 s, the longest
  141 ms standing in the city; in the city drive's profile 0.4 % of all threads' samples, nearly
  all from `place_constant` -> `uav_buffer` (per-list constant copies on the card), which raw
  constants leave out. A rare tail, not a steady cost.
- The sweep: once the card is past the room line (about a minute into play) it runs every
  1.5 s for the rest of the session (`sweep_every_ms`), each time behind a settle of everything.
  The settle costs little now (0.15-0.3 ms a frame with the relay); the texture look in
  `resource::let_go_idle` costs 2.8 ms each, the longest 15-19 ms, on the submitting thread. The
  settle is there for slot eviction (`VICTORY_SLOT_EVICT=1`), which rewrites slots; the textures
  themselves go through reference counts and `retire`. Next for it: the look's walk of some
  55,000 copies done beside, a list of candidates checked again at the sweep.
- The city timelines (city-tl, 16 frames at 140, 170, 200 s): 60 ms a frame at 140 s while the
  view still streamed in, 29 ms at 170 and 200 s. The long frames' chains: texture refreshes
  5-25 ms, copies' refreshes 3-14 ms, the heap pass's textures up to 22 ms, the sweep 21.6 ms
  once, the title's own threads 10-33 ms, page protections 3-8 ms.

## Where the card's time goes in the city (2026-11-30, measured to rule things out)

At the city save the card is the limit (93 % busy at 9,000 draws). Every candidate on the
layer's side was measured before anything was built:

- GPU timing run (`VICTORY_GPU_TIMING`, `VICTORY_D3D12_DRED`; the run itself 8 fps): the title's
  commands 25.6 ms a frame at 6,400 draws (indirect 12.9, dispatch 8.7, mesh 1.9, copies of
  aliases 1.1, draws 0.8), spread over 1,294 kinds, none above 1.34 ms a frame. Its own lists
  (preludes, the card copies' passes) are not in that sum.
- "19.2 MB sent up in 22,401 ranges" a frame is a count of changed pieces: with
  `VICTORY_SEND_OWN` they go up in some 280 runs and one scatter. Not 22,000 commands.
- Barrier groups: 521-751 a frame end an unordered access, 0-98 only begin one or name none.
  `VICTORY_GROUP_WAITS=named` would leave out the waits of at most 13 % of them.
- Indirect commands bounded by a pass of their own: 153 a frame in the timing run, 8-18 in the
  release bench (city-base1); the rest are batched (`VICTORY_INDIRECT_BATCH=2`).
- The sweep: 31 of 88,127 samples of all threads in the city profile (0.03 %).
- Card memory waits (`host::mapped`): 0.4 % of samples, a rare tail.

What is left is the title's own work as translated: the next lever for the card is the
translated code itself (its per-load guards, lowerings and loops), across many programs, which
wants a study of its own (the cost by kind of translated operation, then the dearest ones).

## The translated code on the card: a census against card time (2026-11-30)

`victory translate` over the title's files with `VICTORY_SHADER_CENSUS` and the play settings that
change translations (raw constants, early depth, host waves of 32, a view limit of 999,999):
25,776 programs, 8,765 of them mesh programs; 23,060 are wave64 programs, which the host's 32-lane
waves run as lowered. Joined by hash with the GPU timing run's card time per pipeline (the top 60,
16.5 ms a frame), each pipeline's time split by its programs' host instructions by kind:

arith 7.2 ms, select 1.9, math calls 1.8, bitcast 1.6, extract 1.1, buffer loads 0.8, phi 0.6,
cast 0.2; what the layer adds is small: clamps 0.15, guard selects 0.13, loop counters 0.04.

The dearest are the title's own mesh and pixel programs for skinned and foliage props, vehicles
and shadow cascades, all wave64: MSNC_VS_PropFoliageSkinDeferred 5,484 console instructions ->
13,834 host (1.45 ms a frame with its pixel program), PS_VehicleLiveryOffDetailMapsOffDeferred
5,115 -> 15,451 (3,748 selects), MSNC_VS_CascadeShadows_drawskinnedTexture 2,947 -> 7,323.

The growth is in the translation itself (2.5-3 times the console's instructions), across every
program, not in guards. Instruction counts do not say what the driver's compiler leaves of it on
the card: the next step there is a GPU profile that sees inside shaders (NVIDIA Nsight Graphics'
GPU trace of the dearest pipelines), to tell which translated forms cost the card time before
changing any.

## The card is not the city's limit after all (2026-11-30, Nsight GPU Trace and a barrier test)

Nsight Graphics 2026.4 GPU Trace at the city save (`play-foxhound.ps1 -GpuTraceAfterMs`, three
frames, clocks at base, real-time shader profiler; the PC's performance counters allowed for
all users): card frame times 44.9, 24.0, 42.5 ms; over the counted window (29.7 ms) the 3D front
end was active 13.7 %, compute 15.4 %, shaders issued 4.3 % of peak, warps active some 7.6 % of
the slots. The PC's memory was 97.4 % in use (30.8 of 31.7 GB).

Barrier test (diagnostics, city save, bar-off against bar-groups with `VICTORY_BARRIER_TEST=groups`,
the title's barrier-group waits left out, picture wrong): 23.6 fps both, 42.4 ms both, the card
92 and 90 % "busy". The waits cost no frame time: the card waits for work, it does not run late.
("Card busy" in the bench is our own count of time with something of ours queued, not the card
working.)

So the city's 42 ms are the CPU's: the list threads' translation (some 260-280 ms of work a frame
on 8 threads of an 8-core Ryzen 7 9700X that also runs the title's threads), the submitting
thread's 30 ms, and the PC's memory full (600-950 pages a second). Next: the per-draw work of the
list threads (`State::bind`, 54 % of their samples in the city profile; `mirror_inner` 12 %,
`make_twinned` 8 %, `shadow::lookup` 8 %).

## Copies found by address: a wider remembered answer (2026-11-30)

At the city save the list threads asked `shadow::lookup` some 5.4 million times a second, 38 %
of them (2.0 million) answered from the maps under their locks; the map of buffers changed only
21 to 74 times a second. Each thread remembered 1,024 answers, fewer than a frame's draws name,
and never remembered windows of title memory outside buffer objects (`LOOSE`).

`VICTORY_QUICK_FIND_WIDE` (on; `=0`: as before): 8,192 answers a thread, and answers out of
`LOOSE` remembered too, valid while `LOOSE_CHANGED` (bumped at every insert, and by what lets a
window go before it looks at who holds it, with a fence paired with the one in `found`) and
`BUFFERS_CHANGED` are as they were, and while the ask's `any` is the same. A remembered window
is noted used and asked as `loose` notes it (`note_loose`), so letting go of idle windows sees
the same as before.

Release, city save, alternated: qw-off 23.1 fps 43.3 ms, qw-on 23.3 / 43.0, qw-on2 23.3 / 42.9;
the submitting thread 32.6-33.0 ms in all three. Diagnostics: answered from the maps 0.82-0.97
million a second (22 %) against 2.0 million (38 %). Small, in the direction both times: the list
threads are not the frame's wall (see "Driving: what holds the frame"); this frees processor
time they share with the title and the submitting thread.

Looked at again for the submitting thread (city profile): 17 % of its samples wait for the
guards' lock in `watch::writes` while it and the refresh workers hold it some 5 %; the title's
threads spend about a third of a processor in `watch::install::on_write` (write faults on
guarded blocks). The idea that would pay stays the one in "Where the submitting thread's time
goes": a block the title writes every frame taken once per frame, not at every asking.
Comparing such blocks with a copy of their bytes instead of guarding them misses a title write
of the bytes a landing wrote back meanwhile, unless landings keep that copy too.

## Guarded memory asked once per submission, on the asking thread (2026-11-30)

A submission asks the kernel once about every write-watched range its copies refresh
(`watch::once`), and the refreshes answer from the journal; guarded view memory was left out
(`Shadow::asked_ahead` is false for it), so each refresh worker asked the guards for its range
under their one lock. `VICTORY_GUARD_ONCE` (on; `=0`: as before) takes those ranges in the same
asking, the ranges that touch as one, on one thread (`watch::guard_once`), and lets the answers
stand until the asking ends, as for write-watched memory: what the title writes after the asking
is the next submission's, and after a wait for flights the asking is made again, guarded memory
with it (`settle_stale`). `VICTORY_ASK_FIRST` (now on; `=0`: as before) makes that asking on the
thread kept for it, beside the submission's planning (`watch::ask_first_with`); the submission
waits for it where it asked before. Test: `the_one_asking_takes_guarded_views_and_misses_no_write`.

Diagnostics, city save, per frame: waiting for the guards' lock 0.9-1.3 ms against 23-33 ms;
changing protections 15-17 ms either way (514-534 blocks made read-only); refreshes 8 ms
against 14-17.

Release, city save (fps / submitting thread ms / preparing ms):

| Run | Setting | Fps | Submit | Preparing |
|---|---|---|---|---|
| go-off1 / go-off2 / af-off1 / af-off2 | as before | 23.5 / 23.3 / 23.0 / 23.4 | 30.1 / 32.8 / 33.0 / 29.7 | 28.7 / 31.4 / 31.2 / 27.9 |
| go-on1 / go-on2 / af-go3 | guard once | 23.3 / 23.9 / 23.6 | 30.8 / 31.7 / 28.5 | 29.9 / 29.6 / 26.3 |
| af-both1 / af-both2 | guard once + ask first | 23.7 / 23.6 | 29.5 / 28.2 | 26.8 / 25.6 |

About +1.5 % fps, 2-3 ms off the submitting thread; screenshots alike (bench-go-*-30.png,
bench-af-*-30.png); no errors but the Streamline start-up line every run has. The protections
themselves (some 520 blocks a frame, 30 microseconds each) are what is left of the guards' cost:
fewer of them is the next lever there (blocks the title writes every frame).

`VICTORY_GUARD_HOT` measured again on top of it (blocks the title writes again and again left
open, copied at each submission's asking now rather than at each of some 40 a frame): 20 ms 23.4
and 23.3 fps against 23.4 and 23.5; 60 ms 21.8 (copies 8.0 ms against 5.0). Left off.

What the frame waits for now (diagnostics, timelines tl-now at 140 and 170 s, 32 frames, 39.9 ms
on average; the chain each present came out of, summed by cause): the title's own code on its
threads 16.4 ms a frame, the longest list calls (one list translated by one thread) some 6 ms,
landings 3-5 ms, `VirtualProtect` and `VirtualQuery` 3.3 ms, threads woken and not running yet
2.3 ms, the card running submissions 2.0 ms. The submitting thread is no longer the wall it was
(28-31 ms of a 42 ms frame); the title's code is the largest part of the chain, and it shares an
8-core processor with eight translating threads, the refresh workers and DirectStorage's.
Fewer translating threads to leave it more processor (`VICTORY_THIN_THREADS=6`, release, city,
alternated): 23.7 and 23.4 fps against 23.5 and 23.7 with eight. No change; left at eight.

## The copy-back while driving (2026-11-30, the player's drive 063314)

A drive through the city on the new defaults: 13-23 fps, 18.6 on average at 8,000-12,400 draws,
as before. The frame line's "copying back" (6-10 ms a frame) is the relay's landing thread,
beside the submitting thread, not the submitting thread's own time: per frame it landed 17-18
flights in 12-13 landings, 16.5-18.4 ms in all, and waited 29-41 ms for the card with nothing to
land. Of the landing, "read-backs and lists" (what is done before the title is told the card is
done: texture read-backs, the card steps' end, the lists' tables given back) 6-7 ms driving,
some 2.3 ms standing in the city. What grows with speed is what the submitting thread prepares:
copies 61-73 MB a frame slow, 95-123 MB fast, preparing 29-31 ms against 39-47.

`VICTORY_RELEASE_RUNS` (on; `=0`: as before): a list's dynamic slots given back by runs of slots
side by side, one `release_dynamic` (the heaps' lock and the slots' lock) per run, not per table
(`draw::slot_runs`, test `tables_side_by_side_go_back_as_one_and_no_slot_is_lost`). Standing in
the city it changes nothing measurable: release 23.7 fps both, landing 10-11 ms either way. Kept
on: the same slots go back in fewer calls, and driving gives back three times as many.

## What grows driving: the guards' asking (2026-11-30, drive 065531)

The second drive on the new defaults (release): at matched draws the same as the first (7-9k
draws 18.5 against 20.0 fps, 9-11k 17.8 against 18.1); outside the city 27-32 fps. The submitting
thread's preparing (its own line, "preparing per frame"): driving 38-48 ms, of it the wait for
the asking 10-15 ms (bench standing 8-10; before `VICTORY_GUARD_ONCE` 3.4 there, with refreshes
17 ms where they are 8-9 now: the guards' work moved, it did not shrink), the lists' steps 14-18
(refreshes 9-13), copies in the card's memory 4-7. The card idle 16 ms a frame behind it.

Profile of the asking thread (profile-ask, city save, diagnostics): busy 24 % of the run; the
guards 15 % (`cover`, the other views of written blocks made read-only again, 9 %; the guarded
view itself 2.2 %), the kernel's write watch 7.5 %. Tried: joining the other views' changes of
protection into runs (`VICTORY_ALIAS_RUNS`, a `VirtualQuery` look then one call a run): 40,640
blocks needed 38,453 calls, the other views of written blocks lie apart, and the asking took the
same 8.4-9 ms. Taken out again.

The refreshes (profile-ask, the submitting thread): 24 % of its samples in `shadow::wide`, half
its own share of the copies, half waiting for the last worker; the workers busy 9 % each. Long
runs are cut into 256 KiB parts already (`take_all`). `VICTORY_REFRESH_FEW=0` (the "nothing new"
checks on the workers rather than the submitting thread): 22.9 and 22.7 fps against 23.4 and
23.4. Left at 256.

So a written block costs a fault on the title's view of it and a change of protection on ours
(some 330 other views a frame standing in the city, more driving); fewer of them needs fewer
blocks guarded, not cheaper guarding.

## Pages the title writes with what they held (2026-11-30, the redesign's first step)

Measured (diagnostics, `VICTORY_HOT_STATS=1`, city save, run hot-stats; new: `watch::SHADER`, the
blocks a copy shaders write holds, from `Shadow::mark_shader_written` and `keep_stores`):
guarded blocks written again frame after frame 236-303, of them 204-259 (86 %) in memory no copy
shaders write; of all blocks found written 1,100-1,425 a frame, 573-684 such. Those found written
again, compared with their bytes when last found written: 98 % of their 4 KiB pages the same,
86 % of the blocks the same whole. The title writes what is there.

`VICTORY_SAME_SKIP` (on; `=0`: as before): a refresh of a copy in the card's memory that no
shader writes (`!written && !stores_kept`) compares the pages it held before with title memory,
4 KiB at a time, and copies and sends up only those that differ (`Shadow::take_same`, as
`take_landed` does for landings). Exact where `VICTORY_SEND_CHANGED` was not: the card's side of
such a copy is written only from its CPU side (every write on the card, shaders', card steps',
placed copies', goes through `gpu_writes`, which marks the copy), so a page the CPU's side holds
as title memory has it is on the card, or queued to go. The copies in PC memory are left as they
are: there the copy is what the card reads, and copying the same bytes changes nothing (a
compare reads as much as the copy does). Tests: `a_page_written_with_what_it_held_goes_up_no_more`,
and every test with it on (`only_what_differs_goes_up` now declares its shader write).

City save, release: 1.6-1.7 MB a frame found the same and not sent, about 0.2 MB sent (the line
first said 8.0-8.6 and 0.9-1.0: it was in the frame line's five-second part, which divides five
seconds of counts by one second's frames; now `host::stage_lines`, every second); copies in the
card's memory 4.8-5.0 ms against 5.3-5.4; fps 23.1 / 23.6 against 23.5 / 23.8 (no change
standing); the picture the same, no errors. On for the drive, where what is sent grows.

## The rework of the submitting thread, stage 1: uploads over the copy queue (2026-11-30)

Asked for in stages, each behind its own switch with its ms in the log: 1. uploads to the card
over the copy queue from a ring of upload buffers; 2. dirty memory tracked ahead of time; 3. the
command preparation on several threads.

What was there: each submission's bytes for copies in the card's memory are taken out of their
CPU sides into memory of its own (`send::take`, on several threads already, the buffers kept and
used again: the ring), and the drawing queue copies them up. `VICTORY_UPLOAD_QUEUE` (off) sends
that memory over the copy queue into card memory first, the drawing queue waiting on the card.
`VICTORY_STAGE1=1` turns that on for uploads of 1 MiB or more (`upq::stage1`), and the log's
"stage 1" line, every second, on or off, has its ms: finding what changed, taking it, recording
and sending the list, and what went over the copy queue. Timeline tl-now (before it): what
changed 0.2 ms a frame, taken 2.4-2.8, the list 2.0, the step 5.8-6.3 in all.

City save, release, alternated: off 22.8 / 24.0 fps, on 23.9 / 23.7; some 27 uploads a frame over
the copy queue, no fallbacks, no errors, the picture the same. Off by default; `PLAY_STAGE1.cmd`
is `PLAY_FRAMEGEN.cmd 0` with it on, for a drive (`play-foxhound.ps1` now lets `VICTORY_STAGE1-3`
through its clearing of the window's switches: the first such drive ran with it off).

The player's drives, release, the same busy route, by draws a frame (fps, preparing ms):
204158 off: 5-7k 22.3 / 33.0, 7-9k 20.0 / 34.8, 9-11k 18.0 / 38.3, 11-14k 15.3 / 39.6;
204716 on: 21.1 / 34.8, 18.4 / 37.5, 16.7 / 42.2, 15.1 / 47.0. Stage 1's own time 5.5 ms a frame
against 4.3 (the copy queue's list on the submitting thread), no fallbacks, no errors. It frees the
card, which is not what holds the frame: a loss of 1-1.5 fps. Left off.

## Stage 2: dirty memory taken ahead of time (2026-11-30)

`VICTORY_STAGE2=1` (off unless given; `PLAY_STAGE2.cmd`): the guarded pieces of the last eight
askings (`watch::RECENT`) are taken again on the asking thread when a submission's copies are
taken (`watch::pre_guard_soon`, at "submit: copies in the card's memory"), so the next asking finds
less written. Taking guarded memory at any time is what `writes` does: notes under a newer number,
copied (again) by whoever finds them. Test `memory_taken_early_is_noted_and_guarded_again`. The
log's "stage 2" line, every second, on or off: the submissions' wait for their askings, the early
takings' ms, ranges and blocks found written.

City save, release, alternated: the wait for the askings 8.74 / 7.54 ms a frame off, 6.36 / 7.20 on;
the early takings 3.5 ms a frame on the asking thread, some 515 blocks found written; submitting
thread 32.2 / 29.9 ms off, 29.3 / 29.3 on; fps 23.4 / 23.7 off, 23.4 / 23.5 on; no errors, the
picture the same. Left off until a drive says.

The player's drive with it on (211123) against 204158 off, the same busy route, by draws a frame:
fps 7-9k 21.2 against 20.0, 9-11k 16.9 against 18.0, 11-14k 14.4 against 15.3; the wait for the
askings (the preparing line's "asking") 12.5 / 12.7 / 15.1 ms against 10.5 / 12.7 / 12.9. The early
takings ran 8 ms a frame (some 570 blocks) on the asking thread, ahead of the next submission's
asking in the same line of jobs, and a block guarded early and written again faults again: driving,
the work grew and the asking was later. Left off.

## Standing still: what the frame is made of, and two switches measured (2026-11-30, night)

The critical chain of 30 city frames (timelines tl-now, 42.5 ms on average), parsed frame by frame:
the title's own code 16.5 ms, threads woken and not running 2.3, landing and telling the title
about 3.5 in all, the card running submissions 1.8, `VirtualProtect` 1.7, `VirtualQuery` 1.65, a
long list call 1.2, and many smaller pieces. No one piece of ours is worth more than ~2 ms.

`VirtualQuery` on the title's threads: 100-140 calls a frame, 35-40 ms summed over its threads,
some 0.35 ms each (the address space's lock, which every change of protection holds). Most come
from the title's own code through KERNEL32 (the fault handler is some 2 % of the title threads'
samples); on the chain 1.65 ms. Answering the title's queries from our own books would take that
off; not done.

`VICTORY_SUBMIT_FRAMES=2` (with `VICTORY_SUBMIT_DEPTH=128`): the title two presents ahead of the
submitting thread rather than one. Busy driving left that thread idle 15-20 ms a frame while the
title waited 10-15 ms at presents. Standing, release, three pairs: median fps 23.6 / 23.6 / 23.7
against 22.5 / 23.6 / 23.4; frame pacing alike (median frame 41-43 ms, 14-24 % over 50 ms both).
One frame more of input lag. Opt-in, `PLAY_AHEAD.cmd`, for a busy drive.

High priority for the game process (`VICTORY_PROCESS_PRIORITY=high`, now set by the game itself;
the extreme modes raised it from outside): average fps over the world window (`pacing.ps1`)
29.0 / 25.9 / 26.8 / 26.5 against 24.1 / 27.0 / 25.9 / 25.2 / 25.7, frames over 100 ms 3 / 12 / 4 / 7
against 5 / 7 / 4 / 6 / 10, no errors. About +1.4 fps on average, never fewer: the launcher's
default from now on (`play-foxhound.ps1`; `VICTORY_PROCESS_PRIORITY=above`: as before).

Bench lines: `ERROR streamline ... getRefreshRate ... not a valid window` (some 200) come at the
bench's closing of the window, not in play.

Then (2026-11-30, evening): a drive in heavy city traffic on it, 13-23 fps (15-16 at 9-14k draws),
the submitting thread working 46-55 ms a frame, its asking 13-15 ms, refreshes 12-15; 9 MB a frame
left unsent. `VICTORY_GUARD_HOT` now only for blocks no copy shaders write holds at any view of
their page (`watch::shaders_may_write_page`); measured again, 30 ms: 23.7 / 22.8 fps against
22.9 / 23.6, 100 ms 23.3 with refreshes 11.4 against 9.0. Still off. A frame-rate cap of 24 at
the bench spot (which runs just under it): median frame 44.5 ms against 35.9, frames over 50 ms
24 % against 13 %; not a way to steady frames while the busiest views run under the cap.

Waits for new memory to be resident (`host::resident`): 11,000 in a bench run, 5 s, the longest
136-536 ms, nearly all in the seconds the city loads; some 0.25 ms a frame standing in the city
afterwards.

User drives, 2026-12-01 (release, mode 0, High priority now the launcher default). Default line:
120 s in the world, 20.5 fps average (24.0 at 3-6.5k draws, 20.9 at 6.5-8.5k, 17.8 above 8.5k),
39 % of frames over 50 ms, 91 over 100 ms; earlier drives at that load had a median of 17-18.
`PLAY_AHEAD.cmd` (`VICTORY_SUBMIT_FRAMES=2`, depth 128), 109 s: 20.4 fps average but lower at the
same load (22.3 at 3-6.5k, 18.6 at 6.5-8.5k), 39 % over 50 ms, 54 over 100 ms. No fps gain
in busy scenes, one more frame of lag; fewer long spikes in one drive only. Stays opt-in.
