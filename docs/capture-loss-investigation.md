# Capture loss in the ROM-RAM serial captures: investigation

Date: 2026-11-19; revision 1 (Sol 6.2 review S1–S9, section 9) revision 2 (S10–S14 and log compatibility with the MM0a evaluator, section 10) the same day, revision 3 (S15–S19 and the install gate, section 11) revision 4 (S20–S24, section 12) revision 5, a deliberate simplification (S25–S31, section 14), and revision 6, the final one (S32–S38, section 16), on 2026-11-20. Read-only investigation. No installed script, pack or run-trial.sh was changed, and the phone was not used. On gekko, the only writes are in the new directory `/mnt/ssd/capture-loss` (the parser driver and its cross-check, section 7.1). In the dumps below, digit runs of 7 or more are masked (`#`).

## 1. Verdict

* **Where the bytes go missing: after the phone's `write()` to `/dev/ttyGS0` accepted them, and before the capture's `BaseStream.Read` returned them.** The capture script's own path is not involved: it reads raw bytes, with no decoding, no CR/LF handling and no Add-Content, and the file has no CR bytes and no duplicated text.
* **What a hole looks like.** In 7 captures, 23 holes can be sized exactly with an unambiguous, unconditional cut: each loses 512, 1024 or 1536 bytes and starts at a multiple of 512 bytes from the start of its open's device stream. 31 have an exact size in all (512–2560 bytes), and all of them sit on that grid at the reported cut. Holes without a verified contiguous reference (17, plus 1 lower bound) can't be sized (sections 2 and 3).
* **When holes happen.** Only while the phone flushes a backlog at full speed: the cached-log replay right after READY, and the replay after each reopen.
  * In r7 there are 16 holes inside opens. The file-level check sees only 5 runs (34 seqs), because later replays repaired 12 of the holes.
  * Across 101 captures, 69 have a hole in the first 300 KB.
* **Leading hypothesis (not proven).** The PC side does not read fast enough during those bursts.
  * `usbser.sys` (in-box, 10.0.26100.9974) is reported to drop CDC data when its receive queue is full. The capture used .NET's default queue request of 4096. The PowerShell loop costs 0.4–2.4 ms per read, with 35–60 ms first-call stalls.
  * The holes fit this: they occur during bursts, three r7 holes come before any PC port abort, and the light post-PROBE loop also loses data in replay bursts.
  * **The phone side is not excluded.**
    * romram's zero counters (`cache_dropped=0 kmsg_lost=0`, `sent == cache` after READY) only establish accounting up to `write()` acceptance.
    * In u_serial, bytes already accepted can still be lost silently. A request that `usb_ep_queue()` rejects has already been taken out of the FIFO and is logged only at pr_debug. An `-ESHUTDOWN` completion is logged only at debug level. TTY teardown and DTR/reopen races are further paths.
    * All r7 holes inside opens sit mid-burst with the link up, which makes teardown paths unlikely but does not rule them out.
  * Section 7.2 proposes a test that localizes the loss layer by layer.
* **PC port aborts are not the cause.** r7 has 5 aborts and 5 file-level gaps, but that is a coincidence. Three of the gaps are earlier in the file than the first abort. The aborts are the USB link dropping in deep sleep; each one starts a replay burst after the reopen.
* **The fix is a patch, not installed:** `capture-loss-romram-capture.patch`, plus `capture-loss-ready-capture.patch` for the READY-only variant (revision 6, section 6). It is installed only through the procedure in sections 14 and 16, never in place. It:
  * requests a large driver queue on every open;
  * reads with O(read) work per read and keeps reading during the PROBE→START delay;
  * never writes READY, PROBE or START twice. After a write that threw, it advances only on the phone's own acceptance record, and otherwise fails the handshake for that boot, so the trial becomes a capture failure, not a hang;
  * sends PROBE only after the complete snapshot record (through its newline), START at least 200 ms after PROBE's write returned, and DONE only after START's acceptance record;
  * makes a failed handshake visible: a READY-only capture whose READY send threw exits 3, and the ROM-RAM capture names the failure in its last line;
  * drains the queued tail at shutdown;
  * cleans up dropped ports with logged failures;
  * logs per-open timing, the driver's reported queue size and error deltas;
  * exits 2 on output-file errors.

  Unchanged: handshake frames, file names and every log line the old scripts wrote, byte for byte (section 6.1 gives the grammar). New information goes only on lines that start with `capx: `. Whether the patch removes the loss can only be shown on the phone (section 7.3).

## 2. Evidence: int16-sleepu-r7

`serial-ready.bin` is 14 928 363 bytes: 19 724 kernel frames, seq 0..16043, and 0 CR bytes.

**Across the file** (set coverage, as `mm0a-eval.py` counts): 34 seqs missing in 5 runs.

**Per open** (`continuity.py`): the file splits into 5 device streams. Each later stream starts at romram's gap newline, followed by the cache replay from the last compaction point. Inside an open, kernel seqs must be consecutive. There are **16 holes inside opens**; 12 of them were repaired by a later replay, so a set-coverage count hides them.

**How holes are sized (revision 2).** A hole is sized only against a reference span that is verified contiguous: the records from the spliced one to the next one must be consecutive kernel seqs inside a single open of the reference. The reference is:
* for a hole inside a replay, the earlier pass of the same capture, because romram replays the identical cache bytes;
* otherwise, another capture whose records there carry the same seq numbers and text.

Unnumbered lines inside the span can't be verified. Every open's start boundary and tail is reported as checked or unknown (section 3).

| open (file range) | hole (missing seq) | cut at open offset | lost | reference |
|---|---|---|---|---|
| 0 (0..6 918 903): READY replay + live | 189–203 | 16 384 (32 × 512) or 1 byte earlier: the cut is ambiguous | 1 024 exact | int16-sleepu-r2 (verified contiguous) |
| 0 | 319–324 | unknown | unknown | none: r2's seqs 318–325 are different records |
| 0 | 517–522 | unknown | unknown | none verified |
| 1 (…9 265 956): replay of 6905..7911 | 7021 | 72 704 (142 × 512) | 512 exact | earlier pass |
| 1 | 7093–7096 | 88 064 (172 × 512) | 1 024 exact | earlier pass |
| 1 | 7177–7185 | 145 920 (285 × 512) | 1 024 exact | earlier pass |
| 2 (…11 301 383): replay of 10017..10353 | 10167–10172 | 125 952 (246 × 512) | 1 024 exact | earlier pass |
| 2 | 10232–10240 | 162 816 (318 × 512) | 1 024 exact | earlier pass |
| 2 | 10335–10357 | 251 904 (492 × 512, counting the two earlier 1 024-byte holes of this open) | ≥ 1 371 (reference ends at seq 10353) | earlier pass (partial) |
| 2 | 10477–10479 | unknown | unknown | none |
| 3 (…14 004 561): replay of 11466..13109 | 11748–11751, 12014–12018, 12407–12420, 12585, 12632–12636 | 196 608, 317 952, 502 784, 596 992, 619 520 (all × 512) | 1 024 exact each | earlier pass |
| 4 (…end): replay of 14703..15507 | 15139–15140 | 323 072 (631 × 512) | 1 536 exact | earlier pass |

The 5 file-level runs are holes 189–203, 319–324 and 517–522 (open 0), and 10354–10357 and 10477–10479 (open 2). Every other hole above was repaired by a later replay.

**Revision 2 corrections:**
* The offset of hole 10335–10357 was 249 856 in revision 1, which left out the two earlier holes in the same open. The device-stream offset is 251 904, still on the 512-byte grid.
* Hole 189–203 has two cuts that explain its tail equally (bytes 16 383 and 16 384), so its size is exact but its offset is ambiguous by one byte.

**Correction to the first version:** its sizes for holes 2 and 3 (≈1 150 and ≈1 090) and its claim that "every hole" is packet-aligned were wrong. `holes.py` aligned captures by seq number, and in int16-sleepu-r2 those seq numbers are different records. `holes.py` also took the first copy of each seq, which is wrong after a replay. It is withdrawn and replaced by `continuity.py`. Hole 2 at file offset 31 126 is not known to be packet-aligned; its size is unknown.

Splice at r7's first hole (seq 188 is cut after `Boot `, and the stream resumes inside seq 203):

```
00003fe0  69 61 74 69 6f 6e 20 69 6e 20 53 59 53 5f 49 44  |iation in SYS_ID|
00003ff0  5f 50 46 52 30 5f 45 4c 31 2e 20 42 6f 6f 74 20  |_PFR0_EL1. Boot |
00004000  67 72 6f 75 70 73 3a 20 31 3a 7b 20 73 70 61 6e  |groups: 1:{ span|  <-- cut (open offset 16384)
```

Splice inside the open-1 replay (seq 7176 is cut after `s`, and the stream resumes inside seq 7185 at `ld be fixed…`). The same bytes appear complete in open 0:

```
006bc6d0  6d 65 2f 52 41 44 49 4f 0a 31 31 2c 37 31 37 36  |me/RADIO.11,7176|
006bc6e0  2c 23 23 23 23 23 23 23 23 2c 2d 3b 6d 69 66 3a  |,########,-;mif:|
006bc6f0  20 63 62 64 3a 20 73 6c 64 20 62 65 20 66 69 78  | cbd: sld be fix|  <-- cut at 0x6bc6f7 (open offset 145920)
```

**PC timeline** (capture.log):
* COM7 opened at 25.5 s.
* READY sent at 26.4 s.
* PROBE+START at 26.9 s. This line is printed only after `probe remains held` arrived, at file offset ~157 KB, so the open-0 holes at 16–46 KB happened before any abort.
* The 5 `Read … aborted` lines come after that, and they carry no timestamps; revision 1 logs every open and drop with its time.

## 3. Other captures

`continuity.py` (revision 2) with a verified sibling reference, or with the earlier pass for replays. The counts below are the tool's own output.

| capture | holes inside opens | sized: open offset / lost (all ≡ 0 mod 512) | unknown |
|---|---|---|---|
| int16-sleepu-r7 (5 opens, ref r2) | 16 | 11 exact (table in section 2); 16 384 / 1 024 ambiguous cut; 1 lower bound | 3 |
| int16-sleepu-r3 (4 opens, ref r2) | 8 | 16 384, 129 024, 163 840, 201 216 / 1 024 exact | 4 |
| int16-sleepu (ref r2) | 4 | 16 384 / 1 536 and 32 256 / 1 024 exact; 58 880 / 1 536 conditional | 1 |
| shub-s2-r15 (ref r16) | 6 | 14 336, 30 720, 46 592 / 1 536 exact; 71 168 / 1 024 ambiguous cut | 2 |
| shub-s2-r17 (ref r16) | 5 | 16 384 / 1 024 exact; 45 056 / 1 536 and 98 304 / 1 024 conditional | 2 |
| bt-hal-r2 (ref bt-hal-r2-efs) | 7 | 14 336 / 1 536 exact; 45 568 and 61 440 / 1 024 conditional | 4 |
| sleep3-r3 (ref r4) | 3 | 31 232 / 1 536 exact; 126 976 / 2 560 ambiguous cut | 1 |

**Totals** over these 7 captures, 49 holes inside opens:
* 23 are exact with an unambiguous, unconditional cut (r7 11, the others 12): 1 × 512, 15 × 1024 and 7 × 1536 bytes, each starting at an open offset ≡ 0 mod 512.
* 5 have an exact size but a conditional offset, because an earlier hole in the same open is unsized.
* 3 have an exact size but an ambiguous cut.
* 1 has a lower bound only, and 17 are unknown.
* **All 31 exactly sized holes are ≡ 0 mod 512 at the reported cut.**
* No boundary gaps or truncated tails were found in these captures. r7 has 4 unverified open tails and 4 unverifiable replay starts, which are reported as unknown rather than clean.

**Correction to revision 1:** revision 1 said 25 and 33. Its tool, run on the same captures, had in fact labelled 23 unambiguous and 31 exact, so the doc miscounted. Revision 1's tool also accepted references that were not contiguous: Sol's fixture `review-incomplete-reference.bin` got a false "exact" size. It also missed loss at a replay boundary: `review-loss-with-replay.bin` came out clean. Both fixtures are now regression cases. With the contiguity rule the real captures' counts stay at 23 and 31.

**File-level survey (set coverage, 101 captures):**
* 24 have no missing seq.
* 69 have a hole in the first 300 KB.
* 8 have holes only later. Of those 8, v15b, v17a and v21a have phone-reported `cache_dropped` of 5–10 MB: phone-side loss that romram counts. modem-m0-r8 is in the same class (4–14 MB) but also has early holes.
* The READY-only captures, which use a lighter loop, lose data less often: 3 of 7.

## 4. Root cause: what is established and what is not

**Established:**

* **romram's accounting up to `write()`** (build-60, `romram-cache.h`, `romram-handshake.h`, `ufs_forward()`). It writes to `/dev/ttyGS0` in raw mode with `O_NONBLOCK`. It advances `history_sent` by the count `write()` returns and retries on EAGAIN. `history_compact()` drops only bytes already sent. A reopen replays the cache with a gap newline. All 28 r7 heartbeats show `cache_dropped=0 kmsg_lost=0`, and every one after READY shows `sent == cache`.
* **The shape of the loss.** Whole 512-byte packets, at packet boundaries of the open's stream, during high-rate bursts with the link up. u_serial sends one maxpacket (512-byte) request at a time when backlogged (`gs_start_tx`, `in->maxpacket`, `QUEUE_SIZE 16`, 8 KiB FIFO). So a hole is one or more whole device requests, or the host-side equivalent.
* **The reader is slow and uses the smallest queue.** `bench-loop.ps1` on r7's first 157 KB: the old pre-PROBE loop body averages 0.87 ms per 512-byte read (0.6 MB/s) and 2.4 ms per 4 KiB read (1.5 MB/s), with stalls up to 62 ms. The queue request is .NET's default 4096. The phone drains its backlog 64 writes per pass (each up to the 8 KiB FIFO) with 2 ms sleeps, which is several MB/s.

**Not established**, with the candidate loss points (u_serial and udc core at r7's kernel 84cdfb40d; u_serial.c is unchanged up to the int16 HEAD e98ad47f0):

1. **Host: the `usbser.sys` receive queue overflows and drops data.** This fits the burst correlation and the field reports ([MS Q&A](https://learn.microsoft.com/en-us/answers/questions/1650580/is-there-a-bug-in-usbser-sys-in-windows-10), [OSR](https://community.osr.com/t/about-supposed-bug-in-usbser-sys-with-cdc-devices-on-some-microcontrollers/59965), [ST](https://community.st.com/stm32-mcus-embedded-software-32/usb-to-serial-data-loss-on-stm32f777bit6-works-fine-on-windows7-randomly-loses-data-on-windows10-44166), [TI: SetupComm dwInQueue](https://e2e.ti.com/support/microcontrollers/arm-based-microcontrollers-group/arm-based-microcontrollers/f/908/t/523293), [SEGGER](https://kb.segger.com/CDC)). These reports are anecdotal; Microsoft has not confirmed the behaviour. Windows treats the requested queue size only as a recommendation, and the effective size is unknown.
2. **Device: `gs_start_tx()` takes up to 512 bytes out of the FIFO and adds them to `icount.tx` (u_serial.c:262) before `usb_ep_queue()` returns (:279).** On a non-zero return the request goes back to the pool, the data is gone, and only `pr_debug` logs it. dwc3 rejects a queue for a disabled endpoint or an already-queued request; neither is expected mid-burst, but it is not excluded.
3. **Device: a request completed with `-ESHUTDOWN` (disconnect) is only `pr_vdebug` (:487).** A completion with any other error is `pr_warn`, and none appears in r7. Teardown, TTY hangup on disconnect, and DTR/reopen races can lose bytes the FIFO had accepted. These only happen at link drops, not mid-burst.
4. **Device: compaction plus a disconnect.** `history_compact()` drops sent bytes once 1 MiB has been sent. Bytes still in the FIFO or in flight at a disconnect right after a compaction are then not in the cache any more and cannot be replayed. That is up to 16 KiB at r7's sizes, lost without being counted.

The holes in section 2 are all mid-burst, so points 3 and 4 do not explain them, while points 1 and 2 remain possible. Ruling out point 2 is cheap on the phone (section 7.2).

## 5. A separate class: phone-reported `cache_dropped`

In v15b, v17a, v21a and modem-m0-r8, heartbeats report `cache_dropped` of 4–14 MB: romram's 4 MiB cache overflowed while the host was not draining it. This loss is counted on the phone and is outside this patch.

## 6. Proposed fix (revision 6, not installed)

`capture-loss-romram-capture.patch` and `capture-loss-ready-capture.patch` are applied **only to new copies, as section 14 prescribes**. Their headers name the original files, so never apply them with `patch -p0` from `C:\Users\Patrick\tools`: that would rewrite the originals in place, and the M1 wrapper pins the ROM-RAM original by hash. Both scripts now keep the capture loop in a function (`Invoke-Capture` / `Invoke-ReadyCapture`) whose port, output file and queue query are passed in. Run with `-File`, the scripts behave as before. Dot-sourced, they only define the functions, so the tests drive the real loop with fake ports.

romram-capture.ps1:

* **Queue request (S2).** Each open requests a `ReadBufferSize` (`SetupComm` dwInQueue) of 4 MiB.
  * If `Open()` throws an IOException other than "does not exist", the same open sequence retries with 256 KiB and then 4096 (the old default).
  * Each step is logged as `recovery attempt rbuf=N, cause unknown`, with the message and HResult, because an `Open()` exception cannot be attributed to `SetupComm`.
  * Nothing carries over: the next open starts at 4 MiB again.
* **Handshake (S1, S10, S11).** Each frame moves from *due* to *sent* (the write returned) or *ambiguous* (the write threw, so some, all or none of it may have reached PID1), and then to *accepted* when the phone's own record arrives:

  | frame | acceptance record |
  |---|---|
  | READY | `UFS host ready; cached log forwarding enabled` |
  | PROBE | `UFS probe frame accepted` |
  | START | `ROMRAM start frame accepted` |
  | DONE | `host DONE frame accepted` |

  * **READY, PROBE and START are never written twice.** build-60's parser (`romram-handshake.h`) advances only after a complete frame and keeps a partial frame across reopens. A retry after partial delivery is therefore an invalid frame. A second READY or PROBE that PID1 already accepted is also an invalid frame, because PID1 expects the next frame. The host cannot establish zero delivery after a write exception, so it never retries an attempted frame.
  * **An ambiguous frame stops the handshake until its acceptance record arrives.** That record may come in the replay after a reopen. Without it, the capture logs `capx: handshake failed for this boot: …` and ends with probeSent=False, which `run-trial.sh` rejects as a capture failure. A frame never attempted, for example because the port went away first, is simply sent on the next open.
  * An acceptance record counts only for a frame this capture actually wrote; an earlier one is logged and ignored. Records are matched by stream position, so one occurrence is never counted twice.
  * A `UFS/ROM stage disabled` record, or a DISABLED reply at a line start, fails the handshake before START is accepted. The help text that quotes the DISABLED line mid-line does not.
  * **PROBE waits** for READY's acceptance record (since revision 6, S33; before, READY sent was enough), and for the complete snapshot record including its newline. build-60 sets `snapshot_sent` only after writing that byte, and a PROBE before it is rejected as `probe-before-snapshot-sent`.
  * **START waits for PROBE's acceptance record** (revision 6, S33). A write that returned normally may still have been short, so START is never authorized by PROBE's write alone. If READY's or PROBE's record is missing for 30 s after its write, the handshake fails for this boot. START also follows PROBE by at least 200 ms, counted from when PROBE's write returned (S16). Before revision 3 the delay was counted from the write attempt, so a slow write could shorten the real gap: a 300 ms write left 34 ms between the deliveries while the log said 336 ms. For a PROBE recovered by its acceptance record, the delay counts from that record. While START is due, reads wake every 20 ms, including after such a recovery.
  * A START recovered by its record during the shutdown drain still produces the legacy `PROBE + ROMRAM-START sent at` line, and, if `done.flag` exists, DONE is sent within the drain's 2 s bound (S17).
  * **DONE waits for START's acceptance record.** build-60 discards any bytes after START in the same parser read. DONE may be written once more after a failed write, because PID1's DONE matching tolerates a partial earlier frame (verified on the parser).
  * The trigger and record matching is reset at every open, so no partial match spans a reopen.
* **Reads continue through the 200 ms (S4).** During the PROBE→START delay, reads keep going with a 20 ms read timeout instead of the old `Start-Sleep`, so START goes out on time. Measured with a fake stream: 200–250 ms after PROBE, with more than 5 reads in between.
* **Shutdown (S4).**
  * `done.flag` is polled every 250 ms, with at most one blocking read (≤ 250 ms) in between.
  * A flag that appears in the last interval still gets its DONE at the deadline.
  * On a live port, the queued tail is then drained through the same append path, bounded to 2 s, and logged as `drain N bytes`.
  * The drain uses the same append path as the main loop, so phone records that arrive there, including DONE's acceptance, are recognised (S11).
  * On a successful early restart, PID1 calls `reboot()` before forwarding its DONE record. In the archived done-check trial, that record is in `first-return-pmsg.bin` (offset 14749) and not in the serial file. The capture therefore logs `capx: DONE acceptance record not in the serial stream (…check first-return-pmsg.bin…)`, and the run sheet must check the pmsg (section 7.3).
  * The capture still ends 25 s after DONE, as before.
* **Cleanup and timing (S3).**
  * The `BaseStream` captured right after `Open()` is used for every read and is closed explicitly in `finally`, followed by `Close()` and `Dispose()` of the port. Each step's failure is logged (`cleanup: …`) and never thrown, so the next open goes ahead.
  * **Logging (S13).** Every successful open is logged at once with its file offset (`capx: open COMn at Ts rbuf=R (bytes so far N)`), even when the first read then aborts. The first read is timed before anything else runs (`capx: first read on COMn +N ms n=K`). The synchronous queue query waits for the first idle read, so it never delays a burst; since revision 4 it also waits until START is no longer pending, so it cannot stretch the 20 ms wake cadence (S23) (`capx: driver queue on COMn: Q|unavailable (queried at Ts, first idle read)`).
* **Diagnostics (S6).**
  * `driver_rxqueue` is the queue size the driver reports (`GetCommProperties` `dwCurrentRxQueue`); 0 or an error is logged as `unavailable`.
  * `serial errors on this open: RXOver=+n …` reports per-open deltas of the `ErrorReceived` events.
  * Both are supporting evidence only. The queue request is a recommendation the driver may ignore, `CE_RXOVER` also has an EOF-character meaning, and events delivered after a close may count toward the next open.
* **Output-file errors (S8).**
  * A write, flush or close exception on `serial-ready.bin` is not treated as a serial drop: no reopen and no retry.
  * The capture stops and prints the usual `done bytes=…` line, then a last line `capture FAILED: output file error: …`, and exits **2**.
  * `run-trial.sh` (read only, lines 260–265) sets `CAPFAIL="capture script exited $CRC"` for any non-zero exit and logs `tail -1` of capture.log, so the trial is reported as `TRIAL FAILED` with that reason.
  * A startup failure, such as an output path that can't be opened, still exits 1, as before.
* **Bounded sends (S20, simplified in S25).**
  * Every handshake frame is one synchronous `Write` with the port's `WriteTimeout = 1000` ms, set at every open. This is a best effort: revision 6 (S32) found that .NET Framework does not enforce it in every case (section 16.1). There is no Flush after it: the bytes belong to the driver once `Write` returns.
  * A `TimeoutException` or any other write error is an ambiguous send, handled by the no-retry rules.
  * In the shutdown drain, DONE is sent only if at least 100 ms of the drain's 2 s budget remains, and `WriteTimeout` is lowered to what remains for that one send.
  * Every close first calls `DiscardOutBuffer` (guarded). Disposing the stream therefore has nothing left to flush, and no failure path ever calls Flush.
  * Only the capture thread touches the port.
  * Revision 4's background write tasks are gone: they stopped waiting but left the write running, and could race a second flush during cleanup.
* **Exit codes and summary line.**

  | exit | meaning | last line |
  |---|---|---|
  | 0 | completed | ROM-RAM: `done bytes=N probeSent=True\|False`; READY-only: `done bytes=N` |
  | 0 | ROM-RAM handshake failed for this boot | `capx: handshake failed for this boot: <reason>`, after `done bytes=N probeSent=False` (S15). run-trial.sh logs this last line as the capture summary, and rejects the capture through probeSent=False |
  | 1 | startup error (e.g. output path can't be opened) | PowerShell error |
  | 2 | output-file error | `capture FAILED: output file error: …` |
  | 3 | READY-only: the READY send threw (S15) | `capx: capture FAILED: the READY send threw at Ts (outcome unknown, not retried); exit 3` |
  | 2 | READY-only: the READY send threw **and** an output-file error (S24) | `capture FAILED: output file error: …`, preceded by `capx: the READY send threw at Ts (outcome unknown, not retried)`, with no exit claim. The file error takes precedence |

  The bytes received are kept in every case. Lines after `done bytes=` occur on failure paths only, because the MM0a evaluator treats any line after it as inconclusive.
* **Unchanged:** the parameters, the frames, `done.flag` handling, the output file, every old log line byte for byte (`modem-m1-run.sh` greps `PROBE + ROMRAM-START sent`), and the final `done bytes=… probeSent=…` line on success.

ready-capture.ps1 gets the same queue sequence (S2), cleanup (S3), bounded drain (S4) and file-error exit 2 (S8).
* READY is written at most once. A write that throws is not repeated (S10), and `READY sent at` then never appears, which the MM0a evaluator treats as inconclusive. Since revision 3 such a capture also **exits 3** with a final `capx: capture FAILED: the READY send threw at Ts …` line (S15). Before that, a READY delivered in full with a failing Flush could pass `run-trial.sh` with exit 0 and the bytes received afterwards.
* **This is a deliberate behaviour change, accepted by the owner on 2026-11-19.** The old script repeated READY on the next open after a failed send. After partial or full delivery, a repeat is an invalid frame, and build-60's parser then rejects every later frame of that boot. A failed capture is preferable to a phone that rejects every later frame.
* It logs a `capx: first read` line (S13).
* It logs only the requested queue size, not the driver's (S6).
* Its final line stays `done bytes=N`, with no probeSent, as `run-trial.sh` expects for READY-only captures.

### 6.1 Log grammar, before and after (for the MM0a evaluator and run sheets)

`T` is seconds with one decimal (`{0:N1}`), `N`/`G`/`D` are byte counts, `R` is a requested queue size.

**READY-only script** (old = s1b-r5 `ready-capture.ps1`). Every old line is unchanged:

| line | when |
|---|---|
| `port COMn at Ts` | port name changes |
| `port: <msg> xK (T1s..T2s)` | repeated identical open failures, flushed before an open, on a new message, and at the end |
| `open COMn at Ts (bytes so far N)` | **each successful open, exactly once** |
| `READY sent at Ts` | after the one READY write, if it returned |
| `drop at Ts after G bytes on this open (total N): <msg>` | a read failure on an open port; `<msg>` can span two lines (the .NET text ends in CR LF and a quote) |
| `done bytes=N` | last line on success |

New lines in this script, all in the `capx: ` namespace except the last:

| line | when |
|---|---|
| `capx: queue: open COMn rbuf=R failed at Ts (<msg>; HResult 0xH); recovery attempt rbuf=R2, cause unknown` | 0–2 per open sequence, before its `open` line |
| `capx: open COMn rbuf=R requested (driver queue not queried)` | right after each `open` line |
| `capx: READY send failed at Ts: outcome unknown; not retried (…)` | in place of `READY sent at` |
| `capx: first read on COMn +Nms n=K` | once per open |
| `capx: close at Ts after G bytes on this open (total N; drain D bytes)` | deadline reached on a live port (the old script printed nothing there) |
| `capx: cleanup: <BaseStream.Close\|Close\|Dispose> failed: <msg>` | cleanup failures |
| `capx: capture FAILED: the READY send threw at Ts (outcome unknown, not retried); exit 3` | last line after `done bytes=` when the READY send threw (exit 3, S15) |
| `capx: the READY send threw at Ts (outcome unknown, not retried)` | after `done bytes=`, before the output-file error line, when both happened (exit 2, S24) |
| `capture FAILED: output file error: <msg>` | after `done bytes=` on an output-file error (exit 2); `done bytes=` is then not the last line |

**ROM-RAM script** (old = installed `romram-capture.ps1`, sha256 `ca9eeb86…`). These old lines are unchanged: `port COMn at Ts`, `port: <msg>` (one per failure, not counted), `READY sent at Ts`, `PROBE + ROMRAM-START sent at Ts` (revision 1 had appended a suffix; revision 2 restores the exact line), `DONE sent at Ts` and `done bytes=N probeSent=True|False`.

New lines in this script:
* `capx: open COMn at Ts rbuf=R (bytes so far N)`, `capx: first read …`, `capx: driver queue on COMn: …`, `capx: queue: …`
* `capx: phone record: <snapshot complete … | READY/PROBE/START/DONE accepted … [before this capture wrote …: ignored] | UFS/ROM stage disabled (…)>`
* `capx: START N ms after PROBE`
* `capx: READY|PROBE|START send failed at Ts: outcome unknown; not retried …`
* `capx: DONE send failed … may be repeated once`, `capx: DONE sent at the deadline …`
* `capx: close …`, `capx: drop at Ts after G bytes on this open (total N)`, `capx: serial errors on this open: …`, `capx: cleanup: …`, `capx: diag unavailable: …`
* `capx: START N ms after PROBE` (from PROBE's write return), `capx: START recovered by its acceptance record at Ts …`, `capx: DONE sent during the drain …`
* `capx: done.flag present but DONE not sent …`, `capx: DONE acceptance record not in the serial stream …`
* `capx: handshake failed for this boot: …`: since revision 3 the last line, after `done bytes=`
* `capture FAILED: output file error: <msg>`

**Several opens.** A queue fallback never adds an `open` line. Refused attempts appear only as `capx: queue:` lines, and the open sequence produces one `open` line (and one `capx: open` line), when an attempt succeeds. A real reopen, where the port went away and came back, appears as in the old READY-only script: a `drop` line, the port-missing `port:` lines, then a new `open` line. The evaluator's "exactly one open, one drop" rule therefore still counts real opens only. Tests Q5–Q7 run the evaluator's own `capture_boundary()` on logs from the patched script: an s1b-r5-shaped run passes, the same run with a two-step queue fallback passes, and a real second open is still flagged.

**Two more constraints from the evaluator (MM0a final review S22):**
* On success, `done bytes=N` must stay the last line. Sol's replay shows that a diagnostic after it is INCONCLUSIVE.
* The `mm0a-pack` evaluator (sha256 `afd4e9d6…`) FAILs a READY-only log if **any** line contains `PROBE`, `ROMRAM-START` or `START sent`, including diagnostics. The later `/mnt/ssd/mm0a` copy (`b3910c43…`, S24) reads PROBE/START only from explicit `<FRAMES> sent at Ts` records. It also requires READY between the open and the drop, and the opened port itself reported missing after the drop.

The READY-only script's lines meet all of these: no `capx:` line in it names PROBE or START. Sol's replay (`/mnt/ssd/sol-mm0a-final/capture-contract.log`) gives the real s1b-r5 log 0 findings, the draft open line with `rbuf=` inserted `0 port opens`, and the separate rbuf line 0 findings. Revision 2 keeps the original line and puts rbuf on the separate line.

**If loss remains:** move the reader into a C# thread (`Add-Type`) with no interpreter overhead, and keep only the handshake and `done.flag` in PowerShell.

## 7. Test plan

### 7.1 Phone-free, run on this PC (PowerShell 5.1)

`capture-loss-tools\test-capture.ps1 -Script <romram> -ReadyScript <ready> -Replay <r7 serial-ready.bin> -Tmp <dir> -Python <python> -Mm0aEval "<mm0a-pack copy>;<mm0a copy>" -Mm0aHelper mm0a_boundary.py -HsModel hs_model.py` with `-Bash <bash.exe> -GateScript gate-check.sh -RunTrial run-trial.sh` ran **258 checks with 0 failures and 0 skips**; a skip counts as a failure.

The loops run unchanged against `FakePort`/`FakeStream`, revised in revision 2:
* a scripted delay longer than ReadTimeout makes the read throw `TimeoutException` at the timeout, as SerialStream does;
* a write can fail after delivering only its first k bytes to the phone side;
* `Flush()` can fail after full delivery;
* a host stall (`STALL:ms`) is separate from data delays.

Three self-checks cover these behaviours.

**Phone parser oracle (S10).**
* `hs_model.py` is a Python port of build-60's `ufs_input` / `done_input` / `disabled_input` / `ufs_fail` and the 64-byte reads of `ufs_input_poll`.
* `hs_driver.c` (on gekko, in `/mnt/ssd/capture-loss`) includes the real `romram-handshake.h` (sha256 `584d05bb…`) unchanged.
* `hs_crosscheck.py` feeds both 20 152 cases (152 targeted, 20 000 random) with **0 mismatches**. Two broken ports, one keeping bytes after START and one ignoring snapshot_sent, are each detected (1 and 57 mismatches).
* In the capture tests, the bytes each fake delivered and the moment the host had read the snapshot newline are fed to the model, which reports PID1's state.

Cases:

* Static: both scripts parse and are pure ASCII. The diagnostics type compiles, and `RxQueue` of a closed port is -1.
* Scanner: r7's real stream in 30 random chunkings finds the snapshot record on exactly the read that delivers its newline. A split at every byte position finds it once, and only after the newline. Near misses never fire, including the text without its newline and with CR. The help text quoting the DISABLED line is not a DISABLED reply.
* R1, multi-chunk burst: the output equals the r7 stream byte for byte (≈ 407 KB). The frames are READY, PROBE, START, with START 200–350 ms after PROBE and reads in between. The phone parser accepts START. Every log line is an old format or `capx:`. r7's own acceptance records arrive before this capture's frames and are ignored.
* R2, mid-stream reopen: both opens are appended byte for byte and nothing is re-sent. The dropped port's stream and port are closed and disposed.
* H1–H13, handshake with the parser oracle:
  * the normal flow;
  * PROBE failing after 0 or 7 delivered bytes: never repeated, phone not failed, probeSent=False, failure logged;
  * PROBE delivered with a failing Flush, with and without its acceptance record: START only after the record;
  * READY partial: never repeated, PROBE withheld;
  * READY delivered with a failing Flush and its record arriving in the replay: the handshake completes;
  * START partial: never repeated;
  * START with a failing Flush plus its record: probeSent=True, line printed once;
  * the snapshot text arriving before its newline: PROBE only after the newline, so the parser does not reject it;
  * DONE withheld without START's record, and sent after it, with the parser accepting it;
  * DONE failing after 6 bytes, repeated once and still accepted;
  * a deadline DONE whose record arrives in the drain, recognised.
* R5: a partial trigger split across a reopen does not fire; a full one in the new open does.
* R6, queue: a refused size steps 4 MiB → 256 KiB → 4096 within one sequence, and the next open starts at 4 MiB. A missing port never steps down. An unidentified IOException retries with a smaller size, logged with cause unknown.
* R7: the queued tail at the deadline is drained into the file, and an endless stream's drain stops within its bound.
* R8/R9: a flag in the last interval still gets DONE. A normal DONE logs the phone's acceptance record, and the capture ends DoneGrace later after the phone disconnects.
* R10, output-file error: rc 2, the last line `capture FAILED: output file error: …`, no reopen.
* R11: cleanup failures are logged, `Dispose` still runs, and the replacement open captures data.
* Revision 3 cases:
  * H14: a PROBE write that takes 300 ms before delivery. START is delivered at least 200 ms after PROBE's delivery, and the logged delay matches the delivery gap.
  * H4 window: after a recovered PROBE, START leaves 200–300 ms after the acceptance record. While START is due, consecutive reads are under 100 ms apart, so they wake every 20 ms. That second check was added after the `S16-slow-timeout-after-recovery` mutant survived the window check alone.
  * H16: START recovered in the drain still gives the legacy line, `capx: START recovered by its acceptance record`, and DONE from the drain, with the parser accepting DONE.
  * G1: run-trial.sh's own capture gate (`gate-check.sh` extracts the block read-only at run time) rejects a failed ROM-RAM handshake and logs `capx: handshake failed for this boot` as the summary.
  * Q8: READY failing after 0 or 5 bytes exits 3, and the last line names the send.
  * Q11: Sol's case, READY delivered with a failing Flush and bytes following. The bytes are kept, READY is not repeated, the exit is 3, and the gate rejects the capture. A control shows the same bytes with exit 0 would pass the gate.

  Run against the revision-2 scripts, the revision-3 suite fails 15 checks, reproducing each R3 finding. H4's window check was added after H4 had passed there: the 250 ms read timeout masked the missing anchor.
* Revision 4 cases:
  * H17: a DONE write that blocks for 5 s in the drain, with a 3 s send bound. The capture still ends within the drain's budget (3.1–3.3 s after a 1 s deadline) and reports the send as failed.
  * H18: a PROBE write that blocks for 3 s is abandoned after 1 s, treated as ambiguous and never repeated.
  * Q13: the same for READY in the READY-only script, with exit 3.
  * H4b: the recovered-PROBE case with a 350 ms queue query. START still leaves 200–300 ms after the record, reads stay under 100 ms apart, and the query runs after START.
  * Q12: READY failure plus an output-file error gives exit 2 with the file error last, no `exit 3` text, and the ambiguous send named.

  Run against the revision-3 scripts, the suite fails exactly these 6 checks: H17 took 6.2 s, H18 3.2 s and Q13 3.1 s, and H4b had a 385 ms read gap.
* **Test-quality fix (revision 4).** Eight cases used `New-Port @($fill)`, which flattened the filler bytes into single bytes. Their second port dropped on its first read without delivering anything. They passed, but without testing the second open's data. They now use `@(,$fill)`, deliver it, and still pass on both versions.
* R13/R14 (S13): a 300 ms queue query runs only at the first idle read. `first_read` stays under 100 ms, no read gap during the burst exceeds 150 ms, and an open whose first read aborts is still logged with its offset.
* Q1–Q4, Q8, READY-only variant: two opens byte for byte, READY once and never PROBE (even with the trigger in the stream), the queue sequence, file error rc 2, repeated missing-port errors counted, the queued tail drained at the deadline, and READY failing after 0 or 5 bytes never repeated (parser: not failed).
* Q5–Q7, Q9, Q10, MM0a compatibility. The old grammar holds line by line. The tests run the evaluator's own `capture_boundary()` from both read-only copies of `mm0a-eval.py`: `mm0a-pack` (`afd4e9d6…`, the one cited in S22) and the later `/mnt/ssd/mm0a` (`b3910c43…`). Both evaluators:
  * accept an s1b-r5-shaped run, with and without a queue fallback (Q5, Q6);
  * flag a real second open (Q7);
  * reject the revision-1 draft open line as `0 port opens`, a negative control for S22 (Q10).

  No READY-only line, in success or failure runs, mentions PROBE, ROMRAM-START or `START sent`, and `done bytes=` is the last line on success (Q9, Q8). The same helper accepts the real s1b-r5 log and flags s1c-r3's two opens with both evaluators.
* E1/E2, `powershell.exe -File`: `-Port COM99` exits 0 with last line `done bytes=0 probeSent=False`; an output path that can't be opened exits non-zero.

**Install-gate scripts** (`test-preflight.sh`, 16 checks, phone-free, on copies in scratch with a stub instead of run-trial.sh). Staging stages both candidates, keeps the originals byte-identical, and refuses an existing target or a wrong baseline. The preflight launches the direct runner with the exact third argument and records it. It refuses a script that is not the arm's, a used trial directory, a pack failing SHA256SUMS, a different pack or different capture seconds or RETURN_SECS than the other arm, a wrong arm kind, and a missing runner. Its embedded candidate hashes equal the staged files.

**`continuity.py` regression tests** (`test_continuity.py`, 10 cases; F9/F10 added in revision 3 for S18: a file ending inside its final record is a truncated tail and loss detected, the same records ending at a line end stay clean; the revision-2 tool fails F9): Sol's two fixtures, an exact size against a contiguous earlier pass, a truncated tail, a clean capture, a lower bound, a host open inside a device stream, and an earlier-pass size across a timestamp-width change. All 8 pass. Removing the contiguity check, or the boundary check, makes F1 or F2 fail.

**Mutants (revision 2):** 25 targeted mutants (`mutants.py`):
* S1 carry ×1, S10 ×6, S11 ×2, S4 ×3, S2 ×2, S3, S8, S13 ×2, log format ×4, READY-only ×3.
* The first 23 were run sequentially against the 225-check suite: all 23 killed (`mutants-result-r2.txt`).
* After the S22 additions, the 7 log-format and READY-only mutants, including the 2 new S22 ones (a READY-only line mentioning PROBE, a diagnostic after `done bytes=`), were run again against the 230-check suite: all 7 killed (`mutants-result-r2-s22.txt`).
* The two mutants that tested revision 1's retry behaviour are retired, because retrying is now wrong by design (S10).
* Revision 1's results are kept in `mutants-result-r1.txt`.

The staging procedure of section 14 (copy, then patch the copy), run on copies of the installed files, reproduces the tested files byte for byte. The installed `romram-capture.ps1` still has sha256 `ca9eeb86…`.

**Not testable without the phone:** the real `usbser.sys` (no virtual COM pair is installed, and one would not use usbser anyway), the queue request against the real driver, `dwCurrentRxQueue`, and how quickly a replacement open succeeds after an unplug or a refused queue size.

### 7.2 Localizing the loss (proposal; needs the phone and a romram test build)

A numbered, checksummed stream, compared at every layer. Run it twice: once with the old reader (4096 queue, slow loop) and once with the patched one.

1. **Phone, write acceptance.** A romram test mode, or a small test binary started by PID1, writes frames `T;<n>;<len>;<crc32>;<payload>\n` through the same non-blocking `ufs_forward()` path at full rate, including bursts of 200–500 KB. It logs per-second totals: bytes `write()` accepted, EAGAIN count, and reopens.
2. **Gadget, submit and completion (S9, S14).** At kernel 84cdfb40d the trace events are **`gadget:usb_ep_queue`** and **`gadget:usb_gadget_giveback_request`** (`drivers/usb/gadget/udc/trace.h`, `TRACE_SYSTEM gadget`; `udc_log_req` class, fired at core.c:317 and :1011). Count separately:
   * bytes in requests submitted successfully: `usb_ep_queue` with ret = 0;
   * failed submissions: ret ≠ 0, with ret;
   * bytes completed successfully: `usb_gadget_giveback_request` with status 0, summing `actual`;
   * failed or cancelled completions (`-ESHUTDOWN`, `-ECONNRESET`, others) and their `length`/`actual`.

   The trial kernel has `CONFIG_EVENT_TRACING=y` and `CONFIG_FTRACE=y`, so this needs no kernel change. Filter the events to the ACM IN endpoint.

   **These fields give byte totals and error counts only: no frame identity and no payload.** Two more pieces are needed before any frame-level claim:
   * **Preserve the trace before reboot.** The trace ring is RAM and PID1 reboots at DONE or the deadline. The test build must copy the filtered trace to pmsg, which survives into `first-return-pmsg.bin`, or stream it to the host before calling `reboot()`.
   * **Correlate each request with its own byte range (S19).** Summing only status-0 completions compresses the stream across a failed request, because u_serial had already taken that request's bytes from the FIFO. So:
     1. Within one endpoint open, track request *generations*: each `req` pointer is reused from a pool but is outstanding at most once. A generation is one queue event and one giveback event for the same pointer, **in either order**. At 84cdfb40d `usb_ep_queue` is traced only after `ep->ops->queue()` returns. DWC3 drops its lock before returning, and u_serial allows completion during the call, so a giveback can be traced before its queue event (S22).
     2. Give each `usb_ep_queue` a submitted range [start, start + length) in FIFO order, including submissions whose ret ≠ 0.
     3. Pair each `usb_gadget_giveback_request` with the outstanding submission of the same `req`, and record its status and `actual`.
     4. A failed submission (ret ≠ 0) is a hole of its whole `length` at that FIFO offset. A confirmed short transfer (status 0, `actual` < `length`) is a missing suffix of `length − actual`. A completion with an error status is ambiguous: how much reached the host is unknown. After one, exact offsets need bus evidence (USBPcap or ETW). The host-side offset of a later range is its FIFO offset minus the bytes of all confirmed holes before it in the same open.

     Only then are frame-level claims possible, with numbered payload frames giving each frame's FIFO offset. The fields themselves were confirmed at 84cdfb40d: name, `length`/`actual`, `status`, and the queue `ret`.

   `TIOCGICOUNT.tx` cannot stand in for these counts. It includes bytes taken from the FIFO before `usb_ep_queue()` returns, so a failed submission still counts, and a quiet log does not rule out `-ESHUTDOWN` teardown loss.
3. **Host bus.** USBPcap (not installed; installing it is the owner's call) on the controller, recording bulk-IN completions with payload. An alternative is the Windows USB ETW providers (UCX/USBHUB3 via `logman`/`netsh trace`), but whether they record payload still has to be checked first.
4. **Host COM read and file append.** The patched capture's per-open byte counts and the file itself.

The first layer at which frame n is missing localizes the loss:
* missing at step 2 (submitted but not completed OK, or never submitted) → phone side;
* completed OK and present on the bus, but missing in the file → `usbser.sys` or the reader;
* lost on the bus → the controller or the link.

### 7.3 Trial acceptance (when the owner runs trials)

1. Use matched runs: the same pack, a baseline capture with the installed script, and a run with the patched script, at least 3 each.
2. **Boundaries and byte counts come from independent sources, not from inference alone:**
   * the host's opens, from capture.log: the `open … (bytes so far N)` lines, plain or `capx:`, give each host open's file offset. `continuity.py --capture-log` checks them against the device opens it finds and reports any host open inside a device stream;
   * the device's opens, from romram's gap newlines and seq rewinds (`continuity.py`);
   * once section 8 exists, the phone's byte counter for each endpoint against the file bytes of that open.
3. Each run must show:
   * the initial READY replay and at least one post-reopen replay (sleep trials provide these);
   * the terminal event. Either `host DONE frame accepted` appears in the serial file, or, when PID1 restarted at once, in `first-return-pmsg.bin` (a run-sheet check: `grep -a 'host DONE frame accepted' first-return-pmsg.bin`). Otherwise the deadline restart must be the explanation. The phone may disconnect right after DONE, so check this record on its own;
   * **diagnostics only for the variant that emits them.** The ROM-RAM script logs `capx: open … rbuf=`, `capx: driver queue on …` and `capx: serial errors on this open`. The READY-only script logs only `capx: open … rbuf=… requested`.
4. Install and run only through the procedure in section 14. Record every ambiguous-send attempt (exit 3, or `capx: handshake failed for this boot`) in the results, even when a fresh-boot replacement run follows.
5. **`run-trial.sh` success alone does not establish DONE acceptance or capture completeness.** It checks the exit code, `done bytes=`, `probeSent=True` and the container-start record (lines 260–280). It does not check DONE acceptance, the tail, or holes.
6. Check continuity **per open**: `continuity.py` must report `verdict: no loss detected` (no holes inside opens, no boundary gaps, no truncated tails) and list its unverified tails and starts. Also check across the file: `cover.py` or the evaluator, 0 missing. Set coverage alone can hide a hole repaired by a replay (r7 had 12), loss at a replay boundary, a missing tail, or losses in unnumbered `L;`/`P;` lines. Those need the byte counter in section 8.
7. Pass when the patched runs have no detected loss while the baseline runs still show holes. Historically 69 of 101 captures had an early hole, so 3 clean patched runs happen by chance with p ≈ 3%.

## 8. Separate proposal (not implemented): phone-side byte counters for unnumbered lines

`L;` and `P;` lines carry no sequence number, so a hole that falls only on them is invisible today. A sketch follows.

**On the phone:** add per-endpoint counters to the heartbeat: `ep=<open number>` and `written=<bytes accepted by write() on this endpoint>`, both since the endpoint was opened.

**On the PC:** the patched capture already logs bytes per PC open. Find each heartbeat's position in the file. For one device open, the file bytes from the gap newline up to that heartbeat line must equal `written` minus the heartbeat line's own length. Any shortfall is bytes lost after `write()`, whatever kind of line they belonged to.

**Optional gadget-side counterparts (S9):** bytes submitted, bytes completed with status 0, and bytes in failed or cancelled requests. This needs u_serial instrumentation, or the tracepoints from 7.2. `TIOCGICOUNT.tx` is not one of them, for the reason in 7.2.

## 9. Revision 1: findings S1–S9

| # | finding (Sol 6.2) | verified? | change |
|---|---|---|---|
| S1 blocker | The carry updated before PROBE/START was sent; a failed send stranded the handshake; a partial match could span a reopen. | Yes. In the round-0 patch, a failed send left probeSent false with the full match consumed, while the original accumulator would retry. | Latched trigger; PROBE and START tracked separately (no double PROBE); carry reset at every open; failures logged. Tests R3, R4, R5; mutants S1 ×3. |
| S2 blocker | The queue fallback could downgrade permanently on unrelated errors; the READY-only variant stopped at 64 KiB. | Yes: the remembered error survived other failures and port changes. | Per-open sequence 4 MiB → 256 KiB → 4096, each step logged as a recovery attempt with cause unknown, never remembered; the same in both variants. Tests R6 and Q1; mutants: no 4096 step, sticky downgrade, READY-only without the fallback. |
| S3 should | Close/Dispose may not release the port after an unplug; the synchronous queue query ran before the first read. | Yes, as a risk. The release behaviour can't be tested without hardware. | Kept BaseStream closed in `finally`; every cleanup step logged; open line after the first read, with `first_read`. Test R11; mutant "cleanup throws". Hardware checks listed in 7.1. |
| S4 should | Flag polling could slip and a flag near the deadline was missed; no final drain; the 200 ms sleep paused reads. | Yes. | Reads continue during the delay (20 ms timeout); final flag check at the deadline; bounded 2 s drain; DONE acceptance record logged. Tests R1, R7, R8, R9, Q4; mutants: 200 ms sleep, no drain, no final flag check, READY-only without the drain (Q4 was added after this mutant survived the first suite). |
| S5 should | The root-cause claim was too strong; hole 2 off the grid; `holes.py` aligned by seq and took the first copy. | Yes. `holes.py` compared different records under the same seq numbers (r2's 318–325 are other records), so hole 2's size and alignment were never established. | `continuity.py`: per-open holes, references verified by content, exact/approx/unknown labels. Sections 1–4 rewritten with sizeable holes only and gadget loss paths listed. Localization test in 7.2. `holes.py` withdrawn. |
| S6 should | RXOver and queue logs are only supporting evidence. | Yes. | Per-open deltas; `driver_rxqueue=unavailable` for 0 or an error; caveats in section 6; the READY-only variant logs only the request. |
| S7 should | The capture loop had no stream-level tests; acceptance criteria too weak. | Yes. | Loops callable with fakes; R1–R11, Q1–Q4, E1–E2. Acceptance in 7.3: matched runs, both replay kinds, terminal record, per-open continuity. |
| S8 should | File errors went through the serial retry path and could end with a success-looking final line. | Yes. | Separate handling; exit 2 with a last line saying why; `run-trial.sh` rejects any non-zero exit (lines 260–265). Tests R10, Q2, E2; mutant "file error as drop". |
| S9 should | `TIOCGICOUNT.tx` counts bytes before `usb_ep_queue()` returns; `-ESHUTDOWN` is logged at debug level only. | Yes, at 84cdfb40d: `icount.tx += len` at u_serial.c:262 before `usb_ep_queue` at :279; `-ESHUTDOWN` completion at :487. u_serial.c is unchanged up to the int16 HEAD. | Section 7.2 counts submitted OK, completed OK (actual) and failed/cancelled separately via the udc tracepoints present in the trial kernel. Section 8 no longer relies on icount. |

## 10. Revision 2: findings S10–S14, the fake port, and log compatibility

| # | finding (Sol 6.2 R2) | verified? | change |
|---|---|---|---|
| S10 blocker | READY and PROBE retries could disable the handshake for good; PROBE could precede the snapshot newline. | Yes, on build-60's parser (`romram-handshake.h`): a partial frame is kept across reopens and any byte that does not continue the expected frame fails the stage; a repeated READY or PROBE fails. A PROBE before `snapshot_sent` fails as `probe-before-snapshot-sent`, and `snapshot_sent` needs the record's newline written. A second fully accepted START is ignored once DONE matching starts. | Frames never repeated; advance after an ambiguous write only on the phone's acceptance record, otherwise fail the handshake for that boot (probeSent=False); PROBE after the complete snapshot record; acceptance counted only for written frames, by stream position. Parser oracle (C driver on the real header, Python port, 20 152-case cross-check). Tests H1–H10, Q8; mutants: retry READY/PROBE/START, snapshot without newline, evidence for an unsent frame, PROBE before READY evidence, READY-only retry. |
| S11 high | A deadline DONE's record read by the drain was not seen; a DONE right after START can be discarded; on early restart the DONE record reaches pmsg, not the serial file. | Yes. Only the main loop scanned. build-60 `ufs_input` returns after START, dropping the rest of that read. done-check: record at `first-return-pmsg.bin` offset 14749, absent from `serial-ready.bin`. | DONE only after START's acceptance record; one append path (main loop and drain) scans records; missing DONE record logged with the pmsg pointer; run-sheet check and the run-trial.sh limits in 7.3. Tests H11–H13, R8, R9; mutants: DONE without the START record, drain not scanned. |
| S12 high | `continuity.py` gave a false clean result and a wrong exact size; doc counts wrong. | Yes: both fixtures reproduced, and revision 1's doc counts (25/33) differ from its tool's output (23/31). | Contiguous reference spans required; start boundaries and tails reported as gap/truncated/unverified; `--capture-log` host-open check; counts taken from tool output (section 3); acceptance on independent boundaries and byte counts (7.3). `test_continuity.py` with Sol's fixtures. |
| S13 medium | The queue query interrupted the burst and skewed first_read; an open whose first read aborted left no open line. | Yes, by construction in revision 1's loop. | Open line at once with file offset; first read timed before anything else; query at the first idle read; 7.3 diagnostics per variant. Tests R13, R14; mutants: query during the burst, no open line. |
| S14 medium | Trace event names; no frame identity or payload in the events. | Yes: `TRACE_SYSTEM gadget` at 84cdfb40d. | Names corrected; preserve the trace before reboot; request-to-stream offset correlation before frame-level claims (7.2). |
| fake port | Scripted delays overran ReadTimeout; write failure only before delivery; no-op Flush. | Yes. | ReadTimeout enforced on delays, separate host stalls, partial delivery on failed writes, Flush failing after delivery; 3 self-checks. |
| S22 (MM0a final review) | The draft READY-only patch inserted `rbuf=… requested` into the `open` line that `CL_OPEN` matches, so a real s1b-r5 log gave `0 port opens`. | Yes: Sol's replay and the evaluator copies. | Already fixed in revision 2: original line restored and rbuf on its own `capx:` line, with `done bytes=` last on success. Q5–Q7 run against both evaluator versions; Q9 covers the evaluator's PROBE/START substring rule and the last line; Q10 is the negative control. |
| log compatibility | The MM0a evaluator parses the READY-only log; revision 1 changed the `open` line and appended to `PROBE + ROMRAM-START sent`. | Yes: `CL_OPEN`/`CL_DROP`/`CL_DONE` in `mm0a-eval.py` `capture_boundary()`. | Every old line restored byte for byte; new information only on `capx:` lines; grammar in 6.1; tests Q5–Q7 run the evaluator's own function; mutants for the old open line and the START line. |

### 10.1 Fixtures for the MM0a evaluator (hand-off)

`mm0a-eval-test.py` looks for `patched-capture.log.xz` and `patched-serial-ready.bin.xz` in its fixtures directory (its S22 case). The pair is in **`/mnt/ssd/capture-loss/for-mm0a/`**, with `README.txt`, `SHA256SUMS` (for the .xz files) and `SHA256SUMS.uncompressed`. It was not written into the `mm0a-pack` worktree; the MM0a agent adds it by commit.

* **How it was made.** `make-mm0a-fixture.ps1` dot-sources the patched READY-only script unchanged and runs it on fake ports shaped like a real READY-only MM0a run (s1b-r5): COM4 missing, one open, READY, the stream in 512–16384-byte reads, the phone restarting (read aborted), and COM4 missing until the deadline. The exception texts come from real .NET method calls, so PowerShell wraps them exactly as it wraps SerialPort's.
* **The serial file** is byte-identical to `mm0a-fixtures/baseline.bin.xz` (60 086 bytes).
* **The log** has the same lines as s1b-r5's, plus `capx: open COM4 rbuf=4194304 requested …` and `capx: first read …`.
* **Verified.** MM0a's own `mm0a-eval-test.py` was run from copies in `/mnt/ssd/capture-loss/mm0a-run/`, with `--fixtures` pointing at a copy of `mm0a-fixtures` plus the pair, using evaluator `b3910c43…`, the current `mm0a-pack`. Result: 133 cases, 0 bad, and the S22 case `capture.log from the patched READY-only script through the evaluator` gives PASS with no `capture log:` finding. The worktree's `git status` stayed clean.

## 11. Revision 3: findings S15–S19 and the install gate

| # | finding (Sol 6.2 R3) | verified? | change |
|---|---|---|---|
| S15 high | A READY-only capture could pass the wrapper after READY threw: full delivery and a Flush exception gave 54 bytes, exit 0, `done bytes=54`, and CAPFAIL empty; the ROM-RAM failure reason was not in the summary. | Yes: Q11 on the revision-2 script gave exit 0, and run-trial.sh's own gate left CAPFAIL empty. | READY-only: exit 3 and a final `capx: capture FAILED: the READY send threw at …` line, with the bytes kept and no retry. ROM-RAM: `capx: handshake failed for this boot` is the last line, after `done bytes=`, so run-trial.sh's summary shows it. Tests Q8, Q11, G1, H2/H3/H6/H8. Mutants: READY exit 0, no final line, ROM-RAM reason not last. |
| S16 medium | The 200 ms PROBE→START delay started before the synchronous PROBE write. | Yes: H14 on revision 2 showed a 34 ms delivery gap logged as 336 ms. | The delay runs from PROBE's write return, or from the acceptance record of a recovered PROBE. The fast read timeout now applies whenever START is due; that last fix came out of debugging H4. Tests H14 and the H4 window. Mutants: delay from the attempt, no record anchor, slow timeout after recovery. |
| S17 medium | A START recovered in the drain gave probeSent=True but no legacy line and no DONE. | Yes: H16 on revision 2. | The report runs wherever an acceptance is processed, and DONE is checked in the drain within its bound. Test H16. Mutants: no report on acceptance, no DONE in the drain. |
| S18 high | `continuity.py` certified a capture whose final record was cut mid-line. | Yes: F9 passes clean on the revision-2 tool. | An unterminated final record counts as a truncated tail, and loss is detected. Tests F9 and F10. |
| S19 medium | Summing successful completions compresses the stream across a failed request. | Yes (fields at 84cdfb40d). | Section 7.2: per-request submitted ranges paired with their completions within one endpoint open. |

**MM0a fixtures:** not regenerated. The READY-only success path is unchanged: regenerated with revision 3, the serial file is byte-identical to the committed pair and the log differs only in timings and retry counts. The committed pair in `/mnt/ssd/capture-loss/for-mm0a/` stays valid.

**Mutants:** 33 targeted mutants in `mutants.py`. That is the 25 from revision 2, with three retargeted where revision 3 moved their text (S11 drain, S4 final flag, the START line), plus 8 new ones (S15 ×3, S16 ×3, S17 ×2); S18's check is the revision-2 tool failing F9.
* **Batch B** (16, including all new ones), against the 244-check suite: 15 killed. `S16-slow-timeout-after-recovery` survived; H4 got its read-wake check, and the re-run against the 245-check suite killed it.
* **Batch A** (17), against the 245-check suite: all killed.
* **Final: 33 of 33 killed** (`mutants-result-r3.txt`). The suite file passes the gate arguments through, so no run had skips.

### 11.1 Install gate (revision 4; superseded by section 14, kept as history)

1. **Never replace the originals in place, and never `patch -p0`.** The modem M1 wrapper pins `romram-capture.ps1` by hash `ca9eeb86…` (`modem-m1-r8/modem-m1-run.sh:188`), and historical run sheets name the originals. The M1 pin stays as it is, and M1 is not used for these capture trials.
2. **Stage the candidates under new paths** with `C:\Users\Patrick\tools\capture-loss-tools\stage-capture-candidates.sh`. It refuses if a target (or its `.tmp`) already exists, or if an original is not its baseline. It patches only copies, checks every output against the candidate hash, renames only after all checks pass, and re-checks the originals at the end. The equivalent explicit commands, from Git Bash:
   ```
   T=/c/Users/Patrick/tools/trial-romram-20261104; P=/c/Users/Patrick/tools
   [ ! -e $T/romram-capture-v2.ps1 ] && [ ! -e $T/ready-capture-v2.ps1 ] || { echo "refused: target exists"; exit 1; }
   echo "ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a  $T/romram-capture.ps1" | sha256sum -c -
   echo "dc896eb0e6bbbf7bad97250ced965966113e253729095cdf68af184007d6b7ea  $T/s1b-r5/ready-capture.ps1" | sha256sum -c -
   cp $T/romram-capture.ps1 $T/romram-capture-v2.ps1.tmp && patch $T/romram-capture-v2.ps1.tmp < $P/capture-loss-romram-capture.patch
   cp $T/s1b-r5/ready-capture.ps1 $T/ready-capture-v2.ps1.tmp && patch $T/ready-capture-v2.ps1.tmp < $P/capture-loss-ready-capture.patch
   echo "c15aa603738e8cc91fd086a0ce692c889692bfec8dffe29e8c1a2892c659f6f9  $T/romram-capture-v2.ps1.tmp" | sha256sum -c -
   echo "24f91e51981ab9bcbdded3a10b9e6429aa28ccc08bc7693b8b70b34bee6757fc  $T/ready-capture-v2.ps1.tmp" | sha256sum -c -
   mv -n $T/romram-capture-v2.ps1.tmp $T/romram-capture-v2.ps1 && mv -n $T/ready-capture-v2.ps1.tmp $T/ready-capture-v2.ps1
   ```
   Stop at the first failing line.
3. **Launch every arm through the fail-closed preflight**, never `run-trial.sh` directly:
   ```
   matched-trial-preflight.sh <fresh-trial-dir> <capture-seconds> <capture-script> <arm> [<other-arm-dir>]
   ```
   * The arm is `romram-baseline` / `romram-candidate` / `ready-baseline` / `ready-candidate`.
   * It refuses unless the third argument's SHA-256 is exactly that arm's hash (the two baselines, or the two candidates above), and the trial directory's `SHA256SUMS` lists `recovery.img` and verifies.
   * The directory must be fresh: no `serial-ready.bin`, `capture.log`, `run.log`, `first-return-pmsg.bin`, `reset-reason.txt` or `arm-record.txt`.
   * With the other arm's directory given, that arm must have the same pack hash, capture seconds and RETURN_SECS, and be the other arm of the same kind.
   * It then writes `arm-record.txt` into the fresh directory: arm, runner path and hash, the exact third argument, capture SHA-256, pack (`recovery.img`) and `SHA256SUMS` hashes, capture seconds, RETURN_SECS, the other arm, and its own hash. Only then does it `exec`s `run-trial.sh <dir> <seconds> <script>`, the direct runner.
4. **Matched arms.** Baseline and candidate arms run in two fresh trial directories holding the same pack, with the same capture seconds and RETURN_SECS. Only the capture script differs, and both `arm-record.txt` files show it. Run sheets copy the full hashes from `arm-record.txt`; historical run sheets keep their old pins.
5. **Record ambiguous sends from their diagnostics, whatever the final status.** That means a READY-only exit 3, a `capx: the READY send threw …` line under an exit-2 output-file error (S24), and a ROM-RAM `capx: handshake failed for this boot`. Each is an attempt in the results, even when a fresh-boot replacement run follows.
6. **Acceptance** as in section 7.3.

## 12. Revision 4: findings S20–S24

| # | finding (Sol 6.2 R4) | verified? | change |
|---|---|---|---|
| S20 high | The drain's DONE send could overrun the 2 s bound; the production port inherited WriteTimeout = −1. | Yes: H17 on revision 3 ran to 6.2 s, and a blocked PROBE or READY held the capture for 3+ s. | All sends are bounded as write and flush tasks with one deadline; the drain re-checks its remaining budget before DONE; the production port also gets `WriteTimeout = 1000`. Tests H17, H18, Q13. Mutants: unbounded send (ROM-RAM, READY-only), drain budget ignored. |
| S21 high | §6 still gave an in-place `patch -p0`; no fail-closed preflight. | Yes (§6 line 146, §11.1). | §6 points to §11.1. §11.1 has explicit copy-and-patch commands that refuse existing targets, plus `stage-capture-candidates.sh` and `matched-trial-preflight.sh` (script hash, pack SHA256SUMS, fresh directory, matched parameters, `arm-record.txt`, exec of the direct runner). M1 pin preserved. `test-preflight.sh`: 16 checks. |
| S22 medium | A giveback can precede the queue trace for the same request. | Yes: at 84cdfb40d the queue trace follows `ep->ops->queue()`, which drops the DWC3 lock. | §7.2: request generations in either order; failed submission = full hole; confirmed short transfer = missing suffix; bus evidence before exact offsets after an ambiguous error completion. |
| S23 medium | The queue query stretched the 20 ms wake cadence while START was pending. | Yes: H4b on revision 3 showed a 385 ms read gap and START 388 ms after the record. | The query waits until START is no longer pending. Test H4b. Mutant: query while START pending. |
| S24 low | READY failure plus a file error claimed `exit 3`, then returned 2. | Yes: Q12 on revision 3. | The file error takes precedence (exit 2); the READY line has no exit claim; §11.1 records the ambiguous send from its diagnostic. Test Q12. Mutant: exit-3 claim with a file error. |
| test quality | — | Found while adding Q12. | Eight cases used `@($fill)`, which flattened the filler, so the second port never delivered; they now use `@(,$fill)`. |

**MM0a fixtures:** not regenerated. With revision 4, the READY-only success path writes READY through the bounded send but logs the same lines. The regenerated serial file is byte-identical to the committed pair, the log differs only in timings and retry counts, and the evaluator's `capture_boundary()` accepts it. The pair in `/mnt/ssd/capture-loss/for-mm0a/` stays valid.

**Mutants:** 38 in `mutants.py`. That is revision 3's 33, with two retargeted where revision 4 changed their lines (S13 query, S17 drain DONE), plus 5 new: unbounded send (ROM-RAM and READY-only), drain budget ignored, query while START is pending, and an exit-3 claim with a file error. Against the 251-check suite, all **38 of 38 were killed**: batch B (19, including all new ones) and batch A (19). The S20 mutants measured the bound: with unbounded sends the blocked drain DONE ran to 6.3 s, and with the drain budget ignored to 4.3 s; the fixed scripts end by about 3.3 s. Results in `mutants-result-r4.txt`.

## 14. Revision 5 (simplified): S25–S31

After Sol R5 the owner decided to simplify rather than add machinery. Revision 5 removes revision 4's background-task sends and its matched-pair automation. A single synchronous design takes their place, with a minimal fail-closed preflight, one staging procedure, and acceptance rules for the run sheet.

### 14.1 Sends and the exit bound (S25)

* **How sends work:**
  * synchronous `Write` bounded by `WriteTimeout = 1000` ms, set at every open;
  * no Flush after handshake writes;
  * `DiscardOutBuffer` before every close;
  * no Flush in any cleanup path;
  * one owner of the port object.

  A blocked write ends after 1 s as a `TimeoutException`, which counts as an ambiguous send. Its bytes may still be queued, but the queue is discarded before the close.
* **No in-process exit guarantee (revision 6, S32).** Revision 5 said both scripts exit within `-Seconds` + 5 s. That holds only for a driver that honours the timeouts.
  * .NET Framework's synchronous `SerialStream.Write` submits overlapped I/O and then waits in `EndWrite` without a timeout.
  * `SerialStream.Dispose` calls `FlushFileBuffers` after the purge, and waits indefinitely for its event loop.
  * `SerialPort.Dispose` also flushes.

  The scripts make a best effort (one port owner, `WriteTimeout`, `DiscardOutBuffer` before every close, no Flush of their own), but **they do not guarantee an exit time**. The original scripts have the same property. The capture's time bound belongs to the runner: the supervisor requirement is in section 16.2.
* **X1–X5 test the fake, not the driver.** The fakes honour `WriteTimeout`, keep a timed-out write's bytes queued, block Flush, and block on close while output is queued. Against them the scripts stay within `-Seconds` + 5 s, and the mutants that remove `DiscardOutBuffer`, remove the write timeout or add a Flush break that. This shows the scripts' own logic adds no unbounded wait. It does not show the real driver returns.

### 14.2 The one canonical staging procedure (S29, S30)

From Git Bash: `bash /c/Users/Patrick/tools/capture-loss-tools/stage-capture-candidates.sh`. It:
1. takes a lock directory (`trial-romram-20261104/.stage-capture-candidates.lock`), refusing if one is held;
2. refuses if either destination exists, or if either original is not its baseline, before staging anything;
3. for each candidate, patches a copy in an exclusive temp file (`mktemp`) and verifies its full SHA-256;
4. checks right before the move that the destination is still absent, moves it, then verifies the destination's hash. mv's exit status alone is not trusted;
5. re-checks the original, then removes its temp files and the lock.

Expected digests (the run sheet copies these; the S30 test checks that the staged bytes, the staging script, `CANDIDATES.txt` and this table agree):

| file | expected SHA-256 |
|---|---|
| `romram-capture-v2.ps1` | `aa7eca30226da6d8f565bcf387ce51c95039ebc2135d04ea4ae581e3a4d88ec5` |
| `ready-capture-v2.ps1` | `707d068992f02762aac481a92e12996a4c2341622f4df3584aaec72f0e031e01` |
| baseline `romram-capture.ps1` | `ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a` |
| baseline `s1b-r5\ready-capture.ps1` | `dc896eb0e6bbbf7bad97250ced965966113e253729095cdf68af184007d6b7ea` |

Never `patch -p0`, and never replace the originals: the M1 wrapper pins `ca9eeb86…`.

### 14.3 Launching one arm: the minimal preflight (S26, S27, S28)

Revision 6 changes this procedure: both inputs are snapshotted into the trial directory, made read-only and re-verified, the runner is given the snapshot script, and `run.log` and the record are handled as in section 16.3. The inputs and usage are unchanged.

```
matched-trial-preflight.sh <arm> <capture-script> <capture-sha256> <pack-dir> <recovery-sha256> <trial-dir> <capture-seconds>
```
* **Inputs.** The arm label, the capture script (run-trial.sh's third argument), its full expected SHA-256, the pack directory, the full expected SHA-256 of its `recovery.img`, a **new** trial directory, and the capture seconds. RETURN_SECS comes from the environment. The run sheet supplies every value.
* **What it does:**
  1. Refuses if any test-only override (`RUN_TRIAL_*`, `RTJ_*`, `RAH_*`) is set. The runner path is fixed to `/c/Users/Patrick/tools/run-trial.sh`, with no override.
  2. Canonicalises every path with `cygpath -u`. Windows backslash paths had broken the runner's digest comparison.
  3. Hashes the capture script and `<pack>/recovery.img` and compares them exactly with the expected digests. No checksum list is parsed: a `SHA256SUMS` naming the expected digest for a different image no longer passes (S26).
  4. Refuses if the trial directory exists, then claims it with `mkdir`.
  5. Copies `recovery.img` (and `manifest.json`) into it, and re-verifies the copy (the file the runner will flash) and the capture script.
  6. Refuses if any runner artifact (run-trial.sh's archive list including `done.flag`, plus `run.log`) is present.
  7. Writes `arm-record.txt`: arm, trial dir, capture argument and digest, pack dir, recovery digest, capture seconds, RETURN_SECS, runner path and digest, its own digest, and the command.
  8. Runs `run-trial.sh <trial-dir> <capture-seconds> <capture-script>`, sending its output to the console and to `<trial-dir>/run.log`, which is created after the claim. Then it appends `runner_exit=`, and exits with the runner's status.
* **Retired packs.** `int16-sleepu-r7` is retired and `s1b-r5` is superseded: use the packs the current run sheet names, with their digests.

### 14.4 Pairing is a run-sheet responsibility (S27)

The operator fills in one row per matched pair and runs `compare-arms.sh <A>/arm-record.txt <B>/arm-record.txt`. It diffs every field except the arm-specific ones (arm, trial dir, capture argument and digest, command, time, runner status), and fails on any difference.

| pair | vehicle | pack (recovery.img SHA-256) | capture seconds | RETURN_SECS | screen-off step (sleep arms: same `romram-sleepu.ps1` and timing) | baseline arm dir | candidate arm dir | compare-arms.sh |
|---|---|---|---|---|---|---|---|---|
| … | … | … | … | … | … | … | … | matched / not |

### 14.5 Acceptance rules (S31)

* **Common loss endpoint for both arms:** device kernel-seq continuity per open, from `serial-ready.bin` alone (`continuity.py`). It uses only what both arms emit; the baseline ROM-RAM script logs no per-open host offsets. A pair is compared on: holes inside opens, boundary gaps, and truncated tails.
* **Unchecked boundaries are reported separately** and never counted as clean:
  * unverified open tails;
  * unverifiable replay starts;
  * for arms that log host opens (the candidate scripts and the READY-only baseline), host opens inside a device stream. `continuity.py` now gives `not clean` and exit 1 when one falls inside a device stream (S31; test F7).
* **Vehicle-specific requirements:**
  * Sleep arms must show the initial READY replay and at least one post-reopen replay, and both arms use the same screen-off step.
  * READY-only arms must pass the MM0a evaluator's `capture_boundary()`.
  * ROM-RAM arms need the terminal record: `host DONE frame accepted` in the serial file or `first-return-pmsg.bin`, or the deadline restart.
* **Ambiguous sends.** `send-outcomes.py capture.log` follows every `capx: <FRAME> send failed … outcome unknown` line to accepted, repeated (DONE), failed, or unresolved. All of them are recorded, whatever the final status, including exit 2 with a READY ambiguity.
* **Failed and replacement attempts stay in the results**, each with its own arm directory and `arm-record.txt`.

### 14.6 Findings S25–S31

| # | finding (Sol 6.2 R5) | change |
|---|---|---|
| S25 | The Task.Wait bound stopped waiting but the write and flush went on; cleanup could race or block in a second flush (fake: a 200 ms send timed out at 278 ms, two flushes overlapped, close returned at 808 ms). | Synchronous writes bounded by WriteTimeout, no Flush, `DiscardOutBuffer` before every close, one port owner; exit bound `-Seconds` + 5 s tested (X1–X4); watchdog recommended for run-trial.sh. |
| S26 | A `SHA256SUMS` entry with a leading space passed the regex and launched a different image; a self-consistent arbitrary pack launched. | No list parsing: the exact files are hashed against the run sheet's expected digests; the image the runner flashes is the verified copy. |
| S27 | No real pairing. | Pairing is the run sheet's table plus `compare-arms.sh`. |
| S28 | The run sheet created `run.log` before the preflight (freshness refusal); backslash paths broke the runner's digest comparison. | The preflight claims a new directory and creates `run.log` itself; paths go through `cygpath -u`. |
| S29 | Git Bash `mv -n` returned 0 with an occupied destination; a stale `done.flag` was accepted; check-then-write race. | Lock directory, exclusive temp files, destination checks before and after the move, all-before-any pre-check; `done.flag` refused by the preflight. |
| S30 | The hash test never read `CANDIDATES.txt`. | Four-way check: staged bytes, staging script, `CANDIDATES.txt` and the 14.2 table. |
| S31 | No common endpoint; continuity gave a clean verdict with a host open inside a device stream; recovered and ambiguous sends were not counted. | 14.5 rules; continuity verdict fixed (F7); `send-outcomes.py`. |

**Tests:**
* `test-capture.ps1`: 258 checks, 0 failures, 0 skips. Against the revision-4 scripts the new S25 checks fail: X1 sees a Flush, and X2–X4 see no `DiscardOutBuffer` before close. X5 (a successful READY write that is never flushed) was added after the `S25-ready-flush-after-write` mutant survived batch A.
* `test-preflight.sh`: 22 checks, 0 failures. They cover staging (lock, existing destination, wrong baseline before any staging, originals intact), the S30 four-way hash agreement, the preflight, `compare-arms.sh` and `send-outcomes.py`. The preflight checks include canonicalised Windows paths, exact runner arguments, the verified image, status pass-through, both digests, RETURN_SECS and `run.log` in `arm-record.txt`, an existing directory, wrong digests refused before any claim, Sol's leading-space checksum trick, a missing parent, and each test override (`RUN_TRIAL_*`, `RTJ_*`, `RAH_*`) refused.
* `test_continuity.py`: 10/10; the revision-4 tool fails the tightened F7.
* MM0a fixtures: not regenerated. With revision 5 the READY-only success path writes READY synchronously but logs the same lines. The regenerated serial file is byte-identical to the committed pair, the log differs only in timings and retry counts, and both evaluator copies' `capture_boundary()` accept it.

**Mutants:** 42 in `mutants.py`.
* Revision 4's two async-send mutants are removed (there is no async send any more), and the drain-budget mutant is retargeted to the lowered WriteTimeout.
* 7 new S25 mutants, for both scripts: a Flush after the write, no `DiscardOutBuffer` before close, and no write timeout.
* **Batch A** (21, including all new ones), against the 257-check suite: 20 killed. Without `DiscardOutBuffer`, X2/X3 ran to 21.1 s. `S25-ready-flush-after-write` survived, so X5 was added, and the re-run against the 258-check suite killed it.
* **Batch B** (21), against the 258-check suite: all killed.
* **Final: 42 of 42 killed** (`mutants-result-r5.txt`).

## 15. Files

* `C:\Users\Patrick\tools\capture-loss-investigation.md`: this report.
* `C:\Users\Patrick\tools\capture-loss-romram-capture.patch` and `C:\Users\Patrick\tools\capture-loss-ready-capture.patch`: revision 2, not installed.
* `C:\Users\Patrick\tools\capture-loss-tools\`:
  * `test-capture.ps1`: the phone-free suite.
  * `mutants.py`: the mutation run; `mutants-result-r1.txt`, `mutants-result-r2.txt`, `mutants-result-r2-s22.txt`, `mutants-result-r3.txt`, `mutants-result-r4.txt`, `mutants-result-r5.txt`, `mutants-result-r6.txt`: its outputs.
  * `continuity.py`: per-open continuity, boundary and tail checks, verified hole sizing; `test_continuity.py` and `fixtures\`: its regression cases.
  * `hs_model.py`, `hs_driver.c`, `hs_crosscheck.py`: the build-60 parser oracle (the driver is also built on gekko in `/mnt/ssd/capture-loss`).
  * `mm0a_boundary.py`: runs the MM0a evaluator's `capture_boundary()` on a capture.log.
  * `gate-check.sh`: runs run-trial.sh's own capture gate (extracted read-only) on a capture.log; `CANDIDATES.txt`: baseline and candidate hashes.
  * `stage-capture-candidates.sh`, `matched-trial-preflight.sh`, `compare-arms.sh`, `send-outcomes.py`, `test-preflight.sh`: the staging, preflight, pairing check, ambiguous-send counter and their phone-free tests (sections 14 and 16).
  * `mutants-gate.py`: mutants for those tools and `continuity.py`; `mutants-gate-result-r6.txt`: its output.
  * `make-mm0a-fixture.ps1` and `for-mm0a\`: the S22 fixture generator and a local copy of the pair placed in `/mnt/ssd/capture-loss/for-mm0a/`.
  * `cover.py`: file-level set coverage.
  * `bench-loop.ps1`: loop cost.
  * `romram-capture.patched.ps1.txt` and `ready-capture.patched.ps1.txt`: the patched scripts, for reading only.

  `holes.py` is withdrawn (S5).

## 16. Revision 6 (final): S32–S38

The owner accepts the patch after this revision without another Sol round. Rulings and changes:

| # | finding (Sol 6.2 R6) | ruling and change |
|---|---|---|
| S32 blocker | The exit bound cannot be enforced in-process: .NET Framework's synchronous `SerialStream.Write` waits in `EndWrite` without a timeout; `Dispose` calls `FlushFileBuffers` after the purge and waits indefinitely for its event loop; `SerialPort.Dispose` also flushes. | The bound belongs to the runner. The scripts keep their best effort and state that there is no in-process exit guarantee. §14.1 and the X1–X5 labels now say "fake driver". The supervisor requirement is in 16.2. The original scripts have the same property. |
| S33 high | A serial timeout can complete with a short byte count, and Write returns normally, so a partial PROBE could be logged as sent and authorize START. | PROBE waits for READY's acceptance record (build-60 emits `UFS host ready; cached log forwarding enabled`, from `ufs_input`). START waits for PROBE's (`UFS probe frame accepted`). A missing record within 30 s means the handshake failed for this boot. The no-retry rules are unchanged. Tests H19 (no READY record), H20 (no PROBE record) and H21 (a short PROBE write returning normally: START never authorized, parser holds 9 bytes, not failed). |
| S34 high | The runner rehashes `<trial-dir>/recovery.img` itself, so a replaced copy could be flashed against its new digest; PowerShell opens the capture script by path much later. | The preflight snapshots both `recovery.img` and the capture script (`capture-script.ps1`) into the claimed trial directory. It verifies both, marks both read-only (`chmod a-w` plus `attrib +R`, checked with `[ ! -w ]`), re-verifies both right before the launch, and passes the snapshot script as the runner's third argument. Passing the digest into run-trial.sh is a harness follow-up (16.2). |
| S35 high | The pipeline started the runner even if `tee` could not open `run.log`; tee's status and the `runner_exit` append error were ignored. | `run.log` is created exclusively (noclobber) after the claim and before the launch; the preflight refuses if it can't. Statuses come from `PIPESTATUS`. A tee or record-append failure writes `RECORD-INCOMPLETE.txt` with the runner's status, prints `INCOMPLETE TRIAL RECORD`, and the preflight still exits with the runner's real status. |
| S36 medium | A plain `mv` could replace a destination created between the check and the move. | The candidate is published with `ln tmp dest`: a hard link on NTFS, atomic, which fails if `dest` exists. Then the temp file is removed and the destination's hash verified. |
| S37 medium | compare-arms.sh did not require complete records from distinct directories or compare the device. | It requires every preflight field once (including `runner_exit`), no `RECORD-INCOMPLETE.txt`, and distinct trial directories (by recorded path and real path). The preflight records `android_serial` (the inherited `ANDROID_SERIAL` the runner honours, or `unset`), and it is a compared field. |
| S38 medium | continuity.py gave a clean verdict with zero kernel sequence records; send-outcomes.py missed decimal-comma timestamps and could credit DONE acceptance twice. | No kernel records gives `not clean: … nothing checked` and exit 1 (tests F11, F12). Timestamps accept `.` or `,`. When a frame was attempted more than once and its record arrived, the acceptance is reported once, at frame level ("attempt not identified"), and never credited to an attempt. |

### 16.1 Why there is no in-process exit guarantee

This affects the scripts as installed today too: the original `romram-capture.ps1` and `ready-capture.ps1` write, flush and dispose through the same .NET calls. Within the script, `WriteTimeout` and `DiscardOutBuffer` make a hang less likely but cannot rule it out. A real guarantee needs a supervising process that stops waiting at a fixed deadline.

### 16.2 Requirement: a capture supervisor in run-trial.sh (for the harness owner)

**Goal:** run-trial.sh must never wait for the capture process past a fixed deadline, and must always carry on to its RECOVERY return checks.

1. **Deadline.** Start the capture as today, recording its PID and start time. The supervisor deadline is `capture-seconds` + a fixed margin. The suggested margin is 15 s: the capture script's own best-effort shutdown is about 5 s, plus slack.
2. **On the deadline:**
   * record `capture timed out after N s` in the trial's log;
   * request termination of the capture process tree (PowerShell plus children);
   * wait a short, fixed grace period (e.g. 5 s) for it to exit;
   * then **stop waiting**, whether or not it has exited, and record which.
3. **Treat a timed-out capture as a capture failure** (CAPFAIL with the reason), with its own distinguishable status in the summary. Keep the bytes already in `serial-ready.bin` and the `capture.log` so far.
4. **Preserve the RECOVERY return path unchanged:** the journal, the reboot request, the 4.9 return wait and the RECOVERY restore and verification run after a timed-out capture exactly as after a normal one. The supervisor never skips or shortens them.
5. **TerminateProcess can be delayed by pending kernel I/O** (an untimed overlapped write in the serial driver). The guarantee is therefore the supervisor's wait bound, not the moment the capture process actually exits. A process that outlives the grace period is recorded and left alone; the runner proceeds.
6. **Pass the expected digests into the runner** (S34 follow-up). run-trial.sh should accept the expected `recovery.img` SHA-256, and optionally the capture script's, and refuse if its own hash of `<trial-dir>/recovery.img` differs. It must flash the file it verified, not one rehashed later.
7. **Tests**, in the host test style of `run-trial-test.sh`:
   * a stub capture child whose write never returns;
   * a child whose close never returns;
   * a child that ignores termination.

   In each case run-trial.sh must stop waiting at the deadline plus the grace period, record the timeout, and still run the RECOVERY steps (with the existing stubs). A normal child must be unaffected.

The capture-loss preflight (16.3) does not replace this. It only checks inputs and records the run.

### 16.3 Preflight and staging (revision 6)

* **Usage unchanged:** `matched-trial-preflight.sh <arm> <capture-script> <capture-sha256> <pack-dir> <recovery-sha256> <trial-dir> <capture-seconds>`, with RETURN_SECS and ANDROID_SERIAL from the environment.
* **New behaviour:** S34 snapshots (read-only, re-verified, snapshot passed to the runner), S35 logging (exclusive `run.log`, `PIPESTATUS`, `RECORD-INCOMPLETE.txt`, the real runner status kept), and S37 `android_serial` in `arm-record.txt`.
* **Read-only files:** the snapshots in each trial directory are read-only. Clearing a trial directory later needs `attrib -R` (or `chmod u+w`) first.
* **Staging:** the procedure in 14.2 is unchanged except for the S36 hard-link publish. The candidate digests in the 14.2 table are the revision-6 ones.

### 16.4 Tests and mutants (revision 6)

* `test-capture.ps1`: 263 checks, 0 failures, 0 skips (R5 strengthened during the mutant run). Revision 6 added H19–H21 (S33), relabelled X1–X5 (fake driver), and gave the fake port a PROBE responder that answers a PROBE written whole with its acceptance record, as PID1 does. The streams carry READY's record. The revision-5 scripts fail the S33 checks.
* `test-preflight.sh`: 34 checks, 0 failures. They add S34 (the snapshot passed to the runner; both snapshots verified and read-only; three fault injections where a snapshot differs after the copy or changes right before the launch, each refused with nothing launched), S35 (a failing `tee` keeps the runner status and marks the record incomplete), S36 (with the absence checks removed, the hard-link publish refuses an existing destination and leaves it unchanged), S37 (device, completeness, same record twice, `RECORD-INCOMPLETE`) and S38 for send-outcomes (decimal comma, frame-level DONE).
* `test_continuity.py`: 12/12 (F11/F12 added); the revision-5 tool fails F11/F12.
* `mutants-gate.py` (new, for the install-gate and analysis tools): 14/14 killed (S34 ×5, S35, S36, S37 ×3, S38 ×3, and S31 kept). `S34-no-relaunch-verify` survived its first form, which led to the three fault injections.
* `mutants.py` (capture scripts): **45 of 45 killed** (`mutants-result-r6.txt`), including the 3 new S33 mutants: PROBE without READY's record, START without PROBE's record, and no acknowledgement timeout.
  * `S10-probe-before-ready-evidence` was retargeted to the new READY-accepted condition.
  * `S1-no-carry-reset` survived batch A because the new acknowledgement rule masked it. R5's new open now carries READY's record, so a trigger matched across the reopen would send PROBE, and the re-run killed it.
  * Batch B (23) ran against the final suite.
* MM0a fixtures: not regenerated. The READY-only script's revision-6 changes are comments only. The regenerated serial file is byte-identical to the committed pair, the log differs only in timings and retry counts, and both evaluator copies accept it.

**Final candidate hashes:** the 14.2 table and `capture-loss-tools\CANDIDATES.txt`.
