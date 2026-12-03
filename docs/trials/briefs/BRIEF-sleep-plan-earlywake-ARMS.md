# Per-arm setup for BRIEF-sleep-plan-earlywake.md (two independent implementations)

Two coders do the same task in parallel. Work only in your own worktree and out dir; do not read,
modify or build in the other coder's. Do the task in
C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-sleep-plan-earlywake.md.

| Arm | Worktree (existing, clean) | New branch (create from 7324f8757) | Out dir (reuse) |
|---|---|---|---|
| A | /mnt/ssd/r13-opus | plan-a | /mnt/ssd/r13-opus-out (do NOT touch its keep/ subdir) |
| B | /mnt/ssd/pa-sol | plan-b | /mnt/ssd/pa-sol-out |

Create the branch with `git -C <worktree> switch -c <branch> 7324f8757` (the worktree is clean; its
current branch keeps its commits). Use the trial config the sleep-r14 builds use (crownlte-int14.config,
as /mnt/ssd/r13-sol-out/.config; copy it, do not modify r13-sol-out).

Host rules (gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): /mnt/ssd has ~1.5 GB
free: build only into your out dir, no new dirs over 50 MB; build with -j2 (shared 4-core host, the
other arm builds too). NEVER touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any QEMU VM; no
recursive greps over all of /mnt/ssd; never `git worktree remove`; rm -rf only on literal paths you
created. No phone access of any kind; never type `adb`. Do not modify /mnt/ssd/r13-sol,
/mnt/ssd/int14-tools or /mnt/ssd/int16-tools.

Commits: `git commit -F <file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`,
message ending with a blank line and your trailer: arm A `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`,
arm B `Co-Authored-By: GPT-6.2-Sol (OpenAI Codex) <noreply@openai.com>`. Do not push.
