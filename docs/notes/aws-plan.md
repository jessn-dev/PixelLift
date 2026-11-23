
1. The Official AWS News Blog Announcement

The definitive programmatic change was announced in the AWS Free Tier Update Announcement. https://aws.amazon.com/free/
• What it states: This release documents the transition away from the old model. It explains that instead of tracking 12 separate months of free usage allowances on a per-service basis, new accounts are granted an immediate $100 initial credit at sign-up, with the ability to earn up to $100 more by trying specific foundational services.

2. The Main AWS Free Tier Portal https://aws.amazon.com/free/

The active customer-facing rules are outlined directly on the main AWS Free Tier Page.
• What it states: It splits accounts into the Free plan and the Paid plan. The portal shows that any consumption of non-always-free services (which includes S3 and API Gateway) eats directly into your $100–$200 credit pool. The "Free plan" is explicitly capped at 6 months or credit exhaustion (whichever happens first), at which point the account automatically pauses to protect you from unexpected charges.

3. AWS Billing User Guide & FAQs https://aws.amazon.com/free/free-tier-faqs/ & https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html

For a structural breakdown of how these timelines work, review the official AWS Free Tier FAQs and the technical AWS Billing Guide on Choosing a Plan.
• What it states: These documents explicitly clarify that the legacy 12-month free usage tier is no longer applied to accounts created after the cutoff date. If you remain on the Free plan, you have a hard ceiling of 6 months. If you transition to the Paid plan, the credits themselves are only valid for up to 12 months from sign-up, after which standard pay-as-you-go rates take over.


Install rust for me and to ensure my shortcuts, environments, and paths load perfectly every time i open a terminal, use the unified strategy below based on my shell.

For Zsh (Default on modern Macs)

1. Put all my custom paths, aliases, and settings inside ~/.zshrc.
2. Tell my profile to load it by adding this code to ~/.zprofile
   [[ -f ~/.zshrc ]] && source ~/.zshrc