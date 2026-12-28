#!/usr/bin/env python3
"""Stage exact reviewed JARs outside the live server. Never deploy or edit configs."""
import argparse
import hashlib
import json
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent

def validate(path, expected):
    digest = hashlib.file_digest(path.open("rb"), "sha256").hexdigest()
    if digest != expected:
        raise ValueError(f"SHA-256 mismatch for {path.name}: {digest}")
    with zipfile.ZipFile(path) as jar:
        if jar.testzip() is not None:
            raise ValueError(f"Corrupt JAR: {path.name}")
        if not any(x in jar.namelist() for x in ("plugin.yml", "paper-plugin.yml", "extension.yml")):
            raise ValueError(f"No plugin or extension descriptor: {path.name}")

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", required=True, type=Path, help="New staging directory (not the server root)")
    parser.add_argument("--local-downloads", type=Path, help="Optional directory with already downloaded JARs; they are still verified")
    opts = parser.parse_args()
    output = opts.output.resolve()
    if output.exists() or output.name == "plugins":
        parser.error("Output must be a new staging directory, not an existing folder or plugins/")
    output.parent.mkdir(parents=True, exist_ok=True)
    data = json.loads((HERE / "manifest.json").read_text())
    with tempfile.TemporaryDirectory(dir=output.parent, prefix=".plugin-stage-") as tmp:
        stage = Path(tmp) / "bundle"
        stage.mkdir()
        for plugin in data["plugins"]:
            rel = Path(plugin["path"])
            if rel.is_absolute() or ".." in rel.parts or rel.parts[0] != "plugins" or rel.suffix != ".jar":
                raise ValueError(f"Invalid bundle path: {rel}")
            target = stage / rel
            target.parent.mkdir(parents=True, exist_ok=True)
            if opts.local_downloads:
                shutil.copyfile(opts.local_downloads / rel.name, target)
            else:
                subprocess.run(["curl", "--fail", "--location", "--silent", "--show-error",
                                "--retry", "3", "--connect-timeout", "20", "--max-time", "180",
                                "--proto", "=https", "--proto-redir", "=https",
                                "--output", str(target), plugin["url"]], check=True)
            validate(target, plugin["sha256"])
            print(f"Verified {plugin['name']} {plugin['version']}: {rel}", flush=True)
        shutil.copyfile(HERE / "manifest.json", stage / "manifest.json")
        shutil.copyfile(HERE / "README.md", stage / "README.md")
        (stage / "SHA256SUMS").write_text("".join(f"{p['sha256']}  {p['path']}\n" for p in data["plugins"]))
        stage.rename(output)
    print(f"Staged verified files in {output}; no server changes were made.")

if __name__ == "__main__":
    main()
