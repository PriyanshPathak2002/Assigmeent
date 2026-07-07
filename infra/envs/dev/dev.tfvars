aws_region = "ap-south-1"

vpc_cidr             = "10.0.0.0/16"
public_subnet_cidrs  = ["10.0.0.0/24", "10.0.1.0/24"]
private_subnet_cidrs = ["10.0.10.0/24", "10.0.11.0/24"]

container_image = "nginx:latest"
container_port  = 80
desired_count   = 1
task_cpu        = 256
task_memory     = 512

# small + cheap, backups short-lived, no deletion protection so it's easy
# to tear the stack down while iterating
db_instance_class          = "db.t3.micro"
db_allocated_storage       = 20
db_backup_retention_period = 3
db_deletion_protection     = false
