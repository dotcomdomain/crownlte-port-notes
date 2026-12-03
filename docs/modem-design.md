# crownlte modem (CP) on 6.12: Shannon SS310 SIPC over shared memory

Research and design only (read-only, 2026-11-16). Nothing was built, nothing touched the phone, no
EFS content was read, copied or printed. Every hardware or protocol claim cites a file:line or a
log line. Statements that could not be settled statically are marked **OPEN** with the read-only
probe that settles them.

| Tag | Path |
|---|---|
| K49 | gekko `/root/crownlte-hid-kernel` (running 4.9 kernel; objects and `.config` in `out/`) |
| MV1 | K49 `drivers/misc/modem_v1/` |
| MCU | K49 `drivers/misc/mcu_ipc/` (`mcu_ipc.c`, `shm_ipc.c`) |
| CAL | K49 `drivers/soc/samsung/cal-if/` |
| DT49 | K49 `arch/arm64/boot/dts/exynos/exynos9810-crownlte_eur_open_26.dts` (decompiled; phandles resolved by hand) |
| V | gekko `/mnt/ssd/host-builds/kernel-upgrade/rom-ram/testroot/vendor` (Lineage VENDOR.img from backups-20261103, mounted `ro,norecovery` by an earlier task; only read here) |
| SEP | V `etc/selinux/vendor_sepolicy.cil`, `etc/selinux/vendor_file_contexts` |
| T | 6.12 tree `/mnt/ssd/int16` (branch `crownlte-integration-16`, `74a0e0cbd`) |
| LOG49 | PC `C:\Users\Patrick\Downloads\Codex Projects\kernel-upgrade\research\diagnostic-capture\trial-kmsg-20261015\first-return\2-last_kmsg.bin`: a real 4.9 boot of this phone with the modem coming up (kmsg from 18 s to 404 s). Cited as `LOG49:<line>` |
| LOG612 | PC `C:\Users\Patrick\tools\trial-romram-20261104\bt-hal-r2-efs\logcat-all.txt`: 6.12 ROM-RAM trial, Lineage userspace, no modem driver |
| ABI | `roadmap/vendor-abi/VENDOR-ABI.md` |

---

## 0. Summary

- **The CP is on the SoC.** Exynos 9810 has an integrated Shannon modem. There is no PCIe/USB/HSIC
  link, no modem GPIOs, no AP-controlled modem PMIC rail. The AP side is: the PMU CP sequencer
  (partly secure, reached through SMC), one AP2CP config register, the AP↔CP mailbox
  (`mcu_ipc@14170000`), a 146 MiB reserved shared-memory window at `0xF0000000`, and two GIC SPIs
  (CP_FAIL 74, CP_WDT 440) plus the mailbox SPI 69.
- **Why the 6.12 trials fail today:** there is simply no modem driver. LOG612:2939-3112 shows
  `cbd` printing its configuration and dying at the first `/dev/umts_boot0` access, and `rild`
  exiting 255 on `Boot up process timeout(err:-1, waiting ONLINE)` / `Modem boot failure`. init then
  restarts both in a loop (`onrestart restart cpboot-daemon`, V `etc/init/init.vendor.rilchip.rc:13`).
  `RIL_SAP_Init not defined` is a harmless warning that 4.9 prints too.
- **CP boot does not need the TEE.** CP image authentication is an EL3 SiP call, `SMC 0x82000700`
  (mode 0 = secure boot, 1 = dump, 2 = re-init, 3/4 = CP_CTRL read/write, 5 = CP RAM logging),
  wrapped in the SSS crypto-clock call `SMC 0x82001011`. Confirmed in the 4.9 object code
  (`shmem_security_request` computes `x0 = 0x82001011 - 0x911 = 0x82000700`) and in LOG49:1137-1162
  (`return_value=0x00000000(CP_NO_ERROR)` after 130 ms). Nothing in this path touches Trustonic or
  RPMB, so the modem track is independent of TEE R1.
- **The full 4.9 boot sequence is in LOG49** (section 1.4): TOC read from RADIO, 4 image stages
  copied into CP memory, the secure-boot SMC, `AP2CP_CFG = 1`, the `0x900D/0xA00D` and
  `0x9F00/0xAF00` handshake, `INIT_START`/`PIF_INIT_DONE`, `CP_START`, ONLINE at +2.3 s.
  The 6.12 port can be judged line by line against it.
- **The persistent-write risk is all in userspace, through RFS.** The CP has no flash. Its NV
  (IMEI, calibration, network state) lives in `/mnt/vendor/efs/nv_data.bin`, which `cbd` copies into
  CP RAM at boot. The CP sends changes back over `/dev/umts_rfs0` to **rild** (`libsec-ril-impl.so`
  `ril-rfs` thread), which writes `nv_data.bin` and its backups (`.nv_data.bak`, `.nv_core.bak`,
  `.nv_state`, `nv.log`) and can **restore or rebuild NV automatically** (`RestoreNvDataFromBackup`,
  `Def Nv restored`, `NvBackup rebuilt`). `cbd` itself can **create a default NV** when the file is
  missing (`create_empty_nv`, `nv not exist path = %s create default NV`). Under 4.9's enforcing
  SELinux, cbd is read-only on EFS; **in the permissive 6.12 trials it is not**. So every trial
  before M7 must give the modem stack a RAM copy of EFS, never the real partition.
- **The port is a forward port of `modem_v1` + `mcu_ipc`/`shm_ipc`** (12,673 + 1,289 built lines on
  4.9). Upstream 6.12 has no Shannon/SIPC driver (`drivers/net/wwan` has only IOSM, MHI, t7xx,
  BAM-DMUX, RPMSG; `CONFIG_WWAN` is off in int16). The user ABI must stay byte-identical. T
  already builds the identical `cal-if/pmucal_cp.c` (`CONFIG_CP_PMUCAL=y`, no callers) and
  `exynos_smc()` (`drivers/soc/samsung/exynos9810-cal-smc.c`).
- **Two hardware traps are already known:** the PMU `CP_CTRL_NS/S` registers abort on non-secure
  MMIO (6.12 suspend S0ab, `Documentation/crownlte/suspend-s0.md:464,537`), so they go only
  through the SMC; and after the secure-boot SMC, EL3 sets up TZASC protection over CP memory
  (`smc_err_string`, MV1 `link_device_shmem.c:142-163`), so the AP must touch only the IPC, VSS
  and ZMB windows.
- **Voice-call audio depends on the audio track.** The CP loads the VSS (voice) firmware into its
  shared memory (TOC stage 3). ABOX starts it on `MODEM_EVENT_ONLINE` (K49
  `sound/soc/samsung/abox/abox.c:5826-5830`) and maps the VSS window (`abox.c:6071-6080`). M3 is
  split: SMS and call signalling first, call audio after the audio track maps the real VSS.
- **Sleep gets better, not worse.** Today the never-booted CP is a standing MIF requester ("MIF
  blocked", `roadmap/suspend-s1-design.md:131`). A booted CP that sleeps itself should let MIF
  go down. The CP keeps a suspend wakelock through mailbox IRQ 8 (MV1 `link_device_shmem.c:2909-2936`).

Top risks are in section 9, owner decisions in section 8, effort in section 10.

---

## 1. Hardware and firmware architecture as 4.9 sees it

### 1.1 Blocks, addresses, interrupts

| Item | Value | Evidence |
|---|---|---|
| Driver binding | `mif_pdata` node, `compatible = "sec_modem,modem_pdata"`, `reg = <0 0x10000 0>`, platform device `10000.mif_pdata`, driver `mif_sipc5` | DT49:12234-12245; MV1 `modem_main.c:638-640,992`; cbd uses `/sys/devices/platform/10000.mif_pdata/sim/ds_detect` (V `bin/cbd` strings) |
| `reg` start = MAIN image offset | `syscp_info->start` = 0x10000 = MAIN load offset in CP memory | MV1 `link_device_shmem.c:2212-2215` (`cpmem_info->start`), LOG49:930 (`MAIN m_offset=0x00010000`) |
| CP_FAIL IRQ | SPI 74 (`interrupts` index 0), enabled only while booting | DT49 `mif_pdata` `interrupts = <0 74 0 0 440 0>`; MV1 `modem_ctrl_ss310ap.c:705-716` |
| CP_WDT IRQ | SPI 440 (index 1), enabled only after boot | MV1 `modem_ctrl_ss310ap.c:722-734`, `:498` |
| Both IRQ flags | `IRQF_NO_SUSPEND | IRQF_NO_THREAD` | MV1 `modem_ctrl_ss310ap.c:691` |
| Mailbox | `mcu_ipc@14170000`, `compatible = "samsung,exynos-shd-ipc-mailbox"`, size 0x180, SPI 69, `mcu,irq_affinity_mask = <3>` (CPU0-1) | DT49:13164-13173; MCU `mcu_ipc.c:424-495,528-534` |
| Mailbox clock | `GATE_MAILBOX_AP2CP` / `_S` (CMU_APM Q-channel 0x14000000+0x3064/0x3068) | CAL `exynos9810/flexpmu_cal_system_exynos9810.h:1102-1103,1138-1139`; T `drivers/clk/samsung/clk-exynos9810-legacy.c:44-45` |
| PMU | `system-controller@14060000` (syscon) | DT49:4962-4968 |
| AP2CP_CFG | `0x14820000` bit 0 `AP2CP_CFG_DONE`: "If AP2CP_CFG is set, then CP_CPU will work" | MV1 `modem_ctrl_ss310ap.c:265-266,295-311` |
| Wake sources | `wakeup_stat_irqno` lists SPIs 440, 441, 442, 75, 69, 74, 71, 70 (WAKEUP_STAT bits 20-26, 29) | DT49 `exynos-pm` (`:4872-4885`); `roadmap/suspend-design.md:156` |
| GPIOs | **none used.** With `LINK_DEVICE_SHMEM` the mandatory modem GPIOs are compiled out (MV1 `modem_main.c:297,441-445`); none of the optional `mif,gpio_*` names exist in DT49. The DT `gpios` list (gpg3-3..0, gpg1-5..2) is read only by `get_system_rev()`, compiled out by `CONFIG_HW_REV_DETECT=y` (MV1 `modem_ctrl_ss310ap.c:149-183`). `modem_ctrl,gpio_cp_rst_n` is absent, so 4.9 logs "Invalied gpio" and continues (`:761-774`) | |
| PMIC rails | **none from the AP.** No regulator call in MV1/MCU (grep); no CP/RF-named regulator in DT49; `change_cp_pmu_manual_reset()` is a stub without `CONFIG_REGULATOR_S2MPU01A` (`modem_ctrl_ss310ap.c:40-48`, not set). The CP drives its RF front end itself. TCXO gating is in the PMU sequences (`TCXO_GATE_CP_SYS_PWR_REG`, below) | |

### 1.2 CP power and reset sequence (PMUCAL)

All sequences are in CAL `exynos9810/pmucal_cp_exynos9810.h:1-60` and run by
`pmucal_rae_handle_cp_seq()` (CAL `pmucal_rae.c:286-330`). Offsets 0x30 (`CP_CTRL_NS`) and 0x34
(`CP_CTRL_S`) are redirected to `SMC 0x82000700` with `x1 = 3` (read, `x2` = low/high half,
`x3` = 0 for CP_CTRL_S, 1 for CP_CTRL_NS) or `x1 = 4` (write, `x2` = value) (CAL `pmucal_cp.c:206-312`).
Everything else is plain MMIO on the PMU.

| Sequence | Steps | Used by |
|---|---|---|
| `cp_init` | CP_CTRL_NS bit1 `CP_PWRON` = 1 (SMC); CP_CTRL_S bit3 `CP_START` = 1 (SMC); delay 1024 µs; wait PMU 0x504 `RESET_SEQUENCER_STATUS[2:0] == 5`; wait GICD 0x10101238 bit 28 (`INTERRUPT_SET_PENDING`) | first SECURITY_REQ (MV1 `link_device_shmem.c:2295-2300`, `cal_cp_init()` at :2298) |
| `cp_status` | read PMU 0x504 [2:0] | `cal_cp_status()` |
| `cp_reset_assert` | PMU 0x1320-0x1338 `*_CP_SYS_PWR_REG` (reset-ahead, clean-bus, logic reset, TCXO gate, ISO, dump-PC) to their CP-down values; CP_CTRL_NS bit2 `CP_RESET_SET`; PMU 0x280 bit16 = 0; delay; wait 0x284 [23:16] == 0x80 | `ss310ap_off/_shutdown/_reset` (MV1 `modem_ctrl_ss310ap.c:344-445`) |
| `cp_reset_release` | CP_CTRL_S bit3 = 1 (SMC); wait 0x284 [23:16] == 0; wait GICD bit 28 | reset path on 9810 (`:434-436`) |
| `cp_active_clear` / `reset_req_clear` | CP_CTRL_NS bit6 / bit8 | CP_FAIL / CP_WDT handlers (`:73-77,97-101`) |
| `enable/disable_dump_pc_no_pg` | CP_CTRL_NS bit17 | off/reset/boot_off |

Measured on 4.9 (LOG49:945-954), first boot: `RESET_SEQUENCER_STATUS = 0x0` before init (so
**EL3 does not power the CP at cold boot**; the code comment at MV1 `modem_ctrl_ss310ap.c:297`
is wrong for this device), then `CP_CTRL_NS = 0x002016a2`, `CP_CTRL_S = 0x00000008`,
`RESET_SEQUENCER_STATUS = 0x5`, GICD bit 28 set, all within 1.2 ms.

Port notes:
- `pmucal_smc_write()` ORs the live value into the **static table entry** (`seq->value |= ...`,
  CAL `pmucal_cp.c:307`), so the table drifts after the first call. LOG49:1298 shows
  `CP_CTRL_NS = 0xc02016a2` at the second write. T has the identical file. The port should compute
  the new value locally (same result on the first call; deterministic afterwards).
- CP_CTRL_NS/S must never be read by MMIO on 6.12: the suspend S0ab trial took a synchronous
  external abort reading PMU+0x30 (`Documentation/crownlte/suspend-s0.md:464,537`).

### 1.3 Shared memory layout

Reserved memory (DT49:15-37): `modem_if` 0xF0000000, 0x9200000 (146 MiB), mapped (no `no-map`);
`cp_ram_logging` 0xF9200000, 32 MiB. The `shmem@F6E00000` node only carries sizes (the unit
address is meaningless): DT49:12600-12609.

| Region (offset from 0xF0000000) | Size | Content | Evidence |
|---|---|---|---|
| 0x0000000 BOOT | 0x1e40 used | CP boot loader (TOC stage 1). TOC copy at +0x200, CP memory map table at +0x2A0 | LOG49:924,929; MCU `shm_ipc.c:570-573` |
| 0x0010000 MAIN | 0x2410ec0 (36.1 MiB) | CP main image (stage 2) | LOG49:925,930 |
| 0x4900000 NV | 0x100000 (1 MiB) | **copy of `nv_data.bin`** (stage 4) | LOG49:927,932 |
| 0x7900000 VSS | 7 MiB (`shmem,vss_size`), 0x55ce10 used | voice firmware for ABOX (stage 3); `cp_size` = 0x7900000 | LOG49:926,931; DT49 `shmem,cp_size = <126877696>` |
| 0x8000000 IPC | 5 MiB | SBD rings (9 channels), mailbox-driven | DT49 `shmem,ipc_offset/ipc_size`; LOG49:1419-1462 |
| 0x8500000 ZMB | 11 MiB | zero-copy data buffers (`CONFIG_CP_ZEROCOPY=y`) | DT49 `shmem,zmb_offset/zmb_size`; MV1 `link_device_shmem.c:3915-3925` |
| after ZMB | 2 MiB | VSS parameters ("VPA", size only from the CP map table) | MCU `shm_ipc.c:237-246,605-608` |

How 4.9 maps it: boot, IPC and VSS through `vmap(phys_to_page(...), pgprot_writecombine)`
(MCU `shm_ipc.c:328-403`); **ZMB through `phys_to_virt()`**, i.e. the cacheable linear map
(`:379-385`). No cache maintenance exists anywhere in MV1 (grep for flush/inval: none). 6.12
reserves `modem-if@f0000000` with `no-map` (T `exynos9810-crownlte-romram-v23a.dts:1022-1025`,
LOG612:318), so the port must use `memremap()`; the ZMB attribute is **OPEN** (section 9 R6).

`shm_probe()` reads a "MEM" table from CP memory at +0x2A0 at every kernel boot. If it verifies,
`use_cp_memory_map = 1`, sizes come from it, and the secure-boot SMC gets `mode | phys_base`
(MCU `shm_ipc.c:556-621`; MV1 `link_device_shmem.c:2293-2294`). On a cold boot that RAM holds
no table and the DT values are used. So 4.9's SMC argument depends on whether a CP image is left
in RAM from the previous boot. **OPEN**: which variant this phone uses after a warm reboot (probe
P49-1: `dmesg | grep -iE 'memory map|table_id|shm_ipc|paddr='` on 4.9 shortly after boot).

ACPM dump window: `acpm_ipc` `dump-base/dump-size` (MCU `shm_ipc.c:666-676`), used only for crash
dumps.

### 1.4 Boot protocol cbd ↔ kernel (from LOG49)

cbd is started by `service cpboot-daemon /vendor/bin/cbd -d -tss310 -bm -mm -P
platform/11120000.ufs/by-name/RADIO` (V `etc/init/init.baseband.rc:12-16`). Ioctls are
`_IO('o', nr)` (MV1 `modem_prj.h:74-128`). Sequence on 4.9 (time = kernel seconds):

| t | Step | Kernel side |
|---|---|---|
| 20.236 | reads `androidboot.debug_level` (0x4f4c = LOW), `/proc/device-tree/model_info-system_rev` (`028`) | - |
| 20.643 | `NV validation done` (reads `/mnt/vendor/efs/nv_data.bin`), wake lock `ss310` via `/sys/power/wake_lock` | - |
| 20.644 | opens `/dev/umts_boot0`, RADIO, NV; parses TOC: BOOT, MAIN, VSS, NV (LOG49:924-932) | `misc_open` |
| 20.645 | ioctl 0x45 `GET_SHMEM_SRINFO` (crash info area) | MV1 `link_device_shmem.c:2641` |
| 20.645 | ioctl 0x53 `SECURITY_REQ {mode 2}` (re-init). On first boot: `cal_cp_init()`, then SMC returns 0xb `CP_NOT_WORKING`; cbd ignores it | `:2261-2313`; LOG49:940-956 |
| 20.646-20.925 | ioctl 0x40 `XMIT_BOOT` × 4 stages (BOOT → +0, MAIN → +0x10000, VSS → +0x7900000, NV → +0x4900000), plain `copy_from_user` into the boot window | `:2170-2241`; LOG49:958-1136 |
| 20.926-21.055 | ioctl 0x53 `SECURITY_REQ {mode 0, size_boot 0x1e40, size_main 0x2410ec0}` → `SMC 0x82000700(0[|base], 0x1e40, 0x2410ec0)` → `CP_NO_ERROR` | LOG49:1137-1162 |
| 21.110 | ioctl 0x19 `MODEM_ON`: mailbox regs reset to 0, AP status word = `sys_rev << 6 | ds_det << 14` (0x4700), PDA_ACTIVE = 1, `AP2CP_CFG` 0 → 1, `msleep(300)` | `modem_ctrl_ss310ap.c:210-263,267-342`; LOG49:1220-1273 |
| 21.421 | ioctl 0x22 `BOOT_ON`: state BOOTING, CP_FAIL IRQ on, poll mailbox `cp_status` (≤ 100 × 10-20 ms) → 1 | `:447-478`; LOG49:1274-1281 |
| 21.421 | ioctl 0x28 `DL_START`: reset IPC map, magic `BOOT` (0x424F4F54), AP status = 1 | `link_device_shmem.c:2432-2464`; `modem_ctrl_ss310ap.c:604-611` |
| 21.421-21.424 | handshake over `umts_boot0` write/read: `0x900D → 0xA00D`, `0x9F00 → 0xAF00` | LOG49:1287-1293 |
| 21.424 | ioctl 0x23 `BOOT_OFF`: dump-PC bit cleared (SMC), wait `init_cmpl` ≤ 15 s | `modem_ctrl_ss310ap.c:480-508` |
| 22.565 | CP mailbox cmd `INIT_START` → SBD rings built in IPC window → `PIF_INIT_DONE` to CP | `link_device_shmem.c:439-484`; LOG49:1418-1463 |
| 22.569 | CP cmd `CP_START` → `rild_ready()` (needs `umts_ipc0` **and** `umts_rfs0` open) → `INIT_END` to CP if ready; ONLINE; `MODEM_EVENT_ONLINE` | `:559-648,410-437`; LOG49:1464-1475 |
| 22.570 | ioctl 0x48 `CLR_CP_BOOTLOG`; cbd releases `umts_boot0`, drops its wake lock, `Boot up process done!!!`, then `status_loop` (poll on `umts_boot0`) | LOG49:1477-1503 |
| 22.601-22.712 | rild (thread `MBM`) opens `umts_ipc1` (→ `INIT_END`, clock table written to shmem), `umts_ipc0`, `umts_rfs0` | `shmem_init_comm` (`:2013-2074`); LOG49:1504-1580 |
| 38.3 | rild opens `rmnet0`, `rmnet1` | LOG49:3313,3321 |

The CP DVFS clock table the AP writes (`write_clk_table_to_shmem`, `link_device_shmem.c:486-557`)
comes from the ECT `dvfs_cpucl0/cl1/mif/int` domains (`:3860-3880`): 14 CL0, 21 CL1, 11 MIF and
6 INT levels on 4.9 (LOG49:1505-1566).

### 1.5 IPC devices and data path

21 io devices are declared (DT49 `iodevs`, `mif,num_iodevs = <21>`); `smd4` (`kor_skt`) and
`umts_ciq0` (`usa_att`) are region-gated (MV1 `modem_main.c:820-824`). Format codes: 0 FMT, 1 RAW,
2 RFS, 3 MULTI_RAW, 4 BOOT, 5 DUMP; io_type 0 misc, 1 net, 2 dummy (MV1 `modem_v1.h`).

| Node | ch | Kind | User | Notes |
|---|---|---|---|---|
| `umts_boot0` | 215 | misc, BOOT | cbd, rild (`MBM`) | all boot ioctls; status poll |
| `umts_ramdump0` | 225 | misc, DUMP | cbd | crash dump read (debug MID/HIGH only) |
| `umts_ipc0`, `umts_ipc1` | 235, 236 | misc, FMT | rild | SIPC5 FMT (RIL protocol) |
| `umts_rfs0` | 245 | misc, RFS | rild (`ril-rfs`) | **remote file system for the CP**, DL ring 512 × 2 KiB |
| `umts_csd` | 1 | misc, RAW | CSVT | circuit-switched data |
| `umts_router`, `umts_dm0`, `umts_cass` | 25, 28, 35 | misc, RAW | data router, DIAG, CASS | |
| `rmnet0-7` | 10-17 | netdev, `ARPHRD_RAWIP`, `IFF_POINTOPOINT|IFF_NOARP|IFF_MULTICAST`, MTU 1500, 2 TX queues (QoS) | rild | MV1 `modem_io_device.c:1383-1396,1531-1561` |
| `multipdp`, `multipdp_hiprio` | - | dummy misc + sysfs `waketime`, `loopback`, `txlink` | RIL | `:1563-1590` |

- Per-iod RX wakelock: 200 ms (or `waketime`) on each received frame (`modem_io_device.c:171-175`).
- `misc_read` returns one SIPC frame per read and waits at most 100 ms (`:1084-1110`).
- Data: SBD ring buffers + NAPI (`CONFIG_LINK_DEVICE_NAPI=y`), GRO flush timer 10 ms
  (`link_device_shmem.c:2316-2340`), zero-copy DL buffers in ZMB.
- CP performance requests: mailbox IRQs 5/6/7 carry an index into the clock table; 4.9 turns them
  into `PM_QOS_CLUSTER0/1_FREQ_MIN`, `PM_QOS_BUS_THROUGHPUT` (MIF) and `PM_QOS_DEVICE_THROUGHPUT`
  (INT) (`:3790-3822`, `:2804-2907`). `IOCTL_MODEM_AIRPLANE_MODE` drops the MIF floor (`:2560-2579`).
- **CLAT:** 4.9 has `CONFIG_KLAT=y` with `/sys/kernel/clat/{xlat_plat,xlat_addrs,xlat_v4_addrs}`
  (MV1 `modem_klat.c:1018-1045`). Vendor rc only chowns them (V `init.samsungexynos9810.rc:435-440`);
  no Lineage binary writes them (ABI raw ELF path list has no `/sys/kernel/clat`). Lineage uses
  AOSP clatd (tun + BPF). So KLAT is dormant on 4.9 Lineage and need not be ported.
- RIL network expectations: `/dev/tun`, `/proc/sys/net/ipv6/conf/<if>/{accept_ra,accept_ra_defrtr,autoconf,dad_transmits,disable_ipv6,forwarding,mtu,router_solicitations,accept_dad}`, `/proc/net/if_inet6`, `/proc/net/ipv6_route`, `/proc/net/dev`; optional (absent on 6.12, presumably tolerated): `/proc/net/xt_qtaguid/iface_stat_fmt`, `/proc/sys/net/ipv4/tcp_netpm*`, `/proc/sys/net/core/support_dropdump` (V `lib64/libsec-ril-impl.so` strings).
- Privacy: 4.9 logs the first 16 bytes of every IPC frame to kmsg (`mif_pkt(..., "LNK-RX"/"LNK-TX")`,
  MV1 `link_device_shmem.c:800,1017,1348,1377,1617`; 975 lines in LOG49). FMT frames can carry
  subscriber identifiers. **The 6.12 port must not log payload bytes**; the project's pstore and
  serial captures land on the PC.

### 1.6 RFS (the CP's remote file system)

- Served by rild, not by a separate daemon: `libsec-ril-impl.so` has `ProcessRfsMessage`,
  `CheckRfsDirectory`, `MakeRfsDirectoryName` and the command set `RFS_OPEN_FILE, RFS_READ_FILE,
  RFS_WRITE_FILE, RFS_CREATE_FILE, RFS_UNLINK_FILE, RFS_RENAME_FILE, RFS_MAKE_DIR, RFS_REMOVE_DIR,
  RFS_FTRUNCATE_FILE, RFS_PUT_FILE, RFS_GET_FILE(_INFO), RFS_NV_READ_ITEM, RFS_NV_WRITE_ITEM,
  RFS_NV_WRITE_ALL_ITEM, RFS_NV_RESTORE, RFS_NV_BUFFER_MESSAGE` (V strings). Its config line:
  `rfsIfName[%s], nvHeader[%s], modemDev[%s], nvSize[%d], nvDir[%s] nvOffSet[%d]`.
- NV files (V strings): `/mnt/vendor/efs/nv_data.bin`, `%s/.%s_data.bak`, `%s/.%s_core.bak`,
  `%s/.%s_state`, `%s/%s.log` (i.e. `.nv_data.bak`, `.nv_core.bak`, `.nv_state`, `nv.log`), MD5
  checksum logic (`CheckNvDataChecksum`, `MD5 on/off`), backup/restore (`BackupNvData`,
  `RestoreNvData`, `RestoreNvDataFromBackup`, `Def Nv restored`, `NvBackup rebuilt`,
  `Not exist secure efs, NvBackup stopped`).
- **OPEN:** the RFS root directory for non-NV files. GUESS: `/mnt/vendor/efs` (the only writable
  candidate in the strings). Probe P49-2 settles it (section 7, M0).
- The kernel's part is only transport: `umts_rfs0` must be open before the CP gets `INIT_END`
  (MV1 `link_device_shmem.c:410-437`).

### 1.7 Crash dump and silent reset

- CP-initiated: mailbox cmd `CRASH_RESET` → STATE_CRASH_RESET (silent reset), `CRASH_EXIT` →
  STATE_CRASH_EXIT (dump); CP_WDT SPI 440 → STATE_CRASH_WATCHDOG; CP_FAIL SPI 74 during boot →
  STATE_CRASH_RESET (MV1 `link_device_shmem.c:650-716`; `modem_ctrl_ss310ap.c:58-110`).
- AP-initiated: `IOCTL_MODEM_FORCE_CRASH_EXIT` (RIL uses 0x34), sysfs `do_cp_crash`
  (MV1 `modem_main.c:721-747`), bus-monitor notifier (not built). The AP writes the crash owner into
  the mailbox and sends `CMD_CRASH_EXIT`; without `CRASH_ACK` a timer forces the state
  (`link_device_shmem.c:336-408`).
- cbd with `debug_level` LOW (this phone: 0x4f4c, LOG49:687-689): `STATE_CRASH_RESET, wait
  onrestart by rild` / `DBG_LOW, wait onrestart by rild` → rild dies → init restarts
  cpboot-daemon → full boot again (re-init SMC mode 2). Dump files go to `/data/vendor/log/cbd`,
  `/sdcard/log` (cbd strings); `last_sr_info_umts` in `/data/vendor/log/cbd/err` (LOG49:933).
- **Kernel panic path:** `IOCTL_MODEM_CP_UPLOAD` (0x35) calls `panic("CP Crash ...")`
  (MV1 `modem_io_device.c:815-828`). cbd uses it for "Go to UPLOAD mode" at debug MID/HIGH.
  6.12 has no Samsung upload mode, so this must not panic there (decision D5).
- Shutdown/reboot: `modem_shutdown()` → `ss310ap_shutdown()`: wait up to 3 s for the CP to go
  offline, wake it, dump-PC, reset assert (MV1 `modem_main.c:883-892`, `modem_ctrl_ss310ap.c:361-397`).
- Debug escape: `ss310ap_reset()` skips the reset when IPC word +0xF80 == 0xDEB
  (`modem_ctrl_ss310ap.c:410-414`). Keep it out of 6.12.

### 1.8 Sleep interplay in 4.9

- Suspend (`modem_suspend`, MV1 `modem_main.c:894-933`): writes the kernel time into mailbox 9,
  clears PDA_ACTIVE (mailbox 2 bit 5) and raises AP2CP IRQ 3. Resume sets it back (`:935-982`).
- CP wakelock: mailbox IRQ 8, bit `sbi_cp2ap_wakelock` (mailbox 3 bit 6) → hold / release a
  `WAKE_LOCK_SUSPEND` named after the link (`link_device_shmem.c:2909-2936,3826`).
- `exynos_pm_syscore_suspend()` refuses sleep while PMU `CP_STAT` (0x14060038) == 0 ("sleep
  canceled by CP reset", K49 `drivers/soc/samsung/exynos-pm.c:293-294`, `exynos-pmu.c:172-180`).
  On 6.12, with the CP never booted, `CP_STAT = 0x1` (`suspend-s0.md:238`).
- The TMU `AP_SUSPEND` ACPM message carries a CP-network flag (`roadmap/suspend-design.md:68,323`).
- DT `cp_call_mode_idx = <10>` exists (DT49:4880) but no 4.9 consumer was found (grep `cp_call`).

---

## 2. What CP boot needs from the secure world

| Call | Purpose | Callers | Notes |
|---|---|---|---|
| `SMC 0x82001011 (0 / 1)` | SSS (security subsystem) clock on / off | around every secure-boot request (MV1 `link_device_shmem.c:2292,2303`), CP RAM logging (`modem_utils.c:1440-1448`) | `SMC_ID_CLK`, MV1 `modem_v1.h:31-33` |
| `SMC 0x82000700 (mode, a2, a3)` | mode 0 secure boot (a2 = BL size, a3 = main size), 1 dump mode (a3 = phys + ipc_off), 2 re-init (0, 0), 5 CP RAM logging | `shmem_security_request()` (`:2261-2313`), `shm_get_security_param2/3()` (MCU `shm_ipc.c:280-326`) | return codes `smc_err_string` (`link_device_shmem.c:142-163`): `CP_NOT_ALIGN_64KB, CP_MEM_TOO_BIG, CP_WRONG_TZASC_REGION_NUM, CP_MEM_IN_SECURE_DRAM, CP_INVALID_CP_BASE, CP_CORRUPTED_CP_MEM_INFO, ...` |
| `SMC 0x82000700 (3/4, ...)` | CP_CTRL_S/NS read / write | PMUCAL (CAL `pmucal_cp.c:206-312`) | only path to those registers |

Interaction with the TEE work:
- **No dependency on Trustonic or RPMB.** The calls are SiP fast calls handled by EL3; no
  `/dev/mobicore`, no TA, no RPMB relay is involved, and none of the CP error codes relates to
  rollback. TEE R1 (read-only RPMB relay) neither helps nor blocks the modem. **OPEN (low)**: that
  EL3 does not forward the verification to the secure OS. M1 settles it, since 6.12 trials run
  without the TEE daemon.
- **TZASC.** The error names say EL3 programs TZASC regions over CP memory. After a successful
  mode-0 call, AP accesses to the protected part (BOOT/MAIN/NV, probably VSS for ABOX via its
  own window) can abort. Rules for 6.12: `no-map` stays; map only IPC, ZMB, VSS(-param) and the
  first page (for the MEM table, read before any SMC, as 4.9 does at probe); never touch the boot
  window after the SMC except in dump mode, which 4.9 sets up through mode 1 first.
- The CP_RAM_LOGGING SMC (mode 5) runs only with `androidboot.cp_reserved_mem=on` (MCU
  `shm_ipc.c:503-512`, MV1 `modem_main.c:846-850`). **OPEN**: the value on this phone (P49-1:
  `cat /proc/cmdline | tr ' ' '\n' | grep cp_reserved_mem`). Recommendation: leave it off on 6.12.
- The project's existing `exynos_smc()` (T `exynos9810-cal-smc.c`) matches 4.9's ABI (`x0..x3`,
  `dsb sy` first, `a0` returned as int).

---

## 3. Every write to persistent storage by the 4.9 modem stack

The CP has no flash and no storage access of its own. Every persistent write comes from AP
userspace. The kernel driver writes nothing persistent.

| # | Writer | Target | When | Under 4.9 enforcing SELinux | Risk |
|---|---|---|---|---|---|
| W1 | rild `ril-rfs` (`RFS_NV_WRITE_ITEM`, `RFS_NV_WRITE_ALL_ITEM`) | `/mnt/vendor/efs/nv_data.bin` | when the CP pushes NV changes (network state, user settings; frequency **OPEN**, P49-2) | `allow rild bin_nv_data_efs_file (file (... read write setattr append unlink ...))` (SEP vendor_sepolicy.cil:4265). File label **OPEN**: `/efs/nv_data\.bin(.*)` → `bin_nv_data_efs_file`, but `/mnt/vendor/efs(/.*)?` → `efs_file` (vendor_file_contexts:291-293) and the vendor rc runs `restorecon_recursive /mnt/vendor/efs` (V init.samsungexynos9810.rc:810). If the inode is `efs_file`, 4.9 Lineage already denies these writes | **IMEI/calibration** (whole-file rewrite) |
| W2 | rild NV backup/restore (`BackupNvData`, `RestoreNvData*`, `Def Nv restored`, `NvBackup rebuilt`) | `.nv_data.bak`, `.nv_core.bak`, `.nv_state`, `nv.log`, and `nv_data.bin` itself | checksum mismatch, missing file, factory commands (`DoOemFactoryNvBackupRequest`) | no rule lets rild create files in `efs_file` dirs or write `efs_file`, so most of this is denied; restore *into* `nv_data.bin` is allowed if W1's label is `bin_nv_data_efs_file` | **highest**: a "restore" from a stale backup or a default NV loses IMEI/calibration |
| W3 | rild RFS file ops (`RFS_CREATE/WRITE/UNLINK/RENAME/MAKE_DIR/REMOVE_DIR/FTRUNCATE/PUT_FILE`) | RFS root (GUESS `/mnt/vendor/efs`) | CP-driven | only `app_efs_file` (`/efs/FactoryApp`, `/efs/root`) is writable (SEP :4247-4250) | medium |
| W4 | cbd `create_empty_nv` / `default nv file create` | `/mnt/vendor/efs/nv_data.bin` (and `nv_5g_data.bin`, `fsm_data.bin`) | NV file missing or invalid | cbd is read-only on EFS (SEP :3180-3186) | **in permissive trials this write is allowed** |
| W5 | rild | `/data/vendor/secradio/*`, `/data/vendor/log/*`, `/data/log/*` | normal | allowed | /data only (tmpfs in trials) |
| W6 | cbd | `/data/vendor/log/cbd/err/last_sr_info_umts`, crash dumps in `/data/vendor/log/cbd`, `/sdcard/log` | crash; dumps only at debug MID/HIGH | allowed | /data only |
| W7 | rild string `/dev/block/param` | PARAM partition | **OPEN** what for; no SEP rule gives rild `param` block access (only `radio_block_device` read, :4232), so it fails under enforcing | low (never exposed in trials) |
| W8 | RADIO partition (CP firmware) | - | never written: cbd and rild have read-only `radio_block_device` rules (SEP :3168,:4232) | - | none |
| W9 | CPEFS | - | fstab mounts it `ro,noload` (V `fstab.samsungexynos9810:10`) | - | none |
| W10 | init (not the modem, listed for EFS completeness) | `/efs/FactoryApp/*` stubs, `/efs/bluetooth`, `/efs/maxim` | every boot (V init.samsungexynos9810.rc:734-800) | allowed | already handled by the EFS_RO mechanism |
| W11 | intents from RIL: `SEC_FACTORY_RESET`, `IMEI_CERT_FAIL` | Samsung apps (absent on Lineage) | on IMEI/NV failures | n/a | a factory reset would write MISC/BCB. **OPEN**: confirm no Lineage receiver for `android.intent.action.SEC_FACTORY_RESET` (static grep of SYSTEM services.jar, read-only) |

No AVC denial from `rild` or `cbd` appears in LOG49 (0-404 s; 520 denials, none from these
domains). That does not prove NV writes succeed; it may only mean none happened in that window.

### 3.1 Trial policy: the modem never sees the real EFS before M7

The ROM-RAM vehicle already has the building block: TEE T2's `rr_t2_efs()` (gekko
`rom-ram/src/romram.h:772-818`) opens the EFS block device `O_RDONLY|O_NOFOLLOW` after `BLKROSET`,
copies it once into a private 0700 tmpfs, hashes it and loop-mounts the copy `ro,noload`; the
real device is never mounted. The modem needs:

| Mode | Used in | How | What it proves / what breaks |
|---|---|---|---|
| **EFS-RO** | M0, M1 | T2 copy, loop `LO_FLAGS_READ_ONLY`, ext4 `ro,noload`, bound to `/mnt/vendor/efs` and `/efs` | every write fails `EROFS`. cbd boots the CP with the real NV (read). rild NV writes, backups and restores fail; expect `NvBackup backup failed` / write errors in logcat; the CP keeps its NV changes in RAM until reboot. Nothing is lost on the device |
| **EFS-RAM-RW** | M2-M6 | same copy, but loop RW and ext4 `rw` on the tmpfs image. Writes land in RAM and vanish at reboot. At the end the vehicle logs a **change report**: per path, created / deleted / size / changed (yes/no), plus a SHA-256 of the new file (a hash, never content) | real RIL behaviour, incl. which files 6.12 would write. A rebuilt or restored NV shows up as "changed" and fails the stage |
| **RADIO-RAM** | M0-M6 | same guarded read of `RADIO` (unique PARTNAME, bound ≤ 128 MiB) into tmpfs, loop read-only, exposed as `/dev/block/platform/11120000.ufs/by-name/RADIO` (init then links `/dev/mbin0`) | cbd reads the exact image 4.9 boots |
| **CPEFS-RO** | M2+ | same as EFS-RO (the CP may read it through RFS) | - |

Rules for every pre-M7 trial:
- `nv_data.bin` and the rest of EFS stay inside phone RAM; no EFS or NV byte goes to gekko, the
  PC, logs or notes. The change report carries names, sizes and hashes only.
- The vehicle refuses to start `cpboot-daemon` unless `/mnt/vendor/efs` is the RAM copy (mount
  source = loop on the vehicle tmpfs) and the real EFS block node is `BLKROGET == 1`.
- PASS of every stage requires: no `nv not exist`, `create default NV`, `create_empty_nv`,
  `Def Nv restored`, `Nv restored`, `NvBackup rebuilt`, `IMEI_CERT_FAIL`, `EFS filesystem error` in
  logcat/kmsg, and (RAM-RW) `nv_data.bin` unchanged unless the stage expects NV traffic.
- IMEI sanity without printing it: a script computes SHA-256 of the IMEI string returned by the
  telephony service on 6.12 and compares it with the same hash taken on 4.9 (P49-3). Only the
  match result is logged.

What breaks while NV writes are refused: settings the CP wants to persist (last registered PLMN,
band/scan caches, user network-mode choice, SMS-over-IMS flags) are lost at reboot; the first
attach after each boot may be slower. IMEI and RF calibration are only read, so they are not at
risk in EFS-RO or EFS-RAM-RW.

---

## 4. The 6.12 port plan

### 4.1 Driver: forward-port, not upstream

- Upstream 6.12 has nothing that speaks SIPC5/SBD over Exynos shared memory. Samsung's later `cpif`
  (Exynos 9820+, and Google's gs101 fork) is a descendant with the same ioctl family, but it is
  built around other link types and would need more adaptation than `modem_v1`, whose behaviour
  LOG49 documents step by step. Forward-port `modem_v1` and use `cpif` only as a reference for
  modern kernel APIs.
- Keep (built on 4.9, 12,673 + 1,289 lines): `modem_main`, `modem_io_device`, `modem_utils`,
  `modem_variation`, `modem_notifier`, `modem_ctrl_ss310ap`, `link_device_shmem`,
  `link_device_memory_{sbd,flow_control,snapshot,debug}`, `modem_dump`, `mcu_ipc`, `shm_ipc`.
- Drop: `modem_argos_notifier` (IRQ affinity from DT is enough), `modem_klat` (dormant on
  Lineage), `modem_pktlog`, everything under `#ifdef` LLI/HSIC/C2C/PCIE/IOSM/SMAPPER/SPI, exynos-snapshot
  hooks (`mif_set_snapshot` → no-op), bus-monitor notifier, the 0xDEB debug escape, payload logging.
  Estimated port size ≈ 10k lines.
- Location: `drivers/misc/modem_v1/` and `drivers/misc/mcu_ipc/` as in 4.9. The file
  `modem_ctrl_ss310ap.c` must keep its name (or use `MODULE_PARAM_PREFIX "modem_ctrl_ss310ap."`) so
  `/sys/module/modem_ctrl_ss310ap/parameters/ds_detect` exists (V init.baseband.rc:19-20).
- 6.12 API changes: `wake_lock` → `wakeup_source_register()` + `__pm_stay_awake/__pm_relax` /
  `pm_wakeup_ws_event()`; `pm_qos_add_request(PM_QOS_CLUSTER*_FREQ_MIN)` → `freq_qos_add_request()`
  on cpufreq policies 0 and 4; `PM_QOS_BUS/DEVICE_THROUGHPUT` → `dev_pm_qos_add_request(DEV_PM_QOS_MIN_FREQUENCY)`
  on the project's MIF/INT devfreq devices (T exynos9810-acpm-devfreq; 6.12 has 8 MIF levels vs 11
  on 4.9, so requests above 1794 MHz clamp); `setup_timer`/`mif_add_timer` → `timer_setup()`;
  `getnstimeofday`/`timespec` → `ktime_get_real_ts64()`; `netif_napi_add()` signature;
  `vmap(phys_to_page)` and `phys_to_virt` on a `no-map` region → `memremap()` (see R6);
  `of_get_named_gpio` uses disappear (no GPIOs needed); ECT tables via T's `ect_parser`.
- Reuse from T: `cal_cp_*()` (`cal-if.c:463-500`, identical `pmucal_cp.c`), `exynos_smc()`.
- 6.12-only guards (trial DTB flags, same style as the other gates):
  - `samsung,crownlte-g-cp` absent → `SECURITY_REQ`, `MODEM_ON`, `MODEM_RESET`, `MODEM_OFF`,
    `DUMP_START`, `FORCE_CRASH_EXIT` return `-EPERM` and log `G-CP closed`. Nodes, reads and status still work.
  - `samsung,crownlte-cp-readonly` (M0): mailbox probe without the 4.9 `INTCR1` write; logs the
    read-only snapshot (section 7, M0).
  - `IOCTL_MODEM_CP_UPLOAD` never panics: it logs the (sanitised) crash string to pstore and returns 0 (D5).
  - The modem stops before reboot/power-off: `modem_shutdown()` must run before the int16
    G-POWEROFF path (T `exynos9810-diagnostic-restart`), so no NV transfer is cut mid-write.
  - Optional debug: count RFS command codes per type (no payload) to learn the CP's write pattern.
    The code offset in the RFS frame must first be confirmed from libsec-ril-impl disassembly.

### 4.2 Device tree (trial DTBs only until M6 PASS)

- Root: `model_info-system_rev = "028"` already exists in T (`exynos9810-crownlte-romram-v23a.dts:14`).
  The 6.12 trial cmdline has no `androidboot.revision` (LOG612 cmdline), which 4.9's
  `CONFIG_HW_REV_DETECT` reads (MV1 `modem_ctrl_ss310ap.c:149-157`, LOG49:1226 `sys_rev:28`).
  The port reads the board revision from DT instead (same value, 28).
- `mif_pdata@10000` (node name and `reg = <0 0x10000 0>` exactly as DT49, so the device is
  `10000.mif_pdata`), all `mif,*`, `mbx_*`, `sbi_*` properties and the `iodevs` children copied
  from DT49:12234-12597; interrupts SPI 74, 440; `samsung,crownlte-g-cp` only in trial DTBs.
  Check that 6.12 names a zero-size `reg` node `10000.mif_pdata` (if not, give it size 1).
- `shmem` node with the DT49 sizes; reserved `modem-if@f0000000` (already `no-map` in T),
  `cp-ram-logging@f9200000` (already reserved).
- `mcu_ipc@14170000` with `clocks = <&... GATE_MAILBOX_AP2CP>` so the gate is held on.
- `samsung,sleep-with-cp-off` (T suspend code) stays until M5; then the 4.9 CP_STAT gate is restored.

### 4.3 Userspace contracts to satisfy exactly

| Contract | Value | Source |
|---|---|---|
| char devices | `/dev/umts_boot0, umts_ramdump0, umts_ipc0, umts_ipc1, umts_rfs0, umts_csd, umts_router, umts_dm0, umts_cass, multipdp, multipdp_hiprio` (misc, dynamic minor) | DT49 iodevs |
| netdevs | `rmnet0`..`rmnet7`, `ARPHRD_RAWIP` | MV1 `modem_io_device.c:1383-1396` |
| ioctls on boot0 | 0x19 ON, 0x20 OFF, 0x21 RESET, 0x22 BOOT_ON, 0x23 BOOT_OFF, 0x24 BOOT_DONE, 0x27 STATUS (returns enum `modem_state`, SIM attach/detach), 0x28 DL_START, 0x32 DUMP_START, 0x33 DUMP_UPDATE, 0x34 FORCE_CRASH_EXIT, 0x35 CP_UPLOAD, 0x40 XMIT_BOOT (`struct modem_firmware`, packed 32 bytes), 0x45/0x46 SRINFO, 0x47/0x48 CP bootlog, 0x51 MIF_LOG_DUMP, 0x53 SECURITY_REQ (`struct modem_sec_req`, 16 bytes), 0x54/0x57/0x58/0x59 dumps, 0x55 CRASH_REASON, 0x56 AIRPLANE_MODE; 0x25/0x26 protocol suspend/resume, 0x30/0x31 net suspend/resume (RIL) | MV1 `modem_prj.h:74-128,165-198` |
| ioctls without a 4.9 handler | cbd 0x36, 0x65, 0xde; RIL 0x61 → `-EINVAL` exactly as 4.9 | ABI rows "cbd boot daemon", "RIL ioctls" |
| `modem_state` enum order | OFFLINE, CRASH_RESET, CRASH_EXIT, BOOTING, ONLINE, NV_REBUILDING, LOADER_DONE, SIM_ATTACH, SIM_DETACH, CRASH_WATCHDOG | `modem_prj.h:147-158` |
| read semantics | one frame per `read()`, 100 ms wait, poll on state change | `modem_io_device.c:595,1084-1110` |
| sysfs | `/sys/module/modem_ctrl_ss310ap/parameters/ds_detect` (rw, written by init with `ro.vendor.multisim.simslotcount`), `/sys/devices/platform/10000.mif_pdata/{modem_state,do_cp_crash}`, `/sys/devices/virtual/misc/multipdp/waketime`, `/sys/power/wake_lock` (cbd), `/proc/device-tree/model_info-system_rev` | V init.baseband.rc; MV1 `modem_main.c:721-747`; cbd strings |
| tolerated if absent (4.9 lacks them too) | `/sys/devices/platform/10000.mif_pdata/sim/ds_detect`, `/sys/devices/virtual/misc/umts_dm0/dm_state`, `/sys/kernel/debug/svnet/mem_dump`, `/sys/class/sec/switch/check_cpboot`, `/dev/drb` (`CONFIG_DEV_RIL_BRIDGE` not set), `/sys/kernel/clat/*` | K49 grep; out/.config:1515 |
| uevents | only the standard misc/net add events; ueventd modes: `/dev/umts* 0660 system radio`, `umts_dm0`/`umts_router 0660 radio radio`, `umts_csd system loop_radio` | V `etc/ueventd.rc:150-163` |
| properties set by cbd | `vendor.cbd.boot_done`, `vendor.cbd.cpboot`, `vendor.cbd.reset_done`, `vendor.cbd.rfs_check_done`, `vendor.cbd.first_xmit_done`, `vendor.cbd.dt_revision`, `vendor.cbd.deviceOffRes` | cbd strings |
| dual SIM | this phone is DS: 4.9 `Dual SIM detect = 2`, `sim_count: 2`, AP status 0x4700 (LOG49:1164,1225-1226). `ro.vendor.multisim.simslotcount` comes from `secril_config_svc` reading `/mnt/vendor/efs/factory.prop`; the curated EFS_RO set lacks it, which is why LOG612:2904 shows `simslotcount=1`. The whole-EFS RAM copy fixes this | V `bin/secril_config_svc` strings |

### 4.4 SELinux

- Trials run `androidboot.selinux=permissive` (LOG612), so labels are informational there and
  the EFS RAM copy is the only write barrier.
- For the daily (enforcing) build the vendor policy already labels the nodes:
  `/dev/umts_{ipc[0-1],dm0,cass,rfs0,boot0,router}` → `vendor_radio_device`, RADIO by-name →
  `radio_block_device`, EFS/CPEFS → `efs_block_device`/`cpefs_block_device`, genfscon
  `/devices/platform/10000.mif_pdata/sim/ds_detect` → `sysfs_sim_writable`
  (`roadmap/vendor-abi/raw/sepolicy-*.txt`). Nodes without a specific label
  (`umts_ramdump0`, `umts_csd`, `multipdp*`, `rmnet*` sysfs) get generic labels exactly as on 4.9.
  So the names and the `10000.mif_pdata` path are the whole SELinux contract; no policy change is needed.

---

## 5. Parity table (4.9 → 6.12 stage)

| 4.9 behaviour | Evidence | 6.12 stage |
|---|---|---|
| CP secure boot, ONLINE in ~2.3 s after cbd start | LOG49:704-1503 | M1 |
| rild opens ipc0/ipc1/rfs0, INIT_END | LOG49:1567-1580 | M1b/M2 |
| SIM, registration, calls, SMS | (functional) | M2, M3 |
| rmnet0/1 opened by rild ~16 s after ONLINE; data | LOG49:3313-3321 | M4 |
| CP DVFS requests honoured (CL0/CL1/MIF/INT floors) | `link_device_shmem.c:2804-2907` | M4 |
| CP wakelock, PDA_ACTIVE, mailbox wake, CP_STAT gate | §1.8 | M5 |
| silent reset under debug LOW, crash dumps only MID/HIGH | §1.7 | M6 |
| NV writes through RFS under enforcing policy | §3 | M7 |
| call audio via ABOX VSS | `abox.c:5826-5830,6071-6080` | M3b (audio track) |
| CP RAM logging | `shm_ipc.c:503-512` | not ported unless P49-1 shows it on |
| KLAT | dormant | not ported |

---

## 6. Dependencies on other tracks

- **Audio**: VSS mapping + `MODEM_EVENT_ONLINE` → `ABOX_START_VSS` for call audio (M3b).
  `audio-a2b.md:45-65` already models the VSS windows with zeros; the real mapping needs the modem's
  `shm_get_vss_base/size` and `shm_get_vparam_base/size` exports.
- **Sleep/suspend**: wake mask for SPIs 69-75/440-442 already enabled (`suspend-design.md:156,185`);
  CP_STAT gate, TMU CP-net flag, `samsung,sleep-with-cp-off` removal (M5).
- **ROM-RAM vehicle**: RADIO-RAM, EFS-RO/RAM-RW, CPEFS-RO, change report, rc overlays to cap the
  cpboot/rild restart loop (M1a runs cbd without rild).
- **UFS write guard** (`Documentation/crownlte/ufs-write-plan.md`): M7 needs an EFS write allowlist
  in the SCSI guard, or a storage-booted daily kernel.
- **G-POWEROFF / reboot**: modem shutdown before the power-off handoff.
- **TEE**: none.

---

## 7. Staged trials

Common to all stages: ROM-RAM vehicle in RECOVERY (`run-trial.sh`, pstore return, 4.9 BOOT
untouched), trial DTB only, permissive SELinux, Sol review rounds on every build, the
"never print EFS/IMEI" rule, the PASS-forbidden strings of section 3.1. Each stage's FAIL
returns to 4.9 by the normal deadline; nothing in M0-M6 persists on the phone.

### Read-only probes on the running 4.9 phone (P49, before M1; needs the phone idle)

| Probe | Command (read-only) | Settles |
|---|---|---|
| P49-1 | `dmesg | grep -iE 'shm_ipc|memory map|table_id|paddr=|cplog'`; `cat /proc/cmdline | tr ' ' '\n' | grep -E 'cp_reserved_mem|revision|debug_level'` | `use_cp_memory_map` variant (SMC argument), CP RAM logging, board rev source |
| P49-2 | `ls -lZ --full-time /mnt/vendor/efs/ /mnt/vendor/efs/.nv* /mnt/vendor/efs/nv*` (metadata only) and `ls -l /proc/$(pidof rild)/fd` (paths only), once after boot and once after a day of use | NV labels (W1/W2 allowed or denied on 4.9), how often NV is written, the RFS root |
| P49-3 | IMEI hash script (SHA-256 of the telephony-service IMEI, printed as hash only) | M2 PASS reference |
| P49-4 | `ls /dev/umts* /dev/smd4 /dev/multipdp*; ls /sys/class/net | grep rmnet` | the exact node set (region gating) |

### M0: read-only discovery

- Build: driver with `samsung,crownlte-cp-readonly` and G-CP closed; vehicle with RADIO-RAM and EFS-RO.
- Kernel logs once: PMU `CP_STAT` 0x38, 0x280, 0x284, `RESET_SEQUENCER_STATUS` 0x504, 0x1320-0x1338
  (all non-secure; 4.9 reads/writes them raw); `CP_CTRL_NS/S` via `SMC 0x82000700` READ_CTRL
  (as 4.9 does, LOG49:950,952); GICD 0x10101238; mailbox ISSR0-63 and INTMSR0/1 with the clock held
  on (the mailbox is reached at probe on 4.9, MCU `mcu_ipc.c:478`); the CP MEM table verdict
  at +0x2A0 (4.9 reads it on every boot). **Not read in M0:** `AP2CP_CFG` 0x14820000 (4.9 first touches it
  after `cal_cp_init()`; its block may be powered down before), CP_CTRL by MMIO.
- cbd runs, reads TOC and NV (RO), and stops at `SECURITY_REQ` with `-EPERM`. The vehicle stops
  the restart loop after one round.
- PASS: all 11 misc nodes and rmnet0-7 present with ueventd modes; `ds_detect` param exists and
  holds 2 after init; cbd TOC lines identical to LOG49:924-932 (names, offsets, sizes);
  `NV validation done`; `RESET_SEQUENCER_STATUS = 0x0`, `CP_STAT = 0x1`; SMC READ_CTRL returns
  status 0; RADIO-RAM and EFS-RO hashes logged and stable across two runs; no SError; P49-1..4 done.
- Can go wrong: an unclocked read (mailbox) hangs → watchdog back to 4.9; READ_CTRL refused by
  EL3 (then M1 cannot use PMUCAL as is); TOC differs (wrong RADIO copy).
- Gates: none new (reads only). The whole-EFS RAM copy inside the vehicle needs D4.

### M1: CP power-on and boot handshake (G-CP)

- M1a: cbd only, rild disabled by an rc overlay, EFS-RO, RADIO-RAM, G-CP armed.
- M1b: same plus rild (opens ipc0/ipc1/rfs0 → `INIT_END`), still EFS-RO.
- PASS (each line matched against LOG49): first `SECURITY_REQ mode 2` → `CP first Init!`,
  `RESET_SEQUENCER_STATUS = 0x5`, return `CP_NOT_WORKING` (0xb) accepted; 4 XMIT stages complete;
  `SECURITY_REQ mode 0` → `CP_NO_ERROR` in < 1 s; `AP2CP_CFG 0x0 → 0x1`; `BOOT_ON cp_status=1`;
  `0x900D/0xA00D`, `0x9F00/0xAF00`; `INIT_START`, `PIF_INIT_DONE`, `CP_START`, state ONLINE within
  15 s of BOOT_OFF; `Boot up process done!!!`; then 10 minutes with no CP_FAIL/CP_WDT, no
  `CRASH_*`, no SError/abort, mailbox IRQ rate sane; M1b adds `INIT_END` and rild staying up;
  clean `ss310ap_shutdown` (`---` logged) before the vehicle's return; EFS-RO untouched; no
  forbidden NV strings.
- Can go wrong: SMC error code (wrong base/mode variant → P49-1; TZASC overlap with a 6.12
  mapping); AP touches protected memory → SError; CP crash during boot (CP_FAIL) → silent-reset
  loop (vehicle caps restarts); mailbox interrupts storm; perf requests before the clock table
  (MIF/INT floor requests on 6.12 devfreq); the CP holding MIF prevents the vehicle's sleep tests
  (expected, irrelevant in M1).
- Gate: **G-CP** (D1). Nothing persistent; a hang ends in the watchdog reboot to 4.9.

### M2: IPC up, RIL registration (EFS-RAM-RW)

- SIM1 inserted; airplane mode off; no calls dialled.
- PASS: SIM state READY/LOADED for SIM1 (and slot 2 reported correctly, DS); `IN_SERVICE` voice
  and data registration on the home network; signal strength reported; IMEI hash = P49-3 hash;
  change report: only files on the expected list (from P49-2), `nv_data.bin` either unchanged or
  changed by in-place write only, no backup rebuild; no forbidden strings; 30 minutes stable.
- Can go wrong: RIL NV checksum logic decides to restore (RAM only: fail the stage, analyse);
  SIM not detected (ds_detect/factory.prop); ipc ring overruns; RIL hangs on a missing optional
  sysfs/proc path (fix by adding the 4.9 node).
- Gate: D3 (EFS-RAM-RW), D4.

### M3: SMS and calls

- M3a: SMS MO/MT, MO/MT call setup, ringing, answer, hang-up (no audio expected yet), USSD balance
  query if the owner wants it. **Never dial emergency numbers** in any test.
- M3b (after the audio track maps VSS): two-way call audio, earpiece and speaker, in-call
  volume; `ABOX_START_VSS` on ONLINE and VSS stop on CP reset.
- PASS: delivery reports, correct caller ID, call states in logcat, no CP crash, call audio both
  ways (M3b); change report as M2.
- Gate: owner attended (uses the SIM and the network), D9.

### M4: mobile data

- PASS: rmnet up with IPv4 and IPv6 (and CLAT on an IPv6-only network via Lineage clatd), DNS,
  browsing, download throughput within 10 % of 4.9 at the same place and time, data on/off and
  airplane toggles × 10, Wi-Fi ↔ mobile handover, CP perf requests visible as freq floors, no
  RX drops (`ERR! rmnetX is not opened` aside, which 4.9 also logs, LOG49:5986).
- Can go wrong: ZMB cache attributes (corrupted packets, R6); GRO/NAPI regressions; QoS queue
  mapping; MTU.

### M5: sleep and wake with the CP

- Builds on the sleep track (S1+ code in int16): remove `samsung,sleep-with-cp-off`, restore the
  4.9 CP_STAT gate, mailbox SPI 69 + CP SPIs as wake sources (`enable_irq_wake`), PDA_ACTIVE and
  kernel-time mailbox writes at suspend/resume, CP wakelock as a wakeup source, TMU CP-net flag.
- PASS: 50 s2idle and 50 deep SLEEP cycles with the CP online; MT SMS and MT call wake the phone
  from deep sleep and ring within 5 s; data keeps working after resume; MIF-down counter now
  increases in sleep (no "MIF blocked" by CP), standby current ≤ 4.9 in the same conditions;
  no wakelock held by `shmem` when idle.
- Can go wrong: wake storm from the mailbox; missed MT calls (wake mask); sleep refused forever
  (CP_STAT reads 0 while online → R4 in `suspend-design.md`); resume ordering with PCIe Wi-Fi.

### M6: crash and silent reset

- Tests: `echo 1 > /sys/devices/platform/10000.mif_pdata/do_cp_crash`; `IOCTL_MODEM_FORCE_CRASH_EXIT`
  from a test tool; `kill rild` (→ cbd restart); reboot and the G-POWEROFF power-off with the CP
  online; airplane on/off.
- PASS: CP back ONLINE and registered within 60 s each time, re-init SMC (mode 2) path works,
  no kernel panic, no `CP_UPLOAD` panic (logs only), no upload mode, `modem_shutdown` completes
  before every reboot/power-off, change report still clean.
- Can go wrong: re-init SMC refuses a second boot (`CP_ALREADY_WORKING`), reset sequence wait
  times out (0x284 never 0x80), CP_WDT IRQ storm after reset.

### M7: EFS writes enabled (owner gate G-EFS-RW)

- Preconditions: M2-M6 PASS; P49-2 answered (what 4.9 writes and whether its SELinux labels allow
  it); fresh EFS + CPEFS backup taken on 4.9 and compared (hash) with the 2026-11-03 backup;
  RADIO hash recorded; the change reports of M2-M6 match the expected set; the policy of D6 is
  implemented and Sol-approved.
- Vehicle: either a storage-booted daily candidate with enforcing SELinux, or ROM-RAM with an EFS
  write allowlist in the UFS guard (EFS LBA range only).
- Run attended. Before and after: per-file SHA-256 of every EFS file (hash list stays on the phone
  or is compared on the phone; only "same/different" per path is exported), IMEI hash check, NV
  checksum state from RIL logs.
- PASS: only allowlisted files changed; IMEI hash unchanged; no restore/rebuild strings; reboot
  into 4.9 afterwards still registers with the same IMEI hash.
- Rollback: restore EFS from the fresh backup with 4.9/TWRP (dd of the EFS partition), owner present.

---

## 8. Owner decisions

| ID | Decision | Recommendation |
|---|---|---|
| D1 | **G-CP**: allow CP power-on, the secure-boot SMC and a running CP in trial builds (M1+) | Yes, after M0 PASS and Sol approval. RAM-only, self-recovering |
| D2 | Where the CP firmware comes from in trials | Guarded read of the phone's own RADIO into RAM inside the vehicle (no copy leaves the phone; hash logged). No firmware from the internet |
| D3 | EFS mode: M0-M1 EFS-RO, M2-M6 EFS-RAM-RW (writes in RAM, discarded, hash-only change report) | Yes |
| D4 | The vehicle holds a whole-EFS RAM copy including `nv_data.bin` and IMEI-bearing files (as TEE T2 already does) | Yes; reuse `rr_t2_efs()`; never exported |
| D5 | `IOCTL_MODEM_CP_UPLOAD` does not panic on 6.12 (log + return); `debug_level` stays LOW | Yes |
| D6 | M7 write policy: (a) whatever 4.9 does under its enforcing policy; (b) allowlist: in-place writes of `nv_data.bin` only, no create/unlink/rename/backup files, logged; (c) EFS read-only forever (NV changes lost at reboot) | (b) first, then (a) once P49-2 and the M2-M6 change reports show 4.9 does the same |
| D7 | Read-only probes P49-1..4 on the running 4.9 phone (metadata, dmesg, hashes only) | Yes, when the phone is idle on the cable |
| D8 | Fresh EFS + CPEFS backup (and RADIO hash) right before M7 | Yes, mandatory |
| D9 | Split M3 into signalling/SMS (M3a) and call audio (M3b, after the audio track maps VSS) | Yes |
| D10 | Not porting KLAT and CP RAM logging | Yes (dormant on Lineage; revisit if P49-1 shows RAM logging on) |
| D11 | Test SIM: which SIM(s) and whether test calls/SMS/data may use the owner's line | Owner's choice; use one SIM in slot 1 for M2-M4, slot 2 in M2 extension |

---

## 9. Risks (ranked)

| # | Risk | Mechanism | Mitigation |
|---|---|---|---|
| R1 | **IMEI/calibration loss** (irreversible without a backup) | rild NV restore/rebuild (W2), cbd default NV (W4, allowed in permissive trials), CP pushing a bad NV (W1) | EFS never real before M7 (§3.1), forbidden-string PASS rules, IMEI hash check, D6 (b), D8 backup |
| R2 | **Secure-world faults** | CP_CTRL MMIO abort (seen on 6.12), AP access to TZASC-protected CP memory after the SMC, wrong SMC mode/base variant | SMC-only CP_CTRL, `no-map` + map only IPC/ZMB/VSS, P49-1 before M1, M0 reads only what 4.9 reads before CP init |
| R3 | **Panic/reboot paths** | `CP_UPLOAD` panic, CP crash loops with cbd/rild restarts, power-off/reboot while NV transfer runs | D5, restart cap in the vehicle, `modem_shutdown` before G-POWEROFF |
| R4 | **Sleep regressions** | mailbox wake storms, CP wakelock never released, CP_STAT gate refusing sleep, missed MT calls | M5 with counters; keep `sleep-with-cp-off` until M5 PASS |
| R5 | **ABI drift** | node names, `10000.mif_pdata`, `modem_ctrl_ss310ap` param path, ioctl numbers/struct sizes, `modem_state` order, dual-SIM `factory.prop`, clock table counts (CP expects ECT-derived tables; 6.12 MIF has 8 levels vs 11) | contract table §4.3 as a host test; LOG49 sequence as the reference |
| R6 | Data corruption from mapping attributes | 4.9 uses the cacheable linear map for ZMB with no cache maintenance, vmap-WC for IPC; `no-map` on 6.12 changes this | replicate attributes (memremap WB for ZMB, WC for IPC/boot); M4 checksum transfers; **OPEN** whether the CP is IO-coherent |
| R7 | Privacy leak into logs | payload dumps `LNK-RX/TX` | removed in the port; RFS logging = command codes only |
| R8 | Factory-reset intent | RIL broadcasts `SEC_FACTORY_RESET` on some NV/IMEI failures | confirm no Lineage receiver (static); MISC never exposed in trials |

---

## 10. Effort estimate

| Work | Size |
|---|---|
| Driver forward-port (≈10k lines kept), DT, gates, no-panic, shutdown hook | 6-8 agent-days + 3-5 Sol rounds |
| Host tests: ioctl/struct ABI, `modem_state` order, a mailbox/SBD fake-CP harness replaying the LOG49 sequence, mutants | 3 agent-days |
| Vehicle: RADIO-RAM, EFS-RO/RAM-RW, CPEFS-RO, change report, rc overlays (M1a, restart cap), IMEI-hash script | 3-4 agent-days + Sol |
| Phone sessions: P49 1, M0 1, M1 2-3, M2 1-2, M3 2 (+1 for M3b), M4 1-2, M5 2-4, M6 1-2, M7 1 attended | 12-19 sessions |
| Cross-track: audio VSS mapping (M3b), sleep gate changes (M5), UFS EFS allowlist (M7) | counted in those tracks |

Calendar: about 2 weeks to an M1-ready, Sol-approved build; 4-6 weeks to M6; M7 when the owner opens G-EFS-RW.

---

## 11. Open questions (settled by probes or trials, not by more reading)

1. The `use_cp_memory_map` variant and `cp_reserved_mem` value on this phone (P49-1).
2. NV file labels and write frequency on 4.9; the RFS root (P49-2).
3. Whether EL3 accepts the secure-boot SMC from 6.12 with no TEE daemon running (M1).
4. Mailbox register readability with the 6.12 clock setup (M0).
5. ZMB coherency (M4).
6. Whether the CP releases MIF in deep sleep on 6.12 (M5).
7. The RFS frame layout for command-code counting (libsec-ril-impl disassembly, static).
