packer {
  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon"
      version = "~> 1.3"
    }
  }
}

locals {
  # {{timestamp}} is legacy JSON-template syntax and does not interpolate in
  # HCL2; AMI names also reject { and }, so build it with HCL functions.
  timestamp = regex_replace(timestamp(), "[- TZ:]", "")
}

source "amazon-ebs" "service" {
  profile       = var.profile
  region        = var.aws_region
  instance_type = var.aws_instance_type

  ami_name     = "${var.owner}-${var.service_name}-${var.fs_version}-${local.timestamp}"
  ssh_username = "ubuntu"

  # Never hardcode an AMI id: they are region-specific and go stale.
  source_ami_filter {
    filters = {
      name                = "ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-${var.arch}-server-*"
      root-device-type    = "ebs"
      virtualization-type = "hvm"
    }
    owners      = ["099720109477"] # Canonical
    most_recent = true
  }

  # Leaving ami_groups unset keeps the AMI private to this account.
  # ami_groups = ["all"] would make it launchable by every AWS account.

  tags = {
    Name      = var.service_name
    Service   = var.service_name
    BuiltBy   = "packer"
    FsVersion = var.fs_version
  }
}

build {
  name    = "fake-service"
  sources = ["source.amazon-ebs.service"]

  provisioner "shell" {
    inline = [
      "set -eux",
      "export DEBIAN_FRONTEND=noninteractive",
      # cloud-init still holds the apt/dpkg locks at first boot; waiting is
      # deterministic where a fixed sleep is not.
      "cloud-init status --wait",
      "sudo apt-get update -qq",
      "sudo apt-get install -y -qq unzip",
      "curl -fsSL -o /tmp/fs.zip https://github.com/nicholasjackson/fake-service/releases/download/${var.fs_version}/fake_service_linux_${var.release_arch}.zip",
      "sudo mkdir -p /opt/fake-service",
      "sudo unzip -o /tmp/fs.zip -d /opt/fake-service",
      "sudo chmod +x /opt/fake-service/fake-service",
      "rm -f /tmp/fs.zip",
    ]
  }

  provisioner "file" {
    content     = templatefile("service.pkrtpl.hcl", { service_name = var.service_name })
    destination = "/tmp/unit"
  }

  provisioner "shell" {
    inline = [
      "set -eux",
      "sudo mv /tmp/unit /etc/systemd/system/${var.service_name}.service",
      "sudo systemctl daemon-reload",
      # enable, not start: nothing should be running when the volume is snapshotted
      "sudo systemctl enable ${var.service_name}",
      # Smoke test: proves the binary matches the AMI arch, the unit's hardening
      # options don't block it, and the service answers. Fails the build here
      # rather than on every instance launched from a broken AMI.
      "sudo systemctl start ${var.service_name}",
      # The service needs a moment to bind; curl's --retry-connrefused did not
      # retry at all here, so poll explicitly instead of trusting it.
      "for i in $(seq 1 30); do curl -fsS -m 2 -o /tmp/smoke http://127.0.0.1:9090 && break || sleep 1; done",
      "grep -q ${var.service_name} /tmp/smoke || { sudo systemctl status ${var.service_name} --no-pager || true; sudo journalctl -u ${var.service_name} --no-pager; exit 1; }",
      "head -c 200 /tmp/smoke",
      "sudo systemctl stop ${var.service_name}",
      "rm -f /tmp/smoke",
    ]
  }

  post-processor "manifest" {
    output     = "manifest-${var.service_name}.json"
    strip_path = true
  }
}
