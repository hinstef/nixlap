{
  pkgs,
  inputs,
  settings,
  ...
}:

{
  # sops-nix. The age key lives outside the store at /var/lib/sops-nix/key.txt
  # (root-owned, 0600) and is deliberately not managed by nix.
  # Provision: age-keygen -o /var/lib/sops-nix/key.txt
  #
  # The encrypted file lives in the private repo, not here. age holds up fine on
  # its own, but a public repo publishes its ciphertext permanently — forks and
  # archives keep serving a blob after the branch it came from is gone, so its
  # secrecy would rest forever on the age key never leaking. Keeping it in the
  # private repo puts a second lock on it instead of betting on the one.
  # Edit secrets: cd <private repo> && sops secrets/users.yaml
  sops.defaultSopsFile = "${inputs.private}/secrets/users.yaml";
  sops.age.keyFile = "/var/lib/sops-nix/key.txt";

  # TODO: Remove this override once sops-nix uses buildGo126Module or newer.
  # sops-nix still names the Go 1.25 builder, which was removed from unstable.
  # Go 1.26 remains compatible with its Go 1.25 module.
  sops.package =
    let
      sopsPkgs = pkgs.extend (
        _final: prev: {
          buildGo125Module = prev.buildGo126Module;
        }
      );
    in
    (import inputs.sops-nix { pkgs = sopsPkgs; }).sops-install-secrets;

  # neededForUsers decrypts into /run/secrets-for-users *before* user activation,
  # which is what makes users.users.*.hashedPasswordFile work at all. Secrets
  # declared this way are root-only by design, so owner/mode must not be set.
  # The key in secrets/users.yaml must be named "<username>-password".
  sops.secrets."${settings.username}-password" = {
    neededForUsers = true;
  };

  environment.systemPackages = [ pkgs.sops ];
}
