/// <reference types="vite/client" />

interface ImportMetaEnv {
  readonly VITE_API_BASE_URL?: string
  readonly VITE_GOOGLE_WEB_CLIENT_ID?: string
  readonly VITE_KAKAO_JS_KEY?: string
  readonly VITE_SPEECH_BRIDGE_POLL?: string
}

interface ImportMeta {
  readonly env: ImportMetaEnv
}

/** vite.config.ts `define` — package.json version. */
declare const __APP_VERSION__: string
