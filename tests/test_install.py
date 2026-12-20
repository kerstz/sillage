"""install.sh in a throwaway home."""

import os
import subprocess
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
INSTALL = ROOT / "install.sh"


def run(home, *args):
    env = {"HOME": str(home), "PATH": os.environ["PATH"]}
    return subprocess.run(["sh", str(INSTALL), *args], env=env, capture_output=True, text=True, check=False)


def listed(name):
    block = INSTALL.read_text(encoding="utf-8").split(f'{name}="', 1)[1].split('"', 1)[0]
    return set(block.split())


def files(folder):
    return {str(p.relative_to(folder)) for p in folder.rglob("*") if p.is_file() and "__pycache__" not in p.parts}


def test_lists_match_the_checkout():
    assert listed("MODULE_FILES") == files(ROOT / "quickshell" / "sillage")
    shipped = {f"{top}/{f}" for top in ("engine", "scripts", "plugins") for f in files(ROOT / top)}
    shipped -= {"scripts/regenerer-visuels.sh"}  # rebuilds the pictures of the checkout
    assert listed("DATA_FILES") == shipped | {"LICENSE", "NOTICE.md"}


def test_dry_run_writes_no_file(tmp_path):
    done = run(tmp_path, "--dry-run")
    assert done.returncode == 0, done.stderr
    assert "would run: install" in done.stdout
    assert list(tmp_path.iterdir()) == []


def test_uninstall_keeps_what_it_did_not_install(tmp_path):
    assert run(tmp_path).returncode == 0
    module = tmp_path / ".config/quickshell/sillage/sillage"
    data = tmp_path / ".local/share/sillage"
    assert (module / "shell.qml").is_file()
    assert os.access(data / "engine/engine.py", os.X_OK)
    assert data.stat().st_mode & 0o777 == 0o700
    (data / "listening.json").write_text("{}")
    (module / "mine.qml").write_text("Item {}")

    done = run(tmp_path, "--uninstall")
    assert done.returncode == 0, done.stderr
    assert files(tmp_path) == {".local/share/sillage/listening.json", ".config/quickshell/sillage/sillage/mine.qml"}


@pytest.mark.parametrize("name", ["..", "a/b", "", "-x", "a b"])
def test_name_cannot_leave_the_config_folder(tmp_path, name):
    done = run(tmp_path, "--name", name)
    assert done.returncode != 0
    assert list(tmp_path.iterdir()) == []


def test_linked_config_folder_is_left_alone(tmp_path):
    checkout = tmp_path / "checkout"
    checkout.mkdir()
    (tmp_path / ".config/quickshell").mkdir(parents=True)
    (tmp_path / ".config/quickshell/sillage").symlink_to(checkout)
    for args in ((), ("--uninstall",)):
        assert run(tmp_path, *args).returncode != 0
    assert list(checkout.iterdir()) == []


def test_linked_folder_is_left_alone(tmp_path):
    checkout = tmp_path / "checkout"
    checkout.mkdir()
    (checkout / "shell.qml").write_text("// mine")
    parent = tmp_path / ".config/quickshell/sillage"
    parent.mkdir(parents=True)
    (parent / "sillage").symlink_to(checkout)
    for args in ((), ("--uninstall",)):
        assert run(tmp_path, *args).returncode != 0
    assert (checkout / "shell.qml").read_text() == "// mine"
