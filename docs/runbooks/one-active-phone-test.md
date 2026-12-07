# One active phone: test on two iPhones

A by-hand check of "one active phone per account" (JBN-decisions 2026-12-02 and 2026-12-04; design: [epic1b_aws_backup.md](../designs/epic1b_aws_backup.md), open question 8 follow-up). It needs two iPhones, one Apple account, and TestFlight build 16 or later on both. The backend has served the rule since 2026-12-05T01:10Z.

**Data warning.** This moves your real backup from one iPhone to the other. Entries logged on the old phone after the takeover are never backed up; they stay only on that phone (Export or Log out keeping workouts keeps them). Run it when phone A says "Backed up" and nothing is waiting.

Phone **A** = the iPhone you train with, backup on. Phone **B** = the second iPhone, signed out of PixelLift (or a fresh install).

## Before you start

1. On A: More › Profile and backup. Turn on "Back up this iPhone" if it's off, tap **Back up now**, and wait for **Backed up**. Note the "Last backup" time.
2. On the laptop, keep a log window open:

   ```sh
   export AWS_PROFILE=pixellift
   aws login --profile pixellift   # only when the session has expired
   aws logs tail /aws/lambda/pixellift-backup --follow --format short | grep -E 'outcome|device'
   ```

## 1. Signing in on B doesn't stop A (reads never claim)

1. On B: open PixelLift and sign in with Apple, same account as A.
2. **Expect** the alert **Signed in on another iPhone**, with "last backup <A's time>", and **Take over** / **Cancel**.
3. Tap **Cancel**.
4. **Expect** B signed in, no workouts restored, More › Profile and backup shows backup off.
5. On A: tap **Back up now**. **Expect** **Backed up**: A is still the active phone.
6. Log: B's call shows `outcome` `device_not_active`; A's shows a normal upload.

## 2. B with backup on asks to take over

1. On B: turn on "Back up this iPhone".
2. **Expect** status **Signed in on another iPhone** and the button **Take over backup on this iPhone**.
3. Don't tap it yet. Turn backup off again on B.

## 3. Take over at sign-in moves the backup to B

1. On B: More › Profile and backup › Log out (B has no workouts of its own, so nothing is lost), then sign in again.
2. At **Signed in on another iPhone**, tap **Take over**.
3. **Expect** "Restoring your workouts…", then A's workouts on B.
4. Log: `outcome` `taken_over`, then restore pages.
5. On A: tap **Back up now**.
6. **Expect** status **Signed in on another iPhone** and the **Take over backup on this iPhone** button. A keeps every workout.
7. On A: tap **Back up now** again. **Expect** no new line in the log: a stopped phone makes no calls.
8. On A: More › Profile and backup › Log out. **Expect** it can't erase the workouts (only "Backed up" allows erasing).

## 4. After the test

Choose which iPhone you train with from now on:

* **Keep B:** nothing to do. A stays stopped; delete the app on A when you no longer need its entries.
* **Back to A:** only if you logged nothing on B. On A: More › Profile and backup › **Take over backup on this iPhone** › **Take over**. **Expect** **Backed up** on A and **Signed in on another iPhone** on B.

## If something is different

Note the step, what the screen said, and the log lines, and keep both phones as they are. Report it as TestFlight feedback or in the next session. The rules each step checks are in the design's "API" list (Decided D1 to D4, 2026-12-04).
