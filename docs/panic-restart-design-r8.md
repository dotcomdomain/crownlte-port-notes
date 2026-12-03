# Panic-safe restart for crownlte 6.12 (Revision 8)

**r8 (2026-11-25, project lead, targeted edits to r7 only).** Answers the Sol 6.2 high review of r7
(`panic-restart-review-r7-sol.md`: CHANGES, blocker 1 and high 2-3, all in the harness contract;
the kernel design, owner statement and r6 findings 1-5 and 7 were closed). Changes: A8.4 (P8's
single negative fire write after a confirmed marker-off refusal), A10.2 (P0a's arm command stated
correctly; full PASS gates P0a→P0x→P0b; verdict precedence), A10.3 (definite refusal from the
journal plus boot identity; unchanged healthy Lineage = no recovery; P0x press deadline; CAUSE FAIL
rule). Everything else is r7 unchanged.

| r7 # | Sev | Finding | Where answered (r8) |
|---|---|---|---|
| 1 | BLOCKER | P8 can never send its trigger write; P0a "needs no arm write" contradicts the table; stop rules too weak | A8.4 P8 exception; A10.2 order paragraph |
| 2 | HIGH | definite refusal read from command output, but the launcher detaches and discards it | A10.3 "Reboot request" and new row 1a |
| 3 | HIGH | A10.2 FAIL items vs A10.3 row 8; no P0x deadline without a press; CAUSE FAIL undefined | A10.2 precedence paragraph; A10.3 rows 7/7a and the CAUSE sentence |

(r7 text follows; its own header is kept for history.)

# (r7) Panic-safe restart for crownlte 6.12 (Revision 7)

Date: 2026-11-25. Design only: no code, build or phone. r6 (`panic-restart-design-r6.md`) and r1-r5
stay unchanged as background. This revision answers the Sol 6.2 high review of r6
(`panic-restart-review-r6-sol.md`, CHANGES: blocker 1, high 2-4, medium 5-7; r5 findings 4 and 6
closed) with targeted edits only; it is meant to be the last design round, and what remains carries
into implementation review or a named attended run (list at the end). Everything not in the table
below is r6 unchanged, incl. the r3 owner answers (**no SD card; sleep trials only with the owner
present until Part A works; daily fallback open**) and the r2 motivation (r13's s2idle panic halted
in the guard while the CL0 WDT was stopped).

Summary: the trial boots into *standby* (every panic halts). The harness arms the route once per
boot with a root-only write of this boot's token, in the same on-phone command that checks the
binding and reads both boot slots. Within the A3.4 trust boundary (root on the phone and the
supported harness workflow are trusted), a trial in BOOT is never armed. One state word decides
between the arm store and a panic (A4.1). Runs are scored RETURNED (back on Lineage as planned) and
CAUSE (the first reset was ours); CAUSE stays INCONCLUSIVE in this series (A10.2).

Tags: **[obs]** read in code, DT, config or log; **[inf]** inferred; **[hw]** cannot be verified
without the phone, so the design fails closed on it. File:line is in gekko `/mnt/ssd/r13-sol` at
**c7268c48b** (read with `git show`) unless named. `diag.c` = drivers/soc/samsung/
exynos9810-diagnostic-restart.c, `wdt.c` = drivers/watchdog/s3c2410_wdt.c, `sleep.c` =
drivers/soc/samsung/exynos9810-sleep.c, `int14.config` = arch/arm64/configs/crownlte-int14.config,
`psci.c` = drivers/firmware/psci/psci.c, `shim` =
`/mnt/ssd/host-builds/kernel-upgrade/shim-normal-inform-v2/board/samsung/board-crownlte.c`, DTS =
`/mnt/ssd/panic-restart/`, `RE doc` = `/mnt/ssd/host-builds/kernel-upgrade/roadmap/
forced-reset-boot-selection.md`, `4.9 reboot` = `/root/crownlte-hid-kernel/drivers/soc/samsung/
exynos-reboot.c`. PC harness files are in `C:\Users\Patrick\tools\`.

## Findings → sections (r6 review)

| # | Sev | Finding (short) | Where answered |
|---|---|---|---|
| 1 | **BLOCKER** | the arm command extracts only `standby token`, so marker-off P0a/P8 exit 91 before either slot read | A3.5 (the command matches exactly one mode-appropriate setup line and compares its token with the binding, completes both slot reads, then writes), A8.4, A10.2 P0a/P8 (the kernel's -ENODEV after both reads) |
| 2 | HIGH | arm publication, panic entry and acknowledgement can occur in any order | A4.1 (one state word `diag_route`; the notifier's cmpxchg is the cutoff; OFF and FIRING terminal; no disarm or re-arm), A3.5 store step 8, A8.4 (arm outcome `unknown` = live exposure, no fire write, no retry), A10.3 |
| 3 | HIGH | slot guarantee depends on trusted root; the store may publish during a foreign suspend | A3.4 (trust boundary stated once; the summary, A3.5 and A6 S4 refer to it), A3.5 store step 6 (`mutex_trylock(&system_transition_mutex)`), carry list |
| 4 | HIGH | E7 can award a false first-reset PASS | A10.2 (RETURNED vs CAUSE; CAUSE INCONCLUSIVE until the counter's coverage is established or a pre-bounce witness exists; RETURNED gates the next step), A10.1 W5 (corroboration only), A10.3 |
| 5 | MED | the /dev/kmsg marker has limited provenance; retained lines carry a `<priority>` prefix | A3.4 item 2 (marker read back from the log before the reboot request), A10.1 (exact framed marker, prefixed kernel lines in W2, trusted-writer assumption; missing or duplicate → INCONCLUSIVE) |
| 6 | MED | missing fallback clock; conflicting verdicts; P4 precedence | A10.3 (one clock `T_disp` set before dispatch; definite refusal vs unconfirmed request; one row per outcome, first match wins; P4 cancellation row precedes the fire-write row) |
| 7 | MED | owner statement wrong about the first two runs; Odin preflight incomplete | A0 (statement and preface), A3.4 item 4 and A10.4 (Auto Reboot among the checked Start controls), A10 preflight (`boot.img` → BOOT mapping established before P0a) |
| — | cut | reviewer's "cut first" list | A8.1 (p1 watchdog snapshot removed), A8.3, A10.3 (WDT arithmetic and timing diagnostics removed) |

r5 findings 4 and 6 closed; 1, 2, 3, 5 continue as r6 findings 3, 4, 1, 6. Verified for r7 [obs]:
`system_transition_mutex` (include/linux/suspend.h:521) is taken by `enter_state()` with
`mutex_trylock` (kernel/power/suspend.c:689-692); `panic_cpu` is elected at panic.c:334, other CPUs
stop at :375, the chain runs at :383; 4.9's `devkmsg_write` forces LOG_USER and returns the full
count while dropping a rate-limited write (`4.9 printk` = /root/crownlte-hid-kernel/kernel/printk/
printk.c:876-894); r13's `last_kmsg` renders 4.9 lines as `<P>[ sss.uuuuuu]  [C:  task:pid] text`.

---

# Part A: trial kernels (first patch series)

## A0. Owner statement (verbatim; the owner accepts it before P0a)

**ACCEPTED by the owner 2026-11-25 ~19:55 ("accept"), with the revised boot-settings bullet below
(evidence: Astra + Fable second opinions; fresh PARAM/UP_PARAM dumps tools\param-backup-20261125;
stock N960FXXU9FVG2 param.bin identical to the fallback copy). Run-sheet rule added: when a forced
restart is requested, release Power+VolDown as soon as the screen goes black.**

Accepted once, before the first run of this series (P0a). Like every run, P0a and P0x flash a trial
into RECOVERY and reboot the phone into it; P0x also has the owner force a restart on purpose. Both
are marker-off and never armed, so neither can trigger the new reset. **P0b is the first armed run**
(first live exposure). After it, runs arm selectively: P8 is marker-off and never armed; N1, N2,
P1 and P4 arm. I re-read the statement to the owner if a later run changes what it covers.

> In these tests I crash the test system on purpose. The phone is meant to restart into your
> normal system by itself, but I cannot promise that it will.
>
> - **The first two runs leave the new crash restart off.** Like every run, each one puts a test
>   system on the phone and restarts the phone into it. In the second one I will ask you to force
>   a restart on purpose. The new crash restart is switched on for the first time in the third
>   run, and after that only in the runs that need it.
> - **It may stay dark or stuck on the logo** until you force a restart by holding Power and
>   Volume Down. It may also need you to put it in Download Mode and help me restore it from the
>   PC.
> - **Boot settings (revised 2026-11-25).** The phone rewrites its boot settings every time it
>   starts, on normal days too. Each test adds two or three starts, like my earlier tests. If a
>   rewrite is cut off, for example by holding the restart buttons too long, the phone may start
>   into recovery or Download Mode instead of Lineage. I have a fresh, verified copy of those
>   settings, but writing them back has never been tried on this phone.
> - **The restart skips the normal shutdown.** The test system's driver for the phone's internal
>   storage blocks it from writing data there. The storage chip can still power down and do its
>   own upkeep, so damage to the storage or your data is possible.
> - **Leftover settings,** such as paused charging or a wake-up alarm, can stay until your normal
>   system resets them. I check charging and the alarm after every test.
> - **During the tests** keep no USB stick or memory card attached, stay near the phone, and press
>   no buttons unless I ask.

Why each sentence is there (not read to the owner): first two runs = P0a and P0x, each a RECOVERY
flash and reboot; the button press = P0x; third run = P0b; "only in the runs that need it" = P8
stays unarmed (A10.2); no promise = refusals halt (A1.2, A7) and sboot can fail (A1.4); dark until a button =
every halt (A10.4 row 2); Download Mode and the PC = a failed bounce, a wrong slot or a trial still
selected (A1.4, A3.4, A10.4); boot settings = sboot's PARAM save (A1.4) and A10.4's last row; the
copy = `PARAM.img` in the gekko backup, never restored (A10.4); skipped shutdown and storage = A9.1;
leftovers = A9.2; no storage attached = A9.3. No risk size is given on purpose.

## A1. Route and its outcomes

1. **Reset:** PMU SWRESET (0x14060400 = 1). Before it, the panic path **reads** INFORM2 =
   0x12345678 and INFORM3 = 0x12345670 and the reset-disable state (A4.2, now including 0x41c)
   twice, and writes nothing else (A4.3). These are the values the shim writes on every trial boot
   (shim:106-107) and setup and the arm store confirm (A3) [obs]. sboot copies INFORM3's nibble into PARAM
   `REBOOT_MODE` and boots BOOT (Lineage) for 0 (RE doc §1.2, shim:48-57) [obs RE]. After SWRESET,
   RST_STAT bit 29 is set, so the shim does not bounce (shim:86, :109) [obs].
2. **Outcomes other than a clean BOOT** (each logged; each ends in a halt or a known path):

   | Event | What happens | Log / evidence |
   |---|---|---|
   | INFORM not normal at check or recheck | no write; halt | `refused: boot selection %#x/%#x` |
   | reset-disable bit set at check or recheck (incl. 0x41c) | no write; halt | `refused: reset-disable set (...)` |
   | claim held (any role, any CPU, including this one) | no write; halt | `refused: claim held by CPU%d role %s%s` |
   | route not FIRING on the panic CPU (standby → OFF, not set up, chain stopped, P8) | no write; halt (A4.3) | `no panic decision latched; halt` |
   | PMU read faults (SError) on the panic CPU | `nmi_panic()` returns, then `cpu_park_loop()` (traps.c:940-942, panic.c:204-207) [obs]: park, halt | tail ends with `SError Interrupt` |
   | SWRESET written, no reset within 1 s | halt | `SWRESET returned` |
   | sboot's PARAM save fails (A1.4) | this boot still goes to BOOT from memory; PARAM keeps 4 | E6 after the return; the next force restart boots RECOVERY |
   | WDT expires first (only while it runs, i.e. not in s2idle) | WDT reset, then RECOVERY, shim bounce, BOOT (q35, q37) | E7 shows three passes: FAIL (A10.3) |

3. **Reset sources and precedence.** "This driver is the only SWRESET issuer" holds only for the
   trial Linux image, after `device_initcall`, under the S1 configuration and the sleepu-derived DTBs:

   | Source | Arbitrated by | Precedence / outcome |
   |---|---|---|
   | ordinary restart (`machine_restart`, `emergency_restart` → guard) | claim RESTART (A2) | guard prio 255 returns `NOTIFY_STOP` on every path (diag.c:592-610) [obs] |
   | PSCI SYSTEM_RESET/RESET2 | **not registered**: every trial DTB has `compatible = "arm,psci"` (sleepu.dts:218-224) → `psci_0_1_init` (psci.c:711, :766); only `psci_0_2_set_functions` registers the restart handler and `pm_power_off` (psci.c:632-649) [obs] | none. A later DT selecting v0.2+ would add it at prio 129, below the guard; S1 records the compatible |
   | WDT `.restart` (prio 128) | guard runs first, `NOTIFY_STOP` | never reached after `device_initcall` (wdt.c:1598) [obs] |
   | G-POWEROFF reset and **PS_HOLD** low (diag.c:520-559) | claim POWEROFF, taken at handler entry, never released (A2) | the first claimant wins; the loser writes nothing |
   | the panic reset | claim PANIC | as above |
   | CL0 WDT hardware expiry | not arbitrable | wins whenever it fires. **Destination in the tested state only** (INFORM normal, no power-off running): RECOVERY, shim bounce, BOOT (q35, q37) [obs]. If a G-POWEROFF holder already wrote INFORM2 = 0 (`SEC_POWER_OFF`, diag.c:42) and INFORM survives the WDT reset [hw], sboot's `check_pm_status` may choose LPM/charger instead (RE doc §1.1 step 8) [inf]. The panic path refuses while that claim is held, so this is only a power-off that was already running |
   | syscon-reboot (all five DTBs, PMU 0x400 mask 1) [obs] | `# CONFIG_POWER_RESET_SYSCON is not set` (int14.config:2738) [obs] | S1 asserts it |
   | reboot-mode (`SYSCON_REBOOT_MODE`, **tristate**, drivers/power/reset/Kconfig:282-283) | `# CONFIG_SYSCON_REBOOT_MODE is not set` (int14.config:2740) and `# CONFIG_MODULES is not set` (int14.config:764) [obs] | S1 asserts both: no `=y`, no `=m`, no modules |
   | kexec / crash kernel (`__crash_kexec` before the notifiers, panic.c:372-373) | `KEXEC`, `KEXEC_FILE` not set (int14.config:282-283); no `CONFIG_CRASH_DUMP` line [obs] | S1 asserts none of `KEXEC`, `KEXEC_FILE`, `KEXEC_CORE`, `CRASH_DUMP` is `=y` or `=m` |
   | EFI `efi_reboot` (process.c:140-141) | `# CONFIG_EFI is not set` (int14.config:535) [obs] | S1 asserts it |
   | shim (INFORM2/3, bounce SWRESET) | separate firmware, before Linux | not concurrent with Linux |
   | any other restart handler with priority ≥ 255 | none in the tree [inf: r3 grep] | S1 greps the pack's source commit |

4. **sboot after our SWRESET: assumptions and checks (finding 2).** Static RE only (RE doc §1.1-1.3,
   [obs RE, static]; runtime [hw]). Order on every boot: `s5p_check_reboot_mode` (INFORM3
   0x1234567X → env[0], saved when it changes, INFORM3 cleared) → `s5p_check_upload` →
   `s5p_check_download` → env[4] → REBOOT_MODE.
   - **No upload (ramdump):** with DEBUG_LEVEL LOW (0x4f4c) and FORCE_UPLOAD 0, `s5p_check_upload`
     returns 0 (RE doc :44-45). The panic path writes no upload cause: INFORM2 stays 0x12345678 and
     DRAM 0x80000000 is untouched.
   - **No download:** REBOOT_MODE after the sync is 0 (not 1/0xd), env[4] = 0, INFORM3 is not a
     0xabcf SUD value (it is 0x12345670), and no key is held (RE doc :46-48).
   - **Checked before every trial boot** (A9.3), read-only on 4.9 from the LIVE raw env block at
     PARAM offset 0x700000 (magic 0xcafe0003 there; int array at 0x700200). **Correction
     2026-11-25:** the `adv-env.img` file at the start of PARAM (data 0x200, ints 0x400) is the
     factory fallback copy, byte-identical to stock param.bin and holding REBOOT_MODE 4; sboot's
     saves never touch it (verified on a read-only dump, tools\param-backup-20261125, and Fable's
     disassembly: env init falls back to it only when the raw magic is bad). Check: env[0] REBOOT_MODE = 0 before the harness's
     `reboot recovery`, env[2] = 0x4f4c, env[4] = 0, env[0x1c] FORCE_UPLOAD = 0. Only these four
     values are printed. Any other value → no trial boot.
   - **PARAM persistence caveat:** `set_param(0, 0, save=1)` changes the in-memory env, then
     rewrites the env file (RE doc :78-80). A failed save still boots BOOT from memory, so a clean
     return can hide it; E6 after every return shows it, and E6 ≠ 0 stops the series. RECOVERY is
     restored to the bright image after every run, so a later force restart reaches Lineage
     Recovery, not a trial (A10.4). A damaged (not stale) env file is not repaired by restoring BOOT
     or RECOVERY; A0 says so and A10.4's last row covers it.

## A2. Reset claim (r3 finding 1, closed; unchanged)

One exclusive claim covers every PMU section of diag.c that can decide the next boot or end the
system: INFORM writes, DFD/reset-disable writes, SWRESET, and PS_HOLD.

```c
#define CLAIM_FREE		0
#define CLAIM_ISSUED		BIT(31)			/* SWRESET written: terminal */
#define CLAIM(cpu, role)	(((role) << 16) | ((cpu) + 1))	/* cpu + 1 in bits 0..15 */
enum { ROLE_PREPARE = 1, ROLE_RESTART, ROLE_POWEROFF, ROLE_PANIC };
static atomic_t diag_claim = ATOMIC_INIT(CLAIM_FREE);

/* Caller has IRQs off and cannot migrate. Returns 0 or the current holder. */
static int diag_claim_get(int role)
{
	int cur = CLAIM_FREE;

	BUILD_BUG_ON(NR_CPUS >= 0xffff);	/* int14.config:427 NR_CPUS=512 [obs] */
	if (atomic_try_cmpxchg_acquire(&diag_claim, &cur,
				       CLAIM(raw_smp_processor_id(), role)))
		return 0;
	return cur;				/* never taken over */
}
/* Holder only, before any SWRESET write, after its last readback. */
static void diag_claim_put(int role)
{
	atomic_cmpxchg_release(&diag_claim, CLAIM(raw_smp_processor_id(), role), CLAIM_FREE);
}
static void diag_claim_issue(void)		/* holder only, right before writel(SWRESET) */
{
	atomic_or(CLAIM_ISSUED, &diag_claim);
}
```

**State machine:** `FREE` → `HELD(cpu, role)` → either `FREE` (put) or `HELD|ISSUED` (terminal).
- `FREE` → `HELD(me, role)`: any role, by cmpxchg.
- `HELD(c, r)` → `FREE`: only CPU c, with its `put`, which is allowed only **before** any SWRESET
  write and only after the section's last PMU readback has returned [inf: Device-nGnRE ordering to
  the same peripheral; hardware assumption the review accepted].
- `HELD(c, r)` → `HELD(c, r) | ISSUED`: only CPU c, immediately before `writel(1, SWRESET)`.
  **Nothing ever leaves this state.** A SWRESET that returns ends in that CPU's halt.
- **No takeover, ever.** Any role that finds the claim held, including by its own CPU, writes
  nothing and refuses. A holder that is parked, stalled in MMIO, or interrupted on the panic CPU
  makes the panic reset **fail closed** (halt).

**Wrapped sections** (diag.c PMU writes: :198, :201, :233, :260, :295, :500-501, :510, :552 [obs]):

| Section | Role | Context | Claim span | Busy behaviour |
|---|---|---|---|---|
| `diagnostic_prepare_locked` INFORM write + readback (:197-203) | PREPARE | process, mutex held | `local_irq_save` + claim around the writes and `diagnostic_reasons_valid()`; put + restore **before** `diagnostic_stop_locked()` (STOP sleeps) | return false (today's refusal) |
| `diagnostic_restart_final` checks, `diagnostic_dfd_prepare`, recheck, SWRESET (:284-297) | RESTART | IRQs off (process.c:133) | claim before the checks; put on refusal after the last readback; `issue` before :295, never put after | `Diagnostic restart: reset claim held (%#x); refused`, `NOTIFY_STOP` |
| `diagnostic_poweroff()` whole handler (:520-559) | POWEROFF | IRQs off, others stopped | claim at handler entry, never put; `issue` before :510 | `G-POWEROFF: reset claim held (%#x); no PS_HOLD, no reset` then `cpu_relax()` loop |
| panic branch (A4.3) | PANIC | IRQs off, elected panic CPU | claim, never put | refusal lines (A5) |

G-POWEROFF keeps its intentional second reset attempt (:531 then :540) under the same claim. A panic
during an ordinary restart, emergency reset or power-off halts instead of resetting (A4.3, A7).
**Accepted residual (lead ruling 2026-11-25, impl review R2 finding 1):** the restart/power-off path
re-reads `panic_cpu` right after taking the claim and again just before `issue`/SWRESET (and before
each PS_HOLD write) and refuses if another CPU is panicking. A panic elected on a CPU that escaped the
stop IPI *after* that last read meets a reset that is already committed: the outcome is the ordinary
reset (normal boot), and the panic CPU finds the claim held and halts. This cannot be closed without
one CPU waiting on the other, which the panic path must not do. Reach: FAULT (needs a stop-IPI escape
within microseconds of the commit). Scoring: a run that shows both a panic line and an ordinary
restart is INCONCLUSIVE, never a route PASS.

## A3. Guard placement, setup and arming, provenance

1. **The guard stays where it is**: `register_restart_handler(&diagnostic_guard)` at
   `device_initcall` (diag.c:959-965), gated only on the diagnostic node, before
   `platform_driver_register`.
2. **The DT marker governs arming, not Kconfig.** `CONFIG_CROWNLTE_TRIAL_PANIC_RESET=y` is in the
   one trial Image for every trial pack; `samsung,trial-panic-reset` in the DTB decides whether the
   route can be armed (P8 = same Image, DTB without the marker). After the guard registers,
   `diag_panic_setup()` first draws a **per-boot token** (`diag_panic_token = get_random_u64()`; only
   uniqueness matters, not CRNG quality), creates the arm file (A3.5; failure logs `not ready:
   sysfs %d` and nothing can arm), then checks in order, logging the first failure as
   `not ready: <why> token %016llx`:
   1. the boolean property `samsung,trial-panic-reset` present on the diagnostic-restart node the
      guard is gated on (`no gate`); that node's `reg` exactly 0x14060000/0x4000 (`reg`). (Lead
      ruling 2026-11-25, matching r2 C9: a property, not a separate node.)
   2. every available `samsung,exynos9810-ufs` node has `crownlte,read-only-diagnostic`, at least
      one exists (`ufs read-only not configured`; run-time predicate ufshcd.c:3081-3086);
   3. private `ioremap`, kept for life (`ioremap`); INFORM2/3 normal (`boot selection not normal`);
      reset-disable clear including 0x41c (A4.2, `reset-disable set (PMU %#x = %#x mask %#x)`);
   4. `atomic_notifier_chain_register(&panic_notifier_list, &diag_panic_nb)` (`notifier %d`).
   Then `atomic_set_release(&diag_route, RT_STANDBY)` and **`standby token %016llx`**. Standby is
   not ready: only the arm store moves the route to ARMED (A3.5), so a panic in standby turns it
   OFF and halts (A4.1, A4.3). The register values r4 printed here are gone: setup refuses unless
   they are the known values; the values that vary (0x414, 0x408, 0x40c) are printed once at
   `commit`. The state word only moves forward (A4.1). On failure: `iounmap`, the route stays
   `RT_NONE`, the guard is untouched, `return 0`; the arm file stays and refuses (`arm refused: not
   set up`).
   The token binds late log lines (E2) to this boot: the harness records it from dmesg at binding
   (A8.4), it is the arm write's payload (A3.5), and it is printed again in the `armed` line, the
   panic line and the ordinary-restart witness (A4).
3. **Base DTBs** carry the diagnostic node and the UFS read-only property but not the trial marker
   (int14.dts :1225, :2144; the reviewer checked all five) [obs]. A trial Image on a base DTB is
   inert (`not ready: no gate`; the arm write is refused). Daily isolation stays with S3.
4. **Slot provenance: guarantees of the supported workflow and the arm stage, inside one trust
   boundary.**
   - *Why it matters:* an armed trial in BOOT would reset into BOOT, which is the same trial. The
     ordinary return already behaves this way today: `diagnostic_prepare_locked` writes the normal
     pair (diag.c:197-201) [obs], so sboot boots BOOT, and a trial in BOOT returns to itself on
     every PID1 return. A force restart does not help either (REBOOT_MODE 0 selects BOOT). **So a
     trial in BOOT is a Download Mode case with or without this series** (A10.4). With two-stage
     arming (A3.5) the series adds nothing to that loop: the arm command finds BOOT ≠ the daily
     hash and never arms, so that trial's panics halt and its ordinary returns loop as they do today.
   - *Why not a label or a kernel slot check* (r6, closed): the packer refuses header-name changes
     and raw writes bypass labels; the kernel sees no slot (shim DTB, INFORM3 rewritten) and should
     not read BOOT itself. Arming waits for the harness's on-phone slot check (A3.5); shim v3's
     `/chosen` slot stays deferred (A5).
   - *Guarantees of the supported workflow* (A6 S4):
     1. **One trial write path:** rt-op.sh `flash`. Its only target is the constant
        `T=/dev/block/by-name/RECOVERY` (rt-op.sh:77) [obs]. It writes only a private copy whose
        sha256 equals the one run-trial.sh validated against the expected image hash
        (run-trial.sh:123-132, :449; rt-op.sh:470-485) [obs], and journals `done` only after an
        O_DIRECT read-back of RECOVERY matches [obs]. No rt-op op writes BOOT (ops: flash, restore,
        reboot-recovery, reboot-system; rt-op.sh:131) [obs]; `restore` accepts only the pinned
        original `8763860c…` [obs]. The panic-restart run sheet names rt-op.sh as the only way a
        trial image reaches the phone.
     2. **The fenced reboot binds both slots (new).** Today `exec` takes hashes only for flash and
        restore (rt-op.sh:546), and `verify` reads only RECOVERY (rt-op.sh:429-452) [obs]. r6:
        `exec reboot-recovery <id> <boot> <recovery_sha256> <daily_boot_sha256>`, under the lock,
        after admission and **before `start` is journaled**: `blockdev --flushbufs` and an O_DIRECT
        sha256 of RECOVERY (the existing `slothash`) and of `/dev/block/by-name/BOOT`; either
        mismatch or read failure journals `<id> failed reboot-recovery slot-check` and nothing is
        requested. Then the E7 boundary marker `<5>rt-boundary <id>` goes to `/dev/kmsg` (A10.1),
        and rt-op requires `dmesg` to hold exactly one line ending in `rt-boundary <id>` before it
        goes on: 4.9 returns the full count even when it drops a rate-limited write (4.9 printk
        :876-894) [obs]. A failed write or read-back journals `failed … boundary` and nothing is
        requested. Then `start`, `requested` and the reboot as today. The lock is held from the check through the reboot hold (rt-op.sh:22-29, :487-517)
        [obs], so no rt-op write fits in between. `reboot-system` keeps today's arguments. `verify`
        gains the `boot <sha256>` line from r5.
     3. **BOOT pinned in run-trial.sh:** the pack manifest carries `daily_boot_sha256`; the
        preflight and the post-flash check refuse unless BOOT reads as that hash (today it only
        logs BOOT, run-trial.sh:467-469 [obs]).
     4. **Odin only restores, checked at Start** (A10.4): `rollback\ODIN-ALLOWLIST.txt` lists
        `bright-recovery.tar` (RECOVERY `8763860c…`) and `daily-boot.tar` (BOOT `4588811e…`, since 2026-11-25), each
        with tar sha256, member name, member size and member sha256. Today odin-ui.ps1 `setap`
        hard-codes `bright-recovery.tar` and `start` presses Start (control 1028) with no check
        (rollback/odin-ui.ps1:5, :38-63) [obs]. r6: `setap <name>` takes an allowlist name;
        `start` refuses unless, read right before it presses Start: the AP field (control 1042)
        holds the full path of an allowlisted file, BL/CP/CSC are empty, Re-Partition, Nand Erase
        and **Auto Reboot** are unticked, and the file's sha256 and `tar -tv` member list match the
        allowlist. The control IDs of BL/CP/CSC and the three option boxes come from one `status`
        dump with Odin open and no phone attached [inf: not yet dumped]. `daily-boot.tar` is relied
        on only after its `boot.img` → BOOT mapping is established (A10 preflight). Trial packs are never made into tars (S4).
     5. **No hand writes of trial images:** the existing manual restore writes only the bright image
        to RECOVERY (RUN-SHEET-modem-r13.md:621-648) [obs]; the panic-restart run sheet forbids any
        other dd to a boot slot.
     6. **Arming only after an on-phone slot check** (A3.5), which does not depend on 1-5.
   - **Trust boundary (stated once; the summary, A3.5, A6 S4 and A10.1 refer here).** Trusted:
     root on the phone (trial and 4.9) and the supported harness workflow, items 1-6. The kernel
     checks only who writes the arm file (mode 0200, `CAP_SYS_ADMIN`) and that the payload is this
     boot's token. The token is printed in dmesg, so any root writer can arm, and the kernel cannot
     tell whether the writer ran the slot checks. The slot guarantee therefore holds for the
     supported workflow, not against root. *Out of workflow:* raw `adb shell dd` to a boot slot, a
     hand-picked Odin archive, fastboot or Heimdall (binaries present on the PC; no configured write
     path for this handset [obs reviewer]) bypass 1-5; item 6 still keeps such a trial in BOOT
     unarmed (its panics halt; it needs Download Mode and `daily-boot.tar`, A10.4, as without this
     series). Not defended: a root writer who also hand-writes the token, and an unknown firmware
     path that boots BOOT content while RECOVERY is selected (none known).

5. **Two-stage arming (finding 1, finding 3; the project lead's decision).**
   - **Stage 1, kernel, at boot:** setup ends in *standby* (A3.2). The kernel never arms itself.
     In standby every panic halts with no PMU write (A4.1 turns it OFF, A4.3 halts).
   - **Stage 2, harness, on the phone:** one root-only write of this boot's token to
     `/sys/kernel/crownlte_trial_panic_reset/arm` (mode 0200), sent only inside one device-side
     command (one `adb shell`, root), in the runs A8.4 lists (marker-on runs to arm; P0a and P8 to
     prove the refusal). `<setup line>` is the mode-appropriate setup line from the binding:
     `standby` for `panic_reset: on`, `not ready: no gate` for `off`.
     ```sh
     b=$(cat /proc/sys/kernel/random/boot_id)
     [ "$b" = "<bound boot_id>" ] || { echo "arm: boot mismatch"; exit 90; }
     d=$(dmesg)
     n=$(printf '%s\n' "$d" | grep -cE 'trial panic reset: (standby|not ready: .*) token [0-9a-f]{16}$')
     m=$(printf '%s\n' "$d" | grep -cE 'trial panic reset: <setup line> token <bound token>$')
     [ "$n" = 1 ] && [ "$m" = 1 ] || { echo "arm: token mismatch $n $m"; exit 91; }
     hb=$(slot_sha BOOT) || { echo "arm: BOOT read failed"; exit 94; }
     hr=$(slot_sha RECOVERY) || { echo "arm: RECOVERY read failed"; exit 94; }
     [ "$hb" = "<daily_boot_sha256>" ] || { echo "arm: BOOT mismatch"; exit 92; }
     [ "$hr" = "<recovery_sha256>" ] || { echo "arm: RECOVERY mismatch"; exit 93; }
     echo "arm: writing"
     printf '%s' "<bound token>" > /sys/kernel/crownlte_trial_panic_reset/arm; echo "arm: rc=$?"
     dmesg | grep 'trial panic reset: ' | tail -n 3
     ```
     Exactly one setup-outcome line may exist, and it must be the expected one with the bound
     token; both slots are read in full before either is compared, and the write comes last. In a
     marker-off run the write reaches the kernel and gets `arm refused: not set up (-19)` (A10.2
     P0a, P8). `slot_sha` resolves the partition by `PARTNAME=` in `/sys/class/block/*/uevent`
     (exactly one match), reads the whole partition (`dd iflag=direct` if the trial's dd supports
     it, else a plain read; the trial reads neither slot earlier and its UFS is read-only, A9.1) and
     returns non-zero unless the byte count equals the partition size and every stage succeeded.
     Exact resolution, full-length reads and read-error propagation are code-review items (carry
     list); P0a proves the reads on hardware. Output, exit codes and the shell's error text are
     logged as for every write (A8.4).
   - **Kernel `arm` store** (patch 2, A5), every refusal line ending in the returned value:
     1. `!capable(CAP_SYS_ADMIN)` → `-EPERM`, not consumed;
     2. `atomic_xchg(&diag_arm_consumed, 1)` already 1 → `arm refused: duplicate (-114)`; the first
        authorised write consumes the one-shot, whatever its content;
     3. exactly 16 chars `[0-9a-f]`, optional single `\n` → else `arm refused: malformed (-22)`;
     4. `atomic_read_acquire(&diag_route) == RT_NONE` → `arm refused: not set up (-19)`;
     5. value = `diag_panic_token` → else `arm refused: wrong token (-13)`;
     6. `mutex_trylock(&system_transition_mutex)` fails → `arm refused: suspend in progress (-16)`.
        Held through step 8. `pm_suspend()` takes the same mutex by trylock (suspend.c:689-692)
        [obs], so the store never publishes during a system transition, and a suspend that starts
        meanwhile gets `-EBUSY`;
     7. A4.2's read-only checks again (reset-disable incl. 0x41c, INFORM normal) → else `arm
        refused: reset-disable set (PMU %#x = %#x mask %#x) (-5)` or `arm refused: boot selection
        %#x/%#x (-5)` (`-EIO`);
     8. `atomic_read(&panic_cpu) != PANIC_CPU_INVALID`, or `atomic_cmpxchg(&diag_route,
        RT_STANDBY, RT_ARMED)` finds anything but STANDBY → `arm refused: panic in progress (-16)`;
        else **`armed token %016llx`**. Unlock, return the count.
   - **What this gives, within the A3.4 trust boundary:** no route without a full read of both
     slots in the same shell as the write; nothing in the trial writes UFS (A9.1), so the slots
     cannot change between them. A stale command from another boot fails the boot_id and token
     checks. The cutoff between the arm and a panic is the notifier's cmpxchg (A4.1): a panic
     decided first leaves OFF, which the store cannot leave; one decided after the store's cmpxchg
     takes the fully checked route, even if the `armed` line never reaches the harness (A8.4
     `unknown`). No disarm or re-arm within a boot. Sleep runs arm before the store suspends (P4's
     arm write precedes its `p4` write; s2i packs have no plan-driven suspend). Early-boot coverage
     stays deferred (A5).
   - **One deviation** (kept from r5): an unarmed panic halts through A4.3's panic-CPU branch, not
     today's ordinary guard branch. Same outcome (a halt), narrower path.

## A4. Panic path

### A4.1 Notifier and the route state word (r6 finding 2)
One word holds setup, arming and the panic decision; the arm store and the notifier both move it
only by cmpxchg:
```c
enum { RT_NONE, RT_STANDBY, RT_ARMED, RT_FIRING, RT_OFF };
static atomic_t diag_route = ATOMIC_INIT(RT_NONE);
/* NONE -> STANDBY (setup) -> ARMED (arm store, A3.5 step 8) -> FIRING (notifier)
 * STANDBY -> OFF (notifier).  FIRING and OFF are terminal; nothing returns to STANDBY. */

/* diag_panic_nb, priority INT_MAX */
if (atomic_read(&panic_cpu) != raw_smp_processor_id())
	return NOTIFY_DONE;				/* not the panic CPU */
if (atomic_cmpxchg(&diag_route, RT_STANDBY, RT_OFF) != RT_ARMED)
	return NOTIFY_DONE;				/* the cutoff: now OFF, or NONE/FIRING/OFF */
WRITE_ONCE(panic_timeout, 1);			/* BEFORE FIRING: FIRING implies 1 s */
if (atomic_cmpxchg(&diag_route, RT_ARMED, RT_FIRING) == RT_ARMED)
	pr_emerg("trial panic reset: panic on CPU%d token %016llx; restart in 1 s through the guard\n",
		 raw_smp_processor_id(), diag_panic_token);
return NOTIFY_DONE;
```
- **The cutoff is the notifier's first cmpxchg.** If it finds STANDBY, the route is OFF for the
  rest of the boot and the store's later STANDBY → ARMED fails (`panic in progress`). If it finds
  ARMED, the store published before it, after all its checks; the panic resets. Every order of
  arm store, panic election and acknowledgement ends in one of these two. The store's own
  `panic_cpu` read (A3.5 step 8) only turns most late writes into a clean refusal; other CPUs are
  stopped before the chain runs (panic.c:375, :383) [obs], and a store CPU that missed the stop
  still loses at the word.
- **One decision per boot**, on the elected panic CPU. ARMED is left only by the notifier.
- **Timeout window closed:** `panic_timeout = 1` is stored before FIRING is published, in program
  order on the same CPU. A same-CPU re-entry sees ARMED (it rewrites the timeout and wins FIRING),
  or FIRING with the timeout already 1, or OFF. It cannot inherit `panic=30` with FIRING.
- If FIRING is never published (an earlier INT_MAX notifier returned `NOTIFY_STOP`,
  notifier.c:92-100; standby; setup failed; P8), the guard halts (A4.3). A stored timeout of 1
  without FIRING only shortens the wait before that halt.
- **`panic_timeout` written by a surviving CPU** (sysctl.c:1614-1619) after the notifier: 0 means no
  `emergency_restart()`, a halt; a larger value a longer wait; a negative value an immediate restart
  through the same guard. No value changes *where* the reset goes.

### A4.2 Reset-disable and boot-selection checks, read-only (finding 2)
`diag_reset_blocked(pmu, &off, &val, &mask)` returns true on the first set bit of:
- 0x500 RESET_SEQUENCER_CONFIGURATION & (BIT(0) | BIT(9)|BIT(10)|BIT(11) | 0xf<<24)
  (diag.c:31-32; wdt.c:96, :104-107) [obs];
- 0x3c0c + i·0x10 & 0x3300 and 0x3c4c + i·0x10 & 0x1100, i = 0..3; 0x3c8c & 0x84040000
  (diag.c:244-258; wdt.c:99-111) [obs];
- **0x41c CPU_RESET_DISABLE_FROM_SOFTRESET & 0x3** (PEND_LITTLE bit 0, PEND_BIG bit 1;
  4.9 reboot:76, :87-89) [obs]. The known-clear state is 4.9's `DEFAULT_VAL_CPU_RESET_DISABLE`
  0xFFFFFFFC, whose low two bits are 0; 4.9 clears exactly those bits when they differ
  (4.9 reboot:195-198) [obs]. Neither diag.c nor this series writes 0x41c. Its value on a trial boot
  is unknown [hw]: if a low bit is set at setup, P0b shows `not ready: reset-disable set (PMU
  0x41c = …)` and the series stops for a design change. That fails closed.

The existing SWRESET paths clear the first two groups before SWRESET when DFD is armed
(`diagnostic_dfd_prepare`, diag.c:237-261) [obs]. The panic path **never clears** anything: a set
bit means refusal. `diag_boot_selection_normal()` reads INFORM2 and INFORM3 and compares them with
the normal pair. 0x414 & 0x3 (CPU reset disable **from WDT reset**, wdt.c:95, :108; 4.9 reboot:77)
and the CL0 WDT route bits 0x408 and 0x40c bit 24 (wdt.c:394-403) [obs] are **logged at commit,
not gating**: they govern the WDT reset, not SWRESET.

### A4.3 Guard panic branch (first statement of `diagnostic_restart_guard`; finding 6)
```c
if (atomic_read(&panic_cpu) == raw_smp_processor_id()) {	/* this CPU is panicking */
	if (atomic_read(&diag_route) == RT_FIRING)
		return diag_panic_reset();		/* always NOTIFY_STOP */
	pr_emerg("trial panic reset: no panic decision latched; halt\n");
	return NOTIFY_STOP;				/* no PMU write, no ordinary branch */
}
pr_emerg("trial panic reset: ordinary restart token %016llx\n", diag_panic_token);
/* ordinary branch as today */
```
- **On the panic CPU the ordinary branch is never taken**, so an ordinary or emergency preparation
  published before the panic cannot reset it. A7 and A4.4 call every such case a halt, and now it is
  one. (Compiled only with the option; daily images are unchanged.)
- The `ordinary restart token` line is the **ordinary-return witness** for P0a, P0b and the negatives
  (A10.2). It is printed on every ordinary restart of a trial build, after device shutdown.

`diag_panic_reset()`, with no locks, regmap, `of_*`, allocation or ctx, using only the private map:
1. `diag_claim_get(ROLE_PANIC)`; held → `refused: claim held by CPU%d role %s%s` (`%s` =
   ` (SWRESET issued)` if ISSUED) or `refused: re-entered` if the holder is this CPU with PANIC.
2. **Check:** `diag_reset_blocked()` → `refused: reset-disable set (...)`;
   `diag_boot_selection_normal()` → `refused: boot selection %#x/%#x`.
3. Read 0x414, 0x408 and 0x40c for the log only.
4. `commit on CPU%d: INFORM normal, reset-disable clear, WDT-PMU disable %#x mask %#x pend %#x`.
5. **Recheck** step 2 with reads only. A change logs `refused: changed after commit (...)`.
6. `diag_claim_issue(); dsb(sy); writel(1, pmu + SWRESET); dsb(sy); mdelay(1000);` then
   `SWRESET returned`. Return `NOTIFY_STOP`, then the halt.

MMIO: 29 reads (r4's 27 plus 0x41c at check and recheck), **1 write**. Residue if anything stops
part-way:

| Stops at | PMU state left behind |
|---|---|
| steps 1-5 (refusal, fault or stall) | unchanged: nothing was written; a later WDT or button reset goes where it would have gone without this series |
| step 6, SWRESET write not effective | unchanged except SWRESET, which the PMU self-clears [inf]; claim terminal; halt |

**Timing:** the 1 s wait starts after the notifiers, `kmsg_dump(PANIC)` and the console flush
(panic.c:387, :412) [obs]; no verdict uses timing.

### A4.4 Nesting and re-entry (one rule, finding 6)

**Rule:** the first `panic()` instance on the panic CPU to reach the guard with the route FIRING and
the claim FREE resets. Every other case halts with no PMU write.

| Case | Path | Outcome |
|---|---|---|
| same-CPU nested `panic()` before the first notifier pass | panic.c:336 lets it through; its pass decides (A4.1) | **reset** (fresh, fully checked attempt; nothing written yet) |
| same-CPU nested `panic()` after FIRING, before the guard | route FIRING (timeout already 1); claim FREE | **reset** |
| nested `panic()` whose notifier pass is cut off by an earlier `NOTIFY_STOP` | route not FIRING | halt (`no panic decision latched; halt`) |
| nested panic from inside `diag_panic_reset()` (synchronous abort in MMIO → `die()` → `panic()`) | claim held by this CPU with PANIC | halt, `refused: re-entered`. A second fault inside `die()` can deadlock on `die_lock` first (traps.c:218-238): halt with no line |
| SError on the panic CPU | `nmi_panic()` returns → `cpu_park_loop()` [obs] | halt (park); tail ends in `SError Interrupt` |
| panic during an ordinary PREPARE/RESTART/POWEROFF section | claim held | halt, `refused: claim held …` |
| panic while an ordinary or emergency preparation is published but no section is running | the route word decides; ordinary branch never used on the panic CPU | FIRING → reset; otherwise halt |
| a losing panic CPU | `panic_smp_self_stop()` (panic.c:337) or the stop IPI | parks; holds no claim unless it was inside a section → the winner halts |

The *test* of nested panics (P3) stays deferred; the behaviour above is what this series ships.

## A5. Patch series, files, size, log lines

| Patch | Files / functions | LOC |
|---|---|---|
| 1 claim | diag.c: `diag_claim_get/put/issue`, wrap `diagnostic_prepare_locked`, `diagnostic_restart_final`, `diagnostic_poweroff` (A2). No behaviour change without contention | ≈40 |
| 2 trial panic route | drivers/soc/samsung/Kconfig `CROWNLTE_TRIAL_PANIC_RESET` (default n, depends on `EXYNOS9810_DIAGNOSTIC_RESTART && SCSI_UFS_CROWNLTE_DIAGNOSTIC_RO && PM_SLEEP`); diag.c: `diag_panic_setup()` with token, ending in standby, `diag_reset_blocked()` incl. 0x41c, `diag_boot_selection_normal()`, the `diag_route` word and notifier (timeout first, A4.1), `diag_panic_reset()`, guard branch with panic-CPU halt and ordinary witness line, exported `crownlte_trial_panic_reset_ready()` (= ARMED); **`/sys/kernel/crownlte_trial_panic_reset/arm`** (kobject under `kernel_kobj`, one 0200 attribute, the A3.5 store with the transition-mutex trylock) | ≈175 |
| 3 trigger | new drivers/soc/samsung/crownlte-panic-test.c, Kconfig `CROWNLTE_PANIC_TEST` (default n, depends on 2, `S3C2410_WATCHDOG`, `SUSPEND` and `!PM_AUTOSLEEP`), Makefile (A8): caller identity, `-ECANCELED` noirq path, bound check, returned errno in every refusal line; no p1 snapshot | ≈125 |
| 4 WDT lifetime | wdt.c: `.suppress_bind_attrs = IS_ENABLED(CONFIG_CROWNLTE_PANIC_TEST)` in `s3c2410wdt_driver` (:1943-1952 has neither it nor `.remove`) [obs] (A8.3) | 1 |
| 5 packaging and harness (not kernel) | gekko `/mnt/ssd/int16-tools/check-panic-pack.sh` (S1-S4); run-trial.sh BOOT pin; rt-op.sh `exec reboot-recovery` slot check and boundary line, `verify` boot line; arm command; per-write device command; E7 window parser; odin-ui.ps1 `setap <name>` and checked `start` | ≈110 pack script + ≈240 harness lines |

**Kernel ≈340 LOC** (r6 ≈345): the state word replaces two flags and the latch (no net size), the
store gains the trylock and the `panic_cpu` read (+5), and the p1 snapshot is cut (−10). Harness
≈240 lines (+10: the arm command's line match and outcome classes, the marker read-back, the Auto
Reboot check). Each patch goes through the usual Opus/Sol A/B and Sol review loop, with A2/A3.5/A4 as the
review checklist. The harness patches (rt-op.sh, odin-ui.ps1, run-trial.sh) get their own Sol
review, as rt-op.sh rounds always have.

**Deferred to later series, without weakening this one:**
- reset from inside the notifier; reset after a fault inside `diag_panic_reset()`; early-boot
  coverage before `device_initcall` and before the arm write (all halt, A7);
- tests N3 (deep negative), P2/P5/P6/P7, P3 (nested), and panics inside `s2idle_loop()`/cpuidle C2
  (A10.5). Until then the trigger refuses deep (A8.2 gate);
- shim v3: slot in `/chosen` and a pre-bounce RST_STAT record (A3.4); until then CAUSE stays
  INCONCLUSIVE unless the sboot counter's coverage is established (A10.2);
- daily panic policy (Part B).

**Log lines** (prefix `trial panic reset: `; the harness greps these exact strings):
`standby token %016llx` · `not ready: <reason> token %016llx` with reasons `no gate`, `reg`, `ufs
read-only not configured`, `ioremap`, `boot selection not normal`, `reset-disable set (PMU %#x = %#x
mask %#x)`, `notifier %d`, `sysfs %d` · `armed token %016llx` · `arm refused: <why> (%d)` with
`duplicate`, `malformed`, `not set up`, `wrong token`, `suspend in progress`, `reset-disable set (PMU
%#x = %#x mask %#x)`, `boot selection %#x/%#x`, `panic in progress` · `panic on CPU%d token %016llx; restart in 1 s through the guard` · `no
panic decision latched; halt` · `ordinary restart token %016llx` · `commit on CPU%d: INFORM normal,
reset-disable clear, WDT-PMU disable %#x mask %#x pend %#x` · `refused: claim held by CPU%d role
%s%s` · `refused: re-entered` · `refused: boot selection %#x/%#x` · `refused: reset-disable set (PMU
%#x = %#x mask %#x)` · `refused: changed after commit (...)` · `SWRESET returned`.
Trigger lines (prefix `panic-test: `) are in A8.

## A6. Packaging assertions (`check-panic-pack.sh`, fails the pack build)

- **S1 (all images):** the build `.config` has `# CONFIG_MODULES is not set` (finding 8;
  int14.config:764 [obs]) and neither `=y` nor `=m` for `POWER_RESET_SYSCON`, `SYSCON_REBOOT_MODE`,
  `KEXEC`, `KEXEC_FILE`, `KEXEC_CORE`, `CRASH_DUMP`, `EFI`, `KGDB` or `ARM64_PSEUDO_NMI`; and
  `# CONFIG_PM_AUTOSLEEP is not set` (int14.config:548 [obs]). `strings Image` has no
  `syscon-reboot` driver string. A grep of the pack's source commit finds no
  `register_restart_handler`/`SYS_OFF_MODE_RESTART` registration at priority ≥ 255 other than the
  guard. The manifest records the DTB's `/psci` compatible (A1.3 table row).
- **S2 (trial packs):** one rule per direction:
  - DTB has `samsung,trial-panic-reset` ⇒ config `CROWNLTE_TRIAL_PANIC_RESET=y`;
  - manifest `panic_reset: on|off` equals marker presence (fdtget);
  - DTB has `/chosen crownlte,panic-test-nonce` ⇒ config `CROWNLTE_PANIC_TEST=y`;
  - manifest `panic_test` equals nonce presence; nonce 16 lowercase hex, no reservation yet (A8.4);
  - **retained console kept (finding 4):** `/chosen bootargs` contains `no_console_suspend`
    (sleepu.dts:1916 [obs]); the ramoops node is `ramoops@fed10000` with `reg` size 0x8000,
    `console-size` 0x4000 (sleepu.dts:1968-1973 [obs]); config has `CONFIG_PSTORE_RAM=y` and
    `CONFIG_PSTORE_CONSOLE=y` [inf: lines not reread; S2 asserts].
  - manifest carries `daily_boot_sha256` (A3.4), 64 lowercase hex.
- **S3 (daily images):** unchanged: both options `is not set`; `strings Image` contains neither
  `trial panic reset:` nor `panic-test:`; the DTB has no `samsung,trial-panic-reset`, no
  `crownlte,panic-test-nonce`, no `samsung,trial-*` and no `crownlte,trial-*` property.
- **S4 (provenance, replaces r4's header-name rule; A3.4):**
  - the pack output holds `recovery.img` and `manifest.json` only; any `.tar`, `.tar.md5` or
    `boot.img` in it fails the pack;
  - the manifest's `recovery_sha256` is the expected hash passed to run-trial.sh (4th argument or
    `EXPECT_IMG_SHA256`, run-trial.sh:3-13, :123-132 [obs]); run-trial.sh refuses a pack without
    `daily_boot_sha256`;
  - harness rules: BOOT = `daily_boot_sha256` in the preflight, after the flash, in the final
    fenced verify (rt-op.sh `verify` boot line) and inside `exec reboot-recovery` before `start`
    (with RECOVERY = `recovery_sha256`); Odin only with an allowlisted tar
    (`rollback\ODIN-ALLOWLIST.txt`), checked by odin-ui.ps1 `start` at Start; no other trial write
    path; the arm write only inside the A3.5 command (arming in `panic_reset: on` packs; P0a and P8
    send it to prove the refusal). These hold within the A3.4 trust boundary.

- **Lead ruling 2026-11-25 (impl reviews R4, R6): golden gates replace property-by-property rules.**
  (a) DTB: a trial DTB must equal the validated sleepu base (sha256 `09d59e45…`) with exactly one
  A10 variant applied, **no-sleep** (the three plan/override properties removed) or **s2i**
  (`samsung,trial-sleep-plan` removed), plus the nonce (always required: every A10.2 run has a
  nonce, so `panic_test: on` in every trial pack) and the marker iff `panic_reset: on`. The
  unmodified sleepu DTB (unattended sleep plan) fails. Manifest `dtb_variant: no-sleep|s2i` must
  match the DTB. (b) Config: the Image's embedded config must equal a validated base config except
  an explicit, commented allowlist (the two panic options and what they need, and
  `CONFIG_LOCALVERSION_AUTO=y`). (c) Image ↔ source: the trial (and daily) Image is built with
  `CONFIG_LOCALVERSION_AUTO=y`; its banner's `-g<hash>` must be a prefix of the checked commit and
  carry no `-dirty`. A deliberate change to any golden input updates its pinned hash.

## A7. Still uncovered (all halts; consistent with A4.4)

1. Before this driver's `device_initcall`, in standby and before the arm write: the guard halts on
   the panic CPU (A4.3) or, before the guard registers, today's PSCI-less WDT path or halt. With
   two-stage arming this covers every early-boot panic and every panic before the harness's arm
   command (A3.5).
2. Before `panic()`: `die()` under `die_lock` (a second fault deadlocks, traps.c:218-238); the buddy
   hard-lockup detector's wait; hangs that never panic (plain s2idle hang); oops in process context
   (`# CONFIG_PANIC_ON_OOPS is not set`, int14.config:5926 [obs]).
3. Inside `panic()` in s2idle: a stall in printk, `dump_stack`, other notifiers, `kmsg_dump` or a
   console. Outside s2idle the WDT bounds these (and E7 then shows three passes).
4. Every halt in A1.2 and A4.4: claim held, fault inside `diag_panic_reset()`, SError park, nested
   fault in `die()`, chain stop before FIRING, `panic_timeout` set to 0, not ready.
5. A CPU coming online runs its starting callbacks before it is online; `smp_send_stop()` cannot
   stop it (smp.c:1171-1183) [obs]. It can reach a PMU write only through the claim, so the panic
   reset halts.
6. **P4 covers one point only:** a panic in s2idle `suspend_noirq`, before `s2idle_loop()`, with the
   CL0 WDT stopped and its PMU route masked. Not inside `s2idle_loop()` with other CPUs in cpuidle C2
   or a cluster powered down [hw]; that is the later series.

## A8. Trigger `crownlte-panic-test`

### A8.1 Interface (findings 3, 7)
- **Built only with `CROWNLTE_PANIC_TEST=y`.** S3 rejects it in daily images. Without `/chosen
  crownlte,panic-test-nonce` it registers nothing and logs `panic-test: no nonce: disabled`. With a
  nonce it logs `panic-test: pack <nonce>` at init. The nonce identifies the pack; it is not a
  secret.
- **File** `/sys/kernel/crownlte_panic_test/fire`, mode 0200. The test platform device and driver
  are registered at `late_initcall` with `.suppress_bind_attrs = true`; probe sets `pt_bound`. The
  device never calls `device_enable_async_suspend()`, so its noirq callback runs synchronously in
  the suspending task (`is_async()`, drivers/base/power/main.c:678-680, sync call at :1419) [obs].
- `store()` runs, and **every refusal line ends with the value the store returns** (`(%d)`), so the
  device's dmesg carries the numeric errno the writer got (A8.4). Each refusal is one helper,
  `return pt_refuse(why, -E)`, which logs and returns the same value; the p4 path logs its final
  value once (A8.2):
  1. `!capable(CAP_SYS_ADMIN)` → `-EPERM`, not consumed;
  2. `atomic_xchg(&pt_consumed, 1)` already 1 → `refused: duplicate (-114)` (`-EALREADY`). The first
     authorised write consumes the one-shot, whatever its content;
  3. exact parse: 16 chars `[0-9a-f]`, one space, `p1` or `p4`, optional single `\n` → else
     `refused: malformed (-22)`;
  4. nonce `memcmp` with the DT → else `refused: wrong nonce (-13)`;
  5. `crownlte_trial_panic_reset_ready()` (route ARMED, A3.5) → else `refused:
     panic reset not ready (-19)`;
  6. `pt_bound` → else `refused: test device not bound (-19)`;
  7. `p1`: log `panic-test: firing p1 pack <nonce>`, then `panic("crownlte panic-test p1")`. No
     watchdog snapshot (cut in r7; no verdict used it);
  8. `p4`: the snapshot is **required** → false → `refused: no watchdog snapshot (-19)`; saves
     `st.wtdat` and the WTCON prescaler for the noirq validity check; then A8.2.

### A8.2 p4: one s2idle attempt, bound to the writing task, never sleeping on a cancel (finding 3)
```c
enum { PT_IDLE, PT_ARMED, PT_FIRING, PT_DONE };
static atomic_t pt_state = ATOMIC_INIT(PT_IDLE);
static struct task_struct *pt_task;

/* store(), p4 */
WRITE_ONCE(pt_task, current);
atomic_set_release(&pt_state, PT_ARMED);		/* only after a valid write */
pr_info("panic-test: p4 pack %s: entering s2idle\n", nonce);
ret = pm_suspend(PM_SUSPEND_TO_IDLE);			/* autosleep compiled out (S1) */
rc = ret ? ret : -EAGAIN;				/* any return means no firing */
if (atomic_cmpxchg(&pt_state, PT_ARMED, PT_DONE) == PT_ARMED)
	pr_info("panic-test: p4 cancelled: suspend returned before noirq\n");
pr_info("panic-test: p4 store returns (%d)\n", rc);	/* the value the writer gets */
return rc;

/* test device .suspend_noirq */
if (atomic_read_acquire(&pt_state) != PT_ARMED)
	return 0;					/* no test attempt: not ours */
if (current != READ_ONCE(pt_task))			/* a foreign or async caller */
	return pt_cancel("foreign caller");		/* -ECANCELED */
if (atomic_cmpxchg(&pt_state, PT_ARMED, PT_FIRING) != PT_ARMED)
	return 0;
gates: pm_suspend_target_state == PM_SUSPEND_TO_IDLE   else pt_cancel("wrong state")
       s3c2410wdt_crownlte_state(&st) true              else pt_cancel("no watchdog snapshot")
       st.wtdat == saved && st.wtdat != 0 && prescaler unchanged  else pt_cancel("watchdog read invalid")
       !st.enabled                                       else pt_cancel("watchdog running")
pass → pr_emerg("panic-test: p4 firing pack %s in s2idle suspend_noirq: WTCON %#x WTDAT %#x WTCNT %#x\n")
       → panic("crownlte panic-test p4");

/* pt_cancel(why): set PT_DONE; log "panic-test: p4 cancelled: <why>"; return -ECANCELED */
```
- **Logged errno = returned errno (r5 finding 5):** the noirq lines name the reason only; the one
  line carrying a number is `p4 store returns (%d)`, printed with the value the store returns. A
  cancelled attempt therefore shows `p4 cancelled: <why>` followed by `p4 store returns (-125)`; a
  suspend that returned 0 without our noirq shows `(-11)` (`-EAGAIN`), never `(0)`.
- **A gate failure aborts the suspend — verified** (r5 review, at c7268c48b): `dpm_noirq_suspend_devices`
  waits for outstanding async noirq work and calls `dpm_resume_noirq()` on error
  (drivers/base/power/main.c:1395-1461); `suspend_enter()` logs `noirq suspend of devices failed`,
  continues through early and normal resume, skips `s2idle_loop()`, and the error returns to the
  store (kernel/power/suspend.c:470-477, :533-595, :664-725) [obs reviewer]. The WDT takes part
  through its normal `.resume`, which re-enables the counter. So the store always returns on a
  cancel: either the panic fires or the writer gets an errno.
- **Attempt identity:** ARMED exists only while the store's own `pm_suspend()` runs, and the noirq
  callback acts only for `current == pt_task`. A foreign suspend that holds the transition lock
  when the store arms (the store then gets `-EBUSY`) reaches our noirq with another task and is
  aborted once with `-ECANCELED`, which is harmless; it never fires. If the PM core ever ran our
  callback asynchronously, it would cancel every attempt: INCONCLUSIVE, fail closed.
- **Unchanged from r6:** `pm_suspend()` from the store as `state_store()` does, with `!PM_AUTOSLEEP`
  (S1); the writing task is the suspending task; the late_initcall device's noirq runs after the
  WDT's `.suspend` stopped the counter (wdt.c:1842-1849) [obs]; the deep-state gate stays.

### A8.3 Watchdog snapshot reuse (findings 4, 8)
The trigger has no MMIO mapping of its own. It calls the existing `s3c2410wdt_crownlte_state()`
(wdt.c:1480-1499) [obs] from the store (process context) and from noirq, never from the panic path.
- **Lock caveat (corrects r4):** the function reads WTCON, WTDAT, WTCNT and the timeout **without**
  `wdt->lock`; only `s3c2410wdt_pet_refused()` inside it takes the lock (wdt.c:676-687) [obs]. A
  heartbeat change between the reads can mix old and new values. Consequence: the p4 gate uses
  ENABLE from one WTCON read, and a mixed WTDAT can only fail the equality check, which cancels
  (fail closed). p1 takes no snapshot.
- **Side effect:** the snapshot may latch `pet_stopped`/`deadline_hit` in software one ping early
  (wdt.c:575-588, :614-629) [obs]; no hardware register is written.
- **Lifetime:** the published pointer is cleared by a devm action on unbind (wdt.c:1361-1365) and
  the driver has no `.suppress_bind_attrs` [obs]. Patch 4 sets it **only in builds with the
  trigger** (`IS_ENABLED(CONFIG_CROWNLTE_PANIC_TEST)`), so the guarded instance cannot be unbound
  under a reader there; other builds keep today's behaviour. Publication is the last step of probe
  (wdt.c:1679) [obs].
- **Valid read:** WTDAT nonzero and equal to the store's value, and the WTCON prescaler unchanged.
  A clock-gated block returning zeros fails this check and cancels [hw].

### A8.4 Harness: reservation, binding, arm, per-write commands (findings 1, 7; r5 findings 1, 5)
- **Reservation:** before any write for a pack, the harness creates
  `C:\Users\Patrick\tools\panic-test-ledger\<nonce>` with `[IO.File]::Open(path, 'CreateNew')`
  (atomic; refuses if it exists). It holds `<UTC> pack-sha256 nonce step planned-writes` and is
  flushed. The planned writes include the arm write (A3.5) in every run that sends it. After
  binding the ledger gets one more line: `boot_id token kernel-version`.
- **Binding** (read over adb once per trial boot, before any write; any mismatch → no write, run
  INCONCLUSIVE):
  - `/proc/device-tree/chosen/crownlte,panic-test-nonce` equals the reserved nonce;
  - `/proc/version` equals the manifest's kernel version string;
  - dmesg has `panic-test: pack <nonce>` and exactly one setup-outcome line (`trial panic reset:
    standby token T` or `not ready: … token T`), and it is the mode-appropriate one: `standby` for
    `panic_reset: on`, `not ready: no gate` for `off`; T is recorded. The arm command repeats this
    match on the phone (A3.5);
  - the A9.3 in-trial checks.
- **The arm command** (A3.5) is the first write of every run that arms or tries to arm (P0a, P8 as
  an expected refusal; P0b, N1, N2, P1, P4 as the arm). It repeats the boot_id and token checks and
  carries the slot checks (BOOT = `daily_boot_sha256`, RECOVERY = `recovery_sha256`) on the phone,
  in the same shell as the write. A slot mismatch or read failure (exit 92-94) stops the series;
  boot or token mismatch (90/91) → no write, INCONCLUSIVE. **Arm outcome**, from the output alone:
  *not sent* = an exit 90-94 line; *armed* = `arm: rc=0` and `armed token T`; *refused* = `arm:
  rc=` non-zero with a matching `arm refused: … (%d)` line and shell text; *unknown* = anything
  else, e.g. transport lost after dispatch or after `arm: writing`. **Unknown is live exposure:**
  the ledger records it, the harness sends no fire write, no retry and no second arm command, and
  the run is scored by A10.3. There is no disarm and no re-arm within a boot. **P8 exception (r8):**
  in a marker-off pack only, after an arm outcome *refused* with errno 19 `arm refused: not set up`
  (confirmed by both the kernel line and the shell text), the harness sends exactly one boot-bound
  negative fire write `<nonce> p1` (same boot_id check), expecting errno 19 `refused: panic reset
  not ready`. Any other arm outcome (*armed*, *unknown*, *not sent*) ends all writes for that boot.
  In P8 every other arm result (*armed*, *unknown*, *not sent*, or *refused* with any errno
  other than 19 or without both the kernel line and the shell text) ends all writes. No other
  run may send a fire write without *armed*. Outside P8 the fire write
  follows only after *armed*.
- **Each write is one device-side command** (one `adb shell`, root), so boot binding and errno are
  captured on the phone, per write:
  ```sh
  b=$(cat /proc/sys/kernel/random/boot_id)
  [ "$b" = "<reserved boot_id>" ] || { echo "pt: boot mismatch"; exit 90; }
  printf '%s' "<payload>" > /sys/kernel/crownlte_panic_test/fire; echo "pt: rc=$?"
  dmesg | grep 'panic-test: ' | tail -n 3
  ```
  The harness logs the whole output and stderr (the shell's error text, e.g. `Invalid argument`)
  with the PC UTC `T_write` (for the arm command, `T_arm`). The verdict uses the numeric errno from
  the kernel's line carrying the returned value (A8.1 refusal lines, `arm refused: … (%d)`, `p4
  store returns (%d)`) and requires the shell's error text to match it by a fixed table (EINVAL
  "Invalid argument", EACCES "Permission denied", EALREADY "Operation already in progress",
  ENODEV "No such device", ECANCELED "Operation canceled", EBUSY "Device or resource busy", EAGAIN
  "Try again", EIO "I/O error", EPERM "Operation not permitted") [inf: toybox/bionic strings;
  the table is checked against the trial shell's own messages on P0a and P8]. A mismatch between
  the two is INCONCLUSIVE, never PASS.
- **N1's two writes** are two such commands, each with its own boot_id check. A mismatch before the
  second → no second write, INCONCLUSIVE.
- **Writes:** only the planned writes, each once. No retry on an adb or transport error; an
  unexpected reboot never leads to another write. A new attempt needs a new pack (new nonce).

## A9. Storage and peripheral scope (finding 5)

### A9.1 What the read-only trial stops and does not stop (sleepu packs)
- **Stops:** UFS host data writes (the SCSI guard on a read-only diagnostic host, predicate
  ufshcd.c:3081-3086); SYNCHRONIZE CACHE is completed locally without reaching the device
  (ufshcd.c:3273-3295); persistent query writes and RPMB (query guard); BSG is not registered
  (ufshcd.c:9395-9410) [obs; citations as the reviewer corrected them, spot-checked].
- **Does not stop:** volatile query writes; the **system-suspend START STOP UNIT POWERDOWN**
  (ufshcd.c:3055-3075) [obs]. P4 is a suspend, so this one can run. Also the device's own
  background work (BKOPS, WriteBooster flush, GC) [inf], and anything on other storage (none
  attached; A9.3).
- **The panic path itself** issues no orderly shutdown and no storage flush or write.
- **PARAM** is written by sboot, not Linux, when the boot mode changes (A1.4).

### A9.2 Peripherals left as the trial set them
SWRESET and the owner's force restart (a PMIC cold cycle, shim:59-64) reset different domains
[inf; hw]. After SWRESET, these can survive until 4.9 reprograms them:
- charger state: the G-CHG-RESTART CNFG_00 off/on pair at 107.510 in r13 [obs]; a reset between off
  and on leaves charging off [inf];
- an S-RTC wake alarm: sleepu.dts:2056; r13 set one 66 ms before its panic [obs];
- PMIC IRQ masks set around sleep [reviewer];
- other peripheral state (haptics, Wi-Fi PCIe, the touch controller) [inf].

### A9.3 Checks (harness, read-only, logged)
**Before every trial boot** (every run of this series, P0a included), on 4.9, right before the
`reboot recovery` request (a pre-arm halt still needs the owner and maybe Download Mode).
- `/proc/partitions` shows only the UFS LUNs (no `mmcblk1`, no extra `sd*`); no interface is bound
  to `usb-storage` or `uas`; the owner confirms nothing is attached;
- PARAM env[0] = 0, env[2] = 0x4f4c, env[4] = 0, env[0x1c] = 0 (A1.4);
- BOOT = `daily_boot_sha256` (run-trial.sh preflight and post-flash), and both slots again inside
  rt-op.sh `exec reboot-recovery` under its lock (RECOVERY = the pack's `recovery_sha256`, A3.4);
- E7 baseline: `C0` = the `check_rcnt: CURRENT` value of the last sboot pass in this 4.9 session's
  `/proc/last_kmsg` (A10.1 W5), only that number printed.
Any failure → no trial boot.

**Inside the trial, before the first write** (A8.4 binding): the same partition and USB checks;
`/proc/mounts` has no rw block mount; RTC `wakealarm` and battery `status` recorded. Any failure →
no write; INCONCLUSIVE. The slot checks run inside the arm command (A3.5).

**After every return to 4.9**, before anything else that could reboot: save `/proc/last_kmsg` (E7)
and the pstore files (E2); then battery `status` charging with the cable in; `/proc/driver/rtc`
alarm and `alarm_IRQ`; 4.9 dmesg for an RTC alarm interrupt at boot; PARAM env[0] = 0 (E6); BOOT =
`daily_boot_sha256`. Each compared with P0a's return.

## A10. Attended plan, evidence and scoring (findings 4, 5, 7)

All runs: owner present and A0 accepted; direct cable; Odin and both allowlisted tars ready; camera
on; one trial Image (both options `=y`); sleepu-derived DTBs only:
- **no-sleep** = sleepu without `samsung,trial-sleep-plan`, `-suspend-on-charger`,
  `-deep-on-usb-host` (sleepu.dts:1369, :2790-2791) [obs];
- **s2i** = sleepu without `samsung,trial-sleep-plan`. No plan-driven suspends; the p4 store drives
  the suspend.

**Preflight requirements before P0a (PC and gekko, no phone writes).** Neither the tar nor the
allowlist exists today; run-trial.sh refuses to start a run of this series while either is missing
or fails its hash.
- **BOOT source (updated 2026-11-25 ~20:25: Magisk core 30.7 -> 31.1, owner-approved):** gekko
  `/mnt/ssd/host-builds/kernel-upgrade/backups-20261125-boot-magisk31/BOOT.img` [obs: 57671680
  bytes, sha256 `4588811e3de251a99e4aa93f25a771926b2f0b339c1ecbe2e6a48fcd17b5c0b4`, read back from the
  phone after the flash]. The previous daily BOOT (`bab7272a…`, backups-20261103/BOOT.img, Magisk
  30.7) is retired: restoring it would downgrade Magisk. PC copy:
  `tools\magisk-diagoot-31.1\`;
  so the tar is built from the gekko file, copied read-only to the PC.
- `daily-boot.tar`: one member `boot.img` = that file; member sha256 = `4588811e…` = BOOT as read
  on 4.9 by the preflight (a mismatch means BOOT changed since the backup: stop and rebuild the
  manifest's `daily_boot_sha256` and the tar from a fresh read-only dump). Both tars marked
  read-only in `rollback\`.
- `ODIN-ALLOWLIST.txt` with both tars (A3.4 item 4); odin-ui.ps1's checked `setap`/`start`;
  one `status` dump of Odin's controls with no phone attached, to fix the BL/CP/CSC, Re-Partition,
  Nand Erase and Auto Reboot IDs.
- **`boot.img` → BOOT mapping (r6 finding 7):** Odin writes a tar member to the partition whose PIT
  entry names that file. Before P0a, establish from a source that writes nothing to the phone that
  this phone's PIT names `boot.img` for BOOT [inf: no `.pit` file in `tools\` today, obs; the source
  is fixed at implementation review]. Until then `daily-boot.tar` is not relied on and P0a does not
  start. The post-recovery BOOT hash check (A10.4) stays as the backstop.
- rt-op.sh with the `exec reboot-recovery` slot check and boundary line (A3.4), pushed and checked
  by hash as today.

### A10.1 Evidence sources

| Id | Source | What it can show | Status |
|---|---|---|---|
| E1 | PC serial capture (trial ACM gadget) and adb dmesg at binding | process-context lines up to the write; the token T | [obs: trial procedure] |
| E2 | 4.9 `/sys/fs/pstore/pmsg-ramoops-0` after return = the trial's **console** zone | late lines: `panic on CPU … token`, `commit`, `ordinary restart token` | trial DT `ramoops@fed10000`, `console-size` 0x4000, `pmsg-size` 0 (sleepu.dts:1968-1973) [obs]; read by 4.9 as pmsg on many trials [obs]; overlap not provable from source [hw]. **Accepted only if it contains this boot's token T** (any panic or ordinary witness line carries it). Requires `no_console_suspend` (S2) for p4 lines |
| E3 | 4.9 boot log `rst_stat`, cmdline `bootmode` | reset type of the **last** reset into 4.9 | [obs]; diagnostic only |
| E4 | camera frames (C:\phonecam) | logo time, button presses | [obs]; diagnostic only: a dark panel proves nothing |
| E5 | `T_write` (PC UTC), Windows USB arrival/removal log | timing; when 4.9's gadget arrives | [obs]; timeouts only |
| E6 | 4.9 PARAM env[0] read | whether sboot's REBOOT_MODE save persisted | A1.4, A9.3 |
| **E7** | **4.9 `/proc/last_kmsg`, sboot pass lines** | **every sboot pass since the previous 4.9 session, in order, with its reset cause** | r13's saved copy (`int16-sleepu-r13-run-20261124-001041/last_kmsg-after-reset.bin`) holds three passes: the `reboot recovery` entry (`RST: 20000000`, `INF3: 12345674`, `setting REBOOT_MODE to 4`, `recovery set!`), the owner's force restart (`RST: 10000`, `INF2: 0 / INF3: 0`, `PMIC_PWRONSRC = 0x08 MRST`, `recovery set!`), and the shim bounce (`RST: 20000000`, `INF2: 12345678 / INF3: 12345670`, `setting REBOOT_MODE to 0`) [obs]. **Complete only inside a per-run window that passes W1-W5** (below); P0a and P0x check the rules |

**Where E7 comes from (4.9 source, [obs]; r6 unchanged).** 4.9's exynos-snapshot appends printk text
to a 2 MiB retained ring and saves the cursor after every append (drivers/trace/exynos-ss.c:180-240);
the next 4.9 boot restores or resets it (:630-640) and copies the ring into `/proc/last_kmsg`
(sec_debug_last_kmsg.c:21-58). sboot appends its passes at the inherited cursor [obs: r13; mechanism
inf]. The ring has no per-run boundary of its own.

**r13 shape [obs, structure only]:** 4.9 kernel lines (`<P>[ sss.uuuuuu]  [C:  task:pid] …`) up to
the reboot, then three sboot passes (`[0:  s.mmm] func: …` plus continuation lines), each starting
with a timestamp restart and holding one `check_reset_reason:`, one `update_rcnt:` and one
`check_rcnt: CURRENT: <n>`, ending with `BOOTING TIME : <ms>`; nothing after the last. All three
print `update_rcnt: no reset for update rstcnt` and the same `CURRENT`.

**Per-run boundary (r5 finding 2, r6 finding 5).** rt-op.sh `exec reboot-recovery` writes
`<5>rt-boundary <id>` to `/dev/kmsg` after its slot checks and before `start`, and reads it back
from dmesg before requesting the reboot (A3.4); `<id>` is the op's id, never reused by rt-op's rules
(rt-op.sh:20). 4.9 forces facility LOG_USER, so the retained ring should render it as the **framed
marker** `^<13>\[ *[0-9]+\.[0-9]{6}\] +\[[0-9]+: *[^]]*\] rt-boundary <id>$` (the r13 shape of 4.9
lines, `<P>[ sss.uuuuuu]  [C:  task:pid] text`) [inf: the rendered priority and that the dmesg
read-back implies the ring copy; a code-review fixture and P0a's W1 confirm both]. Trusted-writer
assumption (A3.4 trust boundary): only rt-op writes `rt-boundary` lines; any root process on 4.9
could write the same text, which W1 then sees as a duplicate. Before
that, the A9.3 preflight records `C0`, the `CURRENT` value of the last pass in this session's
`/proc/last_kmsg`. After the return the harness saves `/proc/last_kmsg` and evaluates, printing
nothing but the extracted fields:
- **W1 boundary:** exactly one line matches the framed marker, and no other line contains
  `rt-boundary <id>`. Missing (ring reset or wrapped, a dropped write, not this op's reboot) or
  duplicate → INCONCLUSIVE.
- **W2 one crossing:** a kernel-format line is one starting `[ sss.uuuuuu]` with or without a
  `<P>` prefix (`^(<[0-9]+>)?\[ *[0-9]+\.[0-9]{6}\]`). After the boundary come zero or more
  kernel-format lines (4.9's shutdown),
  then only sboot-format, continuation and blank lines to the end. A kernel-format line after the
  first sboot line means a ring-writing kernel (4.9) ran inside the window: FAIL (an unplanned boot).
- **W3 complete passes:** the sboot region splits at timestamp restarts; every pass holds exactly
  one `check_reset_reason:` and ends with `BOOTING TIME :`. An incomplete pass before the last
  counts as a pass (it is an extra reset); an incomplete last pass → INCONCLUSIVE.
- **W4 integrity:** the window is text (no NUL, every line newline-terminated) and shorter than
  1 MiB, half the ring (r13's three passes take about 92 KiB) [obs]. Else INCONCLUSIVE.
- **W5 reset counter:** every pass in the window prints `update_rcnt: no reset for update rstcnt`
  and `check_rcnt: CURRENT: C0`. Any other `update_rcnt` text or a changed `CURRENT` → FAIL (sboot
  counted a reset); unparseable → INCONCLUSIVE. An unchanged counter is **corroboration only**:
  what sboot counts and where it keeps the counter are an RE item for implementation review (sboot
  `update_rcnt`/`check_rcnt`) [inf], and until that is established W5 cannot support CAUSE (A10.2).

Pass classes, from the extracted fields only: **entry** (`RST: 20000000`, `INF3: 12345674`,
`setting REBOOT_MODE to 4`, `recovery set!`); **MRST** (`PMIC_PWRONSRC` MRST, `recovery set!`);
**normal SWRESET** (`RST: 20000000`, `INF2: 12345678 / INF3: 12345670`, `setting REBOOT_MODE to 0`,
no `recovery set!`); **other** (anything else, including a WDT reset). Only the fields
`check_reset_reason:`, `s5p_check_reboot_mode:`, `mach_board_main: recovery set!`,
`PMIC_PWRONSRC`, `update_rcnt:`, `check_rcnt:` and `BOOTING TIME` are extracted; the rest of
last_kmsg is kept raw and never printed. **Two-pass pattern** (trial entry, then exactly one reset
into 4.9), required in a window that passes W1-W5:
1. `RST: 20000000`, `INF3: 12345674`, `setting REBOOT_MODE to 4`, `recovery set!`;
2. `RST: 20000000`, `INF2: 12345678 / INF3: 12345670`, `setting REBOOT_MODE to 0`, no `recovery
   set!`;
and no further pass. E7 shows *which kind* of reset came first (SWRESET with the normal pair) and
how many boots happened; E2 shows *whose* SWRESET it was (`commit` last versus `ordinary restart
token`). `setting REBOOT_MODE to 0` shows the in-memory change; E6 shows that it was saved.

**What W1-W5 do not exclude.** A WDT reset that wins after `commit` and whose pass record and cursor
update are both lost leaves entry plus shim bounce, which looks like our SWRESET. W1-W4 cannot see
that, and W5 only can once the counter's coverage is established. This is why CAUSE stays
INCONCLUSIVE (A10.2). P0x shows that the parser rejects a retained extra pass; it does not close
this case.

4.9's compressed `dmesg-ramoops` record is not used (`CONFIG_PSTORE_COMPRESS=y`,
int14.config:5234 [obs]; it predates `commit` anyway).

### A10.2 Runs and per-run pass criteria
**Two results per run (r6 finding 4).** The operational goal is that unattended trials come back to
Lineage. **RETURNED** answers that: the phone is back on Lineage (4.9, new boot_id) by the A10.3
deadline with the expected boots after the boundary (E7: W1-W4 pass and the run's pass pattern; W5
not failing), plus the run's listed items. The table below scores RETURNED: **PASS** only if every
listed item is present, **FAIL** on any listed fail item, **INCONCLUSIVE** if a PASS item's evidence
is missing or unreadable and no fail item is present. **RETURNED PASS is enough to proceed to the
next attended step.** **CAUSE** answers whether the first reset was the one we meant (our SWRESET
in P1/P4, the ordinary restart elsewhere), from E2's last trial line plus E7. CAUSE is
**INCONCLUSIVE in every run of this series** until the sboot counter's coverage is established
(implementation review) or a pre-bounce witness exists (shim v3, deferred); a RETURNED FAIL item
also makes it FAIL. A RETURNED PASS does not prove that our SWRESET caused the first reset.
"Ordinary witness" =
E2 accepted, with `ordinary restart token T` as the last trial line and no `Kernel panic`. "errno X"
= the kernel's line carrying the returned value `(-X)` and the matching shell text (A8.4). "E7
two-pass" = the two-pass pattern in a window that passes W1-W5 (A10.1). "Armed" = the arm command
exits 0 with `arm: rc=0` and `armed token T` in its output (A8.4 outcome *armed*).

| Step | Pack | Action | RETURNED PASS needs all | FAIL on any |
|---|---|---|---|---|
| P0a | no-sleep, **marker off**, nonce | arm command (an expected refusal; it exercises the binding and the on-phone slot reads), then PID1's normal 120 s return | `not ready: no gate token T`, `panic-test: pack <nonce>` (E1); binding passed; arm command past both slot reads and compares (no exit 90-94), then errno 19 `arm refused: not set up` from the kernel; ordinary witness; E7 two-pass; E6 0; A9.3 baseline recorded; RECOVERY restored and verified by the normal workflow | any `Kernel panic`; `armed`; any `commit` or `panic on CPU`; any other errno; E7 ≥ 3 passes, W2 or W5 failing; not back by the deadline |
| P0x | no-sleep, **marker off**, nonce | no write; after binding, on my go, the owner force-restarts (Power + Volume Down) before PID1's 120 s return | back on 4.9 within 15 min of the press; E7 window passes W1-W5 and classifies as exactly **entry, MRST, normal SWRESET**, which the two-pass rule reports as an extra reset (the result it must give in a route run); E6 0 | E7 reports the two-pass pattern or any other sequence; not back within 15 min (then A10.4) |
| P0b | no-sleep, marker on, nonce | arm command, then PID1's normal 120 s return. **First live exposure** | `standby token T` (E1); armed; ordinary witness; E7 two-pass; E6 0 | arm errno; `refused`, `SWRESET returned`, `no panic decision latched`; E7 ≥ 3 passes, W2 or W5 failing; not back by the deadline |
| P8 | no-sleep, **marker off**, nonce | arm command (expected refusal), then write `<nonce> p1` | `not ready: no gate token T`; arm command past both slot reads, then errno 19 `arm refused: not set up`; errno 19 `refused: panic reset not ready`; ordinary witness; E7 two-pass | any panic; `armed`; any other errno; E7 ≥ 3, W2 or W5 failing; not back |
| N1 | no-sleep, marker on, nonce | arm command; write `<nonce> px`, then `<nonce> p1`, each with its boot_id check | armed; first errno 22 `refused: malformed`; second errno 114 `refused: duplicate`; ordinary witness; E7 two-pass | any panic; arm errno; any other errno on either write; E7 ≥ 3, W2 or W5 failing; not back |
| N2 | no-sleep, marker on, nonce | arm command; write `<16 other hex> p1` | armed; errno 13 `refused: wrong nonce`; ordinary witness; E7 two-pass | any panic; arm errno; any other errno; E7 ≥ 3, W2 or W5 failing; not back |
| P1 | no-sleep, marker on, nonce | A9.3 checks, arm command, then write `<nonce> p1` | armed; E2 accepted, in order: `firing p1 pack <nonce>`, `Kernel panic`, `panic on CPU… token T`, `Rebooting in 1 seconds..`, `commit`, with `commit` the last trial line; E7 two-pass; E6 0; A9.3 after-checks equal P0a's | arm errno; `refused`, `SWRESET returned`, `no panic decision latched`; the write returning an errno; E7 ≥ 3 passes, W2 or W5 failing; not back; A9.3 mismatch |
| P4 | s2i, marker on, nonce | A9.3 checks, arm command, then write `<nonce> p4` | armed; E2 accepted: `p4 pack <nonce>: entering s2idle`, `p4 firing pack <nonce> … WTCON` with ENABLE 0 and a valid read, `panic on CPU… token T`, `commit` with 0x408 and 0x40c bit 24 set, `commit` last; rest as P1 | as P1, except: `p4 store returns (-125)`, `(-16)` or `(-11)` with the matching shell text is **INCONCLUSIVE** (no route exercised), not FAIL |

Order: P0a, P0x, P0b, P8, N1, N2, P1, P4, each with a new pack and nonce; "PASS" below means
RETURNED PASS. P4 runs only after P1 PASS. **The P0 runs validate the evidence and the workflow before any armed run:** if P0a's E2 has
no token line, its E7 window fails W1-W5 or is not the two-pass pattern, or its arm command cannot
read the slots, the series stops before P0x; if P0x does not report the extra reset, the series
stops before P0b (the E7 rule is unproven); if P0b is not PASS, the series stops before P8.
**(r8)** Gates are strict: P0x starts only after P0a is a full RETURNED PASS (including the
confirmed arm refusal after both slot reads), and P0b only after P0x is a full PASS. P0a sends one
write, the arm command, which the kernel must refuse (marker off); P0x sends no write. Neither can
fire the route; P0b is the first run that can.

**Verdict precedence (r8).** A10.3 is applied first and decides whether the phone came back and
which deadline applied. The FAIL and PASS items in the table above are evaluated only for runs that
A10.3 scores "by A10.2" (rows 3, 5, 6, 7). A run that is not back is scored by A10.3 alone: a
designed halt (row 8, e.g. a panic in P0a before binding) is INCONCLUSIVE and pauses the series
until the panic is read; it is never a PASS and never advances the gates above.

**P4-natural** (a natural panic in an s2i pack after the arm write and before the trigger fires,
e.g. the r13 bug): recorded as route evidence, **not scored as PASS** (r5 finding 6). The PMU mask
bits in `commit` can be set during suspend or resume without placing the panic, so a PASS needs a
phase witness that this series does not have; that scoring moves to the series with P5/`s2idle_loop()`
coverage (A10.5). It is **FAIL** if the route misbehaved after `armed token T`: `SWRESET returned`,
E7 ≥ 3 passes, W2 or W5 failing, or not back by the A10.3 deadline. Otherwise INCONCLUSIVE. A
natural panic before the arm write halts by design (A7.1) and is scored by A10.3.

### A10.3 Deadlines and RETURNED verdicts: one row per outcome (r6 findings 2, 4, 6)
This table gives the RETURNED verdict. **CAUSE (r8):** FAIL whenever RETURNED is FAIL; otherwise
INCONCLUSIVE in this series (A10.2); it can become PASS only in a later series with a pre-bounce
witness or an established sboot counter. WDT arithmetic,
camera counting and timing windows are not computed (cut in r7).

**Clock.** `T_disp` = the PC UTC set immediately **before** the harness dispatches rt-op `exec
reboot-recovery`. It is the run's clock whatever happens next; rt-op's `requested` line is logged,
not used as a clock. `T_write` = PC UTC at dispatch of a fire write.

**Reboot request (r8).** rt-journal's launcher detaches the worker and discards its output, so
command output is not used. *Definite refusal:* `rtj_state <original boot> <dispatch id>`
(rt-journal.sh:308) returns `RTJ_ID` = `<dispatch id> failed <reason>` for **this run's dispatch
id** (raw record `<id> failed reboot-recovery <reason>`, rt-op.sh:460; slot-check or boundary
reason), **and** 4.9's boot_id equals the boot_id recorded before dispatch. `--status` is not used
for this (it shows only aggregate state and slot verification). Parsing: after a successful
same-boot `rtj_state` call, match the dispatch id and take `failed <reason>` from the start of
`RTJ_ID` (it may append `rejected=…` and diagnostics); `failed` is terminal; per-id `requested`
means `reboot-pending` on the same boot; `boot-changed` disqualifies a refusal (rt-op.sh:279, :333).
*Anything else* (journal says `requested`, a boot change observed, transport lost, journal
unreadable) counts as a request made at `T_disp`. **Live exposure** = an arm outcome *armed* or *unknown* (A8.4).

| # | Outcome (first matching row wins) | Deadline | RETURNED verdict |
|---|---|---|---|
| 1 | reboot request definitively refused | none; the phone stays on 4.9 | INCONCLUSIVE, no trial boot |
| 1a | (r8) request not definitively refused, but at `T_disp` + 6 min 4.9 still answers with the boot_id recorded before dispatch (phone never left Lineage) | `T_disp` + 6 min | INCONCLUSIVE, no trial boot, **no force restart**. If the dispatch id's state is `requested` (aggregate `reboot-pending`), RECOVERY may still be armed and the reboot may still happen: the run stays **unresolved** and goes through the existing state-specific handoff (run-trial.sh:644 pending-reboot path, then restore-after-hang.sh); after the fenced closure (`--status` "nothing open, RECOVERY the normal image"), trial entry is decided by **evidence, not by a boot_id change** (the handoff's own `reboot-system` legitimately changes the 4.9 boot_id): *confirmed trial entry* = the E7 window after the boundary contains a recovery-mode entry pass (REBOOT_MODE 4) or E1/E2 hold this pack's nonce/token lines → scored under rows 2-9 against the original `T_disp` deadline; *no trial boot* = the E7 window shows only the handoff's normal reboot pass(es), W1-W4 pass, and no trial console lines → INCONCLUSIVE, no trial boot; anything else (window unreadable, marker missing, mixed signals) → **unresolved**, INCONCLUSIVE, series paused. (Carried to the harness implementation review: the exact E7 pass classification for a handoff reboot.) The series pauses until the cause is known |
| 2 | an accepted E2 line `panic on CPU`, `commit` or `SWRESET returned` without live exposure | — | **FAIL**: the arm stage did not hold |
| 3 | back; E7 window has three or more passes, or W2 or W5 fails | — | FAIL. (r8) P0x exception, **for the extra-pass rule only**: with a recorded press time `T_press`, three passes that are exactly **entry, MRST, normal SWRESET** with W1-W5 all passing are scored by A10.2. A W2 or W5 failure is FAIL in every run, P0x included |
| 4 | fire write sent, and its output has `p4 store returns (-125)`, `(-16)` or `(-11)` with the matching shell text. **Takes precedence over row 5** | `T_disp` + 6 min | INCONCLUSIVE (no route exercised) if back with an ordinary witness; FAIL if not back |
| 5 | fire write sent, any other or no confirmation | `T_write` + 3 min | back: by A10.2; not back (dark, logo, loop, trial still up): FAIL, A10.4 |
| 6 | live exposure, no fire write (incl. a natural panic after the arm) | `T_disp` + 6 min | back: by A10.2, a natural panic as P4-natural, an *unknown* arm makes the step INCONCLUSIVE; not back: FAIL, A10.4 |
| 7a | (r8) P0x only, checked before row 7: no press recorded (no `T_press`; owner not ready or my go not given) | `T_disp` + 6 min, applied before any scoring or recovery | checked in this order: (1) not back by the deadline: rows 8/9; (2) back with any observed reset anomaly, i.e. an E7 sequence other than the ordinary two-pass one (even if W2/W5 pass and even if other evidence such as E2 is missing): FAIL; (3) back with E7 = the ordinary two-pass sequence, W1-W5 passing, ordinary witness: INCONCLUSIVE, repeat P0x; (4) otherwise (evidence missing or unreadable, no anomaly observed): INCONCLUSIVE |
| 7 | no live exposure, back in time | `T_disp` + 6 min (P0x with a recorded press: `T_press` + 15 min) | by A10.2; binding failure, exit 90/91 or a refusal not planned → INCONCLUSIVE |
| 8 | no live exposure, not back, E1 shows `Kernel panic` | same | INCONCLUSIVE: the designed halt; A10.4; the series pauses until the panic is read |
| 9 | no live exposure, not back, no panic in E1 | same | FAIL: the ordinary path, which carries patches 1-2, did not return; A10.4 |

E2 is accepted only with this boot's recorded token T. An E2 without it is kept but changes no
verdict; rows 8 and 9 use E1 only. A shell error text that does not match the kernel's returned
value makes that step INCONCLUSIVE (A8.4).

### A10.4 Recovery for every outcome (finding 5)

| Observed | Action | Expected end |
|---|---|---|
| normal 4.9 return | A9.3 after-checks (E7 and E2 saved first); run-trial.sh restores bright RECOVERY | 4.9; next pack |
| no return by the timeout | owner force restart after my go (Power + Volume Down, 7-10 s; RUN-SHEET-modem-r13.md:595-601). REBOOT_MODE is still 4 (a force restart does not deliver INFORM3, RE doc :20-23), so sboot boots RECOVERY, the shim bounces, BOOT → 4.9 (q35, q37, S1c) | 4.9 within 15 min; then `restore-after-hang.sh` restores bright RECOVERY |
| a second trial boot (PARAM save failed, or a reset before the commit) | harness sends no write, not even the arm write (reservation exists), so that boot stays unarmed; the trial's PID1 return if healthy, else the force restart above | 4.9; FAIL by A10.3 |
| no 4.9 after the force restart, logo loop, or BOOT hash wrong | **Download Mode by the existing run sheet** (`C:\Users\Patrick\Tools\trial-romram-20261104\RUN-SHEET-modem-r13.md`:586, M1 step 4 at :602-605): hold Power + Volume Down, add Bixby as the screen goes black, hold until the blue warning screen, release, **tap Volume Up once**. Odin (step 5, :606-616): ID:COM shows a COM port; `odin-ui.ps1 setap <name>` with one allowlisted tar (`bright-recovery.tar` if RECOVERY is wrong; `daily-boot.tar` if BOOT is wrong. Download Mode takes one flash per entry, so if both are wrong, `daily-boot.tar` first: the trial still in RECOVERY then bounces to BOOT on the next non-SWRESET reset, and rt-op restores RECOVERY from 4.9); then `odin-ui.ps1 start`, which presses Start only after the A3.4 item 4 checks pass (AP path allowlisted, BL/CP/CSC empty, Re-Partition, Nand Erase and Auto Reboot unticked, file sha256 and member list as listed; `daily-boot.tar` only once its `boot.img` → BOOT mapping is established, A10 preflight); Start → PASS | see next row |
| after Odin PASS: **leaving Download Mode** | owner force restart (Power + Volume Down). Odin does not change REBOOT_MODE (RE doc :102-105), so where the phone lands depends on the mode it had: **if it lands in Lineage Recovery** (mode 4), choose **Reboot system now** (volume keys move, Power selects) [inf: menu label]; its 4.9 reboot writes INFORM3 0x12345670 (RE doc §2), so sboot saves REBOOT_MODE 0 and boots BOOT. **If it lands in Lineage**, skip that step. Anything else (logo loop, Download Mode again, dark): stop; last row. The r13 run sheet's step 6 (:617-619) expects Lineage unconditionally; the panic-restart run sheet states both cases | 4.9 |
| **verify the recovered phone** | on 4.9: `uname -r` 4.9.*, `sys.boot_completed` 1, new boot_id; RECOVERY = `8763860c…` by the fenced verify (`restore-after-hang.sh --status`); BOOT = `daily_boot_sha256`; PARAM env[0] = 0 (E6); A9.3 after-checks | phone back as before the run, or the series stops |
| PARAM or bootloader damage that survives this (Download Mode on every boot, RECOVERY every boot after a correct env[0] write, PARAM unreadable) | outside this plan: stop the series; owner decision. A `PARAM.img` backup exists (gekko `backups-20261103/partitions/`), but restoring it has never been tried and is not part of this plan | A0's boot-settings bullet: the phone may not start even after BOOT and RECOVERY are restored |

### A10.5 Later and separately
N3 (deep negative, with proof that deep was entered), P2 (hrtimer), P5 (`.resume_noirq`), P6
(deep), P7 (hard lockup), P3 (nested), panics inside `s2idle_loop()`/C2, early boot (before the arm write), and P4-natural PASS scoring once a phase witness exists. No unattended
sleep trial counts as covered until P4 has passed, and none in deep or in `s2idle_loop()` until
their own runs pass.

---

# Part B: daily kernel panic policy (outline; not for implementation now)

Unchanged from r4.

**B1. Behaviour** (owner to decide): reboot rather than halt; `panic_on_oops` as Lineage sets it;
`panic=5` or less; pstore console zone (`record-size` 0x4000 keeps part 1 only, ram.c:364-365).
**Fallback image: open** (owner). **Boot loop:** a userspace pstore counter cannot stop a loop
that panics before userspace. It needs a **pre-kernel component** (shim or sboot) that counts quick
panic resets across SWRESET (e.g., in a retained PMU register [inf]) and then selects a
**known-good target**. Both are open.

**B2. Before any daily panic reset, verify:**
1. **4.9's actual panic path**, separately from its orderly reboot: sec_debug's panic handler,
   the INFORM values it writes (r1 §2: INFORM3 0xC8 under DEBUG_LEVEL LOW), whether it quiesces
   anything, and what sboot does with that on the next boot. Read from 4.9 source and confirm with
   one 4.9 panic (sysrq-c) on the owner's go.
2. **ACPM STOP is not panic-safe** (called under a mutex, diag.c:173, from
   `diagnostic_stop_locked`) [inf]. Part A skips it.
3. Writable UFS: in-flight writes, WriteBooster flush and f2fs checkpoints at reset; RPMB and
   keystore counters; PARAM/EFS tear risk; whether UFS keeps VCC across SWRESET.
4. Peripheral reset domains and leftovers of a reset without `.shutdown` (A9.2 list).

**B3. Isolation and reuse.** Daily images pass S3. Reusable: the terminal claim (A2), the read-only
reset-disable and boot-selection checks incl. 0x41c (A4.2), the route state word and panic-CPU-only
branch (A4.1, A4.3), E7 as return evidence. Replaced: the arming predicate (a B2 verdict), the
`panic_timeout` override (cmdline), maybe the boot-selection values (a daily path may have to write
them, which brings back r3 finding 6's partial-write question), and provenance (a daily image is in
BOOT by design).

---

**Carried to implementation review and attended runs** (the r6 review's list; no further design
round for these).
- *Implementation review:* the arm-state word, the store's trylock and `panic_cpu` read, and the
  harness's armed/refused/unknown handling (A3.5, A4.1, A8.4); slot hashing (exact PARTNAME
  resolution, full-length reads, read-error propagation) and its journal integration in rt-op.sh
  (A3.4, A3.5); the Odin payload and controls incl. Auto Reboot, and the source for the `boot.img`
  → BOOT mapping (A3.4 item 4, A10 preflight); E7 fixtures for a dropped or duplicate marker, the
  rendered marker frame, an intervening 4.9 boot, and missing or extra passes (A10.1); sboot
  `update_rcnt`/`check_rcnt` coverage and storage (W5, CAUSE).
- *Attended runs:* P0a proves the refusal after both slot reads, and an ordinary return; P0x
  proves extra-reset detection; P0b is the first live exposure and needs an armed ordinary return
  before proceeding; P1 precedes P4; P4 needs a valid noirq watchdog read, the phase witness (for
  P4-natural, deferred) and the cancellation check. Live hardware checks: 0x41c and INFORM at setup
  and arm (P0b first), E2 retention (P0a first), PARAM persistence (E6, every run), charging and
  RTC after-checks (A9.3, every run).
- *Kept deferred:* the daily policy (Part B), deeper idle coverage (A10.5), P4-natural PASS.

**Other unverified items, all fail-closed** [inf/hw]: sboot writes its passes through the 4.9 ring
(W1-W4 fail closed if not); sboot upload/download decisions and the PARAM save at runtime (pre-boot
PARAM checks, E6); 0x414's effect on SWRESET (`SWRESET returned` → halt); SWRESET from s2idle noirq
(P4) and from C2 or cluster-down (deferred); WTCON/WTDAT validity in noirq (an invalid read
cancels); the sleep driver leaves `PM_SUSPEND_TO_IDLE` alone (the target gate cancels); INFORM
survival across a WDT reset under a power-off holder (scopes A1.3 only); SWRESET vs cold-cycle reset
domains (A9.2 after-checks); Lineage Recovery's menu label and its REBOOT_MODE clear (E6 after any
Odin recovery); shell error strings for EAGAIN, EIO, EPERM, EBUSY (checked on P0a and P8; a
mismatch is INCONCLUSIVE); dpm noirq order for a `late_initcall` device; Device-nGnRE readback
completion (A2 put rule).

Verified since r5 [obs]: noirq cancellation and errno propagation (A8.2); the daily BOOT source path
and hash (A10); the 4.9 ring and last_kmsg code (A10.1); odin-ui.ps1's unchecked `start` (A3.4).
New in r7: the items listed under the findings table.

Side effects of writing this revision: read-only everywhere. gekko: `git show c7268c48b:` of
include/linux/suspend.h, include/linux/panic.h, include/linux/printk.h, kernel/panic.c,
kernel/power/main.c and kernel/power/suspend.c, one `git grep` limited to kernel/power at that
commit, 4.9 `kernel/printk/printk.c` in `/root/crownlte-hid-kernel`, and a listing of
`backups-20261103`. PC: the r6 design and review; the r13 `last_kmsg-after-reset.bin` (line-prefix
shapes and priority counts only, digits masked; no content printed); a `.pit` search in `tools\`.
Nothing written except this file and scratch files in the session scratchpad.
