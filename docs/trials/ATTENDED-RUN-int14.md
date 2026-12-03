# Attended int14 session: run sheet (owner + me)

Each step is one boot. After every boot the phone returns to Lineage on its own, and I restore the stock RECOVERY.
I'll tell you the exact moment to act in each step. Times are counted from when I say "rebooting now".

## 1. Screen check (pack int14-r5, about 5 min)
- Leave the phone face up on the cable.
- At about 4 min 10 s the screen goes dark for 5 s and comes back, then goes dark for about 10 s and comes back again.
- **Tell me:** the picture came back both times, at the same brightness as before, with no flicker, lines or wrong colours. Then tap the screen once to check that touch responds.

## 2. s2idle wake: T1 (same pack, new boot, about 10 min)
- Phone stays on the cable.
- I send it to sleep (s2idle) at about 8.5 min, and the screen goes dark.
- **You:** wait 15 s, then press **Power once**. Tell me if the screen comes back.

## 3. Deep sleep: T2 (same pack, new boot, about 12 min)
- At about 8.5 min I say "unplug". **You:** pull the USB cable.
- The phone goes into deep sleep. Wait **3 minutes**, then press **Power once**.
- **Tell me:** the screen came back. Then plug the cable back in.
- If it stays dark more than 1 minute after the press, press Power once more. Hold Power + Vol Down only if I ask.

## 4. S-RTC alarm wake: T3 (pack int14-rtc-r5, about 12 min)
- As step 3, but you press nothing. The phone should wake up **by itself** about 2 minutes after you unplug.
- **Tell me:** it woke without a key press. Then plug back in.
- This decides whether S-RTC goes into the daily build (the phone can sleep while charging).

## 5. NFC: G-NFC-BL (pack int14-nfcbl-r5, about 10 min)
- Have an NFC tag or contactless card ready.
- After Lineage is up on the trial (about 1.5 min): Settings → Connected devices → NFC → **on**.
- Hold the tag to the back of the phone. **Tell me** if it reads.
- Toggle NFC off and on **3 times**.
- I watch the log. If I see "bootloader write refused", we stop: that would mean the HAL wanted to update the chip firmware, and that is your G-NFC-FW decision.
