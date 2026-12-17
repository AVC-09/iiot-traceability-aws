# Define data sources to retrieve information about the current AWS account and region
data "aws_caller_identity" "current" {}

data "aws_region" "current" {}


# Create an IoT Thing representing the packaging line
resource "aws_iot_thing" "packaging_line" {
  name = "plant-${var.plant_name}-${var.line_name}-thing"
}

# Create an IoT Certificate for the packaging line
resource "aws_iot_certificate" "packaging_line_cert" {
  active = true
}

# Create an IoT Policy that allows the packaging line to publish and subscribe t
resource "aws_iot_policy" "pubsub" {
  name = "PubSubTo-plant-${var.plant_name}-${var.line_name}-policy"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = [
          "iot:Connect",
        ]
        Effect   = "Allow"
        Resource = "arn:aws:iot:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:client/$${iot:Connection.Thing.ThingName}"
      },
      {
        Action = [
          "iot:Publish",
        ]
        Effect = "Allow"
        Resource = ["arn:aws:iot:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:topic/pharma/${var.plant_name}/${var.line_name}/telemetry",
          "arn:aws:iot:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:topic/pharma/${var.plant_name}/${var.line_name}/serialization"
        ]
      },
      {
        Action = [
          "iot:Receive",
        ]
        Effect   = "Allow"
        Resource = "arn:aws:iot:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:topic/pharma/${var.plant_name}/${var.line_name}/commands"
      },
      {
        Action = [
          "iot:Subscribe",
        ]
        Effect   = "Allow"
        Resource = "arn:aws:iot:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:topicfilter/pharma/${var.plant_name}/${var.line_name}/commands"
      }
    ]
  })
}

# Attach the IoT Certificate to the IoT Thing
resource "aws_iot_thing_principal_attachment" "iot_thing_attachment" {
  principal = aws_iot_certificate.packaging_line_cert.arn
  thing     = aws_iot_thing.packaging_line.name
}

# Attach the IoT Policy to the IoT Certificate
resource "aws_iot_policy_attachment" "policy_attachment" {
  policy = aws_iot_policy.pubsub.name
  target = aws_iot_certificate.packaging_line_cert.arn
}

