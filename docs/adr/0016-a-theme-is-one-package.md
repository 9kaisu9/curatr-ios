# A Theme is one package: colours, font and how controls are drawn

_Superseded by ADR-0017: Curatr has one look, and no Themes._

Curatr Pro's paid **Themes** (#251) each set every colour, the font for every type role, and how every control is drawn — corners, borders, shadows and press — as one package, the way an editor's colour theme does. There's nothing to mix: no font picker, no colour picker, no style picker. Light, Dark and Follow System are the free Themes, Curatr's own look in Muli. A Theme never changes spacing, the order of a screen or what's on it.

A Theme is defined once, in a single registry (`ThemeChoice.all`), and nothing else names a specific one. The picker, the paywall's reason and the checks that every Theme is readable all read from it, so adding a Theme is one new entry and its font files, never a change to a screen. Each has a stable ID, which is what a device stores, so one can be renamed or restyled safely.

## Considered Options

- **Separate paid fonts and colour themes (#232's first plan).** Rejected: every pairing has to read well, which can't be checked or designed for, and a font picker beside a theme picker is two choices where one does.
- **Colour themes only, keeping today's shapes.** Rejected: the prototype showed colours alone don't make a look worth paying for; Flat needed no borders and small corners to read as itself.
- **Themes downloaded from the server.** Rejected: fonts and drawing rules ship in the app, and checking each Theme's readability belongs in its tests, before release.

## Consequences

- A paid Theme only draws while the signed-in Account has Curatr Pro, as the device last heard from the server's `account_is_subscribed()`, kept per Account on the device so it shows from launch and offline. The app decides this on its own: a Theme is only how one device draws, so the server enforces nothing.
- Without Curatr Pro, choosing a paid Theme previews it across the whole app; it's never stored.
- The paywall and the App Store listing say "themes", never how many, so adding one needs no copy change.
- It can be unbundled later, a font chosen apart from its colours, if people ask for it.
