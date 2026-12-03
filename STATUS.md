# Status (2026-12-03)

What has run on the phone with the 6.12 kernel. The docs in `docs/` and the kernel's
`Documentation/crownlte/` are dated snapshots, so this file wins wherever they disagree.

## Works on hardware

| Area | Notes |
|---|---|
| Boot, 8 CPUs, UFS, USB | serial log and ADB over USB; UFS has only been used read-only so far |
| LineageOS 23 userspace | boots from RAM to `boot_completed` and the setup wizard (RAM `/data`) |
| Display | DPU composition through the SysMMU, brightness, screen off/on and wake after an Android blank |
| GPU (Mali-G72) | driver, power domain and DVFS; the Android UI renders on it |
| Touch | sec_ts Y771, low-power wake mode |
| Wi-Fi | BCM4361; Android scans 2.4 and 5 GHz |
| Bluetooth | works in Android |
| NFC | chip self-test and tag reads (firmware bootloader mode behind an owner gate) |
| Sensors | sensor hub firmware boots, the sensors report data |
| CPU performance | cpufreq, EAS, thermal, MIF/INT devfreq; CPU speed matches or beats 4.9 |
| CPU idle | big-core C2 (82-87% residency) |
| Sleep | s2idle suspend and resume with RTC wake (branch `crownlte-sleep`) |
| Battery | fuel gauge, thermistors, charging with the charger watchdog kick |
| Audio | ABOX DSP boots, the sound card registers, capture paths pass the self-test; playback not verified |
| Modem | stage M0 only: shared memory and CP discovery, read-only; the CP is not powered |
| Trustonic TEE | stage R1: the keymaster TA opens through a read-only RPMB relay |

## Not working yet

| Area | State |
|---|---|
| Deep sleep (SoC sleep state) | the phone does not come back from it yet; see `Documentation/crownlte/sleep-1.md` on `crownlte-sleep` |
| LITTLE-core C2 idle | parked |
| Writable `/data` | not mounted |
| Modem M1 (CP boot), calls, mobile data | built, not run |
| Vibration, LED, microSD, USB OTG | code in `main` behind owner gates; not verified on hardware |
| Camera | sysfs stub only (`crownlte-camstub`), not run |
| GNSS, S Pen | not started or not verified |
| Automatic restart after a kernel panic | built (`crownlte-panic-restart`), not run |
