variable "aws_region" {
  type    = string
  default = "eu-north-1"
}

variable "lake_bucket" {
  type        = string
  description = "Name of the data lake bucket. Must be unique across all of AWS."
}

variable "source_bucket" {
  type        = string
  description = "Name of the bucket that holds my copy of the source files. Must be unique."
}

variable "snowflake_organization" {
  type        = string
  description = "The part before the dash in the Snowflake account identifier"
}

variable "snowflake_account" {
  type        = string
  description = "The part after the dash in the Snowflake account identifier"
}

variable "snowflake_admin_user" {
  type        = string
  description = "Your own Snowflake login name"
}
