import { useState } from "react";
import { useQuery } from "@tanstack/react-query";
import { FlaskConical } from "lucide-react";
import { z } from "zod";
import { get, request } from "../lib/api";
import { Button } from "./ui/button";
import { Select } from "./ui/fields";

const listing = z.object({
  participants: z.array(z.object({ participant_id: z.number() })),
});
const resultSchema = z.object({
  participant_id: z.number(),
  prediction: z.number(),
  stress_score: z.number().nullable(),
  version_match: z.boolean(),
  model_version: z.string(),
  runtime_version: z.string(),
  notice: z.string(),
});
type Result = z.infer<typeof resultSchema>;
export function AdarpDemo() {
  const { data, error } = useQuery({
    queryKey: ["adarp-demo"],
    queryFn: () => get("/api/data/research/adarp-demo/", listing),
    retry: false,
  });
  const [participant, setParticipant] = useState("");
  const [result, setResult] = useState<Result | null>(null);
  const [problem, setProblem] = useState("");
  const [running, setRunning] = useState(false);
  async function run() {
    setRunning(true);
    setProblem("");
    setResult(null);
    try {
      const body = await request("/api/data/research/adarp-demo/", {
        method: "POST",
        body: JSON.stringify({ participant_id: Number(participant) }),
      });
      setResult(resultSchema.parse(body));
    } catch (e) {
      setProblem(e instanceof Error ? e.message : "Prediction failed.");
    } finally {
      setRunning(false);
    }
  }
  return (
    <section className="panel space-y-4">
      <div>
        <h2>
          <FlaskConical
            size={19}
            style={{ display: "inline", marginRight: 8 }}
          />
          ADARP research demonstration
        </h2>
        <p>
          Run a stress model on a historical public dataset window. These
          participants are separate from your patients.
        </p>
      </div>
      <p>
        Research demonstration only. The data may have been used for training;
        this does not assess relapse or guide clinical care.
      </p>
      {error ? (
        <p>Demo data is unavailable. Check backend setup and import.</p>
      ) : data?.participants.length ? (
        <>
          <label htmlFor="adarp-participant">Dataset participant</label>{" "}
          <Select
            id="adarp-participant"
            value={participant}
            onChange={(e) => {
              setParticipant(e.target.value);
              setResult(null);
            }}
          >
            <option value="">Select participant</option>
            {data.participants.map((p) => (
              <option key={p.participant_id} value={p.participant_id}>
                ADARP P{p.participant_id}
              </option>
            ))}
          </Select>{" "}
          <Button disabled={!participant || running} onClick={run}>
            {running ? "Running…" : "Run prediction"}
          </Button>
        </>
      ) : (
        <p>No ADARP windows imported yet.</p>
      )}
      {problem && <p role="alert">{problem}</p>}
      {result && (
        <div role="status">
          <strong>
            Model output: {result.prediction === 1 ? "stress" : "no stress"}
          </strong>
          {result.stress_score != null && (
            <p>
              Model score for stress: {(result.stress_score * 100).toFixed(1)}%
            </p>
          )}
          {!result.version_match && (
            <p>
              Model was saved with scikit-learn {result.model_version}; the
              running version is {result.runtime_version}. Output has not been
              verified with the original version.
            </p>
          )}
          <p>{result.notice}</p>
        </div>
      )}
    </section>
  );
}
