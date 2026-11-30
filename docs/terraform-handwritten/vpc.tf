# # =============================================================================
# # NETWORK - written by hand (no module) so every piece is visible.
# #
# #                         Internet
# #                            ▲
# #                    Internet Gateway
# #                            ▲
# #   PUBLIC  subnets (2) ─────┤  route 0.0.0.0/0 -> Internet Gateway
# #      [NAT gateway]         │
# #            ▲               │
# #   PRIVATE subnets (2) ─────┘  route 0.0.0.0/0 -> NAT gateway
# #      [EKS nodes]              (go OUT to the internet, nobody can come IN)
# # =============================================================================

# # DATA = READ from AWS: which availability zones exist in ap-south-1?
# data "aws_availability_zones" "available" {
#   state = "available"
# }

# # ---------------------------------------------------------------------------
# # 1. The VPC - your private network
# # ---------------------------------------------------------------------------
# resource "aws_vpc" "this" {
#   cidr_block           = var.vpc_cidr # 10.0.0.0/16
#   enable_dns_support   = true
#   enable_dns_hostnames = true # EKS nodes need DNS names

#   tags = { Name = var.project }
# }

# # ---------------------------------------------------------------------------
# # 2. Internet Gateway - the door between the VPC and the internet
# # ---------------------------------------------------------------------------
# resource "aws_internet_gateway" "this" {
#   vpc_id = aws_vpc.this.id
#   tags   = { Name = var.project }
# }

# # ---------------------------------------------------------------------------
# # 3. Subnets - 2 public + 2 private, one of each per AZ.
# #    count = 2 -> Terraform creates 2 copies; count.index is 0, then 1.
# # ---------------------------------------------------------------------------
# resource "aws_subnet" "public" {
#   count = 2

#   vpc_id                  = aws_vpc.this.id
#   cidr_block              = var.public_subnet_cidrs[count.index]                     # 10.0.0.0/24, 10.0.1.0/24
#   availability_zone       = data.aws_availability_zones.available.names[count.index] # ap-south-1a, 1b
#   map_public_ip_on_launch = true

#   tags = {
#     Name                     = "${var.project}-public-${count.index}"
#     "kubernetes.io/role/elb" = "1" # internet-facing load balancers go here
#   }
# }

# resource "aws_subnet" "private" {
#   count = 2

#   vpc_id            = aws_vpc.this.id
#   cidr_block        = var.private_subnet_cidrs[count.index] # 10.0.10.0/24, 10.0.11.0/24
#   availability_zone = data.aws_availability_zones.available.names[count.index]

#   tags = {
#     Name                              = "${var.project}-private-${count.index}"
#     "kubernetes.io/role/internal-elb" = "1" # internal load balancers go here
#   }
# }

# # ---------------------------------------------------------------------------
# # 4. NAT gateway - lets the PRIVATE subnets reach the internet (outbound only).
# #    It needs a fixed public IP (Elastic IP) and must sit in a PUBLIC subnet.
# #    ONE NAT for both AZs = cheaper (prod: one per AZ, so one AZ failing
# #    does not cut the other off).
# # ---------------------------------------------------------------------------
# resource "aws_eip" "nat" {
#   domain = "vpc"
#   tags   = { Name = "${var.project}-nat" }
# }

# resource "aws_nat_gateway" "this" {
#   allocation_id = aws_eip.nat.id
#   subnet_id     = aws_subnet.public[0].id # lives in the first PUBLIC subnet
#   tags          = { Name = var.project }

#   depends_on = [aws_internet_gateway.this] # the NAT needs the internet door first
# }

# # ---------------------------------------------------------------------------
# # 5. Route tables - decide WHERE traffic from each subnet goes
# # ---------------------------------------------------------------------------

# # Public: internet traffic -> Internet Gateway
# resource "aws_route_table" "public" {
#   vpc_id = aws_vpc.this.id

#   route {
#     cidr_block = "0.0.0.0/0"
#     gateway_id = aws_internet_gateway.this.id
#   }

#   tags = { Name = "${var.project}-public" }
# }

# # Private: internet traffic -> NAT gateway
# resource "aws_route_table" "private" {
#   vpc_id = aws_vpc.this.id

#   route {
#     cidr_block     = "0.0.0.0/0"
#     nat_gateway_id = aws_nat_gateway.this.id
#   }

#   tags = { Name = "${var.project}-private" }
# }

# # Connect each subnet to its route table (2 public + 2 private)
# resource "aws_route_table_association" "public" {
#   count          = 2
#   subnet_id      = aws_subnet.public[count.index].id
#   route_table_id = aws_route_table.public.id
# }

# resource "aws_route_table_association" "private" {
#   count          = 2
#   subnet_id      = aws_subnet.private[count.index].id
#   route_table_id = aws_route_table.private.id
# }
