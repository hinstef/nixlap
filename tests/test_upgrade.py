"""Verify update order and activation choices without updating or activating NixOS."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[1] / "scripts" / "upgrade-system.sh"


class UpgradeTests(unittest.TestCase):
    def run_upgrade(self, *args, fail=None):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            commands = root / "bin"
            commands.mkdir()
            log = root / "calls.jsonl"
            stub = f"""#!{sys.executable}
import json, os, pathlib, sys
name = pathlib.Path(sys.argv[0]).name
args = sys.argv[1:]
if name == 'git':
    print(os.environ['TEST_ROOT'])
else:
    with open(os.environ['TEST_LOG'], 'a') as stream:
        stream.write(json.dumps([name, *args]) + '\\n')
    command = ' '.join([name, *args])
    failure = os.environ.get('TEST_FAIL', '')
    if failure and (command == failure or command.startswith(failure + ' ')):
        sys.exit(17)
"""
            for name in ("git", "nix", "nixos-rebuild", "sudo", "flatpak"):
                executable = commands / name
                executable.write_text(stub)
                executable.chmod(0o755)
            env = os.environ | {
                "PATH": f"{commands}:{os.environ['PATH']}",
                "NIXLAP_HOSTNAME": "laptop",
                "TEST_ROOT": str(root),
                "TEST_LOG": str(log),
                "TEST_FAIL": fail or "",
            }
            result = subprocess.run(
                ["bash", str(SCRIPT), *args],
                env=env,
                capture_output=True,
                text=True,
                check=False,
            )
            calls = (
                [json.loads(line) for line in log.read_text().splitlines()]
                if log.exists()
                else []
            )
            return result, calls, f"{root}#laptop"

    def test_default_stages_next_boot_after_updating_everything(self):
        result, calls, target = self.run_upgrade()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            calls,
            [
                ["nix", "flake", "update"],
                ["nix", "run", ".#update-protonmail-bridge"],
                ["sudo", "nixos-rebuild", "boot", "--flake", target],
                [
                    "sudo",
                    "flatpak",
                    "--system",
                    "update",
                    "--assumeyes",
                    "--noninteractive",
                ],
                ["flatpak", "--user", "update", "--assumeyes", "--noninteractive"],
            ],
        )

    def test_switch_is_explicit(self):
        result, calls, target = self.run_upgrade("switch")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(
            calls[2], ["sudo", "nixos-rebuild", "switch", "--flake", target]
        )

    def test_build_needs_no_sudo(self):
        result, calls, target = self.run_upgrade("build")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(calls[-1], ["nixos-rebuild", "build", "--flake", target])
        self.assertFalse(any(call[0] in ("sudo", "flatpak") for call in calls))

    def test_rebuild_failure_skips_flatpak_updates(self):
        # The temporary checkout changes each run, so match just the command
        # prefix for this failure instead of its generated flake path.
        result, calls, _ = self.run_upgrade(fail="sudo nixos-rebuild")
        self.assertEqual(result.returncode, 17)
        self.assertEqual(len(calls), 3)

    def test_flatpak_failures_are_reported(self):
        for command, count in [
            ("sudo flatpak --system update --assumeyes --noninteractive", 4),
            ("flatpak --user update --assumeyes --noninteractive", 5),
        ]:
            with self.subTest(command=command):
                result, calls, _ = self.run_upgrade(fail=command)
                self.assertEqual(result.returncode, 17)
                self.assertEqual(len(calls), count)

    def test_invalid_arguments_do_not_update_anything(self):
        for args in [("typo",), ("boot", "extra")]:
            with self.subTest(args=args):
                result, calls, _ = self.run_upgrade(*args)
                self.assertEqual(result.returncode, 2)
                self.assertEqual(calls, [])

    def test_update_failures_prevent_activation(self):
        for command, count in [
            ("nix flake update", 1),
            ("nix run .#update-protonmail-bridge", 2),
        ]:
            with self.subTest(command=command):
                result, calls, _ = self.run_upgrade(fail=command)
                self.assertEqual(result.returncode, 17)
                self.assertEqual(len(calls), count)


if __name__ == "__main__":
    unittest.main()
