import { useEffect, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { z } from "zod";
import {
  Plus,
  Pencil,
  Check,
  ShieldCheck,
  CalendarDays,
  MessageSquareText,
} from "lucide-react";
import { get, write } from "../lib/api";
import {
  pageSchema,
  sessionSchema,
  consentSchema,
  followUpSchema,
  type Page,
} from "../lib/schemas";
import { date } from "../lib/utils";
import { Button } from "../components/ui/button";
import {
  Editor,
  Empty,
  ErrorState,
  Loading,
  Pagination,
  SectionHeader,
  Status,
  type Field,
} from "../components/common";
type Kind = "sessions" | "consent" | "follow-ups";
type StudyItem = {
  id: number;
  label?: string;
  summary?: string;
  state?: string;
  status?: string;
  protocol_version?: string;
  note?: string;
  context?: Record<string, unknown>;
  scheduled_date?: string | null;
  completed_at?: string | null;
  created_at?: string;
  recorded_at?: string;
  created_by?: number;
  recorded_by?: number;
};
const config = {
  sessions: {
    title: "Assessment sessions",
    description:
      "Scheduled sessions and doctor-entered contextual observations.",
    button: "Add session",
    Icon: CalendarDays,
  },
  consent: {
    title: "Consent records",
    description:
      "A record of staff actions. Follow the study’s approved consent and withdrawal procedures.",
    button: "Record consent",
    Icon: ShieldCheck,
  },
  "follow-ups": {
    title: "Clinical follow-ups",
    description:
      "Manual follow-up items. Creating an item does not send a notification or emergency alert.",
    button: "Add follow-up",
    Icon: MessageSquareText,
  },
};
export function StudyRecords({ id, kind }: { id: number; kind: Kind }) {
  const [page, setPage] = useState(1);
  const [editing, setEditing] = useState<StudyItem | null | false>(false);
  const client = useQueryClient();
  const cfg = config[kind];
  useEffect(() => {
    setPage(1);
    setEditing(false);
  }, [kind, id]);
  const query = useQuery({
    queryKey: [kind, id, page],
    queryFn: async (): Promise<Page<StudyItem>> => {
      const path = `/api/data/patients/${id}/${kind}/?page=${page}`;
      if (kind === "sessions") return get(path, pageSchema(sessionSchema));
      if (kind === "consent") return get(path, pageSchema(consentSchema));
      return get(path, pageSchema(followUpSchema));
    },
  });
  const complete = useMutation({
    mutationFn: ({ item, values }: { item: StudyItem; values: unknown }) =>
      write(`/api/data/patients/${id}/${kind}/${item.id}/`, values, "PATCH"),
    onSuccess: () => client.invalidateQueries(),
  });
  const fields: Field[] =
    kind === "sessions"
      ? [
          {
            name: "label",
            label: "Session label",
            required: true,
            maxLength: 120,
          },
          { name: "scheduled_date", label: "Scheduled date", type: "date" },
          {
            name: "notes",
            label: "Session observations",
            type: "textarea",
            hint: "Use the approved study protocol when recording patient-reported context.",
          },
        ]
      : kind === "consent"
        ? [
            {
              name: "status",
              label: "Consent action",
              options: [
                { value: "documented", label: "Consent documented" },
                { value: "withdrawn", label: "Consent withdrawn" },
              ],
            },
            {
              name: "protocol_version",
              label: "Protocol version",
              required: true,
              maxLength: 80,
            },
            { name: "note", label: "Record note", type: "textarea" },
          ]
        : [
            {
              name: "summary",
              label: "Summary",
              required: true,
              maxLength: 255,
            },
            { name: "note", label: "Details", type: "textarea" },
          ];
  const schema =
    kind === "sessions"
      ? z
          .object({
            label: z.string().trim().min(1).max(120),
            scheduled_date: z.string().nullable(),
            notes: z.string(),
          })
          .transform(({ notes, ...v }) => ({
            ...v,
            context: { ...((editing && editing.context) || {}), notes },
          }))
      : kind === "consent"
        ? z.object({
            status: z.enum(["documented", "withdrawn"]),
            protocol_version: z.string().trim().min(1).max(80),
            note: z.string(),
          })
        : z.object({
            summary: z.string().trim().min(1).max(255),
            note: z.string(),
          });
  return (
    <section className="panel">
      <SectionHeader
        title={cfg.title}
        description={cfg.description}
        action={
          <Button onClick={() => setEditing(null)}>
            <Plus />
            {cfg.button}
          </Button>
        }
      />
      {complete.error && <ErrorState error={complete.error} />}{" "}
      {query.isLoading ? (
        <Loading />
      ) : query.error ? (
        <ErrorState error={query.error} retry={query.refetch} />
      ) : !query.data?.results.length ? (
        <Empty
          title={`No ${kind === "consent" ? "consent records" : kind === "sessions" ? "sessions" : "follow-ups"} yet`}
          description={cfg.description}
          action={
            <Button variant="outline" onClick={() => setEditing(null)}>
              <Plus />
              {cfg.button}
            </Button>
          }
        />
      ) : (
        <>
          <div className="study-list">
            {query.data.results.map((item) => (
              <article key={item.id} className="study-item">
                <div className="study-item-icon">
                  <cfg.Icon size={20} />
                </div>
                <div className="study-item-main">
                  <div className="flex gap-3 items-center flex-wrap">
                    <h3>
                      {item.label ||
                        item.summary ||
                        `Protocol ${item.protocol_version}`}
                    </h3>
                    <Status
                      value={
                        item.status ||
                        item.state ||
                        (item.completed_at ? "completed" : "scheduled")
                      }
                    />
                  </div>
                  <p>
                    {kind === "sessions"
                      ? typeof item.context?.notes === "string"
                        ? item.context.notes
                        : "No observations recorded."
                      : item.note || "No note provided."}
                  </p>
                  <small>
                    {kind === "sessions"
                      ? `Scheduled ${date(item.scheduled_date)}${item.completed_at ? ` · Completed ${date(item.completed_at, true)}` : ""}`
                      : `Recorded ${date(item.recorded_at || item.created_at, true)}`}{" "}
                    · Doctor #{item.created_by || item.recorded_by}
                  </small>
                  {kind === "sessions" &&
                    item.context &&
                    Object.keys(item.context).filter((k) => k !== "notes")
                      .length > 0 && (
                      <details>
                        <summary>Additional session context</summary>
                        <pre className="context-json">
                          {JSON.stringify(item.context, null, 2)}
                        </pre>
                      </details>
                    )}
                </div>
                <div className="row-actions">
                  {kind !== "consent" && (
                    <Button
                      variant="ghost"
                      size="icon"
                      aria-label={`Edit ${item.label || item.summary}`}
                      onClick={() => setEditing(item)}
                    >
                      <Pencil />
                    </Button>
                  )}
                  {kind === "sessions" && !item.completed_at && (
                    <Button
                      variant="outline"
                      size="sm"
                      disabled={complete.isPending}
                      onClick={() =>
                        complete.mutate({
                          item,
                          values: { completed_at: new Date().toISOString() },
                        })
                      }
                    >
                      <Check />
                      Complete
                    </Button>
                  )}
                  {kind === "follow-ups" && (
                    <Button
                      variant="outline"
                      size="sm"
                      disabled={complete.isPending}
                      onClick={() =>
                        complete.mutate({
                          item,
                          values: {
                            state: item.state === "open" ? "resolved" : "open",
                          },
                        })
                      }
                    >
                      {item.state === "open" ? "Resolve" : "Reopen"}
                    </Button>
                  )}
                </div>
              </article>
            ))}
          </div>
          <Pagination
            page={page}
            setPage={setPage}
            count={query.data.count}
            hasNext={!!query.data.next}
            hasPrevious={!!query.data.previous}
          />
        </>
      )}
      {editing !== false && (
        <Editor
          title={
            editing
              ? `Edit ${kind === "sessions" ? "session" : "follow-up"}`
              : cfg.button
          }
          description={
            kind === "consent"
              ? "This records a consent action. It does not replace a signed consent form or enforce access restrictions."
              : cfg.description
          }
          fields={fields}
          initial={
            editing
              ? {
                  ...editing,
                  notes:
                    typeof editing.context?.notes === "string"
                      ? editing.context.notes
                      : "",
                }
              : {}
          }
          schema={schema}
          submit={(values) =>
            write(
              `/api/data/patients/${id}/${kind}/${editing ? editing.id + "/" : ""}`,
              values,
              editing ? "PATCH" : "POST",
            )
          }
          onClose={() => setEditing(false)}
          label={
            editing
              ? "Save changes"
              : kind === "consent"
                ? "Record action"
                : "Create"
          }
        />
      )}
    </section>
  );
}
