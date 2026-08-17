# Voice Entry inference: on-device vs cloud

**Research ticket:** [#2](https://github.com/9kaisu9/stelli-ios/issues/2)
**Date:** 2026-08-17
**Question:** Where should Voice Entry inference run — on-device or cloud — and what does that imply for the minimum supported iOS version?

---

## Summary

Apple ships exactly the primitive Voice Entry needs. The framework is called **Foundation Models**, it is free, and it has a type called `DynamicGenerationSchema` that lets you build an output schema **at runtime** — which is the whole problem, because a Stelli user invents their Schema after the app ships. That is a genuinely strong fit and not a lucky coincidence: Apple built it for exactly this shape of problem.

But it is gated twice over, and the second gate is the expensive one:

1. **iOS 26+** — cheap. 79% of all iPhones already run iOS 26.
2. **Apple Intelligence-capable hardware** — expensive. That means iPhone 15 Pro, 15 Pro Max, or any iPhone 16/17-family device. Every iPhone 14, every iPhone 15 and 15 Plus (non-Pro), and everything older is excluded **even when running iOS 26**. Apple does not publish what share of active iPhones clears this bar.

Meanwhile, cloud inference for this task is startlingly cheap. A realistic Voice Entry call is roughly 1,000 input tokens and 200 output tokens. At small-model rates that is **$0.0001–$0.002 per entry**, so a subscriber doing 100 Voice Entries a month costs **1.3 cents to 20 cents** in inference. That is not a margin problem at any plausible subscription price.

### Recommendation

**Ship v1 cloud-only. Do not raise the iOS floor for inference.**

The reasoning, in order of weight:

- **Cloud costs almost nothing.** The premise in the ticket — "per-use inference cost lands directly on the product's margin" — turns out not to bite. At ~$0.20/subscriber/month worst case, inference is a rounding error next to App Store commission. The margin argument that would justify on-device does not survive contact with the actual numbers.
- **On-device silently excludes a large, unknown chunk of your paying market.** A subscriber on an iPhone 15 (non-Pro) running iOS 26 would pay for Voice Entry and then find it unavailable. That is a worse outcome than a small COGS line.
- **You have never written Swift.** `DynamicGenerationSchema` plus `SpeechAnalyzer` plus availability-checking plus guardrail-error handling plus device-tier fallback is a lot of unfamiliar surface for a v1 differentiator. Cloud lets you iterate the extraction prompt server-side without shipping an App Store build.
- **Server-side control matches your own domain model.** `CONTEXT.md` already says Entitlement is "authoritative on the server, never on the device." A metered paid feature whose meter lives on the server should probably have its work happen on the server too — otherwise the device can do the work and the server only finds out afterwards.

**Then add on-device as a v2 optimisation**, gated on `SystemLanguageModel.default.availability`, once you have real transcripts and can measure extraction accuracy against your own cloud output. Treat it as a cost/privacy/offline upgrade for capable devices, not as the primary path.

**Minimum iOS version:** set it from your UI and framework needs (SwiftUI, SwiftData, Observation), not from inference. **iOS 26** is a defensible floor on adoption grounds alone (79% of all devices) and gets you `SpeechAnalyzer`, the much better transcription API. If you want broader reach, iOS 18 works too — you would fall back to the older `SFSpeechRecognizer` for transcription, which has real limits (see §3).

---

## 1. The on-device model

### What it is called

The framework is **Foundation Models** (Swift module `FoundationModels`). Apple's own one-line description:

> "Perform tasks with models that specialize in language understanding, structured output, and tool calling."
> — [Foundation Models framework reference](https://developer.apple.com/documentation/foundationmodels)

Vocabulary, since you have not written Swift:

- A **framework** is Apple's word for a library that ships inside iOS. You `import FoundationModels` and use it; nothing is downloaded, nothing is bundled into your app.
- `SystemLanguageModel` is the type representing the model itself — "an on-device Apple Foundation Model capable of text generation tasks." You get the default one with `SystemLanguageModel.default`.
- `LanguageModelSession` is one conversation with it. You create a session, send it a prompt, get a response.

The model powering it is **Apple Foundation Model (AFM)**, described in the WWDC25 introduction as **~3 billion parameters, quantized to 2 bits per weight** ([WWDC25 session 286](https://developer.apple.com/videos/play/wwdc2025/286/); corroborated by [Apple ML Research, 2025 updates](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates)). Apple's [third-generation announcement](https://machinelearning.apple.com/research/introducing-third-generation-of-apple-foundation-models) describes a current lineup including "AFM 3 Core" (next-generation 3B dense model) and "AFM 3 Core Advanced" (20B sparse, activating 1–4B parameters at a time). **Which of these `SystemLanguageModel.default` actually resolves to on a given iPhone is not documented** — see "What I could not verify."

### OS version support

From the framework's own availability metadata:

| Platform | Introduced |
|---|---|
| iOS / iPadOS | **26.0** |
| macOS / Mac Catalyst / visionOS | 26.0 |
| watchOS | 27.0 (beta) |

Source: [Foundation Models framework reference](https://developer.apple.com/documentation/foundationmodels).

Apple notes there have been three model revisions shipped via OS updates, aligned to iOS **26.0–26.3**, **26.4**, and **27.0** ([`SystemLanguageModel`](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel)). So "iOS 26" is not one fixed model — it improves under you across point releases, and your prompt/schema behaviour can shift with it.

### Hardware support — this is the real constraint

Foundation Models runs only where Apple Intelligence runs. From [`SystemLanguageModel`](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel):

> "Model availability depends on whether the device and region supports Apple Intelligence."

Apple Intelligence-capable iPhones, per [apple.com/apple-intelligence](https://www.apple.com/apple-intelligence/):

> iPhone 17 Pro Max, iPhone 17 Pro, iPhone Air, iPhone 17, iPhone 17e, iPhone 16 Pro Max, iPhone 16 Pro, iPhone 16 Plus, iPhone 16, iPhone 16e, iPhone 15 Pro Max, and iPhone 15 Pro.

Also confirmed by [Apple Support HT121115](https://support.apple.com/en-us/121115): "Apple Intelligence is available on iPhone 15 Pro models and iPhone 16 models or later," which additionally notes ~7 GB of free device storage is required.

**The floor is the A17 Pro chip.** iPhone 15 and 15 Plus (A16) do **not** qualify. iPhone 14 and earlier do not qualify. All of these run iOS 26 perfectly well — so *iOS version and Apple Intelligence availability are different questions*, and conflating them is the main trap here.

In code you must check at runtime rather than assume:

```swift
switch SystemLanguageModel.default.availability {
case .available:                              // go
case .unavailable(.deviceNotEligible):        // hardware too old
case .unavailable(.modelNotReady):            // still downloading, or system reason
case .unavailable(let other):                 // unknown
}
```

There is no compile-time guarantee. Every code path needs a fallback, which in practice means you build the cloud path anyway.

### Cost

**Free.** From [WWDC25 session 286](https://developer.apple.com/videos/play/wwdc2025/286/):

> "It's built into the operating system, so it won't increase your app size."
> "All data going into and out of the model stays private. That also means it can run offline!"

There is no per-token charge, no API key, no account. That is the on-device model's single strongest argument: gross margin on Voice Entry would be 100%.

### Structured / constrained output — yes, and at runtime

This is the critical finding, so it gets detail.

Apple calls the feature **guided generation**. The normal, compile-time form is a Swift macro, `@Generable`:

```swift
@Generable
struct RestaurantEntry {
    @Guide(description: "Name of the venue")
    var name: String
    @Guide(.range(1...5))
    var rating: Int
    var hasRestroom: Bool
}
```

The framework enforces this through **constrained decoding** — the model is physically prevented from emitting tokens that would violate the schema. Apple's [technical report](https://arxiv.org/pdf/2507.13575) describes it as: Swift macros translate the developer's data structures into a standardised response-format specification, the framework injects that spec into the prompt, and an OS daemon runs constrained decoding so "the model's output conforms to the expected format." This is not prompt-and-hope; it is a hard guarantee about shape (though not about *correctness* of the values).

**But `@Generable` is compile-time**, and Stelli's Schemas are invented by users at runtime. That is exactly what `DynamicGenerationSchema` solves:

> "The dynamic counterpart to the generation schema type that you use to construct schemas at runtime."
> — [`DynamicGenerationSchema`](https://developer.apple.com/documentation/foundationmodels/dynamicgenerationschema) (iOS 26.0+)

Its initialisers map cleanly onto Stelli's Field Types:

| Initialiser | Stelli Field Type it serves |
|---|---|
| `init(type:guides:)` | Text, Number Range, Date, Boolean — with `guides` giving ranges/descriptions |
| `init(name:description:anyOf:)` | **Single-Select** — an enum of the user's own options |
| `init(arrayOf:minimumElements:maximumElements:)` | **Multi-Select** |
| `init(name:description:properties:)` | The Schema itself — a Fields → values object |
| `init(referenceTo:)` | Nested/related schemas |

[WWDC25 session 301](https://developer.apple.com/videos/play/wwdc2025/301/) shows the pattern directly (their example builds game-level objects at runtime), including validation before inference:

```swift
let schema = try GenerationSchema(root: rootDynamicSchema, dependencies: [otherSchema])
```

Note `try` — a malformed user Schema throws at construction time, before you spend any inference. That is a useful place to surface "this List's Schema can't be used for Voice Entry."

**Verdict on requirement 1:** yes, the on-device model supports constrained structured output against a runtime-defined schema. This is not a workaround; it is a first-class, documented API.

---

## 2. Real capability limits

### Context window

`SystemLanguageModel.contextSize` returns the limit at runtime — Apple deliberately does not hardcode it, because it varies by model version:

> "The context size represents the total number of tokens that can be used in a single session, including both input prompts and generated responses."
> — [`contextSize`](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/contextsize) (backdeployed to iOS 26.4)

Known values:

| Model | Context |
|---|---|
| On-device (`SystemLanguageModel`), iOS 27 | **8,192 tokens** — `print(model.contextSize) // 8192` ([WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241/)) |
| On-device, iOS 26.0 | 4,096 tokens (Apple Developer Forums, e.g. [thread 790736](https://developer.apple.com/forums/thread/790736) — *forum posts, not documentation; lower trust*) |
| Private Cloud Compute | **32,000 tokens** — "it is a much bigger model than the on-device models, and has a 32,000 token context window" ([WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241/)) |

**For Voice Entry this is comfortable.** A 30-second conversational transcript is ~75 words ≈ ~120 tokens. Even a 20-field Schema serialised as a spec plus your instructions plus the transcript sits well under 8,192. Exceeding it throws `GenerationError.exceededContextWindowSize`, which you should still handle for a user who rambles for five minutes.

The tighter budget is one you should design around anyway: **every input token adds latency**. From [WWDC25 session 301](https://developer.apple.com/videos/play/wwdc2025/301/):

> "Each token in your instructions and prompt adds extra latency. Before the model can start producing response tokens, it first needs to process all the input tokens. And generating tokens also has a computational cost, which is why longer outputs take longer to generate."

So a user with a 25-Field Schema pays for that in wall-clock time on every Voice Entry.

### Known weaknesses

Apple is unusually direct about what the on-device model is not. From [WWDC25 session 286](https://developer.apple.com/videos/play/wwdc2025/286/):

> "It's not designed for world knowledge or advanced reasoning, which are tasks you might typically use server-scale LLMs for."
> "Device scale models require tasks to be broken down into smaller pieces."

And Apple's [ML research page](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates) frames the strengths as "summarization, entity extraction, text understanding, refinement, short dialog, generating creative content" and states it "is not designed to be a chatbot for general world knowledge."

**Read that list carefully — "entity extraction" is literally Voice Entry.** Mapping "5 out of 5 stars" onto a Number Range Field and "no restroom" onto a Boolean is close to the model's designed sweet spot, not a stretch of it. The tasks it is bad at (world knowledge, multi-step reasoning) are ones Voice Entry does not need.

Where it will plausibly struggle on your specific problem:

- **Semantic Field matching.** With a user-invented Schema, "food was amazing" has to land on a Field the user named "Food Quality" or "Vibe" or "Rating" — and the model has only the Field's name and your `@Guide` description to work with. Field-name quality becomes a product problem, not just a model problem.
- **Negation and absence.** "But no restroom" → `hasRestroom: false` rather than "restroom mentioned → true". Small models are historically weaker here.
- **Distinguishing "not mentioned" from "false"/zero.** An Entry "holds a value for *some or all* of its Schema's Fields" (`CONTEXT.md`) — so your schema must make omission expressible. `DynamicGenerationSchema` has an `init(name:description:representNilExplicitlyInGeneratedContent:properties:)` initialiser, which appears to exist for exactly this, though I have not verified its semantics in practice.
- **Date and number normalisation.** "last Tuesday", "about a fiver", "4 and a half stars" into typed values.

**Is it plausibly good enough?** Honest answer: probably yes for well-named Schemas with a handful of Fields, and unknown for the long tail. Apple publishes no benchmark for "extraction against an arbitrary user-defined schema," because that benchmark does not exist. **This is the single biggest thing you should measure yourself rather than take on faith** — and building cloud-first gives you a labelled corpus of real transcripts to measure *against*.

### Latency

I could not find a published tokens-per-second or time-to-first-token figure for the current on-device model from Apple. The [2025 updates page](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates) references "improving the time-to-first-token" architecturally but gives no number. Apple's guidance is qualitative (shorter prompts → lower latency) and the framework supports streaming so you can show partial results.

The practical implication: **you cannot budget Voice Entry latency from documentation.** You have to measure on a real device.

### Language support

The model is multilingual but bounded:

> "The on-device system language model is multilingual and understands and generates text in any language that Apple Intelligence supports."
> — [Supporting languages and locales with Foundation Models](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models)

Apple Intelligence's supported languages, per [apple.com/apple-intelligence](https://www.apple.com/apple-intelligence/): Chinese (Simplified), Chinese (Traditional), Danish, Dutch, English, French, German, Italian, Japanese, Korean, Norwegian, Portuguese, Spanish, Swedish, Turkish, Vietnamese.

Two things follow that matter for Voice Entry:

- Check `SystemLanguageModel.supportsLocale(_:)` before offering the feature; an unsupported language throws `LanguageModelError.unsupportedLanguageOrLocale(_:)`.
- Apple warns explicitly that **safety guardrails only apply to supported languages**, and that mixed-language input may slip past them. Since Voice Entry feeds user speech into a model, guardrail false-positives (a legitimate restaurant review being refused) are a real failure mode you must handle gracefully. There is also a regional caveat: "Siri AI will not initially be available in the EU on iOS, iPadOS and watchOS."

---

## 3. Speech-to-text is a separate step

**Transcription is not done by the language model.** Foundation Models takes text in and gives text (or structured data) out. You need a separate transcription step first. Voice Entry is therefore a two-stage pipeline:

```
recording → [Speech framework] → transcript text → [LLM + Schema] → Entry field values
```

Apple's **Speech** framework does the first stage:

> "Perform speech recognition on live or prerecorded audio, and receive transcriptions, alternative interpretations, and confidence levels of the results."
> — [Speech framework reference](https://developer.apple.com/documentation/speech)

There are two generations of API, and the difference matters a lot for you.

### Modern: `SpeechAnalyzer` + `SpeechTranscriber` (iOS 26+)

`SpeechAnalyzer` "manages an analysis session"; `SpeechTranscriber` is the actual speech-to-text module — "appropriate for normal conversation and general purposes" ([`SpeechTranscriber`](https://developer.apple.com/documentation/speech/speechtranscriber), iOS 26.0+).

From [WWDC25 session 277](https://developer.apple.com/videos/play/wwdc2025/277/):

> "Our new, on-device model achieves all of that."
> "The model is retained in system storage and does not increase the download or storage size of your application, nor does it increase the run-time memory size."
> "It's good for long-form and distant audio, such as lectures, meetings, and conversations."
> "The new model is both faster and more flexible than the one previously available through SFSpeechRecognizer."

Key properties for Voice Entry:

- **On-device.** No network dependency, no per-request cost.
- **No documented duration cap.** Explicitly designed for long-form audio — the opposite of the old API's one-minute wall.
- **Model assets are downloaded on demand** via `AssetInventory`. Check `SpeechTranscriber.isAvailable` and `installedLocales` / `supportedLocales` before offering the feature; if unsupported, Apple's own advice is to fall back to `DictationTranscriber`.
- **Volatile results** give you a live, rough transcript that firms up — good UX for a recording screen.

Apple notes it is "available for all platforms but watchOS with certain hardware requirements," but does **not** enumerate those requirements in the session; the runtime `isAvailable` check is the answer.

### Legacy: `SFSpeechRecognizer` (iOS 10+)

If you set a floor below iOS 26 you fall back to this, and it carries real limits. Quoting [`SFSpeechRecognizer`](https://developer.apple.com/documentation/speech/sfspeechrecognizer):

> "the framework stops speech recognition tasks that last longer than one minute."
> "Individual devices may be limited in the number of recognitions that can be performed per day, and each app may be throttled globally based on the number of requests it makes per day."
> "For some languages, the recognizer might require an Internet connection."

For a metered paid feature, that combination is genuinely bad: a **one-minute hard cap**, **undocumented per-device and per-app daily rate limits you cannot buy your way out of**, and possible server dependency. You would be selling a feature whose throughput Apple can throttle. Use `supportsOnDeviceRecognition` to check whether it can run offline.

**This is the strongest argument for an iOS 26 floor** — stronger than the Foundation Models argument, because `SpeechAnalyzer` works on *all* iOS 26 devices, with no Apple Intelligence hardware requirement mentioned in the framework docs. You get the good transcription API from the OS version alone.

### The third option

You could also send audio to a cloud transcription service. That is a real option (it removes the device/locale matrix entirely) but adds bandwidth, latency, and cost, and gives up the "works offline, stays private" story. Given `SpeechTranscriber` is free and on-device, transcribing locally and sending only *text* to the cloud is the better hybrid: cheaper (text is tiny), more private, and it keeps your cloud bill at the numbers in §5.

---

## 4. Adoption numbers

Apple publishes this. As measured on **June 7, 2026** ([Apple Developer — App Store support](https://developer.apple.com/support/app-store/)):

| Metric | iOS 26 |
|---|---|
| All iPhones | **79%** |
| iPhones introduced in the last four years | **86%** |

iPadOS 26 for comparison: 68% of all iPads, 79% of iPads from the last four years.

Apple's stated methodology: *"As measured by devices that transacted on the App Store on June 7, 2026."*

Note the two figures answer different questions. **79% is the number that matters for reach** — it includes older devices still in active use. The 86% figure flatters newer hardware and is the one marketing teams quote.

### The number Apple does *not* publish

**There is no official figure for the share of active iPhones that are Apple Intelligence-capable.** That is the number that actually determines on-device Voice Entry's reach, and it is unavailable.

What can be said with confidence: the capable set is *iPhone 15 Pro / 15 Pro Max and the entire iPhone 16 and 17 families*. Since iPhone 15 Pro shipped in September 2023, that is under three years of devices, and only the Pro tier of the oldest included generation. It is necessarily **substantially smaller than 79%**. Any specific percentage you see quoted is third-party estimation, not Apple data — treat it accordingly.

**The cost of a high floor, stated plainly:**

- Setting minimum iOS to **26** costs you ~21% of iPhones, and buys `SpeechAnalyzer` plus modern SwiftUI/SwiftData. Defensible.
- Making Voice Entry *require Apple Intelligence hardware* costs you an unknown but clearly much larger share — and does so **invisibly**, as a runtime `.unavailable(.deviceNotEligible)` on a device the user just paid you for. That is the worst version of this failure: it is discovered after purchase, and you cannot fix it with a software update.

---

## 5. Cloud comparison

### The request shape

A realistic Voice Entry call:

| Component | Estimate |
|---|---|
| Instructions / system prompt | ~300 tokens |
| Schema definition (say 8 Fields, names + types + Single-Select options) | ~300–400 tokens |
| 30-second transcript (~75 words) | ~120 tokens |
| **Input total** | **~1,000 tokens** |
| Structured JSON output, 8 field values | **~200 tokens** |

These are my estimates, not measured. Providers offer token-counting endpoints; measure before you commit to a plan.

### Per-request cost at published rates

| Provider / model | Input $/M | Output $/M | Cost per Voice Entry | 100 entries/month |
|---|---|---|---|---|
| OpenAI GPT-5 nano | $0.05 | $0.40 | **$0.00013** | **$0.013** |
| Google Gemini 2.5 Flash-Lite | $0.10 | $0.40 | **$0.00018** | **$0.018** |
| OpenAI GPT-5 mini | $0.25 | $2.00 | **$0.00065** | **$0.065** |
| Google Gemini 3.5 Flash-Lite | $0.30 | $2.50 | **$0.00080** | **$0.080** |
| Anthropic Claude Haiku 4.5 | $1.00 | $5.00 | **$0.0020** | **$0.20** |
| Anthropic Claude Sonnet 5 | $2.00 | $10.00 | **$0.0040** | **$0.40** |

Sources: [OpenAI API pricing](https://developers.openai.com/api/docs/pricing) · [Google Gemini API pricing](https://ai.google.dev/gemini-api/docs/pricing) · [Anthropic pricing](https://platform.claude.com/docs/en/about-claude/pricing)

### What this means

**A subscriber doing 100 Voice Entries a month costs you between 1.3 cents and 40 cents in inference.** Against any realistic subscription price — even £1.99/month — inference is 0.5–20% of revenue in the worst case and well under 1% if you use a small model. Apple takes 15–30% off the top; inference is a smaller line item than payment processing.

Two levers make it cheaper still:

- **Prompt caching.** Your instructions and a given List's Schema are byte-identical across every Voice Entry for that List. Anthropic charges cache reads at **0.1× base input** ([pricing](https://platform.claude.com/docs/en/about-claude/pricing)); OpenAI's cached input on GPT-5 nano is **$0.005/M vs $0.05/M**, also 10× cheaper ([pricing](https://developers.openai.com/api/docs/pricing)). Since ~70% of your input is the cacheable prefix, this cuts input cost substantially for active users.
- **Structured output is free and native.** All three providers offer schema-constrained JSON, so you get the same shape guarantee `DynamicGenerationSchema` gives you on-device, generated from the same runtime Schema definition. No extra cost.

**Caveat on the estimates:** reasoning-capable models can emit reasoning tokens billed as output, which would inflate the output side well beyond 200 tokens. For an extraction task you should disable or minimise reasoning. Measure actual `usage` on real calls before trusting any of the above.

### Apple's own cloud option: Private Cloud Compute

Worth flagging because it looks free and mostly isn't usable as a paid feature's backbone.

`PrivateCloudComputeLanguageModel` (iOS 27.0, **beta**) runs Apple's larger server model with a 32,000-token context, and it is a one-line change from the on-device path:

```swift
let session = LanguageModelSession(model: PrivateCloudComputeLanguageModel())
```

Cost, from [Apple's PCC developer page](https://developer.apple.com/private-cloud-compute/):

> "Developers in the App Store Small Business Program with fewer than two million first time App Store downloads will be able to use Apple Foundation Models running on Private Cloud Compute (PCC) with no cloud API cost."

Requires: App Store Small Business Program enrolment, <2M lifetime first-time downloads, and the managed entitlement `com.apple.developer.private-cloud-compute`. If you exceed 2M downloads you get six months to migrate off.

**Why this is not the answer for Voice Entry, despite being free.** From [WWDC26 session 241](https://developer.apple.com/videos/play/wwdc2026/241/):

> "Your users will have access to PCC every day and if they are subscribed to iCloud+, their limit will be even higher!"

**The quota belongs to the user, not to you, and you cannot buy more of it.** For a metered feature the user is paying *you* for, that is structurally wrong: a subscriber could exhaust their daily Apple quota in a different app entirely and then find Stelli's paid feature unavailable, with no recourse either of you can take. It also requires iOS 27 (unreleased as of this writing), Apple Intelligence hardware, and is currently beta. There is a `quotaUsage` property on the API, which confirms the quota is a thing you must reason about rather than ignore.

PCC is a great deal for a *free* feature. For a paid one, your own cloud vendor — where you control the quota — is the right shape.

---

## 6. Is hybrid worth it for v1?

**No. It is needless complexity for v1, and a good v2.**

The pattern the ticket describes — on-device first, cloud fallback on low confidence — has a specific problem: **the framework does not give you a confidence score.** Foundation Models returns a schema-conforming value or throws. Constrained decoding guarantees the output is *shaped* right; it says nothing about whether "5 out of 5 stars" landed on the correct Field. So "fallback on low confidence" would require you to invent your own confidence proxy (unfilled Fields? a second self-check call? heuristics?), and each of those is a research project.

What you would actually be building in v1 if you went hybrid:

1. Two complete extraction implementations, in two languages, that must produce identical results against the same user Schema.
2. `DynamicGenerationSchema` construction **and** an equivalent JSON Schema builder for the cloud provider — two serialisations of Stelli's Schema type that must not drift.
3. A device-capability matrix (`availability`, `supportsLocale`, `SpeechTranscriber.isAvailable`, storage) with a sensible fallback at each branch.
4. A homegrown confidence metric.
5. Guardrail-refusal handling on the Apple path that has no cloud equivalent.
6. Metering logic that behaves correctly when some entries cost you nothing and some don't.

That is a lot of surface for someone writing their first Swift, in service of saving ~$0.20 per subscriber per month.

**The v2 version is much better shaped**, because by then you will have:

- A corpus of real transcripts and real user Schemas from production.
- A cloud-generated ground truth to score on-device extraction against.
- A working Schema → JSON Schema serialiser you can mirror into `DynamicGenerationSchema`.
- Actual latency measurements from real devices.

At that point the split is not "confidence-based fallback" but something far simpler and more defensible: **route by device capability.** If `availability == .available` and the List's Schema is within measured-good complexity, run on-device; otherwise cloud. Deterministic, testable, no invented confidence metric. And it gives you a genuine marketing line — Voice Entry works offline and never leaves your phone — on capable hardware.

One thing worth doing in v1 to keep that door open: **make the extraction step a protocol/interface with one cloud implementation**, so adding a second implementation later is additive rather than a rewrite.

---

## What I could not verify

Stated plainly, because a wrong confident answer here is worse than a gap.

1. **Share of active iPhones that are Apple Intelligence-capable.** Apple publishes iOS-version adoption but not device-capability adoption. This is the single most decision-relevant number in the whole question and it is not available from any primary source. Do not let anyone quote you a percentage as fact.

2. **Which model `SystemLanguageModel.default` resolves to.** Apple's research pages describe "AFM 3 Core" (3B dense) and "AFM 3 Core Advanced" (20B sparse). The developer docs describe one `SystemLanguageModel` with three OS-aligned revisions. Whether the framework exposes the Advanced model on newer hardware, and whether `contextSize` therefore varies by device as well as OS, is not documented.

3. **On-device latency.** No published tokens-per-second or time-to-first-token figure for the current model. Apple gives only qualitative guidance ("more tokens → more latency"). Voice Entry's actual wall-clock time on-device is unknown until measured.

4. **Extraction accuracy against arbitrary user-defined schemas.** No benchmark exists, from Apple or anyone. Apple's claim is directional ("entity extraction" is a listed strength). Whether that holds for a Schema a user invented with idiosyncratic Field names is an empirical question only your own data can answer.

5. **iOS 26.0's exact on-device context window.** The 4,096-token figure comes from Apple Developer Forums posts, not documentation — Apple-hosted but not authoritative. The 8,192 figure for iOS 27 is quoted directly from a WWDC26 session and is solid. If you support iOS 26.0, read `contextSize` at runtime rather than assuming either.

6. **`SpeechTranscriber`'s exact hardware requirements.** WWDC25 session 277 says it is available "for all platforms but watchOS with certain hardware requirements" without enumerating them. I found no doc listing which iPhones qualify. Notably it is *not* described as requiring Apple Intelligence — but I could not positively confirm it runs on every iOS 26 iPhone. Check `SpeechTranscriber.isAvailable` at runtime.

7. **PCC's actual per-user daily quota.** WWDC26 confirms a daily limit exists and that iCloud+ raises it, but no number is published, and `quotaUsage` semantics are not documented in what I could reach. Since I am recommending against PCC for a paid feature anyway, this is not load-bearing.

8. **`representNilExplicitlyInGeneratedContent`.** This `DynamicGenerationSchema` initialiser parameter appears to address the "Field not mentioned vs Field is false" problem, but I only have its signature, not documented semantics or an example.

9. **Anthropic pricing recency.** The Anthropic pricing page carries a note that Claude Sonnet 5's $2/$10 introductory rate has become the standard price and the planned increase to $3/$15 will not occur. Provider pricing moves; re-check all three tables before building a financial model.

10. **Regional availability of Apple Intelligence.** apple.com notes "Siri AI will not initially be available in the EU on iOS, iPadOS and watchOS" and that "some features may not be available in all regions or languages." I did not establish whether the *Foundation Models framework specifically* is restricted in the EU, only that `SystemLanguageModel` availability depends on region. If EU users are a meaningful market, verify this directly — it would be another argument for cloud.

---

## Sources

**Apple — Foundation Models**
- [Foundation Models framework](https://developer.apple.com/documentation/foundationmodels)
- [`SystemLanguageModel`](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel)
- [`SystemLanguageModel.contextSize`](https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel/contextsize)
- [`DynamicGenerationSchema`](https://developer.apple.com/documentation/foundationmodels/dynamicgenerationschema)
- [`PrivateCloudComputeLanguageModel`](https://developer.apple.com/documentation/foundationmodels/privatecloudcomputelanguagemodel)
- [`ContextOptions`](https://developer.apple.com/documentation/foundationmodels/contextoptions)
- [Supporting languages and locales with Foundation Models](https://developer.apple.com/documentation/foundationmodels/supporting-languages-and-locales-with-foundation-models)
- [WWDC25 286 — Meet the Foundation Models framework](https://developer.apple.com/videos/play/wwdc2025/286/)
- [WWDC25 301 — Deep dive into the Foundation Models framework](https://developer.apple.com/videos/play/wwdc2025/301/)
- [WWDC26 241 — What's new in the Foundation Models framework](https://developer.apple.com/videos/play/wwdc2026/241/)
- [Accessing Private Cloud Compute](https://developer.apple.com/private-cloud-compute/)

**Apple — model research**
- [Introducing the Third Generation of Apple's Foundation Models](https://machinelearning.apple.com/research/introducing-third-generation-of-apple-foundation-models)
- [Updates to Apple's On-Device and Server Foundation Language Models (2025)](https://machinelearning.apple.com/research/apple-foundation-models-2025-updates)
- [Apple Intelligence Foundation Language Models: Tech Report 2025](https://arxiv.org/pdf/2507.13575)

**Apple — Speech**
- [Speech framework](https://developer.apple.com/documentation/speech)
- [`SpeechTranscriber`](https://developer.apple.com/documentation/speech/speechtranscriber)
- [`SFSpeechRecognizer`](https://developer.apple.com/documentation/speech/sfspeechrecognizer)
- [WWDC25 277 — Bring advanced speech-to-text to your app](https://developer.apple.com/videos/play/wwdc2025/277/)

**Apple — devices and adoption**
- [Apple Intelligence](https://www.apple.com/apple-intelligence/)
- [How to get Apple Intelligence — Apple Support](https://support.apple.com/en-us/121115)
- [App Store support — iOS/iPadOS adoption](https://developer.apple.com/support/app-store/)

**Cloud provider pricing**
- [OpenAI API pricing](https://developers.openai.com/api/docs/pricing)
- [Google Gemini API pricing](https://ai.google.dev/gemini-api/docs/pricing)
- [Anthropic pricing](https://platform.claude.com/docs/en/about-claude/pricing) · [Anthropic models overview](https://platform.claude.com/docs/en/about-claude/models/overview)

**Lower-trust (Apple-hosted, not documentation)**
- [Apple Developer Forums thread 790736 — Max tokens for Foundation Models](https://developer.apple.com/forums/thread/790736)
