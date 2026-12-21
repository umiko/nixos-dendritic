# Secrets with sops-nix. Encrypted files live in secrets/, and .sops.yaml says
# who can decrypt which file: your own key (derived from your SSH key) to edit
# them, plus each host's SSH host key so the host can decrypt its own secrets
# at activation. Building never needs a private key.
{ inputs, ... }:
{
  flake-file.inputs.sops-nix = {
    url = "github:Mic92/sops-nix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.nixosModules.sops = {
    key = "sops";
    imports = [ inputs.sops-nix.nixosModules.sops ];

    sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  };
}
