# A button's colour means one thing

_Amended by ADR-0019: a button on the page that isn't the main action now has a role of its own, `button` (white with black ink, `onButton`, and a black `buttonBorder`, in both appearances), apart from `atRest`, which fields, chips and options keep. A dialog's plain buttons are `cardButton`. The dark look below is #240's, since replaced: dark's buttons are white, not a dark fill._

Every tappable control in Curatr takes its colour from what it does, not from the screen it's on.
Each of these is a role that a look (`CuratrTheme`) fills in, so the rule holds on any look; the
colours in brackets are the light look's. On the dark look the main action is a light fill with dark
text, and at rest is a dark fill with a light icon, the + included:

- **Main action (`mainAction`, with `onMainAction` on it; black, white text):** the one main action
  on a screen stands out. A filled `CuratrPillButton` (Save, Continue, Apply), Voice Entry's record
  button, a dialog's primary action.
- **At rest (`atRest`, `border` and `text`; white, black border, black text or icon):** every
  other button. Outline pills (Cancel, Back, Clear All), and every icon button: the + that adds a
  List on home or an Entry on a List, back, ×, sort and filter, map, location, the ⋯ menu, the small
  × that removes a sort, a filter or a photo, and the chips that remove an Option.
- **Selected (`selected`; blue):** on, or chosen. A chosen chip or toggle, a checked checkbox. A
  button sitting at rest is never selected's colour.
- **Switched on (`switchedOn`; a neutral grey):** an icon button whose setting is on, which today is
  the sort-and-filter button while a sort or filter is in force. It sits on a List's own colours,
  where blue clashed, so it's grey rather than selected's colour.
- **Disabled:** the same button at 40% opacity.

`tintedSurface` (the light beige), `secondaryText` and `faint` (the greys) aren't button colours.
`tintedSurface` is for surfaces (a moderation notice, a List that's no longer available, the
current page's dot), and for label areas on a List left on its default colour; a coloured List has its
own tint for those, and an accent for values shown as chips, neither of them ever a button's colour
(ADR-0018). The other two are for secondary text, placeholders, dividers and the sheet
grabber. A destructive dialog action stays `error` (red), the one exception.

Two pairs of buttons both stay at rest on purpose, as equal choices: Allow Voice Entry / Not Now,
since a consent screen mustn't nudge towards yes, and Can View / Can Edit.

`CuratrIconButton` offers only `isOn`, not a free `background`, so a new screen can't reintroduce
its own tone.

## Why

Kai found the colours inconsistent: "When are the add buttons grey, when are they beige, when are
buttons white and when are they black?" The pills already followed the shipped RN app's
primary/secondary rule, but icon buttons defaulted to grey and screens overrode that ad hoc. New
List's + was beige and Add Entry's grey, and only the Create/Edit List, Add Entry, Voice Entry and
Paywall sheets had a beige ×. The sort direction pill was always beige, though it's never "on".

## Considered options

- **Grey for every icon button.** Rejected: grey doesn't appear on any pill, so circles and pills
  would still follow different rules, and grey also reads as disabled.
- **White icon buttons, black main actions, beige for "on" (chosen).** One rule for pills and
  circles alike, matching the RN app's two button variants.
- **White + buttons (chosen in #231).** #226 first gave the two + buttons the main-action black,
  since adding a List or an Entry is the main job of those screens. Kai found the black + too
  intrusive, so the + is now an ordinary white icon button: its symbol and its place at the end of
  the bar mark the screen's main job without a fill. A prototype (`kaisu/231-add-colour-prototype`)
  first tried giving the + its own colour (dark accents, beiges, oranges with and without
  recolouring the Rating, greys, a saturated orange). Each one either clashed with a colour that
  already means something (beige is "on", amber is a Rating, grey reads as disabled, red is
  destructive) or felt as intrusive as black.
