# fake-service AMIs (Packer)

Bakes the fake-service binary from GitHub releases into an Ubuntu 24.04 AMI,
running on port 9090 via systemd under whatever `service_name` you pass.
Nothing is fetched at boot, so this replaces the equivalent user-data script.

One template, N services:

```bash
./build.sh                                     # customer-service (the default)
./build.sh -var 'service_name=account-service'
./build.sh -var 'service_name=statement-service'
```

Each run produces its own AMI and its own `manifest-<service>.json`.

## Build

Packer cannot read this machine's `~/.aws/config` (it uses the newer
`login_session` key, which Packer's embedded AWS SDK does not understand), so
credentials have to be exported into the environment first:

```bash
./build.sh          # does the eval for you
```

Or by hand, both lines in the same shell:

```bash
eval "$(aws configure export-credentials --format env)"
packer build -var-file=variables.pkrvars.hcl .
```

If the build fails with `No valid credential sources found`, that `eval` was
skipped or the session expired. Re-run `aws login`, then the `eval` again.

## Region

Must be `ap-southeast-2`. An org service control policy explicitly denies EC2
in every other region tried (us-east-1, us-west-2, us-east-2, eu-west-1,
ap-south-1, ap-southeast-1).

## Architecture

`arch`, `release_arch` and `aws_instance_type` must agree. For arm64:

```hcl
arch              = "arm64"
release_arch      = "arm64"
aws_instance_type = "t4g.micro"
```

## After the build

The AMI id lands in `manifest-<service>.json`. Launch it with a security group
opening 9090 to your own IP only, then:

```bash
curl http://<public-ip>:9090 | jq .
```

## Wiring a topology

`UPSTREAM_URIS` holds addresses the image cannot know, so it is injected at
boot, never baked. On the customer-service instance:

```bash
#!/bin/bash
cat > /etc/customer-service.env <<ENV
UPSTREAM_URIS=http://<account-service-private-ip>:9090
ENV
systemctl restart customer-service
```

On account-service, point it at statement-service the same way. Then one call
to customer-service returns the whole chain nested in `upstream_calls`:

    customer-service -> account-service -> statement-service

## Three AMIs, or one?

Three separate AMIs (above) is the "bake the identity" pattern: immutable, one
image per service, the name is part of the artifact.

The cheaper alternative is to build **one** AMI and let user-data choose the
role, since `EnvironmentFile` already overrides the baked defaults:

```bash
cat > /etc/customer-service.env <<ENV
NAME=account-service
UPSTREAM_URIS=http://<statement-ip>:9090
ENV
```

That is one build instead of three and one image to patch instead of three,
at the cost of the unit still being named `customer-service`. For production
with real per-service dependencies, build per service. For a demo topology,
one image is less waiting and less cleanup.

## Cleanup

The AMI and its EBS snapshot bill monthly until removed:

```bash
aws ec2 deregister-image --region ap-southeast-2 --image-id <ami-id>
aws ec2 delete-snapshot  --region ap-southeast-2 --snapshot-id <snap-id>
```

Find everything this project built, with its snapshot id:

```bash
aws ec2 describe-images --region ap-southeast-2 --owners self \
  --filters 'Name=tag:BuiltBy,Values=packer' \
  --query 'Images[].[ImageId,Name,BlockDeviceMappings[0].Ebs.SnapshotId]' --output table
```
