import { defineConfig } from "vitest/config";

// Tests en Node, sin red: todo `fetch` saliente está simulado y el almacén de
// imágenes y la caché son dobles en memoria (ver `test/fakes.ts`).
export default defineConfig({
  test: {
    environment: "node",
    include: ["test/**/*.test.ts"],
  },
});
