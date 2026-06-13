// Generate the k3s token used by all nodes to join the cluster
resource "random_password" "k3s_cluster_secret" {
  length  = 48
  special = false
}

locals {
  managed_annotation_enabled = contains(var.managed_fields, "annotation")
  managed_label_enabled      = contains(var.managed_fields, "label")
  managed_taint_enabled      = contains(var.managed_fields, "taint")
}

module "node" {
  for_each = var.servers

  source = "./modules/node"

  root = each.key == local.root_server_key
  init = each.key == local.root_server_key && length(keys(var.servers)) > 1

  advertise_ip = local.root_server.ip

  k3s_installer = data.http.k3s_installer.response_body

  name  = coalesce(each.value.name, each.key)
  ip    = each.value.ip
  host  = coalesce(each.value.host, each.value.ip)
  token = random_password.k3s_cluster_secret.result

  cidr = var.cidr

  connection = each.value.connection

  certificates = local.certificates_files

  annotations = each.value.annotations

  taints = each.value.taints

  depends_on = [tls_self_signed_cert.kubernetes_ca_certs]
}

// terraform_data used as dependency agregation.
/* resource "terraform_data" "kubernetes_ready" {
  depends_on = [
    terraform_data.servers_install, terraform_data.servers_drain, terraform_data.servers_annotation, terraform_data.servers_label, terraform_data.servers_taint,
    terraform_data.agents_install, terraform_data.agents_drain, terraform_data.agents_annotation, terraform_data.agents_label, terraform_data.agents_taint,
  ]
} */
