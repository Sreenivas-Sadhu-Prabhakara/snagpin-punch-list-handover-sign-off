# SnagPin - punch list, re-inspection and handover sign-off

Part of [Open MSME](https://sreenivas-sadhu-prabhakara.github.io/openmsme/) - open-source software
for micro and small businesses in India and the Philippines.

Explainer page: <https://sreenivas-sadhu-prabhakara.github.io/snagpin-punch-list-handover-sign-off/>

## What it does

A Flutter app for the handover walkthrough. You add the areas the walkthrough covers, attach a floor
plan or a photograph to each one, and pin snags to a point on it. Each snag is assigned to a trade,
marked fixed, re-inspected, and then closed - or reopened later when it comes back. At the end the
app produces a closure report: an A4-ready HTML document with the inspection coverage, every
outstanding item, every snag's full trail, the defect-liability terms you entered off your own
contract, and the client's sign-off.

Three things it does differently from a snag list on paper:

**It keeps "inspected" and "no snags found" apart.** Recording an inspection says somebody walked an
area and looked at it. Raising a snag says a defect was found. These are different claims, and
software that prints the first as if it were the second certifies rooms nobody entered. An area with
no recorded inspection is printed as **NOT INSPECTED** - whether or not snags were raised in it -
with the sentence "this report makes no claim about its condition".

**A fix nobody checked is not a closed snag.** When a trade says it is done, the snag sits in
*fixed, awaiting re-inspection* until somebody records a re-inspection with a pass or a fail. Until
then the closure report lists it as outstanding. There is no state in this app that means "complete
with items outstanding": a signed handover with anything unverified prints as **SIGNED WITH ITEMS
OUTSTANDING** and lists every one.

**Nothing is ever edited away.** The register is append-only and hash-chained. A snag that was
closed, reopened and closed again reads exactly that way, and a re-inspection that failed three
times shows three failures. There is no edit path, no delete path and no back-dating anywhere in the
app.

## Who it's for

Small builders, interior and fit-out contractors, and project management consultants handing over
flats, villas, offices and shops in India and the Philippines. People who run the snag list on paper
or in a group chat today, and who lose a week of final payment every time a client says "you never
showed me that was fixed".

Daily progress evidence - what was done on site on which day - is a different record, kept by the
sibling Open MSME tool
[DPRSnap](https://sreenivas-sadhu-prabhakara.github.io/dprsnap-daily-progress-report/). SnagPin
covers snags, re-inspection and handover sign-off, and does not duplicate it.

## The rules it implements

**SnagPin implements no statutory rule, and cites none.** Defect-liability and handover practice in
India and the Philippines are contractual, not statutory: the terms come from the contract for the
job. Everything in the table below is either this tool's own stated policy or a figure the operator
enters off their own contract. Nothing here was taken from a regulation, and the app invents no
period, form number, section number or deadline.

| Rule | Where it comes from | What the app does |
|---|---|---|
| Defect-liability period and its start date | **Your contract.** Not statute, in either market. | A user-editable parameter labelled "check your contract", with a field for the clause reference. **No default and no suggestion.** Until it is entered *and* the operator ticks that they read it off the contract, every report is stamped DRAFT and sign-off is refused outright. The end date shown is arithmetic on the operator's own figures. |
| A snag is closed only after a passing re-inspection | This tool's own policy | `fixed, awaiting re-inspection` is a separate state from `closed`. Only a recorded re-inspection with `passed: true` closes a snag. |
| Inspection coverage is a separate record from a snag | This tool's own policy | An area with zero `area_inspected` records is reported NOT INSPECTED whatever its snag count. The closure report prints which areas were inspected, by whom and when. |
| A handover is never reported complete while anything is unverified | This tool's own policy | Status is one of `NOT READY FOR HANDOVER`, `READY FOR SIGN-OFF`, `SIGNED WITH ITEMS OUTSTANDING` or `SIGNED - NO ITEMS OUTSTANDING`. There is no fifth value. |
| The register is append-only | This tool's own policy | No record kind means edit, delete or amend. A correction is a new record after the one it corrects. Every status and count is derived by replaying the records; no running total is stored. |
| Recording time comes from the clock | This tool's own policy | `recordedAt` is stamped by the device at the moment of writing and no caller can supply it. Any date a person asserts is a separate, labelled field shown in its own column. |
| Severity labels (`Minor`, `Major`, `Safety`) | This tool's own labels | A label the operator picks. Not a classification from any standard, and the app attaches no rule to it beyond sorting safety items first. |

## Tamper-evidence: what the chain does and does not show

Every record carries a `sha256` hash of the previous record's hash together with its own canonical
content. **Verify the whole register** re-walks the chain and names the first record that no longer
matches, so a record cannot be changed or removed after the fact without it showing. A test proves
this by mutating a record in its serialised form and checking that verification names the index.

The canonical form carries a version tag (`snagpin-entry-v1`) and each record stores the version it
was hashed under, so adding a field in a future release will not make registers already on a device
verify as broken. A record written under a canonical form this build does not know is reported as
*cannot be verified by this build*, never as broken.

**What the chain does not catch.** It does not prove who wrote a record, that a date a person typed
is true, that a photograph shows what it claims, or that the work was done. Anyone who replaces the
whole store can write a fresh chain over it; what they cannot do is quietly edit one record and
leave the rest standing. The app says this wherever it mentions the chain, including on the closure
report.

## The signature: what it actually shows

A signature drawn in the app shows that **somebody drew it on that device at the recorded time**.
It does not check who they are. SnagPin has no way to confirm the signer is the person named, that
they had authority to sign, or that they read what they signed - the name, role and time beside the
signature are what the person operating the device typed in.

That sentence is on the screen while the client signs, printed on the closure report under their
signature, and repeated here and on the explainer page. **This app never describes a captured
signature as verified, authenticated or binding in law**, because it is none of those things. A test
fails the build if those phrases appear in the source. If identity matters on your job, keep
whatever the contract requires alongside it: a wet-ink copy, photo identification, or a witness.

The sign-off record also stores a `sha256` digest of the report it was signed beside, so if the
project or contract details are changed afterwards the report says so on its face.

## Install and run

Flutter 3.44 or newer, and an Android device or emulator.

```sh
git clone https://github.com/Sreenivas-Sadhu-Prabhakara/snagpin-punch-list-handover-sign-off.git
cd snagpin-punch-list-handover-sign-off

flutter pub get
flutter run                 # on a connected device or emulator

flutter test                # 108 tests: the chain, snag states, coverage, the report
flutter analyze             # clean

flutter build apk --release
```

Four packages, each doing something the app cannot do itself: `crypto` (sha256 for the chain),
`shared_preferences` (the one local store), `image_picker` (pick a plan or photo) and
`path_provider` (the app's own private folder). `share_plus` hands the finished report to an app you
choose. There is no state-management package, no HTTP client and no network code of any kind.

### Fonts and the web build

**No web build is published, deliberately.** `flutter build web` fetches CanvasKit from Google's CDN
by default, and Flutter web also fetches a Noto fallback per character for anything outside the
bundled font - an em dash, a middle dot or a curly apostrophe is enough to make the app reach out.
This app has no business making a network request at all, so there is no web build and no bundled
font: on Android the platform's own fonts render the UI.

The root cause is removed as well as the symptom: **every string in `lib/` is ASCII**, enforced by a
test with a pinned allow-list (currently empty), so no character in the UI could pull a font
fallback even if a web build were added later. The explainer page under `docs/` is plain HTML and
CSS served from this repository, with no external font, script or stylesheet, and the closure report
is one self-contained HTML file whose only absolute URI is the SVG XML namespace. All three were
driven in a real browser before release and made **zero external requests**.

## Where the data lives, and who can read it

One JSON document in this app's own `SharedPreferences` store, holding the register and the job
details, plus a private folder (`<app documents>/snagpin-images/`) holding the plans and photographs
you attach. Nothing else, nowhere else.

**Who can read it:** anyone who can unlock the device, and anyone who can read an unencrypted backup
of it. That is the whole list. There is no account, no server, no sync, no analytics and no network
call.

Floor plans and snag photographs show people's homes and sometimes the people in them, so each image
is copied into the app's private folder and named after a `sha256` of its own bytes - the filename
carries no project name, client name, unit number or date. The closure report file is called
`snagpin-closure-report.html` for the same reason. Sharing it hands a file to an app you pick, on
your own device.

If the stored register cannot be parsed, the app **does not** replace it with an empty one. It says
so on every screen, refuses to write anything, and offers to export the raw text so somebody can
look at it. There is deliberately no "clear everything" button: this register is the evidence in a
defect dispute, and an app that can erase it in one tap is an app that eventually will.

## Scope and accuracy - what it does NOT do

- **It does not verify anybody's identity.** See the signature section above.
- **It does not make anyone compliant, certified or cleared.** It records what the people on site
  recorded. It cannot tell whether a walkthrough really happened, how carefully, or whether a
  photograph is of the right room.
- **It states no defect-liability period, retention-release rule or handover requirement of its
  own.** Those come from your contract. The app holds the figures you enter, names the clause you
  cite, and issues nothing but a draft until you confirm you read them there.
- **It is not a project management tool.** No programme, no cost, no payment certificates, no
  procurement, and no daily progress report - that is DPRSnap.
- **There is no cloud sync, no backend and no multi-device sharing.** The register lives on one
  device, so two people cannot keep it at once, and there is **no automatic backup**. If the device
  is lost, wiped or reset, the register goes with it. Share the closure report regularly; it is the
  only copy you will have.
- **An empty list is never "all clear".** No snags recorded means nothing was written down. The
  closure report says so in those words.

## Layout

```
lib/domain/   pure Dart, no Flutter: the chain, the records, the replay, the report, the document
lib/data/     the local store, the image folder, the report file
lib/ui/       the screens
test/         108 tests, including source-level guards on the rules above
docs/         the explainer page published by GitHub Pages
```

## Licence

MIT. See [LICENSE](LICENSE).
