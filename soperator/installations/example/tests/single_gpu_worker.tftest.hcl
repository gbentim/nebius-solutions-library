test {
  parallel = true
}

mock_provider "nebius" {}
mock_provider "flux" {}
mock_provider "units" {}
mock_provider "string-functions" {}
mock_provider "kubernetes" {}
mock_provider "helm" {}

# Single-GPU presets are not GPU-cluster compatible: their node groups are
# created without a GPU cluster, so the worker validation must not ask for one.
# The validation is a precondition inside the k8s module, so a run passes when
# the plan succeeds.

variables {
  active_checks_scope              = "essential"
  company_name                     = "single-gpu-test"
  region                           = "eu-north1"
  slurm_login_ssh_root_public_keys = ["ssh-ed25519 test"]
  sizing_tier_override             = "S"
  nfs                              = { enabled = false }
  nfs_in_k8s                       = { enabled = false }

  single_gpu_worker = {
    name                  = "gpu-single"
    size                  = 2
    resource              = { platform = "gpu-h100-sxm", preset = "1gpu-16vcpu-200gb" }
    node_local_image_disk = { enabled = false }
  }
  multi_gpu_worker = {
    name                  = "gpu-multi"
    size                  = 2
    resource              = { platform = "gpu-h100-sxm", preset = "8gpu-128vcpu-1600gb" }
    gpu_cluster           = { infiniband_fabric = "fabric-test" }
    node_local_image_disk = { enabled = false }
  }
}

run "single_gpu_without_gpu_cluster_is_accepted" {
  command = plan
  variables {
    slurm_nodeset_workers = [var.single_gpu_worker]
  }
  plan_options {
    target = [module.k8s.terraform_data.check_worker_gpu_fabric]
  }
}

run "single_gpu_next_to_multi_gpu_with_fabric_is_accepted" {
  command = plan
  variables {
    slurm_nodeset_workers = [var.single_gpu_worker, var.multi_gpu_worker]
  }
  plan_options {
    target = [module.k8s.terraform_data.check_worker_gpu_fabric]
  }
}

# Configurations written before the requirement was relaxed keep working.
run "single_gpu_with_gpu_cluster_is_still_accepted" {
  command = plan
  variables {
    slurm_nodeset_workers = [merge(var.single_gpu_worker, { gpu_cluster = { infiniband_fabric = "fabric-test" } })]
  }
  plan_options {
    target = [module.k8s.terraform_data.check_worker_gpu_fabric]
  }
}
