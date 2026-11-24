// Unit / API tests with Node's built-in test runner (no extra packages).
// Each test starts the app on a random free port (listen(0)) and calls it with fetch.
const { test, describe, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { createApp } = require('../src/app');

let server;
let base;

before(async () => {
  const app = createApp({ version: 'test-sha' });
  await new Promise((resolve) => {
    server = app.listen(0, resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

after(() => server.close());

async function call(method, path, body) {
  const res = await fetch(base + path, {
    method,
    headers: body === undefined ? {} : { 'content-type': 'application/json' },
    body: body === undefined ? undefined : typeof body === 'string' ? body : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null, headers: res.headers };
}

describe('probes and version', () => {
  test('GET /health -> 200', async () => {
    const res = await call('GET', '/health');
    assert.equal(res.status, 200);
    assert.equal(res.body.status, 'ok');
  });

  test('GET /ready -> 200', async () => {
    assert.equal((await call('GET', '/ready')).status, 200);
  });

  test('GET /version returns the build version', async () => {
    assert.deepEqual((await call('GET', '/version')).body, { version: 'test-sha' });
  });

  test('does not leak the framework name', async () => {
    assert.equal((await call('GET', '/health')).headers.get('x-powered-by'), null);
  });
});

describe('tasks API', () => {
  test('create, read, update, delete a task', async () => {
    const created = await call('POST', '/api/tasks', { title: '  Write the Dockerfile  ' });
    assert.equal(created.status, 201);
    assert.equal(created.body.title, 'Write the Dockerfile'); // trimmed
    assert.equal(created.body.done, false);
    const id = created.body.id;

    assert.equal((await call('GET', `/api/tasks/${id}`)).body.title, 'Write the Dockerfile');

    const list = await call('GET', '/api/tasks');
    assert.ok(list.body.some((t) => t.id === id));

    const updated = await call('PATCH', `/api/tasks/${id}`, { done: true });
    assert.equal(updated.status, 200);
    assert.equal(updated.body.done, true);

    assert.equal((await call('DELETE', `/api/tasks/${id}`)).status, 204);
    assert.equal((await call('GET', `/api/tasks/${id}`)).status, 404);
  });

  test('rejects a missing title', async () => {
    const res = await call('POST', '/api/tasks', {});
    assert.equal(res.status, 400);
    assert.equal(res.body.error, 'title is required');
  });

  test('rejects a title longer than 200 characters', async () => {
    assert.equal((await call('POST', '/api/tasks', { title: 'x'.repeat(201) })).status, 400);
  });

  test('rejects a non-boolean done', async () => {
    const { body } = await call('POST', '/api/tasks', { title: 'a' });
    assert.equal((await call('PATCH', `/api/tasks/${body.id}`, { done: 'yes' })).status, 400);
  });

  test('rejects invalid JSON', async () => {
    const res = await call('POST', '/api/tasks', '{not json');
    assert.equal(res.status, 400);
    assert.equal(res.body.error, 'invalid JSON body');
  });

  test('404 for unknown task and unknown route', async () => {
    assert.equal((await call('GET', '/api/tasks/99999')).status, 404);
    assert.equal((await call('PATCH', '/api/tasks/99999', { done: true })).status, 404);
    assert.equal((await call('DELETE', '/api/tasks/99999')).status, 404);
    assert.equal((await call('GET', '/nope')).status, 404);
  });
});
