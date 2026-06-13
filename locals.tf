locals {
  root_server_key = element(keys(var.servers), 0)
  root_server     = element(values(var.servers), 0)
}
