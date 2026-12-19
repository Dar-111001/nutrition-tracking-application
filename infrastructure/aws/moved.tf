# Keeps an existing deployment in place when upgrading from the stack that
# defined these resources directly in this folder: Terraform moves them in
# its state instead of destroying and recreating them. Safe to delete once
# every environment has been applied with the module. The ECR moves assume
# the default project_name ("nutrition").

moved {
  from = module.vpc[0]
  to   = module.app.module.vpc
}

moved {
  from = module.alb[0]
  to   = module.app.module.alb
}

moved {
  from = module.ecs_cluster[0]
  to   = module.app.module.ecs_cluster
}

moved {
  from = module.ecs_service[0]
  to   = module.app.module.ecs_service
}

moved {
  from = module.ecr["app"]
  to   = module.app.module.ecr["nutrition-app"]
}

moved {
  from = module.ecr["api"]
  to   = module.app.module.ecr["nutrition-api"]
}

moved {
  from = module.ecr["pocketbase"]
  to   = module.app.module.ecr["nutrition-pocketbase"]
}
