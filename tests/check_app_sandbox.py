"""Exercise the built Codex wrapper without contacting a model service."""

import argparse
import subprocess
import tempfile
from pathlib import Path


def check_project(codex, parent):
    with tempfile.TemporaryDirectory(
        prefix="nixlap-sandbox-check-", dir=parent
    ) as directory:
        root = Path(directory)
        project = root / "project"
        project.mkdir()
        subdirectory = project / "nested"
        subdirectory.mkdir()
        outside = root / "outside"
        outside.write_text("outside sandbox")
        (subdirectory / "escape").symlink_to(outside)
        subprocess.run(["git", "init", "-q", str(project)], check=True)

        script = """
set -eu
command -v git >/dev/null
command -v python3 >/dev/null
test -f /.flatpak-info
test -d "$CODEX_HOME"
test ! -e ../../outside
test ! -e escape
test ! -e "$HOME/.ssh"
test ! -e "$HOME/.mozilla"
test ! -S /run/nix/daemon-socket/socket
test ! -e "$HOME/.local/state/nixlap-sandboxes"
printf ok > sandbox-write
"""
        # The outer boundary must hold even when Codex's own sandbox is disabled.
        for mode in ["danger-full-access", "workspace-write"]:
            subprocess.run(
                [
                    str(codex),
                    "sandbox",
                    "-c",
                    f'sandbox_mode="{mode}"',
                    "--",
                    "/bin/sh",
                    "-ec",
                    script,
                ],
                cwd=subdirectory,
                check=True,
            )
            assert (subdirectory / "sandbox-write").read_text() == "ok"
            assert outside.read_text() == "outside sandbox"

        # A linked worktree needs the shared Git metadata, but not the other
        # checkout's files.
        subprocess.run(
            [
                "git",
                "-C",
                str(project),
                "-c",
                "user.name=Sandbox test",
                "-c",
                "user.email=sandbox@example.invalid",
                "-c",
                "commit.gpgsign=false",
                "-c",
                "core.hooksPath=/dev/null",
                "commit",
                "--allow-empty",
                "-qm",
                "fixture",
            ],
            check=True,
        )
        worktree = root / "worktree"
        subprocess.run(
            [
                "git",
                "-C",
                str(project),
                "worktree",
                "add",
                "--detach",
                "--quiet",
                str(worktree),
            ],
            check=True,
        )
        private_file = project / "private-working-tree-file"
        private_file.write_text("other checkout")
        subprocess.run(
            [
                str(codex),
                "sandbox",
                "-c",
                'sandbox_mode="danger-full-access"',
                "--",
                "/bin/sh",
                "-ec",
                'git status --porcelain >/dev/null; test ! -e "$1"',
                "--",
                str(private_file),
            ],
            cwd=worktree,
            check=True,
        )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "codex", type=Path, help="Path to the built sandboxed codex executable"
    )
    args = parser.parse_args()
    codex = args.codex.resolve()

    check_project(codex, None)
    check_project(codex, Path.home())
    for directory in [Path.home(), Path("/")]:
        result = subprocess.run(
            [str(codex), "--version"],
            cwd=directory,
            capture_output=True,
            text=True,
            check=False,
        )
        assert result.returncode != 0, f"Unsafe project root accepted: {directory}"
    subprocess.run([str(codex), "--version"], check=True)
    print(
        "Passed project isolation, symlink isolation, nested sandbox, tools, and root checks."
    )


if __name__ == "__main__":
    main()
