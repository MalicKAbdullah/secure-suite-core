# What's new

How every app tells people what changed. The same words appear in the app, on
the release page and in app stores.

## Where it shows

- **Update card**, on the home page: the version, "See what's new", "Remind
  later" and "Update now". The changes open on their own page.
- **Settings, About**: a "What's new" row directly above "Check for updates".
  It opens every version, newest first, and works offline.
- **Release page**: "What's new" comes first, then which file to download.

## The file

Each app ships `assets/whats_new.md`:

```markdown
## 1.17.0 (2027-01-02)

### New

- **Lend mode**: Hand over your phone with only the apps you choose open.

### Improved

- Long lists scroll more smoothly.

### Fixed

- A schedule that is off stays off when you edit it.
```

New, Improved and Fixed always come in this order. Leave out the ones a
version does not have. The release workflow puts the newest version's part on
the release page. The store text in `fastlane` holds the same words without
Markdown; `WhatsNew.problems` checks both in each app's tests.

## What to write

- Only what a person using the app would notice. Leave out tests, documents,
  code changes and version bumps.
- One line per change, most useful first.
- New: name the feature in bold, then say what it lets you do.
- Improved: say what is better now.
- Fixed: say what works now. Say what went wrong only when it helps people
  recognise it.
- Everyday words, present tense, speaking to "you". No file, class or library
  names.
- If people must do something, say so in the line it belongs to.
