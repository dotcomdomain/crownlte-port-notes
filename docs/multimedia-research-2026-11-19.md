# Note9 (crownlte) multimedia IPs on 6.12: research and design

Date: 2026-11-19, **revision 4** (after GPT-6.2-Sol R4; R4 in section 13 and amendments in 5.10, R3 in
section 12, R2 in section 11, R1 in section 10; Appendix U is a standalone UFS query-write inventory for all trials; MM0a implementation
brief: `C:\Users\Patrick\tools\mm0a-brief.md`).
Research and design only: no phone or adb access, no builds, no writes in any tree or worktree. Scratch
and evidence files are on gekko in `/mnt/ssd/mm-research/` (section 9).

Each claim is tagged **[obs]** (seen in source, a binary, an artifact or a log, with a reference) or
**[inf]** (inference, not verified).

Abbreviations:

- `K49` = `/root/crownlte-hid-kernel` (4.9 source and its `out/` build).
- `DT49` = `K49/arch/arm64/boot/dts/exynos/exynos9810-crownlte_eur_open_26.dts` (flattened 4.9 DT).
- `I` = `/mnt/ssd/int16` (branch `crownlte-integration-16`, HEAD e98ad47f0); `ICFG` = `/mnt/ssd/int16-out/.config`.
- `V` = `/mnt/ssd/host-builds/kernel-upgrade/rom-ram/testroot/vendor`; `S` = the same testroot's `/system`.
- `RR` = `/mnt/ssd/host-builds/kernel-upgrade/rom-ram` (ROM-in-RAM vehicle: `RUN-SHEET.md`, `build-N/`).
- `VABI` = `/mnt/ssd/host-builds/kernel-upgrade/roadmap/vendor-abi/VENDOR-ABI.md`.
- `CAP` = ROM-in-RAM serial capture `C:\Users\Patrick\tools\trial-romram-20261104\audio-a3-r4\serial-ready.bin`
  (2026-11-14, Lineage on 6.12); `CAP2` = `...\adb-dpu\serial-ready.bin`.
- `MM` = `C:\Users\Patrick\tools\d0-20261119\mm.txt` (what the 4.9 phone exposes).
- `DAILY` = `/mnt/ssd/int16-tools/dtb-fw/exynos9810-crownlte-int14.dtb`, sha256 `40b0a143…dcc23`, the
  daily DTB named in `I/Documentation/crownlte/integration-16.md:246`.

---

## 0. Summary in plain language

**What is missing.** The 6.12 kernel has no V4L2 at all (`# CONFIG_MEDIA_SUPPORT is not set`, ICFG)
[obs]. Four Samsung blocks matter to the vendor userspace:

- **MFC**: the video codec engine, `/dev/video6`-`11`.
- **G2D**: the 2D blitter, `/dev/g2d`, which the composer opens six times.
- **MSCL**: the memory-to-memory scaler, `/dev/video50`.
- **SMFC**: the JPEG engine, `/dev/video12`.

Repeater, TSMUX and ASTC also exist on 4.9, but nothing in this Lineage build uses them [obs].

**What happens today.** Nothing crashes:

- The composer logs `Failed to open /dev/g2d` six times and keeps running (CAP:7001-7040) [obs].
- The OMX service starts and registers all 13 Exynos codec libraries without touching the hardware
  (CAP:9130-9271) [obs].
- When an app asks for a video codec, the Exynos component cannot find `s5p-mfc-dec` and the framework
  should fall back to the software `c2.android.*` codecs [inf]. Video should still play, but every frame
  is decoded on the CPU [inf].
- The daily DTB already routes the display through the DPU SysMMUs (`iommus` on `decon_f`, three
  SysMMUs `okay` in DAILY) [obs, section 4.1]. Whether decoded YUV surfaces are scanned without bounce
  copies still has to be proven on hardware.

**What the userspace needs.** The vendor libraries use standard V4L2 ioctl numbers, and the OMX that
issues them is a **32-bit** process [obs]. On top of that they depend on Samsung-specific details:

- fixed node numbers (6-11, 12, 50);
- exact device names and sysfs paths, because SELinux labels
  `/sys/devices/platform/178d0000.mfc0/video4linux/video6/name`;
- Samsung private MFC controls, including a dynamic-DPB probe;
- per-frame flags returned in `v4l2_buffer.reserved2`, which the ARM32 OMX reads;
- for the scaler, Samsung's fence scheme in `v4l2_buffer.reserved` (`V4L2_BUF_FLAG_USE_SYNC` 0x8000),
  whose returned fd libacryl consumes.

Mainline 6.12 supports neither of the last two [obs].

**Mainline drivers.** They cannot replace the stock drivers without changes:

- `s5p-mfc`'s v12 variant is the Tesla FSD integration (FSD firmware, one port), and the stock OMX needs
  Samsung codec semantics.
- `s5p-g2d` has a different API.
- The `exynos-gsc` and `s5p-jpeg` match tables lack the MSCL and SMFC compatibles.

**Recommendation.** Port Samsung's own 4.9 drivers on a defined power, clock and SysMMU lifecycle
(section 5.0), with these pieces:

1. A CAL-based genpd for pd-mfc and pd-g2d.
2. IOMMU-DMA in place of ION and iovmm.
3. **Shared ownership of the MSCL/SMFC SysMMU** in `exynos-iommu`.
4. `dev_pm_qos` floors on the MIF/INT devfreq devices.
5. Opt-in V4L2 core patches for `reserved2` and USE_SYNC, covering native and compat paths.

Order:

1. PMU-only survey (MM0a).
2. Single-island transition test (MM0b, ON branch only): inert code may be built, **not runnable until
   owner gate G-MMPD**. Every later pack that enables an island consumer needs **G-MMPD-FIRST**.
3. Early **G2D feasibility gate**.
4. V4L2 core.
5. MFC decode.
6. G2D (only if the gate passes).
7. MSCL.
8. MFC encode, including surface input.
9. JPEG with the camera.

**Secure world.** Non-secure MFC needs no secure-world call except the power-domain DTZPC
save/restore, which CAL already issues for DPU and G3D [obs].

**G2D is different.** On the stock 4.9 build every G2D task runs through EL3 (`SMC_PROTECTION_SET`
for G2D_ALWAYS_S plus `SMC_DRM_G2D_CMD_DATA`, even with no secure layer) [obs]. Whether the normal
world can drive G2D directly at all is **unverified** and is gated before the composer may use it.

**Storage.** Every trial makes no persistent writes beyond the standard RECOVERY flash/restore and
the bootloader's own per-boot activity. Everything else is RAM-only: tmpfs `/data`, the SCSI UFS write
guard, read-only system/vendor, PERSISTENT read `O_RDONLY` into RAM (section 5.3).

The guarantee covers **host-issued** writes; the UFS device's own background activity is outside it.
The SCSI guard does not cover native UFS query requests (Appendix U):

- On the packed Image/DTBs, no persistent query write happens automatically.
- bMaxNumOfRTT is persistent and **reachable through its sysfs store by any root write**.
- dSecondsPassed is a volatile write that is new in 6.12.

Both are closed by the kernel query guard (`crownlte-ufs-query-guard`, separate agent: volatile
allowlist only in diagnostic mode). Multimedia packs require that guard.

MFC firmware is staged under a unique name in the outer RAM root and loaded kernel-side with a hash
check, as a pack requirement (5.3.1).

**Effort.** Two branches (section 5.5):

| Branch | Through JPEG | With 20-30 % contingency |
|---|---|---|
| A: G2D gate passes | 15.5-26 weeks | about 4.3-7.8 months |
| B: G2D gate fails, composer stage skipped | 13.5-22 weeks | about 3.7-6.6 months |

---

## 1. Inventory: hardware and 4.9 nodes

### 1.1 Blocks, addresses, domains (DT49)

| Block | DT49 node (line) | IRQ | Clock (CMU id) | Power domain | SysMMU | 4.9 driver |
|---|---|---|---|---|---|---|
| MFC v12.0 (`ip_ver = <17>` = `IP_VER_MFC_9L_0`) | `mfc0@178D0000` (8462), `compatible "samsung,mfc-v6"` | SPI 356 | `aclk_mfc` 10 | pd-mfc (phandle 24) | 0x17880000 "MFC port0" (8422) and 0x178A0000 "MFC port1, WFD" (8438), both in one master's `iommus` | `drivers/media/platform/exynos/mfc` |
| G2D (hw5x) | `g2d@17620000` (8334), `samsung,exynos9810-g2d`, `dma-coherent` | SPI 265 | `gate` 601 | pd-g2d (phandle 20) | 0x17660000 "G2D port0" (8290), 0x17680000 "G2D port1" (8306); 4.9 `iommu-domain_g2d` with `dma-window = <0x10000000 0x70000000>` | `drivers/gpu/exynos/g2d` |
| MSCL scaler | `scaler@17710000` (8401), `samsung,exynos5-scaler` | SPI 267 | `gate` 603 | pd-g2d | **0x17780000 "MSCL, SMFC" (8349), shared** | `.../exynos/scaler` |
| SMFC JPEG | `smfc@17700000` (8373), `samsung,exynos8890-jpeg` | SPI 266 | `gate` 602 | pd-g2d | **0x17780000, shared** | `.../exynos/smfc` |
| ASTC encoder | `astc@17720000` (8387) | SPI 268 | `gate` 600 | pd-g2d | **0x17780000, shared** | `.../exynos/astc` |
| TSMUX | `tsmux@178E0000` (8601) | SPI 357 | none listed | pd-mfc | 0x178A0000 (shared with MFC) | `.../exynos/tsmux` |
| Repeater | `repeater@15100000` (8634), no registers | none | none | pd-g2d | none | `.../exynos/repeater` |

[obs, DT49 lines as given]

**Shared SysMMU and domain.** 4.9 groups MSCL, SMFC and ASTC into one `iommu-domain_mscl_smfc`
(`domain-clients = <270 271 272>`, DT49 near 8365) [obs].

The shared SysMMU has port-specific TLB settings: `sysmmu,tlb_property = <416 0 66464 196608 66464 196608
66464 196608 66464 196608 66336 196610>` (DT49 sysmmu@17780000) [obs]. The G2D SysMMUs use `<426 0>`
and MFC `<352 0>` / `<352 0 800 65537>` [obs].

**Power domains** (DT49:3745-3752, 3808-3816) [obs]:

- pd-g2d: `cal_id = 0xb1380007`, `need_smc = 0x17610204`.
- pd-mfc: `cal_id = 0xb138000d`, `need_smc = 0x17810204`.

**PMU status registers** (`I/drivers/soc/samsung/cal-if/exynos9810/flexpmu_cal_local_exynos9810.h`) [obs]:

| Domain | WAIT on | READ of | Address | Mask |
|---|---|---|---|---|
| G2D | line 409 | line 472 | `G2D_STATUS` 0x1406403c | 0xf |
| MFC | line 749 | line 808 | `MFC_STATUS` 0x1406406c | 0xf |

CONFIGURATION registers are 0x14064038 and 0x14064068 (DT49 pd `reg`) [obs].

**PMIC.** Only G3D (`id & 0xffff == 8`) takes the ACPM PMIC branch in `cal_pd_control()`
(`I/drivers/soc/samsung/cal-if/cal-if.c:265-275`). pd-g2d and pd-mfc involve **no PMIC write** [obs].

**SysMMUs** are all `samsung,exynos-sysmmu` with `sysmmu,secure-irq` and `sysmmu,secure_base`. A
non-secure driver never touches the secure SFRs [obs DT49 8290-8452].

**MFC DVFS table** (DT49:8480-8599) [obs]:

- 9 steps with `freq_int` 178-534 MHz and `freq_mif` 421-1794 MHz.
- `freq_cpu = freq_kfc = 0` on every step, so no CPU floor is needed.
- `mo_*` values feed the BTS scenarios.
- `freq_mfc` is never read by the driver.

### 1.2 ION heaps (DT49:62-157, `K49/drivers/staging/android/ion/exynos/exynos_ion.c:59-121`)

| ION id | 4.9 name | Backing | dma-heap name libion_exynos opens on 6.12 |
|---|---|---|---|
| 0 | system | pages | `system` / `system-uncached` |
| 1 | crypto | HPA, secure | `crypto` |
| 2 | vfw (MFC DRM firmware) | HPA, secure | `reserved` (none) |
| 3 | vstream | 108 MiB reusable region at 0x40000000-0xE0000000 (`ion,secure`) | `system-secure-vstream` |
| 5 / 6 | vframe / vscaler | HPA, secure | `vframe` / `vscaler` |
| 7 | vnfw (MFC normal firmware, kernel only) | HPA | `reserved` |
| 10 / 11 / 12 | camera / secure_camera / camera_contig | regions | `camera` / `secure_camera` / `reserved` |

[obs; right-hand column decoded from `V/lib64/libion_exynos.so` .data.rel.ro 0x5048, matches VABI:161]

Suffix rule [obs, `alloc_dma_heap` 0x2644-0x2674]:

- `flags & 0x10010` → name + `-secure`;
- otherwise `!(flags & ION_FLAG_CACHED)` → name + `-uncached`.

A missing device node fails the allocation (`"%s No device for %s"`), with **no fallback to system**
[obs, 0x2688-0x26d0].

### 1.3 Sizes of the 4.9 drivers (only files that are compiled, from `K49/out/*.o`)

| Driver | Compiled C lines | Local headers | 4.9-only APIs used (counts in .c/.h) |
|---|---|---|---|
| MFC (`mfc/`, 24 objects) | 21,479 | 7,609 | vb2-ion 8, iovmm 16, ION 58, pm_qos 12, BTS 11, SMC 5, old timers 3, `timeval` 14, `VFL_TYPE_GRABBER` 1, vb2 76 |
| G2D (`drivers/gpu/exynos/g2d`) | 4,311 | 1,053 | iovmm 10, ION 7, pm_qos 3, BTS 1, SMC 3, old timers 8, `struct fence` 24 |
| MSCL (`scaler/`) | 5,138 | 946 | vb2-ion 6, iovmm 9, ION 15, pm_qos 8, SMC 1, m2m1shot 56, vb2 37 |
| SMFC (`smfc/`) | 3,053 | 454 | vb2-ion 10, iovmm 4, pm_qos 7, vb2 34 |
| TSMUX / repeater / ASTC | 3,383 / 1,082 / 3,511 | 430 / 200 / 766 | (not proposed) |

Supporting 4.9 code that is replaced, not ported [obs]:

- `videobuf2-ion.c` (746 lines) and `exynos-iovmm.c` (760);
- the Exynos ION heaps;
- `m2m1shot`;
- the Samsung vb2 fence and `reserved2` patches (section 2.6).

**Firmware.** Only MFC needs firmware [obs]:

- `V/firmware/mfc_fw.bin`: 682,192 bytes, sha256 `378f85ce...68d4`, ARM32 code.
- Loaded with `request_firmware("mfc_fw.bin")` on the **first open** (`K49/.../mfc/s5p_mfc_common.h:53`,
  `s5p_mfc_buf.c:702`, `s5p_mfc.c:325-335`).
- At most 1 MiB (`s5p_mfc.c:1410`).
- The 6.12 trial and daily DTBs pass `firmware_class.path=/vendor/firmware`
  (`I/arch/arm64/boot/dts/exynos/exynos9810-crownlte-int16-fw-path.dtsi`).

---

## 2. Exact uAPI per vendor library (Q1)

The ABI below is anchored on the **shipped ARM32 call sites** where the consumer is 32-bit (OMX,
camera). The 64-bit copies were used only to find candidates.

### 2.1 Who uses what

| Consumer (process) | Library chain | Kernel interface |
|---|---|---|
| `vendor.media.omx` (`android.hardware.media.omx@1.0-service`, **ELF32**, user `mediacodec`, groups `camera drmrpc mediadrm audio`) | `/vendor/lib/omx/libOMX.Exynos.*.so` (13) → `libexynosv4l2.so`, `libion_exynos.so`, `libcsc.so` → `libexynosscaler.so` → `libacryl.so` | MFC `/dev/video6..11` by name; dma-heap `system`; MSCL `/dev/video50` for HW colour conversion |
| composer `android.hardware.composer.hwc3-service.slsi` (ELF64) | `libexynosdisplay.so` → `libacryl.so` | `/dev/g2d` (probes `/dev/fimg2d`), 6 G2D m2mMPPs (CAP:6999-7040) |
| camera provider (ELF32) | `libexynoscamera3.so`, `libhwjpeg.so` (→ `libgiantmscl.so`, `libacryl`), `libcsc` | JPEG `/dev/video12` (tries `/dev/video13`), MSCL `/dev/video50`, G2D via 32-bit libacryl, `/dev/scaler_ext` (GiantMscl) |
| gralloc `gralloc.universal9810.so` | `libion_exynos.so` | dma-heaps only |

[obs: `file`, NEEDED lists, strings; CAP:9225-9237]

### 2.2 Device nodes, ueventd, SELinux

ueventd (`V/etc/ueventd.rc`) [obs]:

| Lines | Node | Mode | Owner |
|---|---|---|---|
| 66-71 | video6..11 | 0660 | mediacodec mediadrm |
| 52-53 | video50, m2m1shot_scaler0 | 0660 | mediacodec drmrpc |
| 134 | video12 | 0660 | cameraserver media |
| 133 | m2m1shot_jpeg | 0660 | media media |
| 56 | /dev/g2d | 0660 | system graphics |
| 57 | /dev/fimg2d | 0666 | system graphics |
| 62-63 | /dev/tsmux, /dev/repeater | 0660 | oem_5386 graphics |

On the 4.9 phone `/dev/video6` is char 81:0, video7 81:1, video12 81:6 and video50 81:7 (MM) [obs].

SELinux [obs]:

- `S/etc/selinux/plat_file_contexts:183` `/dev/video[0-9]* video_device`.
- `V/etc/selinux/vendor_file_contexts:362` `/dev/g2d graphics_device`; `:397` `/dev/m2m1shot_scaler0 m2m1shot_device`.
- `vendor_sepolicy.cil:34-36` genfscon `/devices/platform/178d0000.mfc0/video4linux/video{6,7,8}/name` → `sysfs_v4l`.
- `:5022` `allow mediacodec sysfs_v4l`; `:2588` `allow mediacodec video_device`;
  `:2585` `allow mediacodec dmabuf_system_heap_device`; `:3538` `allow hal_graphics_composer_default video_device`.
- mediacodec has no rule for the generic `dmabuf_heap_device`.

Consequences:

- The MFC platform device must be `178d0000.mfc0` at the root of `/sys/devices/platform`, i.e. a
  root-level DT node, as `decon_f` needed [obs+inf].
- Node numbers must be exactly **6/7 (8)**, **12** and **50**.

**Number assignment on 6.12.** `__video_register_device()` silently takes the first free number when
the requested one is in use (`I/drivers/media/v4l2-core/v4l2-dev.c:995-997`) [obs]. Each driver must
therefore **check `vdev->num` after registration** and unregister (fail the probe) if it differs. No
other V4L2 device may register first (camera nodes are 100+; keep `MEDIA_SUPPORT` drivers minimal).

**Minors.** 4.9 had minor = index order (81:0 for video6) [obs MM]; nothing in userspace depends on the
minor [inf: ueventd and SELinux use names only].

### 2.3 How nodes are found

`libexynosv4l2` `exynos_v4l2_open_devname(name)` [obs, `v4l2.dis` 0x3174-0x32bc, 64-bit; same logic
in 32-bit]:

- Scans `video0..video255`.
- Reads `/sys/class/video4linux/video%d/name`.
- Prefix match: `strncmp(name, wanted, strlen(wanted))`.

The OMX asks for `s5p-mfc-dec`, `s5p-mfc-enc`, `-dec-secure`, `-enc-secure`, `-enc-otf`,
`-enc-otf-secure` [obs]. 4.9 registers `"%s%d"` with id 0 (`s5p-mfc-dec0`) on `EXYNOS_VIDEONODE_MFC_*
+ 60*id` (`K49/.../mfc/s5p_mfc.c:939-955`, `K49/include/video/videonode.h:16-21`) [obs]. libacryl and
libhwjpeg open `/dev/video50` and `/dev/video12` by path [obs].

### 2.4 Ioctls

**ARM32 libexynosv4l2** (`V/lib/libexynosv4l2.so`, Thumb, `/mnt/ssd/mm-research/v4l2-32.dis`):

- `exynos_v4l2_dqbuf` issues **DQBUF 0xc0445611** at 0x333c-0x3344 [obs]. That is the 68-byte ARM32
  `v4l2_buffer` with `struct timeval` (time32).
- On a 6.12 arm64 kernel this arrives as `VIDIOC_DQBUF32_TIME32` through
  `v4l2-compat-ioctl32.c` [inf from the size; check `video_translate_cmd` while implementing].
- The 64-bit build of the same library uses the standard native numbers. QUERYCAP 0x80685600,
  REQBUFS, QUERYBUF, QBUF/DQBUF (88 B), G/S/TRY_FMT, STREAMON/OFF, G/S_CTRL, G/S_EXT_CTRLS, G/S_PARM,
  S_INPUT, CROPCAP, G/S_CROP and the subdev ioctls are all standard numbers, **no private ioctl**
  [obs, `cids.py`].

**libacryl** (MSCL path) [obs]:

- Standard set, plus native `0xc07856c1` ('V' private+1, 120 B) with no handler in K49, so it already
  fails on 4.9.
- ARM32 QBUF is `0xc044560f` (`acryl32.dis` 0xa8f8-0xa90a).

**G2D** (misc, `K49/drivers/gpu/exynos/g2d/g2d_uapi.h:272-274`) [obs]:

| Ioctl | Native (64-bit composer) | ARM32 | Size |
|---|---|---|---|
| `G2D_IOC_PROCESS` | **0xc1304d04** | — | 304 B (computed with the 4.9 header on aarch64) |
| `COMPAT_G2D_IOC_PROCESS` | — | **0xc0cc4d04** (`acryl32.dis` 0xb6d0-0xb6dc) | 204 B; 4.9 handles it in `g2d_compat_ioctl` (`g2d_drv.c:496-509` struct, `:547-575` handler) |
| `G2D_IOC_PRIORITY` | 0x80044d05 | — | 4 B |
| `G2D_IOC_PERFORMANCE` | 0x83684d06 | — | 872 B |

Other 'M' 3/4/5/7 variants in libacryl belong to other back-ends. The 4.9 driver answers only 4/5/6,
so the "command version" query (`'M' 7`) fails on 4.9 too and libacryl uses "API Version 0"
(CAP:7002-7003) [obs+inf]. **A port must keep rejecting 'M' 7 and must implement the compat PROCESS.**

### 2.5 Private controls and formats

**43 control immediates** appear in every OMX component (64-bit scan, identical across all 13)
[obs, `omx-cids-union.txt`]. Groups:

- Standard: `MIN_BUFFERS_FOR_CAPTURE`, GOP, bitrate, slice interface, MPEG-4 deblock, header mode, SEI
  frame packing, ASO.
- `V4L2_CID_CACHEABLE` 0x98200a.
- MFC51 0x991100-03.
- 26 IDs from `V4L2_CID_MPEG_MFC_BASE` 0x992000 that the 4.9 driver defines
  (`K49/.../mfc/exynos_mfc_media.h`), including `SET_DYNAMIC_DPB_MODE` (+95, `exynos_mfc_media.h:233-234`).

**Corrected** (revision 1) mapping of the IDs **not** in the 4.9 header, using the LineageOS 9820 4.14
header (`/mnt/ssd/mm-research/ref9820/exynos_mfc_media.h`, resolved with `cids9820.py`) [obs]:

| ID | 9820 name | In 4.9? |
|---|---|---|
| 0x992024 (+36) | `V4L2_CID_MPEG_VIDEO_PRIORITY` | no |
| 0x992029 (+41) | `V4L2_CID_MPEG_VIDEO_DROP_CONTROL` | no |
| 0x99206d (+109) | `V4L2_CID_MPEG_MFC_HDR_USER_SHARED_HANDLE` | no |
| 0x9920c7 (+199) | `V4L2_CID_MPEG_VIDEO_HIERARCHICAL_BITRATE_CTRL` | no |
| 0x99201e (+30), 0x99201f (+31) | unknown in both headers | no |
| 0x9920b8 (+184) | unknown in both headers | no |

**ARM32 call sites** (`/mnt/ssd/mm-research/omx32-AVC.Decoder.dis`, Thumb) [obs]:

- 0x26850-0x2685e: control call with **0x99205f** (`SET_DYNAMIC_DPB_MODE`), value 1.
  - **The return value is checked**: `cmp r1,#0; popne` returns -4 from the routine at 0x26862-0x2686c.
  - The routine then sets **0x992060** (`SET_USER_SHARED_HANDLE`, `exynos_mfc_media.h`
    `V4L2_CID_MPEG_MFC_BASE + 96`), built as base+1 (0x26874), which the immediate scan cannot see.
  - It returns 1 only if both succeed (0x26876-0x26886) [obs, revision 2].
- 0x28ff2-0x28ff6: `Codec_OSAL_ColorFormatToPixelFormat` builds **'BM12'** (0x32314d42 =
  `V4L2_PIX_FMT_NV12M_S10B`, Samsung-only).
- 0x29206-0x29222 (`Codec_OSAL_EnqueueBuf`): selects **0x99201e**, or **0x99201f** when a type field
  ≠ 10, then calls a PLT control stub. **The return value is not checked** (0x29226 continues to QBUF).
- 0x292fa-0x29314 (`Codec_OSAL_DequeueBuf`): the same pair, also unchecked (0x29318 branches past).
- 0x2931a-0x2931c: copies the dequeued buffer's `reserved2` (`[sp,#0x3c]`, offset 60 of the 68-byte
  ARM32 `v4l2_buffer`) into the OMX buffer descriptor.

So these two unknown IDs are tolerated at the checked sites. The full inventory is **incomplete**: the
encoder parameter tables, branch selectors and the error paths of the other control calls (notably
dynamic DPB) have not been audited [inf]. That audit is an MM1 deliverable (section 5.4).

**Formats** (corrected, revision 1):

| Fourcc | Where defined |
|---|---|
| `NV12MT_16X16` ('VM12') | 6.12 `include/uapi/linux/videodev2.h:687`, used by `s5p_mfc_dec.c:32` |
| `P010` | 6.12 `videodev2.h:650` |
| `NV12M_P010` ('PM12') | Samsung only, `K49/include/uapi/linux/videodev2_exynos_media.h:65` |
| `NV12N` ('NN12') | Samsung only, absent from 6.12 |
| `NV12M_S10B` ('BM12') | Samsung only, absent from 6.12 |

[obs]

### 2.6 Samsung changes to the V4L2 buffer ABI (both are required)

**`reserved2`** [obs]:

- MFC sets per-frame flags: content light, mastering display, colour description, video signal
  type / VP9 range, black bar (`K49/.../mfc/s5p_mfc_irq.c:269-303`, `s5p_mfc_nal_q.c:1093-1120`).
- 4.9 vb2 copies it (`K49/drivers/media/v4l2-core/videobuf2-v4l2.c:239,356`) and 4.9 compat32 copies
  it both ways (`K49/.../v4l2-compat-ioctl32.c:514,609`).
- The ARM32 OMX reads it (2.5).
- 6.12 vb2 zeroes it (`I/drivers/media/common/videobuf2/videobuf2-v4l2.c:504`), and 6.12 compat32
  does not copy it (`I/drivers/media/v4l2-core/v4l2-compat-ioctl32.c:500-510`).

**`V4L2_BUF_FLAG_USE_SYNC` 0x8000** [obs]:

- 4.9 uAPI: `K49/include/uapi/linux/videodev2.h:918`. 4.9 vb2 takes an acquire fence from
  `b->reserved` on QBUF and returns a release-fence fd in `b->reserved`
  (`videobuf2-v4l2.c:142-169,358-362`).
- ARM32 libacryl, `AcrylicCompositorMSCL9810` constructor (`acryl32.dis` 0x9d54-0x9d94): stores
  0x8000 as the default flags, issues QUERYCAP 0x80685600, and switches to 0x600000 if capability
  **bit 29** is set.
- `queueBuffer` (0xa8f8-0xa922): issues QBUF 0xc044560f, then reads `reserved` (`[sp,#0x50]` = offset 64
  of the 68-byte buffer) and **stores it into the caller's release-fence slot** (`str r0,[r1]` at
  0xa922).
- In 6.12, bit 29 is `V4L2_CAP_IO_MC` (`I/include/uapi/linux/videodev2.h:511`): **the MSCL driver must
  never report `V4L2_CAP_IO_MC`**, or libacryl takes the unmerged 0x600000 path.

**Rules for the 6.12 implementation** (MM1; revision 3: state machine, single owner, failed-ioctl fd
rules) [inf, design].

vb2 facts the design must respect [obs]:

- `vb2_buffer_done()` WARNs unless the buffer is `VB2_BUF_STATE_ACTIVE`
  (`I/drivers/media/common/videobuf2/videobuf2-core.c:1182-1216`).
- `vb2_start_streaming()` hands **every** queued buffer to the driver's `buf_queue` at once
  (`:1775-1790`).
- `video_usercopy()` copies the plane array back first and the `v4l2_buffer` header second, both after the
  handler (`I/drivers/media/v4l2-core/v4l2-ioctl.c:3464-3511`).

**Opt-in.**

- Per `vb2_queue` flag (MSCL for fences; MFC only for `reserved2`).
- `reserved` is a fence only when USE_SYNC is set **and** the queue is opted in.
- Opted-in queues set `supports_requests = 0`; other queues keep mainline `request_fd` behaviour.

**Acquire fences: a pending state inside the driver.**

- `buf_queue` always takes ownership (the buffer is ACTIVE in vb2 terms, so `vb2_buffer_done` is legal
  for it).
- If its acquire fence is unsignalled, the buffer goes on a per-context **fence-pending list** under the
  context spinlock with `pend_state = WAITING`. It is **not** given to `v4l2_m2m_buf_queue()`.
- **Already signalled at registration**: `dma_fence_add_callback()` returns -ENOENT → treated as signalled
  in the same call.
- **Signalled with an error** → the buffer completes with ERROR and its job never runs.
- **Single completion owner.** The fence callback runs in atomic context. It only flips
  `WAITING → SIGNALLED` under the spinlock and schedules the context's worker. The worker alone moves
  SIGNALLED buffers to the m2m ready queue, or completes them with ERROR. A job is scheduled only when
  both its source and destination buffers are ready, so it never starts before its acquire fences.
- **Cancel vs signal race.** STREAMOFF/`stop_streaming` takes the spinlock and marks every pending
  buffer `CANCELLED`, then calls `dma_fence_remove_callback()`. If removal fails because the callback is
  running, the worker is flushed. Then each buffer is completed exactly once (ERROR), by the
  `stop_streaming` path or the worker, whichever owns the state transition. The state flag under the
  lock decides.

**Release fences and fd ownership.**

- The handler **reserves** an fd (`get_unused_fd_flags(O_CLOEXEC)`), stores it in `reserved`, and parks
  the `sync_file` in the per-call context.
- A core post-copy step in `video_usercopy` (opt-in queues only) runs at two points:
  1. **after the plane-array copyout**: if that failed, it sets `reserved = -1` in the kernel header
     **before** the header copyout, so a failed call can never hand out an fd number;
  2. **after the header copyout**: `fd_install` only if both copyouts succeeded; otherwise
     `put_unused_fd` + `fput`.
- The fence object stays with the buffer and still signals.
- **On any failed QBUF** (validation, fence lookup, buffer prepare, copyout): put the acquire fence,
  unreserve the fd, `reserved = -1`.
- Userspace already ignores `reserved` on failure: ARM32 libacryl only stores the fence when QBUF
  returned ≥ 0 (`cmp.w r0,#-1; ble` at 0xa90e-0xa912) [obs].
- The same hook serves native, compat-time32 and compat-time64 (all go through `video_usercopy`)
  [obs path; inf completeness].

**Release-fence semantics.**

- Signalled when the buffer is done (DONE or ERROR).
- STREAMOFF signals outstanding release fences with `-ECANCELED` and reclaims all buffers, so
  REQBUFS(0) succeeds.
- `reserved = -1` when no fence was created, never 0.
- Never report `V4L2_CAP_IO_MC` (bit 29) on video50.

**`reserved2`.** Driver-set value preserved on DQBUF and copied both ways in compat, as in 4.9.

### 2.7 Memory (ION / dma-buf)

**OMX** (64-bit scan, same source as ARM32) [obs]:

- Non-secure codec buffers use memory type 1 → ION mask 1 → `/dev/dma_heap/system`
  (`Exynos_Allocate_CodecBuffers` 0x1fa00-0x1fa08, `Exynos_OSAL_SharedMemory_Alloc` 0x2ae60).
- Secure mode uses type 4 → vstream with flags 0x10010.

**Gralloc** [obs]: unprotected buffers → system, or `camera` with usage bit 30. Only
`GRALLOC_USAGE_PROTECTED` selects vframe, vscaler, vstream or secure_camera (`gralloc64.dis`
0xe5c0-0xe6d0).

**Camera** [inf, camera track]: `camera` heap (mask 0x400). Its dma-heap, ueventd perms and SELinux
access must be checked before camera/JPEG parity sign-off (`dmabuf_heap_device` is not granted to
mediacodec; the camera domain was not checked).

**Kernel side, 4.9** [obs]:

- `ion_alloc` system / vnfw for MFC internals (`s5p_mfc_mem.c:161-190`), mapped with `ion_iovmm_map`.
- `vb2_ion_memops` for user buffers.

### 2.8 Other sysfs and properties

- No vendor library reads MFC/G2D sysfs beyond the video4linux `name` files [obs].
- `/sys/class/ion_cma/ion_video_ext/isolated` is only chowned (`init.samsungexynos9810.rc:819-820`) [obs].
- `/dev/mfc_throughput(_max)` exist only as file contexts [obs].

### 2.9 What breaks with mainline-style interfaces only

| Mainline behaviour | Effect on vendor userspace |
|---|---|
| Different or dynamic numbers, `/soc@0` sysfs path | OMX cannot read `name` (SELinux) or open the node (default 0600 root); silent SW fallback [inf] |
| No 0x992000 controls (dynamic DPB probe 0x99205f, ...) | OMX init/streaming errors; which are fatal is still to audit [inf] |
| No `NV12N`/`NV12M_S10B`/`NV12M_P010` | `S_FMT` failures for those outputs [inf] |
| `reserved2` zeroed / dropped in compat | HDR and colour metadata lost on the ARM32 OMX [obs mechanism, inf effect] |
| No USE_SYNC | libacryl stores `reserved` (0) as a release fence fd: fd 0 misuse [obs mechanism, inf effect] |
| `V4L2_CAP_IO_MC` set on video50 | libacryl switches to the unmerged 0x600000 fence API [obs] |
| No `/dev/g2d` (native and compat PROCESS) | composer G2D MPPs fail ("fail to excute compositor" string) [obs string, inf effect] |

---

## 3. The 4.9 drivers: dependencies and secure-world calls (Q2)

### 3.1 Dependencies to replace

| 4.9 facility | Used by | 6.12 replacement |
|---|---|---|
| ION client allocations | MFC 58, MSCL 15, G2D 7 | `dma_alloc_attrs`/`dma_alloc_noncoherent` on the master's IOMMU-DMA domain; dma-buf import via `dma_buf_map_attachment`; `dma_buf_vmap` |
| `exynos-iovmm` | MFC 16, G2D 10, MSCL 9, SMFC 4 | IOMMU-DMA through `iommus`. `I/drivers/iommu/exynos-iommu.c:1382` 9810 mode (used by DPU and ABOX), **extended for shared ownership** (section 5.0.3) |
| `videobuf2-ion` | MFC, MSCL, SMFC | `vb2_dma_contig_memops` (contiguous IOVA behind the IOMMU). Persistent attachments for MFC dynamic DPB (4.9 `assigned_addr`, `s5p_mfc_mem.c:249-317`) |
| PM QoS classes | MFC (`s5p_mfc_qos.c:37-125`), G2D (`g2d_perf.c:30`), MSCL (`scaler-core.c:592-602`: MIF + INT), SMFC (`smfc.c:1028-1041`: INT on runtime resume, 0 on suspend) | `dev_pm_qos` `DEV_PM_QOS_MIN_FREQUENCY` in **kHz** on the INT and MIF devfreq platform devices (`I/drivers/devfreq/exynos9810-acpm-devfreq.c`); acquire on runtime resume, release on runtime suspend (section 5.0.4) |
| BTS scenarios and bandwidth | MFC 11, G2D 1 | `I/drivers/devfreq/exynos9810-mif-bts.c` exports `exynos9810_mif_bts_apply/get` [obs]; MFC UHD/10-bit/UHD-enc60 MO values from DT; part of sustained-load acceptance |
| `exynos-pd` genpd | all | CAL genpd (section 5.0.1) with the generic `power-domains` binding |
| Clocks 10, 600-606 | all | `I/drivers/clk/samsung/clk-exynos9810-legacy.c:227-237,291-298` [obs] |
| `struct fence`, timers, `timeval`, `VFL_TYPE_GRABBER`, `__dma_flush_area` | G2D, MFC | `dma_fence`, `timer_setup`, `ktime`, `VFL_TYPE_VIDEO`, DMA API |
| `m2m1shot` | MSCL | drop (no vendor user) [obs] |
| HWFC / repeater / TSMUX hooks | MFC OTF, G2D | compile out |
| Samsung vb2 / compat patches | MFC, MSCL | MM1 opt-in core patches (2.6) |

### 3.2 Secure-world (SMC) calls

| IP | SMC | Where | When | Needed for non-secure use? |
|---|---|---|---|---|
| MFC | `SMC_DRM_PPMP_MFCFW_PROT/UNPROT` 0x82002112/3 (`K49/include/linux/smc.h:64-65`) | `s5p_mfc.c:337-353`, `:409-415`, `:720-725` | first open / last close, `#ifdef CONFIG_EXYNOS_CONTENT_PATH_PROTECTION` (CPP) only | **no**: supported by source; the failure path only clears `drm_status` [obs] |
| MFC | `SMC_PROTECTION_SET` 0x82002010 | `s5p_mfc_pm.c:49-78`, `:131-148` | clock on/off **only if `curr_ctx_is_drm`**; a normal context skips it | **no** [obs] |
| G2D | `SMC_PROTECTION_SET(0, G2D_ALWAYS_S=37, 1/0)` | `g2d_task.c:28-44`; enable in `g2d_execute_task` `:179-197`, disable at `:133` | **every task** on CPP=y (the stock build) | **unknown** (section 5.0.5) |
| G2D | `SMC_DRM_G2D_CMD_DATA` 0x8200202d | `g2d_regs.c:37-66`; the descriptor goes to EL3 even when `secure_layer == 0`; `BUG()` on failure | every task on CPP=y | **unknown**; the CPP=n path writes `G2D_JOB_*` registers directly (`g2d_regs.c:68-84`) but has never run on this phone [obs code, inf feasibility] |
| MSCL | `SMC_PROTECTION_SET(1+instance)` | `scaler-core.c:2274-2286` | protected contexts under CPP | **no** [obs] |
| SMFC | none | | | [obs] |
| Power domains | `SMC_CMD_PREAPRE_PD_ONOFF` 0x82000410 (DTZPC save/restore) | CAL `pmucal_local_enable/disable` (`I/drivers/soc/samsung/cal-if/pmucal_local.c:34-55` on: seq → restore SMC → restore regs; `:90-104` off: save regs → save SMC → seq) | every pd-g2d / pd-mfc transition, if `cal_pd_set_smc_id()` was called | **yes**; already exercised for DPU and G3D [obs] |

DTZPC save/restore preserves the protection state across a power cycle. It does **not** establish that
the normal world may program G2D's job registers, or the security attributes of G2D command fetches
and both DMA ports [inf, after Sol R1-S4]. MFC's normal-world path is supported by source; G2D's is
not.

---

## 4. What 6.12 already has, and the mainline drivers (Q3, Q4)

### 4.1 Reusable in int16

| Piece | State | Reference |
|---|---|---|
| SysMMU v7 driver, 9810 mode | in tree (`EXYNOS_IOMMU=y`, `IOMMU_DMA=y`) | `exynos-iommu.c:1382` [obs] |
| Probe gate | `samsung,pd-status`: probe returns -ENODEV with the island off | `:1084-1093` [obs] |
| Ownership | **single owner**: one `data->master`, one `owner_node`, one page table per SysMMU | `:1574-1579`, `:1988-2002` [obs] |
| Resume | can resume as a supplier before the master; skips programming while the master's domain is off | `:1320-1340` [obs] |
| Device links | `DL_FLAG_PM_RUNTIME` links master → SysMMU | `:1933-1941` [obs] |
| **Daily DTB DPU SysMMU** | DAILY parsed with `/mnt/ssd/mm-research/fdtq.py`: `/decon_f@16030000` has `iommus = <sysmmu@160a0000 sysmmu@160b0000 sysmmu@160c0000>` and `memory-region = <decon-pool framebuffer@cc000000>`; the three SysMMUs are `okay` with `samsung,pd-status = <0x4024 0xf 0xf>`. Source chain reaches `romram-v23a-int6.dts:19` → `romram-v23a-dpu-iommu.dts:60` | [obs] |
| dma-buf heaps | `system`, `system-uncached`, CMA | VABI:36-47,160-162 [obs] |
| CAL PD API + PMU tables for G2D and MFC; DTZPC helpers | present; no genpd provider for these islands | `cal-if.c:252-310`, `flexpmu…h:895,901`, `exynos9810-cal-smc.c:32-38` [obs] |
| genpd core | **queues power-off of every unused domain at `late_initcall_sync`** | `I/drivers/pmdomain/core.c:1278-1297` [obs] |
| MIF/INT devfreq + legacy QoS + MIF BTS | present | ICFG [obs] |
| Clocks, firmware path | present | 3.1, 1.3 [obs] |
| V4L2 / vb2 | off | ICFG [obs] |

### 4.2 Mainline drivers in `I/drivers/media/platform/samsung/` (narrowed, revision 1)

These drivers cannot serve as drop-in replacements for the stock MFC, G2D, MSCL or SMFC.

**`s5p-mfc`** [obs: `s5p_mfc.c:1682-1716`, `regs-mfc-v12.h:23-27`]:

- The v12 variant is the Tesla FSD integration: `tesla,fsd-mfc`, `MFC_VERSION_V12` 0xC0, firmware
  `s5p-mfc-v12.fw`, `MFC_NUM_PORTS_V12 1`.
- **Keeping the 4.9 compatible `samsung,mfc-v6` would make mainline bind its v6 variant** (`:1697`). The
  port must use a new compatible (for example `samsung,exynos9810-mfc`) and keep
  `VIDEO_SAMSUNG_S5P_MFC=n`.
- The Exynos 9810 DT (two ports and SysMMUs) and the stock OMX need different integration and codec
  semantics: dynamic DPB, the Samsung controls and formats, `reserved2`.
- FSD firmware interoperability with `mfc_fw.bin` is unverified [inf].

**`s5p-g2d`** [obs, `g2d.c:768-771`]: S5PV210/Exynos4212, V4L2 m2m. The stock G2D is a command-list
engine behind a misc device with `G2D_IOC_PROCESS`. Different API.

**`exynos-gsc` / `s5p-jpeg`** [obs `gsc-core.c:1085-1097`, `jpeg-core.c:3127-3142`]: the match tables
lack `samsung,exynos5-scaler` and `samsung,exynos8890-jpeg`. Register-level reuse is unverified [inf].

**Reference only.** LineageOS `android_kernel_samsung_exynos9820` (4.14): a refactored Samsung MFC
driver and a superset uAPI header [obs]. It targets 9820's MFC; whether it drives v12.0 is unchecked
[inf].

---

## 5. Recommended approach, lifecycle, plan and acceptance (Q5)

### 5.0 Power, clock and SysMMU lifecycle (applies to every IP; revision 3)

**5.0.0 Constraints found in the 6.12 code** [obs]:

| Constraint | Source |
|---|---|
| Probe order: `dma_configure` first (needs SysMMU driver data, `exynos_iommu_of_xlate` → -ENODEV without it), then `platform_probe` → `dev_pm_domain_attach(dev, true)` **powers the domain before the driver's probe** | `dd.c:639-657`, `exynos-iommu.c:1967-1975`, `platform.c:1399` |
| `of_dma_configure_id()` **carries on without an IOMMU** on any `of_iommu_configure` error except -EPROBE_DEFER | `I/drivers/of/device.c:157-164` |
| `pm_genpd_init()` adds the domain to `gpd_list` (`core.c:2336`); `genpd_power_off_unused()` walks that list at `late_initcall_sync`, queuing asynchronous work, **whether or not a provider is published** | `core.c:1278-1297` |
| `pm_genpd_init()` rejects an always-on domain that is off | `core.c` |
| genpd **caches state across callback failures**: `genpd_runtime_suspend` ignores `genpd_power_off()`'s result, so after a failed off genpd still reports ON and skips the next `.power_on`; `genpd_sync_power_on` sets ON even if `_genpd_power_on` failed | `core.c:924-958`, `:1180-1185`, `:1387-1388` |
| The 9810 SysMMU probe reads registers in `exynos_sysmmu_legacy_check()` (`:1164`) **before** it gets optional clocks (`:1174-1196`) and before `pm_runtime_enable` (`:1265`). `device_link_add()`'s result is never checked (`:1937-1941`) | `exynos-iommu.c` |
| HWACG gates are no-ops, so a clock count proves nothing | `clk-exynos9810-composite.c:1519-1520,1553` |
| CAL registers restore only after a save: `need_restore` starts false (`pmucal_common.h:50-66`) and is set only by a save (`pmucal_rae.c:128-179`). **A first power-on (off→on) restores no CMU state** | |
| IOMMU attachment lifetime ≠ runtime use: a DMA-domain attach survives runtime suspend and ordinary unbind; platform unbind only drops default-domain use (`platform.c:1464-1469`); a group domain change calls `attach_dev` for **every** member device (`iommu.c:2304-2345`) | |

**5.0.1 Domain provider (one genpd per island).**

- **Nothing at boot.** Neither `pm_genpd_init()` nor provider publication runs from an initcall or probe
  in a DTB where the island's gate is closed. The node is not even probed.
- In gated DTBs, `pm_genpd_init()` + `of_genpd_add_provider_simple()` run only when the stage's trigger
  or enabling condition fires (MM0b trigger; for later stages see 5.2, G-MMPD-FIRST). So
  `genpd_power_off_unused()` never sees the domain.
- **Before `pm_genpd_init()`**, every check must pass or the domain is not created:
  1. `cal_pd_set_smc_id(id, need_smc)` returns 0 and the CAL `need_smc` reads back;
  2. both live PMU fields are read and consistent: **ON** = CONFIGURATION & 0xf == 0xf **and**
     STATUS & 0xf == 0xf; **OFF** = both 0; anything else → abort and log `inconsistent`;
  3. `is_off` comes from that state; never `GENPD_FLAG_ALWAYS_ON`.
- **The failure latch is authoritative, not genpd's cached status.** The provider exports
  `crownlte_pd_usable(dev)`; it is false if the latch is set or the live PMU STATUS is not 0xf. It must
  be checked:
  - by the provider's own `.power_on`/`.power_off`, which refuse with -EIO once latched;
  - by the SysMMU driver before **every** SFR access: probe, runtime/system resume, enable, TLB flush,
    fault handler. If false, no access and the SysMMU is reported faulty;
  - by each master before any MMIO, translation change, DMA start or IRQ unmask, including
    noirq/system resume (`genpd_sync_power_on` may have marked ON after a failed callback);
  - by the master's `runtime_resume`, which returns -EIO.
- On a failure, the latch logs a best-effort PMU readback and does not retry. Recovery is the bounded trial
  restart (120 s diag restart or watchdog); a hang means Odin.

**5.0.2 Probe sequence (supplier first, verified).**

1. **SysMMU probe** (9810 mode), new order:
   1. `devm_clk_get_optional` for all clocks;
   2. `pm_runtime_enable`;
   3. `pm_runtime_resume_and_get()`. With `power-domains`, `platform_probe` has already attached and
      powered the genpd;
   4. `crownlte_pd_usable()`;
   5. enable any real (non-HWACG) clocks;
   6. **only then** `exynos_sysmmu_legacy_check()`;
   7. `platform_set_drvdata`, `iommu_device_register`;
   8. `pm_runtime_put`.

   Unwind on each error is the exact reverse. **Defer** (-EPROBE_DEFER) only while the island's genpd
   provider node is enabled but not yet registered (genuinely pending). A disabled provider, a failed
   latch or a refused check → -ENODEV.
2. **Device links:** `exynos_iommu_probe_device` must check every `device_link_add()` result and fail
   (-EINVAL) if any is NULL.
3. **Master probe:** before registering any video or misc node:
   - every SysMMU listed in its `iommus` is bound (driver data present, one link per SysMMU);
   - `iommu_get_domain_for_dev(dev)` is `IOMMU_DOMAIN_DMA` (not NULL or identity), so the silent
     no-IOMMU path of `of_dma_configure_id()` is excluded;
   - `crownlte_pd_usable()` holds.

   Any miss → probe fails, no node is exposed.
4. **Before the first DMA:** SysMMU CTRL enable read back, then a trivial self-test without a fault.

**5.0.2a First power-on of an island (FIRST-ON): unavailable until established.**

An off→on cycle restores no CMU state (5.0.0), and STATUS 0xf proves only power, not the clock path.
CAL's final off then **reads island-local CMU and QCH registers** in its save sequence (e.g.
`CLK_CON_DIV_DIV_CLK_G2D_BUSP`, `PLL_CON0_MUX_CLKCMU_G2D_*_USER`, `QCH_CON_*`,
`flexpmu…h:412-447`). FIRST-ON stays unavailable until all of these are established and validated:

- (a) **Cold-start clock state:** the reset values and required setting of the island's CMU (mux USER
  selects, dividers, QCH) and of the parent CMU_TOP `CLKCMU_G2D_*` / `CLKCMU_MFC_*` gates feeding it.
  Source: 4.9 `cal-if` CMU tables and the 4.9 first-use path (does `exynos-pd` or `cmucal` program
  anything after a first on?).
- (b) **A safe read path:** proof that island-local reads, including CAL's save inside the final off, are
  safe right after a cold on.
- (c) **DTZPC:** what the EL3 restore SMC (0x82000410, x1 = 1) does without a prior save.
- (d) **Evidence from 4.9** that it ever powered these islands from off (MM0a + 5.9 boot-log
  observation).

Until then, MM0b runs only the ON branch.

**5.0.3 Shared SysMMU and the shared pd-g2d island.**

- **pd-g2d** holds G2D, MSCL, SMFC, ASTC and the repeater [obs DT49]. It is one genpd with last-user
  power-off; drivers never call CAL. ASTC, the repeater and TSMUX are `disabled` in every multimedia
  trial DT.
- **Two lifetimes per shared SysMMU (0x17780000: MSCL+SMFC; 0x178A0000: MFC, TSMUX disabled):**
  - *membership/attachment* (probe → unbind or group domain change);
  - *ACTIVE use* (runtime resume → suspend).
- **State.** One controller mutex for attach/detach/domain changes, and the existing spinlock for
  SFR/TLB/IRQ. A **member list** (each master with its own checked device link), an `attached_domain`,
  and an `active_users` count.
- **Group-wide domain transitions.** The core calls `attach_dev` once per member. The driver applies a
  new page table **once per group transition**: the first member's `attach_dev` with a new domain
  switches PT_BASE and flushes the TLB under the mutex if `active_users > 0`; later members' calls for
  the same domain only update membership.
- **First and last ACTIVE user.** The first ACTIVE user programs CFG/PT_BASE/CTRL. The last one masks
  the fault IRQ, `synchronize_irq`, disables translation and flushes. Idle, detach and resume follow
  these two rules. Unbind of one master removes it from membership without touching hardware while
  others are attached or active.
- **IOVA aperture (restored from rev 1).** 32-bit (`U32_MAX`) for all these masters. G2D additionally
  respects 4.9's `dma-window` 0x10000000-0x7fffffff (DT49 `iommu-domain_g2d`) until shown unnecessary.
- **Fault attribution.** Use the AXI-ID → master map only after it is verified from the 4.9 SysMMU
  fault-decoding sources and a provoked fault per master in MM5. Until then a fault notifies **every**
  member of that SysMMU and stops all of them.
- **TLB port settings:** port the 4.9 `sysmmu,tlb_property`.
- **Acceptance (MM5; branch B uses MSCL+SMFC only, no G2D needed):**
  1. MSCL and SMFC concurrent (plus G2D on branch A).
  2. Runtime-idle one while the other runs.
  3. Unbind one while the other runs, rebind it, repeat for the other.
  4. A **real group transition**: unbind both, set `/sys/kernel/iommu_groups/<n>/type` DMA → identity →
     DMA (allowed only with no bound drivers), rebind, verify translation and outputs.
  5. All idle → pd-g2d off (PMU 0) → S0 suspend/resume → all work again.

**5.0.4 Floors.** `dev_pm_qos` `DEV_PM_QOS_MIN_FREQUENCY` in **kHz** on the INT/MIF devfreq devices:

| IP | Floors | Source |
|---|---|---|
| MFC | INT + MIF per table | |
| MSCL | MIF + INT | `scaler-core.c:592-602` |
| SMFC | INT 534000 while active | `smfc.c:1028-1041` |
| G2D | INT | [inf] |

Acquire on runtime resume / job start, release on suspend. BTS scenarios with them.

**5.0.5 Shutdown.** Per master: stop → drain/abort DMA (MFC: instance close, `s5p_mfc_deinit_hw`) →
mask IRQs + `synchronize_irq` → release floors → `pm_runtime_put`. Then the SysMMU's last-ACTIVE disable,
then the genpd last-user off. Failure → latch.

**5.0.6 Suspend.**

- Idle: domains off before suspend.
- Active: MFC sleep/wakeup commands. Others refuse while a job runs.
- Resume checks `crownlte_pd_usable()` before any access.

### 5.1 Per IP

| IP | Approach | Feasibility | Effort |
|---|---|---|---|
| **MFC** | Port `K49/.../mfc` on 5.0; video6/7; root-level `mfc0@178d0000`, new compatible; firmware per 5.3.1 | supported by source [obs] | decode L (5-8 wk), encode M (2-3 wk) |
| **G2D** | normal-world mode, native + compat PROCESS, `dma_fence`, **only after MM-G** | unverified | gate S (1 wk) + port M (2-4 wk) |
| **MSCL** | no m2m1shot, video50, USE_SYNC, never `CAP_IO_MC`, shared SysMMU | supported by source | M (2-3 wk) + shared SysMMU S-M (1-2 wk) |
| **SMFC** | m2m bring-up in MM5 (for the shared-SysMMU test), camera integration in MM6; video12 | supported by source | S-M (1-2 wk, split MM5/MM6) |
| Repeater, TSMUX, OTF, ASTC, secure | off and disabled | | 0 |

### 5.2 Order and gates

1. **MM0a**: PMU-only survey. Ready for read-only implementation; brief in
   `C:\Users\Patrick\tools\mm0a-brief.md`.
2. **MM0b**: single-island ON-branch test. The inert trigger and validation code may be implemented
   behind the gate; **not runnable until G-MMPD opens**. FIRST-ON unavailable (5.0.2a).
3. **MM-G**: G2D feasibility.
4. **MM1**: V4L2 core.
5. **MM2**: MFC decode.
6. **MM3**: G2D for the composer (branch A).
7. **MM5**: MSCL + SMFC m2m + shared SysMMU.
8. **MM4**: MFC encode.
9. **MM6**: SMFC with the camera.

**G-MMPD-FIRST (new).** Any pack that **enables a consumer** of an island (MFC, G2D, MSCL, SMFC, or
their SysMMUs) lets `platform_probe` power that island via genpd even if MM0b never ran (5.0.0).
Such a pack therefore needs an explicit owner gate for that island's first transition under 6.12,
unless MM0b's ON branch has already passed for that island and the pack starts from the same state.
If the island is found **off**, the pack additionally needs FIRST-ON (5.0.2a) established.

### 5.3 Storage guarantee and pack-level proof (revision 3)

**Guarantee (owner ruling).** No persistent writes beyond the standard RECOVERY flash/restore
(`RR/RUN-SHEET.md:22`) and the bootloader's own per-boot activity. Everything else is RAM-only. Known
SBoot per-boot write: PARAM `REBOOT_MODE` (`roadmap/forced-reset-boot-selection.md:13-16`) [obs]; SBoot is
not fully audited [inf].

**Scope for UFS: host-issued writes.** The UFS device performs its own internal flash activity (background
operations / garbage collection, wear levelling, its cache flush on a POWERDOWN START STOP UNIT). The host
neither controls nor can rule this out. The guarantee therefore covers **host-issued** writes:
- SCSI writes, which the guard rejects;
- persistent query writes, Appendix U;
- block writes from userspace, which BLKROSET and the guard stop.

Stock 4.9 also clears fBackgroundOpsEn on every boot (U2), which disables *host-enabled automatic*
background operations, not the device's own housekeeping [inf].

**Persistent UFS query writes** (Appendix U):

- bRefClkFreq is unreachable on the packed DTBs.
- bMaxNumOfRTT is reachable through its sysfs store by a root write, though no pack writes it.
- dSecondsPassed is a volatile write new in 6.12.

Both are being closed in the kernel by branch **`crownlte-ufs-query-guard`** (separate agent, in
progress): in diagnostic mode, an allowlist of volatile query writes only; everything else -EPERM before
sending; dSecondsPassed not scheduled; a boot self-test line. **Every multimedia pack's Image must contain
that guard and its self-test line must appear in the capture.**

**Per-pack checklist** (PROVENANCE; read-only checks on gekko):

1. **Image:** sha256 and config (`IKCONFIG=y`):
   - `SCSI_UFS_CROWNLTE_DIAGNOSTIC_RO=y`;
   - `# SCSI_UFS_BSG is not set`;
   - `# CHR_DEV_SG is not set`;
   - the query-guard option on.
2. **DTB:** sha256; `fdtq.py`:
   - UFS node has `crownlte,read-only-diagnostic`;
   - no `ref_clk` or `ref-clk-freq` anywhere;
   - consumer nodes exactly as the stage needs; ASTC, repeater and TSMUX disabled;
   - island providers only where gated.
3. **Ramdisk (actual read-only opens; correction of rev 1/2 "partitions not opened")** [obs:
   `build-71/romram.h`]:
   - **every** UFS disk and partition node (`sd*`) is opened `O_RDONLY` once to set **BLKROSET** and
     verify **BLKROGET** (`:1025-1031`, log `BLKROSET=1 verified on all N sd* nodes`, `:1767`);
   - SYSTEM, VENDOR and ODM mounted `ext4 ro,noload`;
   - **PERSISTENT** (FRP) read `O_RDONLY` with BLKROGET 1 into a private RAM tmpfs, then exposed as a
     RAM loop device (`:1174-1273`, normal branch `:1842`);
   - variant builds only: **EFS** read `O_RDONLY` with BLKROGET 1 into RAM (T2/TEE, `:1351-1354`);
     **RADIO** read `O_RDONLY` with BLKROGET 1 into a read-only loop device (modem builds, `:1454-1458`,
     `:1532-1536`);
   - default builds use a host-made EFS copy baked into the ramdisk (`EFS_RO_DIR`);
   - no partition is opened for writing; the kernel's GPT scan reads the disk.
4. **Manifest identity:** pack-specific (build-60 and build-71: 153 files hashed, 155 entries).
5. **Firmware staging:** 5.3.1.

**Where artefacts resolve:**

| Artefact | Backing |
|---|---|
| media, recordings, photos, tombstones (under `/data`, `/sdcard` → `/data/media`) | tmpfs |
| logs | serial, logd, ramoops RAM |
| counters | RAM |
| MFC firmware | outer RAM root (5.3.1) |

**5.3.1 MFC firmware: kernel-side load from the outer RAM root** (rev 4: items (b)-(c) are replaced by
host-side proof, 5.10 G; no PID1 change) (pack requirement; romram sources not
edited here).

The int16 loader searches the custom `firmware_class.path` entries **first**, then `/lib/firmware/updates/<rel>`,
`/lib/firmware/updates`, `/lib/firmware/<rel>`, `/lib/firmware`, all from init_task's root
(`I/drivers/base/firmware_loader/main.c:473-488,581-616`). `request_firmware_direct()` has no sysfs
fallback (`:1094-1116`) [obs].

The DTBs disagree:

| DTB | `firmware_class.path` |
|---|---|
| r12 `09d59e45` and r3 `5d2f63d9` | `/vendor/firmware` |
| `17650d5a` (romram-v23a-int14) | none |

build-60 adds `/proc/<pid>/root/vendor/firmware` [obs, fdtq and r12 PROVENANCE]. So a load of
`mfc_fw.bin` with a matching hash could come from the container's VENDOR mount through the
higher-priority path, which would **not** prove a RAM-root load. Requirements:

- (a) **Unique relative name.** The trial DTB gives MFC `firmware-name = "crownlte-mm/mfc_fw-378f85ce.bin"`.
  The pack stages `/lib/firmware/crownlte-mm/mfc_fw-378f85ce.bin` (682,192 bytes, sha256
  `378f85ce94f8a3f6700c0bf17f2cd0348809728e26d678cf06204fc528f368d4`) in the ramdisk cpio, extracted from
  the verified VENDOR image at pack time. **Neither the build-60 nor the build-71 archive contains it,
  nor any `lib/firmware`** (`cpio -it`) [obs]: this is a new pack requirement.
- (b) **Absence of higher-priority copies.** PID1 (or the host, from the pack contents) verifies before
  MM tests that `crownlte-mm/mfc_fw-378f85ce.bin` does not exist under any configured custom path
  (`/vendor/firmware/…` in the outer root, `/proc/<pid>/root/vendor/firmware/…`) nor under
  `/lib/firmware/updates*` or `/lib/firmware/<uname -r>`. The VENDOR image cannot contain a `crownlte-mm/`
  directory [inf: stock vendor], but the check is still logged.
- (c) PID1 logs `fw-stage: crownlte-mm/mfc_fw-378f85ce.bin size=682192 sha256=…: match; higher-priority
  copies: none`.
- (d) **Driver.** `request_firmware_direct(firmware-name)`, compute sha256, and **refuse (no RISC start,
  -EINVAL) unless it equals the expected value** given in DT (`crownlte,fw-sha256`). Log
  `mfc: firmware crownlte-mm/mfc_fw-378f85ce.bin 682192 bytes sha256=… match`.

### 5.4 Staged plan with falsifiable pass criteria

Pass requires every listed observation; anything missing → **inconclusive**.

**MM0a: PMU-only survey** (observational, read-only; implementation brief `mm0a-brief.md`) [S, 1-2 days]

- A built-in reader with **only `regmap_read()`** on the PMU syscon over the 16-domain allowlist:

  | Domain | STATUS | CONFIG |
  |---|---|---|
  | AUD | 0x4004 | 0x4000 |
  | DCF | 0x400c | 0x4008 |
  | DCPOST | 0x4014 | 0x4010 |
  | DCRD | 0x401c | 0x4018 |
  | DPU | 0x4024 | 0x4020 |
  | DSPM | 0x402c | 0x4028 |
  | DSPS | 0x4034 | 0x4030 |
  | G2D | 0x403c | 0x4038 |
  | EMBEDDED_G3D | 0x4044 | 0x4040 |
  | ISPPRE | 0x404c | 0x4048 |
  | ISPHQ | 0x4054 | 0x4050 |
  | ISPLP | 0x405c | 0x4058 |
  | IVA | 0x4064 | 0x4060 |
  | MFC | 0x406c | 0x4068 |
  | VTS | 0x407c | 0x4078 |
  | CHUB | 0x4084 | 0x4080 |

- No genpd, SMC, clocks, SysMMU or IP access.
- Samples: early baseline, `late_initcall_sync`, then every 15 s, each timestamped with boot phase and
  display state.
- **Phase marker from the outer PID1** (not ROM-stage start): the PID1 serial records
  `crownlte-diag: ROMRAM PID1 running; UFS first probe held …` and
  `crownlte-diag: UFS readiness snapshot complete; probe remains held` (CAP:1530,1572) are kmsg records,
  so their sequence numbers order them against the survey samples.
- **Pass (UFS held, serial only):**
  - all 16 domains present in every sample;
  - ≥ 1 periodic sample whose kmsg sequence number is **after** the PID1 "snapshot complete; probe
    remains held" record and before any `UFS probe frame accepted` record;
  - G2D and MFC verdicts with stability reported;
  - no other new log line or fault.

**MM0b: single-island test** (ON branch only; inert code may be built; **not runnable until G-MMPD**)
[S, 2-3 days]

- **Precondition for running at all:** a pack whose DT has **every** consumer of the island disabled
  (masters and their SysMMUs) and no island provider created at boot (5.0.1).
- After the owner-authorized trigger, a single serialized thread runs. **Rev 4, 5.10 C:** the trigger is
  the DT property `crownlte,mmpd-test = "g2d"|"mfc"` in a pack built after G-MMPD opened, executed once
  at a fixed point. There is no new serial frame, because build-60's PID1 rejects unknown frames. The
  thread:
  1. reads both PMU fields. **Requires ON** (CONFIGURATION and STATUS both 0xf). OFF → abort with
     "FIRST-ON unavailable". Partial or inconsistent → abort;
  2. checks the live DT (`/proc/device-tree` status of all consumers) and that no driver is bound;
  3. `cal_pd_set_smc_id()` = 0 and the `need_smc` readback matches;
  4. **only then** the transitions on → off → on → off as **direct, checked `cal_pd_control()` calls**.
     MM0b creates **no genpd at all** (no `pm_genpd_init`), so nothing enters `gpd_list`. Each call's
     return value plus both PMU fields are logged after each step. Any mismatch → latch, stop.
- Pass: all four steps return 0 with the expected PMU fields; Lineage `boot_completed`; S0 entry/exit
  passes; no SError.

**MM-G: G2D feasibility gate** [S, 1 week]

- Needs G-MMPD-FIRST for pd-g2d (5.2).
- Self-test: pd on via the provider, SysMMUs translating, version read, one normal-world solid fill.
- Pass: completion IRQ, pixel checksum, no fault, repeat after an off/on cycle.
- Fail → G2D off; record the composer's behaviour without G2D.

**MM1: V4L2 core + ABI layer** [S-M, 1-2 weeks]

- Core options, uAPI headers, opt-in vb2/compat/fence patches (2.6), a DT-gated test m2m queue with a
  debugfs job counter.
- ARM32 and 64-bit static test binaries using `sw_sync`, each case on **native, compat-time32 and
  compat-time64**:

| # | Case | Pass condition |
|---|---|---|
| 1 | `reserved2` round trip | |
| 2 | **QBUF publishes the release fd**: `reserved ≥ 0`, `fcntl(F_GETFD)` valid; after completion **DQBUF returns the buffer** and the fence is signalled | |
| 3 | unsignalled acquire | job counter unchanged and buffer not done for 500 ms; signal → job runs → release signals → DQBUF |
| 4 | acquire already signalled at QBUF | job runs immediately |
| 5 | acquire signalled with error | ERROR, no job |
| 6 | **cancel vs signal race** | STREAMOFF while a `sw_sync` signal fires from another thread, 1,000 iterations; each buffer completed exactly once (no WARN in dmesg), no leak |
| 7 | **failed copyout of the plane array** (mplane) | -EFAULT, the header's `reserved == -1`, fd count unchanged, buffer still completes and DQBUFs |
| 8 | failed copyout of the header | -EFAULT, fd count unchanged |
| 9 | failed QBUF before the handler's success (bad index, bad fence fd) | fence put, no fd |
| 10 | **STREAMOFF reclaim** | pending release fences signalled `-ECANCELED`; every buffer back to userspace; REQBUFS(0) succeeds |
| 11 | 10,000 iterations | fd count stable |
| 12 | request-capable non-opted queue | `request_fd` unchanged |

- Deliverable: the full ARM32 OMX control audit (dynamic-DPB routine already verified: checks 0x99205f
  and 0x992060, 0x26850-0x26886).

**MM2: MFC decode** [L, 5-8 weeks]

- Needs G-MMPD-FIRST for pd-mfc.
- **Readiness:** pack checklist (5.3), PID1 `fw-stage … match; higher-priority copies: none`, the
  pack-specific manifest line, then the driver's `firmware … match` **before** RISC start (5.3.1 d).
- Bring-up: reset, RISC base/on, `FW_STATUS_RET`, `SYS_INIT`/`SYS_INIT_RET`, firmware date;
  OPEN_INSTANCE + header parse, CLOSE_INSTANCE, deinit, PD off.
- **Decoded-output hashing** (revision 3):
  - *Pairing:* frames are paired with the reference in **presentation order**, by the DQBUF timestamp
    mapped to the container PTS, never decode order. Missing or extra frames fail.
  - *Crop:* from `G_SELECTION` (`V4L2_SEL_TGT_COMPOSE`, or `G_CROP` on 4.9): left, top, width, height.
    Chroma crop is left/2, top/2, width/2 (in CbCr pairs), height/2 for 4:2:0.
  - *Strides:* per plane from `G_FMT` `bytesperline`, never assumed.
  - *Canonical sample form per format*:
    - **8-bit NV12/NV12M/NV12N**: Y bytes, then interleaved Cb,Cr bytes, crop only;
    - **10-bit** (`P010` / Samsung `NV12M_P010` 'PM12': 16-bit LE, value in bits 15:6; Samsung
      `NV12M_S10B` 'BM12': 8-bit MSB planes + packed 2-bit LSB planes per the 4.9 MFC layout): each
      sample is converted to a **16-bit little-endian integer holding the 10-bit value in bits 9:0**.
      Y plane first, then Cb,Cr interleaved, crop only.
    - The BM12 LSB packing is taken from `K49/.../mfc` (`s5p_mfc_*` 10-bit size and offset
      calculations) and **validated against reference A** on one clip before use [inf until then].
  - *References:* A = ffmpeg (`-pix_fmt nv12` / `p010le`, then the same canonicalization) for AVC,
    HEVC, VP8 and VP9; B = the stock 4.9 phone running the same test binary (stdout only) for MPEG-4,
    H.263 and VC-1.
  - *HDR metadata* is checked separately: `reserved2` flags and the HDR info (OMX log or test binary)
    vs `ffprobe -show_frames` side data.
  - Firmware CRC controls are only an extra signal.
- OMX path: `OMX.Exynos.*` created, MFC frame counter advances, no `c2.android.*`.

**MM3: G2D for the composer** [branch A]: as rev 2.

**MM5: MSCL + SMFC m2m + shared SysMMU** [M + S-M]

- Needs G-MMPD-FIRST for pd-g2d.
- Fenced scaling, with the job starting only after the acquire fence.
- CPU-reference checksum.
- SMFC m2m JPEG encode of a test frame (decoded on the PC).
- The full 5.0.3 acceptance. **Branch B: MSCL + SMFC only, no G2D.**

**MM4: MFC encode**: as rev 2 (surface input needs MSCL).

**MM6: SMFC with camera M5**: camera integration, thumbnail fallback, camera heap/SELinux.

### 5.5 Schedule (both branches; Sol R3 confirmed the arithmetic)

| Stage | Weeks |
|---|---|
| MM0a + MM0b | 0.5-1 |
| MM-G | 1 |
| MM1 | 1-2 |
| MM2 | 5-8 |
| MM3 | 2-4 (A only) |
| MM5 (incl. SMFC m2m) | 3-5 |
| MM4 | 2-3 |
| MM6 | 1-2 |

The SMFC split between MM5 and MM6 leaves the totals unchanged.

| Branch | Through encode | Through JPEG | With 20-30 % contingency |
|---|---|---|---|
| **A** | 14.5-24 weeks | 15.5-26 weeks | 18.6-33.8 weeks ≈ 4.3-7.8 months |
| **B** | 12.5-20 weeks | 13.5-22 weeks | 16.2-28.6 weeks ≈ 3.7-6.6 months |

Gates such as G-MMPD, G-MMPD-FIRST and FIRST-ON research (5.0.2a) can add calendar time outside these
estimates.

### 5.6 Parity definition and acceptance matrix

Parity = the stock XML codec surface.

**Decoders:** AVC, HEVC, MPEG-4, H.263, VC-1, VP8, VP9.

**Encoders:** AVC, HEVC, MPEG-4, H.263, VP8, VP9.

**Secure and WFD:** owner decisions.

Tests per codec, with the 5.4 hashing:

- 8-bit 1080p, seek, resolution change, 20 open/close cycles;
- 10-bit/HDR (HEVC Main10 HDR10, VP9 profile 2) with canonical 10-bit hashes and a separate HDR-metadata
  check;
- UHD with concurrent display and camera traffic; floors and BTS logged;
- encoders 1080p30, bitrate ±10 %, surface input;
- timeout recovery;
- display: decoded YUV via the DPU SysMMU with zero bounce copies and zero faults, dropped frames
  logged.

### 5.7 Battery-parity measurement

- 4.9 HW vs 6.12 HW vs 6.12 SW.
- Fixed brightness and refresh, airplane mode, unplugged, thermally stable, at least 3 × 5 min.
- Energy = ∫ `voltage_now` (µV) × `current_now` (**mA**, `max77705-battery.md:26-29`).

### 5.8 Main risks (top 5)

1. **G2D normal-world feasibility** (MM-G).
2. **First transitions of the islands:** FIRST-ON clock and DTZPC prerequisites unestablished; genpd
   cached state vs the latch; G-MMPD-FIRST on every consumer-enabling pack.
3. **ABI and fence semantics:** new core code (pending state, copyout hooks); the ARM32 control audit is
   incomplete.
4. **Shared SysMMU and pd-g2d ownership** in a driver the daily display uses.
5. **QoS/BTS, a 21k-line vendor driver, and the schedule** (3.7-7.8 months plus gate time).

### 5.9 Stock 4.9 survey (read-only, no trial boot; revision 3)

There is no raw PMU register read on 4.9 (`# CONFIG_DEVMEM is not set`; no `*_STATUS` export) [obs].
These are observations of 4.9's cached state. Run them in an **already authorized root shell** (`adb
shell`, then `su`; never `adb root`). Paste the block as one unit; the subshell makes `exit` stop only
the block:

```
dmesg | grep -A20 'PM Domain Initialize'      # early 4.9 CAL observation; empty if the log wrapped

( D=/sys/kernel/debug; M=0
  L=$(grep " $D " /proc/mounts)
  if [ -z "$L" ]; then
    mount -t debugfs -o ro debugfs "$D" || { echo "STOP: debugfs mount failed"; exit 1; }
    M=1; L=$(grep " $D " /proc/mounts)
  fi
  case "$L" in
    *" $D debugfs "*) ;;
    *) echo "STOP: unexpected filesystem on $D: $L"; [ "$M" = 1 ] && umount "$D"; exit 1 ;;
  esac
  cat "$D/pm_genpd/pm_genpd_summary"
  cat /sys/devices/platform/178d0000.mfc0/power/runtime_status /sys/devices/platform/17620000.g2d/power/runtime_status
  [ "$M" = 1 ] && umount "$D" )
```

Notes:

- **"PM Domain Initialize"** is an early 4.9 CAL observation: a boolean per domain, with a fixed
  `on, always` label for disabled DT domains, printed at `subsys_initcall`. It is not the raw handoff
  state.
- **The summary and `runtime_status`** are 4.9's runtime baseline with its drivers present.
- **Never write** `/sys/kernel/debug/exynos-pd/*`: `0`, `1` and `c` run runtime-PM operations.
- The block unmounts only a mount it created. The reads run only after the type check passed.

---

### 5.10 Revision 4 amendments (authoritative where they differ from 5.0-5.9)

**A. Activation of island providers in consumer-enabling packs (S34).**

- `genpd_power_off_unused()` queues asynchronous off work for every genpd at `late_initcall_sync`
  (`core.c:1278-1297`), and there is no completion signal. In a pack whose DT enables a consumer, the
  provider therefore starts in an **explicit hold**: its `.power_off` refuses with -EBUSY until
  activation.
- -EBUSY leaves genpd's cached state ON, which is true here, because the island is genuinely kept on
  (5.0.0).
- **Activation point:** a one-shot delayed work, at the earliest 10 s after `late_initcall_sync`, so the
  sweep's work has long run. Before releasing the hold it re-reads **live CONFIG and STATUS**: both ON,
  consistent, and `crownlte_pd_usable()`. If they are not, it latches failed and the hold stays.
- MM0b creates no genpd at all, so the sweep never concerns it (5.4).

**B. MM0b's first OFF needs a quiesced, clocked island for CAL's initial save (S34).**

- CAL's off sequence first runs the island's save list. That list includes PMUCAL_READ entries of
  island-local CMU and QCH registers (`flexpmu…h:412-447` for G2D; the MFC list likewise).
- Before the first `cal_pd_control(id, 0)`, MM0b additionally requires all of:
  - every consumer disabled in DT and no bound driver (quiesced: no master can issue DMA);
  - the island's bus clock path from the always-on CMU_TOP running, read **only** from CMU_TOP status
    (`CLKCMU_G2D_*`/`CLKCMU_MFC_*` gate and mux status), never from inside the island;
  - those values recorded in the log.
- If the clock path cannot be shown running, MM0b aborts before the first OFF.

**C. Who owns the MM0b trigger (S34).**

- build-60's PID1 accepts only its own frames in order; any other byte disables the UFS and ROM stages
  (`RR/RUN-SHEET.md` serial section) [obs]. A new serial frame would therefore be a trial-vehicle change.
- **Recommended instead (no vehicle change): the pack is the authorization.** MM0b runs only in a DTB
  carrying `crownlte,mmpd-test = "g2d"|"mfc"`, and only in a pack built after the owner opened G-MMPD.
- It runs once, at a fixed point: 30 s after `late_initcall_sync`, with UFS held and READY-only capture
  as in MM0a.
- The "trigger" in 5.4 is this DT property plus the fixed point. A vehicle-owned serial frame stays an
  option only if the owner wants a live go/no-go.

**D. SysMMU access window (S35).**

- **Reference owner.** The SysMMU driver alone holds its device's runtime-PM reference (hence the genpd
  power) and its real clocks during probe. After probe, references come only through the masters'
  device links.
- **SFR-free bootstrap resume.** With `pm_runtime_enable` moved before the register check (5.0.2),
  `exynos_sysmmu_runtime_resume/suspend` can run before driver data exists. They must return 0 without
  any SFR access while `drvdata` is NULL or not yet `initialized`.
- **Clock path before the first SFR.** For an island left on by SBoot, CAL has not restored anything, so
  the check is CMU_TOP status as in B. For an island the provider powered on, the CAL restore list must
  have run, which is impossible for FIRST-ON (5.0.2a).
- **Teardown order:** mask the SysMMU fault IRQ, `synchronize_irq`, complete and verify a TLB
  invalidate, disable translation, then drop clocks, then drop the runtime reference (power).
- **Partial `device_link_add`.** If the k-th link fails, `device_link_del` links 0..k-1 and fail the
  probe of that master.

**E. Shared group identity and domain switches (S36).**

- int16's `exynos_iommu_ops.device_group` is `generic_device_group` [obs], i.e. one group per master.
  The shared SysMMUs need a custom `device_group` that returns **one group per SysMMU set**:
  - `0x17780000` for MSCL + SMFC (ASTC disabled);
  - `0x178a0000` for MFC + TSMUX (TSMUX disabled, so MFC alone in practice).
- **Domain switches are prohibited while any member is runtime-active.** `attach_dev` with a new domain
  returns -EBUSY if `active_users > 0`.
- With all members idle, a group transition is applied once. If a later member's attach fails, the
  driver **rolls back** by re-attaching the previous domain to the members already switched. The core
  also re-attaches the old domain (`__iommu_group_set_domain_internal`, `iommu.c:2304-2345`), so the
  driver's attach must be idempotent for the old domain.
- Test (MM5): an attempted switch while one member is active must fail cleanly; with all idle it must
  succeed; an injected failure on the second member must leave both on the old domain, translating.

**F. Fence ownership at commit, failed STREAMON, lock order (S37).**

- **Before vb2 commits the QBUF** (buffer not yet on the queued list): every failure is the ioctl path's
  to clean up (put the acquire fence, unreserve the fd, `reserved = -1`). **After commit**, the buffer
  owns both fences.
- **Failed STREAMON:** the driver's `start_streaming` error path returns every buffer it holds,
  including fence-pending ones, with `vb2_buffer_done(…, VB2_BUF_STATE_QUEUED)`, after removing their
  fence callbacks outside the spinlock (next item). Their acquire fences stay attached for a later
  STREAMON. No release fence is signalled.
- **Lock order:** vb2 queue mutex → context spinlock. The fence callback runs under `fence->lock` and
  takes only the context spinlock. So **`dma_fence_remove_callback()` is never called with the context
  spinlock held**: mark CANCELLED under the spinlock, drop it, then remove callbacks and flush the
  worker.
- Tests (MM1, added to the case table):
  - **13:** failed STREAMON with pending fences → buffers back to QUEUED, STREAMON again succeeds and
    completes them.
  - **14:** cancel/signal stress with `CONFIG_PROVE_LOCKING` in the test build → no lockdep report.

**G. Firmware provenance without a PID1 change (S38; replaces 5.3.1 (b)-(c)).**

- **Host proof**, recorded in PROVENANCE, from the **final packed recovery.img**:
  1. extract the ramdisk cpio;
  2. sha256 of `lib/firmware/crownlte-mm/mfc_fw-378f85ce.bin` = `378f85ce…68d4`;
  3. the archive has no `vendor/firmware/crownlte-mm/` and no `lib/firmware/updates*` or
     `lib/firmware/<release>` copy.
- **Built-in firmware is searched before the filesystem** (`firmware_request_builtin`,
  `I/drivers/base/firmware_loader/main.c:824,1436`). So check that the Image's `CONFIG_EXTRA_FIRMWARE`
  does not contain the name. Today it is only `exynos9810_acpm_tmu.fw` [obs].
- **Runtime:** the driver's sha256 check before RISC start (5.3.1 d) is the proof that the loaded bytes
  are the staged ones.
- The container's VENDOR (`/proc/<pid>/root/vendor/firmware`, build-60) cannot hold a `crownlte-mm/`
  path [inf: stock vendor image], and the host proof covers the outer root.

**H. Executable criteria restored and output layout (S39).**

*MM3 (G2D for the composer; branch A):* PASS needs all of:
- no `/dev/g2d` error in the composer log;
- for each scene that exceeds the DPP limits (video + notification shade + keyboard; more than 6 layers;
  rotated YUV), the debugfs G2D job counter increases;
- no "fail to excute compositor";
- no SysMMU fault;
- camera-photographed output matches the GPU-composited reference of the same scene;
- a 30 min soak with counters advancing and 0 errors.

*MM4 (MFC encode):* PASS needs all of:
- the encoder frame counter equals frames submitted;
- surface-input encode (`screenrecord`) shows MSCL CSC jobs or MFC RGB-input jobs in the counters;
- the output decodes on the PC with PSNR ≥ 35 dB vs the captured source;
- bitrate within ±10 % of target;
- no `c2.android.*` or `OMX.google.*` encoder in the session.

*MM5 / MM6:* as 5.4 (MSCL fenced checksum + shared-SysMMU tests incl. E; SMFC JPEG decoded on the PC;
camera thumbnail fallback).

*Plane addressing for MM2 hashing:*
- Each plane's data starts at `m.planes[i].m.fd` mapping + `data_offset` (honour it; never assume 0).
- For the **single-buffer Samsung formats** the chroma base is derived from the 4.9 uAPI macros
  (`K49/include/uapi/linux/videodev2_exynos_media.h:75-80`):
  - **NV12N**: CbCr at `NV12N_Y_SIZE(w,h)` = `ALIGN(w,16)*ALIGN(h,16)+256`;
  - **NV12N_10B**: 8-bit and 2-bit sub-planes per `NV12N_10B_*_SIZE`.
- Rows are read with the driver-reported `bytesperline`, and only the crop is hashed.
- The padding (the +256 and the alignment) is excluded.

*BM12 / 10-bit validation clip (pinned):* one HEVC Main10 conformance bitstream from the JCT-VC suite,
for example `WPP_A_ericsson_MAIN10_2`. Its file name and sha256 are recorded in the pack PROVENANCE
when chosen. The canonical-hash comparison against ffmpeg `p010le` on that clip must pass before any
10-bit result counts [inf: clip choice].

**I. Expected partition opens per ramdisk variant (S40)** [obs `build-71/romram.h`]:

| Variant | BLKROSET/BLKROGET | ro mounts | Extra read-only partition reads |
|---|---|---|---|
| default (build-60, build-71 without T2/modem options) | **all `sd*`** (`:1740-1767`, log `BLKROSET=1 verified on all N sd* nodes`) | SYSTEM, VENDOR, ODM | **PERSISTENT** (FRP) into RAM (`:1842`) |
| `RR_TEE_T2` | **SYSTEM/VENDOR/ODM only** (log `T2 BLKROSET=1 verified on SYSTEM/VENDOR/ODM only; EFS checked separately`, `:1765`) | SYSTEM, VENDOR, ODM | **EFS** into RAM (`:1351-1354`); **no FRP** (`rr_frp_setup` not called, `:1828-1830`) |
| modem builds (M1) | as default | as default | **RADIO** into a read-only loop (`:1454-1458`, `:1532-1536`), plus FRP |

Multimedia packs use the **default** variant. The pack PROVENANCE must name the variant and its
expected log lines.

---

## 6. What happens on 6.12 today without them (Q6)

- **Composer:** creates six G2D MPPs, each failing to open `/dev/g2d`, and keeps running
  (CAP:6988-7040). No runtime G2D error in CAP or CAP2 [obs]. Under heavy scenes, assigning a layer to
  a G2D MPP should log "fail to excute compositor" [inf; GLES retry not disassembled].
- **Codec service:** `vendor.media.omx` starts (pid 571), loads 13 libraries, registers `IOmx/default`
  (CAP:9130-9271); swcodec runs (pid 596, CAP:8538). No crash or restart [obs]. A component instance
  fails in `exynos_v4l2_open_devname` ("no video device found") and MediaCodec moves on to
  `c2.android.*` [inf].
- **Display:** the daily DTB has the DPU SysMMU [obs, 4.1]. Scanout of decoded surfaces is not yet
  proven (5.6).
- **Camera:** separate crash loop (camera doc §3); `libhwjpeg` would fail on `/dev/video12` [obs string].
- **Gralloc:** unaffected [obs].
- **Power:** software decode cost not measured (5.7). The pd-mfc and pd-g2d state is unknown until
  MM0a or the 4.9 boot-log check in 5.9 [inf].

---

## 7. Owner decisions

1. **Secure playback** (Widevine L1, secure MFC nodes, CPP SMCs, secure heaps, TEE): recommend leave
   off. It is advertised in the XML [obs]; actual use and the L3 fallback are unverified [inf]. This is
   an explicit parity decision.
2. **Samsung WFD** (repeater, TSMUX, OTF/WFD encoders): recommend leave off; no consumer in this ROM
   [obs]. The XML advertises the WFD encoders [obs]. Explicit parity decision.
3. **Opt-in V4L2 core patches** (`reserved2`, USE_SYNC, compat) in the daily kernel.
4. **G-MMPD**: the MM0b single-island test, ON branch only (not runnable until opened). FIRST-ON (an
   island found off) stays unavailable until 5.0.2a is established; it then needs a separate
   authorization.
4a. **G-MMPD-FIRST** (new, rev 3): the first 6.12 transition of an island in any pack that enables one of
   its consumers (5.2).
4b. **UFS query guard**: multimedia packs require the `crownlte-ufs-query-guard` Image (Appendix U).
4c. **Trial-vehicle change for MM2**: stage `crownlte-mm/mfc_fw-378f85ce.bin` in the outer RAM root
   (5.3.1); no romram source edits in this research.
5. **G2D**: approve the MM-G normal-world gate; if it fails, accept a composer without G2D.
6. **Shared-SysMMU change** to `exynos-iommu`, a driver the daily display uses.
7. **Read the 4.9 boot-log PD lines** (5.9). Needs a normal reboot of the daily phone if the buffer has
   wrapped.
8. **Long term: OMX vs Codec2** (ROM-side `v4l2_codec2` + mainline-style MFC), outside this kernel plan.

---

## 8. Answers in one place

| Question | Short answer | Where |
|---|---|---|
| Q1 uAPI | Standard ioctls via ARM32 compat-time32 (DQBUF 0xc0445611); Samsung controls, formats, `reserved2`, USE_SYNC; fixed numbers and paths; G2D native 0xc1304d04 and compat 0xc0cc4d04; dma-heap `system` for non-secure | §2 |
| Q2 4.9 drivers | MFC 21.5k + 7.6k, G2D 4.3k, MSCL 5.1k, SMFC 3.1k; ION, iovmm, vb2-ion, pm_qos, BTS, exynos-pd; `mfc_fw.bin`; SMCs: DRM-only for MFC/MSCL, **every task** for G2D on the stock build, DTZPC for PDs | §1.3, §3 |
| Q3 6.12 base | SysMMU 9810 mode (single-owner), daily DPU SysMMU, dma-heaps, CAL PD + DTZPC, devfreq/QoS, clocks; V4L2 off | §4.1 |
| Q4 mainline | not drop-in; `s5p-mfc` v12 = FSD; do not reuse `samsung,mfc-v6` | §4.2 |
| Q5 plan | lifecycle §5.0 (supplier-first probe, failure latch, shared pd-g2d/SysMMU), gates MM0a/MM0b/MM-G, falsifiable stages, pack-level storage proof + Appendix U; 3.7-7.8 months by branch | §5, App. U |
| Q6 today | no crashes; G2D MPPs dead, SW codecs | §6 |

---

## 9. Sources and evidence files

Local, read-only (file:line as cited): K49, DT49, I tree and docs, ICFG, V and S, VABI, RR (RUN-SHEET,
build-60/-71), DAILY and `int16-tools/dtb/*.dtb`, CAP, CAP2, MM, `d0-20261119/config-4.9.gz`,
`PARITY-GAPS.md` §P1.

Evidence written by this research (gekko `/mnt/ssd/mm-research/`):

- `cids.py`, `cids9820.py`: control and ioctl scanners (aarch64 mov/movk) against the 4.9 and 9820 headers.
- `omx-cids.txt`, `omx-cids-union.txt`.
- 64-bit disassemblies: `ion64.dis`, `v4l2.dis`, `acryl64.dis`, `gralloc64.dis`,
  `omx64-AVC.{Decoder,Encoder}.dis`.
- ARM32 Thumb disassemblies (rev 1): `v4l2-32.dis`, `omx32-AVC.Decoder.dis`, `acryl32.dis`,
  `hwjpeg32.dis`.
- `fdtq.py` (rev 1, extended rev 2 for `clock-names`, `bootargs`, `crownlte,*`): minimal FDT reader used
  on DAILY and the int16-sleepu / romram DTBs.
- `cids9820.py` (rev 2 use): resolver against the 9820 header.
- `rev2/`: revision 2 splice inputs and `rev1.md` (the revision 1 text); `rev3/`: revision 3 splice
  inputs and `rev2.md`.
- `g2dsz.c`: G2D uAPI struct sizes.
- `slsi/`: sparse clone of `Stricted/android_hardware_samsung_slsi-linaro_exynos` @7afcc40.
- `ref9820/`: three headers from `LineageOS/android_kernel_samsung_exynos9820` lineage-23.0.

Web: https://github.com/LineageOS/android_kernel_samsung_exynos9820 (listing and headers, 2026-11-19);
https://github.com/Stricted/android_hardware_samsung_slsi-linaro_exynos.

---

## 10. Revision 1 (response to GPT-6.2-Sol R1, CHANGES S1-S10)

All of Sol's cited evidence was re-checked on gekko before adopting it. Every citation matched. Two of my
own original claims were wrong (S5 control names, S8 daily DTB).

| S | Verdict | What changed (sections) | Evidence I checked |
|---|---|---|---|
| S1 | adopted | MM0 split into **MM0a** (PMU-only, on/off/indeterminate, no genpd, SMC, clock, SysMMU or IP access) and **MM0b** (separate gate G-MMPD, with evidence that the island is released). Added the 4.9 read-only survey (5.9): no raw register path (`CONFIG_DEVMEM` off); boot-log `cal_pd_status` print and `pm_genpd_summary` as proxies, exact commands given | `flexpmu…h:409,472,749,808` (G2D/MFC STATUS 0x403c/0x406c, mask 0xf); `pmdomain/core.c:1278-1297` (`genpd_power_off_unused` at `late_initcall_sync`); 4.9 config; `exynos-pd.c:274-291,460-462`; `domain.c:2042-2048`; `exynos-pd-dbg.c` write handler changes power |
| S2 | adopted | New §5.0: provider on the `power-domains` binding, CAL verify/latch, safe first probe of an island that starts off, SysMMU before DMA, shutdown/unwind order, idle/active suspend, kHz floors incl. MSCL MIF+INT and SMFC INT | `pmucal_local.c:34-55,90-104`; `cal-if.c:265-275`; `exynos-iommu.c:1084-1093` (-ENODEV with island off), `:1320-1340`, `:1933-1941`; `scaler-core.c:592-602`; `smfc.c:1028-1041` |
| S3 | adopted | §5.0.3 shared-ownership design (iommu_group per SysMMU, refcount, fault fan-out, TLB port settings, IOVA windows) + concurrent acceptance test; also noted MFC/TSMUX share 0x178A0000 | DT49 sysmmu@17780000 (8349) + `iommu-domain_mscl_smfc`; `exynos-iommu.c:1574-1579,1988-2002` (single `master`/`owner_node`) |
| S4 | adopted | G2D marked **unverified**, new MM-G gate (pixel result, completion IRQ, translation, repeat after power cycle) before `/dev/g2d` is registered; MFC marked supported by source | `g2d_task.c:28-44,179-197` (enable SMC each task); `g2d_regs.c:37-84` (EL3 push regardless of `secure_layer`, CPP=n direct path); `s5p_mfc_pm.c:49-78` (DRM-only); `s5p_mfc.c:337-353` (CPP-guarded) |
| S5 | adopted; **my control-name mapping was wrong**, corrected | §2.4-2.6 rebuilt on ARM32 sites; corrected the 9820 names (0x992024 PRIORITY, 0x992029 DROP_CONTROL, 0x99206d HDR_USER_SHARED_HANDLE, 0x9920c7 HIERARCHICAL_BITRATE_CTRL; 0x99201e/1f/0x9920b8 unknown); unknown IDs no longer called "optional", only "unchecked return at two sites"; fence rules (never `CAP_IO_MC`, request-fd isolation, -1, cancel, leak) on native, compat-time32 and time64 | ARM32 Thumb disasm: `libexynosv4l2` 0x333c-0x3344 DQBUF 0xc0445611; OMX 0x26850-0x2685e (0x99205f), 0x28ff2-0x28ff6 ('BM12'), 0x29206-0x29222 and 0x292fa-0x29314 (0x99201e/0x99201f by type 10, return ignored), 0x2931a-0x2931c (`reserved2`); `exynos_mfc_media.h:233-234`; `libacryl` 0x9d54-0x9d94 (0x8000, bit 29 → 0x600000), 0xa8f8-0xa922 (`reserved` stored as fence); 6.12 `videodev2.h:511` `V4L2_CAP_IO_MC` |
| S6 | adopted | §2.2 number check after registration; 81:0 noted; §2.4 G2D compat 0xc0cc4d04 required; §5.4 MM6 thumbnail fallback, video13/scaler_ext, camera heap/SELinux | `v4l2-dev.c:995-1008`; `acryl32.dis` 0xb6d0-0xb6dc; `g2d_drv.c:496-509,547-575`; `hwjpeg32.dis` 0xe240-0xe2a2 (`ThumbnailScaler::createInstance`); `libgiantmscl.so` string `/dev/scaler_ext` at 0xd4f; no `scaler_ext` or video13 registration in K49 |
| S7 | adopted | §4.2 narrowed to "not drop-in"; added the `samsung,mfc-v6` binding hazard; format table corrected (NV12MT_16X16 and P010 exist in 6.12; Samsung NV12M_P010 'PM12' separate) | `s5p_mfc.c:1682-1716`; `regs-mfc-v12.h:23-27`; 6.12 `videodev2.h:650,687`; `s5p_mfc_dec.c:32`; `K49/…/videodev2_exynos_media.h:65` |
| S8 | adopted; **my claim was wrong**, corrected | The daily DTB **has** the DPU SysMMU: `/decon_f` `iommus` = three DPU SysMMUs (`okay`). Prerequisite replaced by a scanout-proof criterion (bounce/fault/drop counters) in §5.6; 11.5 ms figure removed as energy evidence; §5.7 measurement method with mA units | **DTB artifact checked:** DAILY sha256 `40b0a1432365ae9a797255d87f365f51d0a02cdf98ce9f4a11a67aabac2dcc23` (= integration-16.md:246), parsed with `fdtq.py`; chain `romram-v23a-int6.dts:19` → `romram-v23a-dpu-iommu.dts:60`; `display-iommu.md:25-30`; `max77705-battery.md:26-29` |
| S9 | adopted per **owner ruling** (no non-flashing launch path) | §5.3 states the guarantee exactly and verifies paths per artefact plus a per-pack readiness check; §5.4 gives every stage falsifiable pass criteria (missing evidence = inconclusive), MM0a/MM0b verdicts, MM1 test queue on native and compat, MM2 readiness gate + FW_STATUS/SYS_INIT_RET + correct instance close, counter/CRC-based acceptance for MM2-MM6 | `RUN-SHEET.md:22` (flash RECOVERY), `:40-44,154` (BLKROSET + SCSI guard), `:89-90` (tmpfs /data 1.5 GiB); `build-60/romram.h:1526`, `build-71/romram.h:1917`; `crownlte,read-only-diagnostic` present in the trial and daily DTBs; `s5p_mfc_ctrl.c:62-127`; `s5p_mfc_cmd.c:89-102` |
| S10 | adopted | §5.6 parity surface (VC-1/VP8/H.263 decode, six encoders), 10-bit/HDR/colour, UHD with concurrent traffic, surface-input encode with MSCL, timeout recovery, BTS/floors in sustained load; §5.2 order (G2D gate early, MSCL before encode/camera); §5.5 schedule 13-20 weeks + JPEG + contingency = 4-6 months; secure and WFD as explicit parity decisions (§7) | MM codec list (`media_codecs.xml`) |

No disagreements. One refinement: in S5, Sol counted "six extra control IDs". With the 9820 header,
four of them resolve to names. Three values (0x99201e, 0x99201f, 0x9920b8) remain unknown to both the
4.9 and 9820 headers.

---

## 11. Revision 2 (response to GPT-6.2-Sol R2, S11-S19, and the R1 items still open)

All R2 evidence was re-checked on gekko and in local captures before adoption. Every citation matched.
No disagreement.

**New facts beyond Sol's text:**

- the ARM32 dynamic-DPB routine also sets 0x992060 (`SET_USER_SHARED_HANDLE`), invisible to the
  immediate scan;
- build-60 already had a working kernel-side `/proc/<pid>/root/vendor/firmware` path; build-71 does not;
- the dSecondsPassed write (Appendix U, U8) is the one query write that 6.12 adds over 4.9.

| Item | Verdict | Change (sections) | Evidence checked |
|---|---|---|---|
| **S11** | adopted | MM0a allowlist of all 16 CAL STATUS/CONFIG offsets (incl. VTS 0x407c/0x4078 and CHUB); early baseline + phase/display-timestamped samples; G2D/MFC stability reported separately; observational (5.4) | `flexpmu_cal_local_exynos9810.h:888-902` (15 local PDs) + CHUB list; STATUS READ offsets extracted; DT49 DCF/DCPOST/DCRD `disabled` |
| **S12** | adopted; MM0b kept **not runnable until G-MMPD** (owner) | MM0b: explicit serialized single-island trigger; provider unpublished until then; live pre-checks of PMU, the pack's DT consumers, bound drivers and `cal_pd_set_smc_id` readback; branches ON (on→off→on→off) and separately authorized FIRST-ON (off→on→off); failure latch replacing "left on" (5.0.1, 5.4) | `core.c` ALWAYS_ON-off → -EINVAL; `core.c:1278-1297` async queue; `platform.c:1399` `dev_pm_domain_attach(dev, true)` |
| **S13** | adopted | 5.0.0 constraint table; 5.0.2 supplier-first probe with a verified genpd reference + PMU STATUS + CAL-restored MUX read-back before the first SysMMU register read; DMA-domain check before master DMA; IRQ mask + `synchronize_irq` before clock/power loss (5.0.3, 5.0.5) | `dd.c:639-657` (dma_configure before probe); `exynos-iommu.c:1967-1975` (of_xlate needs drvdata), `:1164` vs `:1174-1196` (registers before clocks); `clk-exynos9810-composite.c:1519-1520,1553` (HWACG gate no-op) |
| **S14** | adopted | 5.0.3: one pd-g2d genpd with last-user off, per-master quiescence, refcounted shared-SysMMU attach/detach with last-detach disable; ASTC/repeater/TSMUX disabled in trial DTs; unbind/rebind + idle-off + resume test | DT49 phandle 20 consumers (G2D 8334, SMFC 8373, ASTC 8387, scaler 8401, repeater 8634); `exynos-iommu.c:1499-1512,1574-1579,1988-2002` |
| **S15** | adopted | 5.9 rewritten: authorized root shell, quoting, no `adb root`, read-only debugfs mount only if absent, type check, unmount only our mount; labels "early 4.9 CAL observation" vs runtime baseline | `exynos-pd.c:274-291,460-462` (boolean, fixed `on, always` for disabled), `domain.c:1948-2048`, `exynos-pd-dbg.c` write handler |
| **S16** | adopted; **owner's bRefClkFreq finding confirmed on the exact packed DTBs** | 5.3 storage: guard scope, per-pack checklist (Image config, DTB UFS node, ramdisk opens incl. PERSISTENT `O_RDONLY` correction, manifest identity, bootloader PARAM write); **Appendix U**: complete UFS query-write inventory | `ufshcd.c:3079-3095` (SCSI-only guard); DTBs `09d59e45` (r12 packed), `5d2f63d9`, `40b0a143`, `17650d5a`: UFS `clock-names = GATE_UFS_EMBD,UFS_EMBD`, no `ref_clk`/`ref-clk-freq` string; `ufshcd.c:9239-9240,9652-9663,9693`; config `31502178` = r12 (`# SCSI_UFS_BSG is not set`, `# CHR_DEV_SG is not set`); `build-71/romram.h:1174-1271,1842` |
| **S17** | adopted as a **pack requirement** (owner: no romram source edits) | 5.3.1: stage the hash-checked `mfc_fw.bin` in the outer RAM root at `/lib/firmware` (default search path), PID1 hash log, `request_firmware_direct` + hash log in the driver; MM2 readiness uses the pack-specific manifest (153 for build-71) | `main.c:616` (`kernel_read_file_from_path_initns`), `:473-531` (10 custom paths); `build-71/init.c:828-829` (`CLONE_NEWPID\|CLONE_NEWNS`); `build-71/build.log:10` (153/155); romram-v23a-int14 DTB has no `firmware_class.path` (fdtq); build-60 `fw_path_container()` + r7 capture "match" |
| **S18** | adopted | 2.6: acquire-before-run ordering, fd reserve-then-install after successful copyout (core post-copyout hook), abort semantics, request_fd isolation; MM1 cases 2-4 and 6 on all three paths; DPB return check carried into the audit | `v4l2-ioctl.c:3464-3511` (copyout after handler, -EFAULT); ARM32 `0x2685e-0x2686c` (`cmp r1,#0; popne` with -4), `0x26874-0x26886` (0x992060, returns 1 on success) |
| **S19** | adopted; **both schedules published** (owner) | 5.5: branch A 14.5-24 / 15.5-26 weeks, branch B 12.5-20 / 13.5-22 weeks, with contingency 4.3-7.8 / 3.7-6.6 months; MM2 decoded-output hashing over the defined visible NV12M crop vs ffmpeg (bit-exact codecs) or stock 4.9 stdout hashes (others); CRC only as an extra signal (5.4) | arithmetic of the rev 1 table |
| R1-S1 (open) | closed at design level | MM0a/MM0b split final; 4.9 procedure fixed (5.9) | as S11, S12, S15 |
| R1-S2 (open) | closed at design level | supplier-first probe, failure latch, unwind (5.0.1-5.0.5) | as S13 |
| R1-S3 (open) | closed at design level | shared ownership and teardown (5.0.3) | as S14 |
| R1-S5 (open) | closed at design level | end-to-end fence semantics + MM1 matrix (2.6, 5.4) | as S18 |
| R1-S9 (open) | closed at design level | pack-level storage proof + Appendix U + firmware readiness (5.3, 5.3.1) | as S16, S17 |
| R1-S10 (open) | closed at design level | schedules + executable codec verification (5.4, 5.5) | as S19 |

---

## 12. Revision 3 (response to GPT-6.2-Sol R3, S20-S29, and the items still open)

All R3 evidence was re-checked on gekko before adoption. Every citation matched. No disagreement.

Owner rulings applied:

- S24 and the dSecondsPassed uncertainty are fixed in the kernel by branch `crownlte-ufs-query-guard`
  (separate agent). Appendix U now references that guard. It was not present in the repositories I
  checked when this was written.
- MM0b stays not runnable until G-MMPD.

| Item | Verdict | Change (sections) | Evidence checked |
|---|---|---|---|
| **S20** | adopted | 5.0.1: no `pm_genpd_init` or provider at boot in gate-closed DTBs; MM0b uses **no genpd**, only direct checked CAL calls after the owner trigger; validates the branch, **both** PMU fields (CONFIG and STATUS), and the CAL ID/`need_smc` readback before the first call; aborts on partial/inconsistent state; new **G-MMPD-FIRST** for every consumer-enabling pack (5.2) | `core.c:2336` (`gpd_list` add in `pm_genpd_init`), `:1278-1297` (sweep of `gpd_list`), `platform.c:1399` |
| **S21** | adopted | 5.0.2a: FIRST-ON unavailable until cold-start CMU/clock state, a safe island-local read path (incl. CAL's final save), DTZPC restore-without-save behaviour and 4.9 first-on evidence are established; MM0b runs the ON branch only | `pmucal_common.h:50-66` (`need_restore = false`), `pmucal_rae.c:128-179` (set only by a save); save list `flexpmu…h:412-447` reads island CMU/QCH |
| **S22** | adopted | 5.0.1 authoritative latch (`crownlte_pd_usable()`) checked before every SysMMU SFR access, translation change, master MMIO/DMA/IRQ unmask, incl. noirq/system resume; 5.0.2 SysMMU probe order (clocks, `pm_runtime_enable`, resume_and_get, latch, then registers) with exact unwind; defer only on a genuinely pending provider; checked device links; master refuses to bind or expose nodes without every SysMMU and a DMA domain | `core.c:924-958,1180-1185,1387-1388`; `exynos-iommu.c:1164,1174-1196,1265,1937-1941`; `of/device.c:157-164` |
| **S23** | adopted | 5.0.3: membership vs ACTIVE lifetimes, controller mutex + spinlock, per-master checked links, group-wide transitions applied once per group, first/last ACTIVE programming, 32-bit aperture + G2D `dma-window` restored, AXI-ID map verified before attribution (until then fault → all members), real group-transition test (`iommu_groups/<n>/type`), branch-B acceptance with MSCL+SMFC (SMFC m2m moved into MM5) | `platform.c:1464-1469`; `iommu.c:2304-2345`; DT49 `iommu-domain_g2d` `dma-window` |
| **S24** | resolved by the kernel guard (owner) | Appendix U: U7 split (U7a automatic: unreachable; U7b sysfs store: reachable by a root write since `rtt_cap` is read unconditionally; refused by the guard); U8 not scheduled in diagnostic mode | `ufshcd.c:8691` (`rtt_cap` from descriptor), `ufs-sysfs.c:1520-1547` |
| **S25** | adopted | 5.3 + Appendix U: guarantee scoped to **host-issued** persistent writes (device-internal BKOPS/GC/wear-levelling and the POWERDOWN cache flush noted); "partitions not opened" replaced by the actual read-only opens (every `sd*` `O_RDONLY` for BLKROSET/BLKROGET; FRP; EFS/RADIO in variant builds); SSU wording: only POWERDOWN (CDB byte 4 = 0x30) during an opted-in system sleep; SLEEP is never sent | `build-71/romram.h:1025-1031,1174-1273,1351-1354,1454-1458,1532-1536,1767`; `ufshcd.c:3040-3057` |
| **S26** | adopted | 5.3.1: unique relative name `crownlte-mm/mfc_fw-378f85ce.bin` under the outer `/lib/firmware`, absence check of higher-priority copies, driver-side hash refusal before RISC start; stated that neither archive contains the blob | `main.c:473-488,581-616,1094-1116`; DTB bootargs via fdtq (r12/r3 have `/vendor/firmware`, `17650d5a` none); `cpio -it` of build-60/71 archives: no `lib/firmware` |
| **S27** | adopted | 2.6: driver-side fence-pending state with buffers ACTIVE in vb2 terms; single completion owner (callback → worker); already-signalled, error-signalled, cancel-vs-signal race; reserved=-1 before header copyout on a plane-array copyout failure; failure cleanup on every QBUF path. MM1 cases 2-12 | `videobuf2-core.c:1182-1216,1775-1790`; `v4l2-ioctl.c:3464-3511`; libacryl `0xa90e-0xa912` |
| **S28** | adopted | 5.4 MM2: presentation-order pairing, per-plane strides, crop offsets, canonical 16-bit form for P010/PM12/BM12 (BM12 layout validated against ffmpeg first), HDR metadata checked separately; branch B's MM5 independent of G2D. Schedule arithmetic unchanged (Sol confirmed) | — |
| **S29** | adopted | 5.9 snippet in a subshell: stops on mount failure or an unexpected type, reads only after the check, unmounts only its own mount | — |
| R1-S1, R2-S12 | design complete; MM0a ready for read-only implementation (brief: `mm0a-brief.md`); MM0b inert code may be built, not runnable | as S20, S21, S29 | |
| R1-S2, R2-S13 | design complete | as S22 | |
| R1-S3, R2-S14 | design complete | as S23 | |
| R1-S5, R2-S18 | design complete | as S27 | |
| R1-S9, R2-S16, R2-S17 | design complete; the kernel part depends on `crownlte-ufs-query-guard` | as S24-S26 | |
| R1-S10, R2-S19 | design complete | as S28 | |


---

## 13. Revision 4 (response to GPT-6.2-Sol R4, S30-S40)

Sol R4 verified all 32 MM0a offsets against the 6.12 CAL tables and cleared MM0b inert code behind
G-MMPD. All R4 evidence was re-checked before adoption; no disagreement.

| Item | Change | Evidence checked |
|---|---|---|
| **S30** | `mm0a-brief.md` §3.1: the early target lookup is read-only by construction (parse the phandle, check the exynos9810-pmu compatible and the 0x14060000/0x10000 resource, reject clocks/resets/hwlocks, `device_node_to_regmap()`, put both node references). Transitive path documented; forbidden grep extended | `syscon.c:48-157` (`check_res`: `of_clk_get`, `regmap_mmio_attach_clk`, reset deassert), `:168-189`, `:240-251`; `regmap-mmio.c:311-327`; `exynos-pmu.c:331-413` (exynos7-pmu, no data → MMIO syscon); trial-DTB PMU node has only `compatible`/`reg`/`phandle` |
| **S31** | brief §7: runner by CLI `<pack-dir> 470 <READY-only script>`; `romram-capture.ps1` forbidden; held-UFS, heartbeat (`probe_req=0 … container=0`), deadline and runner-success evidence; first run = vehicle check; Image on the query-guard branch, guard self-test replaced by static provenance + held-UFS proof | `run-trial.sh` usage header (CLI and exit codes only); `s1b-r5/ready-capture.ps1` (READY only); int16-sleepu-r7 heartbeat/deadline frames; build-60 deadline 420 s |
| **S32** | brief §6: same-commit reference DTS, extracted packed DTB compared phandle-aware, `/model` asserted separately, survey properties and resolved PMU target checked | `i14check.py:13` (`SKIP = ("/model",)`), `r4check.py` |
| **S33** | brief §5/§8: complete record set, target success/error/retry records, 8 periodic samples (s=0..9), sequenced-frame parsing with de-duplication and per-part loss, PASS/INCONCLUSIVE/FAIL lists, bounded change lines (≤8 per line, ≤144 total), host-computed `stable`, CONFIG mismatch carried to gate evidence, `decon_drv` labelled an unsynchronized snapshot | — |
| **S34** | 5.10 A-C: explicit hold + post-sweep activation with live CONFIG/STATUS for consumer-enabling packs; MM0b's first OFF needs quiesced consumers and a CMU_TOP-verified clock path for CAL's save; trigger ownership: pack-as-authorization (DT property + fixed point), no new PID1 frame | `core.c:1278-1297`; `flexpmu…h:412-447`; RUN-SHEET serial rules (unknown byte disables stages) |
| **S35** | 5.10 D: reference owner, SFR-free bootstrap runtime-PM callbacks, CMU_TOP clock check before the first SFR, teardown IRQ/TLB before clocks/power, partial `device_link_add` unwind | `exynos-iommu.c:1164,1265,1937-1941` |
| **S36** | 5.10 E: custom `device_group` per SysMMU set (0x17780000 MSCL+SMFC; 0x178a0000 MFC+TSMUX); no domain switch while any member is active; rollback on a failed group transition; test | `exynos-iommu.c` `.device_group = generic_device_group`; `iommu.c:2304-2345` |
| **S37** | 5.10 F: pre-commit vs post-commit ownership, failed STREAMON returns buffers QUEUED with fences kept, lock order (never `dma_fence_remove_callback` under the context spinlock), MM1 cases 13-14 | `videobuf2-core.c:1182-1216,1775-1790` |
| **S38** | 5.10 G: host proof from the final packed archive + runtime driver hash; PID1 change dropped; built-in firmware check | `main.c:824,1436` (built-in first); `CONFIG_EXTRA_FIRMWARE="exynos9810_acpm_tmu.fw"` |
| **S39** | 5.10 H: executable MM3/MM4 criteria restored; `data_offset` and NV12N/NV12N_10B chroma bases from the 4.9 uAPI macros, padding excluded; pinned 10-bit validation clip | `videodev2_exynos_media.h:75-80` |
| **S40** | 5.10 I: expected opens per ramdisk variant (default, `RR_TEE_T2`, modem) | `build-71/romram.h:1740-1767,1828-1842,1351-1354,1454-1458,1532-1536` |

**Still open, by design** (no new evidence needed now):

- FIRST-ON prerequisites (5.0.2a);
- the AXI-ID map;
- the full ARM32 OMX control audit (MM1 deliverable);
- the query guard's final allowlist (its own review).

---

## Appendix U. UFS query writes the int16 trial kernel can issue (standalone; reusable for every trial; revision 3)

**Scope.**

- UFS core: `I/drivers/ufs/core/ufshcd.c` + `ufs-sysfs.c` + `ufs-debugfs.c`.
- Host driver: `ufs-exynos9810.c` + `ufs-cal-9810.c`.
- Config: `/mnt/ssd/int16-out/.config` sha256 `31502178e7cbac46…`, identical to the int16-sleepu-r12
  PROVENANCE config.

**DTBs checked with `/mnt/ssd/mm-research/fdtq.py`:**

| DTB | sha256 prefix |
|---|---|
| int16-sleepu r12 | `09d59e45` |
| int16-sleepu r3 | `5d2f63d9` |
| daily int14 | `40b0a143` |
| romram-v23a-int14 | `17650d5a` |

**Device:** Samsung KLUDG4U1EA-B0C1, revision 0002 (int16-sleepu-r7 capture line 2429) [obs]. UFS **2.1**
[inf]; confirm with `cat /sys/bus/platform/devices/11120000.ufs/device_descriptor/specification_version`
(READ_DESC; expect `0x0210`).

**Two guards.**

1. `crownlte,read-only-diagnostic` filters **SCSI** CDBs in `ufshcd_queuecommand()`
   (`ufshcd.c:3079-3095`, `ufshcd-readonly.h`). Query requests bypass it [obs].
2. **New, in progress:** branch `crownlte-ufs-query-guard` (separate agent; not inspected here). In
   diagnostic mode it is an **allowlist of volatile query writes**. Every other query write returns
   **-EPERM before the request is sent**. dSecondsPassed is **not scheduled**. It prints a boot self-test
   line. Each trial pack must show that line. The "with guard" column assumes the allowlist is exactly
   U1-U5 (the reachable volatile writes, all also issued by 4.9); the guard's own review decides the
   final list.

**Opcodes and persistence.** The opcodes are WRITE_DESC 0x2, WRITE_ATTR 0x4, SET_FLAG 0x6, CLEAR_FLAG 0x7
and TOGGLE_FLAG 0x8 (`I/include/ufs/ufs.h:457-463`); **TOGGLE_FLAG has no caller** [obs]. Persistence is
per the UFS 2.1 access properties as I know them [inf]. The exception is bActiveICCLevel, which the
kernel's comment calls volatile (`ufshcd.c:9292-9297`) [obs].

| # | Write | IDN | Site | Gate | Reachable without the query guard | With the query guard (diagnostic mode) | Persistence | 4.9 also? |
|---|---|---|---|---|---|---|---|---|
| U1 | SET_FLAG fDeviceInit | flag 0x01 | `ufshcd_complete_dev_init` 4898 | every full init (probe, reset/restore, resume after link-off) | yes | allowed | volatile | yes |
| U2 | CLEAR_FLAG fBackgroundOpsEn | flag 0x04 | `ufshcd_disable_auto_bkops` 6114 via `ufshcd_force_reset_auto_bkops` 9229; suspend 10090/10128/10153/10222 | every init (host lacks KEEP_AUTO_BKOPS cap) | yes | allowed | volatile | yes |
| U3 | SET_FLAG fBackgroundOpsEn | flag 0x04 | `ufshcd_enable_auto_bkops` 6064 via `ufshcd_bkops_ctrl` (resume 10312), urgent-BKOPS handler 6238 | device reports bBackgroundOpStatus ≥ urgent | conditional | allowed | volatile | yes |
| U4 | WRITE_ATTR wExceptionEventControl | 0x0D | `__ufshcd_write_ee_control` 5978 via `ufshcd_update_ee_control` (mask change); probe 9305 / resume 10315 only with `ee_usr_mask` | init (0 → 0x0004), bkops transitions | yes | allowed | volatile | yes |
| U5 | WRITE_ATTR bActiveICCLevel | 0x03 | `ufshcd_set_active_icc_lvl` 8298 from probe 9299 | every full init | yes | allowed | volatile [obs comment] | yes |
| U6 | WRITE_ATTR bRefClkFreq | 0x0A | `ufshcd_set_dev_ref_clk` 8951 (probe 9239-9240) | `dev_ref_clk_freq` valid only from a `ref_clk` clock (9693) or DT `ref-clk-freq` (9652-9663) | **no** on the four DTBs (no such strings) [obs] | -EPERM | **persistent** | no |
| U7a | WRITE_ATTR bMaxNumOfRTT (automatic) | 0x0C | `ufshcd_set_rtt` 8545 from `ufshcd_device_params_init` 8985 | `wspecversion ≥ 0x400` (8526-8527) | **no** (UFS 2.1) | -EPERM | **persistent** | no |
| **U7b** | WRITE_ATTR bMaxNumOfRTT (**sysfs** `max_number_of_rtt` store) | 0x0C | `ufs-sysfs.c:1547` | a root write with value ≤ `rtt_cap`. **`rtt_cap` is read from the device descriptor for any spec version** (`ufshcd.c:8691`); no spec gate in the store (`ufs-sysfs.c:1520-1535`) | **yes, by a root sysfs write** (no rc or vehicle writes it [obs], but nothing prevents it) | **-EPERM** | **persistent** | no |
| U8 | WRITE_ATTR dSecondsPassed | 0x0F | `ufshcd_update_rtc` 8602 from `ufshcd_rtc_work`, scheduled 10 s after probe (9070) / resume (10301); periodic only with sysfs `rtc_update_ms` | no spec gate; runs if idle, operational, RPM active | yes, one-shot; whether the device accepted it is unknown (no failure line in r7) | **not scheduled** (and -EPERM if reached) | volatile [inf] | no (new in 6.12) |
| U9 | WRITE_ATTR qTimestamp | 0x30 | `ufshcd_set_timestamp_attr` 9017 | spec ≥ 0x400 | no | -EPERM | volatile | no |
| U10 | WriteBooster flags (fWriteBoosterEn, fWBBufferFlushEn, fWBFlushDuringHibernate) | 0x0E/0x0F/0x10 | `ufshcd_configure_wb` 383-388, clock scaling 1457, sysfs `wb_on`/`enable_wb_buf_flush` (321, 392) | spec ≥ 0x310, == 0x220, or SUPPORT_EXTENDED_FEATURES quirk (not in the Samsung fixup, 307-312) | no | -EPERM | volatile | no |
| U11 | temperature/health/device-level/ext-IID EE bits (via U4) | 0x0D | 8472, 8719, 8515, 8493 | spec ≥ 3.0 + TEMP_NOTIF cap / ≥ 4.1 / ≥ 4.1 / ≥ 4.0 | no | allowed only as U4 values within the allowlist | volatile | no |
| U12 | HID writes | HID | `ufs-sysfs.c:1682,1704,1754` | group visible only with `hid_sup` (UFS 4.1) | no | -EPERM | — | no |
| U13 | WRITE_DESC (any descriptor) | — | only via `ufs_bsg` / `ufshcd_exec_raw_upiu_cmd` | `CONFIG_SCSI_UFS_BSG` | **no** (not set) [obs] | -EPERM | **persistent** | — |
| U14 | debugfs `exception_event_mask` (→ U4) | 0x0D | `ufs-debugfs.c:117,138` | root debugfs write | no writer in any pack [inf] | as U4 | volatile | — |

**Not query writes** (host-issued; change volatile device or link state only) [obs sites]:

- DME peer sets (`ufs-cal-9810.c:568` PA_TActivate 0x15A8; power-mode UniPro attributes; Samsung quirk
  tuning, `ufshcd.c:307-312`);
- task-management resets and aborts; hibern8 UIC; the device-reset GPIO;
- **START STOP UNIT:**
  - the guard allows START (`cdb[4] = 1`) and ACTIVE (`0x10`) at any time;
  - **POWERDOWN (`cdb[4] = 0x30`) only while an opted-in system sleep is suspending** (`crownlte_sys_pm`
    and `pm_op_in_progress`, `ufshcd_crownlte_pm_ssu`, `ufshcd.c:3040-3057`);
  - **SLEEP (0x20) is never sent**;
  - SYNCHRONIZE CACHE is completed locally with GOOD and never sent (`ufshcd-readonly.h`).

**Device-internal activity (outside the guarantee).** The device may write its own flash at any time:
background operations / garbage collection, wear levelling, and the internal cache flush that accompanies
POWERDOWN. U2 clears the host's *automatic* BKOPS enable on every boot, exactly as 4.9 does [obs]. The
storage guarantee therefore covers **host-issued** persistent writes only.

**Read-only block opens on the trial path** (with ramdisk build-71) [obs, `build-71/romram.h`]:

- every `sd*` node opened `O_RDONLY` once for BLKROSET/BLKROGET (`:1025-1031,1767`);
- SYSTEM, VENDOR and ODM mounted `ext4 ro,noload`;
- PERSISTENT read into RAM (`:1174-1273`);
- EFS (T2/TEE build) and RADIO (modem builds) read into RAM (`:1351-1354`, `:1454-1458`, `:1532-1536`);
- the kernel's partition-table scan.

**Conclusion.**

- **Without the query guard:** no persistent query write happens automatically on these packs, but
  **U7b (bMaxNumOfRTT, persistent) is reachable by any root sysfs write**. U8 (volatile, new in 6.12) is
  issued once per probe/resume.
- **With `crownlte-ufs-query-guard` in diagnostic mode:** only the volatile allowlist (U1-U5, as also
  issued by 4.9) reaches the device. U6/U7a/U7b/U9/U10/U12/U13 are refused before sending. U8 is not
  scheduled.
- Re-check whenever the Image config, the DTB's UFS node, the ramdisk, or the device changes.
