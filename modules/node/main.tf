// Install k3s server
resource "terraform_data" "ca_certificates" {
  for_each = { for v in var.certificates : v.file_name => try(nonsensitive(v.file_content), v.file_content) }

  connection {
    type = var.connection.type

    host     = coalesce(var.connection.host, var.ip)
    user     = var.connection.user
    password = var.connection.password
    port     = var.connection.port
    timeout  = var.connection.timeout

    script_path    = var.connection.script_path
    private_key    = var.connection.private_key
    certificate    = var.connection.certificate
    agent          = var.connection.agent
    agent_identity = var.connection.agent_identity
    host_key       = var.connection.host_key

    https    = var.connection.https
    insecure = var.connection.insecure
    use_ntlm = var.connection.use_ntlm
    cacert   = var.connection.cacert

    bastion_host        = var.connection.bastion.host
    bastion_host_key    = var.connection.bastion.host_key
    bastion_port        = var.connection.bastion.port
    bastion_user        = var.connection.bastion.user
    bastion_password    = var.connection.bastion.password
    bastion_private_key = var.connection.bastion.private_key
    bastion_certificate = var.connection.bastion.certificate
  }

  provisioner "file" {
    content     = each.value
    destination = "/var/lib/rancher/k3s/server/tls/${each.key}"
  }
}

resource "terraform_data" "servers_install" {

  depends_on = [terraform_data.ca_certificates]
  input = {
    name = var.name
    ip   = var.ip
    //on_new_version       = local.k3s_version
    annotations   = var.annotations
    flags         = local.flags
    labels        = var.labels
    taints        = var.taints
    drain_timeout = "120s"
    connection    = var.connection
    k3s_installer = var.k3s_installer
  }

  connection {
    type = self.input.connection.type

    host     = coalesce(self.input.connection.host, self.input.ip)
    user     = self.input.connection.user
    password = self.input.connection.password
    port     = self.input.connection.port
    timeout  = self.input.connection.timeout

    script_path    = self.input.connection.script_path
    private_key    = self.input.connection.private_key
    certificate    = self.input.connection.certificate
    agent          = self.input.connection.agent
    agent_identity = self.input.connection.agent_identity
    host_key       = self.input.connection.host_key

    https    = self.input.connection.https
    insecure = self.input.connection.insecure
    use_ntlm = self.input.connection.use_ntlm
    cacert   = self.input.connection.cacert

    bastion_host        = self.input.connection.bastion.host
    bastion_host_key    = self.input.connection.bastion.host_key
    bastion_port        = self.input.connection.bastion.port
    bastion_user        = self.input.connection.bastion.user
    bastion_password    = self.input.connection.bastion.password
    bastion_private_key = self.input.connection.bastion.private_key
    bastion_certificate = self.input.connection.bastion.certificate
  }

  // Upload k3s file
  provisioner "file" {
    content     = self.input.k3s_installer
    destination = "/tmp/k3s-installer"
  }

  // Install k3s server
  provisioner "remote-exec" {
    inline = [
      //"${local.install_env_vars} INSTALL_K3S_VERSION=${local.k3s_version} sh /tmp/k3s-installer server ${local.flags}",
      "sh /tmp/k3s-installer server ${self.input.flags}",
      "until systemctl is-active --quiet k3s-agent.service; do sleep 1; done",
      // "until ${local.kubectl_cmd} get node ${var.name}; do sleep 1; done"
    ]
  }

  provisioner "remote-exec" {
    when = create
    inline = concat(
      [for k, v in self.input.annotations : "kubectl annotate --overwrite node ${self.input.name} ${k}=${v}"],
      [for k, v in self.input.labels : "kubectl label --overwrite node ${self.input.name} ${k}=${v}"],
      [for k, v in self.input.taints : "kubectl taint --overwrite node ${self.input.name} ${k}=${v}"]
    )
  }

  provisioner "remote-exec" {
    when = destroy
    inline = concat(
      ["kubectl drain ${self.input.name} --delete-local-data --force --ignore-daemonsets --timeout=${self.input.drain_timeout}"],
      [for k, v in self.input.annotations : "kubectl annotate node ${self.input.name} ${k}-"],
      [for k, v in self.input.labels : "kubectl label node ${self.input.name} ${k}-"],
      [for k, v in self.input.taints : "kubectl taint node ${self.input.name} ${k}-"]
    )
  }
}
