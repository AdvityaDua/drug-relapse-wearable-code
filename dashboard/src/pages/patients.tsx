import { useEffect, useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { Plus, Search, ChevronRight, UsersRound } from "lucide-react";
import { get } from "../lib/api";
import { pageSchema, patientSchema } from "../lib/schemas";
import { date } from "../lib/utils";
import { Button } from "../components/ui/button";
import { Input } from "../components/ui/fields";
import {
  Empty,
  ErrorState,
  Loading,
  Pagination,
  Status,
} from "../components/common";
import { PatientEditor } from "../components/patient-editor";
export function Patients() {
  const [search, setSearch] = useState("");
  const [debounced, setDebounced] = useState("");
  const [inactive, setInactive] = useState(false);
  const [page, setPage] = useState(1);
  const [add, setAdd] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => {
      setDebounced(search);
      setPage(1);
    }, 250);
    return () => clearTimeout(timer);
  }, [search]);
  const params = new URLSearchParams({
    paginated: "true",
    page: String(page),
    search: debounced,
    include_inactive: String(inactive),
  });
  const query = useQuery({
    queryKey: ["patients", debounced, inactive, page],
    queryFn: () =>
      get(`/api/auth/patients/?${params}`, pageSchema(patientSchema)),
  });
  return (
    <>
      <div className="page-heading">
        <div>
          <span className="eyebrow">SHARED CARE</span>
          <h1>Patients</h1>
          <p>
            Patient profiles, study sessions, and longitudinal observations.
          </p>
        </div>
        <Button onClick={() => setAdd(true)}>
          <Plus />
          Add patient
        </Button>
      </div>
      <section className="panel">
        <div className="table-toolbar">
          <div className="search-field">
            <Search size={17} />
            <Input
              aria-label="Search patients"
              placeholder="Search name or device ID…"
              value={search}
              onChange={(e) => setSearch(e.target.value)}
            />
          </div>
          <label className="check-label">
            <input
              type="checkbox"
              checked={inactive}
              onChange={(e) => {
                setInactive(e.target.checked);
                setPage(1);
              }}
            />
            Include inactive patients
          </label>
        </div>
        {query.isLoading ? (
          <Loading />
        ) : query.error ? (
          <ErrorState error={query.error} retry={query.refetch} />
        ) : !query.data?.results.length ? (
          <Empty
            title={debounced ? "No matching patients" : "No patients yet"}
            description={
              debounced
                ? "Try a different name or wearable device ID."
                : "Create a patient profile to begin collecting study data."
            }
            action={
              !debounced && (
                <Button onClick={() => setAdd(true)}>
                  <Plus />
                  Add patient
                </Button>
              )
            }
          />
        ) : (
          <>
            <div className="table-wrap">
              <table>
                <thead>
                  <tr>
                    <th>Patient</th>
                    <th>Primary substance</th>
                    <th>Device</th>
                    <th>Study start</th>
                    <th>Status</th>
                    <th>
                      <span className="sr-only">Open profile</span>
                    </th>
                  </tr>
                </thead>
                <tbody>
                  {query.data.results.map((p) => (
                    <tr key={p.id}>
                      <td>
                        <a
                          className="table-patient"
                          href={`#/patients/${p.id}`}
                        >
                          <span className="patient-avatar">
                            <UsersRound size={17} />
                          </span>
                          <span>
                            <strong>{p.name}</strong>
                            <small>
                              Patient #{String(p.id).padStart(4, "0")}
                            </small>
                          </span>
                        </a>
                      </td>
                      <td className="capitalize">
                        {p.substance_type || "Not specified"}
                      </td>
                      <td>
                        <span className="mono">
                          {p.device_id || "Not assigned"}
                        </span>
                      </td>
                      <td>{date(p.study_start_date)}</td>
                      <td>
                        <Status value={p.is_active ? "active" : "inactive"} />
                      </td>
                      <td>
                        <Button asChild variant="ghost" size="icon">
                          <a
                            href={`#/patients/${p.id}`}
                            aria-label={`View ${p.name}`}
                          >
                            <ChevronRight />
                          </a>
                        </Button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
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
      </section>
      {add && <PatientEditor onClose={() => setAdd(false)} />}
    </>
  );
}
