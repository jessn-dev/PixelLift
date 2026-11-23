Workout app written in rust that will use

AWS Always Free Services (No Time Limit)

These services remain free up to specific monthly usage caps:
• AWS Lambda: 1 million free requests and 400,000 GB-seconds of compute time per month.
• Amazon DynamoDB: 25 GB of storage, 25 WCU, and 25 RCU (or up to 200M requests depending on operations).
• Amazon CloudFront: 1 TB of data transfer out and 10 million HTTP/HTTPS requests per month.
• Amazon Simple Notification Service (SNS): 1 million free publishes per month.
• Amazon Simple Queue Service (SQS): 1 million free requests per month.
• Amazon Cognito: 50,000 monthly active users.
• Amazon Simple Email Service (SES): 62,000 outgoing messages per month (when called from Amazon EC2).

Rust to be used in Mobile App
• Shared Core Logic: Write  domain models, encryption, local database handling, or networking code once in Rust, then expose it to iOS (Swift) and Android (Kotlin). This prevents code duplication and logic drift.
• Performance-Heavy Tasks: Offload heavy computations—such as image processing, audio/video manipulation, local search indexing, or cryptographic operations—to Rust.

Popular Integration & Framework Approaches not sure which to use
• Rust + Flutter (flutter_rust_bridge): Flutter handles the native UI/UX while Rust powers the high-performance background logic via Dart FFI and C ABIs.
• Rust + React Native: Similar to Flutter, the UI layer runs in React Native while a Rust core manages local state and heavy processing.
• UniFFI (by Mozilla): An automated binding generator that compiles Rust libraries into native Swift (iOS) and Kotlin (Android) modules without writing manual C-bridge code.
• Tauri 2.0: Allows cross-platform app deployment (including mobile targets) where the frontend uses web technologies and the backend/core uses Rust.
• Full Rust UI Frameworks (Experimental): Frameworks like Dioxus or Native Shell allow writing native or cross-platform UI layouts directly in Rust, though mobile tooling maturity is still catching up compared to Kotlin, Swift, or Flutter.


what it should do: Workout app where users can upload workoutplan in pdf, excel, a photo taken by user, a screenshot or image
app will specifically design to turn workout PDFs into trackable programs. It parses weeks, days, exercises, sets, reps, supersets (A1/A2), RIR/RPE targets, and tempo prescriptions, letting you log sets directly from your phone

What happens after the scan.
Every exercise is matched against a workout database, so it comes with start/end-frame position guides and written cues, not just a name on a screen
Straight sets, supersets, and more exotic formats (Myo-Reps, EMOM, Tabata, and 24 formats total) run natively — the scan doesn't flatten your program into generic sets
Targets and suggested weights follow from what you log, and PRs get caught live during the session, not discovered later in a spreadsheet
After each session, a summary tells you what changed since last time
Training then sits next to food, sleep, and weight in the same daily diary, so the whole picture is in one place instead of a tracker for lifting and separate apps for everything else

Who uses it? Anyone working out/ Fitness enthusiats

Questions people might ask.
How do I get my coach's PDF program into an app?
Upload it directly in app — the app reads the PDF and builds the structured program automatically. No manual entry, no retyping exercises or weeks by hand.

Can I scan a handwritten workout program?
Yes — a photo of handwriting works the same way as a PDF or screenshot. app reads what's on the page and matches exercises to its database.

Will it get my program exactly right?
You review the scanned program before it saves — nothing is added to your tracker silently. If something needs a fix, you can edit it before you start training from it.

Does this work for any program format, or just straight sets?
app supports 24 program formats natively — straight sets, supersets, Myo-Reps, EMOM, Tabata, and more — so a scanned program keeps its actual structure instead of being flattened into generic sets and reps.

Is this different from an AI that generates a workout for me?
Yes — app scan reads a program you already have (from a coach, a book, your own notes) and makes it trackable. It doesn't invent a program from scratch.

Problem it solves:

1. Eliminates Manual Data Entry

• The Problem: When a coach or trainer sends a 12-week program via PDF, it often includes dozens of unique exercises, complex progressions, and strict rep schemes. Manually typing every single exercise, set target, and rest period into a standard workout tracker can take hours.
• The Solution: These apps scan the document in seconds, instantly building the entire multi-week calendar and exercise database for you.

2. Translates "Coach Shorthand" and Complex Logic

• The Problem: Professional fitness programs rarely just say "do 3 sets of 10." They use complex notation like supersets (e.g., A1: Bench Press, A2: Dumbbell Row), tempo prescriptions (3-1-X-1), and intensity targets like RPE (Rate of Perceived Exertion) or %1RM (One-Rep Max). Standard tracking apps don't know how to handle these layout structures.
• The Solution: Built-in parsing logic understands fitness-specific formatting. It links your supersets together, calculates your target weights based on your input maxes, and sets up the correct timers automatically.

3. Bridges the Gap Between Static Reading and Dynamic Tracking

• The Problem: Toggling between an Adobe PDF reader to see what exercise is next, and a separate notes app or spreadsheet to log what you actually lifted, is clunky and disrupts your workout flow.
• The Solution: It turns a static text document into a live, interactive UI. You get tap-to-log checkboxes, live rest timers, and automatic plate calculators built right on top of the original text.


Project will be an IOS APP written rust

Author Jesse Ngolab

 Weak points first:

  - The parser is the product, and nothing in the plan pays for it. Reading coach shorthand from handwriting, screenshots and messy PDFs needs a vision-capable LLM (or OCR plus an LLM). Plain Rust rules can't do this reliably. The AWS always-free list
    has no LLM service, and Bedrock or any hosted model bills per token. "Always free" and "scan anything" conflict.
    - how about the connect thier own llm they can login with claude, chatgpt, gemini etc to get authentication to connect app

  - Your free-tier list may be out of date. AWS changed its free tier in July 2025. As far as I know, the SES "62,000 from EC2" offer no longer exists. Check current terms before you design around them.
      - You are completely correct, and that is a sharp catch. The old Amazon SES perk of 62,000 free emails per month from Amazon EC2 was reduced to 3,000 in August 2023 and was completely eliminated for new customers as of July 2026. 
      - The current landscape for Amazon SES features a fundamental shift away from dedicated free monthly volume allotments:
• No Dedicated Free Email Tier: New Amazon SES accounts no longer receive a standalone monthly free email allowance.
• Credit-Based Allocation Only: New AWS accounts must apply their baseline $200 Free Tier signup credits toward their SES usage.
• New Default Tiering: All new accounts default to a managed SES Essentials Plan unless they manually switch to à-la-carte pricing.
• Pay-As-You-Go Rates: Once your initial account signup credits exhaust or expire after 6 months, standard outbound rates start at $0.10 per 1,000 emails on à-la-carte

  - "iOS only" removes most of the case for Rust. The shared-core argument in your notes is about avoiding duplicate code across iOS and Android. With one platform, Swift alone does all of it with less tooling. i want to learn both rust and swift so this project would be helpfull

  - The scope is several apps. Scanning, 24 formats, an exercise media library, progression logic, live PR detection, and a food, sleep and weight diary. Any one of those is a full project.
    We can break this down into different epic for the prject

  - The exercise database needs content. Start and end position images plus written cues for hundreds of exercises have to come from somewhere: licensed, made by you, or open data.
    - use opensource data

  Open questions:

  1. Is learning AWS a goal of its own, or only a way to get a free backend? If on-device plus CloudKit covers the first version, would you still want AWS?
    Learning AWS is a goal
  2. Which epic comes first? What is the smallest version you would use in your own next workout?
    upload workoutplan in pdf and excel
  3. Are you building alone? Is this a learning project, or a product you plan to charge for? How many users do you expect in year one?
    building alone, charging users not now, 1-5 users
  4. Which existing apps already scan workout PDFs, and what will yours do differently?
    Repport it's in app store but that i saw simmilar, im not sure yet maybe we can brainstorm this
  5. Must logging work with no signal in the gym? If the phone and the server disagree, which one wins?
    logging can workwith no signal so we need to find a way to cache atleast some workouts then if user gets signal it will update 

  Questions:

  1. Will you spend a few dollars a month on a hosted LLM for parsing PDFs? Or must PDF parsing work with no LLM in epic 1?
    pdf must work witho llm in epic 1
  2. Do you have real workout PDFs and Excel files to test against? How many, and are they text-based or scanned?
    yes i have excel and pdfs
  3. Should epic 1 include the review/edit screen and offline set logging? If not, what is the smallest thing you would use in the gym?
    include this review/edit screen and offline set logging in epic 1
  4. Will each user log from one iPhone only, or also from an iPad or Apple Watch? This decides whether sync conflicts can happen at all.
    iphone only for now including those will turn the scope bigger
