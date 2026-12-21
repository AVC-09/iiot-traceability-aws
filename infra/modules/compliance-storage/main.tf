# Creates an S3 bucket
resource "aws_s3_bucket" "compliance_storage" {
  bucket = var.bucket_name
  force_destroy = var.environment != "prod" ? true : false # Allow force destroy for non-production environments
  object_lock_enabled = true
}

# Public access block for the created S3 bucket
resource "aws_s3_bucket_public_access_block" "bucket_public_access_block" {
  bucket = aws_s3_bucket.compliance_storage.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Enable versioning for the created S3 bucket
resource "aws_s3_bucket_versioning" "bucket_versioning" {
  bucket = aws_s3_bucket.compliance_storage.id

  versioning_configuration {
    status = "Enabled"
  }
}

# Enable object lock for the created S3 bucket
resource "aws_s3_bucket_object_lock_configuration" "bucket_object_lock_configuration" {
  bucket = aws_s3_bucket.compliance_storage.id

  rule {
    default_retention {
      mode =  var.environment == "prod" ? "COMPLIANCE" : "GOVERNANCE" # Force compliance mode for production, governance mode for other environments
      years = var.environment == "prod" ? 5 : 1 # Retention period: 5 years for production, 1 year for other environments
    }
  }
  depends_on = [aws_s3_bucket_versioning.bucket_versioning] # Ensure versioning is enabled before applying object lock configuration
}

# Enable server-side encryption for the created S3 bucket
resource "aws_s3_bucket_server_side_encryption_configuration" "bucket_server_side_encryption_configuration" {
  bucket = aws_s3_bucket.compliance_storage.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "AES256"
    }
    blocked_encryption_types = ["NONE"]
  }
}

