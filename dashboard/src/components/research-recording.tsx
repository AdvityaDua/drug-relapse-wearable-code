import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { z } from "zod";
import { get } from "../lib/api";
import { Button } from "./ui/button";
import { Select } from "./ui/fields";
import { ErrorState } from "./common";

const schema = z.object({
  recording: z
    .object({
      participant_id: z.number(),
      window_center_epoch: z.number(),
      duration_seconds: z.number(),
      sample_counts: z.object({
        bvp: z.number(),
        eda: z.number(),
        tmp: z.number(),
        ibi: z.number(),
      }),
      sample_rates_hz: z.object({
        bvp: z.number(),
        eda: z.number(),
        tmp: z.number(),
      }),
      stream: z.string(),
      total: z.number(),
      offset: z.number(),
      next_offset: z.number().nullable(),
      previous_offset: z.number().nullable(),
      rows: z.array(
        z.object({
          index: z.number(),
          offset_seconds: z.number(),
          value: z.number(),
        }),
      ),
    })
    .nullable(),
});
type Stream = "bvp" | "eda" | "tmp" | "ibi";
const streams: Record<Stream, { name: string; unit: string }> = {
  bvp: { name: "Blood volume pulse", unit: "BVP" },
  eda: { name: "Skin conductance", unit: "µS" },
  tmp: { name: "Skin temperature", unit: "°C" },
  ibi: { name: "Beat intervals", unit: "seconds" },
};
export function ResearchRecording({ id }: { id: number }) {
  const [open, setOpen] = useState(false);
  const [stream, setStream] = useState<Stream>("bvp");
  const [offset, setOffset] = useState(0);
  const query = useQuery({
    queryKey: ["research-recording", id, stream, offset],
    queryFn: () =>
      get(
        `/api/data/patients/${id}/research-recording/?stream=${stream}&offset=${offset}`,
        schema,
      ),
    retry: false,
  });
  if (query.isLoading) return null;
  if (query.error)
    return <ErrorState error={query.error} retry={query.refetch} />;
  const rec = query.data?.recording;
  if (!rec) return null;
  return (
    <section className="panel research-collection">
      <div className="research-collection-heading">
        <div>
          <span className="eyebrow">HISTORICAL RESEARCH DATA</span>
          <h2>ADARP sensor recording · P{rec.participant_id}</h2>
          <p>
            Empatica E4 · {rec.duration_seconds} seconds ·{" "}
            {new Date(rec.window_center_epoch * 1000).toLocaleString()} (window
            center)
          </p>
        </div>
        <span className="prediction-research-badge">Research example</span>
      </div>
      <p className="research-collection-note">
        Historical dataset samples, separate from Nudge Band clinical readings.
        These streams are not included in clinical summaries or day reviews.
      </p>
      <div className="research-collection-counts">
        {(Object.keys(streams) as Stream[]).map((k) => (
          <div key={k}>
            <span>{streams[k].name}</span>
            <strong>{rec.sample_counts[k].toLocaleString()}</strong>
            <small>
              {k === "ibi" ? "intervals" : `${rec.sample_rates_hz[k]} Hz`}
            </small>
          </div>
        ))}
      </div>
      <Button
        size="sm"
        variant="outline"
        onClick={() => setOpen(!open)}
        aria-expanded={open}
      >
        {open ? "Hide sensor samples" : "View sensor samples"}
      </Button>
      {open && (
        <div className="research-samples">
          <label htmlFor={`research-stream-${id}`}>Sensor stream</label>
          <Select
            id={`research-stream-${id}`}
            value={stream}
            onChange={(e) => {
              setStream(e.target.value as Stream);
              setOffset(0);
            }}
          >
            {(Object.keys(streams) as Stream[]).map((k) => (
              <option key={k} value={k}>
                {streams[k].name}
              </option>
            ))}
          </Select>
          <p>
            Values from the saved recording; time is relative to the beginning
            of the window.
          </p>
          <div className="table-wrap">
            <table>
              <thead>
                <tr>
                  <th>Sample</th>
                  <th>Time from start</th>
                  <th>Value ({streams[stream].unit})</th>
                </tr>
              </thead>
              <tbody>
                {rec.rows.map((row) => (
                  <tr key={row.index}>
                    <td>{row.index + 1}</td>
                    <td>{row.offset_seconds.toFixed(3)} s</td>
                    <td>{row.value.toFixed(6)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          <div className="research-pagination">
            <span>
              Showing {rec.offset + 1}–{rec.offset + rec.rows.length} of{" "}
              {rec.total.toLocaleString()}
            </span>
            <div>
              <Button
                variant="outline"
                size="sm"
                disabled={rec.previous_offset === null}
                onClick={() => setOffset(rec.previous_offset ?? 0)}
              >
                Previous
              </Button>{" "}
              <Button
                variant="outline"
                size="sm"
                disabled={rec.next_offset === null}
                onClick={() => setOffset(rec.next_offset ?? 0)}
              >
                Next
              </Button>
            </div>
          </div>
        </div>
      )}
    </section>
  );
}
