# R5 — Stage B recommendation for scam calls

SafeSMS / Scamurai · US-20 · 26 December 2026 · Final presentation 27 January 2027

## Decision

**Pilot local call screening with an opt-in strict mode.** For eligible calls, let contacts and user-approved numbers ring and silence other numbers when strict mode is enabled. Preserve the familiar dialer and its missed-call recovery. This can reduce seniors’ exposure to unfamiliar callers. Hidden presentations and some VoIP calls bypass the screening API, and a spoofed trusted number may still ring. [R1 feasibility memo](r1_android_feasibility.md)

Keep transcript and synthetic-voice warnings in offline research. Android's screening role offers no cellular call audio, and the experiment missed too many unfamiliar scams to support a warning in the app. A user-controlled hang-up or callback aid is worth a separate phone prototype after validating call identity and handling. [R2 literature review](r2_literature_and_data.md) · [R4 notebook](experiment/r4_scam_transcript_experiment.ipynb)

## Measured evidence

R4 fits a word/bigram TF-IDF logistic regression on English synthetic dialogues. It scores the caller's first three turns cumulatively, with a threshold chosen on training folds. Each main test contains 160 legitimate calls and 160 scams. The unfamiliar test excludes one of eight categories from each corresponding fit and calibration. The speech test reuses the attached recognition outputs of synthetic voices over a simulated narrowband GSM channel.

| R4 condition | Legitimate calls flagged | Scams missed |
| --- | ---: | ---: |
| Familiar categories | 6/160 (3.8%) | 0/160 (0.0%) |
| Unfamiliar categories | 27/160 (16.9%) | 63/160 (39.4%) |
| Same categories, different synthetic generator | 135/160 (84.4%) | 0/160 (0.0%) |
| Familiar categories, after speech recognition | 17/160 (10.6%) | 0/160 (0.0%) |
| Unfamiliar categories, after speech recognition | 25/160 (15.6%) | 73/160 (45.6%) |

- Familiar calls shared 69 first caller turns with training. On test calls without that exact opening overlap, 5/92 legitimate calls were flagged and 0/159 scams were missed. The keyword baseline flagged 4/160 legitimate calls and missed 1/160 scams on the familiar split. Its vocabulary was chosen using familiar categories.
- At 5% assumed scam prevalence, the unfamiliar clean-text result implies about 16% of warnings would be correct. The different-generator model still ranked cases well, but the familiar threshold produced too many false alarms.
- The cached recognizer output had 10.9% word error rate. Unfamiliar scams that triggered warnings had a median estimated delay of 47.2 seconds. For scams with a sensitive request detected by a text rule, 9/127 were warned in a strictly earlier turn. The timing model assumes 150 words per minute and omits processing delay.
- An earlier supplied opening-only pilot used the publisher's Apache-2.0 synthetic dialogue release, exact opening deduplication, a fixed 0.5 cutoff and paired category holdouts. Full-call accuracy was 100.0% on familiar categories and 97.5% on held-out categories. With openings only, it flagged 50/160 legitimate calls and missed 44/160 scams on held-out categories. The different corpus, split, threshold and context length prevent attributing differences to additional turns. [Earlier pilot dataset](https://huggingface.co/datasets/BothBosu/scam-dialogue)

These are controlled comparisons on English, American-style synthetic calls. The calls use a small set of template categories, a balanced class mix and simulated channel effects. The figures supply no measured accuracy for real calls, Hebrew, Arabic, local carriers or on-device speech recognition.

## Stage B pilot

1. **Consent and role.** Show the user what screening covers, request the role explicitly, and surface when protection is off or the role has been lost. Keep strict mode off by default. Explain that legitimate unfamiliar callers may be silenced.
2. **Local decision.** For a valid eligible incoming number, let trusted contacts and allowlist entries ring. In strict mode, silence other eligible callers without rejecting the call. In standard mode, allow unknown callers to ring by default. A user-owned call-only list can silence repeat callers, with recovery and conflict handling. On lookup or service failure, allow the normal call path. Use no network, call recording or remote lookup in the screening path.
3. **Recovery.** Preserve missed calls in the dialer. Test an accessible one-tap pause or temporary allowance for unfamiliar callbacks and a simple allowlist edit flow. Explain how to use a known number to call back a clinic, bank or relative. Show the reason for silencing in plain language. Caller ID and network verification should be described as signals about the number.
4. **Manual action prototype.** Compare keeping the existing dialer via deprecated `TelecomManager.endCall()` with per-call control through a full default-dialer prototype. The former cannot identify a specific active call by number. Treat ending and adding a local block as separate outcomes, validate overlapping calls, avoid ending the wrong call, and require explicit confirmation when caller identity is uncertain. Keep SMS independent of the call-only list. Safety, accessibility and OEM results should determine whether any combined action ships. [Android options](r1_android_feasibility.md#after-a-call-is-answered)

### Proposed validation

| Area | Evidence needed before release |
| --- | --- |
| Role and real devices | Verify on Android 10, 11 and recent releases through Android 17, across Pixel, Samsung and Xiaomi where available and at least two local carriers. Include role revocation, cold start, dual SIM and contacts permission changes. |
| Strict and standard decisions | Show that trusted calls ring and that valid, unfamiliar calls are silent only under the intended setting. Verify local and +972 forms, timeout and lookup behavior, hidden presentations, and that missed calls remain visible. |
| Performance | Measure native callback-to-response latency from cold and warm starts. Proposed target is p95 below 100 ms for the local decision and zero observed misses of Android's five-second deadline in the test matrix. |
| Senior usability | With consent, observe users finding a silenced call, pausing strict mode for an important callback and undoing a block. Include large text, screen readers and Hebrew/Arabic localization. Test clinic, caregiver, courier and family callbacks. |
| Manual actions, if pursued | Confirm exact-call behavior with concurrent calls, clear feedback on failure, a recoverable call-only list and controlled emergency-call exclusions. Use mock emergency scenarios. |
| Future warnings | Before an in-call warning pilot, propose at most 5% false alarms and at least 80% recall per language on held-out scenarios, with time-to-warning and calibration reported at realistic prevalence. Use local-language speakers, dialect and generator holdouts, and explicit product-owner approval. R4 misses both proposed accuracy targets on unfamiliar categories. |

### Privacy and future calling options

Use contacts and call decisions locally. Any provider-carried or forwarded call would take media and metadata off the phone even if later analysis runs locally. A separate approval and feasibility review would need to cover disclosure and consent, retention, data location, number preservation, delay, offline failure, emergency routing and costs. There is no assessed provider integration in this study. For any such proposal, consult qualified Israeli counsel on shared devices, consent, voice identification and overseas processing. [State Attorney guidance](https://www.gov.il/BlobFolder/dynamiccollectorresultitem/07-004-00/he/s-a-guidelines_007.4.pdf) · [Israeli Privacy Protection Authority](https://www.gov.il/en/pages/legislation)

Google's contact-phone verification shows a possible family protection path when both sides use a supported app. For SafeSMS, an independent callback to a known number is a more widely available starting point. Native-written Hebrew scripts and an Arabic follow-up with ASLC-448 can test transfer in parallel without needing live call audio. [Google's fake call detection](https://blog.google/security/android-fake-call-detection/) · [ASLC-448](https://data.mendeley.com/datasets/p384bgyzz3/5)
