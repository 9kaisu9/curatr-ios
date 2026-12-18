# Curatr — Domain Glossary

The canonical vocabulary for this project. Use these terms exactly; avoid the listed synonyms.

## List

A user-created collection of **Entries**, governed by a **Schema**. The unit a user thinks in ("my restaurants list"). A List is owned by exactly one **Account**.

A List may carry a description: free-form plain text, optional, with no length limit — unlike a **Field** name or an **Entry**'s **Name**, nothing reads it structurally, so nothing constrains its shape. A List's Visibility (see Sharing) is chosen as part of creating it, defaulting to Private — like everything under Sharing, it stays changeable afterward too.

A List may also carry an icon: either a symbol from a fixed set, or a photo taken or picked from the owner's library instead — one or the other, never both. Either way it is purely decorative — identifying the List at a glance in a list browser — and carries no other meaning; unset renders as a plain placeholder. A List also has a card colour of its own, which its owner picks from ten presets, white until then; every other colour it draws in follows from that, and from a second colour if it has one (ADR-0018). Its text takes the ink, black or white, whichever reads on the card, and so does a symbol icon unless the List has a second colour — the symbol drawn as a sticker pulled up off the card: a solid black border round its shape (a halo of the card colour instead, round a black symbol) on a solid black extrusion below and to the right. Its tint goes behind labels, and its accent behind values shown as chips. Its owner may also pick a second colour, any preset but the card's: it then colours the symbol icon, the labels and the chips instead, white as an off-white behind labels and chips. Until then it's automatic, and everything is as described here. The List's own screen and its Entries' screens take them too: the card colour behind everything, and the ink for the text set straight on it — never for the buttons, fields, Rating or Place, which keep Curatr's own colours. White is the default, whose screens keep Curatr's own page. A List given any other colour while those could be typed keeps it; one given an older preset draws as the closest of today's. A photo icon is held exactly as a **Photo** is — reduced, never the original, visible only to someone who can see the List, and gone completely within minutes of being replaced or removed — but it is not a Photo: it belongs to the List, not to an Entry.

Only its owner may delete a List, and deleting one is outright — unlike an **Entry** or a **Field**, nothing is kept for recovery. Its Entries and **Photos** go with it, as does every grant and its **Share Link**; anyone Watching it, or holding a grant on it, is left a dead tile (see Watch). This is the same deletion **Account Deletion** applies to every List an Account owns (ADR-0009).

_Avoid:_ "collection", "category", "board".

## Schema

The set of **Fields** a user defines for a List, together with whether the List uses a **Rating** and a **Place**, and whether it requires either on every Entry — decided before adding Entries. Every **Entry** in a List is read through its List's Schema.

A Schema covers what the user invents for a List: its Fields, and whether Ratings and Places are switched on. An Entry's **Name**, **Main Photo**, and its own Rating and Place values are not part of it — they belong to every Entry of every List, which is why the user is never asked to name them.

A Schema changes in place and has no versions. A change governs what can be entered next and never reaches backwards, so a List may hold Entries that today's Schema would not accept; they are shown as they were recorded, neither corrected nor flagged. Only the List's owner may change a Schema.

_Avoid:_ "template", "form", "structure"; "migration", "schema version" (changing a Schema is editing data, not restructuring).

## Starter

A ready-made Name, icon and **Schema** offered to an **Account** that owns no **Lists**, filling in Create List so a first List needn't start from a blank page. Everything it fills in can be changed before saving, and nothing is saved until then.

A Starter is never stored. A List made from one is an ordinary List with no link back to it, so changing a Starter never reaches a List already made from it. Once an Account owns a List, Create List starts blank, and a Starter is used only on request: from Create List itself, or by long-pressing New List.

_Avoid:_ "template" (it promises an ongoing link a Schema doesn't have), "example".

## List Proposal

What AI suggests for a **List** from the user's description of the idea, spoken or typed, through Describe a List: a Name, a symbol icon, a description, whether Ratings and Places are on, and at most eight **Fields** with their **Field Types**, Options and bounds. It fills in Create List exactly as a **Starter** does, in the language the idea was described in. Nothing in it is required, and it never chooses Visibility, colours, **Writing Style** or a photo icon.

Like a Starter, a List Proposal is never stored: everything it fills in can be changed before saving, and the List saved from it has no link back. Describing again replaces it; there is no back-and-forth. The description and any transcript of it are dropped once the proposal is returned, unlike a **Voice Entry**'s transcript. It is free — no **Curatr Pro**, no Voice Entry, no **Trial Grant** — but limited to a number per **Account** per day. It shares one consent with Voice Entry: what the user says or types is sent to AI to fill in an Entry or a List.

_Avoid:_ "template", "AI Starter".

## Field

One typed slot in a **Schema** — a name, a **Field Type**, and whether it is required. Field Types: Text, Number, Date, Boolean, Single-Select, Multi-Select, Photo.

A Field's identity is independent of its name, so renaming one leaves every value it holds intact. A required Field must be filled before an **Entry** can be saved, whether the Entry is typed or spoken — including an Entry recorded before the Field was made required, which becomes complete the next time it is edited rather than being corrected in bulk.

A Field's **Field Type** is fixed once chosen, with a single exception: a Single-Select may become a Multi-Select. That direction is a widening, so no Entry can lose anything to it. The reverse is not permitted, and neither is any other change of Type — to change one, delete the Field and add another.

Deleting a Field is soft, but unlike an **Option** it does not come back: once deleted, a Field and the values it held disappear from every view — the owner's, a grant-holder's, a Watcher's, the **Share Link** page — with no restore anywhere in the product. The row survives only for backend recovery, not as a user-facing undo. A **Photo** Field is the exception: its Photos go with it completely, as removing each would (ADR-0006).

A **Number** Field may carry bounds. Bounds constrain what can be entered, never what is already stored: narrowing them leaves existing values untouched and still visible.

_Avoid:_ "attribute", "property", "column". _Also seen as:_ "custom field" in UI copy, contrasting it with the Name/Main Photo/Rating that come with every List for free — that phrasing is fine at the UI layer, but "Field" alone is already exactly this and is the only term used in code and docs.

## Option

One of the fixed choices offered by a Single-Select or Multi-Select **Field**, defined when the **Schema** is built and picked from when an **Entry** is created.

An Option has an identity of its own, so renaming it changes what every Entry holding it displays. An Option in use is **retired** rather than deleted: it leaves the picker, so nothing new can select it, while Entries that already hold it keep showing it.

A retired Option can be brought back. If a live Option has taken its name in the meantime, the two are one label and become one Option — the restored Option absorbs it, and every Entry that held either shows the same thing afterwards. **Fields** do not merge this way: two Fields sharing a name may hold quite different things, so restoring one whose name is taken means renaming it first.

_Avoid:_ "choice", "tag", "value" (a value is what an Entry holds; the Option is what it points at).

## Photo

The **Field Type** that lets an **Entry** hold one or more photos — up to ten per Field — distinct from an Entry's single **Main Photo**.

A Photo exists in Curatr only in reduced form: one downscaled copy, and a small thumbnail made from it for the tiles it shows in. The original captured by the phone is never stored or served. The thumbnail is part of its Photo, not a second Photo: it has the same visibility and goes when the Photo does. Removing a Photo, or the Entry it belongs to, removes it completely within minutes — unlike most of Curatr's data, a deleted Photo is never kept in a recoverable state, because leaving it behind would quietly break what **Share Link** revocation, **Quarantine**, and **Account Deletion** each promise. See ADR-0006.

A Photo is visible only to someone who currently has access to its List — the same rule that governs the rest of the Entry — so losing access to a List loses the Photo along with it, not just the record of it. Losing access stops any new access to a Photo at once, but a link to it already handed out may keep working for up to 15 minutes. That bound is the same everywhere, in the app and on the **Share Link** page.

If a Photo fails to upload, the **Entry** it belongs to still saves; only that Photo needs retrying, never the whole Entry. That holds even if the app quits before the Photo has uploaded: the device keeps it and tries again on the next launch.

_Avoid:_ "Media" — see the note on retired terms below (video is not supported; a Photo is always a photo).

## Entry

One record in a **List**: a **Name**, optionally a **Main Photo**, a **Rating** and a **Place**, plus a value for some or all of its Schema's **Fields**. Any Entry may also be a **Favorite**. The thing a user adds when they visit a restaurant.

Two Entries in the same List may share a Name — the same restaurant visited twice is two Entries.

_Avoid:_ "item", "record", "row".

## Name

The label of an **Entry** — "Route 66 Steakhouse". Every Entry has one and it is always required. It belongs to the Entry itself rather than to the **Schema**, so it exists in every List without anyone defining it.

_Avoid:_ "title", "label" as canonical terms; "name field" (it is not a **Field**).

## Main Photo

A single representative photo of an **Entry**, used wherever the Entry is shown in miniature. Always optional, and never required — a missing photo must never block an Entry from being recorded.

It belongs to the Entry, not to a **Field**, so an Entry can carry one without its **List** having a **Photo** Field at all.

_Avoid:_ "thumbnail" (that is a rendering of it, not the thing), "cover image".

## Rating

The user's score for an **Entry**, from 0.0 to 10.0 to one decimal place. Zero is a real rating; an Entry with no opinion recorded is simply unrated, which is a distinct state.

The scale is the same everywhere — it is not configurable per **List**, so ratings compare directly across Lists and read unambiguously to a stranger following a **Share Link**. A List either uses Ratings or does not, and one that does may additionally require one on every Entry: both switches are part of the List's **Schema**, following the same non-destructive-change rule — turning Ratings off hides them without discarding them, and requiring them leaves Entries already recorded unrated exactly as they are.

Like **Name** and **Main Photo**, a Rating's own value belongs to the Entry rather than the **Schema** — only whether Ratings are used at all is Schema's concern. A user who wants to score something uses the Rating, never a Number **Field**.

_Avoid:_ "score", "stars", "review".

## Place

Where an **Entry** happened — Padella in Borough, a viewpoint — picked from Apple's places, dropped as a pin on the map, or taken from where the phone is standing. An Entry has at most one. It is a snapshot taken when picked: always its point on the map, plus its name and address where known. The name is Apple's for one of its places, or whatever the user gave a pin; a spot nobody named has none, and one whose address can't be looked up is just a point, shown as a "Dropped spot". A place that later renames or closes leaves the Entry as recorded. A **Voice Entry** that says where ("at Padella in Borough") proposes Apple's best match for it, for the user to confirm or change like any proposed value; one it can't find is left to pick by hand.

Like **Rating**, a Place's value belongs to the Entry, and whether a List uses Places at all — and requires one — is the **Schema**'s concern, switched on and off by the same non-destructive rule. It is shown exactly wherever the Entry is visible, the **Share Link** page included: a Public List of restaurants is worth sharing precisely because it says which ones.

A List that uses Places can be sorted by how far each Entry's Place is from the phone, which needs the phone's location; that location is never stored. It can also be shown as a map — the same Entries, searched and filtered alike, as pins at their Places, with those that have no Place counted beside it — and narrowed to the area the map shows ("Search this area"), which only an Entry with a Place inside it passes. An Entry opened from the List can be shown on that map too, centred on its Place, beside opening it in Apple Maps or Google Maps. With Places switched off, nothing about Places applies to the List's view.

_Avoid:_ "location" (keep that for where the phone is now — "use my current location" — not the thing recorded); "venue", "address" (an address is one part of a Place); "Location Field" (a Place is not a **Field**).

## Favorite

An **Entry** its **List** marks as one that matters: the "curate your favorites" that Curatr's name promises. The mark is either on or off. A List may have any number of Favorites, in no order, and the mark is independent of **Rating**: an Entry rated 6.0, or unrated, can be a Favorite, and a 9.8 need not be one. Only Entries are favorited. A List someone wants to keep is **Watched**.

Like **Name** and **Main Photo**, it belongs to every Entry of every List, with no **Schema** switch. It is the List's verdict, not a viewer's: it belongs to the Entry, so everyone who can see the List sees the same Favorites, whether they are the owner, a grant-holder, a Watcher, or a visitor to the **Share Link** page. Anyone with **edit** may set or clear it, in any of four places: while adding the Entry, in its edit mode, or with one tap while only viewing it — on the Entry itself, or on its card on the List's map. That tap changes nothing but the mark. It is not an edit of the Entry, so it never asks for a required **Field** the Entry is missing. A **Voice Entry** that says so proposes the mark, for the user to confirm like any other proposed value.

A Favorite is marked wherever its Entry is shown: the List's tiles and rows, the Entry itself, and its pin and card on the map. A List's card does not show it. A List can be filtered to Favorites only, and the map follows that filter like any other. There is no Favorites-first sort, and the Share Link page keeps its one fixed order. Favoriting is never metered.

The mark's glyph is not chosen yet (#191).

_Avoid:_ "star" (reads as a **Rating**), "like" (a reaction from other people), "pick", "bookmark", "save" (each implies a viewer's own list, which a Favorite is not).

## Recent Entries

The **Entries** an **Account** most recently added or changed, across every **List** it owns. Watched Lists are not included. Home shows the latest few, always most recently changed first. Behind them, a screen shows up to 50, each with the List it is in. Marking a **Favorite** is not a change, so it never moves an Entry up.

That screen has its own Sort & Filter (#300). It looks and works like a List's, but it spans many **Schemas**, so it offers nothing that belongs to one: no **Field** and no **Place**. It sorts by last changed, date added, **Name**, List or **Rating**. It filters by which Lists, Favorites only, when (today, the last 7 days or the last 30 days), whether an Entry has been changed since it was added, and a Rating range. A Rating range never passes an Entry in a List with Ratings off. Filters narrow *before* the 50 are picked, so filtering to one List shows that List's 50 most recent Entries, not whichever of them were among the Account's 50. The device remembers the screen's sort and filters between visits, as it does a List's.

## Voice Entry

Creating an **Entry** by speaking, started from a recording in the app or by asking Siri to add to a List: what was said is transcribed and its content mapped onto the active List's **Schema**, *proposing* a value for each Field it can fill. The proposal is always confirmed by the user before it becomes an **Entry** — Voice Entry never writes silently, and any required Field the speech left empty must be filled, by typing or by re-recording, before the Entry can be saved. It only creates Entries; it never updates an existing one. How it words a Text Field follows the List's **Writing Style**. Curatr's core differentiator, and a metered (paid) feature.

From Siri it is the same Voice Entry: the same consent, the same charge, and confirmed on a card within Siri or finished on Add Entry in the app. Siri only offers Lists the Account may add to.

The recording itself is never retained, and one spoken to Siri never reaches Curatr — only its transcript, kept server-side until the Account is removed by **Account Deletion**.

_Avoid:_ "voice memo" (that's the raw recording), "dictation" (implies literal transcription into one field), "automatically" (there is always a confirmation step).

## Writing Style

How **Voice Entry** words a List's Text Fields: **Just the facts**, the default, or **Written up**. Written up may fix grammar and join fragments into sentences, in the language spoken, but it only ever rewords: it adds no fact, opinion or adjective the speaker didn't express, and a short answer stays short. Everything with a right answer stays strict in both: Name, Rating, Place, Favorite, Number, Date, Boolean and Select values. In Written up, a recording that adds to a filled Text Field proposes the whole Field rewritten, old and new together.

It belongs to the List's identity beside Visibility, not its **Schema** (ADR-0008). Only the owner may change it, on Create List or Edit List, and a Starter doesn't set it. It applies to every Voice Entry on the List, whoever speaks it, and costs the same one Voice Entry in either style, charged to the speaker as ever. Viewers, Watchers and the **Share Link** page aren't shown it, and changing it never touches existing Entries.

_Avoid:_ "heat", "temperature" (the mechanism, and not what changes it), "tone" (implies it changes what is said, not only how it's put together).

## Sharing

Making a **List** accessible to people other than its owner, along two independent controls, both owner-only:

- **Visibility** — Private or Public. These aren't independently tunable: a Public List has a permanent **Share Link** *and* is surfaced on the owner's **Profile** (and on the Profile of anyone holding an **edit** grant on it) — the two always come together. A Private List has neither.
- **named grants** of a **Permission** to specific **Accounts**, layered on top of whatever Visibility the owner has chosen — available on a List of either Visibility.

_Avoid:_ treating Visibility and named grants as one dial — they answer different questions ("who can find this" versus "who can change this"); "Link-only" — see the note on retired terms below.

## Share Link

A URL, also renderable as a QR code, that exists for as long as a List's Visibility is Public. It carries an unguessable token rather than the List's identifier, so it cannot be discovered by guessing. Regenerating the token is the only way to revoke it, and revokes it for everyone watching at once.

A Share Link resolves to a web page, so a recipient needs neither the Curatr app nor an **Account** to view the List.

_Avoid:_ "public link" (redundant — a Share Link only ever exists on a Public List), "invite" (that's a grant-link — see Permission).

## Permission

What a given party may do with a **List**:

- **view** — read its **Entries**, and **Watch** it.
- **edit** — everything view allows, plus adding and changing Entries.

The owner always holds both, and is additionally the only party who may change the **Schema**, Visibility, or Sharing grants, or delete the List. A Permission is held one of two ways: by a named grant to a specific **Account**, or — view only — by a List simply being Public.

A named grant is claimed via a **grant-link**: a single-use, expiring, bearer link the owner generates for one invitee, who must sign in to claim it (creating an **Account** first if they don't have one). This is the only way to grant anything on a Private List, and the only way to grant **edit** even on a Public one — view there needs no invitation at all.

_Avoid:_ "role", "access level".

## Watch

Reaching a **List** you can view but do not own, so it keeps appearing to you as the owner updates it. Watching creates no copy: nothing is duplicated, and it costs the watcher no storage or **Entitlement**. Watching always requires an **Account** — it is what turns a view into something that persists.

- On a **Public** List, anyone may Watch it directly, and the owner sees exactly who — by identity, not merely a count. There is no way to remove a single watcher; cutting off everyone at once means regenerating the Share Link.
- On a **Private** List, the only way to view it at all is a temporary link the owner generates. Opening it is anonymous — no sign-in, no lasting record. Choosing to Watch instead requires signing in, and that turns the view into a permanent named **view** grant, appearing on the owner's membership list like any other grant.

If access ends — the owner revokes the Share Link, sets the List Private, removes a grant, is **Quarantined**, deletes the List, or their **Account** completes **Account Deletion** — the List becomes a dead tile the watcher dismisses themselves, never a silent disappearance.

A watcher may also give a List up while it still works, and how depends on how they reached it. A List reached through a named grant is **left**: leaving gives up the grant along with the Watch, takes them off the owner's membership list, and coming back takes a new grant-link — the one they claimed doesn't bring them back. A List reached through its Share Link is simply **no longer Watched**, and can be Watched again through the same link. Either way it is gone at once, with no dead tile: that marks access lost, not given up.

In-app, a Watcher's view of a List carries the same sorting, filtering and search as the owner's own view (#22) — Watching narrows who owns the List, never what you can do with what you can see. The **Share Link** page is the one surface that doesn't: it always renders in one fixed order, with no controls at all.

_Avoid:_ "Import", "subscribe", "follow" (a person, not a List), "block"/"remove a watcher" (considered and declined for Public Lists — see #15: an open Share Link can't be selectively revoked) — see the note on retired terms below.

## Handle

The `[a-z0-9_]{3,20}` slug that addresses an **Account**'s **Profile**, at `/@handle`. Random at Account creation, never made from the name sign-in gave, and the Account's to pick or change: freely while its Profile isn't public, then once every 30 days. The first time one of its Lists goes Public, it's offered a skippable prompt to pick one, pre-filled only from a display name it wrote itself, and told its Profile is now visible.

A change takes effect at once: `/@old` stops resolving, with no redirect, since a redirect would publicly tie the old identity to the new one. The old Handle is held for its Account for 30 days — only it may take it back — then released to anyone. Share Links never carry a Handle, so they keep working. Every pick is checked for uniqueness and against a reserved-word list (route segments, operational addresses, the brand name), so a Handle can never shadow a real path on the Share Link domain. While an operator holds the Profile, or the Account is Quarantined, it can't change its Handle.

An operator acting on an upheld **Report** against the Handle itself may replace it with a random one; that Handle is retired for good, never assigned to anyone again.

Squatting and lookalike impersonation are accepted, not solved: first-come-first-served, no dispute process.

_Avoid:_ "username" (implies sign-in; a Handle is address-only — sign-in stays by verified email/OAuth per #6), "slug" once assigned (it's a Handle from then on).

## Profile

An **Account**'s public page. Shows its profile picture (a default icon until one is set), its display name, its **Handle**, a short bio it writes itself (at most 160 characters), and — as cards, the same two-column grid the app's home shows Lists in — every **List** it owns or holds an **edit** grant on that is currently Public. A card for a List held through an edit grant says whose List it is. The display name starts empty, and the Account goes by its Handle everywhere until it writes one — never the email, and never the name sign-in gave unless it chooses it, which its editor offers as a one-tap fill.

A Profile exists publicly only while its Account **owns** at least one Public List. At any other time its address reads exactly like a dead link, so whether the Account exists can't be told; making the last Public List Private takes the Profile back to that. An edit grant on someone else's Public List puts a card on a Profile that's already public, but never makes one public — someone else's Visibility change must never publish you.

Reached on the web at its Handle's address (`/@handle`), and in the app by tapping a **List**'s owner wherever someone else's List is shown. There is no in-app people search or directory of Accounts: a Profile is only ever one link or one List away.

An Account's *own* Profile, opened from the profile button at the top right of the app's home (showing its picture, or the default icon), is not that page but the place to edit it: picture, display name, bio and Handle, and whether it's public. While it is, it offers a link to share and a view of the Profile as others see it.

_Avoid:_ "public account" — every Account has a Profile, but it's public only while the Account owns a Public List. "Avatar" — it's the **profile picture**.

## Look

The one way the app draws: Neobrutalism (ADR-0017), in a light and a dark version (ADR-0019). Light is a cream page, white cards with a 2pt black border and slightly rounded corners, a yellow main action, a blue for what's chosen, a pink **Rating**. Its type is loud and rounded: headings in Futura Bold set tight, names, buttons and chips in Nunito ExtraBold, and reading text in Varela Round. Dark is the same turned over: a black page, near-black cards with thinner grey borders, white text, and white buttons so the yellow still stands out. Only a context menu casts a shadow; a control shrinks a little while it's pressed. Which version draws is the **Appearance**; otherwise the look is the same for every **Account**, and nothing about it is sold. A List's own colours follow from the card colour its owner chose, and what sits on a List (its Entries' rows, an Entry's header and spec sheet) keeps light's colours in dark too, to go with them. The Share Link pages keep their own look, in Muli, and stay light.

_Avoid:_ "Theme" — Curatr has no Themes to choose between (they were taken out with ADR-0017). "Skin" or "style" for it.

## Appearance

Whether Curatr draws its **Look** light, dark, or as the phone does: Light, Dark or Follow System, Follow System until chosen otherwise. Chosen on an Account's own **Profile**, free to every Account, and in force at once, what the system draws (the keyboard, date pickers) included. It belongs to the device, not the Account, so it isn't synced and survives signing out.

_Avoid:_ "theme" or "dark theme" for this choice — Curatr has no Themes. "Dark mode" is fine for the Dark version in passing.

## Account

A Curatr user identity. Owns **Lists**, holds an **Entitlement**, has a **Profile**, is the subject of **Permission** grants, and can end itself via **Account Deletion**.

An Account belongs to someone aged 16 or older — one minimum age everywhere Curatr is offered, never a per-country number. Nobody is asked to prove it: signing in is the confirmation, and the sign-in screen says so. An Account Curatr learns belongs to someone younger is ended by **Account Removal**.

_Avoid:_ "user" when you mean the identity record.

## Entitlement

What an **Account** is currently allowed to do: how many **Voice Entries** it may make this month, how many **Lists** it may own, how many **Entries** it may hold, and whether **Curatr Pro** is active. Authoritative on the server, never on the device.

Curatr Pro buys more than Voice Entry: a monthly Voice Entry allowance, no List limit, and **Spreadsheet Export** and **Spreadsheet Import**. An Account without it has no monthly allowance at all — only its **Trial Grant** — and may own a limited number of Lists. Every List it owns counts, Private or Public; Lists it Watches or holds a grant on don't, and a deleted List stops counting. The List limit only ever stops an Account creating a List: nothing it owns is deleted or locked, whether Curatr Pro lapses or the number is lowered (ADR-0014). The Entry ceiling is the same for every Account, with Curatr Pro or without; it exists to bound stored photos, not to sell anything, and is set high enough that ordinary use never meets it.

Each dimension is charged to a different party. Voice Entry is charged to whoever speaks it — the Account invoking extraction, always, on any List it can edit. The List limit is charged to the Account creating the List, which always owns it. The Entry ceiling is charged to whichever Account owns the List, never to whoever adds the Entry — an edit grant-holder's writes count against the owner's Entitlement, not their own, and stop landing once the owner is at the ceiling, with no exemption for the grant-holder.

An Entitlement's numbers belong to the Entitlement itself rather than to any released version of the app, so what an Account is allowed can change without it being told to update.

_Avoid:_ "subscription" (that's the payment relationship), "tier", "plan", "quota" as a synonym for the whole thing (a quota is one dimension of an Entitlement).

## Curatr Pro

The one subscription, bought through the App Store, monthly or yearly. While it is active — Apple's billing grace period included — an **Account** has no List limit, a monthly **Voice Entry** allowance, and **Spreadsheet Export** and **Spreadsheet Import** on the Lists it owns. There are no levels and no add-ons: an Account has Curatr Pro or it doesn't.

Curatr Pro never sells access to the Account's own data. Typing an Entry is free, every List already made stays open, and every Account can get all of its data without it.

_Avoid:_ "tier", "plan", "premium", "Pro" alone in anything a person reads, "Voice Entry subscription".

## Spreadsheet Export

A **List**'s **Entries** written out as a CSV or Excel file, by its owner with **Curatr Pro**, one List at a time, and sent wherever the system share sheet sends it. People see it as "Export to Spreadsheet".

One row per Entry: its **Name**; its **Rating** and **Place** while the List uses them, the Place as four columns (name, address, latitude, longitude); its **Favorite** mark; the date it was added; then one column per live **Field**, in Schema order. It holds what the List shows its owner, held Entries included, and nothing a deleted Field held. No **Photos** go with it, Photo Fields and **Main Photos** alike. Text a spreadsheet app would read as a formula is escaped, since an editor could plant one for the owner to open.

It sells convenience, never access to the data: every Account can get all of its data, Photos too, free from Your Data (ADR-0014).

_Avoid:_ "backup" (it leaves out Photos, and nothing restores from it).

## Spreadsheet Import

A CSV file read into a **List** its owner already has, by that owner with **Curatr Pro**. People see it as "Import from Spreadsheet". It never creates a List, never changes the **Schema** and never adds an **Option**.

The owner matches the file's columns to Name, Rating, Place, Favorite and Fields, and sees a preview — what would be added, which rows would be skipped and which values left blank — before anything is saved. Every row becomes a new **Entry**, with no matching against Entries already there. A row is skipped when it has no Name, or a required Field, Rating or Place is missing or can't be read; an optional value that can't be used is left blank, never clamped (ADR-0002). A Place needs its latitude and longitude: nothing is looked up from an address. A List with a required **Photo** Field can't import at all.

Saving is all or nothing, and a file that would take the owner past the Entry ceiling is refused whole. Importing charges no **Voice Entry**. Until the owner leaves the result screen, Undo Import removes exactly the Entries it added. Imported Entries stay when Curatr Pro ends; only importing more stops.

_Avoid:_ "Import" alone — see the note on retired terms below.

## Trial Grant

A fixed number of **Voice Entries** given once to a new **Account**, so that someone can use the feature before deciding whether to pay for it. It is granted on sign-up, never refreshes, and is gone once spent.

It is not a monthly allowance and does not behave like one: an Account holding only a Trial Grant is not on a smaller plan, it is on no plan.

_Avoid:_ "free tier" (an Account without a subscription still has one — the Trial Grant is a one-off inside it), "trial" alone (that implies a period of time; this is a count), "credits".

## Report

A claim, submitted by someone who can see an **Entry**, a **List**, or an **Account**'s **Profile**, that its content breaches Curatr's terms. It carries a category and the reporter's account of the problem.

Anyone who can see the content may submit one — including the holder of a **Share Link**, who has no **Account**, and the owner of a **List** about an Entry someone else authored in it. A Profile itself can also be the subject — a Report targeting an Account directly, with no List or Entry attached, for content on the Profile page itself (its display name, handle, picture or bio). A Report is never shown to the party it concerns, so reporting carries no risk of retaliation. One sent from the web with no Account is held to rate limits, per sender and per thing reported. Over them, it is dropped while the sender is still told it arrived.

An **intimate image Report** is a Report on one **Entry** that it shows an intimate image of someone, shared without their consent, made by the person shown or someone acting for them (UK Online Safety Act s.20A). It carries what makes it valid instead of an account of the problem: who the reporter is to the person shown, their confirmation that it is an intimate image and that the Report is made in good faith and true, and an email address — required, unlike any other Report's. It is never dropped by the web rate limits. On arrival it **holds** the Entry: hidden from everyone but its List's owner — its Photos too, wherever they're served — until an operator lifts the hold or deals with the Account. That takes the content down at once, well inside the 48 hours the Act allows, whether or not anyone is at a desk. A reporter over the hourly limit still has their Report recorded, but it holds nothing on its own, so false Reports can't hide Entries in bulk. The owner sees the Entry marked hidden, with the contact address, and never who reported it.

Reporting is distinct from the remedy: a List owner who deletes an offending Entry has cleaned up their List, but has not told Curatr there is a person to deal with.

Copyright claims are not Reports — they go to the published designated agent, because a valid claim must carry things a Report does not collect.

A complaint about anything else — how a Report was handled, or an appeal against a remedy — goes to the contact address, which every moderation banner, every web page's footer and every Report's confirmation names for it.

_Avoid:_ "flag" (that is a state on content, not an act by a person), "complaint" for a Report (a complaint is about Curatr's handling, and goes to the contact address), "takedown" (that is a remedy, not a claim), "NCII" (say intimate image Report).

## Quarantine

A state an **Account** is placed in when a **Report** against it is upheld. It may still read the **Lists** it owns; it may not add or change **Entries**, Share anything, grant **Permission**, or edit its **Profile** — nor create, change or delete a List, so everything an operator may need while dealing with the Report stays as it was. Every **List** it owns that was Public flips back to Private — which, per Sharing, ends its Share Link and drops it from the Account's **Profile** — and named grants that others hold on its Lists stop working. With no Public List left, its Profile reads as a dead link, exactly as any Profile that isn't public does — Quarantine stops the Account's content reaching anyone without disclosing that Quarantine is the reason.

An operator can also apply the narrower, List-scoped version of this same action outside a full Quarantine — forcing a single Public List back to Private, where it stays until the operator lifts the hold — as the moderation rung between removing one **Entry** and Quarantining the whole Account. It has no effect on an already-Private List, which has no persistent public link to sever; moderating one of those has nowhere to go but Quarantine. The owner is told, in a banner on that List: the Report category, never its text, plus the contact address — the same treatment Quarantine itself gives.

A **Report** on a Profile's own content has its own narrower remedy, for a Profile that should stay up: an operator can hold the Profile, clearing its display name, bio and picture — and, for an offensive Handle, replacing the Handle — and keeping the Account from editing it until the hold is lifted. The Account is told the same way: the category and the contact address, on its own Profile.

Quarantine is reversible and is not deletion: the Account keeps everything it had, and is told which category of Report caused it, never the Report's text. **Entries** it authored inside other people's Lists are untouched, since those sit in a List someone else owns.

_Avoid:_ "ban", "suspend" (both imply permanence), "block" (everywhere else that means one user blocking another, which Curatr does not have), "disable".

## Account Deletion

The permanent removal of an **Account**, chosen by the Account itself rather than imposed by Curatr. Required to be available in-app by App Store review, and takes effect only after a 30-day grace period: until then the Account can undo it simply by returning — signing in again, on any device. Asking signs it out everywhere, so returning always means signing in.

During the grace period the Account is inert in the same way **Quarantine** makes one inert — it cannot add or change **Entries**, Share anything, or grant **Permission** — but everything it already owns keeps working exactly as before, since nothing has actually been removed yet. When the window closes: every **List** the Account owns is deleted outright, whether or not anyone else holds a Permission grant on it — there is no transfer of ownership to a grant-holder. Entries the Account authored inside other people's Lists are untouched, since Curatr records no authorship on them. Voice Entry transcripts are the one exception to the 30 days: they are erased immediately, not held for the window, since there is no in-app way to undo their removal anyway.

Account Deletion does not cancel an active App Store subscription — the Account is told to do that separately, since Curatr has no way to do it on the Account's behalf.

_Avoid:_ conflating with **Quarantine** — Quarantine is imposed by Curatr and reversible only by Curatr; Account Deletion is chosen by the Account and reversible only by the Account itself, and becomes permanent once the window closes. Nor with **Account Removal**, which is the same ending imposed by Curatr instead of chosen.

## Account Removal

The permanent removal of an **Account**, imposed by Curatr rather than chosen by the Account. For an Account that belongs to someone under the minimum age, or that a **Report** shows is run by a proscribed terrorist organisation — cases where Quarantine's reversibility is the wrong answer.

It starts as a **Quarantine**: from the first moment, every Public List flips to Private and the Account can change nothing. Signing in does not undo it. For 30 days Curatr alone can reverse it, so a mistaken Removal — an adult wrongly reported as a child, the wrong Account — can still be put right. When the 30 days end, the Account ends exactly as under **Account Deletion**: its Lists deleted outright, Entries it wrote in other people's Lists untouched, and its Voice Entry transcripts already gone from the first day. The Account is told it has been removed in the same way Quarantine tells it — the reason's category and the contact address, so it can dispute it.

_Avoid:_ "ban" (Curatr's word for a permanent end is Removal), "deletion" for this (Account Deletion is the Account's own choice), "suspend".

---

## Retired terms

**Publishing** and **Co-editing** were once separate canonical terms — one-way distribution to an audience, and multi-way editing by several Accounts. They were held apart because the word "sharing" hid a large difference in cost and semantics between them.

That difference no longer exists. Both turned out to be the same read path and the same write path, differing only in who is permitted to do what. They are therefore retired in favour of **Sharing** plus **Permission**: what was Publishing is a **Share Link**, and what was Co-editing is a **named grant** with **edit** Permission.

**Number Range** was the original name of the **Field Type** now called **Number**. The old name asserted that every numeric Field is bounded, which is false of price, calories and distance — bounds are optional configuration, not part of the type's identity. A **Rating** is not a Number and never was.

**Importing** was the original name for taking a List you could view and creating an independent copy of it under your own Account. #14 replaced that behaviour with **Watch** — reaching another owner's List by reference, never copying it — because a live reference is what makes a **Profile** a meaningful portfolio (the owner's edits keep showing) and because a copy was never actually needed for the case Importing was meant to serve. A genuine copy remains a plausible future feature; if built, it is named **Copy**, not Import. **Spreadsheet Import** is unrelated: it reads a file into a List its owner already has, and copies nobody's List.

**Link-only** was a third **Visibility** state, between Private and Public: a permanent Share Link existed, but the List stayed off the owner's Profile — serving a creator who wanted a link to hand out without it appearing in their portfolio. #15 retired it: designing the named-grant invitation flow found no case that needed a permanent link *without* Profile listing, and collapsing the two into one Public state removed a state nothing on the map actually used. That use case (permanent, unlisted link) is no longer possible; a List with a permanent link is now always listed.

**Media** was the original name of the **Field Type** now called **Photo**. #21 ruled video out of v1 entirely rather than leaving it implied-but-deferred, so the general name overclaimed what the Field Type actually holds. If video is added later it is a new Field Type, not an expansion of this one.

**Stelli** was the product's name up through #33. It was coined from Star + Elephant — a rating scale of stars, plus an elephant for "never forgets." #4 broke the first half: **Rating** became a 0.0–10.0 scale, not stars, so half the name's own etymology stopped being true. A long naming session settled on **Curatr** instead — rooted in "curate" (which already contains "rate" as its own last four letters, C-U-**RATE**), made literally true by **Favorite** (log everything, rate what matters, curate your favorites — settled by #178). The elephant half of the name's origin survives independently as the mascot concept, now unnamed; its visual design is deferred (Prototype ticket to follow).

Expect to meet all seven words in older issues and research notes. They mean the above.
