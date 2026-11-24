// Entry point: reads config from environment variables (12-factor) and starts the server.
const { createApp } = require('./app');

const PORT = Number(process.env.PORT || 3000);
const VERSION = process.env.APP_VERSION || 'dev';

const app = createApp({ version: VERSION });
const server = app.listen(PORT, () => {
  console.log(`task-api ${VERSION} listening on port ${PORT}`);
});

// Graceful shutdown. On a rolling update Kubernetes sends SIGTERM, waits, then SIGKILL.
// 1. report "not ready" so the Service stops sending new requests
// 2. finish the requests already in flight, then exit
// Without this, users see errors during every deployment.
function shutdown(signal) {
  console.log(`${signal} received, shutting down`);
  app.locals.ready = false;
  server.close(() => {
    console.log('all connections closed, bye');
    process.exit(0);
  });
  setTimeout(() => process.exit(1), 10_000).unref(); // never hang forever
}

process.on('SIGTERM', () => shutdown('SIGTERM'));
process.on('SIGINT', () => shutdown('SIGINT'));
