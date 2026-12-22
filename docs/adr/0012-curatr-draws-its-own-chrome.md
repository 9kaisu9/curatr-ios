# Curatr draws its own chrome: no Liquid Glass

Curatr's controls are Curatr's: pages, cards, pills, fields and icon buttons, each a role Curatr's
one **Look** draws its own way (#262, ADR-0017) — a 2pt black border and slightly rounded corners —
and one type scale, in Curatr's fonts (the `DesignSystem` tokens). iOS 26 renders the
system's own chrome as Liquid Glass. That covers the navigation bar and its toolbar items, `Menu`,
`.alert`, `confirmationDialog`, partial-height sheets, `.searchable` and the compact `DatePicker`
popover. So Curatr doesn't use them. Each has a Curatr component in `DesignSystem` instead, built
only from the tokens: `CuratrNavBar` and `CuratrIconButton` (#151), then `CuratrMenu` (#152),
`CuratrDialog` and `CuratrActionSheet` (#153), `CuratrSheet` (#154), and `CuratrSearchField` with a
date pill (#155). A new screen reaches for these, never for native chrome.

Native UI stays only where Apple requires it or it can't be restyled:

- the system share sheet (`ShareLink`), the Photos picker and the camera;
- the Sign in with Apple button, under Apple's design rules;
- StoreKit's purchase sheet and the keyboard;
- the map's tiles, though buttons drawn over a map are Curatr circles;
- spinners and pull-to-refresh, which aren't glass (tinted in the Theme's text colour);
- what Siri and Shortcuts draw around Curatr's card: their questions and buttons (#234);
- the DEBUG-only test-Account `Menu` on sign-in, which never ships.

## Why

#130 first asked for the opposite, going native iOS 26 throughout. Kai turned that down: "I want to
remove all the liquid UI." Curatr has one visual language, ported from the shipped RN app. A glass
bar or alert is an iOS 26 control sitting on a Curatr screen, and it looks like one.

## Considered options

- **Adopt Liquid Glass.** Rejected: it's the look Kai doesn't want.
- **`UIDesignRequiresCompatibility` in Info.plist.** Rejected. It only reverts the app to iOS 18's
  native controls, which still aren't Curatr's look, and Apple has said the switch is temporary, a
  bridge for apps adopting the new design rather than a way to keep the old one.
- **Restyle native controls through `UIAppearance` / SwiftUI modifiers.** Rejected: iOS 26 offers
  no way to turn the glass off on bars, menus or alerts, and what can be tinted still has the
  system's shape.
- **Curatr components (chosen).** More to build and maintain, but each one is built once, in
  `DesignSystem`, and migrating a call site is mechanical.

## Consequences

- Hiding the system navigation bar turns off the interactive edge-swipe "back". `.curatrNavBar`
  turns it back on (`InteractivePopGesture.swift`), only for the navigation controllers its screens
  are in; the camera's and the system pickers' keep UIKit's own. The gesture begins whenever there's a screen to
  go back to and the top screen doesn't hide its back button, so a screen that mustn't be left
  mid-edit still says so with `.navigationBarBackButtonHidden(true)`. An edge drag also wins over
  whatever is under it, such as Pick on map's map.
- Accessibility the system gave for free has to be added by hand: labels on icon buttons, header
  traits on titles, focus trapping in dialogs, Dynamic Type.
- `CuratrUITests` drives each screen in the Simulator, checking the chrome works (edge-swipe
  included) and saving the before/after screenshots a UI PR carries.
