# Kill switch: what happens and how to re-enable

Alarm `pixellift-backup-calls` watches the backup Lambda's `Invocations`, summed over 5 minutes. At 100 or more (D16), it enters ALARM and invokes `pixellift-kill-switch` directly. The kill switch sets the backup Lambda's reserved concurrency to 0. Every new call is then refused with a throttle. Data in the table is untouched, and the app keeps every entry locally.

## When it fires

1. **Confirm it is stopped:**

   ```sh
   aws lambda get-function-concurrency --function-name pixellift-backup
   # "ReservedConcurrentExecutions": 0
   ```

2. **Find the cause before re-enabling.** Look at the calls that caused it:

   ```sh
   aws logs tail /aws/lambda/pixellift-backup --since 1h --format short
   aws logs tail /aws/lambda/pixellift-kill-switch --since 1h
   ```

   Look at `identity`, `batch_id` and `outcome` in the backup Lambda's lines. One identity calling in a loop points to a client bug. Many identities or 4xx responses point to probing or a signing problem.

3. **Fix the cause:** deploy a fixed Lambda ([deploy.md](./deploy.md)), or stop the client. A deploy leaves the function stopped.

4. **Re-enable it by hand:**

   ```sh
   aws lambda delete-function-concurrency --function-name pixellift-backup
   ```

5. **Check that the alarm is back in OK:**

   ```sh
   aws cloudwatch describe-alarms --alarm-names pixellift-backup-calls \
     --query 'MetricAlarms[0].StateValue'
   ```

   Removing the concurrency setting does not reset the alarm. The metric evaluation does. Throttled calls do not count as `Invocations`, so the alarm returns to OK while the function is stopped, but **not at once**: CloudWatch keeps using the last real datapoint until it ages out of its look-back range. In the 2026-11-24 drill this took **about 14 minutes** after a real breach, and about 90 seconds after a forced `set-alarm-state`.

6. **It is re-armed.** Alarm actions run on state changes. The next change into ALARM invokes the kill switch again.

## If the kill switch failed

Alarm `pixellift-kill-switch-errors` fires. Stop the function by hand:

```sh
aws lambda put-function-concurrency --function-name pixellift-backup --reserved-concurrent-executions 0
```

Then check the kill switch's logs and its role's `lambda:PutFunctionConcurrency` permission.
