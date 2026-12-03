# Per-arm setup for BRIEF-deep-resume-hang.md (two independent implementations)

Two coders do the same task in parallel. Work only in your own worktree and out dir; do not read,
modify or build in the other coder's. Do the task in
C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-deep-resume-hang.md.

| Arm | Worktree (existing, clean) | New branch (create from f3eb3d09c) | Out dir (reuse) |
|---|---|---|---|
| A | /mnt/ssd/r13-sol | resume-a | /mnt/ssd/r13-sol-out |
| B | /mnt/ssd/pa-sol | resume-b | /mnt/ssd/pa-sol-out |

`git -C <worktree> switch -c <branch> f3eb3d09c` (f3eb3d09c is in the shared repo). Both out dirs
hold the trial config (crownlte-int14.config); check `.config` matches between them before building.
The r17 Image/vmlinux are saved in /mnt/ssd/int16-tools/ko-sleepu-r17 — do not touch that dir.

Host rules (gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): /mnt/ssd has ~0.9 GB
free: build only into your out dir, no new dirs over 50 MB; `make -j2` (shared 4-core host). NEVER
touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any QEMU VM; no recursive greps over all of
/mnt/ssd; never `git worktree remove`; rm -rf only on literal paths you created. No phone access of
any kind; never type `adb`. Do not modify /mnt/ssd/r13-opus, /mnt/ssd/int14-tools,
/mnt/ssd/int16-tools. Never print device data; hashes only.

Commits: `git commit -F <file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`,
message ending with a blank line and your trailer: arm A `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`,
arm B `Co-Authored-By: GPT-6.2-Sol (OpenAI Codex) <noreply@openai.com>`. Do not push.
