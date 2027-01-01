# lib/filter

**Owner: Filter team. Sprint 0 scope: offline rules and a bundled domain list.**
The rules and link finder run offline. The optional reputation check runs after them.

| File | Purpose |
|---|---|
| `sms_filter.dart` | Shared `Sms`, `Verdict`, `SmsFilter` interface; changes need both leads |
| `rules_sms_filter.dart` | Rule engine; parse JSON once, call `decide()` for each SMS |
| `sender_trust.dart` | `SenderTrust`: contact, trusted sender, personal whitelist or unknown; `SenderClassifier` decides which |
| `protection_mode.dart` | `ProtectionMode`, strict or filter, and the store that remembers the choice |
| `whitelist.dart` | `Whitelist`: the bundled trusted senders and websites plus the user's own, and the store that keeps the user's |
| `organisation_links.dart` | `OrganisationLinks`: a message that names an organisation but links to a website that is not its own |
| `scam_websites.dart` | `ScamWebsites`: whether a delivered message links to a listed domain, for the warning on a contact's message |
| `link_finder.dart` | Link hosts and exact/subdomain blocklist matching |
| `reputation_filter.dart` | Optional hostname lookups for incoming messages, and of one website for the mini browser (`checkWebsite`) |
| `data/rules.json` | 16 Hebrew/English rules, tuned on the real scam messages in `test/data/sms_dataset.json` |
| `data/blocked_domains.json` | Reviewed hosts from scams targeting Israelis ([sources](#blocklist-sources)), plus the reserved demo domain `il-post-delivery.example` used by tests |
| `data/trusted_senders.json` | Sender names that come trusted, each with its source |
| `data/trusted_websites.json` | Every entry of `server/src/trusted_domains.mjs`, plus reviewed additions, each with its source |
| `data/organisation_names.json` | How messages name each owner in `trusted_websites.json`, and websites that are its own but are not on the trusted list |
| `fake_sms_filter.dart` | Original `SCAM` fake, retained for existing App-team tests |

## Decisions

1. A saved contact is always `safe`, even if it matches a rule or domain. The
   screens show a warning on a contact's message that links to a listed domain
   (`scam_websites.dart`).
2. A listed host or its subdomain is `malicious`. Similar-looking suffixes do not match.
3. Every `allOf` group must have at least one matching phrase. Matching ignores
   case, repeated whitespace and invisible text-formatting characters. Each rule
   declares whether it also needs a link.
4. A `malicious` match overrides `suspicious`, regardless of rule order.
5. A message that names an organisation from `trusted_websites.json` but links
   to a website that is not its own is `suspicious`, never `malicious`. A link to
   another trusted organisation does not count, because they write about each other.
   Only for new messages: the setup cleanup leaves this check out.
6. In new messages, an international hostname or Punycode label (`xn--`) is
   `suspicious` even when reputation checks are off. A trusted website cannot
   undo this decision. The path, query and fragment may use any language.
7. Otherwise return `safe`. A link, urgency or a brand name alone does not block.

All rules require links plus phrase combinations. They are a baseline,
not a validated scam detector. They do not authenticate brands or detect every
scam, including scams without links. Phrase matching can also flag a legitimate
warning that quotes scam text; review false blocks with F2's dataset. Both
suspicious and malicious messages are hidden by the App team's handler.
The offline rules do not resolve internationalised domains or follow redirects.

## Strict mode

In `ProtectionMode.strict` a message the filter finds safe is still hidden,
with no notification, unless its sender is a contact or on the whitelist. Its
record in the hidden store has the verdict `unknown_sender`; scams keep their
own verdict. When the contacts cannot be read, without the permission or because
reading them failed, strict mode does nothing for that message: it would hide
messages from the user's own family.

## Whitelist

Sender names can be faked. A trusted sender passes the strict-mode sender
check, but a local block or a malicious server verdict still wins. A trusted
website can affect the [final delivery decision](#optional-incoming-link-reputation).

To add a bundled sender, use the name exactly as it appears on a real SMS and
say where it was seen. Names are compared whole: `israel_post` is trusted,
`IsraelPost`, which a real scam used, is not. To add a website, follow the
rules at the top of `server/src/trusted_domains.mjs`. Insurance companies and
payment apps are left out for now by a product decision; users can add them.

## Organisation names

`OrganisationLinks` looks for whole names, also with an attached word such as
"מ" or "ה". Use a name that means only that organisation: "לקוחות פרטנר" and not
"פרטנר", "קופת חולים מאוחדת" and not "מאוחדת". Every owner in
`trusted_websites.json` needs an entry; a test checks this. Put a website in
`otherWebsites` when it belongs to the organisation but was not reviewed for the
trusted list: it stops the mismatch and gives no trust.

## Rule format

```json
{
  "id": "example-rule",
  "verdict": "suspicious",
  "requiresLink": true,
  "allOf": [["first phrase", "alternative phrase"], ["second signal"]]
}
```

Keep rules in the JSON array. Blocklist entries are bare ASCII hostnames.

### Blocklist sources

Each row corresponds to one entry in [the offline blocklist](data/blocked_domains.json).
The date is the report's publication date or the first observation shown by
ScanMySMS. These reports document past abuse. Domains can expire or change
owners, so review the evidence before carrying an entry into a new release.

Confidence reflects our assessment of the evidence linking each hostname to
a past scam. Current activity is unverified. The ratings are for reviewers
and have no effect on how the app handles messages.

- **High** means an official warning or a security research report names
  the exact hostname and describes its role in a campaign.
- **Moderate** means a news article or a URL scan identifies the hostname.
  A scan can flag a specific page or redirect on a host. For `max-il.com`,
  Gridinsoft also flagged the host, but the original scan shows a redirect.
- **N/A** marks the reserved demo hostname used only for testing.

Only the reported hostname is bundled. **None stated** means the linked report
specifies no open data license for the indicators. **Site terms** links to
ScanMySMS's terms, which specify no open data license for scan results.
**TLP:CLEAR** permits public sharing of the advisory. The advisory specifies
no separate data license. The app includes no report text, screenshots or feeds.

| Hostname | Impersonation | Date | Source | Confidence | License or terms |
|---|---|---|---|---|---|
| `il-post-delivery.example` | Test fixture | — | [Project demo](../../LICENSE) | N/A | MIT |
| `iec-tet.net` | Israel Electric | 2022-05-16 | [ESET](https://www.eset.com/il/blog/home/scams/iec-phishing/) | High | None stated |
| `isrilpost.co` | Israel Post | 2023-08-24 | [ice](https://www.ice.co.il/digital-140/news/article/977573) | Moderate | None stated |
| `israelpost.paliet.top` | Israel Post | 2026-03-02 | [Israel Hayom](https://www.israelhayom.co.il/tech/tech-news/article/20019049) | Moderate | None stated |
| `isr-aelpost.sbs` | Israel Post | 2025-04-10 | [Silent Push](https://www.silentpush.com/blog/smishing-triad/) | High | None stated |
| `israelpost.aiiu.hair` | Israel Post | 2025-09-14 | [ScanMySMS](https://www.scanmysms.com/en/sites/dd595f0d-56a0-4bd0-9c74-5aad1d50ed50) | Moderate | [Site terms][scan-terms] |
| `israelpost.raqamone.com` | Israel Post | 2026-01-26 | [ScanMySMS](https://www.scanmysms.com/he/sites/423ebd53-003c-465e-ac59-a864d59a7022) | Moderate | [Site terms][scan-terms] |
| `lsreal-post-trade-track.com` | Israel Post | 2026-02-01 | [ScanMySMS](https://www.scanmysms.com/en/sites/18ff5a27-39fe-4a88-bffc-01203b7fc3a6) | Moderate | [Site terms][scan-terms] |
| `israekuost.vip` | Israel Post | 2026-02-02 | [ScanMySMS](https://www.scanmysms.com/en/sites/0404cddc-e9e4-4d05-8f9b-92b983965efa) | Moderate | [Site terms][scan-terms] |
| `israevdost.xyz` | Israel Post | 2026-02-04 | [ScanMySMS](https://www.scanmysms.com/en/sites/98b7b47b-6127-4810-abc7-4ca2da8e1ff4) | Moderate | [Site terms][scan-terms] |
| `isrzrhpost.top` | Israel Post | 2026-02-07 | [ScanMySMS](https://www.scanmysms.com/he/sites/96f5d3d5-05ab-4c74-9af5-1b9fa85922c8) | Moderate | [Site terms][scan-terms] |
| `israel-post.top` | Israel Post | 2026-03-04 | [ScanMySMS](https://www.scanmysms.com/en/sites/8f558a2f-f30e-4f76-9753-7478dee3a5e4) | Moderate | [Site terms][scan-terms] |
| `isrzeqdgst.cam` | Israel Post | 2026-03-12 | [ScanMySMS](https://www.scanmysms.com/en/sites/b2a5b1e0-b923-4bdf-8426-20b514aae128) | Moderate | [Site terms][scan-terms] |
| `isrvelkopt.cam` | Israel Post | 2026-03-25 | [ScanMySMS](https://www.scanmysms.com/he/sites/3c40d1a9-ab70-4fa3-9a72-9fcc691b806a) | Moderate | [Site terms][scan-terms] |
| `isgazlrdsi.cam` | Israel Post | 2026-03-26 | [ScanMySMS](https://www.scanmysms.com/en/sites/a16fc019-c328-44a3-a035-0c710c523850) | Moderate | [Site terms][scan-terms] |
| `track-lsrael-post-2026.com` | Israel Post | 2026-04-21 | [ScanMySMS](https://www.scanmysms.com/en/sites/84128b4e-8d95-46e6-8ba4-6981758bf77f) | Moderate | [Site terms][scan-terms] |
| `paycoil.co` | Israel Post | 2026-08-17 | [ScanMySMS](https://www.scanmysms.com/he/sites/a6e5ba87-f82d-46d4-9359-08c3f94e694a) | Moderate | [Site terms][scan-terms] |
| `kvish66.com` | Highway 6 | 2026-02-17 | [ScanMySMS](https://www.scanmysms.com/en/sites/d304c861-4232-4ed7-b928-55470ebc0f60) | Moderate | [Site terms][scan-terms] |
| `kveich6.000-il.com` | Highway 6 | 2026-04-11 | [ScanMySMS](https://www.scanmysms.com/en/sites/62405f7e-050b-4313-a8b0-382e1a7504a4) | Moderate | [Site terms][scan-terms] |
| `kivesh6.001-il.com` | Highway 6 | 2026-04-13 | [ScanMySMS](https://www.scanmysms.com/en/sites/4f8c9828-bafe-498a-b61a-493ce9a3dc57) | Moderate | [Site terms][scan-terms] |
| `pango-support.replit.app` | Pango | 2026-03-24 | [ScanMySMS](https://www.scanmysms.com/he/sites/3ce3c35f-d7ae-472e-94ac-561b7f223252) | Moderate | [Site terms][scan-terms] |
| `ieumi.online` | Bank Leumi | 2026-02-17 | [ScanMySMS](https://www.scanmysms.com/en/sites/500ec6ad-56d5-4f58-80f2-898ddfc8f7e3) | Moderate | [Site terms][scan-terms] |
| `b2l-btlservices.com` | Bituah Leumi (National Insurance) | 2025-09-25 | [ScanMySMS](https://www.scanmysms.com/en/sites/f6a7d946-316a-49d9-be49-1d8989c3dc17) | Moderate | [Site terms][scan-terms] |
| `max-il.com` | MAX | 2026-03-10 | [ScanMySMS](https://www.scanmysms.com/en/sites/a0a1596a-7264-4974-96d2-4567f306593a) (redirect), [Gridinsoft](https://gridinsoft.com/online-virus-scanner/url/max_il-com) | Moderate | [Site terms][scan-terms], None stated (Gridinsoft) |
| `golf-il.shop` | GOLF | 2025-08-28 | [Israel National Cyber Directorate](https://t.me/s/Israel_Cyber/240) | High | None stated |
| `telegdsxlh.monster` | Telegram | 2025-08-31 | [Israel National Cyber Directorate](https://t.me/s/Israel_Cyber/241) | High | None stated |
| `luhop.cn` | EL AL | 2025-12-01 | [Israel National Cyber Directorate and EL AL](https://t.me/s/Israel_Cyber/280) | High | None stated |
| `cyber-incd.com` | National cyber protection notice (email) | 2025-09-30 | [CERT-IL 1926 (PDF)](https://www.gov.il/BlobFolder/reports/alert_1926/he/ALERT-CERT-IL-W-1926.pdf) | High | TLP:CLEAR |
| `doc-taxes-govil.org` | Israel Tax Authority (email) | 2026-11-03 | [Cato CTRL][cato] | High | None stated |
| `document-govil.com` | Israel Tax Authority (email) | 2026-11-03 | [Cato CTRL][cato] | High | None stated |
| `doc26-govil.org` | Israel Tax Authority (email) | 2026-11-03 | [Cato CTRL][cato] | High | None stated |
| `document-govil.online` | Israel Tax Authority (email) | 2026-11-03 | [Cato CTRL][cato] | High | None stated |

[scan-terms]: https://scanmysms.com/en/terms-conditions
[cato]: https://www.catonetworks.com/blog/cato-ctrl-research-suspected-iranian-muddywater-activity-using-israel-tax-authority-lures-simplehelp/

When adding a host, verify the exact spelling and impersonated service in the
report. For redirects, record the specific phishing host and leave shared
shorteners such as `did.li` and `bit.ly` out of the list. The offline filter
does not follow redirects. It also matches subdomains, so listing a shared
parent such as `replit.app` would block unrelated sites.

## Integration

`lib/sms/background.dart` loads both Flutter assets once, constructs
`RulesSmsFilter.fromJson(rulesJson, blocklistJson, organisations: ...)`, then signals that the
background engine is ready. The synchronous `SmsFilter` interface is unchanged.

## Run from the repository root

```sh
flutter pub get
flutter test test/filter test/sms
dart tool/evaluate_filter.dart
```

F1's synthetic positive and safe cases live in `test/data/sprint0_rule_examples.json`.
F2's real-message collection lives in `test/data/sms_dataset.json`.
The evaluator reports block rate, false blocks and missed IDs, and warns
when the set cannot verify Sprint 0 accuracy.
It does not print message bodies. An alternate dataset can be passed as an argument.

Before declaring the issue done, collect and review 20 real scam + 20 real safe
messages, catch at least 18 scams and pass all 20 safe messages. F3 still needs
emulator/real-phone evidence of no leaks and >=95% decisions within 1 second.

## Optional incoming link reputation

The [hostname check](https://github.com/scamurai/scamurai/issues/130)
uses the team's HTTPS service for incoming SMS. To enable it, build Android
with the service URL:

```sh
flutter build apk --debug --dart-define=REPUTATION_ENDPOINT=https://<worker>.<team-subdomain>.workers.dev
```

With no endpoint configured, builds retain the offline rules. With a service
configured, existing local blocks and saved-contact decisions take precedence.
For other messages with links, the phone checks up to four distinct hostnames
concurrently within one 650 ms budget. Each `POST /check` carries only a
hostname, e.g. `{"hostname":"pay.example.com"}`. Paths, queries, fragments,
credentials, IP addresses and local-network names stay on the phone.

The reputation check flags non-ASCII hostnames and Punycode labels
(`xn--`) as `suspicious` before making any requests. Paths, queries and
fragments can contain any language. A filename such as `gov.il/מסמך.pdf`
does not count as a second hostname. For an app link such as
`whatsapp://send?text=https://example.com/מסמך`, the phone checks only
`example.com`. A URL inside a web page's query stays private.

The online check keeps ordinary email addresses such as
`dana.cohen+work@example.com` and `mailto:dana.cohen@example.com` private.
It expects a simple name, an adjacent `@` and a complete domain. A handle
such as `@dan.cohen` also stays private.

A dotted name inside a more unusual address, quotation or comment can
hide a link. For example, `dana.cohen#work@example.com` could link to
`dana.cohen`, and `OK (secure-pay.example/login) @support` contains a
link before a handle. The phone keeps that text local and holds the
message as suspicious. This also affects addresses with spaces such as
`dana.cohen @ example.com`. A separate trusted link cannot clear these
messages or earn them a “Checked” label.

A website can also be written right after an `@`, as in
`info@secure-pay.example/login` or `@secure-pay.example:8443`. An email
address has no path, query, fragment or port, so the offline rules hold such
a message from an unknown sender, and nothing about the address is sent. An
`@` inside a web address, such as `www.example.com/@dana.cohen/video`, does
not count.

The phone still checks separate web links and sends only the website name for
a clear link such as
`https://example.com/login@il.co` or `www.example.com/pay?email=a@b.com`.
The default offline build skips the reputation check.

A dot alone can join two words or introduce a file extension. The phone
allows ordinary text such as `החשבונית מוכנה.Partner`, `קבלה.docx` and
`הזינו את ה-OTP.אל תשתפו`. Hebrew or Arabic prefixes on English words
are common in ordinary messages.
For a bare non-ASCII name, the filter looks for a common website ending
(such as `.com` or `.il`), an international ending, Punycode, an extra
label before a Latin ending, or Latin letters mixed with Cyrillic or
Greek in one label (`pay.сom`, `pαy.shop`). It also holds names like
`bücher.example` locally to avoid looking up just `cher.example`.
An uncommon ending alone can therefore be ambiguous. A scheme, `www.`,
a numeric port or navigation makes the address explicit, so
`https://מוכנה.Partner` and `מוכנה.Partner/x` are still held locally.

If punctuation in a path, query or fragment could introduce a second link,
the phone keeps that text private and treats the message as suspicious.
For example, `https://www.gov.il/info,https://club.example/visit` sends
only `www.gov.il`, and trust in the first host cannot clear the message.

The reputation check treats a bare website as HTTPS. It checks the hostname
even for `http://`, a nonstandard port such as `:8443`, or a shared site or
shortener. A malicious answer wins in every case. A safe answer alone only
clears HTTPS on port 443, with every link verified. Unknown or unavailable
hosts, extra hosts beyond the limit, and shared sites count as suspicious.
The reputation check uses the personal trusted list's exclusions for shared
sites and shorteners, including their subdomains.

The incoming SMS handler then applies the bundled and personal trusted
website lists. If the local rules passed and the reputation check returned
`suspicious`, the handler can still deliver a message when it recognises all
links and trusts every hostname. This fallback checks hosts regardless of
scheme or port. For example, `http://www.gov.il/visit` and
`https://www.gov.il:8443/visit` can both pass. An untrusted host does not
get this exception. Neither an offline block nor a `malicious` answer can be
overridden. Strict mode still checks the sender before delivery.

The Checked label requires `hasOnlyCheckableLinks` in `whitelist.dart` and
a safe server result for every link. Trusting a website locally can allow
delivery when the server does not answer, but it cannot earn that label.

Setup cleanup keeps its previous offline rules. It skips the checks for
international hostnames, websites after an `@` and organisations.

### Android verification

On an isolated emulator with SafeSMS installed and holding the SMS role, run
the synthetic transport fixture. Keep it separate from accuracy evaluation.

```sh
dart tool/device_test.dart send --app-closed --dataset test/data/reputation_device_cases.json
dart tool/device_test.dart check --fail-on-leak --require-timing --require-verdicts
```

The timing starts in the native SMS receiver and includes the filter, the
network and the final store/notification path. For an unavailable-server
check, build against an unused HTTPS endpoint, send an unrated link and verify
the record is `suspicious` in the debug hidden-store dump and absent from the
inbox and notifications.
