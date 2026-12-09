# Small hosts build nothing themselves: every build goes to nixbuild.net.
# Each host has its own key at /root/.ssh/nixbuild, added to the nixbuild
# account by hand; it never enters this repository.
{
  nix.distributedBuilds = true;
  nix.settings = {
    max-jobs = 0;
    builders-use-substitutes = true;
  };
  nix.buildMachines = [
    {
      hostName = "eu.nixbuild.net";
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];
      protocol = "ssh";
      sshUser = "root";
      sshKey = "/root/.ssh/nixbuild";
      maxJobs = 100;
      supportedFeatures = [
        "benchmark"
        "big-parallel"
        "kvm"
        "nixos-test"
      ];
    }
  ];
  programs.ssh.knownHosts."eu.nixbuild.net".publicKey =
    "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPIQCZc54poJ8vqawd8TraNryQeJnvH1eLpIDgbiqymM";
  programs.ssh.extraConfig = ''
    Host eu.nixbuild.net
      ServerAliveInterval 60
      SetEnv NIXBUILDNET_KEEP_BUILDS_RUNNING=true
  '';
}
