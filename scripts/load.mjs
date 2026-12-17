import { setTimeout as pause } from 'node:timers/promises';

const deadline = Date.now() + 180_000;
const target = 'http://127.0.0.1:18080/weather?city=Cordoba';
let successes = 0;
let failures = 0;

async function sendRequests() {
  while (Date.now() < deadline) {
    try {
      const response = await fetch(target, { signal: AbortSignal.timeout(2000) });
      await response.arrayBuffer();
      if (response.ok) successes++;
      else failures++;
    } catch {
      failures++;
    }
    await pause(20);
  }
}

await Promise.all(Array.from({ length: 16 }, sendRequests));
console.log(`Load finished with ${successes} successful and ${failures} failed requests.`);
if (successes === 0) process.exitCode = 1;
