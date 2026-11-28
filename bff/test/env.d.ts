import type { Env as WorkerEnv } from "../src/env";

// Da tipo al `env` que exporta `cloudflare:workers` dentro de los tests.
declare global {
  namespace Cloudflare {
    interface Env extends WorkerEnv {}
  }
}
