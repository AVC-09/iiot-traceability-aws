output "bucket_id" {
  value = aws_s3_bucket.compliance_storage.id
}

output "bucket_arn" {
  value = aws_s3_bucket.compliance_storage.arn
}