locals {
  app_instances = {
    vote    = aws_instance.vote.id
    result  = aws_instance.result.id
    backend = aws_instance.backend.id
    db      = aws_instance.db.id
  }

  target_groups = {
    vote   = aws_lb_target_group.vote.arn_suffix
    result = aws_lb_target_group.result.arn_suffix
  }
}

resource "aws_cloudwatch_log_group" "containers" {
  name              = "/gm-voting-app/containers"
  retention_in_days = 3

  tags = {
    Name = "gm-voting-app-logs"
  }
}

resource "aws_sns_topic" "alerts" {
  name = "gm-voting-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  for_each = local.app_instances

  alarm_name          = "gm-${each.key}-cpu-high"
  alarm_description   = "CPU above 70% on gm-${each.key}"
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = 70
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]

  dimensions = {
    InstanceId = each.value
  }
}

resource "aws_cloudwatch_metric_alarm" "memory_high" {
  for_each = local.app_instances

  alarm_name          = "gm-${each.key}-memory-high"
  alarm_description   = "Memory above 80% on gm-${each.key}"
  namespace           = "CWAgent"
  metric_name         = "mem_used_percent"
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 1
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]

  dimensions = {
    InstanceId = each.value
  }
}

resource "aws_cloudwatch_metric_alarm" "unhealthy_targets" {
  for_each = local.target_groups

  alarm_name          = "gm-${each.key}-unhealthy"
  alarm_description   = "The ${each.key} container is failing its ALB health check"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]

  dimensions = {
    TargetGroup  = each.value
    LoadBalancer = aws_lb.main.arn_suffix
  }
}