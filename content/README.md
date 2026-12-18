# Updating eye information without rebuilding the APK

The Maktaba (Library) reads `eye_facts_remote.json` from this repo at
runtime:

<https://raw.githubusercontent.com/galaxymushi/askoptsam-eye/main/content/eye_facts_remote.json>

Edit that file on GitHub (web editor or upload). No APK rebuild is needed:
the app fetches the manifest when the Library opens (at most every
30 minutes; pull-to-refresh on the Library forces a fresh fetch) and
keeps the last good copy on-device for offline use.

## Add a fact

Append an entry to `facts`. Required fields (all non-empty):

- `id` — unique slug, e.g. `"new-topic"`
- `titleSw`, `titleEn`, `bodySw`, `bodyEn`, `tipSw`, `tipEn`

Optional: `imageUrl` (public https link to the photo), `art`
(one of `eye screen sun food drop clock moon smoke`), and the detail
sections `whatIsItSw/En`, `causesSw/En` (list), `symptomsSw/En` (list),
`avoidSw/En` (list), `actionsSw/En` (list), `whenToSeeDoctorSw/En`,
`explanationSw/En`.

## Replace a bundled fact

Use the same `id` as a bundled fact (ids live in
`lib/content/eye_facts_extra.dart` and `lib/content/eye_facts.dart`).
The remote version replaces the bundled one.

## Delete / hide a fact

Add the fact's `id` to `hidden`. Bundled and remote facts with that id
are removed from the library. To make it visible again, remove the id.

## Notes

- Invalid entries are skipped; a bad upload can never blank the library.
- `imageUrl` must be a public link (upload the image to this repo or use
  a Wikimedia Commons file page image URL). Without one, the painted
  artwork fallback is shown.
- This file has no effect until it is pushed to the `main` branch of
  `galaxymushi/askoptsam-eye` on GitHub.
