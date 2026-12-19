"""Build a verified game pack. Pass --exe for a portable Windows x64 build."""
import argparse
import hashlib
import io
from pathlib import Path
import shutil
import subprocess
import tempfile
import zipfile

ROOT = Path(__file__).resolve().parents[1]
WORK = ROOT / ".work"
ENGINE = ROOT / ".tools/Godot_v4.5.1-stable_win64_console.exe"
TEMPLATE = ROOT / ".tools/4.5.1-windows_release_x86_64.exe"
TEMPLATE_SHA256 = "78ccc576e8f8bffd7ef6ad6f36ebd72a41e609a1052225a55b3407c96ea84065"
SOURCES = [
    "project.godot", ":(glob)*.gd", ":(glob)*.tscn", "demo", "ui", "rules", "audio",
    "assets/models", "assets/audio/score", "assets/audio/ui", ":(glob)assets/audio/tile/*.wav",
    "art/source/tiles28/vendor/LICENSE.txt",
]
PRESET = """[preset.0]
name="Windows"
platform="Windows Desktop"
runnable=true
export_filter="all_resources"
include_filter="assets/models/tenbou/*.obj,assets/audio/tile/*.wav,assets/audio/ui/LICENSE.txt,art/source/tiles28/vendor/LICENSE.txt"
exclude_filter="assets/audio/bgm/*,assets/audio/calls/*,tests/*"
script_export_mode=2

[preset.0.options]
binary_format/architecture="x86_64"
"""


def verify(pack, voices, tile_files):
    with zipfile.ZipFile(pack) as z:
        names = set(z.namelist())
        required = {"assets/models/tenbou/" + v + ".obj" for v in ("100", "1k", "5k", "10k")}
        required.update(["project.binary", "ui/menu.tscn.remap", "demo/table.tscn.remap",
                         "assets/audio/ui/LICENSE.txt", "art/source/tiles28/vendor/LICENSE.txt",
                         "assets/models/mahjong/tile28.glb.import"])
        for song in ("felt", "stake"):
            required.add("assets/audio/score/" + song + ".ogg.import")
        required.update(voices)
        required.update(tile_files)
        forbidden = [p for p in names if p not in voices and
                     (p.startswith(("assets/audio/bgm/", "assets/audio/calls/", "tests/")) or ".mp3" in p.lower())]
        empty = [p for p in required & names if not z.getinfo(p).file_size]
        crc_error = z.testzip()
        if required - names or forbidden or empty or crc_error:
            raise RuntimeError(f"Missing {required - names}, forbidden {forbidden}, empty {empty}, CRC {crc_error}")


def smoke(command, name, voice_count):
    log = WORK / (name + ".log")
    subprocess.run([*command, "--headless", "--log-file", str(log), "--max-fps", "120",
                    "res://demo/table.tscn", "--", "--original-audio", "--verify-table"],
                   cwd=WORK, check=True, timeout=60)
    output = log.read_text(encoding="utf8")
    startup, ready, shutdown = output.partition("stage=deal.ready")
    if (not ready or "ERROR:" in output or "ObjectDB instances leaked" in output
            or "[exit] audio grace complete" not in shutdown
            or "[audio] tile_keys=8 recordings=2" not in startup.splitlines()
            or f"[audio] calls={voice_count}" not in startup.splitlines()):
        raise RuntimeError(f"Table audio, startup or shutdown failed, see {log}")


def export_windows(engine, revision, stage, voice_count):
    with tempfile.TemporaryDirectory(dir=WORK) as folder:
        release = Path(folder)
        exe = release / "SiHe.exe"
        subprocess.run([*engine, "--export-release", "Windows", str(exe)], check=True)
        if exe.stat().st_size <= TEMPLATE.stat().st_size:
            raise RuntimeError("Missing embedded pack")
        smoke([str(exe)], "exe-table", voice_count)
        audio_note = "使用原创配乐与合成鸣牌音。仅供内部试玩。"
        if voice_count:
            audio_note = "原创配乐与原人物语音。按 V 切换 hisa、kai、sakurai。仅限本地试玩，请勿分发。"
            shutil.copyfile(stage / "assets/audio/calls/README.txt", release / "语音来源.txt")
        for name in ["godot-LICENSE.txt", "godot-COPYRIGHT.txt"]:
            shutil.copyfile(ROOT / ".tools" / name, release / name)
        for file in ("assets/audio/ui/LICENSE.txt", "art/source/tiles28/vendor/LICENSE.txt"):
            shutil.copyfile(stage / file, release / (Path(file).parent.name + "-LICENSE.txt"))
        (release / "试玩说明.txt").write_text(
            "《死和》 Windows 64 位试玩版\n解压全部文件，双击 SiHe.exe 启动。无需安装 Godot。\n"
            "如不适应血液表现或心跳音效，可先按 Esc 调低音效并勾选减弱特效。\n\n"
            "起手从 17 张中点选 4 张不要的牌，点确认封存。之后点击手牌出牌。\n"
            "需要吃、碰、杠或和牌时按画面提示选择。没有可选动作时会自动过牌。\n"
            "立直时先点下方点棒，再点发光的舍牌。右键或 Esc 取消待宣言。\n"
            "宣言成立押 1 点生命，之后自动摸切。直接点发光的牌只会普通出牌。\n"
            "计数器左屏 KURO 为对手，右屏 REI 为玩家。双方各 12 点生命，每点 100 cc，抽到 1200 cc 出局。同时归零可重赛。\n"
            "Esc 暂停或继续，M 静音。减弱特效会保留计数器与结算画面。\n\n"
            "试玩反馈请记录第几局、刚才的操作、是否有看不懂的提示和一场所需时间。\n"
            + audio_note + "\n版本 " + revision[:8] + "\n", encoding="utf-8-sig")
        target = WORK / (("SiHe-LocalVoice-" if voice_count else "SiHe-Windows-") + revision[:8])
        # Keep only the portable files. Godot may also create a console wrapper.
        target.mkdir(exist_ok=True)
        with zipfile.ZipFile(target.with_suffix(".zip"), "w", zipfile.ZIP_DEFLATED) as z:
            for src in [exe, *release.glob("*.txt")]:
                shutil.copyfile(src, target / src.name)
                z.write(src, src.name)
        print("Windows", target)


def build():
    parser = argparse.ArgumentParser()
    parser.add_argument("--exe", action="store_true")
    parser.add_argument("--local-voices", action="store_true", help="Local play only, include the three original voice packs")
    options = parser.parse_args()
    WORK.mkdir(exist_ok=True)
    revision = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=ROOT, text=True).strip()
    sources = SOURCES + (["assets/audio/calls"] if options.local_voices else [])
    archive = subprocess.check_output(["git", "archive", "--format=zip", revision, "--", *sources], cwd=ROOT)
    with tempfile.TemporaryDirectory(dir=WORK) as folder:
        stage = Path(folder)
        with zipfile.ZipFile(io.BytesIO(archive)) as z:
            z.extractall(stage)
        # The stick renderer and Synth.load_wav both read the original bytes.
        tiles = list((stage / "assets/audio/tile").glob("*.wav"))
        for raw in [*tiles, *(stage / "assets/models/tenbou").glob("*.obj")]:
            raw.with_name(raw.name + ".import").write_text('[remap]\nimporter="keep"\n', encoding="utf8")
        preset = PRESET
        voices = set()
        if options.local_voices:
            voices = {f"assets/audio/calls/{v}/{v}_{a}.mp3" for v in ("hisa", "kai", "sakurai")
                      for a in ("chi", "pon", "kan", "rich", "ron", "tumo")}
            for name in voices:
                if not (stage / name).is_file():
                    raise FileNotFoundError(name)
                (stage / (name + ".import")).write_text('[remap]\nimporter="keep"\n', encoding="utf8")
            preset = preset.replace("assets/audio/calls/*,", "").replace(
                'include_filter="', 'include_filter="assets/audio/calls/*/*.mp3,')
        if options.exe:
            if hashlib.sha256(TEMPLATE.read_bytes()).hexdigest() != TEMPLATE_SHA256:
                raise RuntimeError("Expected Godot 4.5.1 stable Windows x86_64 release template")
            preset += f'custom_template/release="{TEMPLATE.as_posix()}"\n'
            preset += "binary_format/embed_pck=true\napplication/modify_resources=false\n"
        (stage / "export_presets.cfg").write_text(preset, encoding="utf8")
        engine = [str(ENGINE), "--headless", "--path", str(stage), "--log-file", str(WORK / "pack.log")]
        subprocess.run([*engine, "--import"], check=True)
        pack = stage / "sihe.zip"
        subprocess.run([*engine, "--export-pack", "Windows", str(pack)], check=True)
        verify(pack, voices, {p.relative_to(stage).as_posix() for p in tiles})
        # Boot outside the source tree. Reject startup errors even if Godot exits with zero.
        smoke([str(ENGINE), "--main-pack", str(pack)], "pack-table", len(voices))
        target = WORK / (("sihe-localvoice-pack-" if voices else "sihe-") + revision[:8] + ".zip")
        pack.replace(target)
        print("Verified", target)
        if options.exe:
            export_windows(engine, revision, stage, len(voices))


if __name__ == "__main__":
    build()
