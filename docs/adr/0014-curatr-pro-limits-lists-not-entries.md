# Curatr Pro limits owned Lists, never Entries

The subscription bought only Voice Entry, which was too little to charge for, so #235 widened it into one subscription, **Curatr Pro**, and added a limit that pushes people towards it. An Account without Curatr Pro may own 5 Lists; with it there is no List limit. We chose to limit Lists rather than Entries: a List limit is met when starting something new, and only ever by the owner, whereas an Entry limit interrupts a habit and, under ADR-0005, would let a free owner's limit block a paying editor with a message that can't explain why. This reverses #7's removal of the List cap and keeps #180's single Entry ceiling, which still bounds stored photos and sells nothing.

The limit only ever stops an Account creating a List. Nothing it owns is deleted or locked, whether the subscription lapses or the number is lowered, and only Lists it owns count, not ones it Watches or holds a grant on.

## Considered Options

- **Lower Entry ceiling without a subscription.** Rejected for the reasons above. #180 had already dropped a 500-Entry ceiling because it "would make it a paywall".
- **Limiting both.** Rejected: it brings all the Entry problems for little extra pull to subscribe.
- **No limit at all, selling features alone.** Rejected by the developer, who wants the limit as a reason to subscribe.
- **Separate levels or add-ons.** Rejected: Voice Entry costs too little per subscriber to be worth separating, and levels add paywall copy, products and upgrade paths for a solo developer to maintain.

## Consequences

Curatr Pro's App Store product IDs name neither Voice Entry nor Pro, since they can't be renamed once created and the contents and name may change.

Every Account keeps a free way to get all its data, through Your Data, so paid CSV and Excel export sells convenience and never access to the data itself.
