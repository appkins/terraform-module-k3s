variable "advertise_ip" {
  description = "IP used to advertise the node."
  type        = string
  nullable    = false
}

variable "annotations" {
  description = "Annotations to pass to the node."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "certificates" {
  description = "Certificates to use for the node."
  type = list(object({
    file_name    = string
    file_content = string
  }))
}

variable "cidr" {
  description = "K3s network CIDRs (see https://rancher.com/docs/k3s/latest/en/installation/install-options/)."
  type = object({
    pods     = string
    services = string
  })
  nullable = false
}

variable "connection" {
  description = "Connection to the node."
  type = object({
    host        = optional(string)
    type        = optional(string, "ssh")
    user        = optional(string, "root")
    private_key = optional(string)
    password    = optional(string)
    timeout     = optional(string)
    port        = optional(number, 22)

    script_path    = optional(string)
    certificate    = optional(string)
    agent          = optional(string)
    agent_identity = optional(string)
    host_key       = optional(string)

    https    = optional(string)
    insecure = optional(string)
    use_ntlm = optional(string)
    cacert   = optional(string)

    bastion = optional(object({
      host        = optional(string)
      host_key    = optional(string)
      port        = optional(string)
      user        = optional(string)
      password    = optional(string)
      private_key = optional(string)
      certificate = optional(string)
    }), {})
  })
  nullable = false
}

variable "flags" {
  description = "Flags to pass to the node."
  type        = list(string)
  default     = []
  nullable    = false
}

variable "host" {
  description = "Host of the node."
  type        = string
  nullable    = true
}

variable "init" {
  description = "Whether the node is a root node."
  type        = bool
  default     = false
  nullable    = false
}

variable "ip" {
  description = "IP of the node."
  type        = string
  nullable    = false
}

variable "k3s_install_env_vars" {
  description = "Extra environment variables to pass to the k3s installer."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "k3s_installer" {
  description = "Path to the k3s installer."
  type        = string
  nullable    = false
}

variable "labels" {
  description = "Labels to pass to the node."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "name" {
  description = "Name of the node."
  type        = string
  nullable    = false
}

variable "root" {
  description = "Whether the node is a root node."
  type        = bool
  default     = false
  nullable    = false
}

variable "taints" {
  description = "Taints to pass to the node."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "token" {
  description = "Token used to join the cluster."
  type        = string
  nullable    = false
}
