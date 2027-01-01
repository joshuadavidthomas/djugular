// Cloudflare Workers JSPI bridge for djugular-camp (`wasm32-unknown-unknown` + D1 + hourly Cron reset).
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

function decodeD1Param(v) {
  if (v && typeof v === "object" && typeof v.__b64__ === "string") {
    return b64Decode(v.__b64__);
  }
  return v;
}

function encodeD1Cell(v) {
  if (v instanceof Uint8Array) return { __b64__: b64Encode(v) };
  if (v instanceof ArrayBuffer) return { __b64__: b64Encode(new Uint8Array(v)) };
  if (Array.isArray(v)) return { __b64__: b64Encode(Uint8Array.from(v)) };
  return v;
}

async function instantiate(env) {
  let memory;
  let pendingResult = new Uint8Array(0);
  let responseBytes = new Uint8Array(0);

  const readBytes = (ptr, len) => new Uint8Array(memory.buffer, ptr >>> 0, len >>> 0);
  const readStr = (ptr, len) => dec.decode(readBytes(ptr, len));
  const setResult = (obj) => {
    pendingResult = enc.encode(JSON.stringify(obj));
    return pendingResult.length >>> 0;
  };

  const handleCall = async (op, payload) => {
    try {
      const req = JSON.parse(payload);
      switch (op) {
        case "d1_query": {
          const db = env[req.binding];
          if (!db) throw new Error("missing D1 binding: " + req.binding);
          const params = (req.params || []).map(decodeD1Param);
          const stmt = params.length > 0 ? db.prepare(req.sql).bind(...params) : db.prepare(req.sql);
          if (req.want_rows) {
            const raw = await stmt.raw({ columnNames: true });
            const columns = raw.length > 0 ? raw[0] : [];
            const rows = raw.length > 1 ? raw.slice(1).map((r) => r.map(encodeD1Cell)) : [];
            return setResult({ ok: true, columns, rows, changes: 0 });
          }
          const res = await stmt.run();
          const changes = Number(res?.meta?.changes ?? 0);
          return setResult({ ok: true, columns: [], rows: [], changes });
        }
        default:
          return setResult({ ok: false, error: "unsupported edge op: " + op });
      }
    } catch (e) {
      return setResult({ ok: false, error: e instanceof Error ? e.message : String(e) });
    }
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
      edge_call: new WebAssembly.Suspending((opPtr, opLen, payPtr, payLen) => {
        const op = readStr(opPtr, opLen);
        const payload = readStr(payPtr, payLen);
        return handleCall(op, payload);
      }),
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
  return { exp, getMemory: () => memory, getResponseBytes: () => responseBytes };
}

export default {
  async fetch(request, env) {
    const { exp, getMemory, getResponseBytes } = await instantiate(env);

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
    if (inBytes.length > 0) new Uint8Array(getMemory().buffer, inPtr, inBytes.length).set(inBytes);

    try {
      const entry = WebAssembly.promising(exp.djugular_fetch);
      await entry(inPtr, inBytes.length);
    } finally {
      if (inPtr !== 0) exp.blood_free(inPtr, inBytes.length);
    }

    const parsed = JSON.parse(dec.decode(getResponseBytes()));
    const outHeaders = new Headers();
    for (const [k, v] of parsed.headers) outHeaders.append(k, v);
    const nullBody = request.method === "HEAD" || parsed.status === 204 || parsed.status === 304;
    const respInit = { status: parsed.status, headers: outHeaders };
    if (outHeaders.has("content-encoding")) respInit.encodeBody = "manual";
    return new Response(nullBody ? null : b64Decode(parsed.body_b64), respInit);
  },

  async scheduled(_event, env, _ctx) {
    const { exp } = await instantiate(env);
    const reset = WebAssembly.promising(exp.djugular_reset);
    const code = await reset();
    if (code !== 0) {
      throw new Error("djugular_reset exited with code " + code);
    }
  },
};
