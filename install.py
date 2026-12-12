#!/usr/bin/env python3
import sys

if sys.version_info < (3, 9):
    sys.exit("Python 3.9 or later is required")

import argparse
import os
import shutil
import subprocess
import tarfile
import tempfile
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("-i", action="store_true", dest="interactive")
    args = parser.parse_args()
    root = Path(__file__).resolve().parent
    home = Path(os.environ["HOME"])
    snapshot = home / ".local/var/dotfiles.tgz"
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        old, new = work / "a", work / "b"
        old.mkdir()
        new.mkdir()
        if snapshot.exists():
            with tarfile.open(snapshot, "r:") as archive:
                for member in archive.getmembers():
                    path = Path(member.name)
                    if path.is_absolute() or ".." in path.parts or not (member.isfile() or member.isdir()):
                        raise ValueError("Invalid snapshot entry: " + member.name)
                archive.extractall(old)
        for line in (root / "manifest.txt").read_text().splitlines():
            if not line.strip() or line.startswith("#"):
                continue
            mode, path, source = line.split()
            target = new / path
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(root / source, target)
            target.chmod(int(mode, 8))
        diff = subprocess.run(["diff", "-uNr", "a", "b"], cwd=work, stdout=subprocess.PIPE)
        if diff.returncode == 0:
            print("No diff found.", file=sys.stderr)
            return 0
        if diff.returncode != 1:
            raise RuntimeError("diff failed")
        if args.interactive:
            sys.stderr.buffer.write(diff.stdout)
            sys.stderr.flush()
            try:
                answer = input("\nApply? (y/N): ")
            except EOFError:
                answer = ""
            if answer.lower() != "y":
                print("Aborted.", file=sys.stderr)
                return 1
        command = ["patch", "-E", "-p1", "--forward", "--batch"]
        check = subprocess.run(command + ["--dry-run", "-s"], cwd=home, input=diff.stdout, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if check.returncode:
            print("Error: Conflicts detected! Cannot apply dotfiles patch cleanly.", file=sys.stderr)
            sys.stderr.buffer.write(diff.stdout)
            return 1
        subprocess.run(command, cwd=home, input=diff.stdout, check=True)
        archive_path = work / "dotfiles.tgz"
        with tarfile.open(archive_path, "w:") as archive:
            archive.add(new, arcname=".")
        snapshot.parent.mkdir(parents=True, exist_ok=True)
        shutil.move(str(archive_path), str(snapshot))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (OSError, ValueError, RuntimeError, subprocess.SubprocessError, tarfile.TarError) as error:
        sys.exit("Error: " + str(error))
