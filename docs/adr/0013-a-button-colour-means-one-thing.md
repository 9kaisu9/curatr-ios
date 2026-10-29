# A button's colour means one thing

Every tappable control in Curatr takes its colour from what it does, not from the screen it's on:

- **Black, white text:** the one main action on a screen. A filled `CuratrPillButton` (Save,
  Continue, Apply), a filled `CuratrIconButton` (the + that adds a List on home, or an Entry on a
  List), Voice Entry's record button, a dialog's primary action.
- **White, black border, black text or icon:** every other button. Outline pills (Cancel, Back,
  Clear All), and every other icon button: back, ×, sort and filter, map, location, the ⋯ menu,
  the small × that removes a sort, a filter or a photo, and the chips that remove an Option.
- **The darker beige (`primaryActive`):** on, or selected. A chosen chip or toggle, a checked
  checkbox, the sort-and-filter button while a sort or filter is in force. A button sitting at rest
  is never beige.
- **Disabled:** the same button at 40% opacity.

The light beige (`primary`) and the greys aren't button colours. The light beige is for surfaces
(a moderation notice, a List that's no longer available, the current page's dot); the greys are
for secondary text, placeholders, dividers and the sheet grabber. A destructive dialog action
stays red, the one exception.

Two pairs of buttons stay both white on purpose, as equal choices: Allow Voice Entry / Not Now,
since a consent screen mustn't nudge towards yes, and Can View / Can Edit.

`CuratrIconButton` offers only `filled` and `isOn`, not a free `background`, so a new screen can't
reintroduce its own tone.

## Why

Kai found the colours inconsistent: "When are the add buttons grey, when are they beige, when are
buttons white and when are they black?" The pills already followed the shipped RN app's
primary/secondary rule, but icon buttons defaulted to grey and screens overrode that ad hoc. New
List's + was beige and Add Entry's grey, and only the Create/Edit List, Add Entry, Voice Entry and
Paywall sheets had a beige ×. The sort direction pill was always beige, though it's never "on".

## Considered options

- **Grey for every icon button.** Rejected: grey doesn't appear on any pill, so circles and pills
  would still follow different rules, and grey also reads as disabled.
- **White + buttons.** Rejected: adding a List or an Entry is the main job of those screens, so it
  takes the main-action black, as a filled pill would.
- **White icon buttons, black main actions, beige for "on" (chosen).** One rule for pills and
  circles alike, matching the RN app's two button variants.
