# -----------------------------------------------------------------------------------------------------------------
# Create an S3 bucket for analytics data with public access blocked, server-side encryption enabled, 
# and a lifecycle rule to delete objects after 7 days
# -----------------------------------------------------------------------------------------------------------------
resource "aws_s3_bucket" "analytics_bucket" {
  bucket        = "iiot-analytics-bucket-${data.aws_caller_identity.current.account_id}-${var.environment}"
  force_destroy = var.environment != "prod" ? true : false # Allow force destroy for non-production environments

}

resource "aws_s3_bucket_public_access_block" "analytics_bucket_public_access_block" {
  bucket = aws_s3_bucket.analytics_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "analytics_bucket_sse_config" {
  bucket = aws_s3_bucket.analytics_bucket.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    blocked_encryption_types = ["NONE"]
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "analytics_bucket_lifecycle" {
  bucket = aws_s3_bucket.analytics_bucket.bucket

  rule {
    id     = "analytics-bucket-lifecycle-rule"
    status = "Enabled"
    filter {
      prefix = "athena-results/"
    }
    expiration {
      days = 7
    }
  }
}

# -----------------------------------------------------------------------------------------------------------------
# Create an Athena workgroup pointing to the Compliance S3 Bucket
# -----------------------------------------------------------------------------------------------------------------
resource "aws_athena_workgroup" "analytics_workgroup" {
  name = "iiot-analytics-workgroup-${var.environment}"
  force_destroy = var.environment != "prod" ? true : false # Allow force destroy for non-production environments
  configuration {
    result_configuration {
      output_location = "s3://${aws_s3_bucket.analytics_bucket.bucket}/athena-results/"
      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
    enforce_workgroup_configuration = true
    bytes_scanned_cutoff_per_query = 104857600 # 100 MB cutoff for queries to prevent accidental large scans
  }
}

# -----------------------------------------------------------------------------------------------------------------
# Create a Glue database and table for analytics data, pointing to the analytics S3 bucket
# -----------------------------------------------------------------------------------------------------------------
resource "aws_glue_catalog_database" "analytics_database" {
  name        = "iiot_analytics_db_${var.environment}"
  description = "Catalog DB for serialization events in ${var.environment} environment"
}

resource "aws_glue_catalog_table" "analytics_table" {
  database_name = aws_glue_catalog_database.analytics_database.name
  name          = "serialization_events"
  table_type    = "EXTERNAL_TABLE" # Indicates that the table points to data stored outside of Glue (in S3). Decouples the schema from the data storage, allowing for flexible data management and analysis.

  # Partition Projection: Avoids the need to excecute MSCK REPAIR TABLE
  parameters = {
    "classification"            = "json"
    "projection.enabled"        = "true"
    "projection.year.type"      = "integer"
    "projection.year.range"     = "2026,2035"
    "projection.month.type"     = "integer"
    "projection.month.range"    = "1,12"
    "projection.month.digits"   = "2"
    "projection.day.type"       = "integer"
    "projection.day.range"      = "1,31"
    "projection.day.digits"     = "2"
    "storage.location.template" = "s3://${module.compliance_storage.bucket_id}/serialization/year=$${year}/month=$${month}/day=$${day}/"
  }

  # From where and how to read the data
  storage_descriptor {
    location      = "s3://${module.compliance_storage.bucket_id}/serialization/"
    input_format  = "org.apache.hadoop.mapred.TextInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.HiveIgnoreKeyTextOutputFormat"

    ser_de_info {
      serialization_library = "org.openx.data.jsonserde.JsonSerDe"
      name                  = "json-serde"
    }
    # Schema of the JSON data stored in S3. Including enriched fields added by the IoT Rule.
    columns {
      name = "event_id"
      type = "string"
    }
    columns {
      name = "plant"
      type = "string"
    }
    columns {
      name = "line"
      type = "string"
    }
    columns {
      name = "gtin"
      type = "string"
    }
    columns {
      name = "serial_number"
      type = "string"
    }
    columns {
      name = "batch_id"
      type = "string"
    }
    columns {
      name = "exp_date"
      type = "string"
    }
    columns {
      name = "status"
      type = "string"
    }
    columns {
      name = "timestamp"
      type = "string"
    }
    columns {
      name = "mqtt_topic"
      type = "string"
    }
    columns {
      name = "aws_ingest_timestamp"
      type = "bigint"
    }
  }
  # Partition keys (matching the folders in S3: year=/month=/day=)
  partition_keys {
    name = "year"
    type = "string"
  }
  partition_keys {
    name = "month"
    type = "string"
  }
  partition_keys {
    name = "day"
    type = "string"
  }
}

# -----------------------------------------------------------------------------------------------------------------
# Create named queries in Athena for common analytics tasks, pointing to the analytics database and table
# -----------------------------------------------------------------------------------------------------------------
resource "aws_athena_named_query" "batch_traceability" {
  name        = "batch-traceability-by-date"
  workgroup   = aws_athena_workgroup.analytics_workgroup.id
  database    = aws_glue_catalog_database.analytics_database.name
  description = "Count units grouped by batch_id, gtin, and status"
  query       = file("${path.module}/../../../docs/sql/batch_traceability.sql")
}

resource "aws_athena_named_query" "duplicates-check" {
  name        = "batch-duplicates-check"
  workgroup   = aws_athena_workgroup.analytics_workgroup.id
  database    = aws_glue_catalog_database.analytics_database.name
  description = "Counts duplicates on a given batch"
  query       = file("${path.module}/../../../docs/sql/batch_duplicates.sql")
}

resource "aws_athena_named_query" "ingress-latency" {
  name        = "batch-ingress-latency"
  workgroup   = aws_athena_workgroup.analytics_workgroup.id
  database    = aws_glue_catalog_database.analytics_database.name
  description = "Calculates ingress latency for item in batch"
  query       = file("${path.module}/../../../docs/sql/batch_ingress_latency.sql")
}