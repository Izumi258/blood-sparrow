"""Build a Godot Windows resource pack from a committed revision in isolation."""
import io
from pathlib import Path
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / ".work"
ENGINE = ROOT / ".tools/Godot_v4.5.1-stable_win64_console.exe"
SOURCES = [
    "project.godot", ":(glob)*.gd", ":(glob)*.tscn", "demo", "ui", "rules", "audio",
    "assets/models", "assets/audio/score", "assets/audio/ui",
    "art/source/tiles28/vendor/LICENSE.txt",
]
PRESET = """[preset.0]
name="Windows"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="assets/models/tenbou/*.obj,assets/audio/ui/LICENSE.txt,art/source/tiles28/vendor/LICENSE.txt"
exclude_filter="assets/audio/bgm/*,assets/audio/calls/*,tests/*"
script_export_mode=2

[preset.0.options]
binary_format/architecture="x86_64"
"""


def verify(pack):
    with zipfile.ZipFile(pack) as z:
        names = set(z.namelist())
        required = {"assets/models/tenbou/" + v + ".obj" for v in ("100", "1k", "5k", "10k")}
        required.update(["project.binary", "ui/menu.tscn.remap", "demo/table.tscn.remap",
                         "assets/audio/ui/LICENSE.txt", "art/source/tiles28/vendor/LICENSE.txt",
                         "assets/models/mahjong/tile28.glb.import"])
        for song in ("felt", "stake"):
            required.add("assets/audio/score/" + song + ".ogg.import")
        forbidden = [p for p in names if p.startswith(("assets/audio/bgm/", "assets/audio/calls/", "tests/"))
                     or ".mp3" in p.lower()]
        empty = [p for p in required & names if not z.getinfo(p).file_size]
        crc_error = z.testzip()
        if required - names or forbidden or empty or crc_error:
            raise RuntimeError(f"Missing {required - names}, forbidden {forbidden}, empty {empty}, CRC {crc_error}")


def build():
    WORK.mkdir(exist_ok=True)
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    archive = subprocess.check_output(["git", "archive", "--format=zip", revision, "--", *SOURCES], cwd=ROOT)
    with tempfile.TemporaryDirectory(dir=WORK) as folder:
        stage = Path(folder)
        with zipfile.ZipFile(io.BytesIO(archive)) as z:
            z.extractall(stage)
        # The stick renderer parses OBJ groups itself and needs the original bytes.
        for obj in (stage / "assets/models/tenbou").glob("*.obj"):
            obj.with_suffix(".obj.import").write_text('[remap]\nimporter="keep"\n', encoding="utf8")
        (stage / "export_presets.cfg").write_text(PRESET, encoding="utf8")
        engine = [str(ENGINE), "--headless", "--path", str(stage), "--log-file", str(WORK / "pack.log")]
        subprocess.run([*engine, "--import"], check=True)
        pack = stage / "sihe.zip"
        subprocess.run([*engine, "--export-pack", "Windows", str(pack)], check=True)
        verify(pack)
        # Boot outside the source tree. Reject startup errors even if Godot exits with zero.
        log = WORK / "pack-table.log"
        subprocess.run([str(ENGINE), "--headless", "--main-pack", str(pack), "--log-file", str(log),
                        "--fixed-fps", "60", "--quit-after", "540", "res://demo/table.tscn",
                        "--", "--original-audio"], cwd=WORK, check=True, timeout=60)
        startup, ready, _ = log.read_text(encoding="utf8").partition("stage=deal.ready")
        if not ready or "ERROR:" in startup:
            raise RuntimeError(f"Table startup failed, see {log}")
        target = WORK / ("sihe-" + revision[:8] + ".zip")
        pack.replace(target)
        print("Verified", target)


if __name__ == "__main__":
    build()
