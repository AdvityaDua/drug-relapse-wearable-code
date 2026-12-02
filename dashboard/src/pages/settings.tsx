import { useState, type FormEvent } from "react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { z } from "zod";
import { ShieldCheck, KeyRound, UserRound } from "lucide-react";
import { write } from "../lib/api";
import { formError, type Profile } from "../lib/schemas";
import { Button } from "../components/ui/button";
import { Input, Select } from "../components/ui/fields";
import { SectionHeader, Status } from "../components/common";
function AccountForm({
  fields,
  schema,
  submit,
  success,
}: {
  fields: { name: string; label: string; value?: string; type?: string }[];
  schema: z.ZodType;
  submit: (values: any) => Promise<unknown>;
  success: string;
}) {
  const [validation, setValidation] = useState("");
  const client = useQueryClient();
  const mutation = useMutation({
    mutationFn: submit,
    onSuccess: () => client.invalidateQueries({ queryKey: ["profile"] }),
  });
  function handle(e: FormEvent<HTMLFormElement>) {
    e.preventDefault();
    setValidation("");
    mutation.reset();
    const result = schema.safeParse(
      Object.fromEntries(new FormData(e.currentTarget)),
    );
    if (!result.success) {
      setValidation(formError(result.error));
      return;
    }
    mutation.mutate(result.data);
  }
  return (
    <form className="form-stack" onSubmit={handle}>
      {fields.map((f) => (
        <label className="form-label" key={f.name}>
          {f.label}
          <Input
            name={f.name}
            type={f.type || "text"}
            defaultValue={f.value || ""}
            required
            autoComplete={
              f.type === "password"
                ? f.name === "old_password"
                  ? "current-password"
                  : "new-password"
                : undefined
            }
          />
        </label>
      ))}
      {(validation || mutation.error) && (
        <p className="form-error" role="alert">
          {validation || mutation.error?.message}
        </p>
      )}
      {mutation.isSuccess && (
        <p className="success-note" role="status">
          {success}
        </p>
      )}
      <Button
        type="submit"
        className="self-start"
        disabled={mutation.isPending}
      >
        {mutation.isPending ? "Saving…" : "Save changes"}
      </Button>
    </form>
  );
}
export function SettingsPage({ profile }: { profile: Profile }) {
  const [error, setError] = useState("");
  const verification = useMutation({
    mutationFn: ({ id, is_verified }: { id: number; is_verified: boolean }) =>
      write(
        `/api/auth/admin/doctors/${id}/verification/`,
        { is_verified },
        "PATCH",
      ),
  });
  return (
    <>
      <div className="page-heading">
        <div>
          <span className="eyebrow">ACCOUNT</span>
          <h1>Settings</h1>
          <p>
            Manage your profile, account security, and administrative actions.
          </p>
        </div>
      </div>
      <div className="settings-grid">
        <section className="panel">
          <SectionHeader
            title="Your profile"
            action={<UserRound size={19} />}
          />
          <div className="account-details">
            <span>{profile.email}</span>
            <Status value={profile.is_verified ? "verified" : "unverified"} />
          </div>
          <AccountForm
            fields={[
              {
                name: "first_name",
                label: "First name",
                value: profile.first_name,
              },
              {
                name: "last_name",
                label: "Last name",
                value: profile.last_name,
              },
            ]}
            schema={z.object({
              first_name: z.string().max(150),
              last_name: z.string().max(150),
            })}
            submit={(values) => write("/api/auth/profile/", values, "PUT")}
            success="Profile updated."
          />
        </section>
        <section className="panel">
          <SectionHeader
            title="Change password"
            action={<KeyRound size={19} />}
          />
          <p className="muted text-sm mb-5">
            Use a unique password with at least eight characters. The backend
            applies additional password rules.
          </p>
          <AccountForm
            fields={[
              {
                name: "old_password",
                label: "Current password",
                type: "password",
              },
              { name: "new_password", label: "New password", type: "password" },
              {
                name: "new_password_confirm",
                label: "Confirm new password",
                type: "password",
              },
            ]}
            schema={z
              .object({
                old_password: z.string().min(1),
                new_password: z.string().min(8),
                new_password_confirm: z.string(),
              })
              .refine((v) => v.new_password === v.new_password_confirm, {
                message: "New passwords must match.",
              })}
            submit={(values) => write("/api/auth/change-password/", values)}
            success="Password changed. Use your new password next time you sign in."
          />
        </section>
        <section className="panel">
          <SectionHeader
            title="Doctor verification"
            description="Restricted to authorized staff accounts. The server enforces permissions."
            action={<ShieldCheck size={19} />}
          />
          <form
            className="form-stack"
            onSubmit={(e) => {
              e.preventDefault();
              setError("");
              verification.reset();
              const values = new FormData(e.currentTarget);
              const result = z
                .object({
                  id: z.coerce.number().int().positive(),
                  state: z.enum(["verify", "unverify"]),
                })
                .safeParse({
                  id: values.get("doctor_id"),
                  state: values.get("state"),
                });
              if (!result.success) {
                setError(formError(result.error));
                return;
              }
              verification.mutate({
                id: result.data.id,
                is_verified: result.data.state === "verify",
              });
            }}
          >
            <label className="form-label">
              Doctor account ID
              <Input type="number" name="doctor_id" min={1} required />
            </label>
            <label className="form-label">
              Action
              <Select name="state">
                <option value="verify">Verify account</option>
                <option value="unverify">Remove verification</option>
              </Select>
            </label>
            {(error || verification.error) && (
              <p role="alert" className="form-error">
                {error || verification.error?.message}
              </p>
            )}
            {verification.isSuccess && (
              <p className="success-note" role="status">
                Verification updated.
              </p>
            )}
            <Button
              type="submit"
              disabled={verification.isPending}
              className="self-start"
            >
              {verification.isPending ? "Saving…" : "Update verification"}
            </Button>
          </form>
        </section>
        <section className="panel">
          <SectionHeader title="Create nursing account" description="Staff administrators can create verified nursing accounts for EMA collection." />
          <AccountForm fields={[{name:'first_name', label:'First name'}, {name:'last_name', label:'Last name'}, {name:'email', label:'Email', type:'email'}, {name:'password', label:'Initial password', type:'password'}]}
            schema={z.object({first_name:z.string().trim().min(1), last_name:z.string().trim().min(1), email:z.email(), password:z.string().min(8)})}
            submit={(values) => write('/api/auth/admin/nurses/', values)} success="Nursing account created." />
        </section>
        <section className="panel workspace-info">
          <span className="eyebrow">ABOUT THIS WORKSPACE</span>
          <h2>Nudge Band</h2>
          <p>
            A shared clinical workspace for wearable research and scheduled
            assessments.
          </p>
          <dl>
            <div>
              <dt>Patient access</dt>
              <dd>Shared across authenticated doctors</dd>
            </div>
            <div>
              <dt>AI prediction</dt>
              <dd>Unavailable pending Rajindra collection and validation</dd>
            </div>
            <div>
              <dt>Follow-up delivery</dt>
              <dd>Manual tasks; no automatic alerts</dd>
            </div>
          </dl>
        </section>
      </div>
    </>
  );
}
