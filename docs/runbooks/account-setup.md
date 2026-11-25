# AWS account setup (Epic 1b slice 0, step 1)

> **Status (2026-11-24): done.** Account `730406059689` (project "PixelLift"), pay-as-you-go, home region **`us-east-2`**. This page records how it was set up, and what to repeat if the account is ever replaced.

## How this account works

The account was created through AWS's newer **Projects** console (AWS Settings: Projects, Team, Billing, Support). That changes several steps of the original plan:

* **Each project is an AWS account in an AWS-managed organization.** You sign in with your **AWS Builder ID**. The console and the CLI act as the role `AccountFullAccessRole`.
* **There is no root user to manage.** IAM → Root access management only offers "privileged session" repairs (delete an S3 bucket policy or an SQS queue policy). `AccountMFAEnabled = 0` is expected. MFA belongs on the Builder ID (profile.aws.amazon.com).
* **Only the home region works.** An AWS-managed service control policy denies regional services outside the home region. For this account that is `us-east-2`: Lambda and DynamoDB in `us-east-1` are denied.
* **IAM users can't get console passwords.** The policy denies login profiles. Don't create IAM users.
* **Not available in this mode:** IAM Identity Center, Billing preferences (billing alerts), Cost Anomaly Detection. They need "advanced features", which can't be reversed, delete project spend limits, and make you run the organization. Epic 1b doesn't need them. **Don't activate advanced features.**
* **The Free plan blocks Lambda and DynamoDB entirely.** The first project (default name "Happy Path") was on the Free plan. The author upgraded to pay-as-you-go and created a new project. The credits ($120) are shared by all projects.

## Steps

1. **Sign in** with the Builder ID, with MFA on it.
2. **Plan:** pay-as-you-go. Credits don't make a charge free: the target is $0.00 before credits (D15).
3. **Zero-spend budget:** Budgets → Create budget → **Zero spend budget** template, named `pixellift-zero-spend`, with your email.
4. **Cost Explorer:** open it once to turn it on. Data takes up to 24 hours.
5. **Laptop** (your own terminal; a browser opens):

   ```sh
   aws login --profile pixellift --region us-east-2
   aws configure set region us-east-2 --profile pixellift
   AWS_PROFILE=pixellift aws sts get-caller-identity   # ...:assumed-role/AccountFullAccessRole/...
   ```

   When `aws login` offers to change the region to the home region, accept `us-east-2`. Answer `n` to its offer to install AWS skills or an MCP server.
6. **Check access** (read-only):

   ```sh
   export AWS_PROFILE=pixellift
   aws lambda get-account-settings --query 'AccountLimit.ConcurrentExecutions'   # 10 on a new account (D4)
   aws dynamodb list-tables
   aws budgets describe-budgets --account-id "$(aws sts get-caller-identity --query Account --output text)" --query 'Budgets[].BudgetName'
   aws iam get-account-summary --query 'SummaryMap.AccountAccessKeysPresent'     # 0
   ```

Then continue with [deploy.md](./deploy.md).

## Before M7

Look at **project spend limits** (Billing → "Show me how") as an extra hard cap, after reading what happens to running resources when a limit is hit.
