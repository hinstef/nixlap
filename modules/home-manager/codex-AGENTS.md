# Local application sandbox

Codex CLI on this machine is launched through a NixPak/bubblewrap jail. When
`/.flatpak-info` identifies `org.nixlap.codex`, commands and their children run
inside that jail, even if Codex's own approval settings allow unrestricted work.

The jail normally grants read/write access to the launch project and its Git
metadata, read-only installed tools, private writable app state, and network
access including localhost. It does not normally expose the rest of the home
folder, SSH keys or agent, browser profiles, desktop session sockets, or the Nix
daemon.

If a file, socket, service, credential, or command is inaccessible, check whether
the jail explains the failure before assuming it is missing or broken on the
host. If it does, remind Steve plainly that Codex is jailed, identify the denied
resource, and suggest the smallest configuration grant or a command he can run
outside the jail. Do not silently bypass isolation or broaden permissions. Do
not attribute unrelated failures to the jail without evidence. Continue any work
that remains possible within the existing permissions.
