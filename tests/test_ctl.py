"""ctl.py against the fake engine: request ids, arguments, help and missing engine."""

import json
import os
import subprocess
import sys
import time
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
CTL = ROOT / "engine" / "ctl.py"


def ctl(run, *args):
    env = {"PATH": os.environ["PATH"], "XDG_RUNTIME_DIR": str(run)}
    return subprocess.run([sys.executable, "-I", str(CTL), *args], env=env, capture_output=True, text=True, timeout=20, check=False)


@pytest.fixture
def engine(tmp_path):
    env = {"PATH": os.environ["PATH"], "XDG_RUNTIME_DIR": str(tmp_path), "FAKE_DELAY": "0"}
    p = subprocess.Popen([sys.executable, "-I", str(ROOT / "demo" / "fake_engine.py")], env=env, stdout=subprocess.PIPE, text=True)
    assert p.stdout.readline().strip() == "prise"
    time.sleep(0.6)  # the fake engine reports ready on its next loop turn
    yield tmp_path
    p.kill()
    p.wait()


def test_answer_carries_the_request_number_and_arguments_survive(engine):
    done = ctl(engine, '{"cmd":"contenu","kind":"albums","id":"2001"}', '{"cmd":"etat"}')
    assert done.returncode == 0, done.stderr
    first, second = [json.loads(line) for line in done.stdout.splitlines() if '"event"' not in line]
    assert (first["id"], first["ok"], first["data"]["entete"]["id"]) == (1, True, "2001")
    assert (second["id"], second["ok"]) == (2, True)


def test_help_and_missing_engine_print_no_traceback(tmp_path):
    assert "--ecoute" in ctl(tmp_path, "--help").stdout
    gone = ctl(tmp_path, '{"cmd":"etat"}')
    assert gone.returncode != 0
    assert "no engine" in gone.stderr and "Traceback" not in gone.stderr
