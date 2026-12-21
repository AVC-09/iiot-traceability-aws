resource "local_sensitive_file" "device_cert" {
  content         = module.packaging-line.certificate_pem
  filename        = "${path.root}/../../../edge-simulator/certs/device.pem.crt"
  file_permission = "0644"
}

resource "local_sensitive_file" "private_key" {
  content         = module.packaging-line.certificate_private_key
  filename        = "${path.root}/../../../edge-simulator/certs/private.pem.key"
  file_permission = "0600"
}