module "k3s" {
  source                   = "../../"
  k3s_version              = "v1.0.0"
  cluster_domain           = "k8s.appkins.net"
  generate_ca_certificates = true
  cidr = {
    pods     = "10.0.0.0/16"
    services = "10.1.0.0/16"
  }
  drain_timeout  = "30s"
  managed_fields = ["label", "taint"]
  global_flags = [
    "--tls-san k8s.appkins.net"
  ]
  servers = {
    bigboi = {
      ip   = "192.168.50.75" // internal node IP
      host = "appkins.net"
      connection = {
        host        = "appkins.net" // public node IP
        user        = "root"
        private_key = file("/Users/atkini01/.ssh/id_ed25519")
      }
      flags = [
        "--flannel-backend=none",
        "--no-flannel",
        "--disable-network-policy",
        "--disable-kube-proxy",
        "--disable=traefik",
      ]
      labels = { "node.kubernetes.io/type" = "master" }
      taints = { "node.k3s.io/type" = "server:NoSchedule" }
    }
  }
  agents = {
  }
}
