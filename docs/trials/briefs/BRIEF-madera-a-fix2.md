# Brief: madera-a fix round 2 (Sol R1: CHANGES, diagnostic + comments only)

Same worktree, out dir and rules as BRIEF-deep-madera-irq.md: /mnt/ssd/r13-sol, branch madera-a (HEAD
9a271160e), out /mnt/ssd/r13-sol-out; new commit(s), Opus trailer; no push; no phone; never type `adb`.
Sol confirmed the hog (only CON_PDN=3/PUD_PDN=0 on gpg1-0, matches 4.9, no other pin changed). Keep the
diagnostic small; if making it safe needs much code, cut it down instead (e.g. read only IRQ1_STATUS_1
and the polarity under the codec's existing lock / from a path that already holds the device).

1. MED FAULT star-a5.c:2291: unbinding the madera SPI driver during the post-resume check can free `m`
   and its regmap after the worker tested madera_held; a5_card_remove() does not drain pm_work.
   Serialize the reads with codec teardown (cancel/flush the work in remove before anything is freed, and
   hold a reference or lock that teardown also takes).
2. LOW sleep-1.md:2585 (+ DTS and C comments): the madera IRQ chip starts at IRQ1_STATUS_2/IRQ1_MASK_2,
   so its handler never reads or acks BOOT_DONE (bank 1). Correct the explanation everywhere.
3. LOW FAULT star-a5.c:2373: an aborted deep suspend can still call .resume with PM_SUSPEND_MEM; only print
   "after the deep sleep" when the sleep driver says the cycle really reached SYS_SLEEP (the uart-a
   helper exynos9810_sleep_deep_slept() or equivalent).
4. LOW FAULT star-a5.c:2298: a failed IRQ1_CTRL read prints `active high`; print "unread" on error.
W=1 on star-a5.o, Image rebuilt (DTB unchanged unless needed; say). Report (under 10 lines): commits,
file:line, Image (and DTB) sha256.
