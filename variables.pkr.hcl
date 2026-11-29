variable "profile" {
  type        = string
  description = "AWS named profile. Leave empty to use AWS_* env credentials, which is required here: Packer cannot read this config's login_session key."
  default     = ""
}

variable "owner" {
  type        = string
  description = "Prefix for the AMI name, so you can find your own images."
  default     = "demo"
}

variable "aws_region" {
  type    = string
  default = "ap-southeast-2"
}

variable "aws_instance_type" {
  type        = string
  description = "Throwaway build instance. Must match var.arch."
  default     = "t3.micro"
}

variable "arch" {
  type        = string
  description = "Ubuntu AMI architecture: amd64 or arm64."
  default     = "amd64"

  validation {
    condition     = contains(["amd64", "arm64"], var.arch)
    error_message = "The arch variable must be amd64 or arm64."
  }
}

variable "release_arch" {
  type        = string
  description = "fake-service release asset arch. Keep in step with var.arch."
  default     = "amd64"

  validation {
    condition     = contains(["amd64", "arm64"], var.release_arch)
    error_message = "The release_arch variable must be amd64 or arm64."
  }
}

variable "fs_version" {
  type        = string
  description = "fake-service release tag to bake in."
  default     = "v0.26.2"
}

variable "service_name" {
  type        = string
  description = "Identity baked into the image: the systemd unit name and the NAME fake-service reports."
  default     = "customer-service"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]*$", var.service_name))
    error_message = "The service_name variable must be lowercase letters, digits and hyphens."
  }
}
