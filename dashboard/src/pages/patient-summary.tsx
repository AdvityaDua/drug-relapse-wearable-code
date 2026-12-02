import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import {
  Activity,
  HeartPulse,
  Droplets,
  Thermometer,
  FlaskConical,
} from "lucide-react";
import { get } from "../lib/api";
import {
  patientDashboardSchema,
  dailySchema,
  pageSchema,
} from "../lib/schemas";
import { date, number } from "../lib/utils";
import {
  Loading,
  ErrorState,
  Empty,
  SectionHeader,
  Pagination,
} from "../components/common";
import { Select } from "../components/ui/fields";
import { TrendChart } from "../components/trend-chart";
export function PatientSummary({ id }: { id: number }) {
  const [population, setPopulation] = useState("approved");
  const [page, setPage] = useState(1);
  const query = useQuery({
    queryKey: ["patient-dashboard", id],
    queryFn: () =>
      get(`/api/data/patients/${id}/dashboard/`, patientDashboardSchema),
  });
  const trends = useQuery({
    queryKey: ["daily-summary", id, population, page],
    queryFn: () =>
      get(
        `/api/data/patients/${id}/daily-summary/?review=${population}&page=${page}`,
        pageSchema(dailySchema),
      ),
  });
  const stats =
    population === "approved"
      ? query.data?.approved_statistics
      : query.data?.statistics;
  const rows = [...(trends.data?.results || [])].reverse();
  return (
    <div className="space-y-5">
      <div className="population-selector">
        <span>
          <strong>Observation summary</strong>
          <small>Choose which readings contribute to averages.</small>
        </span>
        <label className="sr-only" htmlFor="population">
          Summary population
        </label>
        <Select
          id="population"
          value={population}
          onChange={(e) => {
            setPopulation(e.target.value);
            setPage(1);
          }}
        >
          <option value="approved">Approved readings only</option>
          <option value="all">All readings</option>
        </Select>
      </div>
      {query.isLoading ? (
        <Loading />
      ) : query.error ? (
        <ErrorState error={query.error} retry={query.refetch} />
      ) : (
        <>
          <section className="metrics-grid">
            {[
              {
                label: "Mean heart rate",
                value: stats?.mean_hr,
                unit: "bpm",
                Icon: HeartPulse,
              },
              {
                label: "Mean oxygen saturation",
                value: stats?.mean_spo2,
                unit: "%",
                Icon: Droplets,
              },
              {
                label: "Mean skin temperature",
                value: stats?.mean_body_temperature,
                unit: "°C",
                Icon: Thermometer,
              },
              {
                label: "Mean skin response",
                value: stats?.mean_gsr,
                unit: "raw ADC",
                Icon: Activity,
              },
            ].map(({ label, value, unit, Icon }) => (
              <div className="metric" key={label}>
                <div className="metric-top">
                  <span>{label}</span>
                  <Icon size={18} />
                </div>
                <strong>
                  {number(value, 1)} <small>{unit}</small>
                </strong>
                <span className="metric-sub">
                  {number(stats?.reading_count)}{" "}
                  {population === "approved" ? "approved" : "total"} readings
                </span>
              </div>
            ))}
          </section>
          <div className="data-quality-note">
            Heart rate and SpO₂ averages include only readings marked reliable
            by the sensor. GSR is an uncalibrated raw value; skin temperature is
            not a core body temperature measurement.
          </div>
        </>
      )}
      <section className="panel">
        <SectionHeader
          title="Physiological trends"
          description={`Daily averages · ${population === "approved" ? "approved observations" : "all observations"} · Collection dates`}
        />
        {trends.isLoading ? (
          <Loading />
        ) : trends.error ? (
          <ErrorState error={trends.error} retry={trends.refetch} />
        ) : !rows.length ? (
          <Empty
            title="No trend data in this view"
            description={
              population === "approved"
                ? "Approve readings to see daily trends, or switch to all readings."
                : "Daily trends will appear after sensor data is uploaded."
            }
          />
        ) : (
          <>
            <div className="charts-grid">
              <div>
                <h3>
                  Heart rate <span>bpm</span>
                </h3>
                <TrendChart
                  title="Heart rate"
                  unit="bpm"
                  values={rows.map((r) => r.mean_hr)}
                  labels={rows.map((r) => r.collection_day__date)}
                />
              </div>
              <div>
                <h3>
                  Oxygen saturation <span>%</span>
                </h3>
                <TrendChart
                  title="Oxygen saturation"
                  unit="percent"
                  values={rows.map((r) => r.mean_spo2)}
                  labels={rows.map((r) => r.collection_day__date)}
                />
              </div>
              <div>
                <h3>
                  Skin temperature <span>°C</span>
                </h3>
                <TrendChart
                  title="Skin temperature"
                  unit="Celsius"
                  values={rows.map((r) => r.mean_body_temperature)}
                  labels={rows.map((r) => r.collection_day__date)}
                />
              </div>
              <div>
                <h3>
                  Skin response <span>raw ADC</span>
                </h3>
                <TrendChart
                  title="Skin response"
                  unit="raw ADC"
                  values={rows.map((r) => r.mean_gsr)}
                  labels={rows.map((r) => r.collection_day__date)}
                />
              </div>
            </div>
            <details className="trend-values">
              <summary>View daily values as a table</summary>
              <div className="table-wrap">
                <table>
                  <thead>
                    <tr>
                      <th>Date</th>
                      <th>Readings</th>
                      <th>HR</th>
                      <th>SpO₂</th>
                      <th>Temperature</th>
                      <th>GSR</th>
                    </tr>
                  </thead>
                  <tbody>
                    {rows.map((r) => (
                      <tr key={r.collection_day__date}>
                        <td>{date(r.collection_day__date)}</td>
                        <td>{r.reading_count}</td>
                        <td>{number(r.mean_hr, 1)}</td>
                        <td>{number(r.mean_spo2, 1)}</td>
                        <td>{number(r.mean_body_temperature, 1)}</td>
                        <td>{number(r.mean_gsr, 1)}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </details>
            <Pagination
              page={page}
              setPage={setPage}
              count={trends.data!.count}
              hasNext={!!trends.data!.next}
              hasPrevious={!!trends.data!.previous}
            />
          </>
        )}
      </section>
      <section className="research-note">
        <FlaskConical size={22} />
        <div>
          <strong>AI prediction is not available yet</strong>
          <p>
            This feature will follow successful Rajindra data collection, model
            development, and clinical validation. No risk score has been
            generated.
          </p>
        </div>
      </section>
    </div>
  );
}
