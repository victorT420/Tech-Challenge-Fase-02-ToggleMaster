output "cluster_name" { value = aws_eks_cluster.main.name }
output "cluster_endpoint" { value = aws_eks_cluster.main.endpoint }
output "cluster_ca" { value = aws_eks_cluster.main.certificate_authority[0].data }
output "region" { value = var.aws_region }
output "ecr_repositories" { value = { for name, repo in data.aws_ecr_repository.service : name => repo.repository_url } }
output "rds_endpoints" { value = { for name, db in aws_db_instance.postgres : name => db.endpoint } }
output "redis_endpoint" { value = aws_elasticache_cluster.redis.cache_nodes[0].address }
output "dynamodb_table" { value = aws_dynamodb_table.analytics.name }
output "sqs_url" { value = aws_sqs_queue.events.url }
output "sqs_arn" { value = aws_sqs_queue.events.arn }
output "irsa_roles" { value = { for name, role in aws_iam_role.workload : name => role.arn } }
output "database_urls" {
  value = {
    for name, db in aws_db_instance.postgres :
    name => "postgresql://toggle:${urlencode(var.db_password)}@${db.endpoint}/${local.databases[name]}?sslmode=require"
  }
  sensitive = true
}
