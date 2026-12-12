output "alb_dns_name" {
  value = aws_lb.main.dns_name
}

output "bastion_public_ip" {
  value = aws_instance.bastion.public_ip
}

output "vote_private_ip" {
  value = aws_instance.vote.private_ip
}

output "result_private_ip" {
  value = aws_instance.result.private_ip
}

output "backend_private_ip" {
  value = aws_instance.backend.private_ip
}

output "db_private_ip" {
  value = aws_instance.db.private_ip
}