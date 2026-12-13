# Curatr's one look comes in light and dark

Curatr still has one look, Neobrutalism (ADR-0017), but it now comes in a light and a dark version (#289). This reverses ADR-0017's "light whatever the phone is set to", for appearance only: there are still no Themes, and nothing about the look is sold. Dark mode shipped once under #240, on a charcoal of its own, and went with the Themes; this one is Neobrutalism turned over, worked out in a prototype.

- **The choice** is the **Appearance**: Light, Dark or Follow System, on an Account's own Profile, Follow System until chosen otherwise. It's kept on the device, free to every Account, and what the system draws (date pickers, the keyboard, alerts) follows it too, so `UIUserInterfaceStyle` is no longer pinned.
- **Dark** is a black page with `#1C1C1C` cards, fields and chips, white text, light grey (`#A0A0A0`) borders at 1.5pt (3pt chosen), and a deeper blue for what's chosen. The yellow, pink and red stay. Only a context menu casts a shadow, white.
- **Buttons** on the page (icon buttons, secondary pills, the small ×) are white with black ink in both, so in dark they stand off the page and the yellow still marks the main action. They're a colour role of their own (`button`), apart from `atRest`, which fields, chips and options keep. A button filled in a colour of its own, white or yellow, keeps a black border (`buttonBorder`): grey only helps a dark fill stand off the dark page. A dialog's plain buttons sit on its grey card, so in dark they're the page's black (`cardButton`).
- **What sits on a List keeps light's colours**: a List's Entry rows, map and search bar, and an Entry's header, Rating and spec sheet, since dark controls clash with a List's own colours. Only the ground and the text set straight on it follow the screen's page. Every colour role resolves light or dark where it's drawn, so that content is drawn under a light colour scheme (`curatrLightContent()`); what's presented over it (sheets, dialogs, menus) is Curatr's own and goes back to dark.
- **A List left on the default card** draws as dark's card (`#1C1C1C`) with white ink in dark; colours an owner chose draw as in light. A symbol sticker's border and extrusion are white on any card whose ink is white (the Black preset in both appearances, and dark's default card), black on the rest.

Screens still ask for roles, never values, and the look is still defined in one place (`DesignSystem/Neobrutalism.swift`), now as two `CuratrTheme`s and two `CuratrDrawing`s.

## Considered Options

- **Keep light only.** Rejected: a light-only app in a dark room is the one thing people asked to change.
- **Dark all the way through, a List's content included.** Rejected: dark fields and chips clashed with every List colour but black.
- **Other dark shades.** The prototype offered four (black, off-black, charcoal, a warm ink); black was chosen.

## Consequences

- The `appearance` key in `UserDefaults`, which #240 and #251 wrote and ADR-0017 left unread, is read again: a device that chose Light or Dark then keeps it, and anything else stored there follows the system.
- Every screen has to be checked in both appearances, and UI tests run in both.
- The Share Link pages stay light.
