// Serves the Godot web build. Static files come straight from the assets;
// only requests that match no file reach this Worker. The engine is stored as
// index.wasm.gz (Cloudflare caps a single file at 25 MiB), so a request for
// *.wasm gets the .gz bytes with Content-Encoding: gzip and the browser
// unpacks them.
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.pathname.endsWith(".wasm")) {
      const gz = await env.ASSETS.fetch(new Request(new URL(url.pathname + ".gz", url), request));
      if (gz.ok) {
        const headers = new Headers(gz.headers);
        headers.set("Content-Type", "application/wasm");
        headers.set("Content-Encoding", "gzip");
        headers.delete("Content-Length");
        headers.set("Cache-Control", "public, max-age=3600");
        // the bytes are already gzip: tell the runtime not to encode them again
        return new Response(gz.body, { status: 200, headers, encodeBody: "manual" });
      }
    }
    return env.ASSETS.fetch(request);
  },
};
