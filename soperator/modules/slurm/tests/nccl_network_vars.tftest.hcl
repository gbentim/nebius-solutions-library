mock_provider "helm" {}
mock_provider "kubernetes" {}
mock_provider "local" {}

# UCX_NET_DEVICES and NCCL_IB_HCA name InfiniBand devices. Only NodeSets with
# InfiniBand get them, so NCCL falls back to Ethernet on the others.

variables {
  name                       = "nccl-network-vars-test"
  cluster_name               = "nccl-network-vars-test"
  operator_version           = "5.1.0-r9e5600cd"
  iam_tenant_id              = "tenant-test"
  iam_project_id             = "project-test"
  k8s_cluster_context        = "test-context"
  k8s_cluster_id             = "mk8scluster-test"
  flux_namespace             = "flux-system"
  login_ssh_root_public_keys = ["ssh-ed25519 test"]
  backups_config             = null
  nfs_in_k8s                 = { enabled = true, size_gibibytes = 93, threads = 8 }
  filestores = {
    jail           = { size_gibibytes = 1024, device = "virtiofs" }
    jail_submounts = []
  }

  nodeset_base = {
    max_unavailable           = "500"
    features                  = []
    cpu_topology              = { cpus = 16, boards = 1, sockets_per_board = 1, cores_per_socket = 8, threads_per_core = 2 }
    gres_name                 = "nvidia_h100_80gb_hbm3"
    gres_config               = []
    create_partition          = false
    partition_topology        = "flat"
    node_local_image_storage  = { enabled = false }
    node_local_jail_submounts = []
  }
  capacity = { cpu_cores = 16, memory_gibibytes = 200, ephemeral_storage_gibibytes = 128, gpus = 1 }
}

run "nodeset_without_infiniband_gets_no_nccl_vars" {
  command = plan

  variables {
    node_count = { controller = 1, login = 1, worker = [2] }
    node_capacity = {
      system     = var.capacity
      controller = var.capacity
      login      = var.capacity
      accounting = var.capacity
      worker     = [var.capacity]
    }
    worker_nodesets = [
      merge(var.nodeset_base, { name = "single", platform = "gpu-h100-sxm", replicas = 2, infiniband = false }),
    ]
  }

  assert {
    condition     = length(kubernetes_config_map_v1.worker_nccl_network_vars) == 0
    error_message = "A cluster without InfiniBand NodeSets must not create NCCL network variable ConfigMaps."
  }

  assert {
    condition     = !can(yamldecode(yamldecode(helm_release.soperator_fluxcd_cm.values[0]).resources[0].data["values.yaml"]).slurmCluster.values.slurmScripts.taskPrologEnv)
    error_message = "A cluster without InfiniBand NodeSets must not export the NCCL network variables to tasks."
  }
}

run "only_infiniband_nodesets_get_nccl_vars" {
  command = plan

  variables {
    node_count = { controller = 1, login = 1, worker = [2, 2] }
    node_capacity = {
      system     = var.capacity
      controller = var.capacity
      login      = var.capacity
      accounting = var.capacity
      worker     = [var.capacity, var.capacity]
    }
    worker_nodesets = [
      merge(var.nodeset_base, { name = "single", platform = "gpu-h100-sxm", replicas = 2, infiniband = false }),
      merge(var.nodeset_base, { name = "multi", platform = "gpu-h100-sxm", replicas = 2 }),
    ]
  }

  assert {
    condition     = keys(kubernetes_config_map_v1.worker_nccl_network_vars) == ["gpu-h100-sxm"]
    error_message = "The platform of the InfiniBand NodeSet must get an NCCL network variable ConfigMap."
  }

  # Both NodeSets share the platform. The file is mounted with a mountPath and
  # a subPath, so one NodeSet with the variables means two references.
  assert {
    condition     = length(regexall("90-nccl-network-vars.sh", local.flux_release_rendered_nodesets)) == 2
    error_message = "Only the InfiniBand NodeSet must mount the NCCL network variables file."
  }
}
