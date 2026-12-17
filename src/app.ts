import express from 'express';
import type { ErrorRequestHandler } from 'express';
import helmet from 'helmet';
import { createMetrics } from './metrics.js';
import { getWeather } from './weather.js';

export function createApp(isReady = () => true) {
  const app = express();
  const metrics = createMetrics();

  app.use(helmet());
  app.use(metrics.observe);

  app.get('/', (_req, res) => {
    res.json({ name: 'WeatherOps', message: 'Simulated weather API', routes: ['/health', '/ready', '/weather'] });
  });

  app.get('/health', (_req, res) => {
    res.status(200).json({ status: 'ok' });
  });

  app.get('/ready', (_req, res) => {
    if (!isReady()) {
      res.status(503).json({ status: 'not_ready' });
      return;
    }
    res.json({ status: 'ready' });
  });

  app.get('/weather', (req, res) => {
    const city = req.query.city;
    if (typeof city !== 'string' || city.length > 80 || city.trim() === '') {
      res.status(400).json({ error: 'Provide one city parameter of 1 to 80 characters' });
      return;
    }

    const forecast = getWeather(city);
    if (!forecast) {
      res.status(404).json({ error: 'City not supported' });
      return;
    }
    res.json(forecast);
  });

  app.get('/metrics', metrics.expose);

  app.use((_req, res) => {
    res.status(404).json({ error: 'Route not found' });
  });

  const handleError: ErrorRequestHandler = (_error, _req, res, next) => {
    if (res.headersSent) {
      next(_error);
      return;
    }
    console.error('WeatherOps request failed');
    res.status(500).json({ error: 'Internal server error' });
  };
  app.use(handleError);

  return app;
}
