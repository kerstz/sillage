"""A small music folder, generated with ffmpeg: invented names, tones, hostile file names."""

import shutil
import subprocess

import pytest


def ffmpeg(*args):
    subprocess.run(["ffmpeg", "-v", "error", "-y", *args], check=True)


def tone(path, seconds, codec=(), rate=44100, **tags):
    meta = [x for k, v in tags.items() for x in ("-metadata", f"{k}={v}")]
    ffmpeg("-f", "lavfi", "-i", f"sine=d={seconds}:r={rate}", *codec, *meta, str(path))


LRC = """[ti:Last Train North]
[00:00.50]The platform empties out by ten
[00:05.00]A paper cup rolls down the line
[00:10.00]<b>You said</b> the north was further then
"""


@pytest.fixture(scope="session")
def music_files(tmp_path_factory):
    if not shutil.which("ffmpeg"):
        pytest.skip("ffmpeg is needed to generate the test files")
    root = tmp_path_factory.mktemp("music")
    ferry, weather, misc = root / "Harbour Lights" / "Night Ferry", root / "Mira Solane" / "Slow Weather", root / "Misc"
    for d in (ferry, weather, misc):
        d.mkdir(parents=True)
    hi = ("-sample_fmt", "s32", "-bits_per_raw_sample", "24")
    cover = root / "cover.png"
    ffmpeg("-f", "lavfi", "-i", "color=teal:s=64x64", "-frames:v", "1", str(cover))
    ffmpeg(
        "-f",
        "lavfi",
        "-i",
        "sine=d=4:r=96000",
        "-i",
        str(cover),
        "-map",
        "0",
        "-map",
        "1",
        "-c:v",
        "mjpeg",
        "-disposition:v",
        "attached_pic",
        *hi,
        "-metadata",
        "title=Cold Harbour",
        "-metadata",
        "artist=Harbour Lights",
        "-metadata",
        "album=Night Ferry",
        "-metadata",
        "track=1",
        str(ferry / "01 Cold Harbour.flac"),
    )
    cover.unlink()
    tone(ferry / "03 Last Train North.flac", 8, hi, 96000, title="Last Train North", artist="Harbour Lights", album="Night Ferry", track=3)
    (ferry / "03 Last Train North.lrc").write_text(LRC)
    tone(weather / "01 Slow Weather.m4a", 4, ("-c:a", "alac", "-sample_fmt", "s16p"), title="Slow Weather", artist="Mira Solane", album="Slow Weather", track=1)
    tone(weather / "02 Paper Moons.m4a", 20, ("-c:a", "aac", "-ac", "2", "-b:a", "256k"), title="Paper Moons", artist="Mira Solane", album="Slow Weather", track=2)
    tone(misc / "Copper Rooms.mp3", 4, title="Copper Rooms", artist="The Long Field", album="Misc")
    tone(misc / "Seven Streets.opus", 3)
    tone(misc / "plain.wav", 3)
    tone(misc / "--input-ipc-server=x #1 $(id).mp3", 2, title="<b>bold</b> $(touch /tmp/pwn) \u202eevil", artist="--ao=null")
    tone(misc / "line\nbreak.flac", 2)
    (misc / "broken.flac").write_bytes(b"not flac\n")
    (misc / "My list.m3u8").write_text("#EXTM3U\n../Harbour Lights/Night Ferry/03 Last Train North.flac\n/etc/passwd\nhttp://example.com/x.mp3\nCopper Rooms.mp3\n")
    return root
