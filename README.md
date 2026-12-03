# crownlte port notes

Design notes, trial scripts and benchmark results for the Linux 6.12 port to the Galaxy
Note9 (SM-N960F).

- [`STATUS.md`](STATUS.md): what works on the phone now.
- `docs/`: roadmap and per-feature designs (dated snapshots; BT, suspend, C2 idle, audio,
  sensors, TEE, modem, multimedia, camera, panic restart).
- `docs/trials/`: run sheets, attended-run sheets, harness rehearsals; `docs/trials/briefs/`:
  the brief of each trial build, fix round and review.
- `results/trials/`: per-pack `PROVENANCE.txt` (sources and hashes of every trial image).
- `scripts/pc/`: Windows trial runner (`run-trial.sh`, `rt-op.sh`, `rt-journal.sh`,
  `restore-after-hang.sh`) and serial/adb capture. `PHONE_SERIAL` and `<SERIAL>` stand for
  the device's adb serial.
- `scripts/host/`: build-host packing scripts.
- `results/`: CPU benchmark, 4.9 vs 6.12.

Trial images, serial captures and logs are not published: they hold device data.

Code: [kernel](https://github.com/dotcomdomain/crownlte-linux-6.12) ·
[boot shim](https://github.com/dotcomdomain/crownlte-boot-shim) ·
[ROM-in-RAM](https://github.com/dotcomdomain/crownlte-rom-ram)
