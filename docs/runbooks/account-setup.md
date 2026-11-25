# AWS account setup (Epic 1b slice 0, step 1)

> **Status (2026-11-24):** the account exists, on the **Free plan**, region `us-east-1`. Root MFA is done. Steps 2 and 4-6 are in progress.

Do this once, by hand, before anything is provisioned. Nothing here costs money. Each step is done in the AWS console unless it shows a command.

## 1. Create the account

1. Sign up at aws.amazon.com. PixelLift uses the **Free plan** for now (design amendment, 2026-11-24): AWS cannot charge the card, and usage beyond Always Free comes out of the credits.
2. **Upgrade to the Paid plan before M7**, the first real family backups. The Free plan closes the account after 6 months (this account: 2027-05-24), and its resources are deleted after a grace period.
3. Credits do not make a charge free: the target is $0.00 before credits (D15).

## 2. Lock down the root user

1. Turn on MFA for the root user.
2. Create no access keys for the root user.
3. Use root only for account-level tasks. Close the root session after step 4.

## 3. Pick the region

1. Choose one region for every PixelLift resource, close to you.
2. Write it down. It goes in both `terraform.tfvars` files and in the CLI profile.

## 4. Set up billing guardrails (before any resource)

1. **Billing preferences:** turn on Free Tier usage alerts and billing alerts, with your email.
2. **Budgets:** create a budget from the **Zero spend budget** template, with your email. This is the only budget. Terraform does not create one.
3. **Cost Anomaly Detection:** create a monitor for AWS services, with an email alert subscription.
4. **Cost Explorer:** turn it on. It takes up to 24 hours to show data. Check that every service shows $0.00, with credits and refunds excluded.

## 5. Create your day-to-day admin user

1. Enable **IAM Identity Center** in your region.
2. Create a user for yourself, with MFA.
3. Create a permission set from `AdministratorAccess`, with a session of 1-4 hours.
4. Assign the user and the permission set to the account.

Do not create IAM users with long-lived access keys.

## 6. Configure the laptop

```sh
aws configure sso --profile pixellift   # start URL from Identity Center, your region
aws sso login --profile pixellift
export AWS_PROFILE=pixellift
aws sts get-caller-identity              # shows the account and the SSO role
```

Then continue with [deploy.md](./deploy.md).
