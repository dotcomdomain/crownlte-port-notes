# Attended sleep tests: 2 boots, about 20 minutes

Packs (int14 r6 kernel, ramdisk build-47, Sol-approved): `int14-sleep-r6` and `int14-sleep-rtc-deep-r6`.
Before each boot I post the actual clock time for every step. R is the moment I reboot the phone into the test build.

Every test boot opens in the Lineage setup wizard, because Android's data lives in RAM only. You don't need to finish it: Power turns the screen off on that screen too.
The charger keeps the phone awake on purpose, so every sleep needs the cable **out**.

## Boot 1: light sleep (the daily default). Pack int14-sleep-r6
1. **R+2:00:** press **Power** (screen off), then **unplug**.
2. Wait 2 minutes without touching the phone.
3. **R+4:00:** press **Power** once. The screen should come back. **Plug back in.**
4. Tell me: did it come back, roughly how fast, and was anything odd?
5. Leave it alone. At about R+7:30 it restarts into normal Lineage by itself.

## Boot 2: deep sleep (watchdog check) and alarm wake. Pack int14-sleep-rtc-deep-r6
1. **R+2:00:** press **Power** (screen off), then **unplug**.
2. Wait 3 minutes without touching the phone. If it restarts by itself (Samsung logo), note the time: that would be the watchdog fault.
3. **R+5:00:** press **Power** once. The screen should come back. Note how fast.
4. **Straight away**, and no later than R+6:00, press **Power** again (screen off). **Keep the cable out.**
5. Don't touch anything. At about **R+7:30** the phone should wake by itself and restart (Samsung logo). The phone records what woke it.
6. Plug back in after the Samsung logo appears. Tell me what you saw.
7. If nothing has happened by R+9:00, press Power and tell me.

Rules: unplug only after I've posted R and the phone shows the setup or lock screen. Don't hold any button combinations unless I ask.
