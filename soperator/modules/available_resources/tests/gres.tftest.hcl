# Unit tests for the GRes config by platform and preset.
# Run with `terraform test` from this module dir:
#   cd soperator/modules/available_resources && terraform init && terraform test

mock_provider "units" {}

# gres.conf must list as many GPUs as the preset has. A single-GPU preset gets
# one line for /dev/nvidia0 instead of the platform's full list.

run "gres_config_has_one_line_per_gpu" {
  command = apply
  assert {
    condition = alltrue(flatten([
      for platform, presets in output.by_platform : [
        for preset, spec in presets :
        length(output.gres_config_by_platform_preset[platform][preset]) == spec.gpus
        if spec.gpus > 0
      ]
    ]))
    error_message = "Every GPU preset must get one gres.conf line per GPU."
  }
}

run "single_gpu_preset_describes_one_device" {
  command = apply
  assert {
    condition = output.gres_config_by_platform_preset["gpu-h100-sxm"]["1gpu-16vcpu-200gb"] == tolist([
      "AutoDetect=off Name=gpu Type=nvidia_h100_80gb_hbm3 File=/dev/nvidia0 Flags=nvidia_gpu_env"
    ])
    error_message = "The single-GPU H100 preset must describe only /dev/nvidia0."
  }
}

run "other_presets_keep_platform_config" {
  command = apply
  assert {
    condition     = output.gres_config_by_platform_preset["gpu-h100-sxm"]["8gpu-128vcpu-1600gb"] == output.gres_config_by_platform["gpu-h100-sxm"]
    error_message = "Multi-GPU presets must keep the platform GRes config."
  }
  assert {
    condition     = output.gres_config_by_platform_preset["cpu-d3"]["16vcpu-64gb"] == tolist(["AutoDetect=off"])
    error_message = "CPU presets must keep the platform GRes config."
  }
}
