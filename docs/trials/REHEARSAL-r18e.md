# Round 18e hardware rehearsal

## Changed expectations

- **A0** — Stage the installed script for hash comparison and a separate, fully mapped scratch copy. The scratch copy keeps the direct read and substitutes the block-device-only cache flush. (18b D1, D4; 18c S1)
- **A1** — Kernel flock has one winner and remains held by the last inheriting process. Init creates both records exclusively; a competing init preserves the winner's bytes. (18b D4 and fd 9 note; 18c B1; 18d D-NIT)
- **A2** — Count only the winning start. Busy and not-dispatched refusals are diagnostic records. (18b D4, D5)
- **A2b** — Fenced verification uses a direct read and preserves the journal generation on a clear match. (18b D1; 18c S1)
- **A2c** — Refuse a missing helper before its start, distinguish fast 126/127 from an unconfirmed launch, and hold the request open on the same boot. (18c B2; 18d D-B1, D-S1; 18e delayed-launch test)
- **A3** — The kernel keeps the lock while the killed writer's child holds fd 9. Abandon leaves the slot unresolved until a verified original or a done restore. (18b fd 9 note, D6; 18c S1)
- **A4** — Admin refuses a replaced lock. The live fd/path comparison uses device and inode; the marker comparison uses inode and accepts a changed device number. (18b D4; 18c B1, S2; 18d D-S2)
- **A5** — Each append is flushed and compared byte for byte, including its newline. A failed `start` read-back prevents the write; a failed terminal append can leave `dead`; a failed `requested` append never starts the helper. (18b D1, D2, D8; 18c B3; 18d D-S3; 18e device-header note)
- **A6** — Replay checks newline, NULs, legal transitions and the complete init marker. Only absence of both journal and marker gives `uninitialized`. (18b D7, D8; 18d D-S2, D-NIT)
- **A7** — A stale restart dispatch fails `stale-boot`, a stale write dispatch replays as `unresolved`, and a requested restart is confirmable only on a different boot. (18b D1, D7; 18d D-B1)
- **B1** — The launcher reports its Windows PID before `Add-Type`; the job closes with the launcher. The supervisor may force-stop only with a Windows PID sampled before stopping and matched at stop time. (18b P7; 18c PS3; 18d PS3)
- **B3** — Check both private capture copies and their cleanup, keeper-token ownership and refusal output. The restorer's updater refusal precedes every push and journal-writing verifier. (18b P1/P6, P2, P8; 18c PB1, PB2, PS2, PS5; 18d PB1, PB2, PS5; 18e owner-token and refusal notes)
- **C1** — Check updater state before any push. Init ends with one verdict and `--status` has its own status line. (18c PS5, PB2; 18d PS5; 18e verdict note)
- **C2** — Match the prior M0 r8 run's 720-second capture, require a different boot ID and count the final slot verdict once. (18b P8, P9; 18d D-B1)
- **C3** — Keep both independent hashes, using O_DIRECT for the second, and expect clear `--status` output without a slot verdict. (18c S1; 18e verdict note)
- **C4** — Confirm that one TERM during flash still finishes the write and restore, then emits one final verdict and exits 143. (18b P8, P9; 18c PB2)
- **C5** — Follow and confirm the changed boot after one TERM, then restore and check the single final verdict. The two-signal case stays in the mocks. (18b P4, P8; 18d D-B1)

B2 retains the COM reopen test with the installed capture script.

### How the installed scripts qualify the change maps

- The 18b D1 durability claim is superseded by 18c B3 and 18d D-S3. The checked flush and exact read-back are evidence for the current boot. They cannot prove persistence across loss of power on the rig's f2fs configuration.
- The 18b D4 phrase "refused by everyone" is broad. On a regular replacement inode, `state` still answers with `lock replaced` and can replay the journal. A locked mutation or fenced verify refuses. A malformed marker also makes replay `damaged`.
- The 18c B2 term `issued` was superseded by 18d D-B1. The already-recorded dispatch for a missing or non-executable helper gets a `failed ... no-reboot-cmd` record. The executable check precedes `start` and `requested`.
- The 18e verdict exceptions are owner refusal, the restorer's updater refusal and the restorer's `--status`. Other pre-ownership refusals also have no slot verdict. An owning `run-trial.sh` or M1 wrapper can refuse a later preflight and still print its final verdict. The restorer does read-only readiness checks before its updater check, which precedes pushes and any verifier that can append to the journal.

## Rules and logging

- Get the owner's approval before starting. A0–A7 need the normal 4.9 phone idle on its USB cable, with root through `su` and no competing trial or restorer. The owner must be present throughout C. B1 and B3 need only Windows. B2 needs the same idle COM adapter for both opens and can use a disconnected bench adapter.
- All A device writes go under the fresh `/data/local/tmp/rt-rh/` session directory. B uses Windows scratch files. The only actual restart in A or B is plain `adb reboot` in A7. Only C uses the real RECOVERY write path.
- Run the Git Bash blocks in order in one fresh terminal. Replace the quoted `<serial>` with the USB adb serial. ADB shell commands run on that serial; the installed restorer pins its own USB serial, so C checks that the two match. Keep device and Windows path conversion disabled for the explicit adb and PowerShell commands.
- Every numbered step traces commands and captures combined output in its own log under the dated directory. In patterns below, variable values such as `B`, `S`, `ORIG`, IDs and PIDs match the values printed by the step. `[time]` is the runner's timestamp. Device admin replies end in `@rtj-end`; `exec` communicates through the journal, diagnostics and exit code.
- An unexpected exit, line, timing, hash or unavailable required prerequisite stops the rehearsal. Preserve the logs and report the failing check. If a C run is active, let its cleanup finish and preserve its final line. The owner handles any further action after the runner exits.

## A. Scratch rehearsal on the phone

### A0. Stage and check the rehearsal copy — device idle on cable

The scratch restore pin is the checked M0 image's hash, so A never needs to open real RECOVERY. The scratch `blockdev` shim accepts only `--flushbufs` on the regular scratch target. Real toybox `dd` still performs the direct read. Reboot helpers are local stubs and the scratch hold is 3 seconds. A5 and A4 enable their fault hooks only in their own fixtures.

~~~bash
set -e -o pipefail
export MSYS_NO_PATHCONV=1
SERIAL='<serial>'
[[ $SERIAL =~ ^[A-Za-z0-9._:-]+$ ]]
TOOLS=/c/Users/Patrick/tools
BASE=$TOOLS/trial-romram-20261104
ADB=$TOOLS/platform-tools/adb.exe
CAP=$BASE/romram-capture.ps1
STAMP=$(date +%Y%m%d-%H%M%S)-$$
LOG=$BASE/rehearsal-$STAMP-r18e
TOP=/data/local/tmp/rt-rh/$STAMP
mkdir "$LOG"
ORIG=8763860c11a272cb6c341f2fc561e38adb5ea621a16ef7a5b083d9b6d28a8a0e
IMG=d8aca0f2bdc91f360d19ef38d0d21380351f7aac71eb0eda361229652099c1a1
CAPSHA=ca9eeb8660c709d3aa38c59f5dd441f3c10f71d07a8919ae4cf2d7d39068ff3a
ab() { "$ADB" -s "$SERIAL" "$@"; }
root() { ab shell -n -T "su -c '$1'"; }
push() { ab push "$(cygpath -w "$1")" "$2"; }
step() { local label=$1; shift; (set -ex; "$@") 2>&1 | tee "$LOG/$label.log"; }
rcis() { local expected=$1 rc=0; shift; "$@" || rc=$?; printf 'rc=%s\n' "$rc"; [ "$rc" = "$expected" ]; }
absent() { local grep_rc=0; "$@" || grep_rc=$?; [ "$grep_rc" = 1 ]; }
rh() { ab shell -T "su -c 'RH=$TOP/$1 sh'"; }
bootid() { ab shell -n -T cat /proc/sys/kernel/random/boot_id | tr -d '\r'; }
bootok() { [[ $1 =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]]; }

a0() {
  ab get-state | tr -d '\r' | grep -x device
  ab shell -n -T uname -r | tr -d '\r' | grep '^4\.9\.'
  ab shell -n -T getprop sys.boot_completed | tr -d '\r' | grep -x 1
  root 'id -u' | grep -x 0
  bootok "$(bootid)"
  (cd "$TOOLS"; sha256sum -c - <<'SUM'
077f058a752dfc7e7ba66bd51a5f82e5ecf457eed47fc0506e8730f4f8fed0b9  rt-op.sh
79e69ab3379fd6858573e28fadfbad3f46e1d7c3518ed31f489eef91fa346c67  rt-journal.sh
2f4bd4c1feff5ee9a8a1e0b3cfe8532205b7ab35099e3bac66f136360d2d13fc  run-trial.sh
375d91e703d297fee5470c73416e270d76ea0fc98c88109f1374c4fea3ebb8d4  restore-after-hang.sh
5b9b0ca8ce499e08f2493125bb3b43b46d5f03d581f742919b26071468d2d638  capture-launcher.ps1
6d226d3e40dd982e9cbd20b1180c6159d303ac5ed3b04516ff9db0e1e45a68bd  trial-romram-20261104/modem-m1-r8/modem-m1-run.sh
SUM
  )
  ab shell -n -T "umask 077; mkdir -p /data/local/tmp/rt-rh && mkdir $TOP"
  push "$TOOLS/rt-op.sh" "$TOP/installed-rt-op.sh"
  sum=$(sha256sum < "$TOOLS/rt-op.sh"); sum=${sum%% *}
  root "sha256sum $TOP/installed-rt-op.sh" | grep -Fx "$sum  $TOP/installed-rt-op.sh"
  printf '%s  %s\n' "$IMG" "$BASE/modem-m0-r8/recovery.img" | sha256sum -c -
  push "$BASE/modem-m0-r8/recovery.img" "$TOP/source.img"
  root "sha256sum $TOP/source.img" | grep -Fx "$IMG  $TOP/source.img"
  cat > "$LOG/common" <<'SH'
set -ex
cd "$RH"
O=$RH/op.sh; J=$RH/journal; M=$RH/journal.init; L=$RH/rt-lock
T=$RH/fake-recovery.img; G=$RH/rt-diag.log
S=$RH/../source.img
H=$(sha256sum "$S"); H=${H%% *}
B=$(cat /proc/sys/kernel/random/boot_id)
op() { sh "$O" "$@"; }
rcis() { want=$1; shift; rc=0; "$@" || rc=$?; echo "rc=$rc"; [ "$rc" = "$want" ]; }
absent() { local grep_rc=0; "$@" || grep_rc=$?; [ "$grep_rc" = 1 ]; }
waitfile() {
  n=0
  while [ ! -s "$1" ]; do n=$((n+1)); [ "$n" -le 150 ] || return 1; sleep 0.1; done
}
seed() { cp "$S" "$T"; }
show() { op state "$B" "$@" > status; cat status; }
stateis() { expected=$1; shift; show "$@"; grep -qxF "state $expected" status; }
restore() { op dispatch "$1" restore "$B"; op exec restore "$1" "$B" "$S" "$H"; }
SH
  cat > "$LOG/hooks" <<'SH'
blockdev() {
  [ "$#" = 2 ] && [ "$1" = --flushbufs ] && [ "$2" = "$T" ] &&
    [ -f "$T" ] && [ ! -L "$T" ] || return 1
  printf '%s\n' 'flushbufs scratch shim' >> "$D/io.log"
}
dd() {
  printf 'dd %s\n' "$*" >> "$D/io.log" || return 1
  case " $* " in
    *" of=$T "*)
      [ ! -L "$T" ] && { [ ! -e "$T" ] || [ -f "$T" ]; } || return 1
      [ ! -e "$D/gate-write" ] || { sh "$D/../gated-dd" "$D" "$@"; return $?; }
      ;;
  esac
  toybox dd "$@"
}
stat() {
  if [ -e "$D/swap-stat" ] && [ "$*" = '-L -c %d:%i /proc/self/fd/9' ]; then
    toybox stat "$@" || return 1
    mv "$LF" "$D/lock.saved" && (set -C; : > "$LF") && rm "$D/swap-stat"
  else
    toybox stat "$@"
  fi
}
fsync() {
  toybox fsync "$@" || return 1
  if [ "$1" = "$J" ] && [ -e "$D/freeze-after-start" ] &&
     toybox tail -n 1 "$J" | grep -q '^rfreeze start reboot-recovery '; then
    chattr +i "$J" || return 1
  fi
  return 0
}
tail() {
  if [ "$1" = -c ] && [ "$3" = "$J" ] && [ -e "$D/short-start-read" ] &&
     toybox tail -n 1 "$J" | grep -q '^torn start restore '; then
    toybox tail -c "$(($2 - 1))" "$3"
  else
    toybox tail "$@"
  fi
}
SH
  cat > "$LOG/gated-dd" <<'SH'
d=$1; shift
printf '%s\n' "$$" > "$d/dd.pid" || exit 1
n=0
while [ ! -e "$d/release-dd" ]; do
  n=$((n+1)); [ "$n" -le 600 ] || exit 1; sleep 0.1
done
exec toybox dd "$@"
SH
  cat > "$LOG/fake-reboot" <<'SH'
#!/system/bin/sh
d=${0%/*}
mode=$(cat "$d/reboot.mode") || exit 1
printf '%s %s\n' "$mode" "$*" >> "$d/reboot.log" || exit 1
exit "$mode"
SH
  push "$LOG/common" "$TOP/common"
  push "$LOG/gated-dd" "$TOP/gated-dd"
  for fixture in a1 a2 a2c a3 a4 a5 a5r a6 a7d a7q a7w; do
    p=$TOP/$fixture
    ab shell -n -T "umask 077; mkdir $p && cp $TOP/common $p/common && printf 0 > $p/reboot.mode"
    sed -e "s|^D=.*|D=$p|" -e "s|^J=.*|J=$p/journal|" \
        -e "s|^M=.*|M=$p/journal.init|" -e "s|^T=.*|T=$p/fake-recovery.img|" \
        -e "s|^PRIV=.*|PRIV=$p/rt-priv|" -e "s|^LF=.*|LF=$p/rt-lock|" \
        -e "s|^DIAG=.*|DIAG=$p/rt-diag.log|" -e "s|^RB=.*|RB=$p/fake-reboot|" \
        -e "s|^ORIG=.*|ORIG=$IMG|" -e 's/^HOLD=120$/HOLD=3/' \
        -e "/^ORIG=/r $LOG/hooks" "$TOOLS/rt-op.sh" > "$LOG/$fixture.op.sh"
    absent grep -nE '/dev/block|^RB=reboot' "$LOG/$fixture.op.sh"
    grep -nE '^(D|J|M|T|PRIV|LF|DIAG|RB|ORIG|BF|HOLD)=' "$LOG/$fixture.op.sh"
    [ "$(grep -cF "=$p" "$LOG/$fixture.op.sh")" = 8 ]
    grep -Fx "RB=$p/fake-reboot" "$LOG/$fixture.op.sh"
    grep -Fx "T=$p/fake-recovery.img" "$LOG/$fixture.op.sh"
    grep -Fx 'BF=/proc/sys/kernel/random/boot_id' "$LOG/$fixture.op.sh"
    grep -F 'dd if="$T" iflag=direct bs=1048576' "$LOG/$fixture.op.sh"
    push "$LOG/$fixture.op.sh" "$p/op.sh"
    push "$LOG/fake-reboot" "$p/fake-reboot"
    root "chmod 700 $p/fake-reboot && sh -n $p/op.sh && sha256sum $p/op.sh $p/fake-reboot"
    for pair in "$LOG/$fixture.op.sh:$p/op.sh" "$LOG/fake-reboot:$p/fake-reboot"; do
      f=${pair%%:*}; dest=${pair#*:}; sum=$(sha256sum < "$f"); sum=${sum%% *}
      root "sha256sum $dest" | grep -Fx "$sum  $dest"
    done
  done
}
step A0 a0
~~~

Expect `device`, `4.9.*`, `1`, `0`, matching `<64 hex>  <path>` hashes and the listed assignments. The forbidden-path grep prints nothing. Stop before executing any copy if an assignment, digest, syntax check or prerequisite differs. The installed comparison copy is never invoked.

### A1. Primitives and exclusive init — device idle on cable

~~~bash
step A1 rh a1 <<'SH'
. "$RH/common"
echo "$KSH_VERSION" | grep -F "MIRBSD KSH R59"
toybox --version | grep -F "toybox 0.8.12"
{ flock -x -n 9; } 9>>group.lock
hold() { flock -x -n 9; }
hold 9>>function.lock
rcis 1 sh -c 'exec 9>>exec.lock; flock -x -n 9 2>/dev/null'
for i in $(seq 1 20); do
  mkdir "race.$i"
  for j in 1 2 3 4 5 6; do
    ( while [ ! -e "race.$i/go" ]; do sleep 0.05; done
      if flock -x -n 9; then
        printf '%s\n' "$j" > "race.$i/win.$j"
        n=0
        while :; do
          set -- race."$i"/lose.*
          [ "$#" -eq 5 ] && break
          n=$((n+1)); [ "$n" -le 150 ] || exit 1; sleep 0.1
        done
      else
        : > "race.$i/lose.$j"
      fi
    ) 9>>"race.$i/lock" &
  done
  : > "race.$i/go"; wait
  set -- race."$i"/win.*; [ "$#" = 1 ]; [ -f "$1" ]
  set -- race."$i"/lose.*; [ "$#" = 5 ]; [ -f "$1" ]
  echo "round $i: one winner"
done
setsid sh -c 'sleep 8 & echo $! > child.pid; echo $$ > group.pid; sleep 1' &
waitfile group.pid; waitfile child.pid
g=$(cat group.pid); kid=$(cat child.pid)
sleep 2
kill -0 "$kid"; kill -0 -- "-$g"
n=0
while kill -0 -- "-$g" 2>/dev/null; do
  n=$((n+1)); [ "$n" -le 50 ]; sleep 0.2
done
echo "process group remained after its leader exited, then cleared"
printf '%s\n' one two three four | tail -n 4 | grep -xF -- three
printf 'a b' > unterminated
rcis 1 read -r line < unterminated
[ "$line" = 'a b' ]
set -f; set -- $line; set +f
[ "$#" = 2 ]; [ "$1" = a ]; [ "$2" = b ]
mkdir -p primitives/child; chmod 700 primitives
cp unterminated primitives/child/input
rm -rf primitives/child
dd if="$S" of="$T" bs=4194304 conv=fsync
fsync "$T"; sync
set -o pipefail
direct=$(dd if="$T" iflag=direct bs=1048576 | sha256sum)
echo "$direct" | grep -Fx "$H  -"
for id in first second; do (r=0; op init "$id" > "$id.out" || r=$?; echo "$r" > "$id.rc") & done
wait
cat first.out second.out first.rc second.rc
[ "$(cat first.rc second.rc | sort | tr '\n' ' ')" = '0 3 ' ]
cat first.out second.out | grep -x ok
cat first.out second.out | grep -xF 'refused: the journal or its marker exists'
cp "$J" journal.before; cp "$M" marker.before
rcis 3 op init third
cmp "$J" journal.before; cmp "$M" marker.before
grep -Ex "(first|second) init $B" "$J"; [ "$(wc -l < "$J")" -eq 1 ]
grep -Fx "lock $(stat -c '%d:%i' "$L")" "$M"
stateis clear
SH
~~~

Expect mksh R59 and toybox 0.8.12, rc 1 from the close-on-exec form, 20 `one winner` lines, and usable group/function redirections. The background sleep keeps the process group alive after its leader exits. Expect the direct hash `<S digest>  -`, one `ok` init (rc 0), one refusal (rc 3), subsequent init refusal with byte-identical files, and `state clear`. Stop on any deviation. A3 exercises fd 9 lifetime through the actual worker.

### A2. Competing claims — device idle on cable

~~~bash
step A2 rh a2 <<'SH'
. "$RH/common"
seed; op init i
for i in $(seq 1 10); do
  a=a$i; b=b$i
  op dispatch "$a" restore "$B"; op dispatch "$b" restore "$B"
  for id in "$a" "$b"; do
    ( while [ ! -e "go.$i" ]; do sleep 0.05; done
      rc=0; op exec restore "$id" "$B" "$S" "$H" || rc=$?
      echo "$rc" > "$id.rc"
    ) &
  done
  : > "go.$i"; wait
  [ "$(cat "$a.rc")" = 3 ]; [ "$(cat "$b.rc")" = 0 ]
  grep -Ex "$b start restore [1-9][0-9]* $B $H (-|$a)" "$J"; grep -Fx "$b done restore $H" "$J"
  absent grep -F "$a start " "$J"
  show "$a"
  grep -E "^id $a (failed superseded rejected=0|cancelled $b rejected=1 last=not-dispatched)$" status
  grep -qx 'state clear' status
done
[ "$(grep -cF ' start restore ' "$J")" -eq 10 ]
[ ! -f "$G" ] || cat "$G"
SH
~~~

Expect exactly ten `start restore` records, all `b1` through `b10`, with matching `done` and clear state after each. An older `a` either records `failed restore superseded` or is cancelled in `b`'s `start` and its late worker records only a diagnostic rejection. Stop if an `a` starts, a `b` fails to finish or a refusal appears as a journal verb.

### A2b. Fenced verification — device idle on cable

~~~bash
step A2b rh a2 <<'SH'
. "$RH/common"
other=1111111111111111111111111111111111111111111111111111111111111111
cp "$J" journal.before
op verify "$B" "$H" > verify.ok; cat verify.ok
grep -Fx 'state clear' verify.ok; grep -F 'gen ' verify.ok
grep -Fx "recovery $H" verify.ok; grep -Fx ok verify.ok; cmp "$J" journal.before
rcis 3 op verify "$B" "$other" > verify.bad; cat verify.bad
grep -Fx mismatch verify.bad
op dispatch fenced restore "$B"
rcis 3 op verify "$B" "$H" > verify.open; cat verify.open
grep -Fx 'refused: the journal is dispatched (something is dispatched or open)' verify.open
absent grep '^recovery ' verify.open
restore fenced2
op verify "$B" "$H" > verify.closed; cat verify.closed
grep -Fx "gen $(wc -l < "$J" | tr -d ' ') $(tail -n 1 "$J")" verify.closed
grep -Fx ok verify.closed
grep -Fx "dd if=$T iflag=direct bs=1048576" io.log
before=$(stat -c '%d:%i' "$L")
( flock -x -n 9 && printf '%s\n' held > held && exec sleep 30 ) 9>>"$L" & hp=$!
waitfile held
t=$SECONDS
rcis 75 op verify "$B" "$H" > verify.busy; cat verify.busy
[ "$((SECONDS-t))" -ge 9 ]; [ "$((SECONDS-t))" -lt 15 ]
grep -Fx busy verify.busy
[ "$(stat -c '%d:%i' "$L")" = "$before" ]
kill -TERM "$hp"; wait "$hp" || :
stateis clear
SH
~~~

Expect clear, generation, scratch digest and `ok` on a match, `mismatch` on a different digest, refusal without a recovery line for the open dispatch, a new generation after restore, and `busy` after about 10 seconds with the lock inode unchanged. Stop on any deviation, including a missing direct-read trace.

### A2c. Restart helper outcomes — device idle on cable

~~~bash
step A2c rh a2c <<'SH'
. "$RH/common"
seed; op init i
mv fake-reboot helper.saved
op dispatch missing reboot-recovery "$B"
rcis 3 op exec reboot-recovery missing "$B"
grep -Fx 'missing failed reboot-recovery no-reboot-cmd' "$J"
mv helper.saved fake-reboot; chmod 600 fake-reboot
op dispatch nonexec reboot-recovery "$B"
rcis 3 op exec reboot-recovery nonexec "$B"
grep -Fx 'nonexec failed reboot-recovery no-reboot-cmd' "$J"
absent grep -E '^(missing|nonexec) (start|requested) ' "$J"
[ ! -e reboot.log ]; [ ! -e "$G" ]
chmod 700 fake-reboot
echo 127 > reboot.mode
op dispatch badexec reboot-recovery "$B"
op exec reboot-recovery badexec "$B"
grep -Fx '127 recovery' reboot.log
grep -Fx "badexec requested reboot-recovery $B" "$J"
grep -Ex 'badexec rejected reboot-recovery [1-9][0-9]* reboot-cmd-exec' "$G"
absent grep -E '^badexec (failed|launched) ' "$J" "$G"
stateis reboot-pending badexec
grep -Fx 'id badexec requested rejected=1 last=reboot-cmd-exec' status
# reboot-system is admitted while reboot-recovery is pending; this helper still only logs.
echo 1 > reboot.mode
op dispatch launched reboot-system "$B"
op exec reboot-system launched "$B"
grep -Fx '1 ' reboot.log
grep -Fx "launched requested reboot-system $B" "$J"
grep -Ex 'launched launched reboot-system [1-9][0-9]*' "$G"
grep -Ex 'launched rejected reboot-system [1-9][0-9]* reboot-cmd' "$G"
stateis reboot-pending launched
grep -Fx 'id launched requested rejected=1 last=reboot-cmd launched' status
op confirm "$B"; absent grep -F ' confirmed ' "$J"
op dispatch blocked restore "$B"
rcis 3 op exec restore blocked "$B" "$S" "$H"
grep -Fx 'blocked failed restore reboot-pending' "$J"
cmp "$S" "$T"; [ ! -e io.log ]
stateis reboot-pending
SH
~~~

Missing and non-executable helpers produce a `failed … no-reboot-cmd` closing record for the existing dispatch, with no `start`, `requested` or helper call. A quick 127 leaves `requested` with `last=reboot-cmd-exec` and no `launched`. Exit 1 leaves `requested` with the diagnostic `launched` and `last=reboot-cmd`. Both remain pending on the current boot. Stop if either launch is treated as confirmation or a restore touches the scratch slot. B3 checks the host deadline and final fence for an unconfirmed launch.

### A3. Kill the writer shell while its child holds fd 9 — device idle on cable

The gated child pauses the scratch `dd` before executing real toybox `dd`. It releases on a scratch flag or times out after about a minute.

~~~bash
step A3 rh a3 <<'SH'
. "$RH/common"
op init i
head -c 4096 /dev/zero > "$T"
: > gate-write
op dispatch killed restore "$B"
sh "$O" exec restore killed "$B" "$S" "$H" & wp=$!
waitfile dd.pid; dp=$(cat dd.pid)
grep -Fx "killed start restore $wp $B $H -" "$J"
kill -KILL "$wp"; wait "$wp" || :
kill -0 "$dp"
stateis running killed
grep -Fx 'lock held' status
rcis 3 op exec restore killed "$B" "$S" "$H"
grep -Ex 'killed rejected restore [1-9][0-9]* busy' "$G"
rcis 75 op abandon killed "$B" > busy.out; cat busy.out
grep -Fx busy busy.out
: > release-dd
n=0
while ! (flock -x -n 9) 9>>"$L"; do n=$((n+1)); [ "$n" -le 100 ]; sleep 0.1; done
stateis dead killed
grep -Fx 'lock free' status
cmp "$S" "$T"
op abandon killed "$B"
stateis unresolved killed
grep -Fx 'slot unresolved killed' status
op verify "$B" "$H" settle > settled; cat settled
grep -Fx 'resolved settle' settled
grep -Fx "settle verified $H $B" "$J"
stateis clear
SH
~~~

Expect `running` and `lock held` after the parent dies, a diagnostic `busy` for a second exec and rc 75 `busy` for abandon. Once the child releases fd 9 expect `dead`, then `unresolved` after abandon, then a `verified` record and `clear`. Stop if another worker acquires the lock while the child lives, or state clears before fenced verification.

### A4. Lock identity and file type — device idle on cable

~~~bash
step A4 rh a4 <<'SH'
. "$RH/common"
op init i
cp "$M" marker.saved
ino=$(stat -c %i "$L")
printf 'lock 0:%s\n' "$ino" > "$M"
stateis clear; grep -Fx 'lock free' status
cp marker.saved "$M"
# Switch the scratch path between the fd and path stat calls.
: > swap-stat
rcis 3 op dispatch live restore "$B" > refusal; cat refusal
grep -Fx 'refused: the lock file is not the one the journal was initialized with (manual repair: run sheet)' refusal
[ "$(stat -c %i lock.saved)" = "$ino" ]
[ "$(stat -c %i "$L")" != "$ino" ]
stateis clear; grep -Fx 'lock replaced' status
rcis 3 op dispatch wronginode restore "$B"
opline=$(wc -l < "$J"); [ "$opline" -eq 1 ]; cmp marker.saved "$M"
mv "$L" lock.replacement
mkdir "$L"
rcis 3 op state "$B" > wrongtype; cat wrongtype
grep -Fx "refused: the lock file $L is not a regular file" wrongtype
rmdir "$L"; ln -s "$RH/lock.saved" "$L"
rcis 3 op state "$B" > wrongtype; cat wrongtype
grep -Fx "refused: the lock file $L is not a regular file" wrongtype
rm "$L"; mv lock.saved "$L"
stateis clear; grep -Fx 'lock free' status
SH
~~~

Expect a different marker device number to pass with the same inode. Expect admin rc 3 and `lock replaced` when the scratch path points at a different inode, with the marker and journal untouched. A directory or symlink produces the exact type refusal. The final move restores the original scratch inode. Stop if either identity comparison admits the replacement or an admin append succeeds. Only this fixture deliberately changes the scratch lock path.

### A5. Journal append failures — device idle on cable

An append uses `fsync` of the journal, then global `sync`, then `tail -c` and `cmp` against the record including its newline. These checks and the pre-write checks on `dispatched` and `start` do not prove persistence across power loss on f2fs with `fsync_mode=nobarrier`. Replay and a final fenced hash cover that uncertainty. Run the byte test even on a filesystem that refuses the immutable attribute.

~~~bash
a5() {
  rh a5 <<'SH'
. "$RH/common"
seed; op init i
op dispatch torn restore "$B"
: > short-start-read
rcis 4 op exec restore torn "$B" "$S" "$H"
[ ! -e io.log ]; rm short-start-read
stateis dead torn
absent grep -F 'torn done ' "$J"
op abandon torn "$B"
stateis unresolved torn
op verify "$B" "$H" firstcheck

if chattr +i "$J"; then
  trap 'chattr -i "$J" 2>/dev/null || :' EXIT
  rcis 4 op dispatch frozen restore "$B" > freeze.out; cat freeze.out
  grep -Fx 'journal write failed' freeze.out
  absent grep -F 'frozen dispatched ' "$J"
  chattr -i "$J"
else
  echo 'SKIP immutable subcases: chattr +i refused on scratch journal'
  exit 0
fi

: > gate-write
op dispatch noend restore "$B"
sh "$O" exec restore noend "$B" "$S" "$H" & wp=$!
waitfile dd.pid
chattr +i "$J"
: > release-dd
rcis 4 wait "$wp"
chattr -i "$J"
absent grep -F 'noend done ' "$J"
cmp "$S" "$T"
grep -Fx "dd if=$T iflag=direct bs=1048576" io.log
stateis dead noend
op abandon noend "$B"
stateis unresolved noend
op verify "$B" "$H" secondcheck
stateis clear
SH
  rh a5r <<'SH'
. "$RH/common"
op init i
if chattr +i "$J"; then chattr -i "$J"
else echo 'SKIP immutable subcases: chattr +i refused on scratch journal'; exit 0
fi
trap 'chattr -i "$J" 2>/dev/null || :' EXIT
op dispatch rfreeze reboot-recovery "$B"
: > freeze-after-start
rcis 4 op exec reboot-recovery rfreeze "$B"
chattr -i "$J"
grep -E "^rfreeze start reboot-recovery [1-9][0-9]* $B - -$" "$J"
absent grep -E '^rfreeze (failed|requested) ' "$J"
[ ! -e reboot.log ]
stateis dead rfreeze
op abandon rfreeze "$B"
stateis clear
SH
}
step A5 a5
~~~

Expect rc 4 for the shortened read-back and no slot I/O. Where `chattr +i` works, expect rc 4 for the blocked dispatch, terminal append and request append. The completed scratch write with no `done` is `dead`, then `unresolved` after abandon. A reboot `start` with no `requested` is `dead`, with no helper call or attempted `failed` closing record. The immutable skip is allowed only when the initial attribute test refuses. Stop for any other failure, including inability to remove an applied attribute.

### A6. Replay damage — device idle on cable

~~~bash
step A6 rh a6 <<'SH'
. "$RH/common"
op init i
cp "$J" good.j; cp "$M" good.m
bad() { stateis damaged; grep -Fx "error $1" status; cp good.j "$J"; cp good.m "$M"; }
printf 'x dispatche restore %s\n' "$B" >> "$J"; bad 'line 2: unknown verb'
printf 'r dispatched reboot-recovery %s\nr start reboot-recovery 999 %s - -\nr requested reboot-recovery %s\nr confirmed reboot-recovery %s\n' "$B" "$B" "$B" "$B" >> "$J"
bad 'line 5: bad confirm'
printf 'x dispatched restore %s' "$B" >> "$J"; bad "the journal's last byte is not a newline"
older=aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa
[ "$older" != "$B" ]
printf 'i init %s\nx dispatched restore %s\ny dispatched restore %s\n' "$older" "$B" "$older" > "$J"
bad 'line 3: boot goes back'
printf 'x dispatched restore %s\nx dispatched restore %s\n' "$B" "$B" >> "$J"; bad 'line 3: bad dispatch'
printf '\000' >> "$J"; bad 'the journal holds a NUL byte'
printf '\000\000\000\n' >> "$J"; bad 'the journal holds a NUL byte'
rm "$M"; bad 'the journal has no init marker'
rm "$J"; bad 'the journal is missing although it was initialized'
ino=$(stat -c %i "$L")
for marker in "lock 0:$ino:1" "lock d:$ino" "lock 0:$ino "; do
  printf '%s\n' "$marker" > "$M"; bad 'the init marker does not record the lock file'
done
printf 'lock 0:%s' "$ino" > "$M"; bad 'the init marker does not record the lock file'
printf 'lock 0:%s\n\n' "$ino" > "$M"; bad 'the init marker does not record the lock file'
rm "$J" "$M"; stateis uninitialized
grep -Fx 'error the journal is not initialized' status
cp good.j "$J"; cp good.m "$M"; stateis clear
SH
~~~

Expect the printed `state damaged` and corresponding error for each corrupt fixture. A malformed marker also prints `lock replaced`. Expect `uninitialized` only with both files absent and `clear` after restoring both baseline copies. Stop if any damaged fixture is accepted or a lone record is treated as never initialized.

### A7. Delayed dispatches across a normal restart — device idle on cable

~~~bash
a7() {
  b0=$(bootid); bootok "$b0"; echo "$b0" > "$LOG/A7-boot-before"
  rh a7d <<'SH'
. "$RH/common"
op init i; op dispatch late reboot-recovery "$B"; stateis dispatched
SH
  rh a7w <<'SH'
. "$RH/common"
seed; op init i; op dispatch oldwrite restore "$B"; stateis dispatched
SH
  rh a7q <<'SH'
. "$RH/common"
op init i; op dispatch pending reboot-recovery "$B"; op exec reboot-recovery pending "$B"
stateis reboot-pending pending
grep -Fx 'id pending requested rejected=0 launched' status
op confirm "$B"; absent grep -F ' confirmed ' "$J"
grep -Fx '0 recovery' reboot.log
SH
  printf 'Normal reboot on %s from %s\n' "$SERIAL" "$b0"
  ab reboot
  timeout 180 "$ADB" -s "$SERIAL" wait-for-device
  for i in {1..90}; do
    b1=$(bootid) || b1=
    completed=$(ab shell -n -T getprop sys.boot_completed | tr -d '\r') || completed=
    if bootok "$b1" && [ "$b1" != "$b0" ] && [ "$completed" = 1 ]; then break; fi
    sleep 2
  done
  bootok "$b1"; [ "$b1" != "$b0" ]; [ "$completed" = 1 ]
  echo "$b1" > "$LOG/A7-boot-after"
  ab shell -n -T uname -r | tr -d '\r' | grep '^4\.9\.'
  root "printf %s $b0 > $TOP/a7d/old-boot"
  rh a7d <<'SH'
. "$RH/common"
old=$(cat old-boot)
stateis clear late
rcis 3 op exec reboot-recovery late "$old"
grep -Fx 'late failed reboot-recovery stale-boot' "$J"
[ ! -e reboot.log ]
stateis clear late
grep -Fx 'id late failed stale-boot rejected=0' status
SH
  rh a7q <<'SH'
. "$RH/common"
stateis reboot-happened pending
op confirm "$B" > confirm.out; cat confirm.out
grep -Fx 'confirmed pending' confirm.out
grep -Fx "pending confirmed reboot-recovery $B" "$J"
[ "$(cat reboot.log)" = '0 recovery' ]
stateis clear pending
SH
  rh a7w <<'SH'
. "$RH/common"
stateis unresolved oldwrite
grep -Fx 'id oldwrite unresolved boot-changed rejected=0' status
grep -Fx 'slot unresolved oldwrite' status
old=$(awk '$1 == "oldwrite" {print $4}' "$J")
rcis 3 op exec restore oldwrite "$old" "$S" "$H"
grep -Ex 'oldwrite rejected restore [1-9][0-9]* not-dispatched' "$G"
[ ! -e io.log ]
op verify "$B" "$H" afterreboot
grep -Fx "afterreboot verified $H $B" "$J"
stateis clear
SH
}
step A7 a7
~~~

Expect a different valid boot ID and normal 4.9. The stale restart dispatch does not count as open and its late worker records `failed reboot-recovery stale-boot` without calling its helper. The separate pending request becomes `reboot-happened` and only then journals `confirmed`. The stale restore becomes `unresolved boot-changed` on replay, with no write, and a fenced verify of the original scratch hash resolves it. Stop if the boot does not change, the phone does not return normally, a stale helper runs or either kind of dispatch is misclassified.


## B. Windows checks

### B1. Capture job and supervisor — no phone required

~~~bash
b1() {
  mkdir "$LOG/harness"
  for f in capture-launcher-test.sh capture-supervisor-wintest.sh run-trial-test.sh modem-m1-run-test.sh; do
    ssh -n -o BatchMode=yes root@10.0.1.7 "cat /mnt/ssd/modem1-romram/$f" > "$LOG/harness/$f"
    bash -n "$LOG/harness/$f"
  done
  (cd "$LOG/harness"; sha256sum -c - <<'SUM'
21f7486104e650e4803e5e3e6c584de893de6a177e16fc3472d0bfd42ddde272  capture-launcher-test.sh
ddf717ded68ced6c9e96edd3858a20efcdb64b87426f720e767606a08f31a7ab  capture-supervisor-wintest.sh
d4734525ad2466fd2b648bfd2003089a1d466d890e24fa5e7a020e16b5c1e490  run-trial-test.sh
f21d4ab76a659ee41cc8b7b46bb96e924e6f32308cd4a45bbb19df552707556e  modem-m1-run-test.sh
SUM
  )
  first=$(grep -nF 'WriteAllText($PidFile, "$PID nojob' "$TOOLS/capture-launcher.ps1" | cut -d: -f1)
  compile=$(grep -nF 'Add-Type -TypeDefinition' "$TOOLS/capture-launcher.ps1" | cut -d: -f1)
  ready=$(grep -nF 'WriteAllText($PidFile, "$PID job' "$TOOLS/capture-launcher.ps1" | cut -d: -f1)
  [ "$first" -lt "$compile" ]; [ "$compile" -lt "$ready" ]
  output=$(bash "$LOG/harness/capture-launcher-test.sh" "$TOOLS" "$LOG/B1-launcher") || { echo "$output"; return 1; }
  echo "$output"; grep -Fx 'capture-launcher-test: PASS 4 checks' <<< "$output"
  output=$(bash "$LOG/harness/capture-supervisor-wintest.sh" "$TOOLS" "$LOG/B1-supervisor") || { echo "$output"; return 1; }
  echo "$output"; grep -Fx 'capture-supervisor-wintest: PASS 8 checks' <<< "$output"
  for case in exits deadline stop orphan; do
    f=$LOG/B1-supervisor/$case/supervisor.log
    cat "$f"
    wp=$(awk '$1=="launcher" && $3=="job" {print $2}' "$f")
    [[ $wp =~ ^[0-9]+$ ]]
    grep -Fx "winpid $wp" "$f"
    absent grep -E '^(survivor|taskkill) ' "$f"
  done
}
step B1 b1
~~~

Expect both PASS lines. The launcher test checks that the child and grandchild disappear after the stop file, `taskkill /PID <launcher Windows PID> /F`, and independent capture exit. The supervisor test covers exit, deadline, stop and orphan cleanup. Look for `exit 0 <seconds>` and `tree job-closed` on natural exit, `timeout <seconds>` and `stopped` on deadline, `stop` and `stopped` on early stop. `launcher <PID> job` and `winpid <PID>` agree. `launcher <PID> nojob` can go by between polls. Source order establishes that the first report precedes `Add-Type`; the test does not need PowerShell compilation to stall. Stop for survivors, an unexpected forced stop, identity mismatch or failed assertion. B3's `r18d-winpid-late` case checks that a stop-time PID alone cannot authorize `taskkill`, even when the launcher ignores the stop file.

### B2. COM reopen — same idle COM adapter, no phone required

Use the COM adapter on the bench with no receiver that acts on capture protocol frames. Replace `<COMn>` with its Windows port name. The first capture opens and holds the port in the installed job launcher. The second attempts to reopen it immediately with the installed ROM-RAM capture. This is a COM availability test.

~~~bash
COM='<COMn>'
[[ $COM =~ ^COM[1-9][0-9]*$ ]]
b2() {
  d=$LOG/B2-work; mkdir "$d"
  powershell.exe -NoProfile -Command '[System.IO.Ports.SerialPort]::GetPortNames()' |
    tr -d '\r' | tee "$d/ports"
  grep -Fx "$COM" "$d/ports"
  export RH_COM="$COM"
  cat > "$d/hold.ps1" <<'PS'
param([int]$Seconds, [string]$Out)
$ErrorActionPreference = 'Stop'
$p = New-Object System.IO.Ports.SerialPort $env:RH_COM, 115200
$p.Open()
[System.IO.File]::WriteAllText($Out, "COM open`n")
Start-Sleep -Seconds $Seconds
$p.Close()
PS
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$TOOLS/capture-launcher.ps1")" \
    -Script "$(cygpath -w "$d/hold.ps1")" -Seconds 60 -Out "$(cygpath -w "$d/open")" \
    -PidFile "$(cygpath -w "$d/pid")" -StopFile "$(cygpath -w "$d/stop")" > "$d/holder.log" 2>&1 &
  holder=$!
  for i in {1..100}; do [ -s "$d/open" ] && break; sleep 0.1; done
  : > "$d/stop"
  wait "$holder" || :
  grep -Fx 'COM open' "$d/open"
  grep -Ex '[1-9][0-9]* job' "$d/pid"
  t=$SECONDS
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$CAP")" \
    -Seconds 30 -Out "$(cygpath -w "$d/reopen.bin")" -Port "$COM" |
    tr -d '\r' | tee "$d/reopen.log"
  echo "first reopen probe completed in $((SECONDS-t)) seconds"
  grep -E "^port $COM at " "$d/reopen.log"
  grep -E '^READY sent at ' "$d/reopen.log"
  grep -Ex 'done bytes=[0-9]+ probeSent=False' "$d/reopen.log"
  absent grep '^port: ' "$d/reopen.log"
}
step B2 b2
~~~

Expect `COM open`, `<PID> job`, `port COMn at …`, `READY sent at …` and `done bytes=<n> probeSent=False` on an idle adapter, with no `port:` exception. If the adapter is unavailable, stop and mark B2 blocked. If the first reopen reports a port error, preserve all lines and the `READY` timestamp if a retry succeeds within the 30-second probe. Otherwise record that the port stayed unavailable for the probe. Stop the rehearsal even if the timed retries reopen it.

### B3. Private copies, PC owner, updater refusal and host restart wait — no phone required

First invoke the installed runner with a fake absent transport. This reaches the device preflight after ownership and should clean up before its single unverified verdict. Then invoke it without ownership by holding a separate rehearsal lock through the real keeper. Run selected existing mock regressions against byte-identical copies of the installed scripts.

~~~bash
b3() {
  d=$LOG/B3-work; mkdir "$d" "$d/tmp" "$d/src" "$d/trial"
  cp "$BASE/modem-m0-r8/recovery.img" "$d/trial/"
  cp "$TOOLS/rt-op.sh" "$TOOLS/rt-journal.sh" "$TOOLS/run-trial.sh" \
    "$TOOLS/restore-after-hang.sh" "$TOOLS/capture-launcher.ps1" \
    "$BASE/modem-m1-r8/modem-m1-run.sh" "$d/src/"
  cat > "$d/absent-adb" <<'SH'
#!/bin/bash
printf 'adb %s\n' "$*" >> "$RH_CALLS"
echo 'error: no devices/emulators found' >&2
exit 1
SH
  chmod +x "$d/absent-adb"
  export RUN_TRIAL_ADB="$d/absent-adb" RTJ_OWNER_LOCK="$d/owner.lock" RH_CALLS="$d/adb.log"
  export TMPDIR="$d/tmp" EXPECT_CAP_SHA256="$CAPSHA"
  unset RT_OWNER_TOKEN
  : > "$RH_CALLS"
  result=0
  bash "$TOOLS/run-trial.sh" "$d/trial" 1 "$CAP" "$IMG" > "$d/absent.out" 2>&1 || result=$?
  cat "$d/absent.out"; echo "rc=$result"; [ "$result" = 3 ]
  grep -F 'private copy ' "$d/absent.out" | grep -F 'launcher pinned (5b9b0ca8)'
  grep -F 'refused: the phone is not on its normal 4.9 system (or not reachable)' "$d/absent.out"
  [ "$(grep -cE '^\[[0-9:]+\] RECOVERY MAY BE ARMED:' "$d/absent.out")" = 1 ]
  tail -1 "$d/absent.out" | grep -F 'RECOVERY MAY BE ARMED: the phone is not reachable on its normal 4.9 system'
  absent grep '^adb push ' "$RH_CALLS"
  [ -z "$(find "$TMPDIR" -maxdepth 1 \( -name 'rt-cap.*' -o -name 'rt-ctl.*' \) -print)" ]

  : > "$RH_CALLS"
  (
    set +e
    . "$TOOLS/rt-journal.sh"
    rtj_own rehearsal || exit 1
    rtj_owner_ok || exit 1
    [ "$(cat "$RTJ_OWNER_LOCK.owner")" = "$RT_OWNER_TOKEN" ] || exit 1
    bash -c '. "$1/rt-journal.sh"; rtj_own child && [ "$RTJ_INHERITED" = 1 ] && rtj_owner_ok' _ "$TOOLS" || exit 1
    env -u RT_OWNER_TOKEN bash "$TOOLS/run-trial.sh" "$d/trial" 1 "$CAP" "$IMG" 7>&- > "$d/owner-refusal.out" 2>&1
    result=$?
    exec 7>&-; wait "$RTJ_KEEPER"; rtj_cleanup
    [ "$result" = 1 ]
  )
  cat "$d/owner-refusal.out"
  grep -F 'refused: another tool owns the phone on this PC' "$d/owner-refusal.out"
  absent grep -E 'RECOVERY restored \(verified|RECOVERY MAY BE ARMED:' "$d/owner-refusal.out"
  [ ! -s "$RH_CALLS" ]
  [ -z "$(find "$TMPDIR" -maxdepth 1 \( -name 'rt-cap.*' -o -name 'rt-ctl.*' \) -print)" ]
  unset RUN_TRIAL_ADB RTJ_OWNER_LOCK RH_CALLS EXPECT_CAP_SHA256

  # Preserve the in-tree harness setup, selected cases and its original PASS/FAIL trailer.
  awk '
    rest && /^# ---- / { keep=0 }
    /^T=/ { rest=1; keep=($0 ~ /^T=(r18d-winpid-late|r18d-updater-journal|ps5-rah-no-push|ps5-status-no-push|r18e-owner-token-race|r18d-delayed-launch|r11-term-twice);/); if(keep) print $1 > "/dev/stderr" }
    !rest || keep || /^if \[ "\$fails" = 0 \]; then echo "run-trial-test:/ { print }
  ' "$LOG/harness/run-trial-test.sh" > "$d/selected.sh"
  awk '
    /^T=/ { rest=1; keep=($0 ~ /^T=r18e-refusal-result;/) }
    !rest || keep || /^if \[ \$fails != 0 \]/ || /^echo "modem-m1-run-test: PASS/ { print }
  ' "$LOG/harness/modem-m1-run-test.sh" > "$d/wrapper-selected.sh"
  bash -n "$d/selected.sh"; bash -n "$d/wrapper-selected.sh"
  RT_STOP_AT_FAIL=1 bash "$d/selected.sh" "$d/src" "$d/mocks" |
    tee "$d/mocks.log"
  grep -Fx 'run-trial-test: PASS 10 checks' "$d/mocks.log"
  for name in ps5-rah-no-push ps5-status-no-push r18d-updater-journal; do
    cat "$d/mocks/$name/out"
    absent grep -E 'RECOVERY restored \(verified|RECOVERY MAY BE ARMED:' "$d/mocks/$name/out"
  done
  bash "$d/wrapper-selected.sh" "$d/src" "$d/wrapper-mocks" | tee "$d/wrapper-mocks.log"
  grep -Fx 'modem-m1-run-test: PASS 1 checks' "$d/wrapper-mocks.log"
}
step B3 b3
~~~

Expect rc 3 for the absent phone, a private-copy line naming the capture and pinned launcher, the preflight refusal and one final `RECOVERY MAY BE ARMED` verdict. Both `rt-cap.*` and `rt-ctl.*` are gone. The owner contention run exits 1 with no slot verdict and no adb call. An inheritor has fd 7 plus the token, with both the main lock and token record held by the keeper. Its replacement publishes a fresh token; two matching reads around the contended record probe are required.

For the selected mocks expect PASS, including the unchanged boot and `reboot-done rc=4 (launched)` in `mocks/r18d-delayed-launch/trial/trial-progress.log`, `TRIAL INDETERMINATE` followed by the final unverified slot verdict in `mocks/r18d-delayed-launch/out`, and `fenced-after-reboot-wait` in `mocks/r18d-delayed-launch/events`. In the updater cases expect rc 3 before any `push` or journal mutation, normal action `refused: Lineage's recovery update is enabled …` or `status: NOT clear (…)` for `--status`, both without a slot verdict. The wrapper refusal case has one frozen `RESULT: rc=1; refused before touching the phone; RECOVERY not checked by this run`, no slot verdict, and no adb call; the inherited child's report during an owning invocation is a handoff check. The two-signal restart case stays in this fake transport. Stop if any assertion, verdict count, residue or call order differs.

## C. Attended M0 end-to-end rehearsal

**Owner present throughout C.** Start on idle, normal 4.9 Lineage with USB adb and the capture path ready. Use only the verified `modem-m0-r8` pack. Its prior warm run used 720 seconds of capture and returned by itself. Do not start any restorer while `run-trial.sh` is alive. If a run fails or the slot is unverified, stop the rehearsal and use the runner's final handoff and the owner's recovery procedure after it exits.

### C1. Pack, baseline and journal init — owner present, device idle on cable

~~~bash
verdict_ok() {
  file=$1
  [ "$(grep -cE '^\[[0-9:]+\] (RECOVERY restored \(verified |RECOVERY MAY BE ARMED:)' "$file")" = 1 ]
  tail -1 "$file" | grep -F "RECOVERY restored (verified $ORIG)"
}
status_clear() {
  bash "$TOOLS/restore-after-hang.sh" --status > "$1" 2>&1
  cat "$1"
  grep -F 'journal: clear' "$1"
  grep -F "RECOVERY $ORIG (verified under the phone's lock)" "$1"
  tail -1 "$1" | grep -F 'status: nothing open, RECOVERY the normal image'
  absent grep -E 'RECOVERY restored \(verified|RECOVERY MAY BE ARMED:' "$1"
}
c1() {
  for name in RUN_TRIAL_ADB RUN_TRIAL_TOOLS RUN_TRIAL_PS RUN_TRIAL_TASKKILL RUN_TRIAL_PROCROOT \
    RAH_ADB RAH_TOOLS RTJ_OWNER_LOCK RT_OWNER_TOKEN EXPECT_IMG_SHA256; do
    [ -z "${!name-}" ]
  done
  # Refuse if the chosen serial differs from the restorer's installed hard pin.
  pin=$(sed -n 's/^RTJ_S=//p' "$TOOLS/restore-after-hang.sh")
  [ "$SERIAL" = "$pin" ]
  ab get-state | tr -d '\r' | grep -Fx device
  ab shell -n -T uname -r | tr -d '\r' | grep '^4\.9\.'
  ab shell -n -T getprop sys.boot_completed | tr -d '\r' | grep -Fx 1
  prop=$(ab shell -n -T getprop persist.vendor.recovery_update | tr -d '\r')
  case "$prop" in ''|false|0) echo "updater off [$prop]" ;; *) echo "updater active [$prop]"; return 1 ;; esac
  bootok "$(bootid)"
  [ "$(bootid)" = "$(cat "$LOG/A7-boot-after")" ]
  root 'id -u' | grep -x 0
  root 'grep ^boot= /data/adb/modules/AshLooper/settings.prop' | grep -Fx boot=booted
  ab shell -n -T dumpsys power | tr -d '\r' | awk '/mWakefulness=/' > "$LOG/C1-power.txt"
  ab shell -n -T dumpsys display | tr -d '\r' | awk '/Display State=/' >> "$LOG/C1-power.txt"
  cat "$LOG/C1-power.txt"
  grep -E 'mWakefulness=Asleep([[:space:]]|$)' "$LOG/C1-power.txt"
  absent grep -E 'mWakefulness=(Awake|Dreaming)' "$LOG/C1-power.txt"
  grep -E 'Display State=OFF([[:space:]]|$)' "$LOG/C1-power.txt"
  ab shell -n -T dumpsys telephony.registry | tr -d '\r' | awk '/mCallState=/' > "$LOG/C1-call-state.txt"
  cat "$LOG/C1-call-state.txt"
  awk -F= '/mCallState=/ {n++; if ($NF !~ /^0[[:space:]]*$/) active=1} END {exit(!n || active)}' "$LOG/C1-call-state.txt"
  ab shell -n -T dumpsys battery | tr -d '\r' | awk '/^[[:space:]]*(level|scale):/' > "$LOG/C1-battery.txt"
  cat "$LOG/C1-battery.txt"
  awk '$1=="level:" {level=$2} $1=="scale:" {scale=$2} END {exit(scale!=100 || level<30 || level>100)}' "$LOG/C1-battery.txt"
  root 'sha256sum /dev/block/by-name/BOOT' > "$LOG/C1-boot.sha"
  grep -Ex '[0-9a-f]{64}  /dev/block/by-name/BOOT' "$LOG/C1-boot.sha"
  root 'sha256sum /dev/block/by-name/RECOVERY /data/local/tmp/bright-recovery.img' > "$LOG/C1-baseline.sha"
  cat "$LOG/C1-baseline.sha"
  grep -Fx "$ORIG  /dev/block/by-name/RECOVERY" "$LOG/C1-baseline.sha"
  grep -Fx "$ORIG  /data/local/tmp/bright-recovery.img" "$LOG/C1-baseline.sha"
  printf '%s  %s\n' "$CAPSHA" "$CAP" | sha256sum -c -
  sha256sum "$TOOLS/capture-launcher.ps1" | grep -E '^5b9b0ca8ce499e08f2493125bb3b43b46d5f03d581f742919b26071468d2d638 [ *]'
  (cd "$BASE/modem-m0-r8" && sha256sum -c SHA256SUMS)
  printf '%s  %s\n' "$IMG" "$BASE/modem-m0-r8/recovery.img" | sha256sum -c -
  tar -tf "$TOOLS/rollback/bright-recovery.tar" > "$LOG/C1-rollback.list"
  cat "$LOG/C1-rollback.list"
  rollback=$(grep -Ex '(\./)?recovery\.img' "$LOG/C1-rollback.list")
  readback=$(tar -xOf "$TOOLS/rollback/bright-recovery.tar" "$rollback" | sha256sum)
  [ "${readback%% *}" = "$ORIG" ]
  # Audit file presence before issuing init. Preserve an existing valid journal.
  if root '[ ! -e /data/local/tmp/rt-journal2 ] && [ ! -L /data/local/tmp/rt-journal2 ] && [ ! -e /data/local/tmp/rt-journal2.init ] && [ ! -L /data/local/tmp/rt-journal2.init ]'; then
    bash "$TOOLS/restore-after-hang.sh" --init-journal > "$LOG/C1-init.out" 2>&1
    cat "$LOG/C1-init.out"
    grep -F "journal initialized on boot $(bootid)" "$LOG/C1-init.out"
    verdict_ok "$LOG/C1-init.out"
  else
    root '[ -f /data/local/tmp/rt-journal2 ] && [ -f /data/local/tmp/rt-journal2.init ]'
    echo 'journal and marker already present; check them with --status'
  fi
  status_clear "$LOG/C1-status.out"
}
step C1 c1
~~~

Expect the updater off, the same normal boot reached in A7, `boot=booted`, screen off, no call, battery at least 30%, matching hashes for normal RECOVERY and the staged restore source, an intact M0 pack, the pinned capture and launcher and a verified rollback archive. Fresh init produces `journal initialized on boot <B>` and one last `RECOVERY restored (verified <ORIG>)` with rc 0. With an existing initialized journal, `--status` must establish it is clear. In both cases `--status` exits 0 with `status: nothing open, RECOVERY the normal image` last, and no slot verdict. Stop if any check fails, either file exists alone, or the journal is unresolved or open.

### C2. Full M0 trial — owner present

~~~bash
pack_copy() {
  mkdir "$1"
  cp "$BASE/modem-m0-r8/"{recovery.img,manifest.json,SHA256SUMS} "$1/"
  (cd "$1" && sha256sum -c SHA256SUMS)
}
run_m0() {
  ANDROID_SERIAL="$SERIAL" EXPECT_CAP_SHA256="$CAPSHA" \
    bash "$TOOLS/run-trial.sh" "$1" 720 "$CAP" "$IMG"
}
full_journal() {
  awk -v img="$IMG" -v orig="$ORIG" '
    $2=="dispatched" && $3=="flash" { f=$1; b=$4; p=1 }
    p==1 && $1==f && $2=="start" && $3=="flash" && $5==b && $6==img {p=2}
    p==2 && $1==f && $2=="done" && $3=="flash" && $4==img {p=3}
    p==3 && $2=="dispatched" && $3=="reboot-recovery" && $4==b {r=$1; p=4}
    p==4 && $1==r && $2=="start" && $3=="reboot-recovery" && $5==b {p=5}
    p==5 && $1==r && $2=="requested" && $3=="reboot-recovery" && $4==b {p=6}
    p==6 && $1==r && $2=="confirmed" && $3=="reboot-recovery" && $4!=b {n=$4; p=7}
    p==7 && $2=="dispatched" && $3=="restore" && $4==n { s=$1; p=8 }
    p==8 && $1==s && $2=="start" && $3=="restore" && $5==n && $6==orig {p=9}
    p==9 && $1==s && $2=="done" && $3=="restore" && $4==orig {p=10; print "confirmed boot", b, "->", n}
    END {exit(p!=10)}
  ' "$1"
}
c2() {
  d=$LOG/C2-pack; pack_copy "$d"
  : > "$d/runner.out"
  run_m0 "$d" > "$d/runner.out" 2>&1 &
  pid=$!
  tail --pid="$pid" -n +1 -F "$d/runner.out" &
  t=$!
  rc=0; wait "$pid" || rc=$?
  wait "$t" || :
  echo "runner rc=$rc"; [ "$rc" = 0 ]
  cat "$d/journal-tail.txt" "$d/supervisor.log"
  full_journal "$d/journal-tail.txt"
  grep -Ex 'launcher [1-9][0-9]* job' "$d/supervisor.log"
  grep -Ex 'exit 0 [0-9]+' "$d/supervisor.log"
  grep -Fx 'tree job-closed' "$d/supervisor.log"
  absent grep -E '^(timeout|survivor|taskkill) ' "$d/supervisor.log"
  grep -E 'done bytes=[1-9][0-9]* probeSent=True' "$d/capture.log"
  grep -aE 'crownlte-diag: ROMRAM container outer_pid=[0-9]+ started' "$d/serial-ready.bin"
  verdict_ok "$d/runner.out"
}
step C2 c2
~~~

Expect flash dispatch, start and done with `<IMG>` on the original boot, restart dispatch/start/requested, then confirmed on a different boot, followed by restore dispatch/start/done with `<ORIG>` on that new boot. The capture exits 0 in its job, has bytes, sends PROBE/START and contains the container-start record. An optional `reboot-done rc=4 (launched)` means only the helper launched; `reboot-done rc=4 (no-answer)` means the adb transport dropped before the answer, usually because the restart was already under way. Both are unconfirmed. The journal's `confirmed` with a different boot ID is the evidence for the restart. Expect runner rc 0 and exactly one last `RECOVERY restored (verified <ORIG>)`. Stop if the return, journal sequence, capture evidence or verdict differs.

### C3. Independent real-slot reads — owner present, device idle after C2

~~~bash
c3() {
  root 'sha256sum /dev/block/by-name/RECOVERY' |
    grep -Fx "$ORIG  /dev/block/by-name/RECOVERY"
  root 'set -o pipefail; dd if=/dev/block/by-name/RECOVERY iflag=direct bs=1048576 | sha256sum' |
    grep -Fx "$ORIG  -"
  root 'sha256sum /dev/block/by-name/BOOT' > "$LOG/C3-boot.sha"
  cmp "$LOG/C1-boot.sha" "$LOG/C3-boot.sha"
  status_clear "$LOG/C3-status.out"
}
step C3 c3
~~~

Expect both full hashes to be `<ORIG>` and `status: nothing open, RECOVERY the normal image` last with rc 0. The second command performs the independent O_DIRECT read as root through USB adb. The BOOT digest must match C1. Stop if any pipeline fails, a digest differs or the journal is open. Keep C2's `journal-tail.txt` and the step logs.

### C4. One TERM during flash — owner present

The observer below issues only read commands. It watches the last record for a new flash's `start` and signals the main Git Bash runner PID once. Polling is bounded. A missed window fails the test; the invocation is then allowed to exit and report its result.

~~~bash
interrupt_m0() {
  local d=$1 event=$2 marker pid observer runner_rc=0 sent=0
  pack_copy "$d"
  marker=$d/observed-journal-line
  timeout 180 "$ADB" -s "$SERIAL" shell -n -T \
    "su -c 'while :; do line=\$(tail -n 1 /data/local/tmp/rt-journal2); case \"\$line\" in *\" $event \"*) printf \"%s\\n\" \"\$line\"; exit 0;; esac; sleep 0.05; done'" \
    > "$marker" 2> "$d/observer.err" &
  observer=$!
  ANDROID_SERIAL="$SERIAL" EXPECT_CAP_SHA256="$CAPSHA" \
    bash "$TOOLS/run-trial.sh" "$d" 720 "$CAP" "$IMG" > "$d/runner.out" 2>&1 &
  pid=$!
  echo "run-trial PID $pid"
  while kill -0 "$pid" 2>/dev/null && kill -0 "$observer" 2>/dev/null && [ ! -s "$marker" ]; do sleep 0.05; done
  if [ -s "$marker" ]; then
    cat "$marker"
    if kill -TERM "$pid"; then echo "sent one TERM to $pid"; sent=1; fi
  fi
  wait "$observer" || :
  wait "$pid" || runner_rc=$?
  cat "$d/runner.out"
  echo "runner rc=$runner_rc"
  [ "$sent" = 1 ]; [ "$runner_rc" = 143 ]
  verdict_ok "$d/runner.out"
  cat "$d/journal-tail.txt"
}
c4() {
  d=$LOG/C4-pack
  interrupt_m0 "$d" 'start flash'
  grep -F 'interrupted (TERM) during flash: finishing it first' "$d/runner.out"
  awk -v img="$IMG" -v orig="$ORIG" '
    NR==FNR { f=$1; next }
    $1==f && $2=="done" && $3=="flash" && $4==img { started=1 }
    started && $2=="requested" && $3=="reboot-recovery" { bad=1 }
    started && $2=="done" && $3=="restore" && $4==orig { restored=1 }
    END { exit(!(started && restored && !bad)) }
  ' "$d/observed-journal-line" "$d/journal-tail.txt"
  status_clear "$LOG/C4-status.out"
}
step C4 c4
~~~

Expect `interrupted (TERM) during flash: finishing it first`, then `done flash <IMG>` and a later `done restore <ORIG>`, no restart request from this run, rc 143 and one last verified verdict. A missing observation, premature or extra signal, or missing restore is a stop. Check the journal is clear.

### C5. One TERM after the restart request — owner present

The same observer triggers on this run's `requested reboot-recovery` record. Its pattern accepts delivery during the request's host wait or just after that wait while the runner follows the phone. The capture can stop before the trial container starts; the phone's independent return timer and confirmed new boot are required here. Send only the one TERM in the command.

~~~bash
c5() {
  d=$LOG/C5-pack
  interrupt_m0 "$d" 'requested reboot-recovery'
  grep -E 'interrupted \(TERM\) (after the reboot request: following the phone|during the reboot request: waiting for a new boot and return)' "$d/runner.out"
  cat "$d/supervisor.log"
  grep -Fx stop "$d/supervisor.log"
  grep -Fx stopped "$d/supervisor.log"
  absent grep '^survivor ' "$d/supervisor.log"
  full_journal "$d/journal-tail.txt"
  id=$(awk '{print $1}' "$d/observed-journal-line")
  grep -F "$id confirmed reboot-recovery " "$d/journal-tail.txt"
  status_clear "$LOG/C5-status.out"
}
step C5 c5
~~~

Expect an acknowledged TERM during or after the request, capture stop with the job closed, return on a different boot, confirmation of the observed request, restore and rc 143 with one last verified verdict and a clear journal. Stop if the observer misses the request, if the capture survives, or if restart or restore is unverified. The second-signal case (rc 3 and `RECOVERY MAY BE ARMED`) is exercised only in B3's mock run.

Resume sleep trials and M1 only after all required A, B and C checks pass.
