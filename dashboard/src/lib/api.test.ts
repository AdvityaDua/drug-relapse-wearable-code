import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { clearSession, request, saveTokens } from "./api";
const store = new Map<string, string>();
beforeEach(() => {
  store.clear();
  vi.stubGlobal("sessionStorage", {
    getItem: (k: string) => store.get(k) || null,
    setItem: (k: string, v: string) => store.set(k, v),
    removeItem: (k: string) => store.delete(k),
  });
  vi.stubGlobal("window", new EventTarget());
});
afterEach(() => vi.unstubAllGlobals());
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
describe("authenticated API client", () => {
  it("rotates tokens once for concurrent expired requests", async () => {
    saveTokens({ access: "old", refresh: "refresh-old" });
    let refreshes = 0;
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string, options: any) => {
        if (url.includes("token/refresh")) {
          refreshes++;
          await new Promise((r) => setTimeout(r, 5));
          return json({ access: "new", refresh: "refresh-new" });
        }
        return options.headers.Authorization === "Bearer old"
          ? json({ detail: "expired" }, 401)
          : json({ ok: true });
      }),
    );
    const result = await Promise.all([request("/one"), request("/two")]);
    expect(refreshes).toBe(1);
    expect(result).toEqual([{ ok: true }, { ok: true }]);
    expect(JSON.parse(store.get("nudge.session")!).refresh).toBe("refresh-new");
  });
  it("does not resurrect a signed-out session after a refresh", async () => {
    saveTokens({ access: "old", refresh: "old-refresh" });
    vi.stubGlobal(
      "fetch",
      vi.fn(async (url: string) => {
        if (url.includes("token/refresh")) {
          clearSession();
          return json({ access: "new", refresh: "new-refresh" });
        }
        return json({}, 401);
      }),
    );
    await expect(request("/private")).rejects.toThrow("session changed");
    expect(store.has("nudge.session")).toBe(false);
  });
  it("reports HTML server failures without exposing raw HTML", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(
        async () =>
          new Response("<h1>Bad Request</h1>", {
            status: 400,
            headers: { "Content-Type": "text/html" },
          }),
      ),
    );
    await expect(request("/login", {}, false)).rejects.toThrow("HTTP 400");
  });
  it("preserves server field errors", async () => {
    vi.stubGlobal(
      "fetch",
      vi.fn(async () =>
        json({ email: ["Account awaiting verification."] }, 400),
      ),
    );
    await expect(request("/login", {}, false)).rejects.toThrow(
      "Account awaiting verification",
    );
  });
});
