import { fileURLToPath } from "node:url";
import { defineConfig } from "vite";
import react from "@vitejs/plugin-react";
import tailwindcss from "@tailwindcss/vite";
export default defineConfig({
  plugins: [react(), tailwindcss()],
  resolve: { alias: { "@": fileURLToPath(new URL("./src", import.meta.url)) } },
  server: {
    port: 5175,
    proxy: {
      "/api": {
        target:
          process.env.API_PROXY_TARGET ||
          "https://backend.wearable.advitya-dua.dev",
        changeOrigin: true,
        secure: true,
      },
    },
  },
});
