variable "my_ip_cidr" {
  description = "My public IP for SSH access, in CIDR format (x.x.x.x/32)"
  type        = string
}

variable "alert_email" {
  description = "Email address that receives CloudWatch alarm notifications"
  type        = string
}