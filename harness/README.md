# The browser harness

Development only. It draws the surfaces `RiddlerA2UI.surface/2` writes with
the official A2UI React renderer in a browser, and proves one submit round
trip against a running host. Every npm package here is a development
dependency, pinned exactly in `package.json` and `package-lock.json`; the
package is `private` and is never published or shipped. The findings are in
`docs/report.md`.

| File | What it is |
|---|---|
| `bridge.exs` | The bridge between a host's GraphQL endpoint and the page: starts a Journey, maps each answer with `RiddlerA2UI`, and sends each action as `submitJourney`. Its own comment lists its routes and environment |
| `index.html`, `src/main.jsx` | The page: the renderer's `MessageProcessor` and `A2uiSurface`, fed by the bridge |
| `proof.mjs` | The proof: drives the page in headless Chromium, takes the screenshots under `docs/screens/`, and writes what it observed as JSON |

## Running it

1. Run a host that serves riddler_graphql 0.2.0 or later at
   `/api/graphql` with a patron registration Path. The report's run used
   the reference embedder, `statifier_examples`, in dev on port 8645.
2. Build the page and fetch the browser:

   ```bash
   cd harness
   npm ci
   npx playwright install chromium
   npm run build
   ```

3. From the repository root, start the bridge (`RA2_ENDPOINT`, `RA2_PORT`
   and `RA2_PATH` override its defaults):

   ```bash
   mix run harness/bridge.exs
   ```

4. In `harness/`, run the proof; open `http://127.0.0.1:8790/` to look at
   the page yourself:

   ```bash
   node proof.mjs /tmp/observations.json
   ```

The proof types only the fixture sentinel defined in `proof.mjs` into the
obscured field, never a real secret, and its observations record whether
that string was found at each place, never the string itself.
