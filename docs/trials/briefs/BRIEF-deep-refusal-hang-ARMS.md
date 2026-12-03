# Per-arm setup for BRIEF-deep-refusal-hang.md (two independent implementations)

Two coders do the same task in parallel. Work only in your own worktree and out dir; do not read,
modify or build in the other coder's. Do the task in
C:\Users\Patrick\tools\trial-romram-20261104\BRIEF-deep-refusal-hang.md.

| Arm | Worktree (existing, clean) | New branch (create from 64e45fa5b) | Out dir (reuse) |
|---|---|---|---|
| A | /mnt/ssd/r13-sol | deep-a | /mnt/ssd/r13-sol-out |
| B | /mnt/ssd/pa-sol | deep-b | /mnt/ssd/pa-sol-out |

Create the branch with `git -C <worktree> switch -c <branch> 64e45fa5b`. Build with the config already
in your out dir if it is the sleep-r14 trial config (crownlte-int14.config); arm B: pa-sol-out was
last configured for that config in the early-wake task; check `.config` matches
/mnt/ssd/r13-sol-out/.config (diff) before building, copy it if not.

Host rules (gekko via Git Bash `ssh -o BatchMode=yes root@10.0.1.7 '...'`): /mnt/ssd has ~1.5 GB
free: build only into your out dir, no new dirs over 50 MB; `make -j2` (shared 4-core host). NEVER
touch /mnt/ssd/ci-sandbox, /root/ci-sandbox-* or any QEMU VM; no recursive greps over all of
/mnt/ssd; never `git worktree remove`; rm -rf only on literal paths you created. No phone access of
any kind; never type `adb`. Do not modify /mnt/ssd/r13-opus, /mnt/ssd/int14-tools, /mnt/ssd/int16-tools.
Never print device data (MACs, calibration, IDs); hashes only.

Commits: `git commit -F <file>` as `dotcomdomain <317692994+dotcomdomain@users.noreply.github.com>`,
message ending with a blank line and your trailer: arm A `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`,
arm B `Co-Authored-By: GPT-6.2-Sol (OpenAI Codex) <noreply@openai.com>`. Do not push.
