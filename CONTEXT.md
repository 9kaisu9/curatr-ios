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

## Publishing

Making a **List** available to other people to view, or to **Import**. One-way distribution — the audience does not modify the publisher's List. Serves the creator/influencer use case.

_Avoid:_ "sharing" — see the note below.

## Importing

Taking a **published** List and creating an independent copy under your own **Account**. The copy has no ongoing link to the original; edits to either do not affect the other.

_Avoid:_ "subscribing", "following" — both imply a live link, which Importing does not create.

## Co-editing

Two or more **Accounts** editing the *same* **List**, with changes converging across devices. Distinct from **Publishing** in both direction and cost: Publishing is one-way and read-only, Co-editing is multi-way and mutating.

_Avoid:_ "sharing", "collaboration" as a bare term.

> **On the word "sharing":** it was originally used for both Publishing and Co-editing, which hid a large difference in cost and semantics. It is not a canonical term — always say which one you mean.

## Account

A Stelli user identity. Owns **Lists**, holds an **Entitlement**, and is the subject of **Publishing** and **Co-editing** permissions.

_Avoid:_ "user" when you mean the identity record; "profile".

## Entitlement

What an **Account** is currently allowed to do — which quotas apply (Voice Entry usage, List count, Entry count) and whether a subscription is active. Authoritative on the server, never on the device.

_Avoid:_ "subscription" (that's the payment relationship), "tier", "plan".
