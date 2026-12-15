<div align="center">

<img src="docs/images/logo.png" alt="TactileLens logo" width="130">

# TactileLens

**An AI-Assisted Mobile Application for Printed Text and Mathematical Expression Recognition with UEB and Nemeth Braille Translation for General Algebra Materials**

![Platform: Android 8.0+](https://img.shields.io/badge/platform-Android%208.0%2B-06349A)
![Flutter](https://img.shields.io/badge/app-Flutter-0A6CFF)
![Node.js](https://img.shields.io/badge/backend-Node.js-0A6CFF)
![FastAPI](https://img.shields.io/badge/AI%20service-FastAPI-0A6CFF)
![Evaluated by 2 Braille experts](https://img.shields.io/badge/validated%20by-2%20Braille%20experts-FFB524)

[Official website](https://tactile-lens-website.vercel.app/) ·
[Watch the demo](https://youtu.be/2ZMoN7G_SWo) ·
[Defense slides](docs/presentation/TactileLens-Final-Defense.pdf) ·
[Download the Android app](https://github.com/Aaeyron/TactileLens/releases/latest) ·
[Architecture](#system-architecture) ·
[Privacy and safety](#privacy-and-safety) ·
[Team](#the-team)

</div>

TactileLens helps **teachers** turn printed General Algebra pages into
Braille. Take a photo of a page and the app gives you **Unified English
Braille (UEB)** for the words and **Nemeth Braille** for the math, next to
the text and equations it read, so you can check them before use.

## Official website

<div align="center">

<a href="https://tactile-lens-website.vercel.app/"><img src="docs/images/website-preview.jpg" alt="The TactileLens website home page" width="720"></a>

**[Visit the TactileLens website](https://tactile-lens-website.vercel.app/)** ·
[Website source code on GitHub](https://github.com/Aaeyron/TactileLens-Website)

</div>

The website explains what TactileLens does, shows how it works, and links to
the Android app download.

## Product demo

<div align="center">

<a href="https://youtu.be/2ZMoN7G_SWo"><img src="docs/images/demo-thumbnail.jpg" alt="TactileLens product demo video on YouTube" width="720"></a>

**[Watch the TactileLens product demo on YouTube](https://youtu.be/2ZMoN7G_SWo)** (4 minutes)

</div>

## Final defense presentation

<div align="center">

<a href="docs/presentation/TactileLens-Final-Defense.pdf"><img src="docs/images/defense-thumbnail.jpg" alt="TactileLens final defense presentation, 11 slides" width="720"></a>

**[View the slides (PDF)](docs/presentation/TactileLens-Final-Defense.pdf)** ·
[Download the PowerPoint](docs/presentation/TactileLens-Final-Defense.pptx)

</div>

The 11 slides cover the background of the study, the methodology, the results
for each objective (including the expert evaluation), and the discussion. The
demo slide links to the YouTube video above.

## Screens

<div align="center">
<img src="docs/images/screens.png" alt="Four app screens: scanning a page, the scan result, the text in Braille 1, and the same text in Braille 2" width="820">
</div>

## Contents

[Website](#official-website) ·
[Product demo](#product-demo) ·
[Defense slides](#final-defense-presentation) ·
[Objectives](#objectives) ·
[Scope and limitations](#scope-and-limitations) ·
[Features](#features) ·
[Expert validation](#expert-validation) ·
[Test results](#test-results) ·
[System architecture](#system-architecture) ·
[Privacy and safety](#privacy-and-safety) ·
[Install](#install-the-app) ·
[For developers](#for-developers) ·
[Team](#the-team) ·
[Credits](#credits-and-licenses)

## Objectives

**Main objective:** develop an AI-assisted hybrid mobile application that
recognizes printed English text and math from General Algebra materials and
translates them into UEB and Nemeth Braille, to assist SPED educators in
preparing accessible learning materials.

1. **Recognize.** Integrate AI-based OCR that reads printed English text and
   mathematical expressions.
2. **Work online and offline.** Engineer a hybrid mobile architecture that
   serves teachers with or without internet.
3. **Check before translating.** Add a syntax validation layer, Nemeth
   translation, and a visual preview of each equation for verification.
4. **Evaluate.** Measure accuracy, processing efficiency, usability, and how
   well the app reduces manual transcription work.

## Scope and limitations

**What it covers**

| | |
|---|---|
| Users | SPED teachers, instructional staff, and educational assistants |
| Input | clear, machine-printed or typeset English pages |
| Math topics | fractions, exponents, radicals, linear equations, quadratic equations, inequalities, polynomials, and basic function notation |
| Output | UEB Braille 1 (spelled out) or Braille 2 (contracted) for text; Nemeth Braille for math |

**What it does not cover (delimitations)**

- **No iPhone support.** TactileLens runs on Android only.
- **No handwriting**, whiteboard notes, or hand-drawn math.
- **No higher math**, such as calculus, matrices, vector calculus, and
  complex statistics. The app does not catch every out-of-scope expression,
  so some may still be translated. Do not rely on those results.
- **No guarantee on complex layouts**, such as irregular columns,
  overlapping content, or unusual tables.

**Known limitations**

- **Roots have no Braille yet.** The app reads radicals, but it shows them
  without Nemeth Braille because its Nemeth table has no radical rule.
- **Offline scanning is weaker on full worksheets** and on formulas written
  over several lines. It reads tables as plain text.
- **Online scanning needs internet.** If the connection drops, the app shows
  the reason. It does not switch to offline scanning.
- **Online scans are limited** to 30 per hour and 100 per day for each user.

> **Always compare the Braille with the printed page before using it.**
> TactileLens supports a trained Braille transcriber; it does not replace one.

## Features

- **Scan or upload** a page, and crop it to the part you need.
- **Switch between Braille 1 and Braille 2** for the words. Math stays in
  Nemeth.
- **See the recognized text and equations** beside their Braille.
- **Save as PDF**, or copy the text or Braille.
- **History** keeps past scans; **Materials** organizes saved work in folders.
- **Guest Mode** works with no account and no internet.
- **Accounts** use email or Google, with password reset by email.

## Expert validation

TactileLens 1.0.0 was validated by **two Braille experts**, both SPED teachers
with more than 10 years of experience. Each one used the app on printed
General Algebra materials, then answered a questionnaire.

| What was evaluated | Result |
|---|---|
| Testing checklist (10 tasks) | all completed by both experts |
| ISO/IEC 25010 (43 items) | 5.00 out of 5 |
| Selected MARS items (15 items) | 5.00 out of 5 |
| Reduces manual transcription work | "to a very great extent" (both) |

With two respondents, these ratings describe their judgment and cannot be
generalized to all users. Time saved was perceived, not measured. Both experts
found contracted Braille difficult to verify. This validation covers the app;
it does not certify every Braille output.

## Test results

Measured by the researchers on their own held-out pages.

| Test | Online | On the phone |
|---|---|---|
| Formulas on 40 full pages (118) | 93 read correctly (78.8%) | 77 handled correctly: shown right, or held when wrong |
| Wrong formulas shown as Braille (118) | not measured | 3 (32 without the second model) |
| Printed-text character error rate | 0.53% on 29 lines; 5 of the 34 lines tested returned no text (10.62% overall) | 0.72% on 100 lines |
| Mean time for one page | 32.2 s | 18.4 s (estimated, Poco M5 phone) |

Our fine-tuned formula model read **75 of 84** test formulas correctly
(89.3%), compared with 48 (57.1%) for the original model. The UEB tables
passed all **109,498** official Liblouis 3.38.0 tests, not counting 381 cases
that Liblouis lists as known gaps.

## System architecture

TactileLens has two separate scanning paths. **How the teacher enters the app
decides the path**: signed-in users scan online, and guests scan on the phone.
The app never switches between them.

```mermaid
flowchart TB
    T([Teacher]) --> APP

    subgraph PHONE["Android phone"]
        APP["Flutter app<br/>camera, crop, preview, Braille 1 / 2"]
        KOT["On-device pipeline (Kotlin)<br/>ONNX Runtime + Liblouis"]
        SQL[("SQLite<br/>guest History and Materials")]
        APP -->|Guest Mode| KOT
        KOT --> SQL
    end

    subgraph RENDER["Render: one Docker container"]
        NODE["Node.js / Express 5<br/>accounts, scan limits, History, Materials"]
        AI["FastAPI AI service<br/>127.0.0.1 only<br/>OCR client, formula guard, Liblouis"]
        NODE -->|X-Service-Key| AI
    end

    APP -->|"Signed in: HTTPS + JWT"| NODE
    NODE -->|SSL| PG[("PostgreSQL<br/>Supabase")]
    AI -->|page image| VL["PaddleOCR-VL-1.6<br/>hosted by Baidu AI Studio"]
```

### From page to Braille

```mermaid
flowchart LR
    IMG["Page photo<br/>rotated, cropped,<br/>EXIF removed"] --> MODE{Signed in?}

    MODE -->|Yes| VL["PaddleOCR-VL-1.6<br/>layout, text, LaTeX, tables"]
    MODE -->|No| LAY["PP-DocLayoutV3<br/>regions and order"]
    LAY --> TXT["PP-OCRv6<br/>text lines"]
    LAY --> F1["PP-FormulaNet_plus-S<br/>original model"]
    LAY --> F2["PP-FormulaNet_plus-S<br/>our fine-tuned model"]
    F1 --> AG{Same reading?}
    F2 --> AG

    VL -->|math| CHK["Formula guard"]
    AG -->|Yes| CHK
    AG -->|No| HOLD["Held for review<br/>no Braille shown"]
    CHK -->|cannot be translated| HOLD
    CHK -->|math| NEM["Liblouis<br/>Nemeth"]
    VL -->|text| UEB["Liblouis<br/>UEB"]
    TXT --> UEB
    NEM --> OUT["Preview for<br/>teacher checking"]
    UEB --> OUT
    HOLD --> OUT
```

### The two paths compared

| | Online (signed in) | On the phone (guest) |
|---|---|---|
| Recognition | PaddleOCR-VL-1.6, used as released | PP-DocLayoutV3, PP-OCRv6, and two PP-FormulaNet_plus-S models |
| Runs on | hosted GPU service | phone CPU, ONNX Runtime, 4 threads |
| Braille engine | Liblouis 3.38.0 | Liblouis 3.38.0 through JNI |
| Formulas without Braille | roots and symbols the Braille tables do not define | the same, plus unsupported LaTeX and formulas the two models read differently |
| Tables | Nemeth, row by row | read as text |
| Storage | PostgreSQL, per account | SQLite, on the phone only |
| Internet | required | not used for scanning |

### Design decisions

- **Two formula models must agree offline.** One is the original; the other
  is fine-tuned on our own worksheets. Holding a formula is safer than
  showing wrong Braille.
- **Same Braille engine on both paths.** The Docker build translates a sample
  sentence and formula, and stops if the Braille is not exactly right.
- **Layered timeouts.** OCR stops at 150 s, the backend at 170 s, and the app
  at 180 s, so each layer can report why a scan stopped.
- **Stalled OCR jobs are replaced.** A slow online request gets a second copy
  after 15 s, and a third if needed. The first answer is used.
- **Each scan has an idempotency key**, so a repeated request returns the
  saved answer instead of scanning twice.

More detail, with file names: [docs/architecture.md](docs/architecture.md).

## Privacy and safety

### Where your data goes

| | Guest Mode | Signed in |
|---|---|---|
| Page photo | stays on the phone | sent to our server, then to **Baidu's PaddleOCR service** for reading |
| Scan results | on the phone | in your account on our database |
| Account details | none needed | name, email, and role |

- **Online photos leave your phone.** Baidu processes them under its own
  terms and may keep them. The app asks for your permission before the first
  online scan.
- **Do not scan private information online**, such as student names, grades,
  or medical records. Scan only material you are allowed to share.
- **Location and camera details are removed** from a photo before it is sent.
- **The History entry of an online scan keeps the text and Braille, not the
  photo.**
- **You can delete** your scans and materials in the app.

### How accounts are protected

- Passwords are stored only as bcrypt hashes.
- Login tokens expire after 7 days and are kept in the phone's secure storage.
- Reset codes are hashed, expire after 10 minutes, and can be used once.
- Sign-in and reset requests are limited to 20 every 15 minutes.
- History and Materials require login, and each user sees only their own.
- The AI service is not open to the internet and requires a secret key.
- Keys and passwords are kept in server settings, not in this repository.

### Braille safety

- A formula that cannot be translated is shown **without Braille**, never with
  a guess.
- Offline, unclear results are marked for review.
- Online, there are no review notes, so **a misread formula can still get
  Braille**. Check every number, sign, and exponent against the page.

## Install the app

**You need:** an Android phone (64-bit) with **Android 8.0 or newer**. The
download is about 590 MB because it includes the offline models. **iPhones are
not supported.**

1. Download `TactileLens.apk` from the
   [latest release](https://github.com/Aaeyron/TactileLens/releases/latest).
2. Open the file and allow the installation if Android asks.
3. Choose **Sign In**, **Sign Up**, or **Continue without an account**.

**Try it:** scan a printed line such as `x² + 3x − 5 = 0`, then switch between
Braille 1 and Braille 2.

## For developers

```
TactileLens/
├── frontend/      Flutter app and the on-device pipeline (Kotlin, C++)
├── backend/       Express API: accounts, scans, History, Materials
├── ai_service/    FastAPI: OCR, formula guard, Braille
├── docs/          architecture and training notes
└── tools/         data preparation, training, and evaluation
```

| Part | Run it | Test it |
|---|---|---|
| `backend/` | `npm ci`, then `npm run dev` | `npm test` |
| `ai_service/` | `pip install -r requirements.txt`, then `uvicorn app:app --port 8000` | `python -m unittest discover -s . -p "test_*.py"` |
| `frontend/` | `flutter run --dart-define=BACKEND_BASE_URL=<backend> --dart-define=AI_BASE_URL=<backend>` | `flutter test` |

- Clone with `--recurse-submodules` to get Liblouis.
- `<backend>` is your backend address, for example `http://10.0.2.2:5000`
  on the Android emulator.
- The backend needs a PostgreSQL database and its settings in `.env`. The
  setting names are in [render.yaml](render.yaml).
- The offline model files are too large for this repository. Offline scanning
  will not work in your own build without them.

Training steps and decisions:
[docs/training_runbook.md](docs/training_runbook.md).

## The team

| Researchers |
|---|
| Keith Haven G. Deocariza |
| Trixia Jan D. Cañete |
| Aaron Seth C. Nagtalon |
| John Rey V. Alabat |

A capstone project for the Bachelor of Science in Information Technology,
College of Engineering and Technology, **Holy Cross of Davao College**, Davao
City, Philippines.

We thank the two Braille experts who tested TactileLens and shared their
honest feedback.

## Credits and licenses

| Part | Used for | License |
|---|---|---|
| [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR) and its models | reading pages online and offline | Apache-2.0 |
| [PaddlePaddle](https://github.com/PaddlePaddle/Paddle) | training and running the models | Apache-2.0 |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) | running the models on the phone | MIT |
| [Liblouis](https://github.com/liblouis/liblouis) | turning text and math into Braille | library: LGPL-2.1-or-later; command-line tools: GPL-3.0-or-later |
| [llama.cpp](https://github.com/ggml-org/llama.cpp) | an earlier experiment; built, but not used by the app | MIT |

The hosted PaddleOCR service is run by Baidu AI Studio under its own terms.
