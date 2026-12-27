output "lake_bucket" {
  value = aws_s3_bucket.lake.bucket
}

output "pipeline_iam_user" {
  value = aws_iam_user.pipeline.name
}

output "snowflake_account" {
  value = "${var.snowflake_organization}-${var.snowflake_account}"
}
