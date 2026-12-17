output "thing_name" {
  value = aws_iot_thing.packaging_line.name
}

output "thing_arn" {
  value = aws_iot_thing.packaging_line.arn
}

output "certificate_pem" {
  value     = aws_iot_certificate.packaging_line_cert.certificate_pem
  sensitive = true
}

output "certificate_private_key" {
  value     = aws_iot_certificate.packaging_line_cert.private_key
  sensitive = true
}
