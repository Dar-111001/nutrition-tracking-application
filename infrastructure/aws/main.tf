# The nutrition app on AWS, built on the shared serverless application module
# (github.com/Dar-111001/basic-application-module):
#
#   browser -> CloudFront -> S3 (React build)
#                    '-----> /api/*, /_/* -> ALB -> one Fargate task
#                                 app (nginx :80) -> api (Node :4000) -> pocketbase (:8090)
#                                                                          '-> EFS /pb/pb_data
#
# All three containers run in ONE task, so they share localhost exactly like
# infrastructure/ecs/task-definition.json. The task count is fixed at 1
# because SQLite allows a single writer.
#
# Files in this folder:
#   app.tf       the module call: VPC, ECR, ALB, ECS service, S3 + CloudFront
#   secrets.tf   PocketBase passwords in SSM Parameter Store
#   storage.tf   EFS file system for the database
#   moved.tf     state moves for stacks deployed before the module

locals {
  name = "${var.project_name}-${var.environment}"

  tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "terraform"
    },
    var.tags,
  )

  # The app container listens on 80; a different health check port gets its own listener
  app_port                  = 80
  separate_healthcheck_port = var.healthcheck_port != local.app_port

  # Ports the containers use to talk to each other inside the task
  api_port        = 4000
  pocketbase_port = 8090
}
