import { readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';

export const openApi = JSON.parse(readFileSync(join(__dirname, '../../openapi.json'), 'utf8'));

/** Whitelist prevents paths outside Swagger's static assets. */
export function swaggerAsset(path: string): string | null {
  const match = /^\/docs\/(swagger-ui\.css|swagger-ui-bundle\.js|swagger-ui-standalone-preset\.js)$/.exec(path);
  return match ? join(dirname(require.resolve('swagger-ui-dist/package.json')), match[1]) : null;
}

export function swaggerHtml(trailingSlash = false): string {
  const prefix = trailingSlash ? '' : 'docs/';
  return `<!doctype html><html lang="es"><head><meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>MotoYa · API Sprint 2</title><link rel="stylesheet" href="${prefix}swagger-ui.css">
    </head><body><div id="swagger-ui"></div>
    <script src="${prefix}swagger-ui-bundle.js"></script><script>
    SwaggerUIBundle({url:'${prefix}../openapi.json',dom_id:'#swagger-ui',persistAuthorization:false,validatorUrl:null});
    </script></body></html>`;
}
