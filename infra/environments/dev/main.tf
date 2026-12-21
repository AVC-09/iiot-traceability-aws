# Data source for the current AWS account ID
data "aws_caller_identity" "current" {}

# Data source for the AWS IoT Endpoint
data "aws_iot_endpoint" "aws_iot_endpoint" {
  endpoint_type = "iot:Data-ATS"
}

# Instance of the packaging-line module for the dev environment
module "packaging-line" {
  source     = "../../modules/packaging-line"
  plant_name = var.plant_name
  line_name  = var.line_name
}

# SQS Queue to use as DLQ for failed messages to Firehose
resource "aws_sqs_queue" "iot_sqs_dlq" {
  name                      = "pharma-iot-rules-dlq"
  sqs_managed_sse_enabled   = true
  max_message_size          = 262144  #Maximum message size for SQS is 256KB
  message_retention_seconds = 1209600 #Maximum retention period for SQS is 14 days
  receive_wait_time_seconds = 20
}

# S3 Bucket for compliance storage, created using the compliance-storage module
module "compliance_storage" {
  source      = "../../modules/compliance-storage"
  bucket_name = "iiot-compliance-storage-${data.aws_caller_identity.current.account_id}-${var.environment}"
  environment = var.environment
} 

# IAM Role for IoT to send messages to SQS and Firehose
resource "aws_iam_role" "iot_rule_role" {
  name = "${var.environment}-iot-rule-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "iot.amazonaws.com"
        }
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      },
    ]
  })
}

# AWS IAM Policy that allows IoT to send messages to SQS and Firehose
resource "aws_iam_role_policy" "iot_rule_policy" {
  name = "${var.environment}-iot-sqs-firehose-policy"
  role = aws_iam_role.iot_rule_role.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "sqs:SendMessage",
        ]
        Effect   = "Allow"
        Resource = aws_sqs_queue.iot_sqs_dlq.arn
      },
      {
        Action = [
          "firehose:PutRecord",
        ]
        Effect   = "Allow"
        Resource = aws_kinesis_firehose_delivery_stream.s3_delivery_stream.arn
      },
    ]
  })
}


# IAM Role for Firehose to send messages to S3
resource "aws_iam_role" "firehose_role" {
  name = "${var.environment}-firehose-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Sid    = ""
        Principal = {
          Service = "firehose.amazonaws.com"
        }
        Condition = {
          StringEquals = {
            "aws:SourceAccount" = data.aws_caller_identity.current.account_id
          }
        }
      },
    ]
  })
}

# AWS IAM Policy that allows Firehose to send messages to S3
resource "aws_iam_role_policy" "firehose_s3_policy" {
  name = "${var.environment}-firehose-s3-policy"
  role = aws_iam_role.firehose_role.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "s3:GetBucketLocation",
          "s3:ListBucket",
        ]
        Effect   = "Allow"
        Resource = [
          module.compliance_storage.bucket_arn,
        ]
      },
      {
        Action = [
          "s3:PutObject",
          "s3:AbortMultipartUpload",
        ]
        Effect   = "Allow"
        Resource = [
          "${module.compliance_storage.bucket_arn}/*",
        ]
      },
    ]
  })
}

# Firehose Delivery Stream that sends messages to S3 with extended configuration
resource "aws_kinesis_firehose_delivery_stream" "s3_delivery_stream" {
  name        = "iiot-traceability-firehose-extended-s3-stream"
  destination = "extended_s3"
  extended_s3_configuration {
    role_arn       = aws_iam_role.firehose_role.arn
    bucket_arn     = module.compliance_storage.bucket_arn
    buffering_size = 1
    buffering_interval = 60

    prefix              = "serialization/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"
    error_output_prefix = "errors/!{firehose:error-output-type}/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"

  }
}

# MQTT Broker Rule that sends messages to SQS DLQ if Firehose delivery fails
resource "aws_iot_topic_rule" "iot_to_sqs_dlq_rule" {
  name        = "${var.environment}_iot_to_firehose_dlq_rule"
  description = "Rule to send messages to SQS DLQ if Firehose delivery fails"
  enabled     = true
  sql_version = "2016-03-23"
  sql         = "SELECT *, topic() as mqtt_topic, timestamp() as aws_ingest_timestamp FROM 'pharma/+/+/serialization'"

  firehose {
    delivery_stream_name = aws_kinesis_firehose_delivery_stream.s3_delivery_stream.name
    role_arn             = aws_iam_role.iot_rule_role.arn
    separator            = "\n" # Use newline as the separator for records sent to Firehose
  }

  error_action {
    sqs {
      role_arn   = aws_iam_role.iot_rule_role.arn
      queue_url  = aws_sqs_queue.iot_sqs_dlq.url
      use_base64 = false # AWS will encode it automatically on error actions.
    }
  }
}



