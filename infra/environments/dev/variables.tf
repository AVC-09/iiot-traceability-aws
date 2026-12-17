variable "aws_region" {
  description = "AWS region where resources will be deployed"
  type        = string
  default     = "eu-west-1"
}

variable "environment" {
  description = "Deployment environment (e.g., dev, staging, prod)"
  type        = string
  default     = "dev"
}

variable "plant_name" {
  description = "Name of the plant where resources are located"
  type        = string
}

variable "line_name" {
  description = "Name of the packaging line"
  type        = string
}

variable "encode_payload_dlq" {
  description = "Whether to encode the payload sent to the DLQ"
  type        = bool
  default     = false
}