import request from 'supertest';
import { expect, test } from 'vitest';
import { createApp } from '../src/app.js';

test('GET /health returns status ok', async () => {
  await request(createApp())
    .get('/health')
    .expect('Content-Type', /json/)
    .expect(200, { status: 'ok' });
});

test('GET / lists the public routes', async () => {
  const response = await request(createApp()).get('/').expect(200);
  expect(response.body.routes).toEqual(['/health', '/ready', '/weather']);
});

test('GET /ready responds according to application readiness', async () => {
  let ready = true;
  const app = request(createApp(() => ready));
  await app.get('/ready').expect(200, { status: 'ready' });
  ready = false;
  await app.get('/ready').expect(503, { status: 'not_ready' });
  await app.get('/health').expect(200, { status: 'ok' });
});

test.each([
  ['  CÓRDOBA  ', 'Cordoba', 24, 'sunny'],
  ['BUENOS   AIRES', 'Buenos Aires', 21, 'cloudy'],
  ['Mendoza', 'Mendoza', 26, 'clear'],
])('GET /weather normalizes %s', async (city, expectedCity, temperatureC, condition) => {
  await request(createApp()).get('/weather').query({ city }).expect(200, {
    city: expectedCity,
    temperatureC,
    condition,
    source: 'simulated',
  });
});

test.each([
  '', '?city=', '?city=%20', '?city=Cordoba&city=Mendoza', '?city[]=Cordoba', `?city=${'a'.repeat(81)}`,
])('GET /weather rejects invalid input (%s)', async (query) => {
  await request(createApp()).get(`/weather${query}`).expect(400);
});

test('GET /weather returns a JSON 404 for an unknown city', async () => {
  await request(createApp()).get('/weather?city=Unknown').expect(404, { error: 'City not supported' });
});

test('An unknown route returns a JSON 404', async () => {
  await request(createApp()).get('/missing').expect(404, { error: 'Route not found' });
});

test('GET /metrics exposes HTTP metrics without city or unmatched path labels', async () => {
  const app = request(createApp());
  await app.get('/weather?city=Cordoba').expect(200);
  await app.get('/missing').expect(404);
  await app.get('/metrics').expect(200);

  const response = await app.get('/metrics').expect('Content-Type', /text\/plain/).expect(200);
  expect(response.text).toContain('http_requests_total{method="GET",route="/weather",status="200"} 1');
  expect(response.text).toContain('http_requests_total{method="GET",route="unmatched",status="404"} 1');
  expect(response.text).toContain('http_request_duration_seconds_bucket');
  expect(response.text).not.toMatch(/Cordoba|\/missing|route="\/metrics"/);
});
