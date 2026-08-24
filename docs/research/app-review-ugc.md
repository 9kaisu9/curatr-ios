# App Review and user photos on a public Share Link

**Ticket:** #23 — What does App Review require of Stelli, given that user-uploaded photos are reachable from a public URL?
**Date:** 2026-08-24
**Status:** Research complete. The recommendation below is a proposal, not yet an ADR.

Every factual claim below links to the source that owns it (the App Store Review Guidelines,
Apple developer and App Store Connect documentation, Apple's privacy documentation, the US
Copyright Office, and UK legislation). Where the answer depends on how App Review *behaves*
rather than on a published rule, it is marked **[practice, not rule]**. Anything I could not
confirm from a high-trust source is listed under
[What I could not verify](#what-i-could-not-verify) rather than being stated as fact.

All guideline citations point at one page —
[the App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) —
because that is where every one of them lives. Guideline numbers are quoted only where I read
the text.

---

## Summary

The finding in one line: **Guideline 1.2 applies, and the "no feed, no discovery" argument is
not a defence Apple has written down anywhere — but the compliant implementation is small,
and the expensive-sounding part (pre-publication image scanning) is not what the guideline
actually asks for.**

Three things decide it:

1. **The guideline's own text has no discovery carve-out.** It says *"apps with user-generated
   content or social networking services must include"* four things. It does not say "apps with
   feeds", and it names no threshold of audience size. There is no sentence anywhere in the
   guidelines that exempts private, unlisted, or link-only sharing.
2. **The argument that the web page is "outside the app" collapses on Stelli's own scope.**
   v1 also ships **named grants** with edit **Permission**
   ([Map: Stelli v1](https://github.com/9kaisu9/stelli-ios/issues/1)). That means another
   **Account**'s photos render *inside* the app, on the owner's screen. Even a reviewer who
   never opens a Share Link is looking at user-generated content in the binary.
3. **"A method for filtering objectionable material" is the only bullet with real cost, and it
   is the one Apple has left undefined.** No Apple document says it means automated scanning.
   US law is explicit in the opposite direction: the federal reporting statute states that
   nothing in it requires a provider to *"affirmatively search, screen, or scan for"* such
   material ([18 U.S.C. § 2258A(f)](https://www.law.cornell.edu/uscode/text/18/2258A)).

**Verdict: yes, this forces work into v1.** The minimum is roughly **3–4 developer-days** at
this project's 2–3 hours/day, most of it plumbing you would want anyway. Money cost is
approximately zero at v1 scale; if you choose to add automated image scanning it is
**$1.00–$1.50 per 1,000 photos**
([Amazon Rekognition pricing](https://aws.amazon.com/rekognition/pricing/),
[Cloud Vision pricing](https://cloud.google.com/vision/pricing)), with free tiers that cover a
launch.

The single piece of *new* information that changes the plan: **the Share Link page needs to
accept a POST.** #6 specified it as "one Edge Function returning server-rendered HTML, no
JavaScript, no framework". A report form is an HTML `<form method="post">` — it needs no
JavaScript, but it does mean that Edge Function is no longer read-only. Cheap to design in
now, annoying to retrofit.

---

## Vocabulary primer

The reader has not shipped an iOS app. These are the terms the rest of the document leans on.

| Term | What it actually means |
| --- | --- |
| **App Review** | A human at Apple installs your app before it goes on sale and checks it against the guidelines. *"On average, 90% of submissions are reviewed in less than 24 hours"* ([App Review](https://developer.apple.com/distribute/app-review/)). Every update goes through it again. |
| **App Store Review Guidelines** | The published rulebook. One web page, five sections: Safety, Performance, Business, Design, Legal. Guideline "1.2" means section 1 (Safety), rule 2. |
| **Rejection** | Not a ban. The reviewer sends a message naming the guideline you failed; you fix it and resubmit. Costs days, not the project. |
| **App Store Connect** | Apple's web dashboard where you upload builds and fill in metadata — description, screenshots, support URL, privacy answers, age rating. |
| **App Review Information** | A box in App Store Connect for notes to the reviewer: demo account, special instructions. Apple: *"If you don't include this information, the app review process may be delayed and your app may not pass review"* ([App Review](https://developer.apple.com/distribute/app-review/)). |
| **UGC** | User-generated content. Anything a user creates that another person can see. |
| **Privacy nutrition labels** | The "App Privacy" panel on your App Store listing. You fill in a questionnaire; Apple renders it as a summary of what data you collect. |
| **Age rating questionnaire** | A separate App Store Connect questionnaire that produces the 4+/9+/13+/16+/18+ badge and content descriptors. It has its *own* vocabulary, which — see below — is not the same as Guideline 1.2's. |
| **DSA** | The EU Digital Services Act. Relevant here twice: Apple makes you declare "trader" status to ship in the EU, and it places duties on anyone who hosts content for others. |

---

## 1. Does Guideline 1.2 apply?

### What the guideline actually says

Verbatim, from
[Guideline 1.2, User-Generated Content](https://developer.apple.com/app-store/review/guidelines/):

> Apps with user-generated content present particular challenges, ranging from intellectual
> property infringement to anonymous bullying. To prevent abuse, apps with user-generated
> content or social networking services must include:
>
> - A method for filtering objectionable material from being posted to the app
> - A mechanism to report offensive content and timely responses to concerns
> - The ability to block abusive users from the service
> - Published contact information so users can easily reach you

And the paragraph added in the [13 November 2025 revision](https://developer.apple.com/news/?id=ey6d8onl):

> It is your responsibility to remove content that violates this guideline, your terms of
> service, or your community standards. If we find such content, we will ask you to remove it,
> and provide a plan to improve your compliance with this guideline.

Read the trigger clause closely: **"apps with user-generated content *or* social networking
services"**. The "or" is doing the work. Social networking is one way to qualify; simply having
user-generated content is the other, and it is unqualified. Nothing in the text mentions feeds,
directories, search, discovery, follower counts, or audience size.

Stelli plainly has user-generated content: an **Entry** carries a **Name**, a **Main Photo**, a
**Rating** and **Field** values, all typed or spoken by a person, and a **Share Link** makes
them viewable by someone who is not the author
([`CONTEXT.md`](../../CONTEXT.md)).

**So: yes, on the plain text of the rule, Guideline 1.2 applies.** I found no exemption clause
to argue from.

### But Apple *does* draw a discovery line — just not here

This is the most interesting thing I found, and it is easy to misread, so be careful with it.

Apple's **age rating questionnaire** — a different document, governing the age badge, not
Guideline 1.2 compliance — defines two separate capabilities
([Age ratings values and definitions](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions/)):

> **User-Generated Content** — "Includes the broad distribution of content created by users as
> a component of the app's intended user experience. May include: broadly distributed videos,
> photos, text, and/or audio created by users of the app."

> **Social Media** — "Redistribution, amplification, or interaction with user-generated content
> through a social feed or similar discovery method that visibly spreads content to many users.
> May include: users reposting, liking, commenting, reacting, or making user-generated content
> more visible through a social feed, community, search, or other sharing and discovery tools."

That second definition is exactly the distinction #23 hoped for — "a social feed or similar
discovery method" — and Stelli does not meet it. Apple added these questions on
[9 July 2026](https://developer.apple.com/news/?id=tlur8uvi), and apps that do meet the Social
Media definition get a new content descriptor on their product page.

**The trap:** these definitions govern the *rating*, not the *rules*. There is no cross-reference
from Guideline 1.2 to the age rating vocabulary, and the guideline does not use the phrase
"broad distribution". Reading the age-rating definition back into Guideline 1.2 is an inference,
not a rule — and the inference cuts the wrong way anyway, because the age-rating **User-Generated
Content** descriptor itself turns on "broad distribution", which a creator posting a QR code to
their audience is squarely doing. That creator case is the exact scenario **Share Link** exists
to serve ([`CONTEXT.md`](../../CONTEXT.md)).

**Practical read:** answer the age rating questionnaire honestly — Stelli has User-Generated
Content, and does **not** have Social Media capabilities — and treat Guideline 1.2 as applying
in full regardless.

### The knock-out argument: named grants put UGC inside the app

Even setting the web page aside entirely: v1 ships *"named edit grants"* alongside the Share
Link, and this was explicitly costed and accepted
([Map: Stelli v1](https://github.com/9kaisu9/stelli-ios/issues/1)). An **Account** with edit
**Permission** adds **Entries**, with photos, to a **List** the owner opens in the app.

That is one user's uploaded image displayed to another user inside the binary — the textbook
Guideline 1.2 fact pattern, with no web page and no argument about surfaces. Whatever you
conclude about the Share Link page, this alone is sufficient.

### What I did *not* find

There is no published Apple statement that private, unlisted, or invitation-only sharing is
exempt from Guideline 1.2. I searched the guidelines for every occurrence of *moderation*,
*report*, *block* and *flag*; the only places any of them appear are Guideline 1.2 itself,
Guideline 1.2.1 (creator content, *"a great opportunity if properly moderated"*), Guideline
4.7.1, and Guideline 5.1.2(i) (reporting inappropriate ads). None of them qualifies the trigger
by audience size.

**[practice, not rule]** Apps that share only via unguessable links do exist on the App Store
and clearly are not all running image classifiers. But I could not find a first-party source
establishing how App Review treats them, and an absence of visible enforcement is not a written
exemption. Do not plan on it.

---

## 2. Does the reviewer-facing surface change the answer?

Short answer: **no, and Guideline 4.7 is the reason to stop hoping it does.**

The intuition behind the question is reasonable: a reviewer installs the app, taps around, and
the Share Link page lives on the open web where Apple has no jurisdiction. Two things cut
against it.

**First, Apple extends the identical duties to software that is not in the binary.** Guideline
4.7 covers *"software that is not embedded in the binary, specifically HTML5 and JavaScript mini
apps and mini games, streaming games, chatbots, and plug-ins"*, and 4.7.1 requires that such
software:

> include a method for filtering objectionable material, a mechanism to report content and
> timely responses to concerns, and the ability to block abusive users

That is Guideline 1.2's list, word for word, applied to content the reviewer cannot see inside
the app. Guideline 4.7 does not cover Stelli — a server-rendered read-only HTML page you reach
by URL is not a mini app offered *in* the app — but it demonstrates the principle plainly:
Apple's position is *"You are responsible for all such software offered in your app"*, and
"it is served from my server, not my binary" has never been the exemption people want it to be.

**Second, the guidelines' opening states the scope in general terms:** *"You are responsible for
making sure everything in your app complies with these guidelines, including ad networks,
analytics services, and third-party SDKs"*
([Introduction](https://developer.apple.com/app-store/review/guidelines/)).

**Third, the reviewer will very likely see the page anyway.** Guideline 2.1(a) requires
submissions to be *"final versions with all necessary metadata and fully functional URLs
included"*, and Apple's App Review page tells you to supply notes, a demo account and
credentials for anything hard to reach. Sharing is Stelli's headline feature; a reviewer
testing it will generate a Share Link and open it. Planning on the page being invisible to
review is planning on the reviewer not testing your marquee feature.

**[practice, not rule]** Whether a reviewer would *require* the report control to be on the web
page itself, versus accepting it only in the app, is not written down anywhere I could find.
Putting it in both places removes the question, and on the web page it costs a `<form>`.

---

## 3. The minimum compliant implementation

Mapping each of the four bullets onto Stelli. Costs are in developer-days at this project's
2–3 hours/day, for someone learning Swift as they go — treat them as order-of-magnitude.

### 3a. "A method for filtering objectionable material from being posted to the app"

This is the bullet that could mean anything from a checkbox to a machine-learning pipeline.
What is actually established:

- **Apple does not define it.** The four words "a method for filtering" are the whole of it.
  No Apple document I found specifies automated scanning, human review, keyword lists, or a
  response-time target.
- **The literal wording is about *posting*, not display** — "filtering objectionable material
  *from being posted to the app*" — which reads as a control at the point of upload rather than
  a moderation queue after the fact.
- **No US legal obligation to scan.** [18 U.S.C. § 2258A](https://www.law.cornell.edu/uscode/text/18/2258A)
  obliges a provider to report apparent child sexual exploitation material to NCMEC's CyberTipline
  *"as soon as reasonably possible after obtaining actual knowledge"*, with substantial fines for
  knowing failure — but subsection (f) states that nothing in the section requires a provider to
  *"monitor any user, subscriber, or customer"* or to *"affirmatively search, screen, or scan for"*
  such content. The duty is triggered by knowledge, not by a duty to look.

So the cheap end is defensible and the expensive end is optional:

| Option | What it is | Cost |
| --- | --- | --- |
| **Terms of use + takedown** (minimum) | An acceptance step that forbids objectionable content, plus your ability to delete an **Entry**, a **List**, or an **Account** on report. | ~0.5 day, plus writing the terms |
| **Automated image scan on upload** (belt and braces) | Call an off-the-shelf classifier when the photo lands in Supabase Storage; reject or quarantine on a hit. | ~1 day integration; **$1.00/1,000 images** ([Rekognition](https://aws.amazon.com/rekognition/pricing/)) or **$1.50/1,000** ([Cloud Vision](https://cloud.google.com/vision/pricing)), both with free tiers — Rekognition 1,000 images/month for 12 months, Vision 1,000 units/month permanently |

At v1 volumes the money is a rounding error. The real cost of the second row is the *decision
surface it creates*: what happens to a false positive, who reviews the quarantine, how a user
appeals. That is why it belongs in the "if a rejection asks for it" column, not the "build it
first" column.

**[practice, not rule]** Secondary write-ups of Guideline 1.2 rejections consistently claim
Apple expects reported content to be removed and the offending user ejected **within 24 hours**.
That number appears nowhere in the guideline text — it says only *"timely responses to
concerns"*. Treat 24 hours as a sensible internal target, not a published rule; see
[What I could not verify](#what-i-could-not-verify).

### 3b. "A mechanism to report offensive content"

Two surfaces, because Stelli has two ways a stranger's photo reaches a viewer.

**On the Share Link page.** A plain HTML form — no JavaScript, no framework, consistent with
#6's constraint:

```html
<form method="post" action="/s/{token}/report">
  <label for="reason">Report this list</label>
  <textarea id="reason" name="reason"></textarea>
  <button type="submit">Report</button>
</form>
```

The Edge Function gains a `POST` branch that writes a `report` row (token, optional
**Entry** id, reason, timestamp, requester IP) and returns a confirmation page. **This is the
finding that had to arrive before #14 is built** — the page is no longer purely read-only.
Rate-limit it, or the first bot to find the endpoint fills the table.

**In the app.** A "Report" affordance on an **Entry** you do not own — reachable from a **List**
shared to you by a named grant, and from an **Entry** you are viewing after **Importing**.

Cost: ~1 day for both, including the reports table and an alerting email.

### 3c. "The ability to block abusive users from the service"

Read literally this means *the operator* can remove abusive users. Stelli mostly has the
machinery already, and the gaps are small:

- **Owner revokes a named grant** — in scope for
  [#15](https://github.com/9kaisu9/stelli-ios/issues/15) already.
- **Owner regenerates the Share Link token**, which revokes it for everyone at once
  ([`CONTEXT.md`](../../CONTEXT.md)). Note the ordering trap in §4 below: regenerating the token
  does not revoke anything if the photos sit in a public Supabase Storage bucket.
- **Operator disables an Account and its Share Links.** Not currently anywhere on the map. This
  is the genuinely new item, and it is a database flag plus a check in the auth path and the
  Edge Function — perhaps half a day.

There is no obvious "block this user" gesture for a viewer, because a Share Link viewer has no
**Account** and nothing to block: the only party who can put content in front of them is the
List owner, and the viewer's remedy is to close the tab. **[practice, not rule]** Whether a
reviewer would accept that reasoning, or would look for a literal Block button, is not something
I can source. Documenting it in the App Review Information notes costs nothing and pre-empts
the question.

Cost: ~0.5 day for the operator kill-switch; the rest is already scheduled work.

### 3d. "Published contact information so users can easily reach you"

The cheapest bullet. Three vehicles, two of which you must supply anyway:

- **Support URL** in App Store Connect. Apple's guidance: *"People need to know how to reach you
  with questions and support issues. Your app and its Support URL should include an easy way to
  contact you"* ([Submitting](https://developer.apple.com/app-store/submitting/)). Note that the
  App Store Connect reference page does **not** list Support URL among strictly required
  properties ([Required, localizable, and editable properties](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties/)),
  but under Guideline 1.2 you need published contact information regardless.
- **Privacy policy.** Guideline 5.1.1(i): *"All apps must include a link to their privacy policy
  in the App Store Connect metadata field and within the app in an easily accessible manner."*
  Note "**and within the app**" — a link in App Store Connect alone does not satisfy it.
- **EU DSA trader status.** Separately mandatory to ship in the EU at all: Apple verifies and
  publishes a trader's address, phone number and email on the product page, and *"apps without
  trader status have been removed from the App Store in the European Union"* since 18 February
  2025 ([Manage EU DSA trader requirements](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)).
  If you distribute in the EU as an individual developer, an address you are willing to publish
  is a real, personal decision to make before launch — not a technical task.

Also put the same contact address in the footer of the Share Link page. Someone who receives a
link and has a complaint has never seen your App Store listing.

Cost: ~0.5 day including writing a privacy policy page and wiring an in-app link to it.

### 3e. Account deletion — adjacent, mandatory, and larger than it looks

Not part of Guideline 1.2, but it lands on the same code and is easy to miss. Since 30 June
2022 apps that support account creation must let users **initiate deletion of the account within
the app**, and the deletion must cover *"the entire account record, along with associated
personal data"* — Apple's page names *"user-generated content shared with others (photos, video,
text posts, reviews, etc.)"* explicitly, and says all users must be able to do this regardless
of location ([Offering account deletion in your app](https://developer.apple.com/support/offering-account-deletion-in-your-app/)).
Guideline 5.1.1(v) makes this a review criterion.

Stelli requires an **Account** to use the app at all
([#6](https://github.com/9kaisu9/stelli-ios/issues/6)), so this is unconditional. It collides
directly with two open questions: what deletion does to a **List** someone else has **Imported**
([#20](https://github.com/9kaisu9/stelli-ios/issues/20)), and the indefinite server-side
retention of **Voice Entry** transcripts
([#5](https://github.com/9kaisu9/stelli-ios/issues/5)). Apple does allow deletion to be manual
or slow *"if users are informed of the timeframe"* — so a "deleted within 30 days" promise is
compliant, an unclear one is not.

### 3f. Running total

| Item | Cost |
| --- | --- |
| Report form on the Share Link page (POST branch + reports table + email alert) | ~1 day |
| Report affordance in-app on **Entries** you do not own | included above |
| Operator kill-switch: disable an **Account**, kill its Share Links | ~0.5 day |
| Terms of use acceptance + published contact info + privacy policy page and in-app link | ~1 day |
| App Store Connect: privacy answers, age rating answers, review notes | ~0.5 day |
| **Guideline 1.2 total** | **~3 days** |
| Automated image scanning (optional, defer) | ~1 day + ~$1/1,000 images |
| Account deletion, in-app, cascading to shared content (Guideline 5.1.1(v), separate) | ~1–2 days |

---

## 4. Does hosting the images ourselves change our position?

Yes — but mostly outside App Review, and one item is a design decision you must make *before*
#21 is built.

### The design trap: a public Supabase bucket cannot be revoked

Supabase Storage buckets are public or private. A public bucket serves every object at a
predictable, permanent URL of the form
`https://[project_id].supabase.co/storage/v1/object/public/[bucket]/[asset-name]`, while assets
in a non-public bucket *"are not accessible via a public URL"* and are reached through a
time-limited signed URL from `createSignedUrl(path, expiresIn)`
([Serving assets](https://supabase.com/docs/guides/storage/serving/downloads)).

Consequence for Stelli: **if photos live in a public bucket, regenerating a Share Link token
revokes the page but not the pictures.** Anyone who kept an image URL keeps the image forever,
and the one revocation mechanism **Share Link** offers
([`CONTEXT.md`](../../CONTEXT.md)) is quietly a lie. The same hole defeats **Account** deletion:
you would be promising to remove content that is still served.

The fix is to keep the bucket private and have the Share Link Edge Function mint short-lived
signed URLs for the photos on each page render — the function is already rendering the HTML, so
it is a few lines, and it makes revocation, deletion and blocking all actually work. This
belongs in [#21](https://github.com/9kaisu9/stelli-ios/issues/21).

### Legal exposure that arrives with hosting, not with the App Store

None of the following is legal advice, and none of it is App Review. It is listed because
hosting other people's images from your own infrastructure is what triggers it, and because two
items are cheap enough to just do.

- **US: DMCA safe harbour requires a registered agent.** To claim the section 512 safe harbours,
  *"any service provider (within the meaning of 17 U.S.C. 512(k)(1)) seeking the safe harbor
  protections of section 512"* must designate an agent with the Copyright Office and publish the
  agent's contact information on its own website. The fee is *"$6 per designation, amendment, or
  resubmission"*, and a designation *"will expire and become invalid three years after it is
  registered"*
  ([DMCA Designated Agent Directory](https://www.copyright.gov/dmca-directory/),
  [FAQs](https://www.copyright.gov/dmca-directory/faq.html)). **$6 and an afternoon.** Do it.
- **US: CSAM reporting.** As above, [18 U.S.C. § 2258A](https://www.law.cornell.edu/uscode/text/18/2258A)
  creates a duty to report to NCMEC on actual knowledge, with no duty to scan. Practically this
  means: have a route by which a report reaches a human, and know what you would do with it.
  Your report form (§3b) is that route.
- **UK: the Online Safety Act 2023 defines a user-to-user service very broadly** — *"an internet
  service by means of which content that is generated directly on the service by a user of the
  service, or uploaded to or shared on the service by a user of the service, may be encountered
  by another user, or other users, of the service"*
  ([s.3](https://www.legislation.gov.uk/ukpga/2023/50/section/3)) — and it bites on services with
  *"links with the United Kingdom"*, which includes having *"a significant number of United
  Kingdom users"* or UK users as *"one of the target markets"*
  ([s.4](https://www.legislation.gov.uk/ukpga/2023/50/section/4)). Stelli matches the definition
  on its face. I did not establish which duties fall on a service of this size, nor whether any
  Schedule 1 exemption applies — see [What I could not verify](#what-i-could-not-verify).
- **EU: the Digital Services Act** places notice-and-action duties on hosting services and heavier
  duties on "online platforms", with *"small and micro-enterprises … exempted from some rules
  that might be more burdensome for them"*
  ([DSA questions and answers](https://digital-strategy.ec.europa.eu/en/faqs/digital-services-act-questions-and-answers)).
  The DSA trader declaration Apple already forces on you
  ([above](#3d-published-contact-information-so-users-can-easily-reach-you)) is a *different*
  obligation and does not discharge these. I could not render the Regulation's own text — see
  [What I could not verify](#what-i-could-not-verify).

The reassuring pattern: **every one of these wants the same artefact** — a way for a person to
tell you about bad content, and a way for you to remove it. Build §3b and §3c once and you have
answered Apple, the DMCA, the DSA's notice-and-action idea, and the OSA's reporting idea with the
same code.

### Cost of hosting, separately

Storage and egress are billed to you, not the uploader, and a Share Link that a creator posts
publicly is unbounded read traffic against images you pay to serve. That is a metering question
for [#7](https://github.com/9kaisu9/stelli-ios/issues/7) and
[#19](https://github.com/9kaisu9/stelli-ios/issues/19), not an App Review one, and the map
already flags it as the reason video is deferred
([Map: Stelli v1](https://github.com/9kaisu9/stelli-ios/issues/1)).

---

## 5. Privacy nutrition labels

### The rule that decides most of this

Apple defines **"collect"** narrowly: *"transmitting data off the device in a way that allows you
and/or your third-party partners to access it for a period longer than what is necessary to
service the transmitted request in real time"*
([App privacy details](https://developer.apple.com/app-store/app-privacy-details/)). Data
processed only on-device, or sent and immediately discarded, need not be disclosed.

There is an exception that lets you skip disclosure for optional, infrequent collection — but a
data type qualifies only if it meets **all** the criteria, including that *"collection occurs
only in infrequent cases that are not part of the app's primary functionality and are optional
for the user"*. Photos and **Voice Entry** are core Stelli features. **The exception does not
apply to anything Stelli collects.**

### What Stelli must declare

| Apple data type | Stelli's case | Declare? |
| --- | --- | --- |
| **User Content → Photos or Videos** — *"The user's photos or videos"* | **Main Photo** and Media **Field** photos, uploaded to Supabase Storage | **Yes**, linked to the user (they hang off an **Account**) |
| **User Content → Audio Data** — *"The user's voice or sound recordings"* | **Voice Entry** transcribes on-device with `SpeechTranscriber` and **discards the audio**; only the transcript leaves the phone ([#5](https://github.com/9kaisu9/stelli-ios/issues/5)) | **No** — the audio is never transmitted off the device, so it is not "collected" under Apple's definition. Say so in your privacy policy; it is a genuine selling point. |
| **User Content → Other User Content** | The **Voice Entry** transcript, retained server-side indefinitely; **Entry** names, **Field** values, **Schema** definitions | **Yes**, linked to the user |
| **Contact Info → Email Address** | Sign-in ([#6](https://github.com/9kaisu9/stelli-ios/issues/6)) | **Yes**, linked |
| **Contact Info → Name** | Whatever the identity provider returns | **Yes** if you store it |
| **Identifiers → User ID** — *"account ID, assigned user ID …"* | The **Account** id | **Yes**, linked |
| **Purchases → Purchase History** | The subscription behind **Entitlement** | **Yes** if you store it server-side |
| **Diagnostics / Usage Data** | Depends on whether you add analytics or crash reporting | Declare whatever you actually add |

**Tracking** is a separate, narrower question: it means linking your data with third-party data
for targeted advertising, or sharing it with a data broker
([App privacy details](https://developer.apple.com/app-store/app-privacy-details/)). Stelli does
neither, so **no App Tracking Transparency prompt is needed** — provided you do not add an
advertising SDK.

### The transcript retention item is bigger than a checkbox

Guideline 5.1.1(i) requires the privacy policy to *"explain its data retention/deletion policies
and describe how a user can revoke consent and/or request deletion of the user's data"*.
"Indefinitely" is a retention policy you must state in words, and the map already lists
transcript deletion as unresolved and overlapping with
[#20](https://github.com/9kaisu9/stelli-ios/issues/20).

### The genuinely new one: third-party AI disclosure

The [13 November 2025 guidelines revision](https://developer.apple.com/news/?id=ey6d8onl)
amended Guideline 5.1.2(i) so that it now reads, in part:

> You must clearly disclose where personal data will be shared with third parties, including
> with third-party AI, and obtain explicit permission before doing so.

**Voice Entry** sends the user's transcript to a cloud LLM
([#5](https://github.com/9kaisu9/stelli-ios/issues/5); provider undecided,
[#18](https://github.com/9kaisu9/stelli-ios/issues/18)). Read plainly, that requires (a) naming
the third-party AI provider in the privacy policy, and (b) an **explicit permission** step
before the first transcript is sent — a consent screen, not a line of small print. This is not
speculative; it is the text of the current guideline, roughly nine months old, and it lands
squarely on Stelli's headline feature.

Cost: ~0.5 day for a first-use consent screen, plus a paragraph in the privacy policy. Add it
to [#18](https://github.com/9kaisu9/stelli-ios/issues/18)'s acceptance criteria so that the
provider choice and its disclosure land together.

---

## Recommendation

**Yes — this forces work into v1.** It does not force pre-publication image scanning, and it
does not force a moderation team.

### Build in v1 (~3 days, plus adjacents)

1. **Design the Share Link Edge Function to accept POST from the start** — one HTML `<form>`,
   no JavaScript, writing to a `report` table, rate-limited. This is the ordering-sensitive item
   and belongs in [#14](https://github.com/9kaisu9/stelli-ios/issues/14).
2. **Keep photos in a private Supabase bucket, served through short-lived signed URLs** minted by
   the Edge Function. Without this, revoking a Share Link and deleting an **Account** are both
   only partly true. Belongs in [#21](https://github.com/9kaisu9/stelli-ios/issues/21).
3. **A Report affordance in-app** on **Entries** you do not own, since named edit grants put
   other people's photos on your screen.
4. **An operator kill-switch** — disable an **Account**, kill its Share Links. Half a day, and
   it is what "block abusive users" means when you are the service.
5. **Terms of use with a prohibited-content clause, accepted at sign-up**, and a
   published contact address in three places: App Store Connect Support URL, the privacy policy,
   and the footer of the Share Link page.
6. **Privacy policy** linked in App Store Connect *and inside the app*, stating photo storage,
   indefinite transcript retention, the deletion route, and the named third-party AI provider.
7. **An explicit consent step before the first Voice Entry transcript is sent to a third-party
   AI**, per the amended Guideline 5.1.2(i).
8. **In-app Account deletion** that cascades to shared content, per Guideline 5.1.1(v).
   Independently mandatory; sequence with [#20](https://github.com/9kaisu9/stelli-ios/issues/20).
9. **$6 DMCA agent designation** with the US Copyright Office. Not a code change.

### Defer unless asked for

**Automated image scanning at upload.** ~1 day and ~$1 per 1,000 images if you ever want it, so
it is not a cost problem — but it is undefined by Apple, not required by US law, and it drags a
false-positive appeals process behind it. Keep the integration point in mind when building the
upload path in [#21](https://github.com/9kaisu9/stelli-ios/issues/21) so that adding it later is
a hook, not a refactor. If a Guideline 1.2 rejection ever names the filtering bullet, turn it on
and resubmit.

### Answer the questionnaires deliberately

Age rating: **User-Generated Content = yes**, **Social Media = no** — Stelli has no feed and no
discovery, which is exactly the distinction Apple's age-rating definition draws. Answer both
honestly; do not let the "no" on Social Media tempt you into treating Guideline 1.2 as optional.

### The thing to write down

Put a paragraph in the **App Review Information** notes explaining that a **List** is reachable
only by an unguessable token, that there is no directory or search across users, and where the
Report control lives on both surfaces. Reviewers work from what they can see in under a day;
handing them the model costs one paragraph and pre-empts the rejection where they cannot find
the report button.

---

## What I could not verify

Listed explicitly rather than guessed at.

1. **Whether App Review in practice distinguishes link-only sharing from feed-based sharing.**
   The guideline text does not, and I found no Apple statement either way. Everything in §1 is
   read off the published wording plus the age-rating definitions; none of it tells you what a
   given reviewer will do.
2. **The "respond to reports within 24 hours" figure.** Widely repeated in third-party guides to
   Guideline 1.2 rejections. It is *not* in the guideline, which says only *"timely responses to
   concerns"*. I could not find an Apple source for any number.
3. **What "a method for filtering objectionable material" concretely requires.** No Apple
   document defines it. The conclusion that terms-of-use plus takedown can satisfy it is an
   inference from the absence of a stated standard, not a quote. It is the most likely thing to
   be challenged in a rejection.
4. **Whether a reviewer requires the report control on the web page specifically.** Not written
   down. §3b's recommendation to put it in both places is a hedge, not a sourced requirement.
5. **Whether Support URL is a strictly required App Store Connect field.** The
   [required properties reference](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties/)
   does not mark it required, while Apple's submission guidance treats it as expected. Moot —
   Guideline 1.2 requires published contact information regardless.
6. **Guideline 5.6 (Developer Code of Conduct).** The guidelines page truncated before it in
   every fetch I made, so I have not read it. It is unlikely to change the answer but I did not
   confirm that.
7. **The Digital Services Act's own text.** Every attempt to fetch Regulation (EU) 2022/2065 from
   EUR-Lex returned an empty document. The DSA claims in §4 rest on the European Commission's
   [FAQ](https://digital-strategy.ec.europa.eu/en/faqs/digital-services-act-questions-and-answers),
   not on Articles 3, 16 and 19 themselves. Specifically **unverified**: the exact definition of
   "dissemination to the public" and whether a token-gated page falls inside it; the precise
   Article 16 notice-and-action obligations; and which obligations micro and small enterprises
   are exempt from.
8. **Which UK Online Safety Act duties apply at Stelli's size**, and whether any Schedule 1
   exemption is available. I verified only the s.3 definition and the s.4 UK-links test.
9. **Anything about how Apple treats AI-processed user content beyond the text of 5.1.2(i).**
   The requirement to obtain "explicit permission" before sharing personal data with third-party
   AI is quoted from the guideline and from Apple's own change note; what a compliant consent UI
   looks like is not documented anywhere I found.
10. **Any of this as legal advice.** §4 identifies statutes that exist and quotes them. It does
    not establish that Stelli is or is not in scope of any of them. Before shipping in the EU or
    UK, that is a question for a person qualified to answer it.

---

## Sources

**Apple — App Review**
- [App Store Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) — Introduction, 1.1, 1.2, 1.2.1, 2.1, 4.2, 4.7, 5.1.1, 5.1.2
- [App Review (process, timings, submission notes)](https://developer.apple.com/distribute/app-review/)
- [Submitting your apps](https://developer.apple.com/app-store/submitting/)
- [Updated App Review Guidelines now available, 13 November 2025](https://developer.apple.com/news/?id=ey6d8onl)
- [Offering account deletion in your app](https://developer.apple.com/support/offering-account-deletion-in-your-app/)

**Apple — App Store Connect**
- [Age ratings values and definitions](https://developer.apple.com/help/app-store-connect/reference/age-ratings-values-and-definitions/)
- [Age rating questionnaire now includes social media questions, 9 July 2026](https://developer.apple.com/news/?id=tlur8uvi)
- [Required, localizable, and editable properties](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties/)
- [Manage European Union Digital Services Act trader requirements](https://developer.apple.com/help/app-store-connect/manage-compliance-information/manage-european-union-digital-services-act-trader-requirements/)

**Apple — Privacy**
- [App privacy details on the App Store](https://developer.apple.com/app-store/app-privacy-details/)

**Supabase**
- [Storage: serving assets / signed URLs](https://supabase.com/docs/guides/storage/serving/downloads)
- [Storage: access control](https://supabase.com/docs/guides/storage/security/access-control)

**Law**
- [18 U.S.C. § 2258A — reporting requirements of providers](https://www.law.cornell.edu/uscode/text/18/2258A)
- [US Copyright Office — DMCA Designated Agent Directory](https://www.copyright.gov/dmca-directory/) · [FAQs](https://www.copyright.gov/dmca-directory/faq.html)
- [Online Safety Act 2023, s.3 (user-to-user service)](https://www.legislation.gov.uk/ukpga/2023/50/section/3) · [s.4 (links with the UK)](https://www.legislation.gov.uk/ukpga/2023/50/section/4)
- [European Commission — Digital Services Act: Questions and Answers](https://digital-strategy.ec.europa.eu/en/faqs/digital-services-act-questions-and-answers)

**Moderation pricing**
- [Amazon Rekognition pricing](https://aws.amazon.com/rekognition/pricing/)
- [Google Cloud Vision pricing](https://cloud.google.com/vision/pricing)
