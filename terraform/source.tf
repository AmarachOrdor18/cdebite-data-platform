# My own copy of the source files. The bootcamp gives no access key,
# so its files are downloaded once and uploaded here. The pipeline reads this bucket.

resource "aws_s3_bucket" "source" {
  bucket = var.source_bucket
}

resource "aws_s3_bucket_public_access_block" "source" {
  bucket                  = aws_s3_bucket.source.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# The pipeline may read the copied files and the database login, and nothing else
data "aws_iam_policy_document" "pipeline_source" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.source.arn]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.source.arn}/*"]
  }
  statement {
    actions   = ["ssm:GetParameter"]
    resources = ["arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/production/supabase/database/credentials"]
  }
}

resource "aws_iam_user_policy" "pipeline_source" {
  name   = "source-read-only"
  user   = aws_iam_user.pipeline.name
  policy = data.aws_iam_policy_document.pipeline_source.json
}
