import { readConfig } from './config.js';
import { startServer } from './server.js';

const config = readConfig(process.env);
const server = await startServer(config);
console.log(`Chat server for ${config.domain} on ${config.host}:${server.port}`);
for (const signal of ['SIGINT', 'SIGTERM'])
  process.once(signal, () => server.stop().then(() => process.exit(0)));
