// Pure-TypeScript SHA-256 + RFC 2104 HMAC-SHA256 + BTUN1 envelope decryption
// Bit-for-bit compatible with Rust `src/mobile_sync/tunnel.rs` and Swift `TunnelDiscoveryCrypto`.
// Zero reliance on SubtleCrypto quirks so it works identically in iOS standalone PWA, HTTP localhost, and Vitest.

const SHA256_K = new Uint32Array([
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
]);

function rotr(x: number, n: number): number {
  return (x >>> n) | (x << (32 - n));
}

export function sha256Bytes(data: Uint8Array): Uint8Array {
  let h0 = 0x6a09e667;
  let h1 = 0xbb67ae85;
  let h2 = 0x3c6ef372;
  let h3 = 0xa54ff53a;
  let h4 = 0x510e527f;
  let h5 = 0x9b05688c;
  let h6 = 0x1f83d9ab;
  let h7 = 0x5be0cd19;

  const bitLen = data.length * 8;
  const paddedLen = Math.ceil((data.length + 9) / 64) * 64;
  const padded = new Uint8Array(paddedLen);
  padded.set(data);
  padded[data.length] = 0x80;

  const view = new DataView(padded.buffer);
  const hiBits = Math.floor(bitLen / 0x100000000);
  const loBits = bitLen >>> 0;
  view.setUint32(paddedLen - 8, hiBits, false);
  view.setUint32(paddedLen - 4, loBits, false);

  const w = new Uint32Array(64);
  for (let offset = 0; offset < paddedLen; offset += 64) {
    for (let i = 0; i < 16; i++) {
      w[i] = view.getUint32(offset + i * 4, false);
    }
    for (let i = 16; i < 64; i++) {
      const s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
      const s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) >>> 0;
    }

    let a = h0;
    let b = h1;
    let c = h2;
    let d = h3;
    let e = h4;
    let f = h5;
    let g = h6;
    let h = h7;

    for (let i = 0; i < 64; i++) {
      const S1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
      const ch = (e & f) ^ (~e & g);
      const temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) >>> 0;
      const S0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (S0 + maj) >>> 0;

      h = g;
      g = f;
      f = e;
      e = (d + temp1) >>> 0;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) >>> 0;
    }

    h0 = (h0 + a) >>> 0;
    h1 = (h1 + b) >>> 0;
    h2 = (h2 + c) >>> 0;
    h3 = (h3 + d) >>> 0;
    h4 = (h4 + e) >>> 0;
    h5 = (h5 + f) >>> 0;
    h6 = (h6 + g) >>> 0;
    h7 = (h7 + h) >>> 0;
  }

  const out = new Uint8Array(32);
  const ov = new DataView(out.buffer);
  ov.setUint32(0, h0, false);
  ov.setUint32(4, h1, false);
  ov.setUint32(8, h2, false);
  ov.setUint32(12, h3, false);
  ov.setUint32(16, h4, false);
  ov.setUint32(20, h5, false);
  ov.setUint32(24, h6, false);
  ov.setUint32(28, h7, false);
  return out;
}

export function hmacSha256Raw(key: Uint8Array, msg: Uint8Array): Uint8Array {
  const blockSize = 64;
  const keyBlock = new Uint8Array(blockSize);
  if (key.length > blockSize) {
    keyBlock.set(sha256Bytes(key));
  } else {
    keyBlock.set(key);
  }
  const inner = new Uint8Array(blockSize + msg.length);
  for (let i = 0; i < blockSize; i++) inner[i] = keyBlock[i] ^ 0x36;
  inner.set(msg, blockSize);
  const innerHash = sha256Bytes(inner);

  const outer = new Uint8Array(blockSize + 32);
  for (let i = 0; i < blockSize; i++) outer[i] = keyBlock[i] ^ 0x5c;
  outer.set(innerHash, blockSize);
  return sha256Bytes(outer);
}

const utf8Enc = new TextEncoder();
const utf8Dec = new TextDecoder('utf-8', { fatal: false });

export function bytesToHex(bytes: Uint8Array): string {
  const hex = '0123456789abcdef';
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    const b = bytes[i];
    out += hex[(b >> 4) & 0x0f] + hex[b & 0x0f];
  }
  return out;
}

export function hexToBytes(str: string): Uint8Array | null {
  const clean = str.trim();
  if (clean.length % 2 !== 0) return null;
  const out = new Uint8Array(clean.length / 2);
  for (let i = 0; i < clean.length; i += 2) {
    const hi = parseInt(clean[i], 16);
    const lo = parseInt(clean[i + 1], 16);
    if (Number.isNaN(hi) || Number.isNaN(lo)) return null;
    out[i / 2] = (hi << 4) | lo;
  }
  return out;
}

export function constantTimeEq(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

export function isSafeTunnelHost(host: string): boolean {
  const h = host.trim().toLowerCase();
  if (h.length < 8 || h.length > 120) return false;
  if (h.includes('..') || h === 'api.trycloudflare.com') return false;
  if (h.startsWith('.') || h.endsWith('.') || h.startsWith('-') || h.endsWith('-')) return false;
  return /^[a-z0-9.-]+$/.test(h);
}

export interface DiscoveredTunnelEndpoint {
  v: number;
  host: string;
  scheme: string;
  port: number;
  ts: number;
  boot: string;
}

function keystreamXor(keyBytes: Uint8Array, nonceHex: string, data: Uint8Array): Uint8Array {
  const out = new Uint8Array(data.length);
  const nonceBytes = utf8Enc.encode(nonceHex);
  const prefix = utf8Enc.encode('enc|');
  let offset = 0;
  let counter = 0;
  while (offset < data.length) {
    const msg = new Uint8Array(prefix.length + nonceBytes.length + 1 + 4);
    msg.set(prefix, 0);
    msg.set(nonceBytes, prefix.length);
    msg[prefix.length + nonceBytes.length] = 0x7c; // '|'
    const mv = new DataView(msg.buffer);
    mv.setUint32(prefix.length + nonceBytes.length + 1, counter >>> 0, false);
    const block = hmacSha256Raw(keyBytes, msg);
    const take = Math.min(data.length - offset, 32);
    for (let i = 0; i < take; i++) {
      out[offset + i] = data[offset + i] ^ block[i];
    }
    offset += take;
    counter = (counter + 1) >>> 0;
  }
  return out;
}

export function encryptDiscoveryRecord(tunnelKey: string, rec: DiscoveredTunnelEndpoint, fixedNonceHex?: string): string {
  const cleanKey = tunnelKey.trim();
  if (cleanKey.length < 16) throw new Error('Tunnel key too short');
  const keyBytes = utf8Enc.encode(cleanKey);
  const nonceHex = (fixedNonceHex ?? bytesToHex(crypto.getRandomValues(new Uint8Array(16)))).toLowerCase();
  const pt = utf8Enc.encode(JSON.stringify(rec));
  const ct = keystreamXor(keyBytes, nonceHex, pt);
  const ctHex = bytesToHex(ct);
  const macInput = `BTUN1.${nonceHex}.${ctHex}`;
  const tagHex = bytesToHex(hmacSha256Raw(keyBytes, utf8Enc.encode(macInput)));
  return `BTUN1.${nonceHex}.${ctHex}.${tagHex}`;
}

export function decryptDiscoveryRecord(tunnelKey: string, envelope: string): DiscoveredTunnelEndpoint | null {
  const cleanKey = tunnelKey.trim();
  if (cleanKey.length < 16) return null;
  const parts = envelope.trim().split('.');
  if (parts.length !== 4 || parts[0] !== 'BTUN1') return null;
  const nonceHex = parts[1];
  const ctHex = parts[2];
  const tagHex = parts[3].toLowerCase();
  if (nonceHex.length !== 32 || !/^[0-9a-fA-F]+$/.test(nonceHex)) return null;
  if (tagHex.length !== 64 || !/^[0-9a-fA-F]+$/.test(tagHex)) return null;

  const keyBytes = utf8Enc.encode(cleanKey);
  const macInput = `BTUN1.${nonceHex}.${ctHex}`;
  const expectedTag = bytesToHex(hmacSha256Raw(keyBytes, utf8Enc.encode(macInput)));
  if (!constantTimeEq(expectedTag, tagHex)) return null;

  const ctBytes = hexToBytes(ctHex);
  if (!ctBytes) return null;
  const ptBytes = keystreamXor(keyBytes, nonceHex, ctBytes);
  try {
    const rec = JSON.parse(utf8Dec.decode(ptBytes)) as DiscoveredTunnelEndpoint;
    if (!rec || typeof rec.host !== 'string' || !isSafeTunnelHost(rec.host)) return null;
    return {
      v: Number(rec.v) || 1,
      host: rec.host,
      scheme: typeof rec.scheme === 'string' && rec.scheme ? rec.scheme : 'https',
      port: Number(rec.port) > 0 ? Number(rec.port) : 443,
      ts: Number(rec.ts) || 0,
      boot: typeof rec.boot === 'string' ? rec.boot : '',
    };
  } catch {
    return null;
  }
}

export interface PairingQRPayload {
  host: string;
  port: number;
  nonce: string;
  pin: string;
  pcName: string;
  mode: 'cloudflare' | 'tailscale';
  scheme: 'https' | 'http';
  tunnelKey: string;
}

export function parsePairingInput(raw: string): PairingQRPayload | null {
  const trimmed = raw.trim();
  if (!trimmed) return null;

  // 1. JSON format fallback
  if (trimmed.startsWith('{')) {
    try {
      const obj = JSON.parse(trimmed) as Record<string, unknown>;
      const host = String(obj.host ?? '').trim();
      if (!host) return null;
      const isCf = String(obj.mode ?? '').toLowerCase() === 'cloudflare' || host.toLowerCase().endsWith('.trycloudflare.com');
      return {
        host,
        port: Number(obj.port) || (isCf ? 443 : 47821),
        nonce: String(obj.nonce ?? '').trim(),
        pin: String(obj.pin ?? '').replace(/-/g, '').trim(),
        pcName: String(obj.pc ?? obj.pcName ?? 'Windows PC'),
        mode: isCf ? 'cloudflare' : 'tailscale',
        scheme: isCf || String(obj.scheme ?? '').toLowerCase() === 'https' ? 'https' : 'http',
        tunnelKey: String(obj.tk ?? obj.tunnelKey ?? obj.tunnel_key ?? '').trim(),
      };
    } catch {
      return null;
    }
  }

  // 2. Web URL wrapper (`?pair=...` / `#pair=...`) or pasted chat text containing `bridgemobile://pair?...`
  let candidate = trimmed;
  if (/^https?:\/\//i.test(trimmed)) {
    try {
      const wrap = new URL(trimmed);
      const qPair = wrap.searchParams.get('pair');
      if (qPair) {
        candidate = qPair;
      } else if (wrap.hash.startsWith('#pair=')) {
        candidate = decodeURIComponent(wrap.hash.slice('#pair='.length));
      }
    } catch {
      // keep original candidate
    }
  }
  const embeddedMatch = candidate.match(/bridgemobile:\/\/pair\?[^\s"'<>]+/i);
  if (embeddedMatch) {
    candidate = embeddedMatch[0];
  }

  // 3. `bridgemobile://pair?...` URI
  try {
    if (/^bridgemobile:\/\/pair/i.test(candidate)) {
      const normalized = candidate.replace(/^bridgemobile:\/\/pair/i, 'https://bridge.local/pair');
      const u = new URL(normalized);
      const getParam = (keys: string[]): string => {
        for (const k of keys) {
          const val = u.searchParams.get(k);
          if (val !== null) return val;
        }
        return '';
      };
      const host = getParam(['host']).trim();
      if (!host) return null;
      const modeRaw = getParam(['m', 'mode']).toLowerCase();
      const isCf = modeRaw === 'cf' || modeRaw === 'cloudflare' || host.toLowerCase().endsWith('.trycloudflare.com');
      const defaultPort = isCf ? 443 : 47821;
      const parsedPort = parseInt(getParam(['port']) || String(defaultPort), 10);
      return {
        host,
        port: Number.isFinite(parsedPort) && parsedPort > 0 ? parsedPort : defaultPort,
        nonce: getParam(['nonce']).trim(),
        pin: getParam(['pin']).replace(/-/g, '').trim(),
        pcName: getParam(['pc']) || 'Windows PC',
        mode: isCf ? 'cloudflare' : 'tailscale',
        scheme: getParam(['scheme']).toLowerCase() === 'https' || isCf ? 'https' : 'http',
        tunnelKey: getParam(['tk', 'tunnel_key']).trim(),
      };
    }
  } catch {
    return null;
  }

  return null;
}

export const WEB_PASSWORD_PBKDF2_ITERS = 60_000;

export interface DerivedWebPasswordKeys {
  pcId: string;
  passTopic: string;
  passBtunKey: string;
  passAuthProof: string;
}

export function normalizeWebPcId(raw: string): string {
  return raw
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9._-]/g, '')
    .slice(0, 32);
}

/**
 * Standard RFC 2898 PBKDF2-HMAC-SHA256 returning a single 32-byte block (`dkLen = 32`).
 * Prefers WebCrypto `subtle.deriveBits` for hardware speed (< 5ms on iPhone),
 * with a pure-TS fallback matching `src/mobile_sync/tunnel.rs:pbkdf2_hmac_sha256_32`.
 */
export async function pbkdf2HmacSha256_32(
  password: string,
  salt: string,
  iterations = WEB_PASSWORD_PBKDF2_ITERS,
): Promise<Uint8Array> {
  const iters = Math.max(1, Math.floor(iterations));
  const pwdBytes = utf8Enc.encode(password);
  const saltBytes = utf8Enc.encode(salt);

  const subtle = globalThis.crypto?.subtle;
  if (subtle && typeof subtle.importKey === 'function' && typeof subtle.deriveBits === 'function') {
    try {
      const keyMat = await subtle.importKey(
        'raw',
        pwdBytes.slice().buffer as ArrayBuffer,
        'PBKDF2',
        false,
        ['deriveBits'],
      );
      const bits = await subtle.deriveBits(
        {
          name: 'PBKDF2',
          hash: 'SHA-256',
          salt: saltBytes.slice().buffer as ArrayBuffer,
          iterations: iters,
        },
        keyMat,
        256,
      );
      return new Uint8Array(bits);
    } catch {
      // fall through to pure-TS implementation
    }
  }

  const saltBlock = new Uint8Array(saltBytes.length + 4);
  saltBlock.set(saltBytes, 0);
  saltBlock[saltBytes.length] = 0;
  saltBlock[saltBytes.length + 1] = 0;
  saltBlock[saltBytes.length + 2] = 0;
  saltBlock[saltBytes.length + 3] = 1;
  let u = hmacSha256Raw(pwdBytes, saltBlock);
  const t = new Uint8Array(u);
  for (let i = 1; i < iters; i++) {
    u = hmacSha256Raw(pwdBytes, u);
    for (let j = 0; j < 32; j++) {
      t[j] ^= u[j];
    }
  }
  return t;
}

/**
 * Bit-for-bit identical to `src/mobile_sync/tunnel.rs:derive_web_password_keys`.
 */
export async function deriveWebPasswordKeys(
  rawPcId: string,
  password: string,
): Promise<DerivedWebPasswordKeys> {
  const pcId = normalizeWebPcId(rawPcId);
  if (pcId.length < 3) {
    throw new Error('Mã định danh PC phải có từ 3 đến 32 ký tự (chữ không dấu, số, -, _, .).');
  }
  if ([...password].length < 8) {
    throw new Error('Mật khẩu cố định phải có ít nhất 8 ký tự.');
  }
  const salt = `bridge-v2-pass-v1|${pcId}`;
  const master = await pbkdf2HmacSha256_32(password, salt, WEB_PASSWORD_PBKDF2_ITERS);
  const topicMac = bytesToHex(hmacSha256Raw(master, utf8Enc.encode('discovery-topic')));
  const btunMac = bytesToHex(hmacSha256Raw(master, utf8Enc.encode('btun1-envelope-key')));
  const proofMac = bytesToHex(hmacSha256Raw(master, utf8Enc.encode('pair-login-proof')));
  return {
    pcId,
    passTopic: `bv2p_${topicMac.slice(0, 24)}`,
    passBtunKey: btunMac.slice(0, 48),
    passAuthProof: proofMac,
  };
}
