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

# IAM Role that allows IoT to assume the role and send messages to SQS
resource "aws_iam_role" "iot_sqs_role" {
  name = "${var.environment}-iot-sqs-role"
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

# AWS IAM Policy that allows IoT to send messages to SQS
resource "aws_iam_role_policy" "iot_sqs_policy" {
  name = "${var.environment}-iot-sqs-policy"
  role = aws_iam_role.iot_sqs_role.id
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
    ]
  })
}

# MQTT Broker Rule that sends messages to SQS DLQ if Firehose delivery fails
resource "aws_iot_topic_rule" "iot_to_sqs_dlq_rule" {
  name        = "${var.environment}_iot_to_firehose_dlq_rule"
  description = "Rule to send messages to SQS DLQ if Firehose delivery fails"
  enabled     = true
  sql_version = "2016-03-23"
  sql         = "SELECT *, topic() as mqtt_topic, timestamp() as aws_ingest_timestamp FROM 'pharma/+/+/serialization'"

  republish { #Meant to fail as Firehose delivery is not configured yet, so messages will be sent to SQS DLQ
    role_arn = aws_iam_role.iot_sqs_role.arn
    topic    = "pharma/error-test"
  }

  error_action {
    sqs {
      role_arn   = aws_iam_role.iot_sqs_role.arn
      queue_url  = aws_sqs_queue.iot_sqs_dlq.url
      use_base64 = var.encode_payload_dlq # To be able to inspect the message in plain text
    }
  }
}


