/// <reference types="vite/client" />

// 환경값은 import.meta.env 로 굽지 않는다 — 실행 시점에 /config.json 으로 읽는다(src/config/env.ts).

/** vite.config.ts `define` — package.json version. */
declare const __APP_VERSION__: string
