output "vpc_id" {
  value = aws_vpc.main.id
}

output "k3s_server_public_ip" {
  value = aws_instance.k3s_server.public_ip
}

output "k3s_server_instance_id" {
  value = aws_instance.k3s_server.id
}

output "k3s_server_private_ip" {
  value = aws_instance.k3s_server.private_ip
}

output "k3s_worker_public_ip" {
  value = aws_instance.k3s_worker.public_ip
}

output "uploads_bucket_name" {
  value = aws_s3_bucket.uploads.bucket
}

output "backups_bucket_name" {
  value = aws_s3_bucket.backups.bucket
}

output "ssm_parameter_prefix" {
  value = "/${var.prefix}"
}
