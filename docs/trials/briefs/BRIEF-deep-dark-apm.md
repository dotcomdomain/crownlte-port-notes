# Brief: r25 still dark after `smc` - find what 4.9 does around SYS_SLEEP that 6.12 does not (analysis first)

Worktree /mnt/ssd/r13-sol, branch deepret-a (HEAD 9d586e41c = r25 kernel). Docs: sleep-1.md 26 (esp. 26.7
reading tables, 26.8.4 APM/PMU next step). K49 = /root/crownlte-hid-kernel. gekko via Git Bash
`ssh -o BatchMode=yes root@10.0.1.7 '...'`. Analysis only: create branch `deepdark-a` from 9d586e41c only
for code you propose; do not build trial packs. No phone; never type `adb`.

## r25 evidence (PC: C:\Users\Patrick\tools\trial-romram-20261104\int16-sleepu-r25-run-20261127-083618\,
## pstore\pmsg-ramoops-0, hang-state.txt; quote only kernel lines)
- s2idle 15 s PASS. Deep try 1: every entry line as designed (BT_WAKE 1->0, UCON cleared, USI 0x4,
  wake status 0/0 after clear, EINT 0x60c 0x37eb7e39, 0x610 d00f6e7c = AP RTC bit 1 unmasked, PMIC RTC
  +15 s armed via gpa0-1, AP RTC +20 s armed, INFORM=4, wdt 80 s).
- pmsg crumbs: only `enter` and `smc`; no RAM-only `ret`. Dark ~26 min. A short Power tap did nothing;
  Power+VolDown (PMIC MRST, PWRONSRC 0x08) brought it back.
- So: neither timed wake nor the Power key reached C. Either SYS_SLEEP is never woken (wake not routed /
  PMU wake logic not armed as the firmware expects), or the firmware/EL3 wakes and dies before
  cpu_resume reaches the `ret` crumb.

## Task
1. List every step 4.9 performs on the deep path from syscore suspend to the PSCI CPU_SUSPEND and from
   the firmware return to the first C code, including ACPM/APM IPC (sleep/wake notifications,
   flexpmu/ACPM plugin calls, DVFS/MIF/CP-related requests, "pre/post" hooks), PMU INFORM registers,
   CP/GNSS/modem power states and sleep votes, ALIVE/SYSREG settings, and anything sec_debug or the
   bootloader-set resume address relies on. Cite K49 file:line. Mark each as present / absent /
   different in 6.12 (cite). Note which 6.12 ACPM channels are quarantined and whether 4.9 uses any of
   them on this path.
2. Rank the candidates for "no `ret` crumb and no wake from PMIC RTC, AP RTC or the Power key" with
   evidence, including: CP (modem) not in a sleep-ready state (6.12 does not boot the CP in trials?),
   APM not told / not ready, a PMU wake-enable or wakeup-mask register 4.9 sets that 6.12 does not,
   PSCI power_state / entry point vs what the firmware writes as resume address, cache/MMU state.
   Check also whether the pmsg write of `ret` could be lost even if it ran (pstore buffer flush / cache
   maintenance before SYS_SLEEP and after return) - say whether `smc` being present but `ret` absent is
   proof that cpu_resume never reached C.
3. Propose the smallest 4.9-shaped fix(es) with evidence, and any extra crumb that would split the
   top candidates in one attended run. Implement only what is clearly safe and small on `deepdark-a`
   (tests, W=1, Image), no PMIC/charger/firmware/NVM writes. Update sleep-1.md 27 with the r25 result,
   the 4.9 vs 6.12 table and the ranking.

## Rules
NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any VM; no recursive greps over /mnt/ssd
(inside the worktree and K49 are fine); never `git worktree remove`; rm -rf only literal paths you
created; no stray files. Commit with `git commit -F <file>` as `dotcomdomain
<317692994+dotcomdomain@users.noreply.github.com>`, message ending with a blank line and
`Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`. No push.

## Report (under 30 lines)
The 4.9 vs 6.12 step table (only differences in full), ranked causes with deciding evidence, the `ret`
crumb reliability answer, proposed fix + crumbs, commits, tests, Image sha256.
