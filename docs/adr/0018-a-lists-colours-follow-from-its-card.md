# A List's colours follow from its card colour

A List has one colour to choose, its card colour, and every other colour it draws in is worked out from that (#283). Before, an owner chose a card and a font colour freely, and nothing said what else went with them: most pairs couldn't be read without a black outline on the text, and anything else on a List's screen fell back on Curatr's yellow, whatever the List's colour.

- **The presets** are ten: white, black and eight brights made to sit beside Curatr's own yellow, blue and pink. Nothing else can be chosen. White is the default, and its screens keep Curatr's cream page.
- **Ink** is black or white, whichever contrasts more with what it's on, so it always reads at 4.5:1 or more. Supporting text is the ink softened to 75%, or solid where that wouldn't reach 4.5:1 (a stored mid grey).
- **The tint**, for label areas, and **the accent**, for values shown as chips, are the card mixed 72% and 35% towards white. A dark card, one whose ink is white, takes the default's light yellow and blue instead, since its own light steps come out grey. A card of 0.8 relative luminance or more is its own tint and accent, since anything lighter would vanish into white.
- **Buttons, selected controls, a Rating, errors, surfaces and borders never follow the List** (ADR-0013). The accent is for values, not for what's chosen on a control.

## A second colour

Its owner may also pick a second colour (#286), so a List isn't left with a black icon on every bright card. It can be any preset but the card's own, and it's automatic until picked: automatic is everything above, unchanged. Once picked, it colours three things together: the symbol icon's glyph, the label areas, and the chips, each in the colour itself rather than a step of it. White draws as an off-white (#EFEFEF) in label areas and chips, apart from the white values beside them, and stays pure white on the icon. Text on them is black or white, whichever reads, as everywhere. Changing the card to the second colour puts the second colour back to automatic. The card still sets the page, the ink and supporting text. It's stored beside the card colour, and a List without one stores nothing new.

The pale tint isn't used for a second colour: a colour picked on purpose should show as picked. That brings label areas back to full strength, which Clash (below) was rejected for, but by the owner's choice, and the default stays calm.

The rules live in one place, `ListPalette`, and screens read them by role through `CuratrPage`. The worker, whose Profile pages draw the same cards, has its own copy of the card colours and ink.

## Colours Lists already have

Nothing stored is rewritten, and saving a List leaves a colour nobody touched exactly as it was. A preset from before draws as the new one closest by eye, matched by its stored name or hex: the old "yellow" was a lime, so it draws green, and the old "orange" a mustard, so yellow. Any other hex keeps its colour, under the rules above. A stored font colour is kept but not drawn.

So the old presets' names and hexes mean the old presets for good. A new choice stores its hex, never a name.

## Considered Options

- **Clash: a bright card with its opposite for label areas.** Rejected: the boldest, but the labels competed with the content.
- **A pale ground with the bright colour for label areas.** Rejected: calm, but it gave up the coloured screens that make a List recognisable (#273).
- **Keep the font colour, drawn when it reads.** Rejected: a choice that sometimes does nothing, for little gain over automatic ink.
- **Keep hex codes.** Rejected: ten colours made to go together beat any colour at all. The rules for hexes stay only for Lists that already have one.
