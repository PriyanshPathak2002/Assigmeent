aws_region = "ap-south-1"

vpc_cidr             = "10.1.0.0/16"
public_subnet_cidrs  = ["10.1.0.0/24", "10.1.1.0/24"]
private_subnet_cidrs = ["10.1.10.0/24", "10.1.11.0/24"]

container_image = "nginx:latest"
container_port  = 80
desired_count   = 2
task_cpu        = 512
task_memory     = 1024

# bigger instance, long backup retention, deletion protection ON so nobody
# accidentally nukes prod with a stray terraform destroy
db_instance_class          = "db.r6g.large"
db_allocated_storage       = 100
db_backup_retention_period = 30
db_deletion_protection     = true
