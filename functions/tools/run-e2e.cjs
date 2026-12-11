const http = require('node:http');
const { spawn } = require('node:child_process');
const net = require('node:net');
const fs = require('node:fs');
const path = require('node:path');

// This deterministic provider belongs only to isolated local tests.
const fixture = http.createServer((_request, response) => {
  response.setHeader('Content-Type', 'application/json');
  response.end(JSON.stringify({ code: 'Ok', routes: [{
    distance: 2100, duration: 420, geometry: 'local-test-geometry',
  }] }));
});
async function availablePort() {
  const server = net.createServer();
  await new Promise((resolve, reject) => { server.on('error', reject); server.listen(0, '127.0.0.1', resolve); });
  const port = server.address().port;
  await new Promise(resolve => server.close(resolve));
  return port;
}
fixture.listen(0, '127.0.0.1', async () => {
  const root = path.resolve(__dirname, '../..');
  const config = JSON.parse(fs.readFileSync(path.join(root, 'firebase.test.json'), 'utf8'));
  // Select fresh ports without interrupting another developer's local services.
  for (const name of ['auth', 'firestore', 'functions', 'storage', 'hub', 'logging']) {
    config.emulators[name].port = await availablePort();
  }
  config.emulators.firestore.websocketPort = await availablePort();
  config.emulators.eventarc = { host: '127.0.0.1', port: await availablePort() };
  config.emulators.tasks = { host: '127.0.0.1', port: await availablePort() };
  const configFile = path.join(root, `.firebase-e2e-${process.pid}.json`);
  fs.writeFileSync(configFile, JSON.stringify(config));
  const clean = () => { fixture.close(); if (fs.existsSync(configFile)) fs.unlinkSync(configFile); };
  const child = spawn(`firebase --config "${configFile}" emulators:exec --project demo-motoya --only auth,firestore,functions,storage "node --test --test-concurrency=1 lib/test/e2e/*.test.js"`, {
    shell: true, stdio: 'inherit', windowsHide: true,
    env: { ...process.env, ROUTING_URL: `http://127.0.0.1:${fixture.address().port}`,
      MOTOYA_FUNCTIONS_EMULATOR_PORT: String(config.emulators.functions.port), JAVA_TOOL_OPTIONS: '-Xmx1024m' },
  });
  child.on('error', error => { console.error(error.message); clean(); process.exitCode = 1; });
  child.on('exit', code => { clean(); process.exitCode = code ?? 1; });
});
fixture.on('error', error => { console.error(error.message); process.exitCode = 1; });
