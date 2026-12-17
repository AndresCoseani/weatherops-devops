import { collectDefaultMetrics, Counter, Histogram, Registry } from '@prometheus-io/client';
import type { RequestHandler } from 'express';

export function createMetrics() {
  const registry = new Registry();
  collectDefaultMetrics({ register: registry });

  const labelNames = ['method', 'route', 'status'] as const;
  const requests = new Counter({
    name: 'http_requests_total',
    help: 'Number of completed HTTP requests',
    labelNames,
    registers: [registry],
  });
  const duration = new Histogram({
    name: 'http_request_duration_seconds',
    help: 'Duration of completed HTTP requests in seconds',
    labelNames,
    registers: [registry],
  });

  const observe: RequestHandler = (req, res, next) => {
    const stopTimer = duration.startTimer();
    res.once('finish', () => {
      const route = req.route ? String(req.route.path) : 'unmatched';
      if (route === '/metrics') return;

      const labels = { method: req.method, route, status: String(res.statusCode) };
      requests.inc(labels);
      stopTimer(labels);
    });
    next();
  };

  const expose: RequestHandler = async (_req, res) => {
    res.set('Content-Type', registry.contentType).send(await registry.metrics());
  };

  return { observe, expose };
}
