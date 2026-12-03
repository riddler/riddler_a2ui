# Can an official A2UI renderer draw a Riddler screen?

The spike's report, written 2026-12-02 from one proof run on one machine.
It states what was observed and how. It recommends; it decides nothing.

## The answer in short

Yes, for the patron registration screens. The official React renderer drew
both screens of the reference embedder's patron registration Path from the
messages `RiddlerA2UI.surface/2` wrote, a press of its Continue button went
through `submitJourney` and the next screen was drawn, a refused submit's
findings were drawn beside their questions, and the Journey reached done.
Nothing was changed in the reference embedder for it.

What a secret question costs is stated in "What leaks" below. In short: the
value typed into the obscured field sat in plain text in the renderer's
client-side data model, in the field's DOM `value` and in the page's
JavaScript heap until the submit, and it left the page in the action
event's payload of every submit pressed while it was typed, the refused one
included. A copy was still in the page's heap after the next screen was
drawn. Every other place the proof looked was
clean, each named below with how it was looked at. None of this says the
mapping is safe.

## How the proof ran

| Piece | What ran |
|---|---|
| The reference embedder | `statifier_examples` at `4045f97`, from a scratch clone, in dev, on `127.0.0.1:8645`; its GraphQL endpoint `/api/graphql` (riddler 0.10.0, riddler_graphql 0.2.0). Started with its own dev configuration and the asset watchers left out at runtime; no file of it was changed |
| The bridge | `harness/bridge.exs`, run as `mix run harness/bridge.exs` on `127.0.0.1:8790` |
| The renderer | `@a2ui/react` 0.16.1 with `@a2ui/web_core` 0.16.1 and `@a2ui/markdown-it` 0.2.4, React 19.2.9, bundled by esbuild 0.28.2 |
| The browser | headless Chromium 159.0.8154.6, driven by Playwright 1.65.1 (`harness/proof.mjs`) |
| The toolchain | Elixir 1.18.3 on Erlang/OTP 27, Node 26.13.0 |

The bridge is the one piece between the endpoint and the page. It calls
`startJourney` for the Path `patron_registration` under the patron scope of
the session it holds, naming `riddler.screens/1` and `riddler.screens/2` in
`supports` so a `group` and a `row` arrive as containers; it reads the
GraphQL answer back into the presented answer `RiddlerA2UI.surface/2`
takes and hands the page the `createSurface` message. When the renderer
raises an action, the page posts the action payload to the bridge, which
sends its context as `submitJourney`: the screen, the outcome and the
responses. A refused submit comes back as `findings_update/3`'s
`updateDataModel`; any other answer as a `deleteSurface` of the old surface
and a `createSurface` of the next (a renderer holds a surface id once for
its lifetime, so each screen gets a new one).

The proof script typed one value into the obscured field: a fixed fixture
string defined in `harness/proof.mjs`, plainly fake, never a real secret
and never read from the machine. The script records only whether that
string was found at each place it looked; captured text is written with
it replaced by a marker.

The steps, in order: draw the first screen; draw it again at a phone's
width; press Continue with nothing typed (findings); fill the screen in
but for the age, the sentinel in the obscured field, and press Continue
(refused: findings again, with the sentinel typed); fill in the age and
press Continue (the round trip); on the second screen tick the lending
rules and press Register (done).

The proof never hands the sentinel to the page except by typing it: each
check reads what the page holds back out of it and searches it in the
proof's own process, and each heap snapshot is taken before that step's
reads.

## What mapped

Every element on the two screens was drawn with a basic catalog component,
as `RiddlerA2UI`'s moduledoc table lists:

- **Text and headings.** A `heading` drew as an `h1` once the page gave the
  renderer a Markdown renderer (`@a2ui/markdown-it`). In an earlier run of
  the page without one, the renderer drew the Markdown markers as text and
  warned on the console; a host page must supply it.
- **Questions.** Text questions drew as text fields, the date question as a
  date input, the `integer` slider as a slider, the single choice as radio
  buttons with its presented value selected, the many choice as check
  boxes, the agreement as a check box. The values the renderer wrote back
  were accepted by riddler as they came: the age as the string the field
  held, the date as `YYYY-MM-DD`.
- **Buttons and links.** Continue, Register and Back drew as buttons whose
  press raised an action carrying the screen, the outcome and
  `/responses`; Register drew in the primary style. The lending rules link
  drew as a borderless button.
- **A titled card group** drew as a card with its title as a leading text.
- **Findings.** The refused submit's findings ("is required") were drawn
  under their fields, each field marked invalid (`aria-invalid="true"`),
  from one `updateDataModel` of `/findings`. See
  `screens/03-details-findings.png`.
- **The conditional notice** drew the text riddler resolved for it.

## What did not map, or mapped with a loss

- **The screen title** ("Your details", "Your card") is not drawn; the
  adapter lists it in `unmapped`, and the proof recorded exactly that one
  entry in the bridge's answer for each screen.
- **Help text** is not drawn and is not listed in `unmapped`. The three help
  texts on the first screen were checked absent from the page's text.
- **A relative image source.** The logo's `/images/logo.svg` was requested
  from the page's own origin, which answered 404; the renderer drew the
  alt text and the browser logged one console error for the failed load. A
  host must write absolute URLs, or serve the page where they resolve.
- **A single choice's value** is a one-item list in the renderer's data
  model. The action for the second screen carried the card type as a list
  of one string, and the bridge unwrapped it for riddler before
  `submitJourney`; without that, riddler would read a list where it expects
  a string.
- **A level 6 heading** is written as level 5 by the adapter (its tests
  cover it). The fixture has no level 6 heading, so the renderer was not
  observed drawing one.
- **Back, progress.** The adapter lists `back` and `progress` as undrawn
  parts when an answer carries them. The proof recorded both screens'
  answers with `moves.back` false and no `progress`, so neither was
  observed. The second screen's own Back button is a button like any
  other and drew as one.

## What the renderer did with weight and a row

The address row holds the town (`weight` 2) and the postal code (`weight` 1),
aligned to the end. The renderer drew the row as a flex row
(`flex-direction: row`, `flex-wrap: nowrap`, `align-items: flex-end`) and
gave its children `flex: 2 1 0%` and `flex: 1 1 0%`, read from the elements'
`style` attributes and computed styles. The field widths, from each input's
bounding box:

| Viewport width | Town field | Postal code field | Same line |
|---|---|---|---|
| 960 px | 452 px | 226 px | yes |
| 360 px | 191 px | 95 px | yes |

The weights held at both widths, two to one. **The row did not stack** at
a phone's width: it stayed on one line, narrower, with no sideways scroll
of the page (`screens/02-details-narrow.png`). The basic catalog's `Row`
has no stacking width, so a stacked row on a narrow screen would be the
host page's own CSS over the renderer's elements.

## What leaks

The obscured field is an `<input type="password">` the renderer binds to
`/responses/library_pin` in the surface's data model. Each place the proof
looked, what it found, and how it looked:

| Place | Before typing | Typed, before a submit | Typed, after the refused submit | After the next screen was drawn | How it was observed |
|---|---|---|---|---|---|
| The renderer's client-side data model | absent | **the typed plaintext, at `/responses/library_pin`** | **still there**: the field keeps its value | absent: the old surface was deleted and the next surface's data model does not hold it | a data model read (`dataModel.get`, `hasPath`) on every surface the processor holds |
| The obscured field's DOM `value` property | empty | **the typed plaintext** | **the typed plaintext** | no obscured field on the next screen | a DOM read of each password input's `value` |
| The field's `value` attribute, and the serialized DOM | absent | absent | absent | absent | `getAttribute('value')`, and a search of `document.documentElement.outerHTML` |
| The page's visible text, URL and title | absent | absent | absent | absent | `document.body.innerText`, `location.href`, `document.title` |
| The page's JavaScript heap | absent | **present** | **present** | **present**; absent after the following submit | a heap snapshot through the browser's DevTools protocol, searched for the string, each taken after `HeapProfiler.collectGarbage` and before that step's reads of the page |
| The action event's payload, as sent to the bridge | - | - | **the typed plaintext** (the refused press) | **the typed plaintext** (the press that moved on) | the request body captured from the network as the page sent it; in both, the sentinel sits at `context.responses.library_pin` and nowhere else; the payload's keys are `name`, `surfaceId`, `sourceComponentId`, `timestamp` and `context`, and it carries no data model beyond the bound responses |
| A later surface update: the findings `updateDataModel` | - | - | absent | - | the response body captured from the network |
| A later surface update: the next surface's messages | - | - | - | absent | the response body captured from the network |
| The renderer's console and debug output | clean | clean | clean | clean | every console message and page error captured by the proof for the whole run: one error, the logo's 404 |
| The renderer's own warning and error events | none | none | none | none | `onWarning` and `onError` subscribed on every surface |
| localStorage, sessionStorage | empty | empty | empty | empty | every key read |
| IndexedDB, Cache Storage | none | none | none | none | `indexedDB.databases()`, `caches.keys()` |
| Cookies | none | none | none | none | `document.cookie` and the browser context's cookie jar |
| The reference embedder's log and its SQLite store | - | - | - | absent | searched by hand after the runs, not by the proof script: the dev server's whole log output and its database files (main, `-wal`, `-shm`) |
| The bridge's log | - | - | - | absent | searched by hand after the runs; it writes a route and a status per request and never a body |

The plain statement: the typed plaintext sits in the renderer's client-side
data model, and in the field's DOM value, until the submit that moves the
screen on; a refused submit leaves it there. Every press of a button that
raises an action carries it to whatever receives the action, a refused
press included, as it must for the host to check it. The page's heap still
held a copy after the next screen was drawn and a garbage collection ran,
and none after the following submit. The proof did not determine which
object held that copy; the string reached the page only through the
browser's typing, which the heap search cannot tell apart from what the
renderer kept.

Two things read from the renderer's code and documentation rather than
observed: a surface created with `sendDataModel` set makes the renderer
send its whole data model, a typed secret included, with every message to
the agent (the adapter never sets it, and this run's payload carried none);
and the renderer package's README shows an action handler that logs each
action to the console, which, copied by a host, logs the secret.

What the proof did not look at: the browser's form autofill and password
manager (the headless browser runs with none), screen readers and other
assistive technology, browser extensions, crash reports, and any network
hop beyond the bridge, which in a real deployment is where a submit
travels.

## What a real adapter would cost

The mapping itself is the small part: one pure function and its tests. A
real adapter is everything the bridge did here, done properly:

- **A transport.** A client of the host's endpoint that holds the visitor's
  session, names the sets it draws, turns an action into a submit and an
  answer into messages, and keeps the surface ids unique. Here it is a
  proof-quality script with no error handling a visitor would see.
- **The lossy points made whole.** The single choice unwrapped (or the
  mapping changed to bind a single choice to a string), help text drawn
  (the basic catalog has no help slot, so a second `Text` or an
  accessibility description), the screen title, back and progress drawn,
  absolute URLs.
- **The host page.** A Markdown renderer, the renderer's styles, and any
  stacking of rows on narrow screens, all the host's.
- **The secret question.** The client-side exposure stated above holds for
  every host that draws one; and an action handler that never logs, and no
  surface that sets `sendDataModel`.
- **Keeping up.** The renderer moved from 0.16.1 to 0.17.0 eight days after
  the version this proof pinned was published; an adapter depends on a
  pre-1.0 package that changes fast, and on the A2UI 1.0 catalog it writes
  for.
- **Proof in CI.** This proof needs a running embedder and a browser; a
  package would need the same, or a recorded endpoint, in its CI.

## Recommendation

**Keep**: leave this repository as it is, at version 0.0.0, unpublished, as
the record of a mapping that works. Seed a package from it only when a host
asks to draw Riddler screens with an A2UI renderer; that host's answer to
the secret question above is then part of the decision. The reasons: the
mapping drew every element of a real two-screen Path with no renderer of
our own, so dropping it throws away a working answer; but no host has asked
for it, the transport is most of the cost and is not written, the renderer
is pre-1.0 and moving, and the secret question's client-side exposure is a
decision for whoever would ship it.

This is a recommendation. Whether an adapter is ever written, published or
supported is the maintainer's decision.

## Screenshots

None shows a typed secret: the first three were taken before anything was
typed into the obscured field, and the fourth is the next screen.

- `screens/01-details-wide.png` - the first screen at 960 px, before typing.
- `screens/02-details-narrow.png` - the same screen at 360 px: the row on one
  line.
- `screens/03-details-findings.png` - the refused submit's findings drawn.
- `screens/04-card-wide.png` - the second screen, drawn after the round trip.

## Reproducing it

`harness/README.md` says how to run the embedder, the bridge and the proof.
