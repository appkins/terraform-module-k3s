locals {

  // string representation of all specified extra k3s installation env vars
  install_env_vars = join(" ", [for k, v in var.k3s_install_env_vars : "${k}=${v}"])

  flags = join(" ", concat(
    var.root ? [
      "--advertise-address ${var.ip}",
      "--cluster-domain '${var.host}'"
      ] : [
      "--server https://${var.advertise_ip}:6443"
    ],
    [
      "--node-ip ${var.ip}",
      "--node-name '${var.name}'",
      "--cluster-cidr ${var.cidr.pods}",
      "--service-cidr ${var.cidr.services}",
      "--token ${var.token}"
    ],
    var.root && var.init ? [
      "--cluster-init"
    ] : [],
    var.flags,
    [for key, value in var.taints : "--node-taint '${key}=${value}'" if value != null],
  ))
}
