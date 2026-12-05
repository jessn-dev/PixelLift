# Account deletion: Apple key, deploy and test

In-app account deletion (Settings › Account › Delete account) is required before any build goes to Apple review: Beta App Review for an external tester, or App Review (Guideline 5.1.1(v)). Design: [epic1b_aws_backup.md, "Account deletion"](../designs/epic1b_aws_backup.md#account-deletion).

What happens when a lifter deletes their account:

1. The app turns backup off and asks Apple to confirm. That Sign in with Apple gives a single-use authorization code.
2. `DELETE /v1/account` revokes PixelLift's Sign in with Apple grant with that code, deletes the backup head, then deletes the events, at most 500 per call. The app repeats the call until the server says `more: false`.
3. The app deletes the Cognito user with Cognito's `DeleteUser` and a fresh access token, then signs out.

The diary on the phone stays. Without the Apple key, steps 2 and 3 still delete everything, but Apple's grant stays: the reply says `apple_revoked: false`, and the app tells the lifter to remove PixelLift under Settings › their name › Sign in with Apple. Apple review expects revocation to work, so set up the key before the first reviewed build.

**When:** the route itself is deployed since 2026-12-05T01:10Z (JBN-decision 2026-12-04, option A), without the key, so deletion works and Apple's grant stays. The key (steps 1 to 3) and the test (step 4) wait for the public beta release (JBN-decision 2026-12-02), together with publishing the privacy policy on GitHub Pages.

Cost: $0.00. An SSM standard parameter is free, and the calls to Apple cost nothing.

## 1. Create the Sign in with Apple key (once, in a browser)

1. Open [Certificates, Identifiers & Profiles › Keys](https://developer.apple.com/account/resources/authkeys/list) and click **+**.
2. Name it `PixelLift Sign in with Apple`, tick **Sign in with Apple**, click **Configure**, choose the primary App ID `io.github.jessn-dev.WorkoutApp`, then **Save**, **Continue** and **Register**.
3. Note the **Key ID** (10 characters). Click **Download**: Apple lets you download the `.p8` file only once.

## 2. Store the key in SSM (once)

```sh
export AWS_PROFILE=pixellift
aws login --profile pixellift   # only when the session has expired
aws ssm put-parameter --region us-east-2 \
  --name /pixellift/apple-signin-key --type SecureString \
  --value "file://$HOME/Downloads/AuthKey_<KEY_ID>.p8"
```

Then keep the `.p8` in a password manager and delete it from Downloads. Don't commit it. To rotate: create a new key, run `put-parameter` with `--overwrite`, set the new id in step 3, deploy, then revoke the old key in the portal.

## 3. Turn revocation on and deploy

Add the key id to `backend/infra/code/terraform.tfvars` (git-ignored):

```hcl
apple_key_id = "<KEY_ID>"
```

Then deploy as usual ([deploy.md](./deploy.md), "Code stack"): `scripts/deploy-code.sh`. The plan should show the backup Lambda gaining `APPLE_TEAM_ID`, `APPLE_KEY_ID`, `APPLE_CLIENT_ID` and `APPLE_KEY_PARAMETER`, and its role gaining the `AppleKey` statement (`ssm:GetParameter` on that one parameter). The deploy itself is safe before any app has the button: `DELETE /v1/account` is a new route, and the other routes don't change.

## 4. Test it

Use an account you can lose. Deleting your own account deletes your backup, and signing in again creates a new Cognito user that has to be added to `invited` again ([family-testers.md](./family-testers.md), step 4).

1. On a test build, sign in, turn on "Back up this iPhone", log a few sets and wait for "Backed up".
2. Settings › Account › Delete account › Delete account › Continue with Apple.
3. Expect the alert "Account deleted" with no note about Sign in with Apple, the app signed out, and the workouts still there.
4. Check the server:

   ```sh
   # The Lambda's log: outcome "deleted", and no "apple revocation failed" warning.
   aws logs tail /aws/lambda/pixellift-backup --since 15m --format short | grep -E 'DELETE|apple'
   ```

5. On the iPhone: Settings › your name › Sign in with Apple no longer lists PixelLift.
6. In the [Cognito console](https://us-east-2.console.aws.amazon.com/cognito/v2/idp/user-pools), the user is gone.

If the alert says Sign in with Apple wasn't removed, look for `apple revocation failed` in the log. Its `reason` is `not_configured` (step 3 not done), an SSM error (step 2, or the role statement), or Apple's reply, such as `invalid_grant` (the code was used or expired: try again) or `invalid_client` (wrong key id, team id or bundle id).
