// A reserved, virtual origin. Every response comes from packaged rawfiles.
import { PluginStore } from './PluginStore';
export const LOCAL_RUNTIME_ORIGIN: string = 'https://origo-runtime.invalid/';

export class LocalRuntimeAssets {
  private static files: string[] = [
    'index.html', 'runner.js', 'worker.js',
    'vendor/pyodide/pyodide.js', 'vendor/pyodide/pyodide.asm.js',
    'vendor/pyodide/pyodide.asm.wasm', 'vendor/pyodide/python_stdlib.zip',
    'vendor/pyodide/pyodide-lock.json', 'vendor/typescript/typescript.js',
    'vendor/lua/index.js', 'vendor/lua/glue.wasm',
    'vendor/sqlite/sqlite3.js', 'vendor/sqlite/sqlite3.wasm'
  ];

  public static respond(url: string): WebResourceResponse {
    const response = new WebResourceResponse();
    const path = url.startsWith(LOCAL_RUNTIME_ORIGIN) ? url.substring(LOCAL_RUNTIME_ORIGIN.length) : '';
    const mime = path.endsWith('.wasm') ? 'application/wasm' :
      path.endsWith('.js') ? 'application/javascript' : path.endsWith('.json') ? 'application/json' :
      path.endsWith('.html') ? 'text/html' : 'application/octet-stream';
    response.setResponseEncoding('utf-8');
    response.setResponseHeader([
      { headerKey: 'Content-Type', headerValue: mime },
      { headerKey: 'Access-Control-Allow-Origin', headerValue: LOCAL_RUNTIME_ORIGIN.slice(0, -1) },
      { headerKey: 'Content-Security-Policy', headerValue: "default-src 'none'; script-src 'self' 'unsafe-eval' 'wasm-unsafe-eval'; worker-src 'self'; connect-src 'self'" }
    ]);
    if (LocalRuntimeAssets.files.includes(path)) {
      try {
        response.setResponseData($rawfile(`runtime/${path}`));
        response.setResponseMimeType(mime);
        response.setResponseCode(200);
        response.setReasonMessage('OK');
        response.setResponseIsReady(true);
        return response;
      } catch (_) { /* Missing packaged assets return a local error. */ }
    }
    if (path.startsWith('plugins/')) {
      try {
        const handle = PluginStore.getInstance().openResource(path);
        if (handle !== undefined) {
          response.setResponseData(handle);
          response.setResponseMimeType(mime);
          response.setResponseCode(200);
          response.setReasonMessage('OK');
          response.setResponseIsReady(true);
          return response;
        }
      } catch (_) {}
    }
    response.setResponseData('Local runtime resource unavailable');
    response.setResponseMimeType('text/plain');
    response.setResponseCode(403);
    response.setReasonMessage('Blocked');
    return response;
  }
}
