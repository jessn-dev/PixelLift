# Kill-switch drill

Proves the guardrail works end to end. Run it in slice 0, after any guardrail change, and again with the app in M6.3. The drill uses about 30 calls, all inside the Always Free allowance. It uses `GET` calls, which return 404 and write nothing.

Before you start: complete [deploy.md](./deploy.md) and sign in (`export AWS_PROFILE=pixellift`; run `aws login --profile pixellift` if the session has expired). Run commands from `backend/`.

## Test 1: an idle period does not trigger it

1. Send no calls for at least 15 minutes.
2. Check:

   ```sh
   aws cloudwatch describe-alarms --alarm-names pixellift-backup-calls \
     --query 'MetricAlarms[0].[StateValue,StateReason]'
   ```

3. **Pass:** `OK`. Missing data is not breaching. `INSUFFICIENT_DATA` straight after the first deploy is also a pass; note it.

## Test 2: the alarm path without traffic

```sh
aws cloudwatch set-alarm-state --alarm-name pixellift-backup-calls \
  --state-value ALARM --state-reason "drill: alarm path"
sleep 30
aws lambda get-function-concurrency --function-name pixellift-backup
aws logs tail /aws/lambda/pixellift-kill-switch --since 5m
```

**Pass:** `ReservedConcurrentExecutions: 0`, and a kill-switch log line. Then re-enable it (steps 4-5 of [kill-switch.md](./kill-switch.md)). The alarm goes back to OK at its next evaluation.

This test does not replace test 3.

## Test 3: the full cycle with real calls

1. **Lower the threshold to 10:**

   ```sh
   scripts/deploy-code.sh -var kill_switch_threshold=10
   ```

2. **Breach it.** Send 12 calls. In `cognito` mode each call gets `HTTP 403` from the Lambda, which still counts as an invocation, so the alarm sees them:

   ```sh
   for i in $(seq 12); do scripts/signed-call.sh GET /v1/drill; done
   ```

3. **Wait for ALARM.** This takes about 5-10 minutes. Then check:

   ```sh
   aws cloudwatch describe-alarms --alarm-names pixellift-backup-calls --query 'MetricAlarms[0].StateValue'
   aws lambda get-function-concurrency --function-name pixellift-backup
   scripts/signed-call.sh GET /v1/drill      # record the status code (expect a throttle: 429)
   ```

   **Pass:** `ALARM`, concurrency `0`, and the call is refused with **HTTP 429** (`ReservedFunctionConcurrentInvocationLimitExceeded`).
4. **A deploy does not re-enable it.** Run `scripts/deploy-code.sh -var kill_switch_threshold=10` again. **Pass:** the script prints the WARNING, and concurrency is still `0`.
5. **Recover.** Re-enable the function, then wait until the alarm is `OK` ([kill-switch.md](./kill-switch.md) steps 4-5). This takes about 15 minutes after a real breach. **Don't start step 6 before `OK`:** without a fresh change into ALARM, the kill switch doesn't run, and the re-arm test proves nothing.
6. **Re-arm.** Send 12 calls again, as in step 2, and wait. **Pass:** `ALARM` again and concurrency `0`. The kill switch ran a second time.
7. **Put it back:**

   ```sh
   aws lambda delete-function-concurrency --function-name pixellift-backup
   scripts/deploy-code.sh                    # threshold back to 100
   ```

   Wait until the alarm is `OK`.

## Rollback drill

Epic 1b open question 5 (JBN-decision 2026-12-01): roll back by redeploying the previous known-good commit from the laptop. There's no Lambda alias. **This rolls back code only.** Never roll back the DynamoDB table, delete data, or reverse an incompatible data-model change as part of it.

Run it from the repository root, with a clean working tree (`git status`). The Terraform state and `terraform.tfvars` are git-ignored, so switching commits leaves them in place.

1. **Record what is deployed now:**

   ```sh
   now="$(git rev-parse HEAD)"; echo "$now"
   aws lambda get-function --function-name pixellift-backup \
     --query 'Configuration.[CodeSha256,LastModified]' --output text
   ```

2. **Deploy a known-good earlier commit** (for example the one before the last backend change):

   ```sh
   git switch --detach <good-commit>
   backend/scripts/deploy-code.sh
   ```

3. **Check it.** The `CodeSha256` from step 1 has changed. Then sign in on the iPhone and tap More › Back up now: the card shows "Backed up" or "Already backed up". A CLI call without a family member's ID token gets 403 `not_invited`, which also shows the function answers.
4. **Go forward again:**

   ```sh
   git switch -
   backend/scripts/deploy-code.sh
   ```

5. **Check again:** `CodeSha256` matches step 1, and Back up now works on the iPhone.

**Pass:** both deploys answer, the iPhone backs up after each one, and no alarm fires. Record the date and both commits under "Results".

## Results

**2026-11-24, first drill (`us-east-2`): all tests passed.**

| Test | Result |
| :--- | :--- |
| 1. Idle | All alarms `OK` with no traffic. During 14 minutes with only throttled calls, alarm 1 went to `OK` with "1 missing datapoint was treated as [NonBreaching]". |
| 2. Forced alarm path | The kill switch set concurrency to 0 about 1 second after `set-alarm-state`. A call got 429. Back to `OK` about 90 seconds after re-enabling. |
| 3. Real breach (threshold 10) | 13 calls led to `ALARM` about 90 seconds later. Concurrency 0, and calls got 429. |
| 4. Deploy while killed | `terraform plan`: "No changes" (the `ignore_changes` fix). After the apply, concurrency was still 0. |
| 5-6. Recover and re-arm | `OK` about 14 minutes after re-enabling. The second breach led to `ALARM` again. The kill switch ran 3 times in total. |
| 7. Restore | Threshold 100, all alarms `OK`, Lambda answering, no Terraform drift. |

## Record

Add the date, each test's result, the throttle status code and any surprises to `CHANGELOG.md`. Then check that Cost Explorer still shows $0.00 for every service.
