terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  backend "s3" {
    # NOTE: fill in a real bucket/table before running this for real.
    # Left as placeholders so `terraform init` can still be run with
    # -backend=false for validation purposes.
    bucket         = "hotelapp-tfstate-dev"
    key            = "dev/terraform.tfstate"
    region         = "ap-south-1"
    dynamodb_table = "hotelapp-tf-locks-dev"
    encrypt        = true
  }
}

provider "aws" {
  region = var.aws_region
}

locals {
  name_prefix = "hotelapp-dev"
  tags = {
    Environment = "dev"
    Project     = "hotelapp"
    ManagedBy   = "terraform"
  }
}

module "network" {
  source = "../../modules/network"

  name_prefix           = local.name_prefix
  vpc_cidr              = var.vpc_cidr
  public_subnet_cidrs   = var.public_subnet_cidrs
  private_subnet_cidrs  = var.private_subnet_cidrs
  enable_nat_gateway    = true
  tags                  = local.tags
}

module "ecs" {
  source = "../../modules/ecs"

  name_prefix         = local.name_prefix
  aws_region          = var.aws_region
  vpc_id              = module.network.vpc_id
  public_subnet_ids   = module.network.public_subnet_ids
  private_subnet_ids  = module.network.private_subnet_ids
  container_image     = var.container_image
  container_port      = var.container_port
  desired_count       = var.desired_count
  task_cpu            = var.task_cpu
  task_memory         = var.task_memory
  log_retention_days  = 7
  tags                = local.tags
}

module "rds" {
  source = "../../modules/rds"

  name_prefix            = local.name_prefix
  vpc_id                 = module.network.vpc_id
  private_subnet_ids     = module.network.private_subnet_ids
  ecs_security_group_id  = module.ecs.ecs_security_group_id

  instance_class          = var.db_instance_class
  allocated_storage       = var.db_allocated_storage
  multi_az                = false
  backup_retention_period = var.db_backup_retention_period
  deletion_protection     = var.db_deletion_protection

  tags = local.tags
}
