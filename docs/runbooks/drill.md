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

2. **Breach it.** Send 12 calls:

   ```sh
   for i in $(seq 12); do scripts/signed-call.sh GET /v1/drill; done
   ```

3. **Wait for ALARM.** This takes about 5-10 minutes. Then check:

   ```sh
   aws cloudwatch describe-alarms --alarm-names pixellift-backup-calls --query 'MetricAlarms[0].StateValue'
   aws lambda get-function-concurrency --function-name pixellift-backup
   scripts/signed-call.sh GET /v1/drill      # record the status code (expect a throttle: 429)
   ```

   **Pass:** `ALARM`, concurrency `0`, and the call is refused.
4. **A deploy does not re-enable it.** Run `scripts/deploy-code.sh -var kill_switch_threshold=10` again. **Pass:** the script prints the WARNING, and concurrency is still `0`.
5. **Recover.** Re-enable the function, then wait until the alarm is `OK` ([kill-switch.md](./kill-switch.md) steps 4-5).
6. **Re-arm.** Send 12 calls again, as in step 2, and wait. **Pass:** `ALARM` again and concurrency `0`. The kill switch ran a second time.
7. **Put it back:**

   ```sh
   aws lambda delete-function-concurrency --function-name pixellift-backup
   scripts/deploy-code.sh                    # threshold back to 100
   ```

   Wait until the alarm is `OK`.

## Record

Add the date, each test's result, the throttle status code and any surprises to `CHANGELOG.md`. Then check that Cost Explorer still shows $0.00 for every service.
