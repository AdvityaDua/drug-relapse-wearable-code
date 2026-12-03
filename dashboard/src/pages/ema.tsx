import { useState } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { z } from "zod";
import { get, write } from "../lib/api";
import { Button } from "../components/ui/button";
import { Modal } from "../components/ui/dialog";
import { Empty, ErrorState, Loading } from "../components/common";

const questionSchema = z.object({ id: z.string(), label: z.string(), type: z.enum(["short", "range", "single", "multiple"]), required: z.boolean(), options: z.array(z.string()).optional(), min: z.number().optional(), max: z.number().optional() });
const formSchema = z.object({ id: z.number(), title: z.string(), instructions: z.string(), questions: z.array(questionSchema), study_days: z.array(z.number()) });
const responseSchema = z.object({ id: z.number(), answers: z.record(z.string(), z.unknown()), conducted_at: z.string(), recorded_by: z.number(), recorded_at: z.string() });
const itemsSchema = z.object({ admission_date: z.string().nullable(), items: z.array(z.object({ form: formSchema, day: z.number(), scheduled_date: z.string().nullable(), response: responseSchema.nullable() })) });
type Question = z.infer<typeof questionSchema>;
type Entry = z.infer<typeof itemsSchema>["items"][number];
const blankQuestion = (): Question => ({ id: crypto.randomUUID(), label: "", type: "short", required: true });

export function EMAForms() {
  const client = useQueryClient();
  const [creating, setCreating] = useState(false);
  const [title, setTitle] = useState("");
  const [instructions, setInstructions] = useState("");
  const [days, setDays] = useState("");
  const [questions, setQuestions] = useState<Question[]>([blankQuestion()]);
  const [error, setError] = useState("");
  const forms = useQuery({ queryKey: ["ema-forms"], queryFn: () => get("/api/data/ema/forms/", z.array(formSchema)) });
  const save = useMutation({ mutationFn: (data: unknown) => write("/api/data/ema/forms/", data), onSuccess: () => { client.invalidateQueries(); setTitle(""); setInstructions(""); setDays(""); setQuestions([blankQuestion()]); setError(""); setCreating(false); } });
  const update = (index: number, patch: Partial<Question>) => setQuestions(qs => qs.map((q, i) => i === index ? { ...q, ...patch } : q));
  return <div className="space-y-5"><section className="panel"><div className="section-header"><div><h1>EMA questionnaires</h1><p className="muted mt-2">Create questionnaires and schedule them by day after admission. Saved questionnaires are fixed.</p></div><Button onClick={() => setCreating(true)}>New questionnaire</Button></div></section>
    <Modal open={creating} onOpenChange={value => { if (!save.isPending) setCreating(value); }} title="New questionnaire" description="Define the questions and admission-relative schedule. Your draft is kept if you close this window." wide>
    <form className="form-stack mt-5" onSubmit={e => { e.preventDefault(); const nums = days.split(",").map(x => Number(x.trim())); if (!title.trim() || nums.some(n => !Number.isInteger(n) || n < 1) || new Set(nums).size !== nums.length || questions.some(q => !q.label.trim())) { setError("Enter a title, valid distinct study days and question labels."); return; } setError(""); save.mutate({ title, instructions, study_days: nums, questions }); }}>
      <label className="form-label">Form title<input className="field" value={title} maxLength={160} required onChange={e => setTitle(e.target.value)} /></label>
      <label className="form-label">Instructions<textarea className="field" value={instructions} onChange={e => setInstructions(e.target.value)} /></label>
      <label className="form-label">Days after admission (comma separated; admission is day 1)<input className="field" placeholder="For example: 1, 5, 9" value={days} required onChange={e => setDays(e.target.value)} /></label>
      {questions.map((q, i) => <div key={q.id} className="panel form-stack"><strong>Question {i + 1}</strong>
        <label className="form-label">Question<input className="field" required value={q.label} onChange={e => update(i, { label: e.target.value })} /></label>
        <label className="form-label">Answer type<select className="field" value={q.type} onChange={e => { const type = e.target.value as Question["type"]; update(i, { type, ...(type === "range" ? { min: 0, max: 5 } : {}), ...(["single", "multiple"].includes(type) ? { options: ["", ""] } : {}) }); }}><option value="short">Short answer</option><option value="range">Numeric range</option><option value="single">Single choice</option><option value="multiple">Multiple choice</option></select></label>
        {q.type === "range" && <div className="flex gap-3"><label>Minimum <input className="field" type="number" value={q.min ?? 0} onChange={e => update(i, { min: Number(e.target.value) })} /></label><label>Maximum <input className="field" type="number" value={q.max ?? 5} onChange={e => update(i, { max: Number(e.target.value) })} /></label></div>}
        {(q.type === "single" || q.type === "multiple") && <label className="form-label">Choices (one per line)<textarea className="field" value={(q.options || []).join("\n")} onChange={e => update(i, { options: e.target.value.split("\n") })} /></label>}
        <label><input type="checkbox" checked={q.required} onChange={e => update(i, { required: e.target.checked })} /> Required</label>
        {questions.length > 1 && <Button type="button" variant="outline" onClick={() => setQuestions(qs => qs.filter((_, j) => i !== j))}>Remove question</Button>}
      </div>)}
      <div className="flex gap-3"><Button type="button" variant="outline" onClick={() => setQuestions(q => [...q, blankQuestion()])}>Add question</Button><Button disabled={save.isPending}>Save questionnaire</Button></div>
      {(error || save.error) && <p className="form-error" role="alert">{error || save.error?.message}</p>}
    </form></Modal><section className="panel"><h2>Saved questionnaires</h2>{forms.isLoading ? <Loading /> : forms.error ? <ErrorState error={forms.error} retry={forms.refetch} /> : !forms.data?.length ? <Empty title="No questionnaires yet" description="Select New questionnaire to create a form." /> : forms.data.map(f => <div key={f.id} className="mt-4"><strong>{f.title}</strong><p className="muted">Days {f.study_days.join(", ")} · {f.questions.length} questions</p></div>)}</section></div>;
}

export function PatientEMA({ id }: { id: number }) {
  const client = useQueryClient();
  const [entry, setEntry] = useState<Entry | null>(null);
  const [answers, setAnswers] = useState<Record<string, unknown>>({});
  const [conducted, setConducted] = useState("");
  const query = useQuery({ queryKey: ["patient-ema", id], queryFn: () => get(`/api/data/patients/${id}/ema/`, itemsSchema) });
  const submit = useMutation({ mutationFn: () => write(`/api/data/patients/${id}/ema/`, { form_id: entry!.form.id, day: entry!.day, answers, ...(conducted ? { conducted_at: new Date(conducted).toISOString() } : {}) }), onSuccess: () => { client.invalidateQueries(); setEntry(null); } });
  return <section className="panel"><h2>EMA schedule and responses</h2><p className="muted mt-1">Dates are based on admission day 1. Completed responses are preserved.</p>
    {query.isLoading ? <Loading /> : query.error ? <ErrorState error={query.error} retry={query.refetch} /> : <>{!query.data!.admission_date && <p className="form-error mt-4">Set the patient’s admission date to schedule EMAs.</p>}{!query.data!.items.length ? <Empty title="No EMA forms available" description="A doctor can create a questionnaire in EMA forms." /> : <div className="table-wrap"><table><thead><tr><th>Questionnaire</th><th>Day</th><th>Scheduled date</th><th>Status</th><th></th></tr></thead><tbody>{query.data!.items.map(item => <tr key={`${item.form.id}-${item.day}`}><td>{item.form.title}</td><td>{item.day}</td><td>{item.scheduled_date || "Admission date needed"}</td><td>{item.response ? "Completed" : "Pending"}</td><td><Button size="sm" variant="outline" disabled={!item.response && !item.scheduled_date} onClick={() => { setEntry(item); setAnswers({}); setConducted(""); submit.reset(); }}>{item.response ? "View response" : "Conduct EMA"}</Button></td></tr>)}</tbody></table></div>}</>}
    {entry && <Modal open onOpenChange={v => !v && setEntry(null)} title={`${entry.form.title} · Day ${entry.day}`} description={entry.form.instructions || `Scheduled ${entry.scheduled_date}`}><form className="form-stack" onSubmit={e => { e.preventDefault(); submit.mutate(); }}>
      {entry.response ? <p className="muted">Recorded {new Date(entry.response.recorded_at).toLocaleString()} by staff #{entry.response.recorded_by} · Conducted {new Date(entry.response.conducted_at).toLocaleString()}</p> : <label className="form-label">Conducted at (leave blank for now)<input className="field" type="datetime-local" value={conducted} onChange={e => setConducted(e.target.value)} /></label>}
      {entry.form.questions.map(q => { const value = entry.response ? entry.response.answers[q.id] : answers[q.id]; return <fieldset key={q.id} className="form-label"><legend>{q.label}{q.required ? " *" : ""}</legend>{entry.response ? <p>{Array.isArray(value) ? value.join(", ") : value == null || value === "" ? "Not answered" : String(value)}</p> : q.type === "short" ? <input className="field" required={q.required} maxLength={2000} value={String(value ?? "")} onChange={e => setAnswers(a => ({ ...a, [q.id]: e.target.value }))} /> : q.type === "range" ? <input className="field" type="number" min={q.min} max={q.max} required={q.required} placeholder={`${q.min} to ${q.max}`} value={value === undefined ? "" : String(value)} onChange={e => setAnswers(a => ({ ...a, [q.id]: e.target.value === "" ? null : Number(e.target.value) }))} /> : (q.options || []).map(option => <label key={option} className="block"><input type={q.type === "single" ? "radio" : "checkbox"} name={q.id} checked={q.type === "single" ? value === option : Array.isArray(value) && value.includes(option)} onChange={e => setAnswers(a => ({ ...a, [q.id]: q.type === "single" ? option : e.target.checked ? [...(Array.isArray(a[q.id]) ? a[q.id] as string[] : []), option] : (Array.isArray(a[q.id]) ? a[q.id] as string[] : []).filter(x => x !== option) }))} /> {option}</label>)}</fieldset>; })}
      {submit.error && <p className="form-error" role="alert">{submit.error.message}</p>}{!entry.response && <Button disabled={submit.isPending}>Save EMA response</Button>}
    </form></Modal>}
  </section>;
}

export function NursingWorkspace() {
  const [patient, setPatient] = useState<number | null>(null);
  const [page, setPage] = useState(1);
  const patients = useQuery({ queryKey: ["nursing-patients", page], queryFn: () => get(`/api/auth/patients/?paginated=true&page=${page}`, z.object({ results: z.array(z.object({ id: z.number(), name: z.string(), admission_date: z.string().nullable() })), next: z.string().nullable(), previous: z.string().nullable() })) });
  return <div><h1>Nursing workspace</h1><p className="muted mt-2">Select a patient to conduct or view scheduled EMAs.</p>{patients.isLoading ? <Loading /> : patients.error ? <ErrorState error={patients.error} retry={patients.refetch} /> : <><label className="form-label mt-5">Patient<select className="field" value={patient ?? ""} onChange={e => setPatient(e.target.value ? Number(e.target.value) : null)}><option value="">Choose a patient</option>{patients.data?.results.map(p => <option key={p.id} value={p.id}>{p.name} · #{p.id}</option>)}</select></label><div className="flex gap-3 mt-2"><Button size="sm" variant="outline" disabled={!patients.data?.previous} onClick={() => { setPatient(null); setPage(p => p-1); }}>Previous</Button><span>Page {page}</span><Button size="sm" variant="outline" disabled={!patients.data?.next} onClick={() => { setPatient(null); setPage(p => p+1); }}>Next</Button></div>{patient && <div className="mt-5"><PatientEMA id={patient} /></div>}</>}</div>;
}
