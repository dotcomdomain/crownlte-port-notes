# chg49-5v trial run sheet (G-CHG-CURRENT 5 V parity + G-CHG-CV)

Pack folder: `chg49-5v` (gekko `rom-ram/pack-romram-chg49-5v-r5`, fix round 1; the r4 pack is `chg49-5v-s1`, superseded). Same vehicle as
int14-r6: ROM-in-RAM RECOVERY trial, ramdisk build-41, serial on COM4 after the
READY handshake, PID1 back to Lineage on its own (600 s deadline), restore
RECOVERY 8763860c afterwards, wait for boot=booted before the next reboot.
Kernel crownlte-chg-49 d91642dd1 (+ doc 058570930), Image e05ae141, DTB
romram-v23a-int14-chg49-5v e075f770 (the int14 r6 trial DTB + samsung,chg-current
+ samsung,chg-cv). Build-only, not run yet.

The trial charges the battery with 4.9's currents. Start only at >= 30 % battery
(standing rule) and below ~90 % (so the charger is in CC long enough to see the
current). There is no chg49-hv pack: this build has no HV negotiation.

## A. Unattended, PC USB port (SDP; a CDP port if the PC has one)

Run as int14-r6 (`hwrun.py`-style unattended run). Pass, from the serial log or
the pmsg console tail:

1. probe: `chg-49: G-CHG-CURRENT ARMED (9 V sub-switch closed; no HV negotiation in this build), G-CHG-CV ARMED; probe CNFG_09 .. CNFG_02 .. CNFG_03 .. CNFG_04 13 (4350 mV)`.
   (A line `G-CHG-CV stays closed` means CV was not 4350 mV at probe: CV is then
   not written for the boot; report the values.)
2. first poll: `chg-49: cable USB (SDP): now CNFG_09 12 (475 mA) CNFG_02 0b (550 mA) CNFG_03 01 (200 mA) CNFG_04 13 (4350 mV)`;
   on a CDP port: `cable USB_CDP: now CNFG_09 3b (1500 mA) CNFG_02 1e (1500 mA) ...`;
   a USB-C port with Rp 1.5 A/3.0 A shows `(Rp)` and 1500/1500 or 3000/2850 mA.
3. `charger wdt kick: started (... cv 4350mV cc 550mA ...)` (CDP: cc 1500mA), kicks
   continue, no `stopped`.
4. at ~107 s: `battery selftest: chg-49: ... cable USB (SDP) ... target in 475 mA cc 550 mA topoff 200 mA cv 4350 mV`
   and `battery selftest: chg-49: read back ... writes N fails 0 aicl_steps 0 -> PASS`;
   the main selftest line `chg_cnfg_changed=0 ... -> PASS` and
   `charger wdt kick on: kicking, kicks=.. restarts=0/0`.
5. never: `chg-49: register .. :` (a failure; then `down to safe values`), `no safe
   charger state could be verified`, `FELL BACK`, `NO SAFE STATE`, `USB-C status
   unreadable`, `G-CHG-RESTART: ... failed`, `AUTOIBUS clear`.
6. battery Charging, current_now positive, as int14 (on an SDP the input drops from
   500 to 475 mA and the charging current limit rises from 450 to 550 mA: the net
   current can be a little lower or higher than int14's; both are 4.9's values).
7. unplug at the end is not needed; if the run unplugs, `chg-49: cable none: now CNFG_09 10 (425 mA) ... (unplugged: conservative values)`.

## B. Attended, the owner's fast charger

Sequence (one boot): start on the PC cable as in A (READY handshake, Lineage
comes up in RAM). After the selftest PASS at ~107 s and before ~150 s, tell the
owner to move the cable from the PC to the wall charger. The serial log stops;
the record is the console tail in pmsg, read after the phone returns to Lineage
(first-return-pmsg.bin), as for the sleep trials. The phone returns to Lineage by
itself at the deadline (600 s).

What the owner does and watches:
1. Plug the phone into the wall charger when asked. The lock screen should say
   **"Charging rapidly"** within ~30 s (Android computes it from the charger's
   5 V x input limit; 1800 mA = 9 W). "Charging slowly" or "Charging" means the
   charger was seen as something else; tell me which.
2. Keep the phone on the desk, screen off or idle. Touch the back near the USB port
   after ~3 min: warm is normal; **hot to the touch at the connector: unplug at once
   and tell me**. Same for any smell, buzzing, or a charging-error notification.
3. Leave it on the charger until the phone reboots back to normal Lineage (~10 min
   from the start). Do not unplug and replug unless I ask (one replug at the end is
   fine; it is logged).

What I check in pmsg afterwards:
- `chg-49: cable TA: now CNFG_09 47 (1800 mA) CNFG_02 2a (2100 mA) CNFG_03 01 (200 mA) CNFG_04 13 (4350 mV)`
  for a Samsung AFC (15 W) adapter or any USB-A DCP (it stays at 5 V: no AFC in
  this build). A USB-C non-PD charger with Rp 3.0 A: `cable TA (Rp): ... 77 (3000 mA) ... 39 (2850 mA)`.
  A USB-C PD charger: `cable PD (PDO list not read: conservative values)`: at most
  425/500 mA, slower than int14 on PD (expected; PD needs the next step).
- kicks continue after the replug (`charger wdt kick: resumed ...` if it had
  stopped), no `stopped` other than at the unplug.
- AICL: `chg-49: AICL active: input limit 1800 -> 1700 mA` (or `AICL active (input
  sagging)`) lines only on a weak
  charger or a long/thin cable; a few are fine, a run down to 300 mA means the
  charger cannot deliver 1.8 A at 5 V (4.9 does the same).
- temperatures in the kick lines (batt / chg): battery >= 41.0 C stops the charge
  (4.9 swelling; the CC cap drops to 1400 mA: `(4.9 charging off: decreases only)`),
  charger NTC >= 46.0 C only matters with Rp 3.0 A (`1000 mA`/`1700 mA` lines).
- never any failure line from A.5.

## C. After both

Owner decision on the daily DTB: G-CHG-CURRENT 5 V + G-CHG-CV into the int14
daily DTB (g-chg-49.dtsi) once A and B pass and the Sol review approves.
HV (AFC 9 V, PD) is a separate step on top of int15, through its USB-C consumer
hook exynos9810_max77705_usbc_register().
