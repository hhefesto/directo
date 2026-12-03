# agenix rules: which key each secret is encrypted to (keys.nix has them).
let
  keys = import ./keys.nix;
  users = [ keys.admin ];
  systems = [ keys.xty ];
in
{
  "directo-db-password.age".publicKeys = users ++ systems;
  # DATABASE_URL=…, MERCADOPAGO_ACCESS_TOKEN=…, MERCADOPAGO_WEBHOOK_SECRET=…
  "directo-backend-env.age".publicKeys = users ++ systems;
  "directo-admin-password-hash.age".publicKeys = users ++ systems;

  # The OVH lab (infra/hosts/lab.nix).  Its secrets are its own, never
  # production's: a fresh database password, admin password and restic
  # password, and no payment keys (the lab runs Stripe and Mercado Pago off,
  # or on their test keys only).
  "lab/host-key.age".publicKeys = users;             # installed by nixos-anywhere
  "lab/admin-password.age".publicKeys = users;       # for the person testing /admin/
  "lab/db-password.age".publicKeys = users ++ [ keys.lab ];
  "lab/backend-env.age".publicKeys = users ++ [ keys.lab ];   # DATABASE_URL=…
  "lab/admin-hash.age".publicKeys = users ++ [ keys.lab ];
  "lab/restic-password.age".publicKeys = users ++ [ keys.lab ];
  # AWS_ACCESS_KEY_ID=… AWS_SECRET_ACCESS_KEY=… for the restic bucket,
  # written by `nix run .#lab-secrets` from OpenTofu's output
  "lab/restic-env.age".publicKeys = users ++ [ keys.lab ];

  # OpenTofu's state and plan encryption passphrase (infra/README.md)
  "infra/tofu-passphrase.age".publicKeys = users;
  # signs what `nix run .#cache-push` uploads to the binary cache
  "infra/cache-signing-key.age".publicKeys = users;
}
