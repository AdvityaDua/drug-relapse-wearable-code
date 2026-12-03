import { z } from "zod";
const base = (import.meta.env.VITE_API_BASE_URL || "").replace(/\/$/, "");
const tokenSchema = z.object({ access: z.string(), refresh: z.string() });
export class ApiError extends Error {
  constructor(
    public status: number,
    message: string,
  ) {
    super(message);
  }
}
const tokenKey = "nudge.session";
export function tokens() {
  try {
    return tokenSchema.parse(
      JSON.parse(sessionStorage.getItem(tokenKey) || "null"),
    );
  } catch {
    return null;
  }
}
export function saveTokens(value: unknown) {
  sessionStorage.setItem(tokenKey, JSON.stringify(tokenSchema.parse(value)));
}
export function clearSession() {
  sessionStorage.removeItem(tokenKey);
  window.dispatchEvent(new Event("session-ended"));
}
let refreshing: Promise<void> | null = null;
function errorMessage(body: unknown): string {
  if (typeof body === "string") return body;
  if (body && typeof body === "object")
    return Object.entries(body)
      .map(
        ([k, v]) =>
          `${["detail", "message", "non_field_errors"].includes(k) ? "" : k + ": "}${Array.isArray(v) ? v.join(" ") : typeof v === "object" ? JSON.stringify(v) : v}`,
      )
      .join(" · ");
  return "The request could not be completed.";
}
async function refresh() {
  const current = tokens();
  if (!current)
    throw new ApiError(401, "Your session has ended. Please sign in again.");
  const response = await fetch(`${base}/api/auth/token/refresh/`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ refresh: current.refresh }),
  });
  if (!response.ok) {
    clearSession();
    throw new ApiError(401, "Your session has expired. Please sign in again.");
  }
  const result = await response.json();
  if (tokens()?.refresh !== current.refresh)
    throw new ApiError(401, "Your session changed. Please try again.");
  saveTokens(result);
}
export async function request(
  path: string,
  options: RequestInit = {},
  authenticated = true,
  raw = false,
): Promise<any> {
  const perform = () =>
    fetch(`${base}${path}`, {
      ...options,
      cache: "no-store",
      headers: {
        ...(options.body ? { "Content-Type": "application/json" } : {}),
        ...(authenticated && tokens()
          ? { Authorization: `Bearer ${tokens()!.access}` }
          : {}),
        ...options.headers,
      },
    });
  let response: Response;
  try {
    response = await perform();
    if (response.status === 401 && authenticated && tokens()) {
      if (!refreshing)
        refreshing = refresh().finally(() => {
          refreshing = null;
        });
      await refreshing;
      response = await perform();
    }
  } catch (e) {
    if (e instanceof ApiError) throw e;
    throw new ApiError(
      0,
      "Cannot reach the backend. Check the connection and frontend origin configuration.",
    );
  }
  if (response.status === 401 && authenticated) clearSession();
  if (!response.ok) {
    const type = response.headers.get("content-type") || "";
    const body = type.includes("json") ? await response.json() : null;
    throw new ApiError(
      response.status,
      body
        ? errorMessage(body)
        : `Backend returned HTTP ${response.status}. Please check deployment and hostname configuration.`,
    );
  }
  if (raw) return response.blob();
  if (response.status === 204) return null;
  if (!(response.headers.get("content-type") || "").includes("json"))
    throw new ApiError(
      502,
      "The backend returned an unexpected response format.",
    );
  return response.json();
}
export async function get<T extends z.ZodType>(
  path: string,
  schema: T,
): Promise<z.infer<T>> {
  const data = await request(path);
  const result = schema.safeParse(data);
  if (!result.success)
    throw new ApiError(
      502,
      "The backend response does not match the expected API contract.",
    );
  return result.data;
}
export function write(
  path: string,
  data: unknown,
  method = "POST",
  authenticated = true,
) {
  return request(path, { method, body: JSON.stringify(data) }, authenticated);
}
export async function download(path: string, filename: string) {
  const blob = await request(path, {}, true, true);
  const url = URL.createObjectURL(blob);
  const a = document.createElement("a");
  a.href = url;
  a.download = filename;
  a.click();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
}
export function invalidateAll(client: { invalidateQueries: () => unknown }) {
  return client.invalidateQueries();
}
