# Stelli — Domain Glossary

The canonical vocabulary for this project. Use these terms exactly; avoid the listed synonyms.

## List

A user-created collection of **Entries**, governed by a **Schema**. The unit a user thinks in ("my restaurants list"). A List is owned by exactly one **Account**.

_Avoid:_ "collection", "category", "board".

## Schema

The set of **Fields** a user defines for a List, before adding Entries. Every **Entry** in a List is read through its List's Schema.

A Schema covers only what the user invents. An Entry's **Name**, **Main Photo** and **Rating** are not part of it — they belong to every Entry of every List, which is why the user is never asked to name them.

A Schema changes in place and has no versions. A change governs what can be entered next and never reaches backwards, so a List may hold Entries that today's Schema would not accept; they are shown as they were recorded, neither corrected nor flagged. Only the List's owner may change a Schema.

_Avoid:_ "template", "form", "structure"; "migration", "schema version" (changing a Schema is editing data, not restructuring).

## Field

One typed slot in a **Schema** — a name, a **Field Type**, and whether it is required. Field Types: Text, Number, Date, Boolean, Single-Select, Multi-Select, Media.

A Field's identity is independent of its name, so renaming one leaves every value it holds intact. A required Field must be filled before an **Entry** can be saved, whether the Entry is typed or spoken — including an Entry recorded before the Field was made required, which becomes complete the next time it is edited rather than being corrected in bulk.

A Field's **Field Type** is fixed once chosen, with a single exception: a Single-Select may become a Multi-Select. That direction is a widening, so no Entry can lose anything to it. The reverse is not permitted, and neither is any other change of Type — to change one, delete the Field and add another.

A **Number** Field may carry bounds. Bounds constrain what can be entered, never what is already stored: narrowing them leaves existing values untouched and still visible.

_Avoid:_ "attribute", "property", "column".

## Option

One of the fixed choices offered by a Single-Select or Multi-Select **Field**, defined when the **Schema** is built and picked from when an **Entry** is created.

An Option has an identity of its own, so renaming it changes what every Entry holding it displays. An Option in use is **retired** rather than deleted: it leaves the picker, so nothing new can select it, while Entries that already hold it keep showing it.

A retired Option can be brought back. If a live Option has taken its name in the meantime, the two are one label and become one Option — the restored Option absorbs it, and every Entry that held either shows the same thing afterwards. **Fields** do not merge this way: two Fields sharing a name may hold quite different things, so restoring one whose name is taken means renaming it first.

_Avoid:_ "choice", "tag", "value" (a value is what an Entry holds; the Option is what it points at).

## Entry

One record in a **List**: a **Name**, optionally a **Main Photo** and a **Rating**, plus a value for some or all of its Schema's **Fields**. The thing a user adds when they visit a restaurant.

Two Entries in the same List may share a Name — the same restaurant visited twice is two Entries.

_Avoid:_ "item", "record", "row".

## Name

The label of an **Entry** — "Route 66 Steakhouse". Every Entry has one and it is always required. It belongs to the Entry itself rather than to the **Schema**, so it exists in every List without anyone defining it.

_Avoid:_ "title", "label" as canonical terms; "name field" (it is not a **Field**).

## Main Photo

A single representative photo of an **Entry**, used wherever the Entry is shown in miniature. Always optional, and never required — a missing photo must never block an Entry from being recorded.

It belongs to the Entry, not to a **Field**, so an Entry can carry one without its **List** having a Media Field at all.

_Avoid:_ "thumbnail" (that is a rendering of it, not the thing), "cover image".

## Rating

The user's score for an **Entry**, from 0.0 to 10.0 to one decimal place. Zero is a real rating; an Entry with no opinion recorded is simply unrated, which is a distinct state.

The scale is the same everywhere — it is not configurable per **List**, so ratings compare directly across Lists and read unambiguously to a stranger following a **Share Link**. A List either uses Ratings or does not, and one that does may additionally require one on every Entry. Both are changeable later, and both follow the rule a **Schema** change follows: turning Ratings off hides them without discarding them, and requiring them leaves Entries already recorded unrated exactly as they are.

Like **Name** and **Main Photo**, a Rating belongs to the Entry rather than the **Schema**. A user who wants to score something uses the Rating, never a Number **Field**.

_Avoid:_ "score", "stars", "review".

## Voice Entry

Creating an **Entry** from a spoken recording: the recording is transcribed and its content mapped onto the active List's **Schema**, *proposing* a value for each Field it can fill. The proposal is always confirmed by the user before it becomes an **Entry** — Voice Entry never writes silently, and any required Field the speech left empty must be filled, by typing or by re-recording, before the Entry can be saved. It only creates Entries; it never updates an existing one. Stelli's core differentiator, and a metered (paid) feature.

_Avoid:_ "voice memo" (that's the raw recording), "dictation" (implies literal transcription into one field), "automatically" (there is always a confirmation step).

## Sharing

Making a **List** accessible to people other than its owner. One mechanism with two independent dials, which can be combined on the same List:

- a **Share Link**, granting view **Permission** to anyone holding it;
- **named grants** of a Permission to specific **Accounts**.

_Avoid:_ naming the two dials as separate features — they are one capability. See the note on retired terms below.

## Share Link

A URL, also renderable as a QR code, granting **view** **Permission** on a **List** to whoever holds it. It carries an unguessable token rather than the List's identifier, so Lists cannot be discovered by guessing. Regenerating the token is the only way to revoke a Share Link, and revokes it for everyone at once.

A Share Link resolves to a web page, so a recipient needs neither the Stelli app nor an **Account** to view the List. This is what serves the creator/influencer case.

_Avoid:_ "public link" (a List with no Share Link is not private-by-exception, it is simply unshared), "invite" (that's a named grant).

## Permission

What a given party may do with a **List**:

- **view** — read its **Entries**, and **Import** it.
- **edit** — everything view allows, plus adding and changing Entries.

The owner always holds both, and is additionally the only party who may change the **Schema**, manage Sharing, or delete the List. A Permission is held either by a named grant to an **Account**, or by holding the **Share Link** (which always grants view).

_Avoid:_ "role", "access level".

## Importing

Taking a **List** you can view and creating an independent copy under your own **Account**. The copy has no ongoing link to the original; edits to either do not affect the other.

_Avoid:_ "subscribing", "following" — both imply a live link, which Importing does not create.

## Account

A Stelli user identity. Owns **Lists**, holds an **Entitlement**, and is the subject of **Permission** grants.

_Avoid:_ "user" when you mean the identity record; "profile".

## Entitlement

What an **Account** is currently allowed to do: how many **Voice Entries** it may make this month, how many **Entries** it may hold, and whether a subscription is active. Authoritative on the server, never on the device.

Voice Entry is the one thing a subscription buys. An Account without one has no monthly allowance at all — only its **Trial Grant**. There is no limit on how many **Lists** an Account may create; the Entry ceiling exists to bound stored photos, not to sell anything, and is set high enough that ordinary use never meets it.

An Entitlement's numbers belong to the Entitlement itself rather than to any released version of the app, so what an Account is allowed can change without it being told to update.

_Avoid:_ "subscription" (that's the payment relationship), "tier", "plan", "quota" as a synonym for the whole thing (a quota is one dimension of an Entitlement).

## Trial Grant

A fixed number of **Voice Entries** given once to a new **Account**, so that someone can use the feature before deciding whether to pay for it. It is granted on sign-up, never refreshes, and is gone once spent.

It is not a monthly allowance and does not behave like one: an Account holding only a Trial Grant is not on a smaller plan, it is on no plan.

_Avoid:_ "free tier" (an Account without a subscription still has one — the Trial Grant is a one-off inside it), "trial" alone (that implies a period of time; this is a count), "credits".

## Report

A claim, submitted by someone who can see an **Entry** or a **List**, that its content breaches Stelli's terms. It carries a category and the reporter's account of the problem.

Anyone who can see the content may submit one — including the holder of a **Share Link**, who has no **Account**, and the owner of a **List** about an Entry someone else authored in it. A Report is never shown to the party it concerns, so reporting carries no risk of retaliation.

Reporting is distinct from the remedy: a List owner who deletes an offending Entry has cleaned up their List, but has not told Stelli there is a person to deal with.

Copyright claims are not Reports — they go to the published designated agent, because a valid claim must carry things a Report does not collect.

_Avoid:_ "flag" (that is a state on content, not an act by a person), "complaint", "takedown" (that is a remedy, not a claim).

## Quarantine

A state an **Account** is placed in when a **Report** against it is upheld. It may still read the **Lists** it owns; it may not add or change **Entries**, Share anything, or grant **Permission**. Every **Share Link** on the Lists it owns stops resolving, and named grants that others hold on those Lists stop working — Quarantine stops the Account's content reaching anyone, whoever else could see it.

Quarantine is reversible and is not deletion: the Account keeps everything it had, and is told which category of Report caused it, never the Report's text. **Entries** it authored inside other people's Lists are untouched, since those sit in a List someone else owns.

_Avoid:_ "ban", "suspend" (both imply permanence), "block" (everywhere else that means one user blocking another, which Stelli does not have), "disable".

---

## Retired terms

**Publishing** and **Co-editing** were once separate canonical terms — one-way distribution to an audience, and multi-way editing by several Accounts. They were held apart because the word "sharing" hid a large difference in cost and semantics between them.

That difference no longer exists. Both turned out to be the same read path and the same write path, differing only in who is permitted to do what. They are therefore retired in favour of **Sharing** plus **Permission**: what was Publishing is a **Share Link**, and what was Co-editing is a **named grant** with **edit** Permission.

**Number Range** was the original name of the **Field Type** now called **Number**. The old name asserted that every numeric Field is bounded, which is false of price, calories and distance — bounds are optional configuration, not part of the type's identity. A **Rating** is not a Number and never was.

Expect to meet all three words in older issues and research notes. They mean the above.
