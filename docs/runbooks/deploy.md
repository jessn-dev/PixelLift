# Deploy (by hand, from the laptop)

Slice 0 deploys only from the laptop with local Terraform state (D13, D17). CI checks the code and never deploys.

**Before the first deploy:** finish [account-setup.md](./account-setup.md), and check that Cost Explorer shows $0.00 for every service.

## Sign in

```sh
export AWS_PROFILE=pixellift
aws login --profile pixellift   # only when the session has expired
```

## Data stack (first time, and rarely after)

The data stack holds the backup table. It has `prevent_destroy` and deletion protection.

```sh
cd backend/infra/data
cp terraform.tfvars.example terraform.tfvars   # first time: set region
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

## Code stack (every backend change)

```sh
cd backend/infra/code
cp terraform.tfvars.example terraform.tfvars   # first time: set region, optional alarm_email
terraform init                                 # first time
cd ../..
scripts/deploy-code.sh
```

`deploy-code.sh` runs the tests, builds both Lambdas for arm64, and runs `terraform apply`. Terraform shows the plan and waits for `yes`. Afterwards, the script warns if the kill switch has stopped the backup Lambda. A deploy never re-enables it (D5).

If you set `alarm_email`, confirm the subscription from the email AWS sends.

## Identity mode

`identity_mode` in `infra/code/terraform.tfvars` decides who may call the backup Lambda. Keep it in that file, not only on the command line: a later plain `scripts/deploy-code.sh` would otherwise fall back to the default `test`.

| Mode | Callers | State |
| :--- | :--- | :--- |
| `test` | Any IAM caller, partitioned as `test#` plus a hash of its ARN (`ALLOW_IAM_CALLER=1`). Synthetic data only. | Slice 0, until 2026-11-27 |
| `cognito` | Only the `pixellift-invited` role, with a valid user-pool ID token in `X-Pixellift-Id-Token`. The partition key is the token's `sub`. | **Live since 2026-11-27** |

## Check it

In `cognito` mode, `scripts/signed-call.sh` has no ID token, so every call gets `HTTP 403` `{"error":"not_invited",...}`. That 403 is the check for this mode. The commands below are the smoke test for `test` mode.

```sh
scripts/signed-call.sh                # POST the synthetic diary; expect HTTP 200, "high_water_seq": 10
scripts/signed-call.sh                # again: HTTP 412, "high_water_seq": 10 (already stored, nothing duplicated)
scripts/signed-call.sh GET /v1/head   # HTTP 200, the diary id and high_water_seq 10
scripts/signed-call.sh GET /v1/events # HTTP 200, one restore page with all 10 events
scripts/signed-call.sh POST /v1/device/claim '{"take_over":false}'
                                      # HTTP 200 {"active":true,...}; prints the device id it sent
                                      # after it, calls without that id get 409 device_not_active:
                                      # export PIXELLIFT_DEVICE=<the printed id> to go on
aws dynamodb scan --table-name pixellift-backup --select COUNT   # Count: 11 per caller (10 events + head)
curl -s -o /dev/null -w '%{http_code}\n' -X POST "$(terraform -chdir=infra/code output -raw backup_url)v1/events"
                                      # unsigned: expect 403
```

Logs: `aws logs tail /aws/lambda/pixellift-backup --since 10m`. Each call writes one JSON line with `outcome`.

## State files

* `terraform.tfstate` in each stack folder is git-ignored. Keep it with the laptop's backups.
* If the data stack's state is lost, run `terraform import aws_dynamodb_table.backup pixellift-backup`.
* If the code stack's state is lost, import the resources or delete them by hand and apply again.

## Guardrail changes

Renaming the backup function or moving its resource address creates a new function with no throttle. After such a change, run [drill.md](./drill.md) again.
