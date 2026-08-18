# Stelli — Domain Glossary

The canonical vocabulary for this project. Use these terms exactly; avoid the listed synonyms.

## List

A user-created collection of **Entries**, governed by a **Schema**. The unit a user thinks in ("my restaurants list"). A List is owned by exactly one **Account**.

_Avoid:_ "collection", "category", "board".

## Schema

The set of **Fields** a user defines for a List, before adding Entries. Every Entry in a List conforms to its List's Schema.

_Avoid:_ "template", "form", "structure".

## Field

One typed slot in a **Schema** — a name plus a **Field Type**. Field Types: Text, Number Range, Date, Boolean, Single-Select, Multi-Select, Media, Location.

_Avoid:_ "attribute", "property", "column".

## Entry

One record in a **List**, holding a value for some or all of its Schema's **Fields**. The thing a user adds when they visit a restaurant.

_Avoid:_ "item", "record", "row".

## Voice Entry

Creating an **Entry** from a spoken recording: the recording is transcribed and its content mapped onto the active List's **Schema**, *proposing* a value for each Field it can fill. The proposal is always confirmed by the user before it becomes an **Entry** — Voice Entry never writes silently. It only creates Entries; it never updates an existing one. Stelli's core differentiator, and a metered (paid) feature.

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

What an **Account** is currently allowed to do — which quotas apply (Voice Entry usage, List count, Entry count) and whether a subscription is active. Authoritative on the server, never on the device.

_Avoid:_ "subscription" (that's the payment relationship), "tier", "plan".

---

## Retired terms

**Publishing** and **Co-editing** were once separate canonical terms — one-way distribution to an audience, and multi-way editing by several Accounts. They were held apart because the word "sharing" hid a large difference in cost and semantics between them.

That difference no longer exists. Both turned out to be the same read path and the same write path, differing only in who is permitted to do what. They are therefore retired in favour of **Sharing** plus **Permission**: what was Publishing is a **Share Link**, and what was Co-editing is a **named grant** with **edit** Permission.

Expect to meet both words in older issues and research notes. They mean the above.
