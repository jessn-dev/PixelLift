# Family testers

One tester list is the source of truth (Epic 1b open question 6, JBN-decision 2026-12-01). It drives three places:

1. The TestFlight group (App Store Connect › TestFlight).
2. The Cognito `invited` group (the backup allowlist).
3. The alarm email subscriptions (the `pixellift-alarms` SNS topic).

Never change only one of them.

## The list

`backend/testers.tsv`, tab-separated, git-ignored because it holds personal email addresses. Copy the template `backend/testers.example.tsv` to start. One row per tester:

| Column | Meaning |
| :--- | :--- |
| `id` | A short name (`owner`, `family_1`). |
| `cognito_username` | The `Username` in the user pool: the Apple user identifier, like `000715.…`. It appears after the person's first Sign in with Apple. Leave it empty until then. |
| `testflight_email` | The address invited in TestFlight. |
| `testflight_group` | `Family`. |
| `alarm_email` | Empty, unless this person gets the alarm emails. |

The backup partition key is the Cognito `sub`, never an email. Hide My Email relay addresses can change.

## Sign in

```sh
aws login --profile pixellift
export AWS_PROFILE=pixellift AWS_REGION=us-east-2
```

Use the environment variables. zsh doesn't split a `"$P"` variable into separate flags.

## Add a tester

1. Add their row to `backend/testers.tsv`, with `cognito_username` empty.
2. Invite their email to the Family group in TestFlight.
3. Once they have signed in with Apple, find their username. The newest user is last:

   ```sh
   pool="$(terraform -chdir=backend/infra/data output -raw user_pool_id)"
   aws cognito-idp list-users --user-pool-id "$pool" \
     --query 'Users[].[Username,UserCreateDate]' --output text
   ```

4. Write it into the list, then add them to `invited`:

   ```sh
   aws cognito-idp admin-add-user-to-group --user-pool-id "$pool" \
     --username "<cognito_username>" --group-name invited
   ```

5. If they get alarm emails: the code stack has a single `alarm_email` variable (`backend/infra/code/variables.tf`). A second address needs a code change first.
6. Run the check below.

## Remove a tester

1. Remove them from the TestFlight group.
2. `aws cognito-idp admin-remove-user-from-group --user-pool-id "$pool" --username "<cognito_username>" --group-name invited`. Their backup stays in the table, and the Lambda refuses new uploads (403 `not_invited`).
3. If they got alarm emails, change `alarm_email` and redeploy the code stack.
4. Delete their row, then run the check.

## Check before each family build

```sh
backend/scripts/check-testers.sh
```

It compares the list with the `invited` group and the alarm subscriptions, and exits 1 when they differ. It prints the TestFlight emails to compare by hand: TestFlight has no free API call that fits here. It changes nothing.
