# Arms for BRIEF-deep-uart-storm.md (read that brief first; this file only assigns your tree)

- Arm A (Claude Opus): worktree /mnt/ssd/r13-sol, out dir /mnt/ssd/r13-sol-out. First
  `git -C /mnt/ssd/r13-sol switch -c uart-a 214d6419d`. Trailer:
  `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Arm B (GPT-6.2-Sol): worktree /mnt/ssd/pa-sol, out dir /mnt/ssd/pa-sol-out (configured for this
  tree; an incremental build there is fine). First `git -C /mnt/ssd/pa-sol switch -c uart-b 214d6419d`.
  Trailer: `Co-Authored-By: GPT-6.2-Sol (OpenAI Codex) <noreply@openai.com>`.
- Work only in your own worktree and out dir. Do not read or touch the other arm's tree or branch.
- /mnt/ssd/int16-tools/ko-sleepu-r18-pre holds the r18 artifacts: read-only, do not change it.
