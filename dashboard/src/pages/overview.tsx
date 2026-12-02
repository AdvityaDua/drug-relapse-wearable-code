import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import {
  Activity,
  UsersRound,
  ClipboardCheck,
  CalendarDays,
  Plus,
  RefreshCw,
  ChevronRight,
  FlaskConical,
  Radio,
} from "lucide-react";
import { get } from "../lib/api";
import { overviewSchema, patientSchema, pageSchema } from "../lib/schemas";
import { date, number } from "../lib/utils";
import { Button } from "../components/ui/button";
import {
  Loading,
  ErrorState,
  Empty,
  SectionHeader,
  Status,
} from "../components/common";
import { PatientEditor } from "../components/patient-editor";
export function Overview({ name }: { name: string }) {
  const [add, setAdd] = useState(false);
  const query = useQuery({
    queryKey: ["overview"],
    queryFn: () => get("/api/data/dashboard/", overviewSchema),
  });
  const patients = useQuery({
    queryKey: ["patients", "overview"],
    queryFn: () =>
      get(
        "/api/auth/patients/?paginated=true&page=1",
        pageSchema(patientSchema),
      ),
  });
  const data = query.data;
  return (
    <>
      <div className="page-heading">
        <div>
          <div className="eyebrow">YOUR CLINICAL WORKSPACE</div>
          <h1>Overview</h1>
          <p>A considered view of your patients and collected observations.</p>
        </div>
        <div className="heading-actions">
          <Button
            variant="outline"
            disabled={query.isFetching}
            onClick={() => {
              query.refetch();
              patients.refetch();
            }}
          >
            <RefreshCw className={query.isFetching ? "animate-spin" : ""} />
            Refresh
          </Button>
          <Button onClick={() => setAdd(true)}>
            <Plus />
            Add patient
          </Button>
        </div>
      </div>
      <section className="welcome-banner">
        <div>
          <span className="welcome-label">WELCOME BACK</span>
          <h2>{name}</h2>
          <p>
            Every observation adds context. Review your latest data and keep
            assessments moving.
          </p>
        </div>
        <div className="banner-date">
          <CalendarDays size={18} />
          {new Intl.DateTimeFormat(undefined, { dateStyle: "full" }).format(
            new Date(),
          )}
        </div>
      </section>
      {query.isLoading ? (
        <Loading />
      ) : query.error ? (
        <ErrorState error={query.error} retry={query.refetch} />
      ) : (
        data && (
          <>
            <section className="metrics-grid" aria-label="Study summary">
              {[
                {
                  label: "Active patients",
                  value: data.active_patients,
                  sub: "Across the shared workspace",
                  Icon: UsersRound,
                },
                {
                  label: "Awaiting review",
                  value: data.review_counts.pending,
                  sub: "Individual sensor readings",
                  Icon: ClipboardCheck,
                },
                {
                  label: "Collection days",
                  value: data.collection_days,
                  sub: "Recorded assessment days",
                  Icon: CalendarDays,
                },
                {
                  label: "Sensor observations",
                  value: data.readings,
                  sub: "All recorded measurements",
                  Icon: Activity,
                },
              ].map(({ label, value, sub, Icon }) => (
                <div className="metric" key={label}>
                  <div className="metric-top">
                    <span>{label}</span>
                    <Icon size={18} />
                  </div>
                  <strong>{number(value)}</strong>
                  <span className="metric-sub">{sub}</span>
                </div>
              ))}
            </section>
            <div className="overview-grid">
              <section className="panel">
                <SectionHeader
                  title="Patient workspace"
                  description="Recently added active patients"
                  action={
                    <Button asChild variant="ghost" size="sm">
                      <a href="#/patients">
                        View all patients
                        <ChevronRight />
                      </a>
                    </Button>
                  }
                />
                {patients.isLoading ? (
                  <Loading />
                ) : patients.error ? (
                  <ErrorState error={patients.error} retry={patients.refetch} />
                ) : !patients.data?.results.length ? (
                  <Empty
                    title="Your patient workspace is ready"
                    description="Add your first patient to begin recording and reviewing study observations."
                    action={
                      <Button onClick={() => setAdd(true)}>
                        <Plus />
                        Add patient
                      </Button>
                    }
                  />
                ) : (
                  <div className="patient-preview-list">
                    {patients.data.results.slice(0, 6).map((p) => (
                      <a
                        href={`#/patients/${p.id}`}
                        className="patient-preview"
                        key={p.id}
                      >
                        <span className="patient-avatar">
                          {p.name
                            .split(" ")
                            .map((v) => v[0])
                            .slice(0, 2)
                            .join("")}
                        </span>
                        <div>
                          <strong>{p.name}</strong>
                          <span>
                            Patient #{String(p.id).padStart(4, "0")} ·{" "}
                            {p.substance_type || "Substance unspecified"}
                          </span>
                        </div>
                        <Status value="active" />
                        <ChevronRight size={16} />
                      </a>
                    ))}
                  </div>
                )}
              </section>
              <aside className="space-y-5">
                <section className="panel review-summary">
                  <SectionHeader
                    title="Review progress"
                    description="All collected readings"
                  />
                  <div className="review-total">
                    <strong>{number(data.review_counts.approved)}</strong>
                    <span>approved observations</span>
                  </div>
                  <div
                    className="review-bar"
                    aria-label={`${data.review_counts.approved} approved, ${data.review_counts.pending} pending, ${data.review_counts.declined} declined`}
                  >
                    {(["approved", "pending", "declined"] as const).map((k) => (
                      <span
                        key={k}
                        className={`bar-${k}`}
                        style={{ flex: data.review_counts[k] || 0.00001 }}
                      />
                    ))}
                  </div>
                  {(["approved", "pending", "declined"] as const).map((k) => (
                    <div className="legend-row" key={k}>
                      <span>
                        <i className={`dot-${k}`} />
                        {k[0].toUpperCase() + k.slice(1)}
                      </span>
                      <strong>{number(data.review_counts[k])}</strong>
                    </div>
                  ))}
                </section>
                <section className="panel ingestion-panel">
                  <Radio size={19} />
                  <h3>Latest data received</h3>
                  <strong>{date(data.latest_sync_at, true)}</strong>
                  <p>
                    Observation time: {date(data.latest_reading_time, true)}.
                    Upload time does not indicate live device connectivity.
                  </p>
                </section>
              </aside>
            </div>
            <section className="research-note">
              <FlaskConical size={21} />
              <div>
                <strong>
                  Built for observation. Guided by clinical judgment.
                </strong>
                <p>
                  AI prediction is unavailable while data collection at Rajindra
                  and model validation are in progress.
                </p>
              </div>
              <span>RESEARCH PHASE</span>
            </section>
          </>
        )
      )}
      {add && <PatientEditor onClose={() => setAdd(false)} />}
    </>
  );
}
