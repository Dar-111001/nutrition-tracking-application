output "app_url" {
  description = "Open this in a browser once the service is healthy (and, with CloudFront, the frontend is uploaded)."
  value       = module.app.app_url
}

output "pocketbase_admin_url" {
  description = "PocketBase admin UI (log in with the admin email and password)."
  value       = module.app.app_url != null ? "${module.app.app_url}/_/" : null
}

output "frontend_bucket_name" {
  description = "S3 bucket holding the React build (only with use_cloudfront)."
  value       = module.app.frontend_bucket_name
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution in front of the app (only with use_cloudfront)."
  value       = module.app.cloudfront_distribution_id
}

output "frontend_deploy_command" {
  description = "Run from the repository root after `npm ci && npm run build` to publish the frontend (only with use_cloudfront)."
  value       = module.app.frontend_deploy_command
}

output "alb_dns_name" {
  description = "DNS name of the load balancer, for a CNAME or Route 53 alias record."
  value       = module.app.alb_dns_name
}

output "alb_zone_id" {
  description = "Hosted zone ID of the load balancer, for a Route 53 alias record."
  value       = module.app.alb_zone_id
}

output "registry_url" {
  description = "ECR registry to push images to: REGISTRY=<this> TAG=<image_tag> docker compose build && docker compose push"
  value       = module.app.registry_url != null ? module.app.registry_url : ""
}

output "ecr_repository_urls" {
  description = "ECR repository URL per image."
  value       = module.app.ecr_repository_urls
}

output "ecs_cluster_name" {
  description = "ECS cluster name (for `aws ecs` commands)."
  value       = module.app.ecs_cluster_name
}

output "ecs_service_name" {
  description = "ECS service name. Redeploy after pushing new images with: aws ecs update-service --cluster <cluster> --service <service> --force-new-deployment"
  value       = module.app.ecs_service_name
}

output "efs_file_system_id" {
  description = "EFS file system holding the PocketBase data."
  value       = try(module.efs[0].id, null)
}

output "vpc_id" {
  description = "ID of the VPC."
  value       = module.app.vpc_id
}

output "pocketbase_admin_password_ssm_parameter" {
  description = "SSM parameter holding the admin password: aws ssm get-parameter --with-decryption --name <this>"
  value       = try(module.ssm_pocketbase_admin_password[0].ssm_parameter_name, null)
}

output "pocketbase_admin_password" {
  description = "The PocketBase admin password (generated when left empty). Show it with: terraform output -raw pocketbase_admin_password"
  value       = local.pocketbase_admin_password
  sensitive   = true
}
