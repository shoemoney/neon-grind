"""Local regressions for capture and first-frame checks. No Godot, voice or GPU needed."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

HERE = Path(__file__).resolve().parent


class WalkthroughTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.out = Path(tmp.name)
        (self.out / "timing.json").write_text("{}")
        self.runner = self.out / "runner"
        self.runner.write_text("""#!/usr/bin/env bash
set -eu
log=$1
shift
for kv in "$@"; do export "${kv?}"; done
[ "$NG_THREADS" = 0 ]
echo "$CHAPTER" >> "$WALK_OUT/runs"
echo 'WALK done, missed: none' > "$log"
case "$MODE" in
  stop) touch "$WALK_OUT/STOP" ;;
  crash) exit 1 ;;
  missed) echo 'WALK done, missed: parry' > "$log" ;;
  missing) exit 0 ;;
esac
python3 - "$log" <<'PYRUN'
import json, os, sys
from pathlib import Path
chapters = json.loads(Path(os.environ["SCRIPT"]).read_text())["chapters"]
ids = os.environ["CHAPTER"].split(",")
only = os.environ["ONLY"]
shots = only.split(",") if only else [
    s for c in chapters if c["id"] in ids for line in c["lines"] for s in line["shots"]]
for shot in shots:
    Path(sys.argv[1]).with_name(shot + ".mp4").write_text("fresh")
PYRUN
""")
        self.runner.chmod(0o700)

    def film(self, mode, *chapters, shots="parry"):
        env = dict(os.environ, WALK_OUT=str(self.out), WALK_RUNNER=str(self.runner),
                   WALK_TRIES="1", WALK_PAR="1", WALK_PAUSE="0", WALK_ARGS="NG_THREADS=0",
                   SHOTS=shots, MODE=mode, SCRIPT=str(HERE / "script.json"))
        return subprocess.run([HERE / "walkthrough.sh", "film", *chapters], env=env,
                              text=True, capture_output=True, timeout=10)

    def test_groups(self):
        result = self.film("ok", shots="")
        self.assertEqual(result.returncode, 0, result.stderr)
        runs = (self.out / "runs").read_text().splitlines()
        self.assertEqual(len(runs), 7)
        ids = [c["id"] for c in json.loads((HERE / "script.json").read_text())["chapters"]]
        self.assertCountEqual(",".join(runs).split(","), ids)
        self.assertEqual((self.out / "shots/parry.mp4").read_text().strip(), "fresh")

    def test_selected_shots_run_once(self):
        result = self.film("ok", shots="parry,map")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len((self.out / "runs").read_text().splitlines()), 1)
        self.assertEqual({p.stem for p in (self.out / "shots").glob("*.mp4")}, {"parry", "map"})

    def test_failed_runs_cannot_reuse_old_footage(self):
        self.assertEqual(self.film("ok", "fight").returncode, 0)
        shot = self.out / "shots/parry.mp4"
        shot.write_text("old")
        for mode in ("crash", "missing", "missed", "stop"):
            with self.subTest(mode=mode):
                self.assertNotEqual(self.film(mode, "fight").returncode, 0)
                self.assertEqual(shot.read_text(), "old")
        self.assertNotEqual(self.film("ok", "fight").returncode, 0)
        self.assertEqual(len((self.out / "runs").read_text().splitlines()), 5)

    def test_undecodable_video_is_an_error(self):
        shots = self.out / "shots"
        shots.mkdir()
        (shots / "broken.mp4").write_bytes(b"truncated")
        result = subprocess.run([HERE / "walkthrough.sh", "check"], capture_output=True,
                                text=True, env=dict(os.environ, WALK_OUT=str(self.out)))
        self.assertEqual(result.returncode, 2)
        self.assertIn("broken.mp4", result.stderr)

    def test_single_bad_opening_frame(self):
        subprocess.run(["ffmpeg", "-v", "error", "-f", "lavfi", "-i",
                        "testsrc2=size=320x180:rate=60:duration=1.5", "-vf",
                        "drawbox=color=red:t=fill:enable='eq(n,0)'", self.out / "first.mp4"], check=True)
        result = subprocess.run([HERE / "walkthrough.sh", "check"], capture_output=True,
                                text=True, env=dict(os.environ, WALK_OUT=str(self.out)))
        self.assertEqual(result.returncode, 2)  # no shots in the expected directory yet
        (self.out / "first.mp4").rename(self.out / "shots/first.mp4")
        result = subprocess.run([HERE / "walkthrough.sh", "check"], capture_output=True,
                                text=True, env=dict(os.environ, WALK_OUT=str(self.out)))
        self.assertEqual(result.returncode, 1)
        self.assertRegex(result.stdout, r"first\s+JUMP\s+frame 0")


if __name__ == "__main__":
    unittest.main()
