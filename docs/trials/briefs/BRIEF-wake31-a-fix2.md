# Brief: wake31-a fix round 2 (Sol R1: CHANGES)

Same worktree, out dir and rules as BRIEF-deep-wakeup-bit31.md: /mnt/ssd/r13-sol, branch wake31-a (HEAD
c73047270), DTB out /mnt/ssd/wake31-a-out; new commit(s), Opus trailer; no push; no phone; never type
`adb`; no stray files in the worktree. Keep it small and mainline-shaped (no extra defensive layers).

1. HIGH NORMAL exynos-usi.c:402: the new suspend callback also stops the Exynos850 E850-96 and GS101
   console wrappers; a no_console_suspend console can then stall in the TX-ready loop
   (samsung_tty.c:3000). Scope the stop to Exynos9810 only (match data / variant flag), nothing else
   changes on other SoCs.
2. MED NORMAL exynos-usi.c:410: forcing CLKSTOP_ON in s2idle can stop a wake-enabled ttySAC1 RX from
   waking the phone (serial_core.c:2387 keeps it live and arms the IRQ). Do the stop only for a deep
   (SYS_SLEEP) suspend; s2idle must behave exactly as before. Use whatever the sleep driver already
   exposes for "this suspend targets SYS_SLEEP" (state the source; decide it at suspend time, not from a
   stale flag).
3. MED NORMAL exynos-usi.c:410: K49 clears both UCON TX/RX IRQ-mode bits before stopping the wrapper
   and documents SYS_SLEEP needs them clear (samsung.c:2364, Kconfig:307); 6.12 leaves UCON 0xf3c5.
   Do the same for the deep case, in the right driver and order (UART quiesced/masked first, then UCON
   mode bits cleared, then the wrapper stopped); the existing uart-a context restore must bring UCON back
   before IRQ delivery (check, and check the aborted-suspend path). Cite the K49 lines.
4. LOW FAULT exynos9810-sleep.c:2154: the diagnostic table has no binding and a 33-cell property rejects
   the whole deep-sleep driver. Any bad/missing/oversize diagnostic property must fall back to raw-bit
   logging with one warning, never fail probe. Document the property in the existing crownlte binding/doc
   the driver's other private properties use.
5. LOW NORMAL sleep-1.md:2751: the evidence count overstates r12 (its capture shows pre-entry aborts
   with WAKEUP_STAT=0x0/0x0). Correct to what r20/r21 show.
Tests: the sleep suite and any test that covers the changed paths (add cases for item 4 parsing), W=1 on
changed objects, Image rebuilt (DTB only if needed; say). sleep-1.md 23 updated (what r22 must show
incl. UCON at entry). Report (under 12 lines): commits, file:line per item, tests, Image (and DTB)
sha256.
