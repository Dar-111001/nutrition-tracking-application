# Network, images, load balancer, ECS service and the static frontend all come
# from the shared serverless application module:
#
#   browser -> CloudFront --(default)------> private S3 bucket (the React build)
#                      \---(/api/*, /_/*)--> ALB -> task: app (nginx :80) -> api (:4000) -> pocketbase (:8090) -> EFS
#
# The module's Aurora database is turned off: PocketBase keeps its data in a
# SQLite file on EFS (storage.tf). SQLite allows a single writer, so the
# service is pinned to exactly one task and a deploy stops the old task
# before starting the new one.

locals {
  ecr_repository_names = { for k in ["app", "api", "pocketbase"] : k => "${var.project_name}-${k}" }

  # try(): the repositories don't exist when create or create_ecr_repositories is false
  ecr_urls = { for k, repo in local.ecr_repository_names : k => try(module.app.ecr_repository_urls[repo], "") }

  app_image        = var.app_image != "" ? var.app_image : "${local.ecr_urls["app"]}:${var.image_tag}"
  api_image        = var.api_image != "" ? var.api_image : "${local.ecr_urls["api"]}:${var.image_tag}"
  pocketbase_image = var.pocketbase_image != "" ? var.pocketbase_image : "${local.ecr_urls["pocketbase"]}:${var.image_tag}"
}

module "app" {
  source = "git::https://github.com/Dar-111001/basic-application-module.git?ref=v1.0.0"

  create = var.create
  name   = local.name # tags come from the provider's default_tags

  budget_limit_usd    = var.budget_limit_usd
  budget_alert_emails = var.budget_alert_emails

  # ---- Network ----
  vpc_cidr           = var.vpc_cidr
  az_count           = var.az_count
  enable_nat_gateway = var.enable_nat_gateway

  # ---- Frontend ----
  # With CloudFront, the React build is served from S3 and only the API and
  # the PocketBase admin UI reach the task. Without it, nginx serves everything.
  create_frontend          = var.use_cloudfront
  api_path_patterns        = ["/api/*", "/_/*"]
  frontend_spa_routing     = true
  frontend_aliases         = var.domain_names
  frontend_certificate_arn = var.cloudfront_certificate_arn
  frontend_price_class     = var.cloudfront_price_class

  # ---- Images ----
  ecr_repositories         = var.create_ecr_repositories ? values(local.ecr_repository_names) : []
  ecr_force_delete         = var.ecr_force_delete
  ecr_image_tag_mutability = var.ecr_image_tag_mutability
  ecr_keep_last_images     = var.ecr_keep_last_images

  # ---- Load balancer ----
  container_name          = "app"
  container_port          = local.app_port
  health_check_path       = var.healthcheck_path
  health_check_port       = var.healthcheck_port
  alb_certificate_arn     = var.alb_certificate_arn
  alb_domain_name         = var.alb_domain_name
  alb_ingress_cidr        = var.alb_ingress_cidr
  alb_idle_timeout        = 75 # above nginx's 70 s API read timeout
  alb_deletion_protection = var.alb_deletion_protection

  # ---- Task size and platform ----
  task_cpu                  = var.task_cpu
  task_memory               = var.task_memory
  cpu_architecture          = var.cpu_architecture
  use_fargate_spot          = var.use_fargate_spot
  enable_execute_command    = var.enable_execute_command
  enable_container_insights = var.enable_container_insights
  log_retention_days        = var.log_retention_days

  # ---- Exactly one task, always ----
  # Two PocketBase tasks must never share the SQLite file. A deploy stops the
  # old task first: a short outage instead of a corrupted database.
  min_tasks                          = 1
  max_tasks                          = 1
  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100
  health_check_grace_period_seconds  = 120

  # ---- Database: PocketBase on EFS instead of Aurora ----
  create_database = false

  volumes = {
    pb_data = {
      efs_volume_configuration = {
        file_system_id     = try(module.efs[0].id, "")
        transit_encryption = "ENABLED"
      }
    }
  }

  task_exec_ssm_param_arns = compact([
    try(module.ssm_pocketbase_admin_password[0].ssm_parameter_arn, ""),
    try(module.ssm_app_user_password[0].ssm_parameter_arn, ""),
  ])

  # ---- Containers (they share localhost) ----
  container_definitions = {
    app = {
      image = local.app_image
      portMappings = concat(
        [{ name = "http", containerPort = local.app_port, hostPort = local.app_port, protocol = "tcp" }],
        local.separate_healthcheck_port ? [{ name = "health", containerPort = var.healthcheck_port, hostPort = var.healthcheck_port, protocol = "tcp" }] : [],
      )
      environment = [
        { name = "PORT", value = tostring(local.app_port) },
        { name = "API_URL", value = "http://localhost:${local.api_port}" },
        { name = "POCKETBASE_URL", value = "http://localhost:${local.pocketbase_port}" },
        { name = "HEALTHCHECK_PATH", value = var.healthcheck_path },
        { name = "HEALTHCHECK_PORT", value = tostring(var.healthcheck_port) },
      ]
      dependsOn = [{ containerName = "api", condition = "HEALTHY" }]
      healthCheck = {
        command     = ["CMD", "healthcheck"]
        interval    = 15
        timeout     = 5
        retries     = 3
        startPeriod = 30
      }
    }

    api = {
      image = local.api_image
      portMappings = [
        { name = "api", containerPort = local.api_port, hostPort = local.api_port, protocol = "tcp" }
      ]
      environment = [
        { name = "PORT", value = tostring(local.api_port) },
        { name = "POCKETBASE_URL", value = "http://localhost:${local.pocketbase_port}" },
        { name = "HEALTHCHECK_PATH", value = var.api_healthcheck_path },
        { name = "OPENFOODFACTS_URL", value = var.openfoodfacts_url },
        { name = "UPSTREAM_TIMEOUT_MS", value = tostring(var.upstream_timeout_ms) },
        { name = "FOOD_SEARCH_TIMEOUT_MS", value = tostring(var.food_search_timeout_ms) },
      ]
      dependsOn = [{ containerName = "pocketbase", condition = "HEALTHY" }]
      healthCheck = {
        command     = ["CMD", "node", "healthcheck.js"]
        interval    = 15
        timeout     = 5
        retries     = 3
        startPeriod = 20
      }
    }

    pocketbase = {
      image = local.pocketbase_image
      portMappings = [
        { name = "pocketbase", containerPort = local.pocketbase_port, hostPort = local.pocketbase_port, protocol = "tcp" }
      ]
      environment = [
        { name = "PB_PORT", value = tostring(local.pocketbase_port) },
        { name = "PB_DATA_DIR", value = "/pb/pb_data" },
        { name = "PB_ADMIN_EMAIL", value = var.pocketbase_admin_email },
        { name = "APP_USER_EMAIL", value = local.app_user_email },
      ]
      secrets = [
        { name = "PB_ADMIN_PASSWORD", valueFrom = try(module.ssm_pocketbase_admin_password[0].ssm_parameter_arn, "") },
        { name = "APP_USER_PASSWORD", valueFrom = try(module.ssm_app_user_password[0].ssm_parameter_arn, "") },
      ]
      mountPoints = [
        { sourceVolume = "pb_data", containerPath = "/pb/pb_data", readOnly = false }
      ]
      healthCheck = {
        command     = ["CMD-SHELL", "curl -sf http://127.0.0.1:${local.pocketbase_port}/api/health || exit 1"]
        interval    = 10
        timeout     = 3
        retries     = 5
        startPeriod = 20
      }
    }
  }
}
