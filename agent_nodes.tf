/* locals {
  // Generate a map of all agents annotations in order to manage them through this module. This
  // generation is made in two steps:
  // - generate a list of objects representing all annotations, following this
  //   'template' {key = node_name|annotation_name, value = annotation_value}
  // - generate a map based on the generated list (using the field key as map key)
  agent_annotations_list = flatten([
    for nk, nv in var.agents : [
      // Because we need node name and annotation name when we remove the annotation resource, we need
      // to share them through the annotation key (each.value are not avaible on destruction).
      for ak, av in nv.annotations, {}) : av == null ? { key : "" } : { key : "${nk}${var.separator}${ak}", value : av }
    ]
  ])
  agent_annotations = local.managed_annotation_enabled ? { for o in local.agent_annotations_list : o.key => o.value if o.key != "" } : {}

  // Generate a map of all agents labels in order to manage them through this module. This
  // generation is made in two steps, following the same process than annotation's map.
  agent_labels_list = flatten([
    for nk, nv in var.agents : [
      // Because we need node name and label name when we remove the label resource, we need
      // to share them through the label key (each.value are not avaible on destruction).
      for lk, lv in nv.labels, {}) : lv == null ? { key : "" } : { key : "${nk}${var.separator}${lk}", value : lv }
    ]
  ])
  agent_labels = local.managed_label_enabled ? { for o in local.agent_labels_list : o.key => o.value if o.key != "" } : {}

  // Generate a map of all agents taints in order to manage them through this module. This
  // generation is made in two steps, following the same process than annotation's map.
  agent_taints_list = flatten([
    for nk, nv in var.agents : [
      // Because we need node name and taint name when we remove the taint resource, we need
      // to share them through the taint key (each.value are not avaible on destruction).
      for tk, tv in nv.taints, {}) : tv == null ? { key : "" } : { key : "${nk}${var.separator}${tk}", value : tv }
    ]
  ])
  agent_taints = local.managed_taint_enabled ? { for o in local.agent_taints_list : o.key => o.value if o.key != "" } : {}

  // Generate a map of all calculated agent fields, used during k3s installation.
  agents_metadata = {
    for key, agent in var.agents :
    key => {
      name = agent.name, key)
      ip   = agent.ip

      flags = join(" ", compact(concat(
        [
          "--node-ip ${agent.ip}",
          "--node-name '${agent.name, key)}'",
          "--server https://${local.root_advertise_ip_k3s}:6443",
          "--token ${random_password.k3s_cluster_secret.result}",
        ],
        var.global_flags,
        agent.flags, []),
        [for key, value in agent.taints, {}) : "--node-taint '${key}=${value}'" if value != null]
      )))

      immutable_fields_hash = sha1(join("", concat(
        [var.cluster_domain],
        var.global_flags,
        agent.flags, []),
      )))
    }
  }
  kubectl_cmd = var.use_sudo ? "sudo kubectl" : "kubectl"
}

// Install k3s agent
resource "terraform_data" "agents_install" {
  for_each = var.agents

  depends_on = [terraform_data.servers_install]
  input = {
    on_immutable_changes = local.agents_metadata[each.key].immutable_fields_hash
    on_new_version       = local.k3s_version
  }

  connection {
    type = each.value.connection.type

    host     = coalesce(each.value.connection.host, each.value.ip)
    user     = each.value.connection.user
    password = each.value.connection.password
    port     = each.value.connection.port
    timeout  = each.value.connection.timeout

    script_path    = each.value.connection.script_path
    private_key    = each.value.connection.private_key
    certificate    = each.value.connection.certificate
    agent          = each.value.connection.agent
    agent_identity = each.value.connection.agent_identity
    host_key       = each.value.connection.host_key

    https    = each.value.connection.https
    insecure = each.value.connection.insecure
    use_ntlm = each.value.connection.use_ntlm
    cacert   = each.value.connection.cacert

    bastion_host        = each.value.connection.bastion.host
    bastion_host_key    = each.value.connection.bastion.host_key
    bastion_port        = each.value.connection.bastion.port
    bastion_user        = each.value.connection.bastion.user
    bastion_password    = each.value.connection.bastion.password
    bastion_private_key = each.value.connection.bastion.private_key
    bastion_certificate = each.value.connection.bastion.certificate
  }

  // Upload k3s install script
  provisioner "file" {
    content     = data.http.k3s_installer.response_body
    destination = "/tmp/k3s-installer"
  }

  // Install k3s
  provisioner "remote-exec" {
    inline = [
      "${local.install_env_vars} INSTALL_K3S_VERSION=${local.k3s_version} sh /tmp/k3s-installer agent ${local.agents_metadata[each.key].flags}",
      "until systemctl is-active --quiet k3s-agent.service; do sleep 1; done"
    ]
  }
}

// Drain k3s node on destruction in order to safely move all workflows to another node.
resource "terraform_data" "agents_drain" {
  for_each = var.agents

  depends_on = [terraform_data.agents_install]
  input = {
    // Because some fields must be used on destruction, we need to store them into the current
    // object. The only way to do that is to use input to store theses fields.
    agent_name      = local.agents_metadata[split(var.separator, each.key)[0]].name
    connection_json = base64encode(jsonencode(local.root_server_connection))
    drain_timeout   = var.drain_timeout
    kubectl_cmd     = local.kubectl_cmd
  }
  // Because we use input as memory area, we need to ignore all changes on it.
  //lifecycle { ignore_changes = [input] }

  connection {
    type = jsondecode(base64decode(self.input.connection_json)).type

    host     = jsondecode(base64decode(self.input.connection_json)).host
    user     = jsondecode(base64decode(self.input.connection_json)).user
    password = jsondecode(base64decode(self.input.connection_json)).password
    port     = jsondecode(base64decode(self.input.connection_json)).port
    timeout  = jsondecode(base64decode(self.input.connection_json)).timeout

    script_path    = jsondecode(base64decode(self.input.connection_json)).script_path
    private_key    = jsondecode(base64decode(self.input.connection_json)).private_key
    certificate    = jsondecode(base64decode(self.input.connection_json)).certificate
    agent          = jsondecode(base64decode(self.input.connection_json)).agent
    agent_identity = jsondecode(base64decode(self.input.connection_json)).agent_identity
    host_key       = jsondecode(base64decode(self.input.connection_json)).host_key

    https    = jsondecode(base64decode(self.input.connection_json)).https
    insecure = jsondecode(base64decode(self.input.connection_json)).insecure
    use_ntlm = jsondecode(base64decode(self.input.connection_json)).use_ntlm
    cacert   = jsondecode(base64decode(self.input.connection_json)).cacert

    bastion_host        = jsondecode(base64decode(self.input.connection_json)).bastion.host
    bastion_host_key    = jsondecode(base64decode(self.input.connection_json)).bastion.host_key
    bastion_port        = jsondecode(base64decode(self.input.connection_json)).bastion.port
    bastion_user        = jsondecode(base64decode(self.input.connection_json)).bastion.user
    bastion_password    = jsondecode(base64decode(self.input.connection_json)).bastion.password
    bastion_private_key = jsondecode(base64decode(self.input.connection_json)).bastion.private_key
    bastion_certificate = jsondecode(base64decode(self.input.connection_json)).bastion.certificate
  }

  provisioner "remote-exec" {
    when = destroy
    inline = [
      "${self.input.kubectl_cmd} drain ${self.input.agent_name} --delete-local-data --force --ignore-daemonsets --timeout=${self.input.drain_timeout}"
    ]
  }
}

// Add/remove manually annotation on k3s agent
resource "terraform_data" "agents_annotation" {
  for_each = local.agent_annotations

  depends_on = [terraform_data.agents_install]
  input = {
    agent_name       = local.agents_metadata[split(var.separator, each.key)[0]].name
    annotation_name  = split(var.separator, each.key)[1]
    on_value_changes = each.value

    // Because some fields must be used on destruction, we need to store them into the current
    // object. The only way to do that is to use input to store theses fields.
    connection_json = base64encode(jsonencode(local.root_server_connection))
    kubectl_cmd     = local.kubectl_cmd
  }
  // Because we dont care about connection modification, we ignore its changes.
  lifecycle { ignore_changes = [input["connection_json"], input["kubectl_cmd"]] }

  connection {
    type = jsondecode(base64decode(self.input.connection_json)).type

    host     = jsondecode(base64decode(self.input.connection_json)).host
    user     = jsondecode(base64decode(self.input.connection_json)).user
    password = jsondecode(base64decode(self.input.connection_json)).password
    port     = jsondecode(base64decode(self.input.connection_json)).port
    timeout  = jsondecode(base64decode(self.input.connection_json)).timeout

    script_path    = jsondecode(base64decode(self.input.connection_json)).script_path
    private_key    = jsondecode(base64decode(self.input.connection_json)).private_key
    certificate    = jsondecode(base64decode(self.input.connection_json)).certificate
    agent          = jsondecode(base64decode(self.input.connection_json)).agent
    agent_identity = jsondecode(base64decode(self.input.connection_json)).agent_identity
    host_key       = jsondecode(base64decode(self.input.connection_json)).host_key

    https    = jsondecode(base64decode(self.input.connection_json)).https
    insecure = jsondecode(base64decode(self.input.connection_json)).insecure
    use_ntlm = jsondecode(base64decode(self.input.connection_json)).use_ntlm
    cacert   = jsondecode(base64decode(self.input.connection_json)).cacert

    bastion_host        = jsondecode(base64decode(self.input.connection_json)).bastion.host
    bastion_host_key    = jsondecode(base64decode(self.input.connection_json)).bastion.host_key
    bastion_port        = jsondecode(base64decode(self.input.connection_json)).bastion.port
    bastion_user        = jsondecode(base64decode(self.input.connection_json)).bastion.user
    bastion_password    = jsondecode(base64decode(self.input.connection_json)).bastion.password
    bastion_private_key = jsondecode(base64decode(self.input.connection_json)).bastion.private_key
    bastion_certificate = jsondecode(base64decode(self.input.connection_json)).bastion.certificate
  }

  provisioner "remote-exec" {
    inline = [
      "until kubectl get node ${self.input.agent_name}; do sleep 1; done",
      "${self.input.kubectl_cmd} annotate --overwrite node ${self.input.agent_name} ${self.input.annotation_name}=${self.input.on_value_changes}"
    ]
  }

  provisioner "remote-exec" {
    when = destroy
    inline = [
      "${self.input.kubectl_cmd} annotate node ${self.input.agent_name} ${self.input.annotation_name}-"
    ]
  }
}

// Add/remove manually label on k3s agent
resource "terraform_data" "agents_label" {
  for_each = local.agent_labels

  depends_on = [terraform_data.agents_install]
  input = {
    agent_name       = local.agents_metadata[split(var.separator, each.key)[0]].name
    label_name       = split(var.separator, each.key)[1]
    on_value_changes = each.value

    // Because some fields must be used on destruction, we need to store them into the current
    // object. The only way to do that is to use input to store theses fields.
    connection_json = base64encode(jsonencode(local.root_server_connection))
    kubectl_cmd     = local.kubectl_cmd
  }
  // Because we dont care about connection modification, we ignore its changes.
  lifecycle { ignore_changes = [input["connection_json"], input["kubectl_cmd"]] }

  connection {
    type = jsondecode(base64decode(self.input.connection_json)).type

    host     = jsondecode(base64decode(self.input.connection_json)).host
    user     = jsondecode(base64decode(self.input.connection_json)).user
    password = jsondecode(base64decode(self.input.connection_json)).password
    port     = jsondecode(base64decode(self.input.connection_json)).port
    timeout  = jsondecode(base64decode(self.input.connection_json)).timeout

    script_path    = jsondecode(base64decode(self.input.connection_json)).script_path
    private_key    = jsondecode(base64decode(self.input.connection_json)).private_key
    certificate    = jsondecode(base64decode(self.input.connection_json)).certificate
    agent          = jsondecode(base64decode(self.input.connection_json)).agent
    agent_identity = jsondecode(base64decode(self.input.connection_json)).agent_identity
    host_key       = jsondecode(base64decode(self.input.connection_json)).host_key

    https    = jsondecode(base64decode(self.input.connection_json)).https
    insecure = jsondecode(base64decode(self.input.connection_json)).insecure
    use_ntlm = jsondecode(base64decode(self.input.connection_json)).use_ntlm
    cacert   = jsondecode(base64decode(self.input.connection_json)).cacert

    bastion_host        = jsondecode(base64decode(self.input.connection_json)).bastion.host
    bastion_host_key    = jsondecode(base64decode(self.input.connection_json)).bastion.host_key
    bastion_port        = jsondecode(base64decode(self.input.connection_json)).bastion.port
    bastion_user        = jsondecode(base64decode(self.input.connection_json)).bastion.user
    bastion_password    = jsondecode(base64decode(self.input.connection_json)).bastion.password
    bastion_private_key = jsondecode(base64decode(self.input.connection_json)).bastion.private_key
    bastion_certificate = jsondecode(base64decode(self.input.connection_json)).bastion.certificate
  }

  provisioner "remote-exec" {
    inline = [
      "until ${self.input.kubectl_cmd} get node ${self.input.agent_name}; do sleep 1; done",
      "${self.input.kubectl_cmd} label --overwrite node ${self.input.agent_name} ${self.input.label_name}=${self.input.on_value_changes}"
    ]
  }

  provisioner "remote-exec" {
    when = destroy
    inline = [
      "${self.input.kubectl_cmd} label node ${self.input.agent_name} ${self.input.label_name}-"
    ]
  }
}

// Add manually taint on k3s agent
resource "terraform_data" "agents_taint" {
  for_each = local.agent_taints

  depends_on = [terraform_data.agents_install]
  input = {
    agent_name       = local.agents_metadata[split(var.separator, each.key)[0]].name
    taint_name       = split(var.separator, each.key)[1]
    on_value_changes = each.value

    // Because some fields must be used on destruction, we need to store them into the current
    // object. The only way to do that is to use input to store theses fields.
    connection_json = base64encode(jsonencode(local.root_server_connection))
    kubectl_cmd     = local.kubectl_cmd
  }
  // Because we dont care about connection modification, we ignore its changes.
  lifecycle { ignore_changes = [input["connection_json"], input["kubectl_cmd"]] }

  connection {
    type = jsondecode(base64decode(self.input.connection_json)).type

    host     = jsondecode(base64decode(self.input.connection_json)).host
    user     = jsondecode(base64decode(self.input.connection_json)).user
    password = jsondecode(base64decode(self.input.connection_json)).password
    port     = jsondecode(base64decode(self.input.connection_json)).port
    timeout  = jsondecode(base64decode(self.input.connection_json)).timeout

    script_path    = jsondecode(base64decode(self.input.connection_json)).script_path
    private_key    = jsondecode(base64decode(self.input.connection_json)).private_key
    certificate    = jsondecode(base64decode(self.input.connection_json)).certificate
    agent          = jsondecode(base64decode(self.input.connection_json)).agent
    agent_identity = jsondecode(base64decode(self.input.connection_json)).agent_identity
    host_key       = jsondecode(base64decode(self.input.connection_json)).host_key

    https    = jsondecode(base64decode(self.input.connection_json)).https
    insecure = jsondecode(base64decode(self.input.connection_json)).insecure
    use_ntlm = jsondecode(base64decode(self.input.connection_json)).use_ntlm
    cacert   = jsondecode(base64decode(self.input.connection_json)).cacert

    bastion_host        = jsondecode(base64decode(self.input.connection_json)).bastion.host
    bastion_host_key    = jsondecode(base64decode(self.input.connection_json)).bastion.host_key
    bastion_port        = jsondecode(base64decode(self.input.connection_json)).bastion.port
    bastion_user        = jsondecode(base64decode(self.input.connection_json)).bastion.user
    bastion_password    = jsondecode(base64decode(self.input.connection_json)).bastion.password
    bastion_private_key = jsondecode(base64decode(self.input.connection_json)).bastion.private_key
    bastion_certificate = jsondecode(base64decode(self.input.connection_json)).bastion.certificate
  }

  provisioner "remote-exec" {
    inline = [
      "until ${self.input.kubectl_cmd} get node ${self.input.agent_name}; do sleep 1; done",
      "${self.input.kubectl_cmd} taint node ${self.input.agent_name} ${self.input.taint_name}=${self.input.on_value_changes} --overwrite"
    ]
  }

  provisioner "remote-exec" {
    when = destroy
    inline = [
      "${self.input.kubectl_cmd} taint node ${self.input.agent_name} ${self.input.taint_name}-"
    ]
  }
}
 */
