output "iot_endpoint" {
  value = data.aws_iot_endpoint.aws_iot_endpoint.endpoint_address
}

output "thing_name" {
  value = module.packaging-line.thing_name
}

output "certificate_pem" {
  value     = module.packaging-line.certificate_pem
  sensitive = true
}

output "certificate_private_key" {
  value     = module.packaging-line.certificate_private_key
  sensitive = true
}
