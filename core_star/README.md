# core_star

Asks, quietly, for a GitHub star. It is a card on the home screen and a row in
Settings. It sends nothing: the buttons open the project page in the GitHub app
or the browser.

## What it does

- The card appears once the app has been installed for 14 days and the app says
  it is ready.
- **Not now** hides it for 7 days. It then appears one more time, with
  **No thanks** in place of **Not now**. That answer is final.
- **Star on GitHub** finishes the card once the page has opened. If nothing on
  the phone can open it, a snackbar says where the page is and the card stays.
- Leaving the card alone is not an answer. It stays until a button is pressed.
- The Settings row is always there.

## Where the answer is kept

In a file in Android's no-backup directory (`Context.getNoBackupFilesDir()`).
Android leaves that directory out of cloud backups and device transfers, so no
app needs backup rules for it, and an app's own backup files hold only what the
app puts in them. A reinstall or a new phone starts again, 14 days later.

This package is an Android plugin for that one path.

## Use it in an app

1. Depend on the package, as on the other core packages:

   ```yaml
   core_star:
     git:
       url: https://github.com/MalicKAbdullah/secure-suite-core.git
       path: core_star
       ref: <commit>
   ```

2. Make one `StarPrompt` for the app:

   ```dart
   final starPromptProvider = Provider<StarPrompt>(
     (_) => StarPrompt(
       const StarProject(
         appName: 'OpenLock',
         owner: 'MalicKAbdullah',
         repo: 'openlock',
       ),
     ),
   );
   ```

3. Put the card on the home screen, where it takes no space until it is due:

   ```dart
   StarCard(prompt: ref.watch(starPromptProvider), ready: ready)
   ```

   `ready` is the one thing the app decides: it is doing its job for this user
   and nothing else on this screen needs attention. Be false while you do not
   know yet, and while another card or warning is visible. In OpenLock it means
   an app is locked, protection is active, and the update check has finished
   with no banner showing. If it depends on something that changes outside the
   app, such as a permission, re-read that when the app resumes.

4. Put the row in Settings:

   ```dart
   StarTile(prompt: ref.watch(starPromptProvider))
   ```

No manifest entry or permission is needed.

Widget tests pass `StarPrompt` a `StarStore` in memory, an `installTime`, a
`now` and a `launch` of their own.

## Previews

`GALLERY=<out dir> flutter test test/star_gallery_test.dart` renders the card
and row in light and dark.
