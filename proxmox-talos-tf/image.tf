resource "talos_image_factory_schematic" "gpu" {
  schematic = yamlencode({
    customization = {
      systemExtensions = {
        officialExtensions = [
          "siderolabs/intel-ucode",
          "siderolabs/i915-ucode"
        ]
      }
    }
  })
}

locals {
  gpu_installer_image = "factory.talos.dev/installer/${talos_image_factory_schematic.gpu.id}:${var.talos_version}"
}

output "gpu_installer_url" {
  value = local.gpu_installer_image
}
