import { cloudflareTest } from "@cloudflare/vitest-plugin";
import { defineConfig } from "vitest/config";

// `wrangler.jsonc` declara estos secretos como obligatorios. Los tests usan
// valores falsos: así no hace falta `.dev.vars` para ejecutarlos ni aparece el
// aviso de "Missing required secrets".
process.env.DISCOGS_KEY ??= "test-discogs-key";
process.env.DISCOGS_SECRET ??= "test-discogs-secret";

// Los tests se ejecutan dentro del runtime de Workers (workerd) con KV y caché
// simulados por Miniflare. No hay red: todo `fetch` saliente está simulado.
export default defineConfig({
  plugins: [
    cloudflareTest({
      wrangler: { configPath: "./wrangler.jsonc" },
      miniflare: {
        // Valores de prueba: los tests nunca leen los secretos reales de `.dev.vars`.
        bindings: {
          DISCOGS_KEY: "test-discogs-key",
          DISCOGS_SECRET: "test-discogs-secret",
        },
      },
    }),
  ],
  test: {
    include: ["test/**/*.test.ts"],
  },
});
