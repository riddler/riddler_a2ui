// The harness page: draws the A2UI messages the bridge answers with the
// official React renderer, and hands each action back to the bridge.
// Development only. It keeps nothing of its own: no storage, no logging,
// no copy of a surface's data model or of an action.
import {useEffect, useState} from 'react';
import {createRoot} from 'react-dom/client';
import {MessageProcessor} from '@a2ui/web_core';
import {basicCatalog} from '@a2ui/web_core/catalogs/basic/v1';
import {A2uiSurface, MarkdownContext} from '@a2ui/react';
import {renderMarkdown} from '@a2ui/markdown-it';
import {injectStyles} from '@a2ui/react/styles';

injectStyles();

const status = text => {
  document.getElementById('status').textContent = text;
};

async function post(route, body) {
  const response = await fetch(route, {
    method: 'POST',
    headers: {'content-type': 'application/json'},
    body: JSON.stringify(body ?? {}),
  });
  return response.json();
}

function apply(processor, answer) {
  processor.processMessages(answer.messages);
  status(`${answer.state}${answer.screen ? ` ${answer.screen}` : ''}; unmapped ${answer.unmapped.length}`);
}

const processor = new MessageProcessor([basicCatalog], async action => {
  status('submitting');
  apply(processor, await post('/bridge/action', action));
});

// Read by the proof script, which asks yes-or-no questions of the live
// renderer; the page itself never reads through it.
window.__harness = {processor};

function App() {
  const [surfaces, setSurfaces] = useState([]);

  useEffect(() => {
    const sync = () => setSurfaces(Array.from(processor.model.surfacesMap.values()));
    const created = processor.onSurfaceCreated(sync);
    const deleted = processor.onSurfaceDeleted(sync);
    post('/bridge/start').then(answer => apply(processor, answer));
    return () => {
      created.unsubscribe();
      deleted.unsubscribe();
    };
  }, []);

  return (
    <MarkdownContext.Provider value={renderMarkdown}>
      <div className="a2ui-container">
        {surfaces.map(surface => (
          <A2uiSurface key={surface.id} surface={surface} />
        ))}
      </div>
    </MarkdownContext.Provider>
  );
}

createRoot(document.getElementById('root')).render(<App />);
