# Note9 (crownlte) cameras on 6.12: research report

Date: 2026-11-19. Read-only research: no phone access, no changes to any branch or existing file.
Sources: 4.9 tree `/root/crownlte-hid-kernel` (K49), its build output `K49/out` (used to list the files
that are actually compiled), the flattened 4.9 DT `K49/arch/arm64/boot/dts/exynos/exynos9810-crownlte_eur_open_26.dts`
(DT49, 14,722 lines), the 6.12 integration tree `/mnt/ssd/int16` (branch `crownlte-integration-16`, HEAD
40217635d) and its build `/mnt/ssd/int16-out/.config`, the VENDOR.img backup
`backups-20261103/partitions/VENDOR.img` (read with `debugfs -c`, nothing mounted or written), the
existing vendor ABI audit `roadmap/vendor-abi/VENDOR-ABI.md`, and the trial capture
`C:\Users\Patrick\tools\trial-romram-20261104\modem-m0-r8\serial-ready.bin` (CAP). Web sources are listed
in section 7. Inferences are marked **GUESS**.

---

## 0. Summary in plain language

**What the hardware is.** Four camera sensors: rear wide Samsung S5K2L3 (12 MP, dual aperture), rear tele
S5K3M3 (12 MP), front S5K3H1 (8 MP) and the iris sensor S5K5F1 (secure, IR). Each has its own I2C bus.
Around them sit two autofocus drivers (AK737x), an OIS microcontroller, an aperture driver (AK7372), a
SPI flash ROM in the rear module (firmware, calibration), an I2C EEPROM in the front module, and two
small camera PMICs (S2MPB02 and S2MPB03) that power the modules. The S2MPB02 also drives the flash/torch
LED. Images go over four MIPI CSI-2 receivers (CSIS0-3) into the Samsung ISP (FIMC-IS: 3AA, ISP, DCP,
MCSC scaler, VRA face detection, GDC), behind four SysMMUs and three power domains.

**How the 4.9 stack works.** The "ISP firmware" is not firmware for a separate core. `fimc_is_lib.bin`
(3.7 MB) and `fimc_is_rta_2l3_3h1.bin` (2.9 MB) are AArch64 code that the kernel driver copies into a
reserved 8 MB area and runs at EL1 inside the kernel, giving it a table of ~60 kernel callbacks (locks,
timers, IRQs, DMA memory). There is no signature check and no TEE involvement in loading them on this
build (Samsung's RKP hook is compiled out). The kernel itself loads them with `request_firmware` from
`/vendor/firmware`. The driver is huge: about 116,000 lines of C actually compiled plus about 85,000 lines
of headers. The Samsung HAL (32-bit `libexynoscamera3.so`) talks to ~60 fixed-number V4L2 nodes
(`/dev/video101`..`/dev/video225`) with private controls and a 2,300-line metadata struct, and reads
dozens of files under `/sys/class/camera/`.

**Why the provider crashes today.** The HAL always says there are 3 cameras. For camera 0 it reads the
sensor ID from `/sys/class/camera/rear/rear_sensorid`; that file does not exist on 6.12, so the HAL
returns an error, Lineage's provider gives up and drops its module pointer, and a moment later
`notifyDeviceStateChange` uses that null pointer (fault address 0x8). init restarts it every ~5 s.

**Cheap first milestone (recommended).** A small 6.12 kernel driver that only creates the
`/sys/class/camera/{rear,front,flash}` sysfs files with the sensor IDs from the 4.9 DT (2L3=36,
3H1=31, 3M3=33). With that, the HAL should build its static info from its own built-in tables, the
provider should start and stay up, and cameraserver should list the cameras. Opening a camera still
fails (no V4L2 nodes). This is about 150 lines, needs no hardware access at all, and is testable in the
ROM-in-RAM vehicle in one run. The second step is the **torch** (S2MPB02 LED + 2 GPIOs, ~1,200 lines in
4.9), which also gives the Quick Settings flashlight back. "Provider reports 0 cameras" is not reachable
from the kernel side: the HAL hardcodes 3 cameras, so the only way to 0 is to not start the provider
(ROM overlay), which only hides the problem.

**Full camera.** Realistic only by porting Samsung's FIMC-IS2 driver (option a). No mainline or
community driver exists for this ISP, and no 9810 kernel newer than 4.9 has working cameras. Two
useful references turned up: the LineageOS Galaxy S10 (Exynos 9820) kernel is 4.14 and still carries
the same ISP version (`fimc-is-v6_0_0`) and the same 2L3/3M3/3H1 and S2MPB02 flash drivers, and the
Linaro "slsi-linaro" Android BSP publishes the source of the 9810 camera HAL, which documents exactly
what the HAL expects from the kernel. The hardest single problem is found and has a workable answer: the
blobs are absolutely linked to the 4.9 kernel address `0xffffff80fa000000` (11,619 + 602 absolute
pointers), which on a 6.12 kernel with 48-bit VA lies in an unused guard hole, so they can be mapped
there (or relocated). The other big risks are running vendor code that uses FP/SIMD and sleeps inside
the kernel, the 32-bit HAL's private ioctl ABI, and the size of the job: roughly 4-6 months of focused
work to "photos and video work", with the front camera first. Iris needs the secure-camera TEE path and
should be last or dropped.

---

## 1. Hardware inventory (4.9 DT and drivers)

### 1.1 Sensors and modules

| Camera | Sensor (4.9 ID enum) | Sensor I2C (bus, 7-bit addr, speed) | Module node | Lens parts | Cal memory |
|---|---|---|---|---|---|
| Rear wide (pos 0) | S5K2L3 "SAK2L3" = 36 | hsi2c@10860000, 0x10, 1 MHz FM+ (DT49:5734-5766) | `fimc-is_sensor_2l3@20` (DT49:13193-13237), mclk_ch 0, csi 0 | AK737x AF @0x0C, OIS MCU "rumbaS6" @0x24 (ids 0,2), AK7372 aperture @0x4C, all on hsi2c@10870000 (DT49:5768-5814) | rear F-ROM on SPI (`fimc_is_spi_0` on spi@10850000, DT49:7392-7425), `cal_memory=1` |
| Rear tele (pos 2) | S5K3M3 = 33 | hsi2c@10880000, 0x2D (DT49:5816-5846) | `fimc-is_sensor_3m3@5A` (DT49:13239-13279), mclk_ch 0 (shared with wide), csi 2 | AK737x AF @0x0F on hsi2c@10890000 (DT49:5849-5883); shares the OIS MCU | from the rear F-ROM (dual module) |
| Front (pos 1) | S5K3H1 = 31 | hsi2c@108F0000, 0x35 (DT49:6382-6413) | `fimc-is_sensor_3h1@6A` (DT49:13291-13325), mclk_ch 1, csi 1 | AK737x AF @0x0C on hsi2c@10900000 (DT49:6415-6453) | front EEPROM @0x51 same bus (DT49:6449-6452), `cal_memory=2` |
| Iris (pos 3) | S5K5F1 = 306 ("secure") | hsi2c@108D0000, 0x10 (DT49:6280-6323) | `fimc-is-secure@10`, mclk_ch 2, csi 3 (scenario 6 = secure) | IR LED on S2MPB02 | none |

`vender` block in `fimc_is@16290000` (DT49:11134-11191): `rear_sensor_id=36`, `front_sensor_id=31`,
`rear_second_sensor_id=33`, `secure_sensor_id=306`, `max_camera_num=4`, `use_ois`, `check_sensor_vendor`.
Kconfig: `CAMERA_CIS_{2L3,3M3,3H1,5F1}_OBJ`, `CAMERA_ACT_AK737X_OBJ`, `CAMERA_APERTURE_AK7372_OBJ`,
`CAMERA_FLASH_S2MPB02_OBJ`, `CAMERA_PDP`, `SECURE_CAMERA_USE`, `CAMERA_EEPROM_SUPPORT_FRONT`,
`CAMERA_CROWN`, `USE_SIGNED_BINARY` (K49/out/.config).

### 1.2 GPIOs, clocks, pins

- Resets: 2L3 `gpg2-6`, 3M3 `gpg2-7`, 3H1 `gpg2-5`, 5F1 `gpg2-3`; OIS reset `gpg0-6`; iris enable `gpg0-7`
  (phandles 127=gpg2, 77=gpg0; DT49:13205-13300, 6318-6320).
- MCLK pins: `gpc1-4` (rear, shared by 2L3/3M3), `gpc1-5` (front), `gpc1-6` (iris); pinctrl states
  `fimc_is_mclk{0..3}_{in,out,fn}` on pinctrl@10830000 (DT49:3197-3303).
- Torch/flash: torch `gpg2-4`, flash `gpg3-5` (DT49:6715-6740, 13281-13289).
- Clocks (CMU phandle 26): `CIS_CLK0-3` (ids 350-353) and `MUX_CIS_CLK0-3` (322-325) = sensor MCLKs;
  ISPPRE gates 450-460 (CSIS0-3, PDP DMA, 3AA, 3AAM, PDP cores, bus mux); ISPHQ 400-403; ISPLP
  420-429 (MC scaler, ISPLP, VRA, GDC, bus muxes) (DT49:11119, 11558). The same IDs exist in 6.12
  `include/dt-bindings/clock/exynos9810.h:150-196`.

### 1.3 Power rails

S2MPB02 sub-PMIC on hsi2c@10920000 addr 0x59 (DT49:6510-6745, compatible `s2mpb02,s2mpb02mfd`):

| Rail | Name (use) | Voltage |
|---|---|---|
| BUCK2 | VDD_EXT_1P3_PB02 | 1.3 V |
| LDO3 | VDDD_1.05V_SUB (tele core) | 1.0-1.05 V |
| LDO5 | VDDD_1.05V_VT (front core) | 1.0-1.05 V |
| LDO6 | VDDIO_1.8V_VT (front IO) | 1.8 V |
| LDO7 | VDDIO_1.8V_SUB (tele IO) | 1.8 V |
| LDO10 | VDDD_1.8V_OIS | 1.8 V |
| LDO11 | VDDA_2.8V_SUB (tele analog) | 2.8 V |
| LDO12 | VDDAF_2.8V_SUB (tele AF) | 2.8 V |
| LDO13 | VDDA_2.8V_VT (front analog) | 2.8 V |
| LDO14 | VDDAF_COMMON_CAM | 3.3 V |
| LDO15 | VDDD_2.8V_OIS | 2.8 V |
| LDO16 | VDDAF_2.8V_VT (front AF) | 2.8 V |
| torch/flash | `leds-sec1` (flash, 12 = brightness code, timeout 7), `torch-sec1` (torch table 2..9) | |

Not camera but on the same chip: LDO8 HRM_1.8V_AP, LDO17 VDD_GRIP_1P8 (always-on), LDO18
VDD_PROXY_LED_3P3, BUCK1/BB always-on. **Any S2MPB02 driver on 6.12 must leave those alone.**

S2MPB03 on hsi2c@14300000 addr 0x56 (DT49:6951-7037, `samsung,s2mpb03pmic`): LDO1 VDDD_1.0V_CAM
(rear core, 0.975-1.025 V), LDO2 VDDQ_1.1V_CAM, LDO3 VDDIO_1.8V_CAM, LDO4 VDDD_RET_1.0V_CAM (sensor
retention), LDO5 VDDA_2.15V_CAM, LDO6 VDDA_2.95V_CAM, LDO7 VDD_VM_2.8V_OIS.

Main PMIC (S2MPS18) LDO39-41 = VDDD_1.05V_IRIS, VDDA_2.8V_IRIS, VDDIO_1.8V_IRIS (DT49:9137-9165).

Power sequences live in the module drivers, e.g. 2L3:
`K49/drivers/media/platform/exynos/fimc-is2/sensor/module_framework/modules/fimc-is-device-module-2l3.c:293-312`
(reset low, VDDA_2.95V, VDDA_2.15V, VDDD_1.0V at 1.025 V, VDDAF_COMMON, VDDIO_1.8V, VDDQ_1.1V, OIS rails,
then MCLK and reset high). Module files: 2l3 689, 3m3 484, 3h1 409, 5f1 1,114 lines.

### 1.4 SoC blocks

| Block | Address | DT | Notes |
|---|---|---|---|
| CSIS0..3 + CSIS DMA ("fimc_is_sensor") | 0x16230000, 0x16240000, 0x16250000, 0x16260000 | DT49:11549-11642 | csi_ch 0-3; CSIS0 has 8 DMA/VC slots (`dma_ch`, `vc_ch`), SSVC internal channels for PDAF; `samsung,power-domain = pd-isppre`; `iommus = sysmmu@16310000` |
| MIPI D-PHYs | PMU isolation 0x70c/0x710/0x730 | DT49:11504-11547 | `samsung,mipi-phy-m4s4-top` (CSIS0), `-m4s4-mod` (CSIS2), `-m1s2s2` (CSIS1, CSIS3); driver `K49/drivers/phy/phy-exynos8895-mipi.c` (461 lines) |
| PDP0/1 (phase-detect AF) | 0x16270000, 0x16280000 | DT49:11644-11660 | |
| FIMC-IS core (3AA, ISP, DCP, MCSC, VRA, TPU/DIS) | 0x16290000 (+9 more reg ranges, 13 IRQs) | DT49:11109-11483 | `pd-isplp`; `iommus` = all four ISP SysMMUs; DVFS tables (`fimc_is_dvfs`) |
| GDC (camera-pp) | 0x16530000 | DT49:11486-11502 | separate driver `K49/drivers/media/platform/exynos/camera-pp` (5,848 lines) |
| SysMMU ISPPRE "3AAM, 3AA, PDP" | 0x16310000 | DT49:8689-8703 | all four: `samsung,exynos-sysmmu`, `sysmmu,secure-irq`, `secure_base`, `tlb_property` |
| SysMMU ISPLP "GDC, ISPLP, VRA" | 0x16450000 | DT49:8657-8671 | |
| SysMMU MC_SCALER | 0x16470000 | DT49:8673-8687 | |
| SysMMU ISPHQ | 0x16650000 | DT49:8641-8655 | |
| Power domains | pd-isppre@14064048, pd-isphq@14064050 (child of isppre), pd-isplp@14064058 (child of isphq) | DT49:3765-3796 | `cal_id` 0xb1380009/0a/0b, `need_smc` 0x16210204 / 0x16610204 / 0x16410204 (DTZPC save/restore SMC, the same `<block>+0x10204` pattern as G3D 0x17410204) |
| DVFS | devfreq_intcam@17000030 (`dvfs_intcam`), devfreq_cam@17000050 (`dvfs_cam`) + MIF + INT | DT49:9279-9330 | FIMC-IS asks for INT_CAM/CAM/MIF/INT per scenario, e.g. default 690000/690000/2093000/107000 kHz (DT49:11193-11201) |
| ISP thermal | TMU "ISP"@10074000, thermal zone ISP with 8 trips | DT49:10648, 10978 | already stubbed on 6.12 (`samsung,stub-cooling-device`, thermal-isp-0) |

Reserved memory (DT49:75-160): `fimc_is_lib` 0xFF800000, 8 MB, no-map, `kernel_virt = <0xffffff80 0xfa000000>` (= 4.9 `LIB_START`);
ION `camera` heap id 10, 440 MiB reusable, alloc range 0x40000000-0x100000000; `camera_contig` id 12,
4.4 MiB; `secure_camera` id 11 at 0xE1900000, 30 MiB, untouchable. 6.12 already reserves
`fimc-is-lib@ff800000` and `secure-camera@e1900000` as no-map (CAP lines 16, 22).

---

## 2. The 4.9 camera stack

### 2.1 Size

`K49/drivers/media/platform/exynos/fimc-is2`: 713 source files, 555,166 lines in the tree, but only
**111 .c files / 116,096 lines are compiled** for crownlte (from `K49/out/*.o`), plus **161 headers /
84,737 lines** they include (from `.o.cmd`). Split of compiled C: top level 45,874; hardware/ 15,594;
interface/ 8,179; ischain/fimc-is-v6_0_0 8,421; sensor/ 23,555; vendor/mcd 14,473. Supporting code:
`videobuf2-ion.c` 746, `exynos-iovmm.c` 760, `phy-exynos8895-mipi.c` 461, `camera-pp` (GDC) 5,848,
`leds-s2mpb02.c` 1,163, `mfd/s2mpb02-{core,irq}.c` 573, `regulator/s2mpb02-regulator.c` 464,
`regulator/s2mpb03.c` 589. Total realistic port scope: **~125k lines C + ~90k lines headers.**

### 2.2 Firmware blobs

On the phone (VENDOR.img `/firmware`, i.e. `/vendor/firmware`):

| File | Size | What it is |
|---|---|---|
| fimc_is_lib.bin | 3,736,336 | "DDK": AArch64 ISP control library + VRA lib, runs in the kernel at EL1; build string "2019-11-04 15:18:06" |
| fimc_is_rta_2l3_3h1.bin | 2,946,496 | "RTA": 3A algorithms (AE/AWB/AF), also kernel EL1 code; name chosen by sensor combination |
| setfile_2l3.bin / setfile_3m3.bin / setfile_3h1.bin | 3,677,492 / 3,677,492 / 3,383,716 | tuning data |
| ois_fw_dom.bin, ois_fw_sec.bin | 45,060 each | OIS MCU firmware (update only; G-OIS-FW refused) |
| HFD.model.new, HFD.cfg.bin, HFD_PP.bin, HFD_tracker.bin | 671,584 ... | hybrid face detection (userspace/IVA) |
| /vendor/firmware/dual_cal.bin | | read by the HAL (string in libexynoscamera3.so) |

Names: `K49/.../fimc-is2/vendor/mcd/fimc-is-sec-define.h:105-124`, paths
`K49/.../fimc-is2/include/fimc-is-binary.h:18-34` (`/system/vendor/firmware/`, dump path
`/data/vendor/camera/`).

How they are loaded (`K49/.../fimc-is2/interface/fimc-is-interface-library.c:2162-2310`):
1. The kernel driver (not a daemon) calls `fimc_is_vender_request_binary()` (`vendor/mcd/fimc-is-vender.c:1005`)
   which tries the dump path `/data/vendor/camera/` (only if a newer FW was dumped from the module F-ROM,
   `is_dumped_fw_loading_needed`), then `request_firmware` (`fimc-is-binary.c:212`).
2. The region is made RW+NX, the blob is `memcpy`'d to `DDK_LIB_ADDR`, then made RO+X
   (`fimc_is_memory_attribute_nxrw/rox`), and its entry point is called directly:
   `((start_up_func_t)lib_isp)(os_system_funcs)` inside `fpsimd_get()/fpsimd_put()` (line 2296).
3. Addresses (`include/fimc-is-binary.h:80-98`): `LIB_OFFSET = VMALLOC_START + 0xF6000000 - 0x8000000`,
   `LIB_START = LIB_OFFSET + 0x04000000`; VRA 512 KB, DDK 4 MB, RTA 3 MB, heap after. With 4.9's
   `VA_BITS=39` this is `0xffffff80fa000000`.
4. **No signature check on this build.** The only verify hook is `uh_call(UH_APP_RKP, RKP_FIMC_VERIFY)`
   under `CONFIG_UH_RKP`, and `CONFIG_UH` is not set (K49/out/.config). `CONFIG_USE_SIGNED_BINARY` only
   selects `USE_TZ_CONTROLLED_MEM_ATTRIBUTE` (`vendor/mcd/fimc-is-vendor-config.h:18-20`), which only
   changes reload behaviour (code loaded once, data reloaded; `fimc-is-interface-library.c:2504-2548`).
   **No TEE involvement in normal camera use.** TEE/EL3 is used for: the secure (iris) camera
   (`fimc-is-core.c:1295-1300` `SMC_SECCAM_SETENV/INIT`; `fimc-is-device-sensor_v2.c:2124-2269`),
   ISP-internal GIC setup through secure SFR writes (`fimc-is-device-ischain.c:1273-1292`
   `SMC_CMD_REG`), and the power-domain DTZPC SMCs.
5. The blob/kernel ABI is a callback table (`fimc-is-interface-library.c:1899-1964` for the DDK, 1996-2044
   for RTA): log, heap alloc/free, semaphores, mutexes, timers, IRQ register/enable/clear, spinlocks,
   `get_random_int`, task add, usec clock, DMA dva/kva/inv/alloc/free, sleep, FD data. All locks are
   allocated by the kernel side and passed as opaque pointers, so kernel struct layout changes do not
   leak into the blob. The shared data structures (`include/fimc-is-metadata.h` 2,326 lines,
   `interface/*.h` lib structs) must stay bit-identical.

**Measured on the actual blobs (new finding):** both are absolutely linked to the 4.9 VA. Scanning 8-byte
aligned words: `fimc_is_lib.bin` has **11,619** values in `0xffffff80fa00508c..0xffffff80fa3869f0`,
`fimc_is_rta_2l3_3h1.bin` has **602** in `0xffffff80fa49a584..0xffffff80fa74f410`. Neither contains
pointers to kernel text (they only call through the table). No BTI landing pads and no PAC
instructions; the DDK writes x18 (~1,200 instructions), so **Shadow Call Stack must stay off**.

### 2.3 Pipeline and V4L2 layout the HAL expects

- Video nodes are `EXYNOS_VIDEONODE_FIMC_IS (100) + enum` (`K49/include/video/videonode.h:27`,
  `fimc-is2/fimc-is-video.h:103-180`), named `exynos-fimc-is-<x>`: video101-106 sensors ss0-5, 107 BNS,
  109 pre, 110-112 3AA0 (s/c/p), 120-122 3AA1, 130-132 ISP0, 140-142 ISP1, 150-157 DCP, 158/159 SCC/SCP,
  160/161 MCSC inputs, 170-175 MCSC outputs m0p-m5p, 180 VRA, 190-193 DIS, 210-225 sensor virtual
  channels ss0vc0..ss3vc3. Plus `/dev/v4l-subdev*` and `/dev/media0-2` (VENDOR-ABI.md:269).
  `libexynosv4l2.so` opens them **by number** and checks `/sys/class/video4linux/video%d/name`.
- ioctls: standard V4L2 mplane (`video_ioctl2`), `VIDIOC_S_INPUT` with a packed word (stream bits 24-25,
  position 16-23, video index 8-15, leader 0-3; `fimc-is-video.h:42-77`), `S_CTRL`/`S/G_EXT_CTRLS` with
  83 private CIDs (`K49/include/uapi/linux/videodev2_exynos_camera.h`), `VIDIOC_S/G_STROBE` ('V' 83/84),
  and a metadata plane carrying `struct camera2_shot_ext` (`include/fimc-is-metadata.h`). The HAL is
  **32-bit** (`/vendor/lib/libexynoscamera3.so`, 1,568,336 bytes, used by
  `android.hardware.camera.provider-service_32.samsung`), so every private payload goes through the
  compat path.
- Buffers: the HAL allocates from ION heap 10 `camera` via `libion_exynos.so` (which on 6.12 prefers
  `/dev/dma_heap/camera`) and queues dma-buf fds. Driver side memops is Samsung's `videobuf2-ion`
  (`fimc-is-mem.c:47-94`), which maps through `exynos-iovmm` onto the ISP SysMMUs.
- sysfs: `/sys/class/camera/{rear,front,ois,flash,secure}/*` (class created in
  `vendor/mcd/fimc-is-sysfs.c:3239-3573`), plus `/sys/class/camera/flash/rear_flash` from
  `K49/drivers/leds/leds-s2mpb02.c:718-1127`. SELinux: `/sys/devices/virtual/camera(/.*)` =
  `sysfs_camera`, `flash/rear_flash` and `rear/ssrm_camera_info` = `sysfs_camera_writable`. Vendor init
  chowns about 60 of these files (`V:/etc/init/init.samsungexynos9810.rc:325-382`).
- Power: CSIS on pd-isppre; FIMC-IS core and GDC on pd-isplp (which needs isphq and isppre on). DVFS via
  PM QoS for INT_CAM, CAM, MIF, INT, plus a CPU hotplug hint (`*_hpg`).

### 2.4 Userspace camera stack in this Lineage build

`/vendor/bin/hw/android.hardware.camera.provider-service_32.samsung` (129,796 B; Lineage's
`hardware/samsung` AIDL provider wrapping a legacy `camera_module_t`) loads
`/vendor/lib/hw/camera.exynos9810.so` (46,188 B) -> `libexynoscamera3.so`. Other pieces:
`camera.device-impl.samsung.so`, `libsensorlistener.so`, `libOpenCv.camera.samsung.so`. rc:
`service vendor.camera.provider ... user cameraserver group audio camera input drmrpc usb`.

---

## 3. What the provider needs to start (from CAP)

Sequence, repeated every ~5 s (CAP lines 9346-9671 first instance, 106690-106818 later):

```
ExynosCameraInterface: HAL_init in/out
ExynosCameraInterface: init_func: module init file open fail        (non-fatal)
ExynosCameraInterface: HAL_getNumberOfCameras: Number of cameras(3)
CamPrvdr: Loaded "Exynos Camera HAL3" camera module
ExynosCameraMetadataConverter: constructStaticInfo: ID(0)
SecCameraUtil: getSensorIdFromFile[768]: failed to open sysfs entry
ExynosCameraSensorInfoBase: getSensorId: invalid sensor ID -1
ExynosCameraSensorInfo: Unknown sensor, Return NULL
ExynosCameraInterface: HAL_getCameraInfo[558]: static information is NULL
CamPrvdr: initCamera: Camera info query failed!
CamPrvdr: notifyDeviceStateChange: New device state: 0x0
libc: Fatal signal 11 (SIGSEGV), code 1 (SEGV_MAPERR), fault addr 0x8 ... (binder:2828_2)
```

No tombstone (crash_dump32 could not ptrace), but the sequence matches the legacy provider logic that
the strings in the binary confirm (`%s: Camera info query failed!`, `CameraModule::notifyDeviceStateChange`):
on a `getCameraInfo` failure the provider clears its `CameraModule` and returns, then
`notifyDeviceStateChange` dereferences the cleared module (offset 8 on 32-bit). **GUESS (high
confidence)**; a disassembly check is cheap if needed.

What it probes before the crash: only `/sys/class/camera/rear/rear_sensorid` (via `getSensorIdFromFile`).
The "init file" is `camera.exynos9810.so`'s init sysfs read (it references
`/sys/class/camera/rear/fw_update`), and failing it is tolerated. No `/dev/video*` is opened before the
crash. Other sysfs paths in the libraries, used later: `{rear,rear2,rear3,front,front2}_sensorid`,
`*_camfw`, `*_mtf_exif`, `*_sensorid_exif`, `rear_awb_master/module`, `ssrm_camera_info`,
`ois/ois_exif`, `secure/secure_sensorid`, `flash/{rear_flash,rear_flash2,rear_flash3,front_flash}`,
`/sys/kernel/mm/vmscan/mem_boost_mode`. The kernel 4.9 format is `"%d\n"` of the sensor ID
(`fimc-is-sysfs.c:210-230`); note the 4.9 show handler also triggers an F-ROM read
(`fimc_is_sec_run_fw_sel`), which a stub does not need.

**Cheap milestones:**
- "Provider starts, 0 cameras": not available from the kernel; the HAL hardcodes 3. Only a vendor-side
  change (provider fix, or the ROM overlay `EMPTY rc` trick) gives 0.
- "Provider starts, cameras listed, open fails" (**M0**): sysfs stub with `rear_sensorid=36`,
  `front_sensorid=31`, `rear2_sensorid=33` (and an empty `rear_camfw` etc.). Which ID file camera 2
  reads is **GUESS** (`rear2_sensorid` per the string list); M0's log will show it.
- "Torch only" (**M1**): add the S2MPB02 torch behind `/sys/class/camera/flash/rear_flash`. The provider
  requires torch support for module 2.4 (`%s: Module 2.4 device must support set torch API!`) and
  `camera.exynos9810.so` writes `rear_flash`. Torch needs no ISP, no CSIS, no blobs.

---

## 4. Porting options

### 4a. Port vendor FIMC-IS2 to 6.12

Scope ~125k C lines + ~90k header lines (section 2.1). API breaks counted in the compiled files:

| Area | 4.9 uses | 6.12 replacement |
|---|---|---|
| ION (`ion_alloc`, `exynos_ion`, `ion_iovmm`, vb2-ion) | 21 + vb2-ion (746) | dma-buf heaps (`/dev/dma_heap/camera` as a CMA heap for userspace; in-kernel allocs via `dma_alloc_*` or the GKI `dma_heap_buffer_alloc` export); vb2 memops written on `vb2_dma_sg`/dma-buf attach. The old ION port (f341b80c4, d78e91127) is on `crownlte-graphics-port`, **not in int16**; VENDOR-ABI says legacy ION is not needed |
| exynos-iovmm | 8 | standard IOMMU DMA API on the 4 ISP SysMMUs (int16 `exynos-iommu.c` already has `samsung,exynos9810-sysmmu`, tested on DPU) |
| PM QoS classes (INT_CAM/CAM/MIF/INT) | 42 | int16 has MIF/INT devfreq and `exynos9810-legacy-qos.c`; **CAM and INTCAM devfreq do not exist yet** |
| `set_fs/get_fs` | 80 | gone on arm64 since 5.11: `kernel_read_file`, `request_firmware` |
| `filp_open/vfs_read` (cal dumps, setfiles, sdcard paths) | 50 | `request_firmware`; drop the /data dump paths |
| `do_gettimeofday`, `struct timeval` | 203 | ktime/timespec64 |
| `setup_timer`/`init_timer` | 9 | `timer_setup` |
| `fpsimd_get/put` (Samsung API) | 33 | `kernel_neon_begin/end`; 6.8+ allows preemption in kernel-mode NEON but the blob calls sleeping callbacks (mutex, sema, sleep) inside: **must be verified** |
| V4L2 / vb2 | 633 subdev/registration + 434 vb2 refs | `device_caps` mandatory, `VFL_TYPE_VIDEO`, vb2 memops signature changes, `wait_prepare/finish` removal path, subdev state API; `vidioc_s_ctrl/g_ctrl/queryctrl` still exist in 6.12 (`int16/include/media/v4l2-ioctl.h:464-470`) |
| 32-bit compat for private ioctls | | `v4l2-compat-ioctl32` was rewritten in 5.10; the 4.9 file has no Samsung changes, so check every private CID with a pointer payload |
| legacy GPIO numbers, `of_get_named_gpio` | many | gpiod |
| `exynos_smc` (SFR writes, secure cam) | 14 | int16 already has `exynos_smc`/`exynos_smc_readsfr` (`drivers/soc/samsung/exynos9810-cal-smc.c`) |
| PDs with `cal_id`/`need_smc` | DT | same pattern as the G3D PD work (`Documentation/crownlte/g3d-power-domain.md`); 3 new domains |
| CMU clocks | DT ids | int16 `clk-exynos9810-legacy.c` has ISP gates (25 hits) and `cal-if/exynos9810` has the IS vclk tables |
| Blob at fixed VA | `kernel_virt`, `VMALLOC_START` math | see below |

**The fixed-address problem.** 6.12 int16 runs `VA_BITS=48`. In that layout the 4.9 address
`0xffffff80fa000000` is in the 2 TB guard region above vmemmap (`fffffe0000000000-ffffffffffffffff`
per arm64 `memory.rst`), so nothing else uses it. Two ways:
1. Map the 8 MB reserved region (PA 0xFF800000) at VA `0xffffff80fa000000` (the DT `kernel_virt`) with a
   small arch helper around arm64 `create_pgd_mapping(&init_mm, ...)` (the generic `ioremap_page_range`
   forces NX, so it cannot be used for code). Keeps the blobs byte-identical. **Preferred.**
2. Rebase: add a delta to every qword in the window (12,221 found) and load into an `execmem` region.
   Fails silently if the blob builds any address with MOVZ/MOVK; needs a disassembly scan first.

Hardening that must stay off or be worked around: SCS (x18), kCFI (indirect calls into the blob have no
type hash; mark call sites `__nocfi`), BTI on those pages. Current int16 config has none of
`CFI_CLANG`, `SHADOW_CALL_STACK`, `ARM64_BTI_KERNEL`, `ARM64_PTR_AUTH_KERNEL`, `RANDOMIZE_BASE`, `KASAN`.
`get_random_int` in the table becomes `get_random_u32`.

Effort: **XL**, roughly 4-6 engineer-months to rear+front photo/preview/video with the Samsung HAL,
with large uncertainty in the blob bring-up and the HAL ABI. Most code can be ported mechanically
(the driver is self-contained), but each subsystem needs on-phone bring-up.

**Better porting bases than the 4.9 tree** (web research, section 7; not yet checked file by file):
- LineageOS `android_kernel_samsung_exynos9820` (S10, **Linux 4.14.356**, lineage-24.0, active) still
  ships `drivers/media/platform/exynos/fimc-is2/` **including `ischain/fimc-is-v6_0_0`**, the 2L3, 3M3 and
  3H1 CIS drivers and `fimc-is-flash-s2mpb02.c`. Five kernel versions closer, same ISP version.
- LineageOS `android_kernel_samsung_s5e9925` (Exynos 2200, **5.10.260**) has the renamed
  `drivers/media/platform/exynos/camera/` (`is-*`, `pablo-*`) for ISP v8-v10: not usable directly
  (different ISP), but it shows how Samsung itself moved this driver family to GKI-era vb2, IOMMU and
  dma-buf APIs. Exynos 990 (4.19, `camera/`, v7/v8) and Exynos 2100 (5.4, v8/v9) trees exist too.
- `Stricted/android_hardware_samsung_slsi-linaro_exynos` (Linaro E850-96 Android 10 BSP) contains the
  **source of `libcamera3` for 9810** plus `fimc-is-metadata.h` and `videodev2_exynos_camera.h`. That is
  the authoritative description of what `libexynoscamera3.so` needs from the kernel (node numbers,
  private CIDs, metadata layout) and removes most of the guesswork in risk 2.

### 4b. Mainline / upstream Exynos camera support

Nothing usable for the ISP. From the web research:
- Mainline `drivers/media/platform/samsung/` has only exynos4-is (Exynos4210/4212 FIMC-IS with its own
  Cortex-A5 firmware, a different design), exynos-gsc, s3c-camif, s5p-g2d/jpeg/mfc. No CSIS/ISP driver
  for 9810/9820/990/850/2100 or gs101 (Google's Pixel 6 camera stack is the non-V4L2 LWIS, downstream).
- Mainline 9810 exists only as a minimal `exynos9810.dtsi` + `exynos9810-starlte.dts` (Markuss Broks,
  landed in 6.14): simple framebuffer and buttons, no crownlte DTS, no clock driver.
- Tesla FSD CSIS v4.3 series (v3, 2025-08-28, not merged) extends `imx-mipi-csis.c`; 9810 is CSIS v5.1.
  At most a register reference.
- Sensors: no mainline driver for S5K2L3, S5K3M3, S5K3H1, S5K5F1. Mainline s5k3m5 (Linaro, Dec 2025)
  is a modern template for a 3M3-family sensor.
- PMIC/flash: no S2MPB02, S2MPB03 or S2MPS18 driver upstream. `drivers/leds/flash/leds-s2m-flash.c`
  (S2MU005, merged May 2026) is a good model for an S2MPB02 torch on the standard LED flash class, but
  the Samsung HAL wants the custom `/sys/class/camera/flash/rear_flash` file, so M1 still needs that.

A blob-free alternative does exist in principle: a new upstream-style driver for CSIS v5.1 + D-PHY + a
sensor (the same pieces as M3) that delivers RAW10 to memory, with libcamera's software ISP and the
libcamera Android HAL instead of Samsung's HAL. Quality would be far below the Samsung pipeline (no
hardware 3A/denoise/scaler, no PDAF/OIS tuning), and it means replacing the vendor HAL. Keep it as a
fallback if M4 (blobs) fails; M3 is shared by both paths.

### 4c. Community ports of Exynos 9810 cameras to newer kernels

None found with working cameras. Every active 9810 kernel checked is 4.9.x (Lineage/ExyHyperBrick
4.9.337, Exynos9810-LTS, ELS, Apollo; Note10 Lite N770F is 4.9.219). postmarketOS starlte/crownlte use
downstream 4.9 (4.9.299 / 4.9.218) with no camera listed as working. One WIP:
`krazey/android_kernel_samsung_exynos9810` merged the vendor tree up to 4.10/4.11 keeping `fimc-is2`
(branch `android-4.11-u-wip`, Feb 2026), camera status unknown; low value. No Samsung-made 9810 kernel
above 4.9. Note: official LineageOS for 9810 stopped at lineage-20 with the HIDL
`camera.provider@2.5-service`; this build's AIDL `provider-service_32.samsung` is the newer
`hardware/samsung` wrapper around the same `camera.exynos9810.so` blob.

---

## 5. Staged plan (each step testable in the ROM-in-RAM vehicle)

Rules carried over from the project: camera PMIC, flash and iris LED are owner gates (G-CAMPMIC,
G-FLASH, G-IRIS-LED in `int16/Documentation/crownlte/hardware-survey.md:24`); OIS firmware update is
refused (G-OIS-FW). Never write the rear F-ROM or front EEPROM (4.9 has write paths: `fw_update`,
`fimc_is_sec_write_fw_to_from`). The 4.9 driver also writes `/data/vendor/camera/*` dumps; drop that.

| # | Milestone | Kernel work | On-phone test (ROM-in-RAM) | Effort | Gate |
|---|---|---|---|---|---|
| M0 | Provider stays up, cameras listed | new `crownlte-camera-sysfs` (~150 lines): class `camera`, devices `rear`, `front`, `flash`, `secure` with no parent (lands in `/sys/devices/virtual/camera`, matching SELinux); `*_sensorid` from DT (36/31/33/306), empty `*_camfw`; nothing touches hardware | logcat: no `Camera info query failed`, no SIGSEGV of `vendor.camera.provider` for the whole run; `dumpsys media.camera` lists devices; note which sysfs files the HAL reads next (add `pr_info` on each show) | **S**, 1-2 days | none |
| M1 | Torch | S2MPB02 MFD + LED (torch mode only; flash strobe disabled), hsi2c@10920000 + pinctrl, `torch-gpio` gpg2-4, `flash-gpio` gpg3-5 held low; `rear_flash` store maps 0/1/levels to the 4.9 torch table; leave LDO8/17/18 and the bucks untouched | `echo 1 > /sys/class/camera/flash/rear_flash` from PID1 for 2 s (camera video confirms the LED), then via Quick Settings tile | **S-M**, 1 week | G-FLASH, G-CAMPMIC |
| M2 | Sensor power + ID | S2MPB02 LDOs + S2MPB03 regulators, MCLK (CIS_CLK*), reset GPIOs, the 8 camera I2C buses; port only the 4.9 power sequences; read sensor chip ID registers, AF/OIS IDs, front EEPROM header (read-only), rear F-ROM header over SPI (read-only); power off after | serial lines "2L3 id=..., 3M3 id=..., 3H1 id=..." match 4.9; rails back to 0 (PMIC readback); stub IDs in M0 replaced by real ones | **M**, 1-2 weeks | G-CAMPMIC |
| M3 | Raw frames from the front camera | pd-isppre (CAL + DTZPC SMC like G3D), D-PHY (port 461-line `phy-exynos8895-mipi.c`), CSIS v5.1 + CSIS DMA write (`sensor/csi2/fimc-is-hw-csi-v5_1.c` 1,025 lines), 3H1 init tables from `cis-3h1.c`; SysMMU 0x16310000 or bypass | one RAW10 frame from 3H1: frame-end IRQ count, non-constant checksum, histogram over serial; no blob involved | **L**, 3-5 weeks | - |
| M4 | DDK/RTA blobs run | map 0xFF800000 at the 4.9 VA (section 4a), callback table, kernel-mode NEON wrapper, pd-isphq/isplp, the other 3 SysMMUs, ISP GIC SMC writes, CAM/INTCAM devfreq | "DDK revision/date" lines from the blob, start_up returns, clean shutdown; repeat load/unload 10x | **L-XL**, 4-8 weeks | - |
| M5 | HAL preview, front | port the V4L2 node set (video101-225), vb2 on dma-buf, `/dev/dma_heap/camera` CMA heap (440 MiB as in 4.9), 32-bit compat for private ioctls, metadata plane | Camera app front preview + photo; frames recorded with the external camera | **XL**, 6-10 weeks | - |
| M6 | Rear wide, tele, AF, OIS, PDAF, aperture, flash strobe, DCP (dual), video | rest of the sensor/actuator/OIS/aperture/PDP code, flash in capture | each feature on its own trial | **L** | G-FLASH |
| M7 | Iris | secure camera (ION secure heap 11, `SMC_SECCAM_*`, TEE), IR LED | only with the TEE plan; Lineage has no iris HAL | XL | G-IRIS-LED, TEE rules; **recommend skip** |

**Reuse from int16:** `exynos-iommu.c` with the 9810 SysMMU mode (DPU-tested); `exynos9810-cal-smc.c`
SMC helpers; CAL-IF exynos9810 vclk/qch tables that include ISPPRE/ISPHQ/ISPLP; the G3D power-domain
pattern (ACPM reg + DTZPC SMC, DT-gated, default off); `clk-exynos9810-legacy.c` ISP gates; MIF/INT
devfreq and `exynos9810-legacy-qos.c`; `dma-buf heaps` system + CMA (`CONFIG_DMABUF_HEAPS_CMA=y`);
`CONFIG_I2C_EXYNOS5=y`, `CONFIG_SPI_S3C64XX=y`; `firmware_class.path=/vendor/firmware` (sleep r3 fix);
`CONFIG_FW_LOADER_USER_HELPER=y`; the existing `fimc-is-lib@ff800000` / `secure-camera@e1900000` no-map
reservations; the ISP stub cooling device. **Missing today:** `CONFIG_MEDIA_SUPPORT`/`VIDEO_DEV`/vb2 are
off in `/mnt/ssd/int16-out/.config`; no camera I2C buses or S2MPB02/S2MPB03 nodes in the 6.12 DT; no
LED class; no CAM/INTCAM devfreq; no ISP power domains.

### Main risks

1. **Blob coupling.** Absolute VA (solvable, section 4a); kernel-mode FP/SIMD with sleeping callbacks;
   hidden assumptions in shared structs; blob bugs show up as kernel crashes (EL1 code). Mitigation:
   bring the blob up alone (M4) before any HAL use; keep struct headers byte-identical; ramoops on.
2. **HAL ABI.** 32-bit HAL, ~60 fixed video numbers, 83 private CIDs, a 2,326-line metadata struct, many
   sysfs files. Any mismatch is a HAL crash or a silent hang. Mitigation: diff ioctl traces against 4.9
   (strace the provider on the stock 4.9 kernel when the phone is free; read-only), and read the
   published 9810 `libcamera3` source (Stricted/android_hardware_samsung_slsi-linaro_exynos).
3. **TEE/EL3.** Normal camera needs only the DTZPC/SFR SMCs (already used on 6.12 for G3D/DPU). Secure
   camera (iris) needs the TEE; keep it out.
4. **Hardware safety.** Flash LED current and IR LED are real risks (heat, eye safety); keep strobe
   off until M6, torch at the 4.9 table values, never touch OIS firmware or module ROM writes.
5. **Size/maintenance.** 200k+ lines of vendor code in a daily-driver kernel; build it as one
   DT-gated block so a camera bug cannot block boot.

---

## 6. Recommended first milestone

**M0: a sysfs-only camera stub** (no hardware access), then **M1 torch**. M0 removes the 5-second
crash loop (CPU, logs, battery on a daily driver), shows exactly which further sysfs files the HAL
reads, and is a one-run ROM-in-RAM test. M1 restores the flashlight, the most-used camera-adjacent
feature, using only the S2MPB02 and two GPIOs.

---

## 7. Sources

Local (file:line as cited above): K49 DT and drivers; `int16` tree and `.config`; VENDOR.img via
`debugfs -c`; `roadmap/vendor-abi/VENDOR-ABI.md:36-47,141,161,265-274`; CAP serial capture.

Web (gathered 2026-11-19 by a research sub-agent from search results, fetched pages and the GitHub API;
the postmarketOS wiki/GitLab sat behind a bot check, so those items come from search snippets and the
gitlab.com mirror; nothing below was re-verified file by file):
- LineageOS 9810 kernel: https://github.com/LineageOS/android_kernel_samsung_exynos9810
- LineageOS 9820 kernel (4.14, fimc-is-v6_0_0): https://github.com/LineageOS/android_kernel_samsung_exynos9820
- LineageOS Exynos 2200 kernel (5.10): https://github.com/LineageOS/android_kernel_samsung_s5e9925
- Exynos 990 (4.19): ExtremeXT/android_kernel_samsung_exynos990; Exynos 2100 (5.4): exy2100/android_kernel_samsung_universal2100
- 9810 HAL source (Linaro slsi BSP): https://github.com/Stricted/android_hardware_samsung_slsi-linaro_exynos
- LineageOS 9810 device trees: https://github.com/LineageOS/android_device_samsung_exynos9810-common,
  https://github.com/LineageOS/android_device_samsung_crownlte,
  https://github.com/LineageOS/android_device_samsung_universal9810-common
- Mainline 9810 DT: https://lkml.iu.edu/hypermail/linux/kernel/2410.3/04225.html,
  https://lists.infradead.org/pipermail/linux-arm-kernel/2024-December/988471.html,
  https://lkml.rescloud.iu.edu/2412.2/08533.html; status thread https://spinics.net/lists/linux-samsung-soc/msg90877.html
- FSD CSIS: https://lists.infradead.org/pipermail/linux-arm-kernel/2025-August/1056583.html,
  https://lists.infradead.org/pipermail/linux-arm-kernel/2025-August/1052977.html,
  https://patchew.org/linux/cover.1668963790.git.sathya@samsung.com
- gs101 upstream: https://phoronix.com/news/Linux-6.8-GS101-SoC-Pixel-6; LWIS:
  https://android.googlesource.com/kernel/google-modules/lwis/+/ac7a0109bb351cdd29ba4f698c8d46589e986980/platform/
- Exynos 850 board support: https://lists.infradead.org/pipermail/linux-arm-kernel/2021-December/705119.html
- Mainline Samsung sensors (s5k3m5 etc.): https://mail-archive.com/linuxtv-commits@linuxtv.org/msg48354.html
- postmarketOS: https://wiki.postmarketos.org/wiki/Samsung_Galaxy_Note_9_(Exynos)_(samsung-crownlte),
  https://wiki.postmarketos.org/wiki/Samsung_Galaxy_S9%2B_(samsung-star2lte),
  https://gitlab.postmarketos.org/postmarketOS/pmaports/-/merge_requests/2959
- 9810 4.9 kernels: https://www.github.com/exynos-linux-stable; WIP 4.11: krazey/android_kernel_samsung_exynos9810
- S2M flash template: https://kernelsources.org/source/xref/linux/drivers/leds/flash/leds-s2m-flash.c;
  MAX77705 RGB LED: https://lkml.iu.edu/hypermail/linux/kernel/2410.0/08595.html
