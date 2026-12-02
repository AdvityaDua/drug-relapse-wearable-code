import { useState, type FormEvent } from "react";
import { useMutation } from "@tanstack/react-query";
import { z } from "zod";
import { Activity, ShieldCheck, Eye, EyeOff, LoaderCircle } from "lucide-react";
import { write, saveTokens } from "../lib/api";
import { loginSchema, profileSchema, formError } from "../lib/schemas";
import { Button } from "../components/ui/button";
import { Input } from "../components/ui/fields";
export function AuthPage({ onLogin }: { onLogin: () => void }) {
  const [mode, setMode] = useState<"login" | "forgot" | "reset">("login");
  const [validation, setValidation] = useState("");
  const [email, setEmail] = useState("");
  const [show, setShow] = useState(false);
  const mutation = useMutation({
    mutationFn: async (data: any) => {
      if (mode === "login") {
        const result = await write("/api/auth/login/", data, "POST", false);
        profileSchema.parse(result.user);
        saveTokens(result.tokens);
        onLogin();
        return;
      }
      return write(
        mode === "forgot"
          ? "/api/auth/forgot-password/"
          : "/api/auth/reset-password/",
        data,
        "POST",
        false,
      );
    },
  });
  function changeMode(value: typeof mode) {
    setMode(value);
    mutation.reset();
    setValidation("");
  }
  function submit(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setValidation("");
    const data = Object.fromEntries(new FormData(e.currentTarget));
    const schema =
      mode === "login"
        ? loginSchema
        : mode === "forgot"
          ? z.object({ email: z.email() })
          : z
              .object({
                email: z.email(),
                code: z.string().regex(/^\d{6}$/, "Enter the six-digit code."),
                new_password: z.string().min(8),
                new_password_confirm: z.string(),
              })
              .refine((v) => v.new_password === v.new_password_confirm, {
                message: "Passwords must match.",
              });
    const result = schema.safeParse(data);
    if (!result.success) {
      setValidation(formError(result.error));
      return;
    }
    mutation.mutate(result.data);
  }
  return (
    <main className="auth-shell">
      <section className="auth-story">
        <a className="brand" href="#/overview">
          <span className="brand-icon">
            <Activity />
          </span>
          nudge<span className="brand-period">.</span>
        </a>
        <div className="auth-copy">
          <span className="eyebrow">CLINICAL RESEARCH WORKSPACE</span>
          <h1>
            A clearer picture.
            <br />A more informed
            <br />
            <em>conversation.</em>
          </h1>
          <p>
            Bring physiological observations, assessment sessions, and clinical
            reviews into one considered workspace.
          </p>
          <div className="signal-art" aria-hidden="true">
            <svg viewBox="0 0 500 100">
              <path
                d="M0 52H80l10-8 12 16 15-8h36l12-35 17 70 16-44 12 9h48l8-10 12 15 15-5h40l11-25 16 54 14-29H500"
                fill="none"
                stroke="currentColor"
                strokeWidth="2"
              />
            </svg>
            <span>OBSERVE · REVIEW · UNDERSTAND</span>
          </div>
        </div>
        <div className="auth-foot">
          <ShieldCheck size={16} /> A research and decision-support platform
        </div>
      </section>
      <section className="auth-form-panel">
        <div className="auth-form">
          <BadgeText />
          {mode === "login" ? (
            <>
              <h2>Welcome back</h2>
              <p>Sign in to your clinical workspace.</p>
            </>
          ) : (
            <>
              <h2>
                {mode === "forgot"
                  ? "Reset your password"
                  : "Choose a new password"}
              </h2>
              <p>
                {mode === "forgot"
                  ? "We’ll email a code if your account exists."
                  : "Enter the code from your email and a new password."}
              </p>
            </>
          )}
          <form onSubmit={submit} className="form-stack">
            <label className="form-label">
              Email address
              <Input
                type="email"
                name="email"
                autoComplete="username"
                placeholder="doctor@hospital.org"
                value={email}
                onChange={(e) => setEmail(e.target.value)}
                required
              />
            </label>
            {mode === "login" ? (
              <>
                <label className="form-label">
                  Password
                  <div className="password-field">
                    <Input
                      type={show ? "text" : "password"}
                      name="password"
                      aria-label="Password"
                      autoComplete="current-password"
                      required
                    />
                    <Button
                      variant="ghost"
                      size="icon"
                      aria-label={show ? "Hide password" : "Show password"}
                      onClick={() => setShow(!show)}
                    >
                      {show ? <EyeOff /> : <Eye />}
                    </Button>
                  </div>
                </label>
                <button
                  type="button"
                  className="text-link self-end"
                  onClick={() => changeMode("forgot")}
                >
                  Forgot password?
                </button>
              </>
            ) : mode === "reset" ? (
              <>
                <label className="form-label">
                  Verification code
                  <Input
                    name="code"
                    inputMode="numeric"
                    autoComplete="one-time-code"
                    maxLength={6}
                    required
                  />
                </label>
                <label className="form-label">
                  New password
                  <Input
                    type="password"
                    name="new_password"
                    autoComplete="new-password"
                    minLength={8}
                    required
                  />
                </label>
                <label className="form-label">
                  Confirm new password
                  <Input
                    type="password"
                    name="new_password_confirm"
                    autoComplete="new-password"
                    required
                  />
                </label>
              </>
            ) : null}
            {(validation || mutation.error) && (
              <p className="form-error" role="alert">
                {validation || mutation.error?.message}
              </p>
            )}
            {mutation.isSuccess && mode !== "login" && (
              <p className="success-note" role="status">
                {mode === "forgot"
                  ? "If your account exists, a reset code has been sent."
                  : "Your password has been reset. You can sign in now."}
              </p>
            )}
            <Button
              type="submit"
              className="w-full"
              disabled={mutation.isPending}
            >
              {mutation.isPending && <LoaderCircle className="animate-spin" />}
              {mode === "login"
                ? "Sign in to workspace"
                : mode === "forgot"
                  ? "Send reset code"
                  : "Reset password"}
            </Button>
            {mode === "forgot" && (
              <Button variant="outline" onClick={() => changeMode("reset")}>
                I have a verification code
              </Button>
            )}
            {mode !== "login" && (
              <Button variant="ghost" onClick={() => changeMode("login")}>
                Back to sign in
              </Button>
            )}
          </form>
          <div className="auth-note">
            Access is available to authorized doctors. Contact your study
            administrator if your account is awaiting verification.
          </div>
        </div>
        <span className="auth-bottom">Nudge Band · Clinical workspace</span>
      </section>
    </main>
  );
}
function BadgeText() {
  return <span className="auth-label">DOCTOR PORTAL</span>;
}
