import { createApp } from './app.js';

const host = '0.0.0.0';
const port = Number(process.env.PORT ?? '3000');

if (!Number.isInteger(port) || port < 1 || port > 65535) {
  console.error('PORT must be an integer between 1 and 65535.');
  process.exit(1);
}

let ready = false;
let shuttingDown = false;

const server = createApp(() => ready).listen(port, host, () => {
  ready = !shuttingDown;
  console.log(`WeatherOps listening on ${host}:${port}`);
});

server.on('error', (error) => {
  console.error(`Failed to start WeatherOps: ${error.message}`);
  process.exitCode = 1;
});

function shutdown() {
  if (shuttingDown) return;
  shuttingDown = true;
  ready = false;
  console.log('WeatherOps is shutting down');

  const timeout = setTimeout(() => {
    console.error('WeatherOps shutdown timed out');
    process.exit(1);
  }, 5000);
  timeout.unref();

  server.close((error) => {
    clearTimeout(timeout);
    if (error) {
      console.error(`WeatherOps shutdown failed: ${error.message}`);
      process.exitCode = 1;
    }
  });
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
