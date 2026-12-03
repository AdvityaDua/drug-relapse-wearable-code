import { useEffect, useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { z } from "zod";
import {
  ChevronLeft,
  Download,
  Pencil,
  Archive,
  CalendarDays,
  RotateCcw,
  Plus,
} from "lucide-react";
import { get, request, write, download } from "../lib/api";
import { patientSchema, daySchema } from "../lib/schemas";
import { date } from "../lib/utils";
import { Button } from "../components/ui/button";
import { Select } from "../components/ui/fields";
import { Modal } from "../components/ui/dialog";
import {
  Empty,
  ErrorState,
  Loading,
  SectionHeader,
  Status,
  Editor,
} from "../components/common";
import { PatientEditor } from "../components/patient-editor";
import { ResearchRecording } from "../components/research-recording";
import { Records } from "./records";
import { PatientSummary } from "./patient-summary";
import { StudyRecords } from "./study-records";
import { PatientEMA } from "./ema";
const tabs = [
  ["summary", "Summary"],
  ["records", "Sensor records"],
  ["days", "Collection days"],
  ["sessions", "Assessments"],
  ["ema", "EMAs"],
  ["follow-ups", "Follow-ups"],
  ["consent", "Consent"],
] as const;
type Tab = (typeof tabs)[number][0];
export function PatientDetail({
  id,
  initialTab = "summary",
}: {
  id: number;
  initialTab?: Tab;
}) {
  const [tab, setTab] = useState<Tab>(initialTab);
  const [edit, setEdit] = useState(false);
  const [archive, setArchive] = useState(false);
  const [exportPopulation, setExportPopulation] = useState("approved");
  const client = useQueryClient();
  useEffect(() => {
    setTab(initialTab);
    setArchive(false);
    setEdit(false);
  }, [id, initialTab]);
  const query = useQuery({
    queryKey: ["patient", id],
    queryFn: () => get(`/api/auth/patients/${id}/`, patientSchema),
  });
  const research = useQuery({
    queryKey: ["research-recording-presence", id],
    queryFn: () =>
      get(
        `/api/data/patients/${id}/research-recording/`,
        z.object({ recording: z.object({}).nullable() }),
      ),
    retry: false,
  });
  const exportMutation = useMutation({
    mutationFn: () =>
      download(
        `/api/data/patients/${id}/export/?review=${exportPopulation}`,
        `nudge-patient-${id}-${exportPopulation}.csv`,
      ),
  });
  const activeMutation = useMutation({
    mutationFn: () =>
      query.data?.is_active
        ? request(`/api/auth/patients/${id}/`, { method: "DELETE" })
        : write(`/api/auth/patients/${id}/`, { is_active: true }, "PUT"),
    onSuccess: () => {
      client.invalidateQueries();
      setArchive(false);
    },
  });
  if (query.isLoading) return <Loading />;
  if (query.error)
    return <ErrorState error={query.error} retry={query.refetch} />;
  const patient = query.data!;
  return (
    <>
      <a href="#/patients" className="back-link">
        <ChevronLeft size={15} />
        All patients
      </a>
      <div className="patient-heading">
        <div className="flex gap-4 items-center">
          <span className="patient-avatar patient-avatar-large">
            {patient.name
              .split(" ")
              .map((v) => v[0])
              .slice(0, 2)
              .join("")}
          </span>
          <div>
            <div className="flex items-center gap-3 flex-wrap">
              <h1>{patient.name}</h1>
              <Status value={patient.is_active ? "active" : "inactive"} />
            </div>
            <p className="muted">
              Patient #{String(id).padStart(4, "0")} ·{" "}
              {research.isLoading
                ? "Patient record"
                : research.data?.recording
                  ? "Historical research example"
                  : "Shared clinical record"}
            </p>
          </div>
        </div>
        <div className="heading-actions">
          <Button variant="outline" onClick={() => setEdit(true)}>
            <Pencil />
            Edit patient
          </Button>
          <Button variant="ghost" onClick={() => setArchive(true)}>
            {patient.is_active ? <Archive /> : <RotateCcw />}
            {patient.is_active ? "Deactivate" : "Reactivate"}
          </Button>
        </div>
      </div>
      <section className="profile-strip">
        <div>
          <span>Date of birth</span>
          <strong>{date(patient.date_of_birth)}</strong>
        </div>
        <div>
          <span>Gender</span>
          <strong className="capitalize">
            {patient.gender.replaceAll("_", " ") || "Not specified"}
          </strong>
        </div>
        <div>
          <span>Primary substance</span>
          <strong className="capitalize">
            {patient.substance_type || "Not specified"}
          </strong>
        </div>
        <div>
          <span>Study start</span>
          <strong>{date(patient.study_start_date)}</strong>
        </div>
        <div>
          <span>Device ID</span>
          <strong className="mono">
            {patient.device_id || "Not assigned"}
          </strong>
        </div>
      </section>
      {!patient.is_active ? (
        <div className="panel">
          <Empty
            title="Patient record is inactive"
            description="The profile is preserved. Reactivate this patient to access sensor data and study workflows."
            action={
              <Button onClick={() => setArchive(true)}>
                Reactivate patient
              </Button>
            }
          />
        </div>
      ) : (
        <>
          <div className="patient-subnav">
            <nav className="tabs" aria-label="Patient sections">
              {tabs.map(([value, label]) => (
                <button
                  key={value}
                  type="button"
                  aria-current={tab === value ? "page" : undefined}
                  className={tab === value ? "selected" : ""}
                  onClick={() => setTab(value)}
                >
                  {label}
                </button>
              ))}
            </nav>
            <div className="export-controls">
              <Select
                aria-label="Export population"
                value={exportPopulation}
                onChange={(e) => setExportPopulation(e.target.value)}
              >
                <option value="approved">Approved data</option>
                <option value="all">All data</option>
              </Select>
              <Button
                variant="outline"
                size="sm"
                disabled={exportMutation.isPending}
                onClick={() => exportMutation.mutate()}
              >
                <Download />
                {exportMutation.isPending ? "Preparing…" : "Export CSV"}
              </Button>
            </div>
          </div>
          {exportMutation.error && <ErrorState error={exportMutation.error} />}
          <div className="patient-content">
            {tab === "summary" ? (
              <>
                <PatientSummary id={id} />
                <section className="panel mt-5">
                  <SectionHeader title="Clinical context" />
                  <div className="clinical-context">
                    <div>
                      <h3>Clinical history</h3>
                      <p>
                        {patient.diagnosis_notes ||
                          "No clinical history recorded."}
                      </p>
                    </div>
                    <div>
                      <h3>General notes</h3>
                      <p>{patient.notes || "No notes recorded."}</p>
                    </div>
                  </div>
                </section>
              </>
            ) : tab === "records" ? (
              <Records id={id} />
            ) : tab === "ema" ? (
              <PatientEMA id={id} />
            ) : tab === "days" ? (
              <CollectionDays id={id} />
            ) : (
              <StudyRecords id={id} kind={tab} />
            )}
          </div>
        </>
      )}
      {edit && (
        <PatientEditor patient={patient} onClose={() => setEdit(false)} />
      )}
      <Modal
        open={archive}
        onOpenChange={setArchive}
        title={
          patient.is_active ? "Deactivate patient?" : "Reactivate patient?"
        }
        description={
          patient.is_active
            ? "This will hide the patient from active views for every doctor. Sensor data and study records will be preserved."
            : "The patient will become available to all authenticated doctors again."
        }
      >
        <div className="form-actions mt-6">
          <Button
            variant="outline"
            disabled={activeMutation.isPending}
            onClick={() => setArchive(false)}
          >
            Cancel
          </Button>
          <Button
            variant={patient.is_active ? "destructive" : "default"}
            disabled={activeMutation.isPending}
            onClick={() => activeMutation.mutate()}
          >
            {activeMutation.isPending
              ? "Saving…"
              : patient.is_active
                ? "Deactivate patient"
                : "Reactivate patient"}
          </Button>
        </div>
        {activeMutation.error && (
          <p role="alert" className="form-error">
            {activeMutation.error.message}
          </p>
        )}
      </Modal>
    </>
  );
}
function CollectionDays({ id }: { id: number }) {
  const [add, setAdd] = useState(false);
  const query = useQuery({
    queryKey: ["days", id],
    queryFn: () => get(`/api/data/patients/${id}/days/`, z.array(daySchema)),
  });
  const exporting = useMutation({
    mutationFn: (dayId: number) =>
      download(
        `/api/data/patients/${id}/days/${dayId}/download/`,
        `patient-${id}-collection-${dayId}.json`,
      ),
  });
  return (
    <>
      <ResearchRecording id={id} />
      <section className="panel">
        <SectionHeader
          title="Collection days"
          description="Dates reported during data collection. Study day uses the confirmed enrollment date."
          action={
            <Button onClick={() => setAdd(true)}>
              <Plus />
              Add day
            </Button>
          }
        />
        {exporting.error && <ErrorState error={exporting.error} />}{" "}
        {query.isLoading ? (
          <Loading />
        ) : query.error ? (
          <ErrorState error={query.error} retry={query.refetch} />
        ) : !query.data?.length ? (
          <Empty
            title="No Nudge collection days yet"
            description="Create a collection day or wait for an upload from the companion app."
          />
        ) : (
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Date</th>
                  <th>Day ID</th>
                  <th>Study day</th>
                  <th>Device</th>
                  <th>Readings</th>
                  <th>Download</th>
                </tr>
              </thead>
              <tbody>
                {query.data.map((day) => (
                  <tr key={day.id}>
                    <td>
                      <CalendarDays size={15} className="inline mr-2" />
                      {date(day.date)}
                    </td>
                    <td>#{day.id}</td>
                    <td>
                      {day.study_day === null
                        ? "Not enrolled"
                        : `Day ${day.study_day}`}
                    </td>
                    <td className="mono">{day.device_id || "Not recorded"}</td>
                    <td>{day.reading_count.toLocaleString()}</td>
                    <td>
                      <Button
                        variant="outline"
                        size="sm"
                        disabled={exporting.isPending}
                        onClick={() => exporting.mutate(day.id)}
                      >
                        <Download />
                        JSON
                      </Button>
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        {add && (
          <Editor
            title="Add collection day"
            fields={[
              {
                name: "date",
                label: "Collection date",
                type: "date",
                required: true,
              },
              {
                name: "device_id",
                label: "Wearable device ID",
                maxLength: 100,
              },
            ]}
            schema={z.object({
              date: z.string().min(1),
              device_id: z.string().max(100),
            })}
            submit={(values) => write(`/api/data/patients/${id}/days/`, values)}
            onClose={() => setAdd(false)}
            label="Create day"
          />
        )}
      </section>
    </>
  );
}
