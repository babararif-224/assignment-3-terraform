terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0"
    }
  }
}

variable "region" {
  description = "AWS region for all resources"
  type        = string
  default     = "ap-southeast-2"
}

variable "project" {
  description = "Name prefix for resources"
  type        = string
  default     = "terraform-assignment"
}

provider "aws" {
  region = var.region
}

# Default VPC and latest Amazon Linux 2023 AMI
data "aws_vpc" "default" {
  default = true
}

data "aws_ssm_parameter" "al2023" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

# Security group for the EC2 instance
resource "aws_security_group" "ec2" {
  name_prefix = "${var.project}-ec2-"
  vpc_id      = data.aws_vpc.default.id
  description = "EC2 instance security group"

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project}-ec2-sg"
  }
}

# Security group for RDS: MySQL is reachable only from the EC2 security group
resource "aws_security_group" "rds" {
  name_prefix = "${var.project}-rds-"
  vpc_id      = data.aws_vpc.default.id
  description = "RDS MySQL security group"

  ingress {
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }

  tags = {
    Name = "${var.project}-rds-sg"
  }
}

# EC2 instance
resource "aws_instance" "web" {
  ami                    = data.aws_ssm_parameter.al2023.value
  instance_type          = "t3.micro"
  vpc_security_group_ids = [aws_security_group.ec2.id]

  tags = {
    Name = "${var.project}-ec2"
  }
}

# MySQL RDS instance
resource "aws_db_instance" "mysql" {
  identifier        = "${var.project}-mysql"
  engine            = "mysql"
  engine_version    = "8.4"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  db_name           = "assignmentdb"
  username          = "admin"

  # AWS generates the password and stores it in Secrets Manager
  manage_master_user_password = true

  vpc_security_group_ids = [aws_security_group.rds.id]
  publicly_accessible    = false
  skip_final_snapshot    = true

  tags = {
    Name = "${var.project}-mysql"
  }
}

# S3 bucket (names must be globally unique)
resource "random_id" "suffix" {
  byte_length = 4
}

resource "aws_s3_bucket" "files" {
  bucket = "${var.project}-${random_id.suffix.hex}"

  tags = {
    Name = "${var.project}-bucket"
  }
}

resource "aws_s3_bucket_public_access_block" "files" {
  bucket = aws_s3_bucket.files.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

output "ec2_instance_id" {
  value = aws_instance.web.id
}

output "ec2_public_ip" {
  value = aws_instance.web.public_ip
}

output "rds_endpoint" {
  value = aws_db_instance.mysql.endpoint
}

output "s3_bucket_name" {
  value = aws_s3_bucket.files.bucket
}