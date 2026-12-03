import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import {
  Activity,
  ArrowRight,
  CircleHelp,
  Database,
  FlaskConical,
  LoaderCircle,
} from "lucide-react";
import { z } from "zod";
import { get, request } from "../lib/api";
import { Button } from "../components/ui/button";
import { Select } from "../components/ui/fields";

const listingSchema = z.object({
  participants: z.array(z.object({ participant_id: z.number() })),
});
const streams = z.object({
  bvp: z.number(),
  eda: z.number(),
  tmp: z.number(),
  ibi: z.number(),
});
const loadedSchema = z.object({
  participant_id: z.number(),
  demo_patient_id: z.number().nullable(),
  window_center_epoch: z.number(),
  duration_seconds: z.number(),
  sample_counts: streams,
  sample_rates_hz: z.object({
    bvp: z.number(),
    eda: z.number(),
    tmp: z.number(),
  }),
  preview: z.object({
    bvp: z.array(z.number()),
    eda: z.array(z.number()),
    tmp: z.array(z.number()),
    ibi: z.array(z.number()),
  }),
  read_ms: z.number(),
  store_ms: z.number(),
});
const resultSchema = z.object({
  participant_id: z.number(),
  prediction: z.number(),
  stress_score: z.number(),
  model: z.string(),
  features_computed: z.number(),
  features_used: z.number(),
  feature_ms: z.number(),
  model_load_ms: z.number(),
  inference_ms: z.number(),
});
type Loaded = z.infer<typeof loadedSchema>;
type Result = z.infer<typeof resultSchema>;
const channels = [
  { key: "bvp", label: "Blood volume pulse", unit: "BVP" },
  { key: "eda", label: "Skin conductance", unit: "µS" },
  { key: "tmp", label: "Skin temperature", unit: "°C" },
  { key: "ibi", label: "Beat interval", unit: "s" },
] as const;
function timing(value: number) {
  return value < 1 ? `${value.toFixed(2)} ms` : `${value.toFixed(1)} ms`;
}

export function PredictionPage() {
  const { data, error, isLoading, refetch } = useQuery({
    queryKey: ["adarp-demo"],
    queryFn: () => get("/api/data/research/adarp-demo/", listingSchema),
    retry: false,
  });
  const [participant, setParticipant] = useState("");
  const [recording, setRecording] = useState<Loaded | null>(null);
  const [result, setResult] = useState<Result | null>(null);
  const [problem, setProblem] = useState("");
  const [busy, setBusy] = useState<"loading" | "predicting" | null>(null);
  async function loadRecording() {
    setBusy("loading");
    setProblem("");
    setResult(null);
    setRecording(null);
    try {
      const response = await request("/api/data/research/adarp-demo/load/", {
        method: "POST",
        body: JSON.stringify({ participant_id: Number(participant) }),
      });
      setRecording(loadedSchema.parse(response));
    } catch (err) {
      setProblem(
        err instanceof Error ? err.message : "Could not load the recording.",
      );
    } finally {
      setBusy(null);
    }
  }
  async function runPrediction() {
    setBusy("predicting");
    setProblem("");
    setResult(null);
    try {
      const response = await request("/api/data/research/adarp-demo/", {
        method: "POST",
        body: JSON.stringify({ participant_id: Number(participant) }),
      });
      setResult(resultSchema.parse(response));
    } catch (err) {
      setProblem(
        err instanceof Error ? err.message : "Could not run prediction.",
      );
    } finally {
      setBusy(null);
    }
  }
  return (
    <div className="prediction-page">
      <div className="page-heading">
        <div>
          <span className="eyebrow">RESEARCH WORKSPACE</span>
          <h1>Predictions</h1>
          <p>
            Load a historical recording and follow its path through the model.
          </p>
        </div>
        <span className="prediction-research-badge">
          <FlaskConical size={15} /> Historical replay
        </span>
      </div>
      <div className="prediction-grid">
        <section className="panel prediction-input">
          <div className="prediction-section-head">
            <div className="prediction-icon">
              <Activity size={20} />
            </div>
            <div>
              <h2>Recording and prediction</h2>
              <p>
                Choose a research participant to load one 5½-minute sensor
                window.
              </p>
            </div>
          </div>
          <div className="prediction-form">
            <label htmlFor="prediction-participant">Research participant</label>
            <p>Signals come from the public ADARP dataset.</p>
            {isLoading ? (
              <p role="status">Loading participants…</p>
            ) : error ? (
              <div className="prediction-error" role="alert">
                <p>Couldn’t load participants.</p>
                <Button variant="outline" size="sm" onClick={() => refetch()}>
                  Try again
                </Button>
              </div>
            ) : !data?.participants.length ? (
              <p>No recordings available.</p>
            ) : (
              <Select
                id="prediction-participant"
                value={participant}
                disabled={!!busy}
                onChange={(e) => {
                  setParticipant(e.target.value);
                  setRecording(null);
                  setResult(null);
                  setProblem("");
                }}
              >
                <option value="">Select a participant</option>
                {data.participants.map((p) => (
                  <option key={p.participant_id} value={p.participant_id}>
                    Participant P{p.participant_id}
                  </option>
                ))}
              </Select>
            )}
            <div className="replay-actions">
              <Button
                variant="outline"
                onClick={loadRecording}
                disabled={!participant || !!busy || !!error || isLoading}
              >
                {busy === "loading" ? (
                  <>
                    <LoaderCircle className="animate-spin" size={16} /> Loading…
                  </>
                ) : (
                  <>
                    <Database size={16} /> Load recording
                  </>
                )}
              </Button>
              <Button onClick={runPrediction} disabled={!recording || !!busy}>
                {busy === "predicting" ? (
                  <>
                    <LoaderCircle className="animate-spin" size={16} />{" "}
                    Analyzing…
                  </>
                ) : (
                  <>
                    Run prediction <ArrowRight size={16} />
                  </>
                )}
              </Button>
            </div>
            {problem && (
              <p className="prediction-error-text" role="alert">
                {problem}
              </p>
            )}
          </div>
          <div className="prediction-source">
            <span>DATA SOURCE</span>
            <strong>ADARP wearable dataset</strong>
            <p>
              Historical samples; loading stores them in the research database.
            </p>
          </div>
        </section>
        <section
          className="panel prediction-result"
          aria-labelledby="prediction-result-title"
        >
          <div className="prediction-result-header">
            <div>
              <span className="eyebrow">MODEL OUTPUT</span>
              <h2 id="prediction-result-title">Prediction result</h2>
            </div>
            {result && (
              <span className="prediction-result-tag">
                P{result.participant_id}
              </span>
            )}
          </div>
          <div
            className="prediction-result-body"
            role="status"
            aria-live="polite"
          >
            {result ? (
              <div className="prediction-output">
                <div className="prediction-output-icon">
                  <Activity size={22} />
                </div>
                <span className="prediction-output-label">
                  STRESS CLASSIFICATION
                </span>
                <h3>
                  {result.prediction === 1
                    ? "Stress indicated"
                    : "No stress indicated"}
                </h3>
                <p>
                  General TorchScript model · Participant P
                  {result.participant_id}
                </p>
                <div className="prediction-score">
                  <span>Stress model score</span>
                  <strong>{(result.stress_score * 100).toFixed(1)}%</strong>
                </div>
                <p>
                  Model scores are not validated probabilities of clinical
                  outcomes.
                </p>
              </div>
            ) : (
              <div className="prediction-empty">
                <div className="prediction-empty-icon">
                  <Activity size={24} />
                </div>
                <h3>No prediction yet</h3>
                <p>Load a recording, then run the model to see its output.</p>
              </div>
            )}
          </div>
        </section>
      </div>
      {recording && (
        <section className="panel replay-recording" aria-live="polite">
          <div className="replay-recording-header">
            <div>
              <span className="eyebrow">STORED RECORDING</span>
              <h2>Sensor data · P{recording.participant_id}</h2>
              <p>
                Historical window centered at{" "}
                {new Date(
                  recording.window_center_epoch * 1000,
                ).toLocaleString()}{" "}
                · {recording.duration_seconds} seconds
              </p>
            </div>
            {recording.demo_patient_id && (
              <a
                className="prediction-research-badge"
                href={`#/patients/${recording.demo_patient_id}/days`}
              >
                View patient collection <ArrowRight size={15} />
              </a>
            )}
          </div>
          <div className="replay-streams">
            {channels.map(({ key, label, unit }) => (
              <div className="replay-stream" key={key}>
                <span>{label}</span>
                <strong>
                  {recording.sample_counts[key].toLocaleString()} samples
                </strong>
                <small>
                  {key === "ibi"
                    ? "Irregular intervals"
                    : `${recording.sample_rates_hz[key]} Hz`}{" "}
                  · {unit}
                </small>
                <p>
                  First values:{" "}
                  {recording.preview[key].map((x) => x.toFixed(2)).join(", ")}
                </p>
              </div>
            ))}
          </div>
          <div className="replay-timing">
            <strong>Completed stages</strong>
            <span>Read &amp; validate {timing(recording.read_ms)}</span>
            <span>Store {timing(recording.store_ms)}</span>
            {result && (
              <>
                <span>
                  Extract {result.features_computed} features{" "}
                  {timing(result.feature_ms)}
                </span>
                <span>Load / check model {timing(result.model_load_ms)}</span>
                <span>Inference {timing(result.inference_ms)}</span>
                <span>{result.features_used} features used by model</span>
              </>
            )}
          </div>
        </section>
      )}
      <aside className="prediction-notice">
        <CircleHelp size={19} />
        <div>
          <strong>About these results</strong>
          <p>
            This is a replay of historical data, not live monitoring. The model
            window includes 30 seconds after its center, and recordings may
            overlap training data. Stress output is not a relapse prediction and
            must not guide clinical care.
          </p>
        </div>
      </aside>
    </div>
  );
}
