resource "aws_key_pair" "main" {
  key_name   = "gm-voting-key"
  public_key = file(pathexpand("~/.ssh/gm-voting-key.pub"))

  tags = {
    Name = "gm-voting-key"
  }
}