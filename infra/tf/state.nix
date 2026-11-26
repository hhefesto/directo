# The bootstrap: the bucket the lab's OpenTofu state lives in, and the
# credential OpenTofu reaches it with.  Its own state is local
# (infra/tf/state/terraform.tfstate), encrypted by OpenTofu with the
# passphrase in secrets/infra/tofu-passphrase.age, and committed.
#
# Run by a person, once: `nix run .#tf -- state plan`, then `... state apply`.
{ topology, ... }:
let
  project = "\${var.ovh_project}";
  bucket = topology.ovh.buckets.state;
in
{
  terraform.required_providers.ovh.source = "ovh/ovh";
  terraform.backend.local.path = "terraform.tfstate";

  variable.ovh_project = {
    type = "string";
    description = "The OVH Public Cloud project id (its service_name).";
  };

  provider.ovh.endpoint = topology.ovh.endpoint;

  resource.ovh_cloud_project_storage.state = {
    service_name = project;
    region_name = topology.ovh.storageRegion;
    name = bucket;
    # every write of the state is kept, so a bad apply can be undone
    versioning.status = "enabled";
    lifecycle.prevent_destroy = true;
  };

  # a user that can reach Object Storage, limited by its policy to this one
  # bucket
  resource.ovh_cloud_project_user.tofu = {
    service_name = project;
    description = "directo OpenTofu state (infra/tf/state.nix)";
    role_name = "objectstore_operator";
  };

  resource.ovh_cloud_project_user_s3_credential.tofu = {
    service_name = project;
    user_id = "\${ovh_cloud_project_user.tofu.id}";
  };

  resource.ovh_cloud_project_user_s3_policy.tofu = {
    service_name = project;
    user_id = "\${ovh_cloud_project_user.tofu.id}";
    policy = builtins.toJSON {
      Statement = [{
        Sid = "TofuState";
        Effect = "Allow";
        Action = [
          "s3:GetObject" "s3:PutObject" "s3:DeleteObject"
          "s3:ListBucket" "s3:GetBucketLocation" "s3:GetBucketVersioning"
        ];
        Resource = [ "arn:aws:s3:::${bucket}" "arn:aws:s3:::${bucket}/*" ];
      }];
    };
  };

  # read by `nix run .#tf -- state creds`, which writes them to
  # ~/.config/directo-infra/state-s3.env (mode 600) for the lab's backend
  output.state_s3 = {
    sensitive = true;
    value = {
      bucket = bucket;
      access_key_id = "\${ovh_cloud_project_user_s3_credential.tofu.access_key_id}";
      secret_access_key = "\${ovh_cloud_project_user_s3_credential.tofu.secret_access_key}";
    };
  };
}
