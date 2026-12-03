# MM0a implementation brief: read-only PMU power-domain survey (Note9 / int16)

Revision 2 of this brief (after Sol R4 S30-S33). Source design:
`C:\Users\Patrick\tools\multimedia-research-2026-11-19.md` §5.4 "MM0a". Sol R4 checked all 32 offsets
against the 6.12 CAL tables. This brief is self-contained. The code gets its own Sol review (§9).

## 1. Goal

Record, with no side effects, the state of the 16 Exynos 9810 CAL power domains from early boot through
a UFS-held, serial-only run. The main outputs are the verdict, stability and CONFIG consistency of **G2D**
and **MFC**, which feed later multimedia gates. Changes in other domains are observations, not errors.

## 2. Hard rules

- **The only hardware access is `regmap_read()`** at the 32 offsets in §4, on a regmap obtained only by
  the §3.1 procedure.
- **Forbidden-call grep** on the new source file; it must print nothing:

  ```
  grep -nE 'regmap_(write|update|set|clear|raw|bulk_write|multi_reg)|regmap_init|devm_regmap|syscon_regmap_lookup|syscon_node_to_regmap|of_syscon_register|of_clk_get|\bclk_|\bdevm_clk|reset_control|hwspin|writel|iowrite|ioremap|of_iomap|\bcal_|exynos_smc|arm_smccc|pm_runtime|genpd|dev_pm_domain|iommu|device_lock' drivers/soc/samsung/exynos9810-pd-survey.c
  ```

  `\b` keeps `\bcal_` from matching `local_…`.

- No genpd, no power-domain properties on the node, no wakeup sources, no suspend interaction.
- Kconfig `default n`. The DT node exists only in the trial dtsi.

## 3. Code (branch off the UFS query-guard base, §7; record both base commits)

### 3.1 Early PMU target: read-only by construction (S30)

`syscon_regmap_lookup_by_phandle()` / `syscon_node_to_regmap()` create the map with `check_res = true`.
That path attaches the node's first clock and gets and **deasserts** its reset
(`I/drivers/mfd/syscon.c:48-157,246-251,271-289`). **Do not use them.** Do exactly this, in the
`subsys_initcall` function:

1. Find the survey node: `np = of_find_compatible_node(NULL, NULL, "crownlte,exynos9810-pd-survey")`.
   If it is NULL or `!of_device_is_available(np)`, `of_node_put(np)` and return silently.
2. Read the survey properties (§3.3) from `np`.
3. Resolve the target: `pmu = of_parse_phandle(np, "samsung,pmu-syscon", 0)`.
4. **Validate the target.** All must hold; otherwise log `pmu-target rejected reason=<r>` and stop for
   good, with no fallback:
   - `of_device_is_compatible(pmu, "samsung,exynos9810-pmu")`;
   - `of_address_to_resource(pmu, 0, &res) == 0`, `res.start == 0x14060000` and
     `resource_size(&res) == 0x10000`;
   - **none** of `clocks`, `resets`, `hwlocks` is present (`of_property_present`).
5. Get the map: `map = device_node_to_regmap(pmu)`. This uses `check_res = false`: no clock or reset
   attach (`syscon.c:240-243`). If an entry for this node already exists, for example created earlier by
   `exynos-pmu`, it is returned as is.
6. `of_node_put(pmu)` and `of_node_put(np)` on **every** path, success or error. syscon entries are never
   freed, so the map stays valid.

**Transitive access path** (reviewed for this DT; the code needs no further handling, the boot log
documents it):

- The trial DTB's PMU node is `/soc@0/system-controller@14060000`, `compatible = "samsung,exynos9810-pmu",
  "samsung,exynos7-pmu", "syscon"`, `reg = <0x14060000 0x10000>`, and **no** clocks, resets or hwlocks
  [checked on the int16-sleepu r12 DTB].
- `exynos-pmu` matches it as `samsung,exynos7-pmu`, which has **no match data**: no `pmu_secure` SMC
  regmap and no `pmu_init`. It creates the plain MMIO syscon (`exynos-pmu.c:331-413`, table 233-262).
- With no clock property, no clock is attached on either creation path, so `regmap_mmio_read()` reduces
  to a plain 32-bit read (`I/drivers/base/regmap/regmap-mmio.c:311-327`). With no hwlocks, no hwspinlock
  is used (`syscon.c:89-101`).

**Success record**, logged once at the phase where the map was obtained:

```
mmpd-survey: pmu-target ok node=/soc@0/system-controller@14060000 res=0x14060000+0x10000 compat=exynos9810-pmu clocks=no resets=no hwlocks=no via=device_node_to_regmap phase=<subsys|late_init>
```

**Error outcomes** (exactly one of these, or the success record, appears):

| Outcome | Records | Effect |
|---|---|---|
| Validation failure | `mmpd-survey: pmu-target rejected reason=<compat|res|clocks|resets|hwlocks|phandle> phase=subsys` | final; nothing else is logged |
| `device_node_to_regmap()` error at subsys | `mmpd-survey: pmu-regmap error=<e> phase=subsys retry=late_init`, then at `late_initcall_sync` the procedure is repeated from step 1 | either the success record with `phase=late_init`, or `mmpd-survey: pmu-regmap error=<e> phase=late_init final` |

### 3.2 Sampling

- **s=0**: right after the map, in the same initcall (subsys or late_init).
- **The `late_init` sample**: `late_initcall_sync`. If the map was first obtained at late_init, s=0 *is*
  that sample (phase `late_init`) and there is no second one.
- **Periodic**: a `delayed_work` on `system_unbound_wq`. Exactly `crownlte,survey-count` samples (8),
  the first at boottime `crownlte,survey-first-ms` (15000), then every `crownlte,survey-period-ms`
  (15000), so about 15 to 120 s.
- After the last periodic sample: the summary records (§5.3), then `done`.
- A reboot notifier cancels the pending work; this writes nothing.
- **Total samples:** 10 (s=0..9) if the map was obtained at subsys; 9 (s=0..8) if at late_init.
- **Display fields** per sample:
  - `dpu=` from the same sample's DPU STATUS;
  - `decon_drv=present|absent|nodev`: an **unsynchronized snapshot** of whether `16030000.decon_f` has a
    driver pointer (`bus_find_device_by_name(&platform_bus_type, NULL, "16030000.decon_f")`, read
    `dev->driver`, `put_device`). It is informational and **not** used for PASS. No `device_lock`.

### 3.3 Files

- **`drivers/soc/samsung/exynos9810-pd-survey.c`** (new).
- **`drivers/soc/samsung/Kconfig`:**

  ```
  config EXYNOS9810_PD_SURVEY
  	bool "Exynos9810 read-only PMU power-domain survey (trial diagnostic)"
  	depends on SOC_EXYNOS9810 && MFD_SYSCON && OF
  	default n
  	help
  	  Logs the PMU CONFIGURATION/STATUS of the 16 CAL power domains at
  	  boot and periodically. Reads only; activated by a
  	  crownlte,exynos9810-pd-survey device tree node.
  ```

  All three dependencies are `=y` in `/mnt/ssd/int16-out/.config`.
- **`drivers/soc/samsung/Makefile`:** `obj-$(CONFIG_EXYNOS9810_PD_SURVEY) += exynos9810-pd-survey.o`
- **Config:** the base build config plus `CONFIG_EXYNOS9810_PD_SURVEY=y` (olddefconfig; record both
  hashes and the one-line delta).
- **`arch/arm64/boot/dts/exynos/exynos9810-crownlte-mm0a-survey.dtsi`:**

  ```
  / {
  	pd-survey {
  		compatible = "crownlte,exynos9810-pd-survey";
  		samsung,pmu-syscon = <&pmu_system_controller>;
  		crownlte,survey-first-ms = <15000>;
  		crownlte,survey-period-ms = <15000>;
  		crownlte,survey-count = <8>;
  		status = "okay";
  	};
  };
  ```

- **`exynos9810-crownlte-romram-v23a-int16-mm0a.dts`** (trial):

  ```
  // SPDX-License-Identifier: GPL-2.0
  #include "exynos9810-crownlte-romram-v23a-int14.dts"
  #include "exynos9810-crownlte-mm0a-survey.dtsi"
  #include "exynos9810-crownlte-int16-fw-path.dtsi"
  &{/} {
  	model = "Samsung Note9 ROM-in-RAM v23a integration 16 trial mm0a (int14 r6 trial + read-only PMU power-domain survey; all owner gates as int14 r6 trial)";
  };
  ```

- **`exynos9810-crownlte-romram-v23a-int16-mm0a-ref.dts`** (reference, **same commit**, never packed):

  ```
  // SPDX-License-Identifier: GPL-2.0
  #include "exynos9810-crownlte-romram-v23a-int14.dts"
  #include "exynos9810-crownlte-int16-fw-path.dtsi"
  ```

## 4. Allowlist

PMU base 0x14060000. Byte offsets in exactly this table order; the verdict uses STATUS & 0xf. Sol R4
verified these against `flexpmu_cal_local_exynos9810.h`.

| # | Name | CONFIG | STATUS |
|---|---|---|---|
| 0 | AUD | 0x4000 | 0x4004 |
| 1 | DCF | 0x4008 | 0x400c |
| 2 | DCPOST | 0x4010 | 0x4014 |
| 3 | DCRD | 0x4018 | 0x401c |
| 4 | DPU | 0x4020 | 0x4024 |
| 5 | DSPM | 0x4028 | 0x402c |
| 6 | DSPS | 0x4030 | 0x4034 |
| 7 | G2D | 0x4038 | 0x403c |
| 8 | G3D | 0x4040 | 0x4044 |
| 9 | ISPPRE | 0x4048 | 0x404c |
| 10 | ISPHQ | 0x4050 | 0x4054 |
| 11 | ISPLP | 0x4058 | 0x405c |
| 12 | IVA | 0x4060 | 0x4064 |
| 13 | MFC | 0x4068 | 0x406c |
| 14 | VTS | 0x4078 | 0x407c |
| 15 | CHUB | 0x4080 | 0x4084 |

**Verdicts:**

- `on`: STATUS & 0xf == 0xf;
- `off`: STATUS & 0xf == 0;
- `ind`: anything else, or a read error.

**`cfgmismatch`**: CONFIG & 0xf disagrees with the verdict (not 0xf for `on`, not 0 for `off`). It is
recorded even when STATUS stays `on`.

## 5. Records (the complete permitted set; any other `mmpd-survey:` text is a FAIL)

### 5.1 Target

Exactly one of the §3.1 outcomes:

- `pmu-target ok …`;
- `pmu-target rejected …`;
- `pmu-regmap error=… retry=late_init`, followed by `pmu-target ok …` or `pmu-regmap error=… final`.

### 5.2 Per sample (two lines, each carries `s=` and `part=`)

```
mmpd-survey: s=<n> part=1/2 t_ms=<boottime ms> phase=<subsys|late_init|periodic> pidx=<0..7|-> dpu=<on|off|ind> decon_drv=<present|absent|nodev> raw=AUD:<cfg>/<sta> DCF:<cfg>/<sta> ... CHUB:<cfg>/<sta>
mmpd-survey: s=<n> part=2/2 verdict AUD=<on|off|ind>[!] DCF=... ... CHUB=...
```

- `<cfg>` and `<sta>` are `%08x`.
- A failed read prints `ERR<errno>`, and its verdict is `ind`.
- `!` marks `cfgmismatch`.
- `pidx` is the periodic index (`-` for subsys or late_init).

### 5.3 Summary, after the last periodic sample

```
mmpd-survey: summary samples_logged=<k> first_phase=<subsys|late_init> periodic=<8>
mmpd-survey: candidate G2D verdicts=<on:a,off:b,ind:c> stable=<yes|no> cfgmismatch_samples=<m>
mmpd-survey: candidate MFC verdicts=<...> stable=<yes|no> cfgmismatch_samples=<m>
mmpd-survey: changes part=<i>/<p> total=<T> <NAME>:s<i>=<v>->s<j>=<v>@<t_ms> ...
mmpd-survey: done reads=<count> errors=<count>
```

- **Changes:** at most 8 changes per line; `p = max(1, ceil(T/8))`, so at most 144 changes in 18 lines
  for 10 samples (16 domains × 9 transitions). `T=0` gives one line, `changes part=1/1 total=0 none`.
- **Line length:** every line is at most 900 bytes. The raw line is about 480 bytes.

**`stable` is computed by the host from the samples actually observed (§8).** The kernel's `stable=` is
informational; the host recomputes it.

## 6. DT verification before packing (S32)

1. Build the trial DTB and the reference DTB from the **same commit and the same build directory**.
   Record both sha256.
2. **Extract the DTB from the final packed recovery.img** (the packer's unpack or verify tool, as used for
   int16 packs) and check that its sha256 equals the built trial DTB.
3. **Phandle-aware tree compare** of extracted vs reference, with `tree()` from
   `/mnt/ssd/int14-tools/i14check.py`, as `r4check.py` does. The **only** difference allowed is the
   added `/pd-survey` node with exactly these properties:
   `compatible = "crownlte,exynos9810-pd-survey"`, `samsung,pmu-syscon` resolved to
   `/soc@0/system-controller@14060000`, `crownlte,survey-first-ms = 15000`,
   `crownlte,survey-period-ms = 15000`, `crownlte,survey-count = 8`, `status = "okay"`.
4. **Assert `/model` separately**, because `tree()` skips `/model` (`i14check.py:13`): it must equal
   the string in §3.3.
5. **Resolved target check:** the node `samsung,pmu-syscon` points to has
   `compatible = samsung,exynos9810-pmu, samsung,exynos7-pmu, syscon`, `reg = <0x14060000 0x10000>`,
   and no clocks, resets or hwlocks (`/mnt/ssd/mm-research/fdtq.py` or `tree()`).
6. **Pack checklist** (design doc §5.3):
   - UFS node has `crownlte,read-only-diagnostic`;
   - no `ref_clk` or `ref-clk-freq` string in the DTB;
   - Image config has `SCSI_UFS_CROWNLTE_DIAGNOSTIC_RO=y`, `# SCSI_UFS_BSG is not set`,
     `# CHR_DEV_SG is not set`, `EXYNOS9810_PD_SURVEY=y`, and the query-guard option.

## 7. Pack and run (S31)

**Pack** (record every hash in PROVENANCE):

| Part | Choice |
|---|---|
| Kernel Image | built on top of the **UFS query-guard branch** (`crownlte-ufs-query-guard`, in progress by another agent) plus the MM0a commit. The guard **is present** in this Image, so no held-UFS exception to the pack rules is needed |
| DTB | `exynos9810-crownlte-romram-v23a-int16-mm0a.dtb` |
| Ramdisk | `rom-ram/build-60`, sha `2ff23fe1a0b7983ebd17c5b71cbd54d76b655937f75928f7c0cf86aa26a80a37` (int16 trial lineage; PID1 deadline 420 s on CLOCK_BOOTTIME) |
| Shim | `bbea9590ba9bf57c673cee723e4e6817c08cdea7` |
| Packer | the standard int16 ROM-RAM packer |

**Capture script: READY-only.**

- Put a copy of a READY-only script, e.g. `C:\Users\Patrick\tools\trial-romram-20261104\s1b-r5\ready-capture.ps1`,
  in the pack directory.
- Before the run, check that it contains `CROWNLTE-UFS-READY-1` and **does not** contain
  `CROWNLTE-UFS-PROBE-1` or `CROWNLTE-ROMRAM-START-1`.
- **Never use `romram-capture.ps1`**: it sends PROBE and START automatically.

**Runner.** Use the current RECOVERY trial runner by its CLI, `<pack-dir> <capture-seconds>
<capture-script>`:

```
run-trial.sh <pack-dir> 470 <pack-dir>\ready-capture.ps1
```

- **470 s**, as in the int16 trials. That covers gadget start through build-60's 420 s deadline and the
  restart. The runner default of 180 s is too short.
- The runner is being revised (journaled RECOVERY writes). Use whatever version is current, through its
  CLI and exit status only.

**This first run is also the vehicle check.** This exact Image/DTB/build-60 tuple has no READY-only
return evidence yet. A run that ends without the runner's success status is INCONCLUSIVE for MM0a and a
vehicle finding, not a survey result.

**Query-guard self-test line.** It is **not expected** in this run: the UFS never probes. Replacing it
as evidence:

- (a) Static: the PROVENANCE records the guard commit, the Image hash and the config option.
- (b) Runtime: the UFS stays held for the whole run (§8 items 4-5). So no UFS query or SCSI command is
  issued at all.

## 8. Host-side evaluation of `serial-ready.bin` (S33)

**Parsing.**

- Use only **sequenced kmsg frames**: lines matching `^<prio>,<seq>,<us>,[^;]*;` followed by the
  message.
- Deduplicate by `seq`. Ignore console copies without the frame header and `L;` logcat copies.
- A record is "present" only as a sequenced frame.
- **Capture loss:** a periodic sample counts as observed only if **both** `part=1/2` and `part=2/2` of
  that `s=` are present. Report every sample with one part missing.

**PASS requires all of these:**

1. **Target:** exactly one `pmu-target ok` record, with `res=0x14060000+0x10000`, `clocks=no resets=no
   hwlocks=no`. No `rejected` or `final` record.
2. **Samples:**
   - s=0 observed;
   - the late_init sample observed (s=1, or s=0 when `first_phase=late_init`);
   - **at least 6 of the 8 periodic samples observed** (pidx 0..7);
   - every observed sample has all 16 raw entries and all 16 verdicts, with no `ERR`;
   - `done … errors=0`.
3. **Held-window coverage:** at least one observed periodic sample whose part 1 **and** part 2 have
   `seq` greater than the `seq` of the PID1 frame
   `crownlte-diag: UFS readiness snapshot complete; probe remains held`.
4. **Held-UFS affirmative records** (sequenced frames):
   - `exynos9810-ufs 11120000.ufs: diagnostic first probe held for USB host`;
   - `crownlte-diag: ROMRAM PID1 running; UFS first probe held for host handshake`;
   - the `snapshot complete; probe remains held` frame above.
5. **No probe or start, through the final usable heartbeat:**
   - no `crownlte-diag: UFS probe frame accepted` or `ROMRAM start frame accepted` frame anywhere;
   - **every** `crownlte-diag: alive …` heartbeat, up to and including the last one before the
     deadline records, shows `probe_req=0 probe_ok=0 start_req=0 container=0` (and `ready=1` once
     READY was sent);
   - no `11120000.ufs` probe-progress line after the held record (e.g. `scsi host0: ufshcd`, `UFS probe
     bind begin`).
6. **Deadline evidence:**
   - `crownlte-diag: independent timer event=2 reason=1 … elapsed_ms=<≈420000>`;
   - `crownlte-diag: diagnostic deadline reached; independent child requesting default restart`.

   (Formats as in int16-sleepu-r7.)
7. **Runner:** success status, i.e. its confirmed new 4.9 boot after the trial and its verified RECOVERY
   restore. Record the runner version used.
8. **No fault:** no `Unhandled fault`, `SError`, `Internal error`, `WARNING:` or `BUG:` frame, and no
   `mmpd-survey:` frame outside §5.
9. **Static:** the forbidden-call grep (§2) is empty, and the §6 DT checks passed.

**INCONCLUSIVE** (not PASS, not FAIL):

- the summary or `done` record is missing;
- fewer than 6 periodic samples observed;
- item 3, 4, 6 or 7 missing because the capture ended or was lost;
- the runner reports no success (vehicle check).

**FAIL:**

- a `rejected` or `final` target record;
- any `ERR` read;
- any probe/start request or UFS probe progress (item 5);
- any fault (item 8);
- any static check failure (item 9).

**Host-computed results** (these feed the gates):

- For G2D and MFC: verdict counts over the **observed** samples. **stable = yes** iff every observed
  sample has the same verdict.
- **CONFIG evidence**: the number of observed samples with `!` for G2D and MFC. **It is reported even
  when every STATUS reads `on`**, and is carried into the G-MMPD / G-MMPD-FIRST evidence.
- All changes in the other domains, by sample and time.
- The kernel's own `stable=` and change records are cross-checked against the host's; a mismatch is
  reported.

## 9. Review

Before packing, run a sol-loop review (gpt-6.2-sol, high) of:

- the source;
- the forbidden-call grep output;
- the config delta;
- the §6 DT check output (hashes, tree diff, `/model`, resolved target);
- the capture script check;
- this brief.
