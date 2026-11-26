# The age recipients of directo's secrets (ssh ed25519 public keys), and the
# binary cache's public key.  secrets.nix says which file is encrypted to
# which; infra/ reads these too (the lab's root login, its host key for
# agenix, the cache a substituter trusts).
{
  # hhefesto (~/.ssh/hetzner_ed25519 on olimpo): every secret
  admin = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBAolzCtF1t8rPKSRzvREQPBUjxRAi5medog8Ebi0n/G hhefesto@rdataa.com";

  # production: xty's host key
  xty = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJ5cWilmgGZa24PrEFftyajabwxHvR4jxvkIvqkyCtmG root@nixos";

  # the OVH lab's host key, made before the machine: nixos-anywhere installs
  # it (from secrets/lab/host-key.age), so the lab's secrets can be
  # encrypted to it ahead of time
  lab = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICxVqaUKz5wlbg8xNvmQng6YrCnE3NWvG9YFSgXy9/SW root@directo-lab";

  # the binary cache's signing key (its secret half is
  # secrets/infra/cache-signing-key.age): a substituter trusts this
  cache = "directo-cache-1:iE/HQg1DI09LQsWn0Wqwo3szLl6HpJ8MpmLAc9N0bOY=";
}
