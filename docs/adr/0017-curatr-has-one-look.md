# Curatr has one look: Neobrutalism, with no Themes

_Amended by ADR-0019: the look now comes in a light and a dark version, chosen as the Appearance. Its "light whatever the phone is set to" and "there is no dark mode" no longer hold._

_Amended by #290: Hanken Grotesk is replaced by three rounded, louder voices, all 12% bigger than the type scale's sizes: Futura Bold for the big headings, set tight (−0.8) and never in capitals; Nunito ExtraBold for names, buttons and chips; Varela Round for reading text. Icon buttons grew with them, from 40 to 45pt. Hanken Grotesk was too quiet for Neobrutalism._

Curatr draws in one look, Neobrutalism, for every Account, and Curatr Pro no longer sells Themes. This replaces ADR-0016's registry of Themes. Trying Neobrutalism as the only look showed it was the one worth keeping, and keeping several looks working meant every screen had to read well in all of them. The look is:

- a cream page (`#FFF7E8`), white cards, black text, a yellow main action (`#FFDC58`), a blue for what's chosen (`#74B9FF`) and a pink Rating (`#FF90E8`);
- Hanken Grotesk for every type role, a free stand-in for Gumroad's ABC Favorit, with titles in its Bold;
- a 2pt black border with Gumroad's corners: 4pt on what's on the page and 8pt on a sheet;
- no shadow, except on a context menu and on a List's symbol icon, drawn as a sticker lifted off its card on a solid black extrusion down and to the right (#274): it's an illustration, not a control, and the icons are where the look's character goes. While pressed, every control shrinks slightly in place (#276; it first lifted 4pt up and to the left onto a shadow, which felt like a desktop hover under a finger);
- light whatever the phone is set to (`UIUserInterfaceStyle`), so what the system draws matches.

It's still defined in one place (`DesignSystem/Neobrutalism.swift`), and screens still ask for roles, never values: colour roles (ADR-0013), shape roles and `CuratrElevation`. Changing the look is still one file.

## Considered Options

- **Keep the Theme registry with Neobrutalism as its only entry.** Rejected: it kept a picker, a store, a per-device stored choice and Curatr Pro checks, all for a choice nobody could make.
- **Keep Light and Dark free and Neobrutalism paid.** Rejected: the old look and a dark one would each need every screen checked and designed again.

## Consequences

- Curatr Pro is no List limit, the monthly Voice Entries, and Spreadsheet Export and Import. The paywall no longer lists Themes.
- A device's stored theme choice (`appearance` and `lastFreeTheme` in `UserDefaults`) is no longer read. It is left in place, harmless.
- There is no dark mode.
- The Share Link pages keep their own look for now.
- A List's own colours are made to go with these (ADR-0018): the brights are one family with the yellow, blue and pink.
