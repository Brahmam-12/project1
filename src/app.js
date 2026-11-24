// The Express app, WITHOUT app.listen(). Tests import createApp() and start it on a random
// port; server.js is the only file that listens on a real port. This split is what makes
// the API testable in CI without a running server.
const express = require('express');
const { createStore } = require('./store');

function createApp({ version = 'dev', store = createStore() } = {}) {
  const app = express();
  app.disable('x-powered-by'); // do not advertise the framework (security scanners flag this)
  app.use(express.json({ limit: '10kb' }));

  // Kubernetes probes
  //   /health = liveness  : "is the process alive?"  failing -> container is restarted
  //   /ready  = readiness : "can I take traffic?"    failing -> removed from the Service
  app.locals.ready = true;
  app.get('/health', (req, res) => res.json({ status: 'ok' }));
  app.get('/ready', (req, res) => {
    if (!app.locals.ready) return res.status(503).json({ status: 'shutting-down' });
    res.json({ status: 'ready' });
  });

  // Which build is running? The pipeline sets APP_VERSION = git commit SHA.
  // The staging smoke test checks this to prove the NEW version is live.
  app.get('/version', (req, res) => res.json({ version }));

  // ---- Tasks API ----
  app.get('/api/tasks', (req, res) => res.json(store.list()));

  app.get('/api/tasks/:id', (req, res) => {
    const task = store.get(Number(req.params.id));
    if (!task) return res.status(404).json({ error: 'task not found' });
    res.json(task);
  });

  app.post('/api/tasks', (req, res) => {
    const error = validateTitle(req.body?.title);
    if (error) return res.status(400).json({ error });
    res.status(201).json(store.create(req.body.title.trim()));
  });

  app.patch('/api/tasks/:id', (req, res) => {
    const changes = {};
    if (req.body?.title !== undefined) {
      const error = validateTitle(req.body.title);
      if (error) return res.status(400).json({ error });
      changes.title = req.body.title.trim();
    }
    if (req.body?.done !== undefined) {
      if (typeof req.body.done !== 'boolean') return res.status(400).json({ error: 'done must be true or false' });
      changes.done = req.body.done;
    }
    const task = store.update(Number(req.params.id), changes);
    if (!task) return res.status(404).json({ error: 'task not found' });
    res.json(task);
  });

  app.delete('/api/tasks/:id', (req, res) => {
    if (!store.remove(Number(req.params.id))) return res.status(404).json({ error: 'task not found' });
    res.status(204).end();
  });

  // ---- errors: always JSON, never a stack trace to the client ----
  app.use((req, res) => res.status(404).json({ error: `no route ${req.method} ${req.path}` }));

  // Express treats a function with 4 arguments as the error handler (_next is unused but required)
  app.use((err, req, res, _next) => {
    if (err.type === 'entity.parse.failed') return res.status(400).json({ error: 'invalid JSON body' });
    if (err.type === 'entity.too.large') return res.status(413).json({ error: 'body too large' });
    console.error(err);
    res.status(500).json({ error: 'internal error' });
  });

  return app;
}

function validateTitle(title) {
  if (typeof title !== 'string' || title.trim() === '') return 'title is required';
  if (title.length > 200) return 'title must be at most 200 characters';
  return null;
}

module.exports = { createApp };
