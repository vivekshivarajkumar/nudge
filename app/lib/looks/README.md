# Looks

A look changes everything about how Nudge is drawn: colours, shapes, icons,
lettering, the mark, the page. It never changes what is on a screen, where it
is, or what it does.

    look_kit.dart      LookKit: the list of parts every look must have
    all_looks.dart     the looks, in the order of the chooser
    look_chooser.dart  swipe through whole screens and tap one
    look_swipe.dart    the swiping itself, shared with the first screen
    look_story.dart    the small chat on the first screen, one per group
    line_icons.dart    plain icons that looks can share
    <id>/hearts.dart   its hearts: small ones, out of a message, all over a chat
    <id>/              one folder per look, with its artwork in assets/looks/<id>

## Adding a look

1. Make `lib/looks/<id>/<id>.dart` with a class that extends `LookKit`. The
   folder has the name of its `family`, which is saved on phones and never
   changes.
2. Add it to `allLooks` twice, beside the others of its group: as it is, and
   `flipped`, its opposite.
3. Run the pictures and compare them with the design:
   `flutter test --no-pub --dart-define=LOOK=<id> tool/look_sheet_test.dart`,
   then open `build/looks/<id>/all.png`.
4. Run the checks:
   `flutter test --no-pub --dart-define=LOOK=<id> test/looks_test.dart`.

The first screen, the opening and the chooser use the look's own parts, so a
new look appears there by itself. Scripts that draw artwork go in `tool`.

A look touches nothing outside its two folders. If it cannot be done with the
parts there are, add a part.

## Changing the app

- **Something new that looks could draw differently**: add it to `LookKit`
  without a default. The build then lists every look that lacks it. Write it for
  each of them, one folder at a time.
- **A new screen**: add it to `lookScreens` in `test/look_screens.dart`. A test
  fails until you do. Every look is then photographed and checked on it.
- **A new icon**: add it to `Cute`. Icons are switches without a default, so
  the build lists the icon sets that lack it.
- **Colours and corners** on screens come from `context.skin`: `onStrong` and
  `onBackdrop` in place of white, `round(18)` and `pill(44)` in place of fixed
  corners. A test looks for the fixed ones.

## Opposites

Use the down arrow beside Nudge, then tap a card to choose a family. The app starts in light mode.
The Dark mode switch in Profile applies to all families. `looksFor` in
`all_looks.dart` gives the three looks for either setting.

Every look comes twice. The opposite has the same shapes, icons, lettering and
hearts with light and dark changed around, and nothing else. It is the same
class with `flipped: true`, never a copy. Choose colours in one place, by
`flipped`, and draw from those. A test checks that one of the pair is light and
the other dark, and that both can be read. A look with colours, like Bubble,
has all of them in its opposite too.

## Rules for every look

- The mark beside the name is the door to hidden chats. It stays there, opens
  the lock, and plainly shows `MarkMood.waiting`.
- The light blue character is the logo of Bubble only. No characters elsewhere.
- The little creatures are a picture somebody chose for one friend, like a photo. Every look shows them.
- Nothing busy behind text. The tests check the contrast of plain colours, but
  not of drawings, so look at the pictures.
- Paint cheaply: no `BackdropFilter`, no blur or `saveLayer` per row, and make
  random patterns once. Chats scroll on old phones.
- Only artwork made for Nudge. Lettering must be free to include, with its
  licence in `assets/fonts/licences`.
- The chat saves a shared theme index. Each look supplies its own wallpaper, picker labels and previews for that index. Hidden mode keeps the look.
