import '@testing-library/jest-dom/vitest';

if (typeof window !== 'undefined' && !window.matchMedia) {
  window.matchMedia = () => ({
    matches: false,
    media: '',
    onchange: null,
    addListener: () => {},
    removeListener: () => {},
    addEventListener: () => {},
    removeEventListener: () => {},
    dispatchEvent: () => false,
  });
}

if (typeof HTMLElement !== 'undefined' && !HTMLElement.prototype.scrollIntoView) {
  HTMLElement.prototype.scrollIntoView = () => {};
}

// Node 22 provides built-in global WebSocket (undici). Stub it by default so jsdom tests
// never trigger real localhost ECONNREFUSED races on Ubuntu CI.
class InertTestWebSocket {
  static CONNECTING = 0;
  static OPEN = 1;
  static CLOSING = 2;
  static CLOSED = 3;
  readyState = 1;
  onopen: (() => void) | null = null;
  onmessage: ((ev: { data: string }) => void) | null = null;
  onclose: (() => void) | null = null;
  onerror: (() => void) | null = null;
  send() {}
  close() {}
  addEventListener() {}
  removeEventListener() {}
}

if (typeof globalThis !== 'undefined') {
  (globalThis as unknown as { WebSocket: unknown }).WebSocket = InertTestWebSocket;
}
if (typeof window !== 'undefined') {
  (window as unknown as { WebSocket: unknown }).WebSocket = InertTestWebSocket;
}
