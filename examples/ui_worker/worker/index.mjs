// Cloudflare Workers JSPI bridge for djugular-ui (`wasm32-unknown-unknown`).
import wasmModule from "./app.wasm";

const enc = new TextEncoder();
const dec = new TextDecoder();

function b64Encode(bytes) {
  if (!bytes || bytes.length === 0) return "";
  let out = "";
  const chunk = 0x8000;
  for (let i = 0; i < bytes.length; i += chunk) {
    out += String.fromCharCode(...bytes.subarray(i, Math.min(i + chunk, bytes.length)));
  }
  return btoa(out);
}

function b64Decode(b64) {
  if (!b64) return new Uint8Array(0);
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

export default {
  async fetch(request, env) {
    let memory;
    let pendingResult = new Uint8Array(0);
    let responseBytes = new Uint8Array(0);

    const readBytes = (ptr, len) => new Uint8Array(memory.buffer, ptr >>> 0, len >>> 0);
    const readStr = (ptr, len) => dec.decode(readBytes(ptr, len));
    const setResult = (obj) => {
      pendingResult = enc.encode(JSON.stringify(obj));
      return pendingResult.length >>> 0;
    };

    const imports = {
      env: {
        edge_now_ms: () => BigInt(Date.now()),
        edge_random_into: (ptr, len) => {
          const slice = readBytes(ptr, len);
          for (let off = 0; off < slice.length; off += 65536) {
            crypto.getRandomValues(slice.subarray(off, Math.min(off + 65536, slice.length)));
          }
        },
        edge_log: (ptr, len) => console.error(readStr(ptr, len)),
        edge_env_var: (ptr, len) => {
          const val = env[readStr(ptr, len)];
          if (typeof val !== "string") return -1;
          pendingResult = enc.encode(val);
          return pendingResult.length | 0;
        },
        edge_call: new WebAssembly.Suspending(() => Promise.resolve(setResult({ ok: false, error: "unused in stateless ui worker" }))),
        edge_read_result: (ptr, len) => {
          readBytes(ptr, len).set(pendingResult.subarray(0, len >>> 0));
          pendingResult = new Uint8Array(0);
        },
        edge_set_response: (ptr, len) => {
          responseBytes = readBytes(ptr, len).slice();
        },
      },
    };

    const instance = await WebAssembly.instantiate(wasmModule, imports);
    const exp = instance.exports;
    memory = exp.memory;
    if (typeof exp.__wasm_call_ctors === "function") exp.__wasm_call_ctors();

    const bodyBytes = new Uint8Array(await request.arrayBuffer());
    const reqHeaders = [];
    request.headers.forEach((v, k) => reqHeaders.push([k, v]));
    const envelope = JSON.stringify({
      method: request.method,
      url: request.url,
      headers: reqHeaders,
      body_b64: b64Encode(bodyBytes),
    });

    const inBytes = enc.encode(envelope);
    const inPtr = inBytes.length > 0 ? (exp.blood_alloc(inBytes.length, 16) >>> 0) : 0;
    if (inBytes.length > 0) new Uint8Array(memory.buffer, inPtr, inBytes.length).set(inBytes);

    try {
      const entry = WebAssembly.promising(exp.djugular_fetch);
      await entry(inPtr, inBytes.length);
    } finally {
      if (inPtr !== 0) exp.blood_free(inPtr, inBytes.length);
    }

    const parsed = JSON.parse(dec.decode(responseBytes));
    const outHeaders = new Headers();
    for (const [k, v] of parsed.headers) outHeaders.append(k, v);
    const nullBody = request.method === "HEAD" || parsed.status === 204 || parsed.status === 304;
    const respInit = { status: parsed.status, headers: outHeaders };
    if (outHeaders.has("content-encoding")) respInit.encodeBody = "manual";
    return new Response(nullBody ? null : b64Decode(parsed.body_b64), respInit);
  },
};
