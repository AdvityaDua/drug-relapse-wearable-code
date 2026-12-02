import { useState, type ReactNode } from "react";
import {
  AlertCircle,
  ChevronLeft,
  ChevronRight,
  Inbox,
  LoaderCircle,
} from "lucide-react";
import { useMutation, useQueryClient } from "@tanstack/react-query";
import { z } from "zod";
import { Button } from "./ui/button";
import { Input, Select, Textarea } from "./ui/fields";
import { Modal } from "./ui/dialog";
import { formError } from "../lib/schemas";
export function Badge({
  children,
  tone = "neutral",
}: {
  children: ReactNode;
  tone?: string;
}) {
  return <span className={`badge badge-${tone}`}>{children}</span>;
}
export function Status({ value }: { value: string }) {
  return (
    <Badge
      tone={
        ["approved", "documented", "resolved", "active"].includes(value)
          ? "green"
          : ["declined", "withdrawn", "inactive"].includes(value)
            ? "red"
            : value === "pending" || value === "open"
              ? "amber"
              : "neutral"
      }
    >
      {value.replaceAll("_", " ")}
    </Badge>
  );
}
export function Loading() {
  return (
    <div className="space-y-4" aria-busy="true" aria-label="Loading content">
      {[1, 2, 3].map((i) => (
        <div key={i} className="skeleton" />
      ))}
    </div>
  );
}
export function ErrorState({
  error,
  retry,
}: {
  error: unknown;
  retry?: () => unknown;
}) {
  return (
    <div role="alert" className="error-panel">
      <AlertCircle size={20} />
      <div>
        <strong>We couldn’t load this information</strong>
        <p>
          {error instanceof Error
            ? error.message
            : "An unexpected error occurred."}
        </p>
        {retry && (
          <Button variant="outline" size="sm" onClick={() => retry()}>
            Try again
          </Button>
        )}
      </div>
    </div>
  );
}
export function Empty({
  title = "Nothing here yet",
  description,
  action,
}: {
  title?: string;
  description: string;
  action?: ReactNode;
}) {
  return (
    <div className="empty">
      <Inbox size={28} />
      <h3>{title}</h3>
      <p>{description}</p>
      {action}
    </div>
  );
}
export function Pagination({
  page,
  setPage,
  count,
  hasNext,
  hasPrevious,
}: {
  page: number;
  setPage: (n: number) => void;
  count: number;
  hasNext: boolean;
  hasPrevious: boolean;
}) {
  return (
    <div className="pagination">
      <span>
        {count.toLocaleString()} results · Page {page}
      </span>
      <div>
        <Button
          variant="outline"
          size="sm"
          disabled={!hasPrevious}
          onClick={() => setPage(page - 1)}
        >
          <ChevronLeft /> Previous
        </Button>
        <Button
          variant="outline"
          size="sm"
          disabled={!hasNext}
          onClick={() => setPage(page + 1)}
        >
          Next <ChevronRight />
        </Button>
      </div>
    </div>
  );
}
export type Field = {
  name: string;
  label: string;
  type?: string;
  required?: boolean;
  options?: { value: string; label: string }[];
  hint?: string;
  maxLength?: number;
};
export function Editor({
  title,
  description,
  fields,
  initial = {},
  schema,
  submit,
  label = "Save changes",
  onClose,
}: {
  title: string;
  description?: string;
  fields: Field[];
  initial?: Record<string, unknown>;
  schema: z.ZodType;
  submit: (values: any) => Promise<unknown>;
  label?: string;
  onClose: () => void;
}) {
  const client = useQueryClient();
  const [validation, setValidation] = useState("");
  const mutation = useMutation({
    mutationFn: submit,
    onSuccess: () => {
      client.invalidateQueries();
      onClose();
    },
  });
  return (
    <Modal
      open
      onOpenChange={(v) => {
        if (!v && !mutation.isPending) onClose();
      }}
      title={title}
      description={description}
    >
      <form
        className="form-stack"
        onSubmit={(e) => {
          e.preventDefault();
          setValidation("");
          const values: Record<string, unknown> = {};
          const data = new FormData(e.currentTarget);
          for (const field of fields) {
            const raw = String(data.get(field.name) || "");
            values[field.name] =
              field.type === "date"
                ? raw || null
                : field.type === "number"
                  ? raw
                    ? Number(raw)
                    : null
                  : raw;
          }
          const result = schema.safeParse(values);
          if (!result.success) {
            setValidation(formError(result.error));
            return;
          }
          mutation.mutate(result.data);
        }}
      >
        {fields.map((field) => (
          <label className="form-label" key={field.name}>
            {field.label}
            {field.required ? " *" : ""}
            {field.type === "textarea" || field.type === "json" ? (
              <Textarea
                name={field.name}
                defaultValue={String(initial[field.name] ?? "")}
                required={field.required}
                maxLength={field.maxLength}
              />
            ) : field.options ? (
              <Select
                name={field.name}
                defaultValue={String(
                  initial[field.name] ?? field.options[0]?.value,
                )}
              >
                {field.options.map((o) => (
                  <option key={o.value} value={o.value}>
                    {o.label}
                  </option>
                ))}
              </Select>
            ) : (
              <Input
                name={field.name}
                type={field.type || "text"}
                defaultValue={String(initial[field.name] ?? "")}
                required={field.required}
                maxLength={field.maxLength}
              />
            )}{" "}
            {field.hint && <span className="field-hint">{field.hint}</span>}
          </label>
        ))}
        {(validation || mutation.error) && (
          <p role="alert" className="form-error">
            {validation || mutation.error?.message}
          </p>
        )}
        <div className="form-actions">
          <Button
            variant="outline"
            disabled={mutation.isPending}
            onClick={onClose}
          >
            Cancel
          </Button>
          <Button type="submit" disabled={mutation.isPending}>
            {mutation.isPending && <LoaderCircle className="animate-spin" />}
            {mutation.isPending ? "Saving…" : label}
          </Button>
        </div>
      </form>
    </Modal>
  );
}
export function SectionHeader({
  title,
  description,
  action,
}: {
  title: string;
  description?: string;
  action?: ReactNode;
}) {
  return (
    <div className="section-header">
      <div>
        <h2>{title}</h2>
        {description && <p className="muted text-sm mt-1">{description}</p>}
      </div>
      {action}
    </div>
  );
}
