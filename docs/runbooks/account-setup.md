# AWS account setup (Epic 1b slice 0, step 1)

> **Status: placeholder. The account does not exist yet.** The author creates it after the rest of the Epic 1b work is done (decided 2026-11-24). Until then, every step that needs AWS is listed in the design under "Waiting for the AWS account", and the backend is tested against DynamoDB Local instead.

Do this once, by hand, before anything is provisioned. Nothing here costs money. Each step is done in the AWS console unless it shows a command.

## 1. Create the account

1. Sign up at aws.amazon.com and choose the **Paid plan**. The Free plan closes the account after 6 months (RFC:464).
2. New accounts get promotional credits. Credits do not make a charge free: the target is $0.00 before credits (D15).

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
