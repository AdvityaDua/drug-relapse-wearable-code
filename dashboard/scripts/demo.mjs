import { spawn } from "node:child_process";
import { fileURLToPath } from "node:url";
import path from "node:path";
const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const python =
  process.env.NUDGE_PYTHON || path.join(root, "../.venv/bin/python");
const children = [];
const stop = () => {
  children.forEach((child) => child.kill("SIGTERM"));
};
for (const signal of ["SIGINT", "SIGTERM"])
  process.on(signal, () => {
    stop();
    process.exit(0);
  });
const backend = spawn(python, [path.join(root, "scripts/demo_backend.py")], {
  cwd: root,
  stdio: "inherit",
});
children.push(backend);
backend.on("error", (error) => {
  console.error("Cannot start the demo backend:", error.message);
  stop();
  process.exit(1);
});
let ready = false;
for (let i = 0; i < 80; i++) {
  try {
    const response = await fetch("http://127.0.0.1:8765/api/auth/login/");
    if (response.status === 405) {
      ready = true;
      break;
    }
  } catch {}
  await new Promise((resolve) => setTimeout(resolve, 250));
}
if (!ready) {
  console.error("Demo backend did not start.");
  stop();
  process.exit(1);
}
const vite = spawn(
  process.execPath,
  [
    path.join(root, "node_modules/vite/bin/vite.js"),
    "--host",
    "127.0.0.1",
    "--strictPort",
  ],
  {
    cwd: root,
    env: {
      ...process.env,
      API_PROXY_TARGET: "http://127.0.0.1:8765",
      VITE_API_BASE_URL: "",
      VITE_DEMO_MODE: "true",
    },
    stdio: "inherit",
  },
);
children.push(vite);
vite.on("error", (error) => {
  console.error(error);
  stop();
  process.exit(1);
});
vite.on("exit", (code) => {
  stop();
  process.exit(code || 0);
});
